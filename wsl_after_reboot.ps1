<#
.SYNOPSIS
  Post-reboot orchestrator for the Vsmart Joy 4 (juniper) TWRP 12.1 build.

.DESCRIPTION
  One command after the pending Windows reboot:
    1. waits for the WSL2 distro 'Ubuntu2204' to respond; if it is not registered or
       E:\wsl\wsl_setup_inside.log lacks WSL_SETUP_DONE, runs wsl_setup.ps1 (import + apt setup);
    2. copies wsl_twrp_build.sh to E:\wsl\ and launches it inside the distro in the background,
       capturing output in E:\wsl\twrp_console.log (the build script logs to E:\wsl\twrp_build.log
       and writes E:\wsl\twrp_build_status.txt / E:\wsl\twrp_final_image.txt);
    3. runs verify_twrp_image.py against the final image and writes
       C:\Users\Ignat\Downloads\Experiment\vsmart\twrp_verify_report.txt.

  Idempotent / resumable: a finished build (status rc=0 + final image present) skips straight to
  verification; a partial run resumes because wsl_twrp_build.sh is idempotent.

.PARAMETER ForceBuild
  Run wsl_twrp_build.sh even if a previous build already finished with rc=0.

.EXAMPLE
  powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_after_reboot.ps1
#>
[CmdletBinding()]
param(
    [int]$WaitWslMinutes = 30,
    [int]$SetupAttemptTimeoutMinutes = 25,
    [int]$DeviceTreeWaitMinutes = 15,
    [int]$BuildTimeoutMinutes = 240,
    [switch]$ForceBuild
)

$ErrorActionPreference = 'Continue'
$root = $PSScriptRoot
if (-not $root) { $root = 'C:\Users\Ignat\Downloads\Experiment\vsmart' }

$Distro = 'Ubuntu2204'
$wslExe = Join-Path $env:SystemRoot 'System32\wsl.exe'
if (-not (Test-Path -LiteralPath $wslExe)) { $wslExe = 'wsl.exe' }
$env:WSL_UTF8 = '1'

$logPath = Join-Path $root 'wsl_after_reboot.log'
$setupScript = Join-Path $root 'wsl_setup.ps1'
$buildScriptSrc = Join-Path $root 'wsl_twrp_build.sh'
$verifyPy = Join-Path $root 'verify_twrp_image.py'
$reportPath = Join-Path $root 'twrp_verify_report.txt'
$deviceTreeDir = Join-Path $root 'device_tree_juniper'
$refsDir = Join-Path $root 'refs'

$wslDir = 'E:\wsl'
$insideLog = Join-Path $wslDir 'wsl_setup_inside.log'
$buildScriptDst = Join-Path $wslDir 'wsl_twrp_build.sh'
$consoleLog = Join-Path $wslDir 'twrp_console.log'
$consoleErr = Join-Path $wslDir 'twrp_console.err.log'
$buildLog = Join-Path $wslDir 'twrp_build.log'
$statusFile = Join-Path $wslDir 'twrp_build_status.txt'
$pointerFile = Join-Path $wslDir 'twrp_final_image.txt'
$defaultOutDir = Join-Path $wslDir 'twrp\out\target\product\juniper'

function Log {
    param([string]$Message)
    $line = "{0} {1}" -f (Get-Date).ToString('s'), $Message
    try { Add-Content -LiteralPath $logPath -Value $line -Encoding UTF8 -ErrorAction SilentlyContinue } catch { }
    Write-Host $line
}

function ConvertTo-CleanText {
    param([string]$Text)
    if (-not $Text) { return '' }
    return ($Text -replace "`0", '')
}

function Invoke-ProcessBounded {
    param([string]$FileName, [string]$Arguments = '', [int]$TimeoutSeconds = 60)
    $result = [pscustomobject]@{ ExitCode = -999; TimedOut = $false; StdOut = ''; StdErr = '' }
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FileName
        $psi.Arguments = $Arguments
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $p = New-Object System.Diagnostics.Process
        $p.StartInfo = $psi
        [void]$p.Start()
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        $ms = [Math]::Max(1, $TimeoutSeconds) * 1000
        $exited = $p.WaitForExit($ms)
        if (-not $exited) {
            $result.TimedOut = $true
            $result.StdErr = "timed out after $TimeoutSeconds s"
            try { & taskkill.exe /PID $p.Id /T /F 2>$null | Out-Null } catch { }
            try { $p.Kill() } catch { }
            return $result
        }
        $p.WaitForExit()
        $result.ExitCode = $p.ExitCode
        try { $result.StdOut = $outTask.Result } catch { }
        try { $result.StdErr = $errTask.Result } catch { }
        return $result
    } catch {
        $result.StdErr = "failed to run ${FileName} ${Arguments}: $_"
        return $result
    }
}

function Test-DistroRegistered {
    $r = Invoke-ProcessBounded -FileName $wslExe -Arguments '-l -q' -TimeoutSeconds 30
    if ($r.TimedOut -or $r.ExitCode -ne 0) { return $false }
    $text = ConvertTo-CleanText ($r.StdOut + "`n" + $r.StdErr)
    foreach ($line in ($text -split "`r?`n")) {
        if ($line.Trim() -eq $Distro) { return $true }
    }
    return $false
}

function Test-SetupDone {
    if (-not (Test-Path -LiteralPath $insideLog)) { return $false }
    try {
        $c = Get-Content -LiteralPath $insideLog -Raw -ErrorAction Stop
        if (-not $c) { return $false }
        return ($c -match 'WSL_SETUP_DONE')
    } catch { return $false }
}

function Invoke-WslProbe {
    return Invoke-ProcessBounded -FileName $wslExe -Arguments "-d $Distro -u root -- true" -TimeoutSeconds 30
}

function Invoke-WslSetup {
    param([int]$TimeoutSeconds = 1500)
    $a = "-NoProfile -ExecutionPolicy Bypass -File `"$setupScript`""
    return Invoke-ProcessBounded -FileName 'powershell.exe' -Arguments $a -TimeoutSeconds $TimeoutSeconds
}

function Get-TailText {
    param([string]$Path, [int]$Lines = 20)
    try {
        if (Test-Path -LiteralPath $Path) {
            $c = Get-Content -LiteralPath $Path -Tail $Lines -ErrorAction Stop
            if ($null -ne $c) { return ((@($c) | Out-String).Trim()) }
        }
    } catch { }
    return '(no log yet)'
}

function Get-BuildStatusRc {
    if (-not (Test-Path -LiteralPath $statusFile)) { return $null }
    try {
        $c = Get-Content -LiteralPath $statusFile -Raw -ErrorAction Stop
        if ($c -and ($c -match '(?m)^rc=(\d+)')) { return [int]$Matches[1] }
    } catch { }
    return $null
}

function Get-FinalImagePath {
    if (Test-Path -LiteralPath $pointerFile) {
        try {
            $lines = Get-Content -LiteralPath $pointerFile -ErrorAction Stop
            foreach ($l in $lines) {
                if ($l -match '^windows=(.+)$') {
                    $w = $Matches[1].Trim()
                    if ($w -and (Test-Path -LiteralPath $w)) { return $w }
                }
            }
            foreach ($l in $lines) {
                if ($l -match '^local=(.+)$') {
                    $lp = $Matches[1].Trim()
                    if ($lp -and (Test-Path -LiteralPath $lp)) { return $lp }
                }
            }
        } catch { }
    }
    $candidates = @(
        (Join-Path $defaultOutDir 'recovery.img'),
        (Join-Path $defaultOutDir 'twrp-3.7.1_12-juniper.img'),
        (Join-Path $wslDir 'twrp-3.7.1_12-juniper.img')
    )
    foreach ($cand in $candidates) {
        if (Test-Path -LiteralPath $cand) { return $cand }
    }
    return $null
}

Log "=== wsl_after_reboot.ps1 start (root=$root, ForceBuild=$ForceBuild) ==="

foreach ($req in @($setupScript, $buildScriptSrc, $verifyPy)) {
    if (-not (Test-Path -LiteralPath $req)) { Log "ERROR: required file missing: $req"; exit 1 }
}

# --------------------------------------------------------------------------- phase 1: WSL + setup
Log "phase 1/4: waiting for WSL distro '$Distro' and setup completion (deadline ${WaitWslMinutes} min)"
$ready = $false
$attempt = 0
$deadline = (Get-Date).AddMinutes($WaitWslMinutes)

if ((Test-DistroRegistered) -and (Test-SetupDone)) {
    $pr = Invoke-WslProbe
    if ($pr.ExitCode -eq 0) {
        $ready = $true
        Log "WSL ready: distro registered, probe OK, WSL_SETUP_DONE present"
    }
}

while (-not $ready) {
    if ((Get-Date) -ge $deadline) { break }
    $attempt++
    $remainSec = [int](($deadline - (Get-Date)).TotalSeconds)
    $attemptTimeoutSec = [Math]::Min($SetupAttemptTimeoutMinutes * 60, [Math]::Max(60, $remainSec))

    if (-not (Test-DistroRegistered)) {
        Log "attempt ${attempt}: distro '$Distro' not registered yet -> running wsl_setup.ps1 (import + setup, timeout ${attemptTimeoutSec}s)"
        $sr = Invoke-WslSetup -TimeoutSeconds $attemptTimeoutSec
        Log "wsl_setup.ps1 exit=$($sr.ExitCode) timedOut=$($sr.TimedOut)"
        $pr = Invoke-WslProbe
        if ($pr.ExitCode -eq 0 -and (Test-SetupDone)) { $ready = $true; break }
        if ($pr.ExitCode -ne 0) {
            $msg = ConvertTo-CleanText (($pr.StdOut + ' ' + $pr.StdErr) -replace '\s+', ' ').Trim()
            if ($msg.Length -gt 300) { $msg = $msg.Substring(0, 300) }
            Log "probe still failing after setup attempt: exit=$($pr.ExitCode) msg=$msg"
        } else {
            Log "distro probe OK but WSL_SETUP_DONE missing; rerunning wsl_setup.ps1 next loop"
        }
    } else {
        $pr = Invoke-WslProbe
        if ($pr.ExitCode -ne 0) {
            Log "attempt ${attempt}: distro registered but WSL probe failed (exit=$($pr.ExitCode) timedOut=$($pr.TimedOut)); sleeping"
        } elseif (Test-SetupDone) {
            $ready = $true
            break
        } else {
            Log "attempt ${attempt}: distro up, setup incomplete -> running wsl_setup.ps1 (timeout ${attemptTimeoutSec}s)"
            $sr = Invoke-WslSetup -TimeoutSeconds $attemptTimeoutSec
            Log "wsl_setup.ps1 exit=$($sr.ExitCode) timedOut=$($sr.TimedOut)"
            if (Test-SetupDone) { $ready = $true; break }
        }
    }
    if (-not $ready) { Start-Sleep -Seconds 10 }
}

if (-not $ready) {
    Log "ERROR: WSL/setup not ready after $WaitWslMinutes min (setup log tail: $(Get-TailText $insideLog 5))"
    Log "=== wsl_after_reboot.ps1 aborted ==="
    exit 1
}

# --------------------------------------------------------------------------- phase 2: inputs
Log "phase 2/4: preparing inputs"
New-Item -ItemType Directory -Force -Path $wslDir | Out-Null

$srcText = [IO.File]::ReadAllText($buildScriptSrc)
$srcText = $srcText.Replace("`r`n", "`n")
[IO.File]::WriteAllText($buildScriptDst, $srcText, (New-Object System.Text.UTF8Encoding($false)))
Log "copied $buildScriptSrc -> $buildScriptDst ($($srcText.Length) chars, LF line endings)"

$dtDeadline = (Get-Date).AddMinutes($DeviceTreeWaitMinutes)
$dtBoard = Join-Path $deviceTreeDir 'BoardConfig.mk'
while (-not (Test-Path -LiteralPath $dtBoard)) {
    if ((Get-Date) -ge $dtDeadline) {
        Log "ERROR: device tree not materialized: $dtBoard missing after waiting $DeviceTreeWaitMinutes min"
        exit 1
    }
    Log "waiting for device tree materialization: $dtBoard"
    Start-Sleep -Seconds 15
}
$dtCount = 0
try { $dtCount = @(Get-ChildItem -LiteralPath $deviceTreeDir -Recurse -File -ErrorAction SilentlyContinue).Count } catch { }
Log "device tree present: $deviceTreeDir ($dtCount files)"

# --------------------------------------------------------------------------- phase 3: build
Log "phase 3/4: TWRP source sync + build"
$image = $null
$statusRc = Get-BuildStatusRc
if (-not $ForceBuild -and $statusRc -eq 0) {
    $image = Get-FinalImagePath
    if ($image) {
        Log "previous build already succeeded (status rc=0); skipping build, image=$image"
    } else {
        Log "status rc=0 but final image missing; re-running build script"
        $image = $null
    }
}

if (-not $image) {
    if ($ForceBuild) { Log "-ForceBuild specified: launching build script (it is idempotent/resumable)" }
    $argStr = "-d $Distro -u root -- bash /mnt/e/wsl/wsl_twrp_build.sh"
    Remove-Item -LiteralPath $consoleLog -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $consoleErr -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $wslExe -ArgumentList $argStr -RedirectStandardOutput $consoleLog -RedirectStandardError $consoleErr -WindowStyle Hidden -PassThru
    Log "started build inside WSL: $wslExe $argStr (pid=$($p.Id)); console: $consoleLog; build log: $buildLog"

    $buildDeadline = (Get-Date).AddMinutes($BuildTimeoutMinutes)
    $lastProgress = Get-Date
    $timedOut = $false
    while (-not $p.HasExited) {
        $remaining = ($buildDeadline - (Get-Date)).TotalSeconds
        if ($remaining -le 0) { $timedOut = $true; break }
        $waitMs = [int][Math]::Min(15000, [Math]::Max(1000, $remaining * 1000))
        [void]$p.WaitForExit($waitMs)
        if ((-not $p.HasExited) -and (((Get-Date) - $lastProgress).TotalSeconds -ge 60)) {
            $lastProgress = Get-Date
            $tailLines = (Get-TailText $buildLog 1) -split "`r?`n"
            $tailLine = ''
            if ($tailLines.Count -gt 0) { $tailLine = $tailLines[$tailLines.Count - 1] }
            Log "build running (pid=$($p.Id)): $tailLine"
        }
    }
    if ($timedOut) {
        Log "ERROR: build did not finish within $BuildTimeoutMinutes min; it may still be running inside WSL. Rerun this script later to wait/resume (build script holds an flock)."
        exit 1
    }
    $exitCode = $p.ExitCode
    Log "build process exited with code $exitCode"
    $statusRc = Get-BuildStatusRc
    if ($statusRc -ne 0) {
        $tail = Get-TailText $buildLog 40
        $report = @(
            "TWRP recovery image verification report",
            ("time: " + (Get-Date).ToString('s')),
            "result: VERIFY NOT RUN (build failed)",
            "build process exit code: $exitCode",
            "build status rc: $statusRc",
            "",
            "--- tail of $buildLog ---",
            $tail
        )
        [IO.File]::WriteAllText($reportPath, (($report -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))
        Log "ERROR: build failed (status rc=$statusRc); details written to $reportPath"
        Log "console log tail: $(Get-TailText $consoleLog 10)"
        exit 1
    }
    $image = Get-FinalImagePath
    if (-not $image) {
        Log "ERROR: build reported rc=0 but no final image found (pointer $pointerFile; defaults under $defaultOutDir)"
        exit 1
    }
    Log "build complete: image=$image"
}

# --------------------------------------------------------------------------- phase 4: verify
Log "phase 4/4: offline verification gate"
if (-not (Test-Path -LiteralPath $image)) {
    Log "ERROR: final image not found: $image"
    exit 1
}

$pythonExe = $null
foreach ($cand in @('C:\Program Files\Python313\python.exe')) {
    if (Test-Path -LiteralPath $cand) { $pythonExe = $cand; break }
}
if (-not $pythonExe) {
    $cmd = Get-Command python.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $pythonExe = $cmd.Source }
}
if (-not $pythonExe) {
    $cmd = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { $pythonExe = $cmd.Source }
}
if (-not $pythonExe) { Log "ERROR: python not found for verification"; exit 1 }

$vArgs = "`"$verifyPy`" `"$image`" --refs `"$refsDir`" --devicetree `"$deviceTreeDir`""
Log "running: $pythonExe $vArgs"
$vr = Invoke-ProcessBounded -FileName $pythonExe -Arguments $vArgs -TimeoutSeconds 180
$vout = (ConvertTo-CleanText $vr.StdOut) + (ConvertTo-CleanText $vr.StdErr)

$imgSize = 'missing'
try { if (Test-Path -LiteralPath $image) { $imgSize = (Get-Item -LiteralPath $image).Length } } catch { }
$lines = @()
$lines += "TWRP recovery image verification report"
$lines += ("time: " + (Get-Date).ToString('s'))
$lines += "image: $image"
$lines += "image size: $imgSize"
$lines += "verify_twrp_image.py exit code: $($vr.ExitCode)"
if ($vr.TimedOut) { $lines += "verify timed out: True" }
$lines += ""
$lines += $vout.TrimEnd()
$lines += ""
$verdict = 'FAIL'
if ($vr.ExitCode -eq 0 -and $vout -match 'RESULT: PASS') { $verdict = 'PASS' }
if ($verdict -eq 'PASS') { $lines += "FINAL: PASS" } else { $lines += "FINAL: FAIL" }
$lines += "verdict line: TWRP_VERIFY_$verdict"
[IO.File]::WriteAllText($reportPath, (($lines -join "`r`n") + "`r`n"), (New-Object System.Text.UTF8Encoding($false)))

Log "verification result: $verdict (report: $reportPath)"
if ($verdict -eq 'PASS') {
    Log "=== wsl_after_reboot.ps1 done rc=0 ==="
    exit 0
} else {
    Log "=== wsl_after_reboot.ps1 done rc=1 ==="
    exit 1
}

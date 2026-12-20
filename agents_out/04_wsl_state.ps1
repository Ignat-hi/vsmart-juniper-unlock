# 04_wsl_state.ps1 -- elevated WSL state check + WSL2 import retry
# Must run elevated. Writes agents_out\04_wsl_state.txt (UTF-8, no BOM).
# Raw redirected wsl.exe captures are kept next to it as 04_raw_*.bin (UTF-16LE, no BOM).
# ASCII-only source on purpose (Windows PowerShell 5.1 reads BOM-less .ps1 as ANSI).

$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out'
if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$out = Join-Path $dir '04_wsl_state.txt'

$script:lines = New-Object 'System.Collections.Generic.List[string]'
function Add {
    param([string]$t)
    $script:lines.Add([string]$t)
}
function Add-Head {
    param([string]$t)
    $script:lines.Add('')
    $script:lines.Add('=== ' + $t + ' ===')
}

function Get-Suspicion {
    param([string]$s)
    if ([string]::IsNullOrEmpty($s)) { return 0.0 }
    $bad = 0
    $n = 0
    foreach ($ch in $s.ToCharArray()) {
        $n++
        $c = [int]$ch
        if ($c -eq 0xFFFD) { $bad += 3 }
        elseif ($c -lt 32 -and $c -ne 10 -and $c -ne 13 -and $c -ne 9) { $bad += 1 }
        elseif ($c -ge 0x80 -and $c -le 0x9F) { $bad += 1 }
    }
    return ([double]$bad / [double]$n)
}

function Decode-RawBytes {
    param([byte[]]$Bytes)
    $res = @{ Text = ''; Encoding = 'empty'; Bytes = 0; Hex = ''; Susp = 0.0 }
    if ($null -eq $Bytes -or $Bytes.Length -eq 0) { return $res }
    $res.Bytes = $Bytes.Length
    $hx = New-Object 'System.Collections.Generic.List[string]'
    $hn = [Math]::Min(16, $Bytes.Length)
    for ($i = 0; $i -lt $hn; $i++) { $hx.Add($Bytes[$i].ToString('x2')) }
    $res.Hex = ($hx -join ' ')

    $start = 0
    if ($Bytes.Length -ge 2 -and $Bytes[0] -eq 0xFF -and $Bytes[1] -eq 0xFE) { $start = 2 }
    $len = $Bytes.Length - $start
    $probeLen = [Math]::Min($len, 512)
    $nulls = 0
    for ($i = $start; $i -lt ($start + $probeLen); $i++) { if ($Bytes[$i] -eq 0) { $nulls++ } }

    $cands = @()
    $evenLen = $len - ($len % 2)
    if ($evenLen -gt 0) {
        $u = [Text.Encoding]::Unicode.GetString($Bytes, $start, $evenLen)
        $cands += New-Object psobject -Property @{ Name = 'UTF-16LE'; Text = $u; Susp = (Get-Suspicion $u) }
    }
    if ($nulls -lt 4) {
        $u8 = [Text.Encoding]::UTF8.GetString($Bytes, $start, $len)
        $cands += New-Object psobject -Property @{ Name = 'UTF-8'; Text = $u8; Susp = (Get-Suspicion $u8) }
        $df = [Text.Encoding]::Default.GetString($Bytes, $start, $len)
        $cands += New-Object psobject -Property @{ Name = ('Default(' + [Text.Encoding]::Default.WebName + ')'); Text = $df; Susp = (Get-Suspicion $df) }
    }
    $best = $cands[0]
    foreach ($c in $cands) { if ($c.Susp -lt $best.Susp) { $best = $c } }
    $t = $best.Text
    $t = $t -replace "`0", ''
    $res.Text = $t
    $res.Encoding = $best.Name
    $res.Susp = $best.Susp
    return $res
}

function Invoke-WslRaw {
    param([string]$Key, [string]$WslArgs, [int]$TimeoutSec = 30)
    $raw = Join-Path $dir ('04_raw_' + $Key + '.bin')
    if (Test-Path -LiteralPath $raw) { Remove-Item -LiteralPath $raw -Force -ErrorAction SilentlyContinue }
    $argLine = '/c wsl.exe ' + $WslArgs + ' > "' + $raw + '" 2>&1'
    $p = Start-Process -FilePath 'cmd.exe' -ArgumentList $argLine -WindowStyle Hidden -PassThru
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while (-not $p.HasExited -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 150 }
    $timedOut = $false
    if (-not $p.HasExited) {
        $timedOut = $true
        try { $p.Kill() } catch {}
    }
    $exit = $null
    if (-not $timedOut) { $exit = $p.ExitCode }
    $bytes = @()
    if (Test-Path -LiteralPath $raw) { $bytes = [IO.File]::ReadAllBytes($raw) }
    $dec = Decode-RawBytes -Bytes $bytes

    Add ''
    Add ('--- wsl.exe ' + $WslArgs + ' ---')
    Add ('cmd line: cmd.exe ' + $argLine)
    if ($timedOut) {
        Add ('exit: TIMEOUT (' + $TimeoutSec + 's)')
    } else {
        $desc = [string]$exit
        try {
            $u32 = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$exit), 0)
            $desc = $desc + ' (0x' + $u32.ToString('X8') + ')'
        } catch {}
        Add ('exit: ' + $desc)
    }
    Add ('raw file: ' + $raw + ' | bytes=' + $dec.Bytes + ' | encoding=' + $dec.Encoding + ' | first16=' + $dec.Hex)
    if ([string]::IsNullOrEmpty($dec.Text)) {
        Add '(no output)'
    } else {
        Add 'decoded:'
        Add ($dec.Text.TrimEnd())
    }
    return (New-Object psobject -Property @{ Exit = $exit; TimedOut = $timedOut; Text = $dec.Text; Raw = $raw })
}

function Add-Dir {
    param([string]$Path)
    Add ''
    Add ('--- Get-ChildItem -Force "' + $Path + '" ---')
    if (-not (Test-Path -LiteralPath $Path)) { Add '(missing)'; return }
    try {
        $items = @(Get-ChildItem -LiteralPath $Path -Force -ErrorAction Stop)
        if ($items.Count -eq 0) { Add '(empty)' }
        foreach ($it in $items) {
            $len = '<DIR>'
            if (-not $it.PSIsContainer) { $len = [string]$it.Length }
            Add ('{0,-10} {1} {2,15} {3}' -f $it.Mode, $it.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'), $len, $it.Name)
        }
    } catch {
        Add ('error: ' + $_.Exception.Message)
    }
}

function Add-Lxss {
    param([string]$Label)
    Add ''
    Add ('--- Lxss registry HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss (' + $Label + ') ---')
    $k = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
    if (-not (Test-Path -LiteralPath $k)) { Add 'Lxss key missing'; return }
    try {
        $rootProps = Get-ItemProperty -LiteralPath $k -ErrorAction SilentlyContinue
        if ($null -ne $rootProps) {
            $dv = $rootProps.DefaultVersion
            if ($null -ne $dv) { Add ('DefaultVersion=' + $dv) }
            $dd = $rootProps.DefaultDistro
            foreach ($pr in $rootProps.PSObject.Properties) {
                if ($pr.Name -like 'Default*') { Add ('root prop: ' + $pr.Name + '=' + $pr.Value) }
            }
        }
    } catch {}
    $subs = @(Get-ChildItem -LiteralPath $k -ErrorAction SilentlyContinue)
    if ($subs.Count -eq 0) { Add '(no distro subkeys)' }
    foreach ($sub in $subs) {
        try {
            $p = Get-ItemProperty -LiteralPath $sub.PSPath -ErrorAction Stop
            $dn = $p.DistributionName
            if ($null -eq $dn) { $dn = $p.DistroName }
            $line = 'Key=' + $sub.PSChildName + ' | DistributionName=' + $dn + ' | Version=' + $p.Version + ' | BasePath=' + $p.BasePath
            if ($null -ne $p.Flags) { $line = $line + ' | Flags=' + $p.Flags }
            if ($null -ne $p.DefaultUid) { $line = $line + ' | DefaultUid=' + $p.DefaultUid }
            if ($null -ne $p.VhdFileName) { $line = $line + ' | VhdFileName=' + $p.VhdFileName }
            if ($null -ne $p.Modern) { $line = $line + ' | Modern=' + $p.Modern }
            if ($null -ne $p.Flavor) { $line = $line + ' | Flavor=' + $p.Flavor }
            if ($null -ne $p.OsVersion) { $line = $line + ' | OsVersion=' + $p.OsVersion }
            if ($null -ne $p.State) { $line = $line + ' | State=' + $p.State }
            Add $line
        } catch {
            Add ('Key=' + $sub.PSChildName + ' | read error: ' + $_.Exception.Message)
        }
    }
}

try {
    # ---- header: admin check + whoami ----
    $me = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($me)
    $isAdmin = $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    Add '04_wsl_state report'
    Add ('timestamp: ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + ' (local)')
    Add ('IsAdmin: ' + $isAdmin)
    Add ('whoami: ' + $me.Name)
    try {
        $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
        Add ('OS: ' + $os.Caption + ' | Version ' + $os.Version + ' | Build ' + $os.BuildNumber)
        Add ('LastBootUpTime: ' + $os.LastBootUpTime)
    } catch { Add ('OS query error: ' + $_.Exception.Message) }

    # ---- 1. optional features (one call each) ----
    Add-Head '1. Windows optional features (Get-WindowsOptionalFeature -Online, one call per feature)'
    $features = @('Microsoft-Windows-Subsystem-Linux', 'VirtualMachinePlatform', 'HypervisorPlatform', 'Microsoft-Hyper-V-All', 'Microsoft-Hyper-V-Hypervisor')
    foreach ($f in $features) {
        try {
            $r = Get-WindowsOptionalFeature -Online -FeatureName $f -ErrorAction Stop
            Add ('{0} | State={1} | RestartNeeded={2} | FeatureName={3}' -f $f, $r.State, $r.RestartNeeded, $r.FeatureName)
        } catch {
            Add ('{0} | ERROR: {1}' -f $f, $_.Exception.Message)
        }
    }

    # ---- 2. services ----
    Add-Head '2. Services'
    $svcNames = @('WslService', 'LxssManager', 'hns', 'vmcompute', 'storvsp', 'vhdmp', 'vdrvroot')
    foreach ($n in $svcNames) {
        $s = Get-Service -Name $n -ErrorAction SilentlyContinue
        if ($null -eq $s) {
            Add ('{0} | NOT FOUND' -f $n)
        } else {
            $st = '?'
            try { $st = [string]$s.StartType } catch { $st = '?' }
            Add ('{0} | Status={1} | StartType={2}' -f $s.Name, $s.Status, $st)
        }
    }
    Add ''
    Add '--- sc qc WslService ---'
    try { Add (((& sc.exe qc WslService 2>&1) | Out-String).Trim()) } catch { Add ('sc error: ' + $_.Exception.Message) }
    Add ''
    Add '--- sc query vhdmp ---'
    try { Add (((& sc.exe query vhdmp 2>&1) | Out-String).Trim()) } catch { Add ('sc error: ' + $_.Exception.Message) }
    Add ''
    Add '--- sc query vdrvroot ---'
    try { Add (((& sc.exe query vdrvroot 2>&1) | Out-String).Trim()) } catch { Add ('sc error: ' + $_.Exception.Message) }

    # ---- 3. wsl.exe output, raw-redirected + decoded ----
    Add-Head '3. wsl.exe output (cmd /c redirect to raw file, decoded UTF-16LE; falls back to UTF-8/Default if garbled)'
    Add ('PATH wsl.exe resolution (Get-Command -All):')
    try {
        $cmds = @(Get-Command wsl.exe -All -ErrorAction SilentlyContinue)
        foreach ($c in $cmds) { Add ('  ' + $c.CommandType + ' | ' + $c.Source + ' | Version=' + $c.Version) }
    } catch { Add ('  Get-Command error: ' + $_.Exception.Message) }
    try {
        $w = @(& where.exe wsl.exe 2>&1)
        Add ('where.exe wsl.exe: ' + ($w -join ' ; '))
    } catch { Add ('where.exe error: ' + $_.Exception.Message) }

    $v1 = Invoke-WslRaw -Key 'version' -WslArgs '--version' -TimeoutSec 30
    $v2 = Invoke-WslRaw -Key 'status' -WslArgs '--status' -TimeoutSec 30
    $v3 = Invoke-WslRaw -Key 'list_before' -WslArgs '-l -v' -TimeoutSec 30
    Add-Lxss 'before import'

    # ---- 4. E:\wsl and PSDrive E ----
    Add-Head '4. E:\wsl, E:\wsl\rootfs, Get-PSDrive E'
    Add-Dir 'E:\wsl'
    Add-Dir 'E:\wsl\rootfs'
    Add ''
    Add '--- Get-PSDrive -Name E ---'
    try {
        $drv = Get-PSDrive -Name E -ErrorAction Stop
        Add ('Name=' + $drv.Name + ' | Root=' + $drv.Root + ' | Used=' + $drv.Used + ' (' + [Math]::Round($drv.Used / 1GB, 2) + ' GB) | Free=' + $drv.Free + ' (' + [Math]::Round($drv.Free / 1GB, 2) + ' GB)')
    } catch { Add ('error: ' + $_.Exception.Message) }

    # ---- 5. WSL2 import retry ----
    Add-Head '5. WSL2 import retry'
    $instDir = 'E:\wsl\Ubuntu2204'
    $tarPath = 'E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz'
    $existedBefore = Test-Path -LiteralPath $instDir
    Add ('install dir ' + $instDir + ' exists before: ' + $existedBefore)
    Add ('rootfs tarball exists: ' + (Test-Path -LiteralPath $tarPath))
    if (-not $existedBefore) {
        try {
            New-Item -ItemType Directory -Force -Path $instDir -ErrorAction Stop | Out-Null
            Add 'created install dir'
        } catch { Add ('mkdir error: ' + $_.Exception.Message) }
    }
    $imp = Invoke-WslRaw -Key 'import' -WslArgs ('--import Ubuntu2204 ' + $instDir + ' ' + $tarPath + ' --version 2') -TimeoutSec 300
    Add ('IMPORT_RESULT: timedOut=' + $imp.TimedOut + ' exit=' + $imp.Exit)
    Add ''
    Add '--- wsl -l -v after import ---'
    $v4 = Invoke-WslRaw -Key 'list_after' -WslArgs '-l -v' -TimeoutSec 30
    Add-Dir $instDir
    Add-Lxss 'after import'

    # ---- 6. .wslconfig, WindowsApps aliases, Appx ----
    Add-Head '6. .wslconfig, WindowsApps wsl*, Appx package'
    $wslcfg = Join-Path $env:USERPROFILE '.wslconfig'
    Add ('USERPROFILE=' + $env:USERPROFILE)
    Add ('LOCALAPPDATA=' + $env:LOCALAPPDATA)
    Add ('path .wslconfig=' + $wslcfg + ' exists=' + (Test-Path -LiteralPath $wslcfg))
    if (Test-Path -LiteralPath $wslcfg) {
        Add '--- .wslconfig content ---'
        try { Add ((Get-Content -LiteralPath $wslcfg -Raw -ErrorAction Stop).Trim()) } catch { Add ('read error: ' + $_.Exception.Message) }
    }
    Add ''
    Add '--- WindowsApps wsl* ---'
    try {
        $wa = @(Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps') -Filter 'wsl*' -Force -ErrorAction Stop)
        if ($wa.Count -eq 0) { Add '(none)' }
        foreach ($it in $wa) {
            Add ('Name=' + $it.Name + ' | Length=' + $it.Length + ' | LastWriteTime=' + $it.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss') + ' | Attributes=' + $it.Attributes + ' | LinkType=' + $it.LinkType + ' | Target=' + (@($it.Target) -join ','))
        }
    } catch { Add ('error: ' + $_.Exception.Message) }
    Add ''
    Add '--- C:\Windows\System32\wsl.exe ---'
    try {
        $s32 = Get-Item -LiteralPath 'C:\Windows\System32\wsl.exe' -ErrorAction Stop
        Add ('Length=' + $s32.Length + ' | LastWriteTime=' + $s32.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss') + ' | FileVersion=' + $s32.VersionInfo.FileVersion + ' | ProductVersion=' + $s32.VersionInfo.ProductVersion)
    } catch { Add ('error: ' + $_.Exception.Message) }
    Add ''
    Add '--- C:\Program Files\WSL (top level) ---'
    try {
        if (Test-Path -LiteralPath 'C:\Program Files\WSL') {
            $items = @(Get-ChildItem -LiteralPath 'C:\Program Files\WSL' -Force -ErrorAction Stop)
            foreach ($it in $items) {
                $len = '<DIR>'
                if (-not $it.PSIsContainer) { $len = [string]$it.Length }
                Add ('{0,-10} {1} {2,12} {3}' -f $it.Mode, $it.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss'), $len, $it.Name)
            }
            $wp = Join-Path 'C:\Program Files\WSL' 'wsl.exe'
            if (Test-Path -LiteralPath $wp) {
                $wi = Get-Item -LiteralPath $wp
                Add ('ProgramFiles wsl.exe: Length=' + $wi.Length + ' | LastWriteTime=' + $wi.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss') + ' | FileVersion=' + $wi.VersionInfo.FileVersion + ' | ProductVersion=' + $wi.VersionInfo.ProductVersion)
            }
        } else { Add '(missing)' }
    } catch { Add ('error: ' + $_.Exception.Message) }
    Add ''
    Add '--- Get-AppxPackage -Name *WindowsSubsystemForLinux* ---'
    try {
        $appx = @(Get-AppxPackage -Name '*WindowsSubsystemForLinux*' -ErrorAction Stop)
        if ($appx.Count -eq 0) { Add '(none for current user)' }
        foreach ($a in $appx) {
            Add ('Name=' + $a.Name + ' | Version=' + $a.Version + ' | Status=' + $a.Status + ' | Architecture=' + $a.Architecture)
            Add ('  InstallLocation=' + $a.InstallLocation)
            Add ('  Publisher=' + $a.Publisher + ' | PackageFullName=' + $a.PackageFullName)
        }
    } catch { Add ('Appx error: ' + $_.Exception.Message) }
    Add ''
    Add '--- Get-AppxPackage -AllUsers -Name *WindowsSubsystemForLinux* ---'
    try {
        $appxA = @(Get-AppxPackage -AllUsers -Name '*WindowsSubsystemForLinux*' -ErrorAction SilentlyContinue)
        if ($appxA.Count -eq 0) { Add '(none for all users)' }
        foreach ($a in $appxA) {
            $users = ''
            try { $users = (@($a.PackageUserInformation | ForEach-Object { $_.UserSecurityId.Sid + ':' + $_.InstallState }) -join ', ') } catch {}
            Add ('Name=' + $a.Name + ' | Version=' + $a.Version + ' | Status=' + $a.Status + ' | InstallLocation=' + $a.InstallLocation + ' | users=' + $users)
        }
    } catch { Add ('Appx -AllUsers error: ' + $_.Exception.Message) }
} catch {
    Add ('FATAL: ' + $_.Exception.ToString())
}

Add ''
Add ('=== DONE ' + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + ' ===')
$text = ($script:lines -join "`r`n") + "`r`n"
[IO.File]::WriteAllText($out, $text, (New-Object System.Text.UTF8Encoding($false)))

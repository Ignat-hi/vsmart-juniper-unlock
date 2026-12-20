# 03_pnp_forensics.ps1
# Elevated READ-ONLY forensics for vdrvroot / vhdmp / FsDepends PnP state.
# No registry writes, no service start/stop, no pnputil add/remove/restart, no IOCTLs.

$IsAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
$CurrentIdentity = [Security.Principal.WindowsIdentity]::GetCurrent()

$ErrorActionPreference = 'Continue'
$ScriptDir = $PSScriptRoot
if (-not $ScriptDir) { $ScriptDir = 'C:\Users\Ignat\Downloads\Experiment\vsmart\agents_out' }
$ReportPath = Join-Path $ScriptDir '03_pnp_forensics.txt'
$Utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Out {
    param([AllowNull()][string]$Text = '')
    [IO.File]::AppendAllText($ReportPath, ($Text + "`r`n"), $Utf8)
}

function Write-Block {
    param([AllowNull()][string]$Text = '')
    if ($null -eq $Text) { $Text = '' }
    $norm = ($Text -replace "`r`n", "`n") -replace "`r", "`n"
    [IO.File]::AppendAllText($ReportPath, ($norm + "`n"), $Utf8)
}

function Write-Section {
    param([string]$Title)
    Write-Out ''
    Write-Out ('=' * 90)
    Write-Out ("=== {0} ===" -f $Title)
    Write-Out ('=' * 90)
}

[IO.File]::WriteAllText($ReportPath, '', $Utf8)
Write-Out '03_pnp_forensics.txt - elevated READ-ONLY PnP forensics (vdrvroot / vhdmp / FsDepends)'
Write-Out ("GeneratedLocal: {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff zzz'))
Write-Out ("ComputerName: {0}" -f $env:COMPUTERNAME)
Write-Out ("WindowsIdentity.Name: {0}" -f $CurrentIdentity.Name)
Write-Out ("WindowsIdentity.User: {0}" -f $(if ($CurrentIdentity.User) { $CurrentIdentity.User.Value } else { 'n/a' }))
Write-Out ("WindowsIdentity.AuthenticationType: {0}" -f $CurrentIdentity.AuthenticationType)
Write-Out ("WindowsIdentity.IsSystem: {0}" -f $CurrentIdentity.IsSystem)
Write-Out ("IsAdmin: {0}" -f $IsAdmin)
Write-Out ("Is64BitProcess: {0}; Is64BitOS: {1}" -f [Environment]::Is64BitProcess, [Environment]::Is64BitOperatingSystem)
Write-Out ("PSVersion: {0}; PSEdition: {1}" -f $PSVersionTable.PSVersion.ToString(), $PSVersionTable.PSEdition)
Write-Out ("OSVersion: {0}" -f [Environment]::OSVersion.VersionString)
Write-Out ("ReportPath: {0}" -f $ReportPath)

if (-not $IsAdmin) {
    Write-Out 'FATAL: Not running elevated as administrator. No forensics collected. Exiting.'
    exit 1
}

try {
    $cv = Get-ItemProperty -LiteralPath 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion' -ErrorAction Stop
    Write-Out ("WindowsProductName={0} DisplayVersion={1} CurrentBuild={2} UBR={3} BuildLabEx={4}" -f $cv.ProductName, $cv.DisplayVersion, $cv.CurrentBuild, $cv.UBR, $cv.BuildLabEx)
} catch {
    Write-Out ("[os-info-error] {0}" -f $_.Exception.Message)
}

trap {
    $m = "FATAL_UNHANDLED: $($_.Exception.Message)`r`n$($_.ScriptStackTrace)"
    try { Write-Out $m } catch { [IO.File]::AppendAllText($ReportPath, ($m + "`r`n"), $Utf8) }
    exit 1
}

$script:ConsoleEnc = $null
try { $script:ConsoleEnc = [Console]::OutputEncoding } catch { }
if (-not $script:ConsoleEnc) {
    try { $script:ConsoleEnc = [Text.Encoding]::GetEncoding([Globalization.CultureInfo]::CurrentCulture.TextInfo.OEMCodePage) } catch { }
}
if (-not $script:ConsoleEnc) { $script:ConsoleEnc = [Text.Encoding]::Default }

function Get-SystemTool {
    param([string]$Name)
    $p = Join-Path $env:SystemRoot (Join-Path 'System32' $Name)
    if (-not [Environment]::Is64BitProcess) {
        $alt = Join-Path $env:SystemRoot (Join-Path 'Sysnative' $Name)
        if (Test-Path -LiteralPath $alt) { return $alt }
    }
    return $p
}

$script:RegExe = Get-SystemTool 'reg.exe'
$script:PnPUtil = Get-SystemTool 'pnputil.exe'
$script:ScExe = Get-SystemTool 'sc.exe'
$script:Fltmc = Get-SystemTool 'fltmc.exe'
$script:Wevtutil = Get-SystemTool 'wevtutil.exe'

function Invoke-Bounded {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [string]$Arguments = '',
        [int]$TimeoutSec = 60
    )
    $result = [pscustomobject]@{ ExitCode = $null; TimedOut = $false; StdOut = ''; StdErr = ''; Error = $null; ElapsedMs = 0 }
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $p = $null
    try {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $FilePath
        $psi.Arguments = $Arguments
        $psi.UseShellExecute = $false
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.CreateNoWindow = $true
        $psi.WindowStyle = [System.Diagnostics.ProcessWindowStyle]::Hidden
        try { $psi.StandardOutputEncoding = $script:ConsoleEnc } catch { }
        try { $psi.StandardErrorEncoding = $script:ConsoleEnc } catch { }
        $p = New-Object System.Diagnostics.Process
        $p.StartInfo = $psi
        [void]$p.Start()
        $outTask = $p.StandardOutput.ReadToEndAsync()
        $errTask = $p.StandardError.ReadToEndAsync()
        $exited = $p.WaitForExit($TimeoutSec * 1000)
        if (-not $exited) {
            $result.TimedOut = $true
            try { $p.Kill() } catch { }
            try { [void]$p.WaitForExit(5000) } catch { }
        }
        try { if ($outTask.Wait(5000)) { $result.StdOut = [string]$outTask.Result } } catch { $result.Error = "outTask: $($_.Exception.Message)" }
        try { if ($errTask.Wait(5000)) { $result.StdErr = [string]$errTask.Result } } catch { $result.Error = "errTask: $($_.Exception.Message)" }
        if ($exited) {
            try { $result.ExitCode = $p.ExitCode } catch { }
        }
    } catch {
        $result.Error = $_.Exception.Message
    } finally {
        if ($p) { try { $p.Dispose() } catch { } }
    }
    $sw.Stop()
    $result.ElapsedMs = [int]$sw.ElapsedMilliseconds
    return $result
}

function Limit-Text {
    param([AllowNull()][string]$Text, [int]$MaxLines = 0, [int]$MaxLineLen = 1200)
    if ($null -eq $Text) { return '' }
    $Text = $Text.TrimEnd()
    if (-not $Text) { return '' }
    $lines = @($Text -split "`r?`n")
    $take = $lines.Count
    if ($MaxLines -gt 0 -and $take -gt $MaxLines) { $take = $MaxLines }
    $out = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $take; $i++) {
        $ln = [string]$lines[$i]
        if ($ln.Length -gt $MaxLineLen) { $ln = $ln.Substring(0, $MaxLineLen) + ' ...[line truncated]' }
        $out.Add($ln)
    }
    if ($MaxLines -gt 0 -and $lines.Count -gt $MaxLines) {
        $out.Add(("[TRUNCATED: showed {0} of {1} lines]" -f $MaxLines, $lines.Count))
    }
    return ($out -join "`n")
}

function Write-CmdResult {
    param(
        [string]$Title,
        [string]$FilePath,
        [string]$Arguments = '',
        [int]$TimeoutSec = 60,
        [int]$MaxLines = 0,
        [int]$MaxLineLen = 1200
    )
    Write-Out ''
    Write-Out ("--- {0} ---" -f $Title)
    Write-Out ("CMD: `"{0}`" {1}" -f $FilePath, $Arguments)
    $r = Invoke-Bounded -FilePath $FilePath -Arguments $Arguments -TimeoutSec $TimeoutSec
    $ec = if ($null -eq $r.ExitCode) { 'NULL' } else { [string]$r.ExitCode }
    Write-Out ("EXIT={0} TIMED_OUT={1} ELAPSED_MS={2}" -f $ec, $r.TimedOut, $r.ElapsedMs)
    if ($r.Error) { Write-Out ("[runner-error] {0}" -f $r.Error) }
    $stdout = Limit-Text -Text $r.StdOut -MaxLines $MaxLines -MaxLineLen $MaxLineLen
    $stderr = Limit-Text -Text $r.StdErr -MaxLines $MaxLines -MaxLineLen $MaxLineLen
    if ($stdout) { Write-Block $stdout }
    if ($stderr) { Write-Out '[stderr]'; Write-Block $stderr }
    if (-not $stdout -and -not $stderr) { Write-Out '(no output)' }
    return $r
}

function Write-RegQuery {
    param([string]$Key, [string]$Extra = '', [int]$TimeoutSec = 60, [int]$MaxLines = 0)
    $argStr = 'query "{0}"' -f $Key
    if ($Extra) { $argStr = $argStr + ' ' + $Extra }
    return (Write-CmdResult -Title ("reg " + $argStr) -FilePath $script:RegExe -Arguments $argStr -TimeoutSec $TimeoutSec -MaxLines $MaxLines)
}

function Write-FileInfo {
    param([string]$Path, [string]$Label = '')
    if ($Label) { Write-Out ("--- {0}: {1} ---" -f $Label, $Path) } else { Write-Out ("--- {0} ---" -f $Path) }
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Out 'Exists=False'
        return
    }
    try {
        $fi = Get-Item -LiteralPath $Path -Force
        Write-Out ("Exists=True Length={0} Created={1} Modified={2}" -f $fi.Length, $fi.CreationTime.ToString('yyyy-MM-dd HH:mm:ss.fff'), $fi.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss.fff'))
        $vi = $fi.VersionInfo
        Write-Out ("FileVersion={0} ProductVersion={1} FileDescription={2} CompanyName={3} OriginalFilename={4} InternalName={5}" -f $vi.FileVersion, $vi.ProductVersion, $vi.FileDescription, $vi.CompanyName, $vi.OriginalFilename, $vi.InternalName)
        $h = Get-FileHash -Path $Path -Algorithm SHA256 -ErrorAction Stop
        Write-Out ("SHA256={0}" -f $h.Hash)
        $sig = Get-AuthenticodeSignature -FilePath $Path -ErrorAction SilentlyContinue
        if ($sig) {
            $signer = if ($sig.SignerCertificate) { $sig.SignerCertificate.Subject } else { '' }
            Write-Out ("SignatureStatus={0} Signer={1}" -f $sig.Status, $signer)
        }
    } catch {
        Write-Out ("[file-info-error] {0}" -f $_.Exception.Message)
    }
}

function Get-RegKeyNames64 {
    param([string]$SubKeyPath, [string]$Pattern)
    $result = New-Object System.Collections.Generic.List[string]
    $base = $null
    $k = $null
    try {
        $base = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, [Microsoft.Win32.RegistryView]::Registry64)
        $k = $base.OpenSubKey($SubKeyPath, $false)
        if ($k) {
            foreach ($n in $k.GetSubKeyNames()) {
                if ($n -match $Pattern) { [void]$result.Add($n) }
            }
        }
    } catch {
        Write-Out ("[reg-list-error] {0}: {1}" -f $SubKeyPath, $_.Exception.Message)
    } finally {
        if ($k) { try { $k.Close() } catch { } }
        if ($base) { try { $base.Close() } catch { } }
    }
    return @($result)
}

function Get-ContextBlocks {
    param([int[]]$Indices, [int]$LineCount, [int]$Radius = 8)
    $blocks = New-Object System.Collections.ArrayList
    foreach ($idx in ($Indices | Sort-Object -Unique)) {
        $st = [Math]::Max(0, $idx - $Radius)
        $en = [Math]::Min($LineCount - 1, $idx + $Radius)
        if ($blocks.Count -gt 0) {
            $last = $blocks[$blocks.Count - 1]
            if ($st -le ($last.End + 1)) {
                if ($en -gt $last.End) { $last.End = $en }
            } else {
                [void]$blocks.Add([pscustomobject]@{ Start = $st; End = $en })
            }
        } else {
            [void]$blocks.Add([pscustomobject]@{ Start = $st; End = $en })
        }
    }
    return @($blocks)
}

# ---------------------------------------------------------------------------
Write-Section '0. Elevated identity proof (whoami /all)'
$null = Write-CmdResult -Title 'whoami /all' -FilePath (Get-SystemTool 'whoami.exe') -Arguments '/all' -TimeoutSec 20 -MaxLines 120

# ---------------------------------------------------------------------------
Write-Section '1. Driver store inventory (pnputil /enum-drivers)'
$pnpAll = Write-CmdResult -Title 'pnputil /enum-drivers (ALL raw output)' -FilePath $script:PnPUtil -Arguments '/enum-drivers' -TimeoutSec 60
if ($pnpAll.StdOut) {
    $norm = ($pnpAll.StdOut -replace "`r`n", "`n") -replace "`r", "`n"
    $blocks = @([regex]::Split($norm, "`n[ \t]*`n") | Where-Object { $_.Trim().Length -gt 0 })
    $pubCount = ([regex]::Matches($norm, '(?im)^Published Name:\s+(\S+)')).Count
    $hitBlocks = @($blocks | Where-Object { $_ -match '(?i)vhdmp|vdrvroot|MsVhdHba|8e7bd593' })
    Write-Out ("[parse] driver-record blocks={0}; PublishedName lines={1}; matching blocks={2}" -f $blocks.Count, $pubCount, $hitBlocks.Count)
    Write-Out '[note] pnputil /enum-drivers enumerates 3rd-party (OEM) driver packages only; inbox vhdmp.inf is not expected to appear here.'
    foreach ($b in $hitBlocks) {
        Write-Out '--- matching pnputil /enum-drivers record ---'
        Write-Block $b
    }
}

Write-Section '1b. INF files on disk and oem*.inf references'
$vhdInf = Join-Path $env:SystemRoot 'INF\vhdmp.inf'
Write-FileInfo -Path $vhdInf -Label 'INF'
if (Test-Path -LiteralPath $vhdInf) {
    try {
        $rawInf = Get-Content -LiteralPath $vhdInf -Raw -ErrorAction Stop
        Write-Out '--- vhdmp.inf full contents ---'
        Write-Block (Limit-Text -Text $rawInf -MaxLines 400)
    } catch {
        Write-Out ("[vhdmp.inf-read-error] {0}" -f $_.Exception.Message)
    }
    Write-Out '--- Select-String on C:\Windows\INF\vhdmp.inf (pattern vhdmp|vdrvroot|MsVhdHba|8e7bd593, context 2) ---'
    try {
        $ms = @(Select-String -Path $vhdInf -Pattern 'vhdmp|vdrvroot|MsVhdHba|8e7bd593' -Context 2,2 -ErrorAction Stop)
        foreach ($x in $ms) {
            Write-Out ("line {0}: {1}" -f $x.LineNumber, $x.Line)
            foreach ($pre in $x.Context.PreContext) { Write-Out ("  pre: {0}" -f $pre) }
            foreach ($post in $x.Context.PostContext) { Write-Out ("  post: {0}" -f $post) }
        }
    } catch {
        Write-Out ("[select-string-error] {0}" -f $_.Exception.Message)
    }
}

Write-Out ''
Write-Out '--- oem*.inf files mentioning vhdmp|vdrvroot|MsVhdHba|8e7bd593 ---'
$infDir = Join-Path $env:SystemRoot 'INF'
$oemFiles = @(Get-ChildItem -Path (Join-Path $infDir 'oem*.inf') -File -ErrorAction SilentlyContinue)
Write-Out ("oem*.inf file count: {0}" -f $oemFiles.Count)
$oemLines = New-Object System.Collections.Generic.List[string]
$oemMatchLinesShown = 0
foreach ($of in $oemFiles) {
    try {
        $ms = @(Select-String -Path $of.FullName -Pattern 'vhdmp|vdrvroot|MsVhdHba|8e7bd593' -ErrorAction Stop)
        if ($ms.Count -gt 0) {
            [void]$oemLines.Add(("FILE: {0} (matches={1})" -f $of.FullName, $ms.Count))
            foreach ($x in $ms) {
                if ($oemMatchLinesShown -lt 200) {
                    [void]$oemLines.Add(("  line {0}: {1}" -f $x.LineNumber, $x.Line))
                    $oemMatchLinesShown++
                }
            }
        }
    } catch {
        [void]$oemLines.Add(("[error] {0}: {1}" -f $of.FullName, $_.Exception.Message))
    }
}
if ($oemLines.Count -eq 0) {
    Write-Out '(no matches in oem*.inf)'
} else {
    Write-Block ($oemLines -join "`n")
    Write-Out ("[oem match lines shown: {0}; cap 200]" -f $oemMatchLinesShown)
}

# ---------------------------------------------------------------------------
Write-Section '2. Registry: Services and Enum queries'
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot' -Extra '/s' -TimeoutSec 60 -MaxLines 1000
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Services\vhdmp' -Extra '/s' -TimeoutSec 60 -MaxLines 1000
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Services\FsDepends' -Extra '/s' -TimeoutSec 60 -MaxLines 600
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Services\vdrvroot\Enum' -Extra '/s' -TimeoutSec 30 -MaxLines 300
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -Extra '/s' -TimeoutSec 30 -MaxLines 300
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT' -Extra '/s' -TimeoutSec 45 -MaxLines 1000
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum\ROOT\MSVHDHBA' -Extra '/s' -TimeoutSec 30 -MaxLines 400
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum\ROOT' -Extra '' -TimeoutSec 45 -MaxLines 500
Write-Out ''
Write-Out '--- Recursive Enum searches (reg query ... /f ... /s, output capped at 80 lines each) ---'
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum' -Extra '/f MsVhdHba /s' -TimeoutSec 60 -MaxLines 80
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum' -Extra '/f 8e7bd593 /s' -TimeoutSec 60 -MaxLines 80
$null = Write-RegQuery -Key 'HKLM\SYSTEM\CurrentControlSet\Enum' -Extra '/f vhdmp /s' -TimeoutSec 60 -MaxLines 80

# ---------------------------------------------------------------------------
Write-Section '3. Driver binaries and DriverStore FileRepository'
Write-FileInfo -Path (Join-Path $env:SystemRoot 'System32\drivers\vdrvroot.sys') -Label 'Driver binary'
Write-FileInfo -Path (Join-Path $env:SystemRoot 'System32\drivers\vhdmp.sys') -Label 'Driver binary'
Write-FileInfo -Path (Join-Path $env:SystemRoot 'System32\drivers\FsDepends.sys') -Label 'Driver binary'

$repo = Join-Path $env:SystemRoot 'System32\DriverStore\FileRepository'
Write-Out ''
Write-Out ("FileRepository={0} Exists={1}" -f $repo, (Test-Path -LiteralPath $repo))
$dsDirs = New-Object System.Collections.ArrayList
foreach ($pat in @('vhdmp.inf*', '*vdrvroot*', '*vhdmp*')) {
    $found = @(Get-ChildItem -Path $repo -Directory -Filter $pat -ErrorAction SilentlyContinue)
    Write-Out ("DriverStore filter '{0}': {1} directorie(s)" -f $pat, $found.Count)
    foreach ($d in $found) {
        if (-not (@($dsDirs | ForEach-Object { $_.FullName }) -contains $d.FullName)) { [void]$dsDirs.Add($d) }
    }
}
foreach ($known in @('vhdmp.inf_amd64_fa1eced90c759b09', 'vhdmp.inf_amd64_b8aaefd6be99c41d')) {
    Write-Out ("Known dir {0}: Exists={1}" -f $known, (Test-Path -LiteralPath (Join-Path $repo $known)))
}

$sysVhdmp = Join-Path $env:SystemRoot 'System32\drivers\vhdmp.sys'
$sysVhdmpHash = $null
if (Test-Path -LiteralPath $sysVhdmp) {
    try { $sysVhdmpHash = (Get-FileHash -Path $sysVhdmp -Algorithm SHA256 -ErrorAction Stop).Hash } catch { }
}
Write-Out ("System32 vhdmp.sys SHA256: {0}" -f $(if ($sysVhdmpHash) { $sysVhdmpHash } else { 'n/a' }))
Write-Out ("Matching DriverStore dirs total: {0}" -f $dsDirs.Count)
foreach ($d in ($dsDirs | Sort-Object FullName)) {
    Write-Out ''
    Write-Out ("--- DriverStore dir: {0} ---" -f $d.FullName)
    Write-Out ("Created={0} Modified={1}" -f $d.CreationTime.ToString('yyyy-MM-dd HH:mm:ss.fff'), $d.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss.fff'))
    $files = @(Get-ChildItem -Path $d.FullName -Recurse -File -ErrorAction SilentlyContinue | Sort-Object FullName)
    Write-Out ("Files={0}" -f $files.Count)
    foreach ($f in $files) {
        $rel = $f.FullName
        if ($rel.StartsWith($d.FullName)) { $rel = $rel.Substring($d.FullName.Length).TrimStart('\') }
        Write-Out ("  file: {0}  Length={1}  Modified={2}" -f $rel, $f.Length, $f.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss.fff'))
        if ($f.Extension -match '(?i)^\.(sys|inf|dll|exe)$') {
            try {
                $vi = $f.VersionInfo
                Write-Out ("    Version: FileVersion={0} ProductVersion={1} Company={2} Description={3}" -f $vi.FileVersion, $vi.ProductVersion, $vi.CompanyName, $vi.FileDescription)
            } catch { }
            try {
                $fh = Get-FileHash -Path $f.FullName -Algorithm SHA256 -ErrorAction Stop
                $extra = ''
                if ($f.Name -ieq 'vhdmp.sys' -and $sysVhdmpHash) {
                    $extra = "  MatchesSystem32DriversVhdmpSys=" + ($fh.Hash -eq $sysVhdmpHash)
                }
                Write-Out ("    SHA256={0}{1}" -f $fh.Hash, $extra)
            } catch {
                Write-Out ("    [hash-error] {0}" -f $_.Exception.Message)
            }
        }
    }
}

# ---------------------------------------------------------------------------
Write-Section '4. Registry: HKLM\DRIVERS\DriverDatabase'
$null = Write-RegQuery -Key 'HKLM\DRIVERS\DriverDatabase\DriverInfFiles' -Extra '/f vhdmp /s' -TimeoutSec 60 -MaxLines 200
$null = Write-RegQuery -Key 'HKLM\DRIVERS\DriverDatabase\DriverPackages' -Extra '/f vhdmp /s' -TimeoutSec 60 -MaxLines 300

$infNames = @(Get-RegKeyNames64 -SubKeyPath 'DRIVERS\DriverDatabase\DriverInfFiles' -Pattern '(?i)vhdmp')
$pkgNames = @(Get-RegKeyNames64 -SubKeyPath 'DRIVERS\DriverDatabase\DriverPackages' -Pattern '(?i)vhdmp|vdrvroot')
Write-Out ''
Write-Out ("DriverInfFiles child keys matching vhdmp: {0} -> {1}" -f $infNames.Count, ($infNames -join ', '))
foreach ($n in $infNames) {
    $null = Write-RegQuery -Key ("HKLM\DRIVERS\DriverDatabase\DriverInfFiles\{0}" -f $n) -Extra '/s' -TimeoutSec 30 -MaxLines 200
}
Write-Out ("DriverPackages child keys matching vhdmp|vdrvroot: {0} -> {1}" -f $pkgNames.Count, ($pkgNames -join ', '))
foreach ($n in $pkgNames) {
    $null = Write-RegQuery -Key ("HKLM\DRIVERS\DriverDatabase\DriverPackages\{0}" -f $n) -Extra '/s' -TimeoutSec 30 -MaxLines 250
}

# Comparison probes: is absence of vhdmp in DriverDatabase specific, or true for other inbox drivers?
$infAllNames = @(Get-RegKeyNames64 -SubKeyPath 'DRIVERS\DriverDatabase\DriverInfFiles' -Pattern '.')
$pkgAllNames = @(Get-RegKeyNames64 -SubKeyPath 'DRIVERS\DriverDatabase\DriverPackages' -Pattern '.')
Write-Out ''
Write-Out ("DriverInfFiles total child keys: {0}; DriverPackages total child keys: {1}" -f $infAllNames.Count, $pkgAllNames.Count)
foreach ($probe in @('vhdmp.inf', 'vdrvroot.inf', 'pci.inf', 'uaspstor.inf', 'disk.inf', 'volume.inf', '61883.inf')) {
    $inInf = $infAllNames -contains $probe
    $base = $probe + '_'
    $pkgs = @($pkgAllNames | Where-Object { $_.StartsWith($base, [StringComparison]::OrdinalIgnoreCase) })
    Write-Out ("  DriverDatabase probe {0}: DriverInfFiles={1}; DriverPackages={2} [{3}]" -f $probe, $inInf, $pkgs.Count, ($pkgs -join ', '))
}
$repoProbe = Join-Path $env:SystemRoot 'System32\DriverStore\FileRepository'
foreach ($probe in @('vhdmp.inf*', 'vdrvroot.inf*', 'pci.inf*', 'uaspstor.inf*', 'disk.inf*', 'volume.inf*', '61883.inf*')) {
    $d = @(Get-ChildItem -Path $repoProbe -Directory -Filter $probe -ErrorAction SilentlyContinue)
    Write-Out ("  FileRepository probe {0}: {1} [{2}]" -f $probe, $d.Count, (($d | ForEach-Object { $_.Name }) -join ', '))
}

# ---------------------------------------------------------------------------
Write-Section '5. Event logs (VHDMP-Operational, VDRVROOT/Operational, System last 3h)'
try {
    $logs = @(Get-WinEvent -ListLog * -ErrorAction SilentlyContinue | Where-Object { $_.LogName -match '(?i)VHD|VDRV' } | Select-Object LogName, IsEnabled, RecordCount, LogType, LogFilePath)
    Write-Out '--- Event logs matching VHD|VDRV ---'
    if ($logs.Count -eq 0) { Write-Out '(none found)' }
    else { Write-Block (($logs | Format-Table -AutoSize | Out-String -Width 300).TrimEnd()) }
} catch {
    Write-Out ("[listlog-error] {0}" -f $_.Exception.Message)
}

$null = Write-CmdResult -Title 'wevtutil qe Microsoft-Windows-VHDMP-Operational /c:30 /rd:true /f:text' -FilePath $script:Wevtutil -Arguments 'qe "Microsoft-Windows-VHDMP-Operational" /c:30 /rd:true /f:text' -TimeoutSec 30 -MaxLines 500
$null = Write-CmdResult -Title 'wevtutil qe Microsoft-Windows-VDRVROOT/Operational /c:30 /rd:true /f:text' -FilePath $script:Wevtutil -Arguments 'qe "Microsoft-Windows-VDRVROOT/Operational" /c:30 /rd:true /f:text' -TimeoutSec 30 -MaxLines 500

Write-Out ''
Write-Out '--- Structured Get-WinEvent: VHDMP-Operational (up to 30) ---'
$vhdEvents = @()
try {
    $vhdEvents = @(Get-WinEvent -LogName 'Microsoft-Windows-VHDMP-Operational' -MaxEvents 30 -ErrorAction Stop)
} catch {
    Write-Out ("[Get-WinEvent VHDMP] {0}" -f $_.Exception.Message)
}
Write-Out ("VHDMP-Operational events read: {0}" -f $vhdEvents.Count)
foreach ($e in $vhdEvents) {
    Write-Out ("--- VHDMP event TimeCreated={0} Id={1} Level={2} Provider={3} ---" -f $e.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss.fff'), $e.Id, $e.LevelDisplayName, $e.ProviderName)
    $props = @($e.Properties | ForEach-Object { $_.Value })
    $pstr = ($props | ForEach-Object { if ($null -eq $_) { '<null>' } else { [string]$_ } }) -join ' | '
    Write-Out ("Properties: {0}" -f $pstr)
    if ($e.Message) { Write-Out ("Message: {0}" -f (($e.Message -replace "`r?`n", ' | '))) }
}

Write-Out ''
Write-Out '--- Structured Get-WinEvent: VDRVROOT/Operational (up to 30) ---'
$vdrvEvents = @()
try {
    $vdrvEvents = @(Get-WinEvent -LogName 'Microsoft-Windows-VDRVROOT/Operational' -MaxEvents 30 -ErrorAction Stop)
} catch {
    Write-Out ("[Get-WinEvent VDRVROOT] {0}" -f $_.Exception.Message)
}
Write-Out ("VDRVROOT/Operational events read: {0}" -f $vdrvEvents.Count)
foreach ($e in $vdrvEvents) {
    Write-Out ("--- VDRVROOT event TimeCreated={0} Id={1} Level={2} Provider={3} ---" -f $e.TimeCreated.ToString('yyyy-MM-dd HH:mm:ss.fff'), $e.Id, $e.LevelDisplayName, $e.ProviderName)
    if ($e.Message) { Write-Out ("Message: {0}" -f (($e.Message -replace "`r?`n", ' | '))) }
}

$since = (Get-Date).AddHours(-3)
Write-Out ''
Write-Out ("--- System log last 3h (StartTime={0}) filtered by provider/message (vdrv|vhdmp|vhd|virtual disk) ---" -f $since.ToString('yyyy-MM-dd HH:mm:ss'))
$sysEvents = @()
try {
    $sysEvents = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; StartTime = $since } -MaxEvents 5000 -ErrorAction Stop)
} catch {
    Write-Out ("[Get-WinEvent System] {0}" -f $_.Exception.Message)
}
$sysHits = @($sysEvents | Where-Object {
    $_.ProviderName -match '(?i)vdrv|vhdmp|vhd|virtual' -or
    ($_.Message -and $_.Message -match '(?i)vdrv|vhdmp|vhd|virtual disk|virtdisk|0xC000010E|virtual disk support provider')
})
Write-Out ("System events total(last 3h, cap 5000)={0}; matched={1}" -f $sysEvents.Count, $sysHits.Count)
$sysShown = 0
foreach ($e in $sysHits) {
    if ($sysShown -ge 100) { Write-Out '[TRUNCATED at 100 matched System events]'; break }
    $s = ($e | Format-List TimeCreated, ProviderName, Id, LevelDisplayName, Message | Out-String -Width 260).TrimEnd()
    Write-Out '--- System event match ---'
    Write-Block $s
    $sysShown++
}

# ---------------------------------------------------------------------------
Write-Section '6. setupapi.dev.log - last 4000 lines, matches with context 8'
$setupPath = Join-Path $env:SystemRoot 'INF\setupapi.dev.log'
$setupPattern = '(?i)vhdmp|vdrvroot|MsVhdHba|8e7bd593'
if (-not (Test-Path -LiteralPath $setupPath)) {
    Write-Out ("File not found: {0}" -f $setupPath)
} else {
    $sfi = Get-Item -LiteralPath $setupPath
    Write-Out ("File={0} Length={1} LastWriteTime={2}" -f $setupPath, $sfi.Length, $sfi.LastWriteTime.ToString('yyyy-MM-dd HH:mm:ss.fff'))
    $tail = @()
    try { $tail = @(Get-Content -Path $setupPath -Tail 4000 -ErrorAction Stop) } catch { Write-Out ("[setupapi-read-error] {0}" -f $_.Exception.Message) }
    Write-Out ("TailLinesRead={0}" -f $tail.Count)
    if ($tail.Count -gt 0) {
        Write-Out '--- Boot Session lines in tail ---'
        $boots = New-Object System.Collections.Generic.List[string]
        for ($i = 0; $i -lt $tail.Count; $i++) {
            if ($tail[$i] -match '\[Boot Session:') { [void]$boots.Add(("tail line {0}: {1}" -f ($i + 1), $tail[$i])) }
        }
        if ($boots.Count -gt 0) { Write-Block ($boots -join "`n") } else { Write-Out '(none in last 4000 lines)' }

        $hitIdx = New-Object System.Collections.Generic.List[int]
        for ($i = 0; $i -lt $tail.Count; $i++) {
            if ($tail[$i] -match $setupPattern) { [void]$hitIdx.Add($i) }
        }
        Write-Out ("Tail pattern={0} matches={1}" -f $setupPattern, $hitIdx.Count)
        if ($hitIdx.Count -eq 0) {
            Write-Out '(no matching lines in last 4000 lines)'
        } else {
            Write-Out ("Matching tail line numbers (1-based): {0}" -f (($hitIdx | ForEach-Object { $_ + 1 }) -join ', '))
            $blocks = @(Get-ContextBlocks -Indices @($hitIdx) -LineCount $tail.Count -Radius 8)
            Write-Out ("Context windows={0}" -f $blocks.Count)
            $maxContextLines = 800
            $written = 0
            $truncated = $false
            foreach ($b in $blocks) {
                Write-Out ("--- context tail lines {0}-{1} ---" -f ($b.Start + 1), ($b.End + 1))
                for ($j = $b.Start; $j -le $b.End; $j++) {
                    if ($written -ge $maxContextLines) { $truncated = $true; break }
                    $marker = if ($tail[$j] -match $setupPattern) { '>>' } else { '  ' }
                    Write-Out ("{0} [tail {1}] {2}" -f $marker, ($j + 1), $tail[$j])
                    $written++
                }
                if ($truncated) { break }
            }
            if ($truncated) { Write-Out ("[TRUNCATED context output at {0} lines; total matches {1}]" -f $maxContextLines, $hitIdx.Count) }
        }
    }
}

Write-Section '6b. setupapi.dev.log - full-file match summary + pre-tail context 8 (read-only extra)'
if (Test-Path -LiteralPath $setupPath) {
    try {
        $all = @(Get-Content -Path $setupPath -ErrorAction Stop)
        Write-Out ("Full log lines={0}" -f $all.Count)
        $allHits = New-Object System.Collections.Generic.List[int]
        for ($i = 0; $i -lt $all.Count; $i++) {
            if ($all[$i] -match $setupPattern) { [void]$allHits.Add($i) }
        }
        Write-Out ("Full log pattern={0} matches={1}" -f $setupPattern, $allHits.Count)
        $tailLines = 0
        if ($tail) { $tailLines = $tail.Count }
        $tailStartIndex = $all.Count - $tailLines
        $before = @($allHits | Where-Object { $_ -lt $tailStartIndex })
        Write-Out ("TailStartFileLine(1-based)={0}; matches before tail={1}" -f ($tailStartIndex + 1), $before.Count)
        Write-Out '--- Compact list of full-log match lines (cap 160) ---'
        $shown = 0
        foreach ($idx in $allHits) {
            if ($shown -ge 160) { Write-Out '[TRUNCATED full-log match list at 160 lines]'; break }
            $where = if ($idx -lt $tailStartIndex) { 'pre-tail' } else { 'in-tail' }
            Write-Out ("L{0} [{1}]: {2}" -f ($idx + 1), $where, $all[$idx])
            $shown++
        }
        $ctxTargets = @($before | Select-Object -Last 20)
        if ($ctxTargets.Count -gt 0) {
            Write-Out ("--- Context 8 around last {0} pre-tail matches (merged) ---" -f $ctxTargets.Count)
            $blocks = @(Get-ContextBlocks -Indices @($ctxTargets) -LineCount $all.Count -Radius 8)
            $maxCtx = 350
            $written = 0
            $truncated = $false
            foreach ($b in $blocks) {
                Write-Out ("--- context file lines {0}-{1} ---" -f ($b.Start + 1), ($b.End + 1))
                for ($j = $b.Start; $j -le $b.End; $j++) {
                    if ($written -ge $maxCtx) { $truncated = $true; break }
                    $marker = if ($all[$j] -match $setupPattern) { '>>' } else { '  ' }
                    Write-Out ("{0} [L{1}] {2}" -f $marker, ($j + 1), $all[$j])
                    $written++
                }
                if ($truncated) { break }
            }
            if ($truncated) { Write-Out ("[TRUNCATED pre-tail context at {0} lines]" -f $maxCtx) }
        }
    } catch {
        Write-Out ("[setupapi-full-error] {0}" -f $_.Exception.Message)
    }
}

# ---------------------------------------------------------------------------
Write-Section '7. Current PnP devices and properties'
try {
    $pnpMatches = @(Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object {
        $_.InstanceId -match '(?i)VDRV|VHD|MSVHDHBA' -or $_.FriendlyName -match '(?i)Virtual Drive|VHD|MsVhdHba'
    })
    Write-Out ("Get-PnpDevice matches: {0}" -f $pnpMatches.Count)
    foreach ($d in $pnpMatches) {
        Write-Out '--- Get-PnpDevice (Format-List *) ---'
        Write-Block (($d | Format-List * | Out-String -Width 300).TrimEnd())
    }
} catch {
    Write-Out ("[Get-PnpDevice-error] {0}" -f $_.Exception.Message)
}

foreach ($iid in @('ROOT\VDRVROOT\0000', 'ROOT\MSVHDHBA\0000')) {
    try {
        $d = @(Get-PnpDevice -InstanceId $iid -ErrorAction SilentlyContinue)
    } catch { $d = @() }
    if ($d.Count -eq 0) {
        Write-Out ("Explicit Get-PnpDevice {0}: NOT FOUND" -f $iid)
    } else {
        Write-Out ("Explicit Get-PnpDevice {0}: FOUND count={1}" -f $iid, $d.Count)
        foreach ($x in $d) { Write-Block (($x | Format-List * | Out-String -Width 300).TrimEnd()) }
    }
}

Write-Out ''
Write-Out '--- Get-PnpDeviceProperty ROOT\VDRVROOT\0000 (all properties, Data flattened) ---'
try {
    $props = @(Get-PnpDeviceProperty -InstanceId 'ROOT\VDRVROOT\0000' -ErrorAction Stop | Sort-Object KeyName)
    Write-Out ("Properties count: {0}" -f $props.Count)
    foreach ($p in $props) {
        $val = ''
        if ($null -eq $p.Data) {
            $val = '<null>'
        } elseif ($p.Data -is [array]) {
            $val = (($p.Data | ForEach-Object { [string]$_ }) -join ', ')
        } else {
            $val = [string]$p.Data
        }
        Write-Out ("{0} [{1}] = {2}" -f $p.KeyName, $p.Type, $val)
    }
} catch {
    Write-Out ("[Get-PnpDeviceProperty-error] {0}" -f $_.Exception.Message)
}

Write-Out ''
Write-Out '--- Get-PnpDeviceProperty ROOT\VDRVROOT\0000 -KeyName DEVPKEY_Device_Children (explicit) ---'
try {
    $childProp = Get-PnpDeviceProperty -InstanceId 'ROOT\VDRVROOT\0000' -KeyName 'DEVPKEY_Device_Children' -ErrorAction Stop
    $childVal = if ($null -eq $childProp.Data) { '<null>' } elseif ($childProp.Data -is [array]) { (($childProp.Data | ForEach-Object { [string]$_ }) -join ', ') } else { [string]$childProp.Data }
    Write-Out ("DEVPKEY_Device_Children = '{0}' (raw='{1}')" -f $childVal, ($childProp.Data -join ','))
} catch {
    Write-Out ("DEVPKEY_Device_Children not present / no value: {0}" -f $_.Exception.Message)
}

$null = Write-CmdResult -Title 'pnputil /enum-devices /instanceid "ROOT\VDRVROOT\0000"' -FilePath $script:PnPUtil -Arguments '/enum-devices /instanceid "ROOT\VDRVROOT\0000"' -TimeoutSec 30 -MaxLines 200
$null = Write-CmdResult -Title 'pnputil /enum-devices /instanceid "ROOT\VDRVROOT\0000" /properties' -FilePath $script:PnPUtil -Arguments '/enum-devices /instanceid "ROOT\VDRVROOT\0000" /properties' -TimeoutSec 30 -MaxLines 250
$null = Write-CmdResult -Title 'pnputil /enum-devices /instanceid "ROOT\VDRVROOT\0000" /relations /drivers /stack' -FilePath $script:PnPUtil -Arguments '/enum-devices /instanceid "ROOT\VDRVROOT\0000" /relations /drivers /stack' -TimeoutSec 30 -MaxLines 250
$null = Write-CmdResult -Title 'pnputil /enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"' -FilePath $script:PnPUtil -Arguments '/enum-devices /deviceid "{8e7bd593-6e6c-4c52-86a6-77175494dd8e}\MsVhdHba"' -TimeoutSec 30 -MaxLines 120
$null = Write-CmdResult -Title 'pnputil /enum-devicetree "ROOT\VDRVROOT\0000" /services /stack /drivers' -FilePath $script:PnPUtil -Arguments '/enum-devicetree "ROOT\VDRVROOT\0000" /services /stack /drivers' -TimeoutSec 30 -MaxLines 200
$null = Write-CmdResult -Title 'pnputil /enum-devices /problem' -FilePath $script:PnPUtil -Arguments '/enum-devices /problem' -TimeoutSec 30 -MaxLines 300

# ---------------------------------------------------------------------------
Write-Section '8. Filter drivers, service configuration and driver state'
$null = Write-CmdResult -Title 'fltmc' -FilePath $script:Fltmc -Arguments '' -TimeoutSec 20 -MaxLines 200
$null = Write-CmdResult -Title 'fltmc instances' -FilePath $script:Fltmc -Arguments 'instances' -TimeoutSec 20 -MaxLines 300

foreach ($svc in @('vdrvroot', 'vhdmp', 'FsDepends')) {
    $null = Write-CmdResult -Title ("sc qc " + $svc) -FilePath $script:ScExe -Arguments ("qc " + $svc) -TimeoutSec 20 -MaxLines 120
    $null = Write-CmdResult -Title ("sc query " + $svc) -FilePath $script:ScExe -Arguments ("query " + $svc) -TimeoutSec 20 -MaxLines 120
    $null = Write-CmdResult -Title ("sc qtriggerinfo " + $svc) -FilePath $script:ScExe -Arguments ("qtriggerinfo " + $svc) -TimeoutSec 20 -MaxLines 120
}
$null = Write-CmdResult -Title 'sc enumdepend FsDepends 100' -FilePath $script:ScExe -Arguments 'enumdepend FsDepends 100' -TimeoutSec 20 -MaxLines 120
$null = Write-CmdResult -Title 'sc enumdepend vhdmp 100' -FilePath $script:ScExe -Arguments 'enumdepend vhdmp 100' -TimeoutSec 20 -MaxLines 120
$null = Write-CmdResult -Title 'sc enumdepend vdrvroot 100' -FilePath $script:ScExe -Arguments 'enumdepend vdrvroot 100' -TimeoutSec 20 -MaxLines 120

Write-Out ''
Write-Out '--- sc query type= driver (blocks matching vdrv|vhd|FsDep, case-insensitive) ---'
$scr = Invoke-Bounded -FilePath $script:ScExe -Arguments 'query type= driver' -TimeoutSec 30
$ec = if ($null -eq $scr.ExitCode) { 'NULL' } else { [string]$scr.ExitCode }
Write-Out ("CMD: `"{0}`" query type= driver" -f $script:ScExe)
Write-Out ("EXIT={0} TIMED_OUT={1} ELAPSED_MS={2}" -f $ec, $scr.TimedOut, $scr.ElapsedMs)
if ($scr.StdOut) {
    $sn = ($scr.StdOut -replace "`r`n", "`n") -replace "`r", "`n"
    $svcBlocks = @([regex]::Split($sn, "`n[ \t]*`n") | Where-Object { $_.Trim().Length -gt 0 })
    $selBlocks = @($svcBlocks | Where-Object { $_ -match '(?i)vdrv|vhd|FsDep' })
    Write-Out ("Total service blocks={0}; matching blocks={1}" -f $svcBlocks.Count, $selBlocks.Count)
    if ($selBlocks.Count -gt 0) { Write-Block ($selBlocks -join "`n`n") } else { Write-Out '(no matching service blocks)' }
}
if ($scr.StdErr) { Write-Out '[stderr]'; Write-Block (Limit-Text -Text $scr.StdErr -MaxLines 100) }
if ($scr.Error) { Write-Out ("[runner-error] {0}" -f $scr.Error) }

Write-Out ''
Write-Out '--- Win32_SystemDriver (filtered) ---'
try {
    $drv = @(Get-CimInstance -ClassName Win32_SystemDriver -ErrorAction Stop | Where-Object { $_.Name -match '(?i)^(vdrvroot|vhdmp|FsDepends)$' })
    Write-Out ("Win32_SystemDriver matches: {0}" -f $drv.Count)
    if ($drv.Count -gt 0) {
        Write-Block (($drv | Select-Object Name, DisplayName, State, Status, Started, StartMode, ServiceType, PathName | Format-List | Out-String -Width 300).TrimEnd())
    }
} catch {
    Write-Out ("[Win32_SystemDriver-error] {0}" -f $_.Exception.Message)
}

Write-Out ''
Write-Out '=== COLLECTION COMPLETE ==='
Write-Out ("CompletedLocal: {0}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss.fff zzz'))
exit 0

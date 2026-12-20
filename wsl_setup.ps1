# Post-reboot WSL2 import + build environment setup.
# Safe to run multiple times (idempotent).
$ErrorActionPreference = 'Continue'
$root = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$log = Join-Path $root 'wsl_setup.log'
function Log($m) { $t = (Get-Date).ToString('s'); "$t $m" | Add-Content -Path $log -Encoding UTF8 }

Log "=== wsl_setup.ps1 start ==="
try {
  $hp = (Get-CimInstance Win32_ComputerSystem).HypervisorPresent
  Log "HypervisorPresent=$hp"
} catch { Log "hypervisor query failed: $_" }

$distro = 'Ubuntu2204'
$installDir = 'E:\wsl\Ubuntu2204'
$tar = 'E:\wsl\rootfs\ubuntu-jammy-wsl-amd64-ubuntu22.04lts.rootfs.tar.gz'

$existing = @()
try { $existing = @(& wsl.exe -l -q 2>$null | ForEach-Object { ("$_" -replace "`0", '').Trim() } | Where-Object { $_ }) } catch { Log "wsl -l failed: $_" }
Log ("existing distros: " + ($existing -join ', '))

if ($existing -notcontains $distro) {
  Log "importing $distro from $tar into $installDir"
  New-Item -ItemType Directory -Force -Path $installDir | Out-Null
  $impOut = & wsl.exe --import $distro $installDir $tar --version 2 2>&1 | Out-String
  Log "import exit=$LASTEXITCODE output=$impOut"
} else {
  Log "$distro already registered"
}

$probe = & wsl.exe -d $distro -u root -- bash -c "echo WSL_OK; uname -a; nproc; free -m | head -2; df -h / | tail -1" 2>&1 | Out-String
Log "probe exit=$LASTEXITCODE output=$probe"

$conf = @"
[boot]
systemd=true
[user]
default=root
[interop]
enabled=true
appendWindowsPath=true
"@
$confB64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($conf))
$r1 = & wsl.exe -d $distro -u root -- bash -c "echo $confB64 | base64 -d > /etc/wsl.conf && cat /etc/wsl.conf" 2>&1 | Out-String
Log "wsl.conf: $r1"

$insideB64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes((Join-Path $root 'wsl_setup_inside.sh')))
$outFile = 'E:\wsl\wsl_setup_inside.log'
Log "running inside setup script (output -> $outFile)"
Remove-Item -LiteralPath $outFile -ErrorAction SilentlyContinue
$insideCmd = "echo $insideB64 | base64 -d > /root/setup_inside.sh && chmod +x /root/setup_inside.sh && /root/setup_inside.sh > /mnt/e/wsl/wsl_setup_inside.log 2>&1; echo INSIDE_EXIT=`$? >> /mnt/e/wsl/wsl_setup_inside.log"
# Start-Process joins -ArgumentList with spaces without quoting each element, which would split the
# bash -c payload; pass one pre-quoted argument line instead.
$wslArgLine = "-d $distro -u root -- bash -c `"$insideCmd`""
$p = Start-Process -FilePath "C:\Windows\System32\wsl.exe" -ArgumentList $wslArgLine -WindowStyle Hidden -PassThru -Wait
Log "inside setup process exit=$($p.ExitCode)"
if (Test-Path 'E:\wsl\wsl_setup_inside.log') {
  $tail = Get-Content 'E:\wsl\wsl_setup_inside.log' -Tail 25 -ErrorAction SilentlyContinue | Out-String
  Log "inside log tail:`n$tail"
}
Log "=== wsl_setup.ps1 done ==="

$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_trigger_vdrv.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add ("whoami: " + (whoami))

Add "=== run vdrvroot_trigger.py (elevated) ==="
$py = 'C:\Program Files\Python313\python.exe'
try {
    $p = Start-Process -FilePath $py -ArgumentList '-I','C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.py' -Wait -PassThru -WindowStyle Hidden
    Add ("python exit=" + $p.ExitCode)
} catch { Add ("python start error: " + $_.Exception.Message) }
if (Test-Path 'C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.txt') {
    Add ((Get-Content 'C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.txt' -Raw))
}

Add "=== PnP devices after trigger ==="
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|VHD' -or $_.FriendlyName -match 'VHD|Virtual Drive|Host Bus' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())

Add "=== registry: Enum\ROOT\VDRVROOT children ==="
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ', ')

Add "=== registry: Services\vhdmp\Enum ==="
if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum') {
    Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -ErrorAction SilentlyContinue | ForEach-Object { Add ($_.PSChildName + ' = ' + (Get-ItemProperty $_.PSPath).'(default)') }
    Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -ErrorAction SilentlyContinue | Out-String).Trim())
} else { Add 'no vhdmp Enum key' }

Add "=== services ==="
Add ((sc.exe query vhdmp 2>&1 | Out-String).Trim())

Add "=== diskpart vhdx probe on E: ==="
$probe = 'E:\wsl\test_probe.vhdx'
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue }
$dp = @("create vdisk file=$probe maximum=64 type=expandable", "select vdisk file=$probe", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
Add ("probe exists: " + (Test-Path $probe))
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue; Add "probe removed" }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

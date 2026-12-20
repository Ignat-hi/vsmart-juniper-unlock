$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_trigger_vdrv2.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add "=== sc qc DeviceInstall ==="
Add ((sc.exe qc DeviceInstall 2>&1 | Out-String).Trim())
Add "=== sc qtriggerinfo DeviceInstall ==="
Add ((sc.exe qtriggerinfo DeviceInstall 2>&1 | Out-String).Trim())

Add "=== start DeviceInstall (and DsmSvc) ==="
foreach ($svc in 'DeviceInstall','DsmSvc') {
    try { Start-Service $svc -ErrorAction Stop; Add "$svc start: OK" } catch { Add ("$svc start error: " + $_.Exception.Message) }
}
Add ((Get-Service DeviceInstall,DsmSvc | Format-Table Name,Status,StartType -AutoSize | Out-String).Trim())

Add "=== run vdrvroot_trigger.py (elevated) ==="
$py = 'C:\Program Files\Python313\python.exe'
try {
    $p = Start-Process -FilePath $py -ArgumentList '-I','C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.py' -Wait -PassThru -WindowStyle Hidden
    Add ("python exit=" + $p.ExitCode)
} catch { Add ("python start error: " + $_.Exception.Message) }
if (Test-Path 'C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.txt') {
    Add ((Get-Content 'C:\Users\Ignat\Downloads\Experiment\vsmart\vdrvroot_trigger.txt' -Raw))
}

Start-Sleep -Seconds 3
Add "=== PnP devices after trigger ==="
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|VHD|MSVHD' -or $_.FriendlyName -match 'VHD|Virtual Drive|Host Bus|Loopback' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())
Add "=== registry Enum\ROOT\VDRVROOT children ==="
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ', ')
Add "=== Services\vhdmp\Enum ==="
if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum') { Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' | Out-String).Trim()) } else { Add 'no vhdmp Enum key' }

Add "=== setupapi.dev.log tail 80 ==="
try { Add ((Get-Content 'C:\Windows\INF\setupapi.dev.log' -Tail 80 -ErrorAction Stop | Out-String).Trim()) } catch { Add ("err " + $_.Exception.Message) }

Add "=== diskpart vhdx probe on E: ==="
$probe = 'E:\wsl\test_probe.vhdx'
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue }
$dp = @("create vdisk file=$probe maximum=64 type=expandable", "select vdisk file=$probe", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
Add ("probe exists: " + (Test-Path $probe))
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue; Add "probe removed" }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

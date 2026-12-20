$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_enable_vdrv3.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add "--- sc qc vhdmp ---"
Add ((sc.exe qc vhdmp 2>&1 | Out-String).Trim())
Add "--- sc qc vdrvroot ---"
Add ((sc.exe qc vdrvroot 2>&1 | Out-String).Trim())

Add "--- vdrvroot device properties ---"
foreach ($k in 'DEVPKEY_Device_Children','DEVPKEY_Device_Service','DEVPKEY_Device_DriverVersion','DEVPKEY_Device_DriverInfPath','DEVPKEY_Device_ProblemCode','DEVPKEY_Device_ConfigFlags') {
    try { $v = Get-PnpDeviceProperty -InstanceId 'ROOT\VDRVROOT\0000' -KeyName $k -ErrorAction Stop; Add ("$k = " + ($v.Data -join ',')) } catch { Add ("$k : " + $_.Exception.Message) }
}

Add "--- VDRVROOT operational log (last 20) ---"
try { Add ((Get-WinEvent -LogName 'Microsoft-Windows-VDRVROOT/Operational' -MaxEvents 20 -ErrorAction Stop | Select-Object TimeCreated,Id,LevelDisplayName,Message | Format-List | Out-String).Trim()) } catch { Add ("log error: " + $_.Exception.Message) }

Add "--- VHDMP operational log (last 20) ---"
try { Add ((Get-WinEvent -LogName 'Microsoft-Windows-VHDMP/Operational' -MaxEvents 20 -ErrorAction Stop | Select-Object TimeCreated,Id,LevelDisplayName,Message | Format-List | Out-String).Trim()) } catch { Add ("log error: " + $_.Exception.Message) }

Add "--- class key filters {4d36e97d-e325-11ce-bfc1-08002be10318} ---"
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Select-Object UpperFilters,LowerFilters | Format-List | Out-String).Trim())
Add "--- vdrvroot driver key 0048 ---"
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-0806-08002be10318}\0048' -ErrorAction SilentlyContinue | Out-String).Trim())
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-0800-08002be10318}\0048' -ErrorAction SilentlyContinue | Out-String).Trim())
Add "--- class 4d36e97d subkeys ---"
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-08002be10318}' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ', ')
Add "--- vdrvroot class key ---"
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e97d-e325-11ce-bfc1-08002be10318}\0048' -ErrorAction SilentlyContinue | Out-String).Trim())

Add "--- setupapi.dev.log tail matching vdrvroot/vhd (last 12 lines) ---"
try { Add ((Select-String -Path 'C:\Windows\INF\setupapi.dev.log' -Pattern 'vdrvroot|vhdmp|MsVhdHba' -ErrorAction Stop | Select-Object -Last 12 | ForEach-Object { $_.Line } | Out-String).Trim()) } catch { Add ("setupapi error: " + $_.Exception.Message) }

Add "=== action: stop vhdmp, restart vdrvroot device, start vhdmp ==="
Add ((sc.exe stop vhdmp 2>&1 | Out-String).Trim())
Start-Sleep 1
Add ((pnputil /restart-device "ROOT\VDRVROOT\0000" 2>&1 | Out-String).Trim())
Start-Sleep 2
Add ((sc.exe start vhdmp 2>&1 | Out-String).Trim())
Start-Sleep 2

Add "--- after: PnP VDRVROOT/VHD devices ---"
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|VHD' -or $_.FriendlyName -match 'VHD|Virtual Drive' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())
Add "--- after: Enum keys ---"
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName | Sort-Object) -join ', ')
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ', ')
Add "--- after: vhdmp Enum ---"
if (Test-Path 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum') { Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' | Out-String).Trim()) } else { Add 'no vhdmp Enum key' }

Add "--- after: diskpart probe ---"
$probe = 'E:\wsl\test_probe.vhdx'
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue }
$dp = @("create vdisk file=$probe maximum=64 type=expandable", "select vdisk file=$probe", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
Add ("probe exists: " + (Test-Path $probe))
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue; Add "probe removed" }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

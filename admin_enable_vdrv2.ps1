$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_enable_vdrv2.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add "--- all PnP devices matching VDRVROOT/MSVHD/VHD/VBUS ---"
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|MSVHDHBA|VHD|VMBUS' -or $_.FriendlyName -match 'VHD|Virtual Drive|Virtual Machine Bus' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())

Add "--- vdrvroot service ---"
Add ((sc.exe query vdrvroot 2>&1 | Out-String).Trim())
Add ((sc.exe qc vdrvroot 2>&1 | Out-String).Trim())

Add "--- registry Enum Root ---"
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Enum\Root' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName | Sort-Object) -join ', ')
Add "--- HKLM:\...\Enum\ROOT\VDRVROOT\0000 ---"
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT\0000' -ErrorAction SilentlyContinue | Format-List | Out-String).Trim())
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Enum\ROOT\VDRVROOT\0000\Device Parameters' -ErrorAction SilentlyContinue | Format-List | Out-String).Trim())

Add "--- vhdmp service Enum key ---"
Add ((Get-ChildItem 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -ErrorAction SilentlyContinue | Select-Object -ExpandProperty PSChildName) -join ', ')
Add ((Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\vhdmp\Enum' -ErrorAction SilentlyContinue | Format-List | Out-String).Trim())

Add "--- try pnputil restart-device ROOT\VDRVROOT\0000 ---"
Add ((pnputil /restart-device "ROOT\VDRVROOT\0000" 2>&1 | Out-String).Trim())
Start-Sleep -Seconds 2
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|MSVHDHBA' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())

Add "--- recent System event log around diskpart/vhdmp/vdrvroot ---"
Add ((Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddMinutes(-15)} -ErrorAction SilentlyContinue | Where-Object { $_.ProviderName -match 'vhdmp|vdrvroot|Virtual|Disk|partmgr' -or $_.Message -match 'virtual disk' } | Select-Object -First 20 TimeCreated,ProviderName,Id,LevelDisplayName,Message | Format-List | Out-String).Trim())

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

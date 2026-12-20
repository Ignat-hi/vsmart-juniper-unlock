$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_diag4.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add "--- fltmc ---"
Add ((fltmc.exe 2>&1 | Out-String).Trim())
Add "--- driverquery ---"
Add ((driverquery.exe /v /fo csv 2>&1 | Select-String -Pattern 'vhdmp|FsDepends|vdrvroot' | Out-String).Trim())
Add "--- sc query vhdmp ---"
Add ((sc.exe query vhdmp 2>&1 | Out-String).Trim())
Add "--- sc query FsDepends ---"
Add ((sc.exe query FsDepends 2>&1 | Out-String).Trim())

Add "--- event logs *VDRVROOT* / *VHDMP* ---"
Add ((Get-WinEvent -ListLog * -ErrorAction SilentlyContinue | Where-Object { $_.LogName -match 'VDRVROOT|VHDMP' } | Select-Object LogName,IsEnabled,RecordCount,LogType | Format-Table -AutoSize | Out-String).Trim())

Add "--- System events last 15 min (errors/warnings) ---"
Add ((Get-WinEvent -FilterHashtable @{LogName='System'; StartTime=(Get-Date).AddMinutes(-15)} -ErrorAction SilentlyContinue | Where-Object { $_.Level -le 3 } | Select-Object -First 30 TimeCreated,ProviderName,Id,LevelDisplayName,Message | Format-List | Out-String).Trim())

Add "--- setupapi.dev.log tail 60 lines ---"
try { Add ((Get-Content 'C:\Windows\INF\setupapi.dev.log' -Tail 60 -ErrorAction Stop | Out-String).Trim()) } catch { Add ("err " + $_.Exception.Message) }

Add "--- PnP device tree under VDRVROOT ---"
Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.InstanceId -match 'VDRVROOT|MSVHD|VHD' } | Select-Object Status,Present,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim())

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_enable_vdrv.txt'
$lines = @()
function Add($t) { $script:lines += $t }

Add ("whoami: " + (whoami))
Add ("integrity: " + ((whoami /groups | Select-String 'S-1-16-12288','S-1-16-8192') -join ' | '))

$ids = @('ROOT\VDRVROOT\0000','ROOT\COMPOSITEBUS\0000','ROOT\UMBUS\0000','ROOT\NDISVIRTUALBUS\0000')
foreach ($id in $ids) {
    Add "--- before: $id ---"
    try { Add ((Get-PnpDevice -InstanceId $id -ErrorAction Stop | Select-Object Status,Problem,FriendlyName | Format-List | Out-String).Trim()) } catch { Add ("query error: " + $_.Exception.Message) }
    try {
        Enable-PnpDevice -InstanceId $id -Confirm:$false -ErrorAction Stop
        Add "Enable-PnpDevice: OK"
    } catch { Add ("Enable-PnpDevice error: " + $_.Exception.Message) }
    try { Add ((Get-PnpDevice -InstanceId $id -ErrorAction Stop | Select-Object Status,Problem,FriendlyName | Format-List | Out-String).Trim()) } catch { Add ("post-query error: " + $_.Exception.Message) }
}

Add "--- pnputil /scan-devices ---"
Add ((pnputil /scan-devices 2>&1 | Out-String).Trim())

Add "--- vhdmp service ---"
Add ((sc.exe query vhdmp 2>&1 | Out-String).Trim())
Add ((sc.exe start vhdmp 2>&1 | Out-String).Trim())
Add ((sc.exe query vhdmp 2>&1 | Out-String).Trim())

Add "--- MsVhdHba device ---"
try { Add ((Get-PnpDevice -ErrorAction SilentlyContinue | Where-Object { $_.FriendlyName -match 'VHD' } | Select-Object Status,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim()) } catch { Add ("enum error: " + $_.Exception.Message) }

Add "--- diskpart vhdx probe on E: ---"
New-Item -ItemType Directory -Force -Path 'E:\wsl' | Out-Null
$probe = 'E:\wsl\test_probe.vhdx'
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue }
$dp = @("create vdisk file=$probe maximum=64 type=expandable", "select vdisk file=$probe", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
Add ("probe exists: " + (Test-Path $probe) + " size: " + (if (Test-Path $probe) { (Get-Item $probe).Length } else { 0 }))
if (Test-Path $probe) { Remove-Item $probe -Force -ErrorAction SilentlyContinue; Add "probe vhdx removed" }

Add "--- after: problem devices ---"
try { Add ((Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue | Where-Object { $_.Status -ne 'OK' } | Select-Object Status,Class,FriendlyName,InstanceId,Problem | Format-Table -AutoSize | Out-String).Trim()) } catch { Add ("enum error: " + $_.Exception.Message) }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

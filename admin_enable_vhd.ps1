$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$out = Join-Path $dir 'admin_enable_vhd.txt'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

$id = '{8E7BD593-6E6C-4C52-86A6-77175494DD8E}\MSVHDHBA\1&3030E83&0&01'
$py = 'C:\Program Files\Python313\python.exe'
$vpy = Join-Path $dir 'virtdisk_test.py'

L ("whoami: " + (whoami))
L ("time: " + (Get-Date).ToString('o'))
function DevState($tag) {
    L ("--- device $tag ---")
    Get-PnpDevice -InstanceId $id -ErrorAction SilentlyContinue | ForEach-Object { L ("{0} | {1} | Problem={2}" -f $_.Status, $_.Class, $_.Problem) }
    L ("sc vhdmp: " + ((sc.exe query vhdmp 2>&1 | Out-String) -replace '\s+', ' '))
}
DevState 'before'

L "--- Disable-PnpDevice ---"
try { Disable-PnpDevice -InstanceId $id -Confirm:$false -ErrorAction Stop; L "disable ok" } catch { L ("disable err: " + $_.Exception.Message) }
Start-Sleep -Seconds 2
DevState 'after disable'

L "--- Enable-PnpDevice ---"
try { Enable-PnpDevice -InstanceId $id -Confirm:$false -ErrorAction Stop; L "enable ok" } catch { L ("enable err: " + $_.Exception.Message) }
Start-Sleep -Seconds 3
DevState 'after enable'

L "--- virtdisk_test.py ---"
$vout = Join-Path $dir 'virtdisk_test_out.txt'
if (Test-Path $vout) { Remove-Item $vout -Force }
$p = Start-Process -FilePath $py -ArgumentList '-I', '-X', 'utf8', $vpy -RedirectStandardOutput $vout -RedirectStandardError ($vout + '.err') -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit(90000)) { L "virtdisk_test timeout - killing"; try { $p.Kill() } catch {} }
L ("virtdisk_test exit=" + $p.ExitCode)
if (Test-Path $vout) { Get-Content $vout -Encoding UTF8 | ForEach-Object { L $_ } }
$ve = Get-Content ($vout + '.err') -ErrorAction SilentlyContinue
if ($ve) { L "--- virtdisk stderr ---"; $ve | ForEach-Object { L $_ } }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

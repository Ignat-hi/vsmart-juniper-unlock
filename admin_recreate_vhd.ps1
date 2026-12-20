$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$out = Join-Path $dir 'admin_recreate_vhd.txt'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

$id = '{8E7BD593-6E6C-4C52-86A6-77175494DD8E}\MSVHDHBA\1&3030E83&0&01'
$py = 'C:\Program Files\Python313\python.exe'
$vpy = Join-Path $dir 'virtdisk_test.py'
$qpy = Join-Path $dir 'vdrvroot_query.py'

L ("whoami: " + (whoami))
L ("time: " + (Get-Date).ToString('o'))
function DevState($tag) {
    L ("--- device $tag ---")
    $d = Get-PnpDevice -InstanceId $id -ErrorAction SilentlyContinue
    if ($d) { $d | ForEach-Object { L ("{0} | {1} | Problem={2}" -f $_.Status, $_.Class, $_.Problem) } } else { L "(absent)" }
    L ("sc vhdmp: " + ((sc.exe query vhdmp 2>&1 | Out-String) -replace '\s+', ' '))
}
DevState 'before'

L "--- pnputil /remove-device ---"
$r1 = & pnputil.exe /remove-device $id 2>&1 | Out-String
L ("remove exit=" + $LASTEXITCODE)
L $r1.Trim()
Start-Sleep -Seconds 2
DevState 'after remove'

L "--- pnputil /scan-devices ---"
$r2 = & pnputil.exe /scan-devices 2>&1 | Out-String
L ("scan exit=" + $LASTEXITCODE)
L $r2.Trim()
Start-Sleep -Seconds 5
DevState 'after scan'

if (-not (Get-PnpDevice -InstanceId $id -ErrorAction SilentlyContinue)) {
    L "device not recreated by scan; trying vdrvroot query to trigger enumeration"
}

L "--- vdrvroot_query.py 1 2 ---"
$qout = Join-Path $dir 'vdrvroot_query_stdout.txt'
if (Test-Path $qout) { Remove-Item $qout -Force }
$p2 = Start-Process -FilePath $py -ArgumentList '-I', '-X', 'utf8', $qpy, '1', '2' -RedirectStandardOutput $qout -RedirectStandardError ($qout + '.err') -PassThru -WindowStyle Hidden
if (-not $p2.WaitForExit(90000)) { L "query timeout - killing"; try { $p2.Kill() } catch {} }
if (Test-Path $qout) { Get-Content $qout | ForEach-Object { L $_ } }
Start-Sleep -Seconds 2
DevState 'after query'

L "--- virtdisk_test.py ---"
$vout = Join-Path $dir 'virtdisk_test_out.txt'
if (Test-Path $vout) { Remove-Item $vout -Force }
$p = Start-Process -FilePath $py -ArgumentList '-I', '-X', 'utf8', $vpy -RedirectStandardOutput $vout -RedirectStandardError ($vout + '.err') -PassThru -WindowStyle Hidden
if (-not $p.WaitForExit(90000)) { L "virtdisk_test timeout - killing"; try { $p.Kill() } catch {} }
if (Test-Path $vout) { Get-Content $vout -Encoding UTF8 | ForEach-Object { L $_ } }
$ve = Get-Content ($vout + '.err') -ErrorAction SilentlyContinue
if ($ve) { L "--- virtdisk stderr ---"; $ve | ForEach-Object { L $_ } }

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

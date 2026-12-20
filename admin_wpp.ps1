$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$out = Join-Path $dir 'admin_wpp.txt'
$etl = Join-Path $dir 'vdrvtrace.etl'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

L ("whoami: " + (whoami /groups | Select-String 'S-1-16-12288' | Out-String).Trim())

& logman stop vdrvtrace -ets 2>&1 | Out-Null
Remove-Item $etl -ErrorAction SilentlyContinue

L "=== create trace ==="
$r = & logman create trace vdrvtrace -p "{e4480490-85b6-11dd-ad8b-0800200c9a66}" 0xFFFFFFFFFFFFFFFF 5 -o $etl -ets -max 64 -ft 1 2>&1 | Out-String
L $r.Trim()

L "=== run probe ==="
$r = & 'C:\Program Files\Python313\python.exe' -I (Join-Path $dir 'vdrvroot_probe.py') 2>&1 | Out-String
L $r.Trim()

Start-Sleep -Seconds 1
L "=== stop trace ==="
$r = & logman stop vdrvtrace -ets 2>&1 | Out-String
L $r.Trim()
Start-Sleep -Seconds 1

if (Test-Path $etl) {
    L ("etl size: " + (Get-Item $etl).Length)
    $csv = Join-Path $dir 'vdrvtrace.csv'
    $r = & tracerpt $etl -o $csv -of CSV -y 2>&1 | Out-String
    L $r.Trim()
    if (Test-Path $csv) {
        L "=== csv (first 120 lines) ==="
        Get-Content $csv -TotalCount 120 | ForEach-Object { L $_ }
    }
    L "=== Get-WinEvent from etl ==="
    try {
        $ev = Get-WinEvent -Path $etl -Oldest -MaxEvents 200 -ErrorAction Stop
        foreach ($e in $ev) { L ("ID=$($e.Id) Prov=$($e.ProviderName) Time=$($e.TimeCreated.ToString('HH:mm:ss.fff')) Msg=$($e.Message)") }
    } catch { L ("Get-WinEvent failed: " + $_.Exception.Message) }
} else {
    L "no etl produced"
}

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

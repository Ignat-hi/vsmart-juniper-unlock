$out = "C:\Users\Ignat\Downloads\Experiment\vsmart\bcd_set.txt"
$lines = @()
$lines += (bcdedit /set hypervisorlaunchtype auto 2>&1 | Out-String)
$lines += "--- after ---"
$lines += (bcdedit /enum "{current}" | Select-String -Pattern 'hypervisorlaunchtype' | Out-String)
Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

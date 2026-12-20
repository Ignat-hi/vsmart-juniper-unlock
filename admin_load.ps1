$ErrorActionPreference = 'Continue'
$dir = 'C:\Users\Ignat\Downloads\Experiment\vsmart'
$txt = Join-Path $dir 'vs_probe_load.txt'
$web = Join-Path $dir 'vs_probe_load_plain.txt'
& 'C:\Program Files\Python313\python.exe' -I (Join-Path $dir 'vs_probe_load.py') *> $txt
Get-Content $txt | Set-Content -Path $web -Encoding UTF8
# also (same session) list the loaded module addresses via driverquery? and sc query
Add-Content -Path $web -Value ("whoami: " + (whoami /groups | Select-String 'S-1-16-12288' | Out-String).Trim())

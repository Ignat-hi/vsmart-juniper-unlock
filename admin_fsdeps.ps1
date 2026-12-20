$ErrorActionPreference = 'Continue'
$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_fsdeps.txt'
$lines = New-Object System.Collections.Generic.List[string]
function L($s) { $lines.Add([string]$s); Write-Output $s }

L ("whoami: " + (whoami /groups | Select-String 'S-1-16-12288|S-1-16-8192' | Out-String).Trim())

L "=== fltmc filters ==="
L ((fltmc filters 2>&1 | Out-String).Trim())

L "=== fltmc load FsDepends ==="
$r = fltmc load FsDepends 2>&1 | Out-String
L $r.Trim()
L ("last exit: " + $LASTEXITCODE)

L "=== fltmc filters after load ==="
L ((fltmc filters 2>&1 | Out-String).Trim())

L "=== sc query FsDepends ==="
L ((sc.exe query FsDepends 2>&1 | Out-String).Trim())

L "=== sc start FsDepends ==="
$r = sc.exe start FsDepends 2>&1 | Out-String
L $r.Trim()

L "=== groovy: check loaded modules ==="
L ((driverquery /v /fo csv 2>&1 | ConvertFrom-Csv | Where-Object { $_.'Module Name' -match 'FsDepends|vhdmp|vdrvroot|fltMgr' } | Format-Table -AutoSize | Out-String).Trim())

Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

$out = "C:\Users\Ignat\Downloads\Experiment\vsmart\bcd_check.txt"
$lines = @()
$lines += "whoami: " + (whoami)
$lines += "--- bcdedit {current} ---"
$lines += (bcdedit /enum "{current}" | Out-String)
$lines += "--- pending reboot flags ---"
$lines += "CBS RebootPending: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
$lines += "WU RebootRequired: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired')
try { $pfro = (Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' -Name PendingFileRenameOperations -ErrorAction Stop).PendingFileRenameOperations; $lines += "PendingFileRenameOperations count: " + $pfro.Count } catch { $lines += "PendingFileRenameOperations: none" }
$lines += "--- optional features ---"
$lines += (Get-WinEvent -LogName 'Microsoft-Windows-Servicing' -MaxEvents 3 -ErrorAction SilentlyContinue | Out-String)
Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

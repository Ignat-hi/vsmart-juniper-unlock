$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\admin_fix_wsl.txt'
$lines = @()
function Add($t) { $script:lines += $t }
Add ("whoami: " + (whoami))
Add "--- bcdedit {current} ---"
Add (bcdedit /enum "{current}" | Out-String)
Add "--- dism featureinfo VirtualMachinePlatform ---"
Add (dism.exe /online /get-featureinfo /featurename:VirtualMachinePlatform | Out-String)
Add "--- dism featureinfo Microsoft-Windows-Subsystem-Linux ---"
Add (dism.exe /online /get-featureinfo /featurename:Microsoft-Windows-Subsystem-Linux | Out-String)
Add "--- sc query vhdmp (before) ---"
Add (sc.exe query vhdmp | Out-String)
Add "--- sc start vhdmp ---"
Add (sc.exe start vhdmp 2>&1 | Out-String)
Add "--- sc query vhdmp (after) ---"
Add (sc.exe query vhdmp | Out-String)
Add "--- Start-Service vds ---"
try { Start-Service vds -ErrorAction Stop; Add "vds started" } catch { Add ("vds start error: " + $_.Exception.Message) }
Add ((Get-Service vds | Out-String))
Add "--- diskpart vhdx probe ---"
$dp = @("create vdisk file=E:\wsl\test_probe.vhdx maximum=64 type=expandable", "select vdisk file=E:\wsl\test_probe.vhdx", "detach vdisk", "exit")
Add (($dp | diskpart.exe 2>&1) | Out-String)
if (Test-Path 'E:\wsl\test_probe.vhdx') { Remove-Item 'E:\wsl\test_probe.vhdx' -Force -ErrorAction SilentlyContinue; Add "probe vhdx removed" }
Add "--- dism enable VirtualMachinePlatform ---"
Add (dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart | Out-String)
Add "--- dism enable Microsoft-Windows-Subsystem-Linux ---"
Add (dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart | Out-String)
Add "--- pending flags ---"
Add ("CBS RebootPending: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'))
Add ("WU RebootRequired: " + (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'))
Set-Content -Path $out -Value ($lines -join "`r`n") -Encoding UTF8

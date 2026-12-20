$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_enable.log'
"=== enable Microsoft-Windows-Subsystem-Linux ===" | Out-File $out -Encoding utf8
(& dism.exe /online /enable-feature /featurename:Microsoft-Windows-Subsystem-Linux /all /norestart 2>&1 | Out-String) | Add-Content $out -Encoding utf8
"=== enable VirtualMachinePlatform ===" | Add-Content $out -Encoding utf8
(& dism.exe /online /enable-feature /featurename:VirtualMachinePlatform /all /norestart 2>&1 | Out-String) | Add-Content $out -Encoding utf8
"=== states ===" | Add-Content $out -Encoding utf8
(Get-WindowsOptionalFeature -Online | Where-Object { $_.FeatureName -match 'Linux|VirtualMachinePlatform' } | Select-Object FeatureName,State | Format-Table -AutoSize | Out-String) | Add-Content $out -Encoding utf8
"=== done ===" | Add-Content $out -Encoding utf8

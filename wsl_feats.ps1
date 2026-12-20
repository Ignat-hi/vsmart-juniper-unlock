$out = 'C:\Users\Ignat\Downloads\Experiment\vsmart\wsl_feats2.txt'
"=== features ===" | Out-File $out -Encoding utf8
Get-WindowsOptionalFeature -Online | Where-Object { $_.FeatureName -match 'Linux|VirtualMachinePlatform|Hyper-V|HyperV' } | Select-Object FeatureName,State | Format-Table -AutoSize | Out-String | Add-Content $out -Encoding utf8
"=== wsl --version ===" | Add-Content $out -Encoding utf8
(& wsl.exe --version 2>&1 | Out-String) | Add-Content $out -Encoding utf8
"=== wsl --status ===" | Add-Content $out -Encoding utf8
(& wsl.exe --status 2>&1 | Out-String) | Add-Content $out -Encoding utf8
"=== wsl -l -v ===" | Add-Content $out -Encoding utf8
(& wsl.exe -l -v 2>&1 | Out-String) | Add-Content $out -Encoding utf8
"=== done ===" | Add-Content $out -Encoding utf8

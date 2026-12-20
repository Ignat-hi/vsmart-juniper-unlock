@echo off
setlocal EnableExtensions
set "VSMART=C:\Users\Ignat\Downloads\Experiment\vsmart"
set "LOG=%VSMART%\resume_after_reboot.log"
echo [%DATE% %TIME%] startup resume triggered >> "%LOG%"
copy /y "%~f0" "%VSMART%\resume_after_reboot.ran.cmd" >nul 2>&1
del /f /q "%USERPROFILE%\AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Startup\resume_claude_vsmart.vbs" >nul 2>&1
powershell.exe -NoProfile -ExecutionPolicy Bypass -Command "$deadline=(Get-Date).AddSeconds(240); while((Get-Date) -lt $deadline){ try { if((Invoke-WebRequest http://127.0.0.1:4000/health/liveliness -TimeoutSec 3 -UseBasicParsing).StatusCode -eq 200){ exit 0 } } catch {}; Start-Sleep -Seconds 3 }; exit 1" >> "%LOG%" 2>&1
if errorlevel 1 echo [%DATE% %TIME%] litellm proxy not ready after 240s, launching anyway >> "%LOG%"
echo [%DATE% %TIME%] starting wsl_after_reboot.ps1 (WSL2 setup + TWRP build + verify) >> "%LOG%"
start "wsl_reboot" /min powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%VSMART%\wsl_after_reboot.ps1"
cd /d "C:\Users\Ignat\Downloads\Experiment"
echo [%DATE% %TIME%] launching claude resume >> "%LOG%"
call "C:\Users\Ignat\.local\bin\claude.cmd" --settings "C:\Users\Ignat\.claude\settings.deepseek.json" --resume 9937747f-1a18-4547-9e6a-73c8d9003891 -p "Windows reboot finished. Continue the active goal now without asking the user questions: (1) vsmart\wsl_after_reboot.ps1 was auto-started at logon; monitor vsmart\wsl_after_reboot.log and E:\wsl\twrp_build.log and drive WSL2 setup + TWRP build + verification to a verified PASS (re-run wsl_after_reboot.ps1 if it is not running; it is idempotent; read vsmart\POST_REBOOT_RUNBOOK.md); (2) integrate the background agent results (device_tree_juniper, root\abl_dec\agent_exploit_design.md, root\exploit\cred_refcount_analysis.md); (3) the Vsmart Joy 4 phone (BKG00129482) has only a RAM-lived temporary root: check its state, re-root if needed (the exploit binary is vsmart\root\exploit\juniper_root_v3, pushed as /data/local/tmp/juniper_root; run it on the phone if the daemon is dead), pre-unlock backups are already done in vsmart\refs\backup, then test the bootloader unlock exploit per the design; keep going until the active goal is fully done." >> "%LOG%" 2>&1
echo [%DATE% %TIME%] claude exited rc=%ERRORLEVEL% >> "%LOG%"
endlocal

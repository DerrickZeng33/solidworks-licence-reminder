@echo off
setlocal
set "shell=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "shell=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%shell%" -NoProfile -NonInteractive -File "%~dp0Setup.ps1" -Action Uninstall
set "result=%errorlevel%"
pause
exit /b %result%

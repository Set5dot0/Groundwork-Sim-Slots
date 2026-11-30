@echo off
setlocal
set "PaydirtPowerShell=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if defined PROCESSOR_ARCHITEW6432 set "PaydirtPowerShell=%SystemRoot%\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
"%PaydirtPowerShell%" -NoLogo -NoProfile -STA -ExecutionPolicy Bypass -File "%~dp0Manage_Paydirt.ps1" -Action Install
set "PaydirtResult=%ERRORLEVEL%"
pause
exit /b %PaydirtResult%

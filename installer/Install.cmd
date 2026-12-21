@echo off
setlocal EnableExtensions DisableDelayedExpansion
title VRodka Preview setup
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File "%~dp0Install.ps1" %*
set "result=%errorlevel%"
if not "%result%"=="0" echo Setup stopped. If Windows blocked the script, see the installation guide.
if "%~1"=="" pause
exit /b %result%

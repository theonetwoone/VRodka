@echo off
setlocal EnableExtensions DisableDelayedExpansion
title VRodka Preview
cd /d "%~dp0" || exit /b 1
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoLogo -NoProfile -STA -File "%~dp0Start-VRodka.ps1" %*
set "result=%errorlevel%"
if not "%result%"=="0" (
    echo VRodka could not finish. See GUIDE.md in the Play folder.
    if "%~1"=="" pause
)
exit /b %result%

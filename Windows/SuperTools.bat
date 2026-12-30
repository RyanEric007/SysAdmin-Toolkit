@echo off
setlocal
set "PS=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if /i "%~1"=="/preview" goto preview
if not "%~1"=="" goto usage
"%PS%" -NoLogo -NoProfile -File "%~dp0Install-SuperTools.ps1"
goto done
:preview
"%PS%" -NoLogo -NoProfile -File "%~dp0Install-SuperTools.ps1" -WhatIf
goto done
:usage
echo Usage: SuperTools.bat [/preview]
exit /b 2
:done
set "result=%errorlevel%"
if not "%result%"=="0" pause
exit /b %result%

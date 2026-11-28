@echo off
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\launch_offline.ps1" %*
set "RIFTWATCH_EXIT=%ERRORLEVEL%"
if not "%RIFTWATCH_EXIT%"=="0" if "%~1"=="" pause
exit /b %RIFTWATCH_EXIT%

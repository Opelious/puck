@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build_standalone.ps1" %*
if %ERRORLEVEL% NEQ 0 (
    echo Build failed with error code %ERRORLEVEL%.
    pause
    exit /b %ERRORLEVEL%
)

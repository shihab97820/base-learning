@echo off
cd /d "%~dp0"
powershell -NoProfile -Command "if (Test-Path helper.pid) { Stop-Process -Id (Get-Content helper.pid) -Force -ErrorAction SilentlyContinue; Remove-Item helper.pid }"
echo Helper stopped.
pause

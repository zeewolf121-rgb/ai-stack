@echo off
rem Double-click to set up ai-stack on Windows (runs the question-and-answer wizard).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1" %*
echo.
pause

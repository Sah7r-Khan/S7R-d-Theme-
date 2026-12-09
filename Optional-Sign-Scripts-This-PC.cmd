@echo off
echo Creates a certificate that exists only on this PC and signs all S7R-d scripts (see README).
choice /m "Continue"
if errorlevel 2 goto :eof
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Sign-S7RdScripts.ps1"
pause

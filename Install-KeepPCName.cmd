@echo off
title S7R-d - Install (keep PC name)
cd /d "%~dp0"
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" 2>nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-S7RdTheme.ps1" -SkipPcName
echo.
pause

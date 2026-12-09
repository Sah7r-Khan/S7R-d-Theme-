@echo off
title S7R-d - Taskbar badge
cd /d "%~dp0TaskbarBadge"
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" 2>nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0TaskbarBadge\S7Rd-TaskbarBadge.ps1" -Install
echo.
pause

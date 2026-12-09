@echo off
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0..\' -Recurse -File | Unblock-File" 2>nul
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0S7Rd-TaskbarBadge.ps1" -Install
pause

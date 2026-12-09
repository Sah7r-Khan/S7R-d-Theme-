@echo off
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0..\' -Recurse -File | Unblock-File" 2>nul
start "" powershell -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0S7Rd-TaskbarBadge.ps1"

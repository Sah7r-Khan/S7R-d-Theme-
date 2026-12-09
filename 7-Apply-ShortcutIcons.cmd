@echo off
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" 2>nul
echo Preview of Desktop and Start-menu shortcuts that would get an S7R-d icon:
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply-S7RdShortcutIcons.ps1"
echo.
choice /m "Apply these icons now (original icons are saved, undo with 8-Restore)"
if errorlevel 2 goto :eof
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Apply-S7RdShortcutIcons.ps1" -Apply
pause

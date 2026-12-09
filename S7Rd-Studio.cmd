@echo off
rem S7R-d Studio - double-click to open. No administrator rights needed.
start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0S7Rd-Studio.ps1"

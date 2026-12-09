@echo off
setlocal EnableExtensions
title S7R-d [BUILT DIFFERENT] - Setup v8.3.5
cd /d "%~dp0"
powershell -NoProfile -Command "Get-ChildItem -LiteralPath '%~dp0' -Recurse -File | Unblock-File" 2>nul

:menu
cls
echo.
echo    ======================================================
echo        S7R-d   ^|   B U I L T   D I F F E R E N T
echo        Windows 11 Theme Pack  -  Setup  v8.3.5
echo    ======================================================
echo.
echo     [1]  Install everything            (recommended)
echo     [2]  Preview only                  (dry run, changes nothing)
echo     [3]  Verify installation           (PASS / FAIL report)
echo     [4]  Open S7R-d Studio             (live editor, no admin)
echo     [5]  Taskbar badge options
echo     [6]  Custom install ...
echo     [7]  Uninstall                     (restore my original look)
echo     [8]  Open the guide                (START-HERE.html)
echo     [0]  Exit
echo.
choice /c 123456780 /n /m "    Select an option: "
set "pick=%errorlevel%"
if "%pick%"=="1" call :run "" & goto menu
if "%pick%"=="2" call :run "-DryRun" & goto menu
if "%pick%"=="3" call :run "-Verify" & goto menu
if "%pick%"=="4" start "" powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File "%~dp0S7Rd-Studio.ps1" & goto menu
if "%pick%"=="5" start "" powershell.exe -NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "%~dp0TaskbarBadge\S7Rd-TaskbarBadge.ps1" -Options & goto menu
if "%pick%"=="6" goto custom
if "%pick%"=="7" goto uninstall
if "%pick%"=="8" start "" "%~dp0START-HERE.html" & goto menu
exit /b 0

:custom
cls
echo.
echo    CUSTOM INSTALL - choose one preset
echo    -----------------------------------------------------
echo     [1]  Light mode
echo     [2]  Keep my PC name
echo     [3]  One wallpaper (no slideshow)
echo     [4]  Static cursors (no animated glint)
echo     [5]  Quiet: no window / menu click sounds
echo     [6]  Minimal: theme only (no badge, no power plan, no PC rename, no desktop menu)
echo     [7]  Type my own options
echo     [0]  Back
echo.
choice /c 12345670 /n /m "    Select an option: "
set "pick=%errorlevel%"
if "%pick%"=="1" call :run "-Mode Light" & goto menu
if "%pick%"=="2" call :run "-SkipPcName" & goto menu
if "%pick%"=="3" call :run "-NoSlideshow" & goto menu
if "%pick%"=="4" call :run "-StaticCursors" & goto menu
if "%pick%"=="5" call :run "-NoUiSounds" & goto menu
if "%pick%"=="6" call :run "-SkipTaskbarBadge -SkipPowerPlan -SkipPcName -SkipDesktopMenu" & goto menu
if "%pick%"=="7" goto own
goto menu

:own
echo.
echo    Examples:  -Mode Light -SkipSounds      -AccentColor #B57CFF -SkipPcName
echo    Full list: Get-Help .\Install-S7RdTheme.ps1 -Full
echo.
set "opts="
set /p "opts=    Options: "
call :run "%opts%"
goto menu

:uninstall
echo.
choice /c YN /n /m "    Restore your original Windows look and remove S7R-d? [Y/N] "
if errorlevel 2 goto menu
call :run "-Uninstall"
goto menu

:run
echo.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install-S7RdTheme.ps1" %~1
echo.
pause
exit /b 0

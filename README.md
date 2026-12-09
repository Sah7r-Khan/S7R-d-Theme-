# S7R-d [BUILT DIFFERENT] — Windows 11 Theme

Two tools for Windows 11:

| | **S7R-d Studio** (`S7Rd-Studio.ps1`) | **Installer** (`Install-S7RdTheme.ps1`) |
|---|---|---|
| What | Live look-and-feel editor with a Windows 11 style window | Full theme install: sounds, Recycle Bin icons, lock screen |
| Admin rights | **Not needed** | Needed (copies files into Windows folders) |
| Changes | Instant, per-user, undoable one by one | Reverted as a whole with `-Uninstall` |

Everything is 100% local: no network connections, no telemetry.

## Quick start

1. Download or clone this repository. Put your pictures in `Wallpapers\`. A file whose name contains the word *Lock*, *Login* or *Logon* is used for the lock screen.
2. Double-click **`S7Rd-Studio.cmd`**.
3. Click **Apply the S7R-d look** on the Home page, or adjust things page by page.

If Windows blocks the files after a download, right-click the ZIP, choose **Properties**, tick **Unblock**, and extract it again.

## S7R-d Studio

### Features
- **Real-time.** Every change applies to Windows immediately. You don't need to sign out, and Explorer only needs a refresh for the two settings that require it.
- **Two-way sync.** If you change something in Windows Settings while Studio is open, Studio notices within 1.5 seconds and updates itself.
- **Colors.** Dark or light mode for Windows and for apps, transparency, and accent color (14 presets, a hex box and RGB sliders). The accent applies live as you drag, with a preview of a window and taskbar. Studio writes the full Windows 11 *AccentPalette*, so Start and the taskbar use matching shades.
- **Wallpaper.** A gallery that loads thumbnails in the background without freezing the window. Click a picture to apply it. Fit modes: Fill, Fit, Stretch, Center, Span and Tile. You can add your own folders, and start a slideshow of the gallery.
- **Taskbar and Start.** Alignment, search box style, Task View, Widgets, seconds on the clock, *End task* on right-click, and Start layout.
- **File Explorer.** File extensions, hidden files, and the classic right-click menu.
- **Profiles.** 8 built-in looks. You can save, apply, import and export your own as `.json` files.
- **Safety net.** Undo (Ctrl+Z) works for every change. **Restore my original look** puts back everything at once.
- **Responsive window.** The navigation collapses to icons when the window is narrow, and the color preview moves below the editor. Studio follows dark/light mode and your accent, and can use the optional Mica backdrop on Windows 11 22H2+.
- **System page.** Runs the full installer (install, verify, uninstall) and shows its output live inside Studio.

Keyboard shortcuts: `Ctrl+Z` undo · `Ctrl+1`–`Ctrl+7` switch pages · `F5` refresh.

### Why it does not harm your computer
- It runs as a normal user. It writes only to your own settings (`HKEY_CURRENT_USER`) and never touches system files, services, drivers or other users.
- Only an **allow-list** of about 27 known display settings can be written. Any other key is refused, including keys listed in a modified data file.
- The first time Studio starts, it saves a snapshot of every setting it can change (`%LOCALAPPDATA%\S7Rd\studio-snapshot.json`). **Restore my original look** puts back only the values that differ, so things like Windows Spotlight keep running.
- If Windows protects a setting on your PC (Widgets on some builds), Studio tells you and changes nothing.

### Command line
```powershell
.\S7Rd-Studio.ps1                                  # open the window
.\S7Rd-Studio.ps1 -ListProfiles
.\S7Rd-Studio.ps1 -ApplyProfile 'Midnight Ocean'   # or a saved name, or a .json path
.\S7Rd-Studio.ps1 -ApplyProfile .\my-look.json -RestartExplorer
.\S7Rd-Studio.ps1 -ExportCurrent .\my-look.json
.\S7Rd-Studio.ps1 -RestoreOriginal -RestartExplorer
.\S7Rd-Studio.ps1 -SelfTest                        # built-in tests; changes nothing
```

### Profile format
```json
{
  "Name": "My look",
  "AppsMode": "Dark", "SystemMode": "Dark",
  "Accent": "#8A2BE2", "AccentOnTaskbar": true, "AccentOnTitleBars": true, "Transparency": true,
  "Wallpaper": "S7Rd-Wallpaper-Hero-4K.jpg", "WallpaperStyle": "Fill",
  "TaskbarAlign": "Left", "SearchMode": "Icon", "TaskView": true, "Widgets": false,
  "ClockSeconds": true, "EndTask": true, "StartLayout": "MorePins",
  "ShowExtensions": true, "ShowHidden": false, "ClassicMenu": true
}
```
Every key except `Name` is optional. Only the keys present are applied. `Wallpaper` can be a full path, a file name from the gallery, or `hero`.

## Installer (v8.3)

**Building the full pack:** `python3 tools/build-package.py --out dist --wallpapers <jpg dir> --lively <S7Rd-Lively.zip> [--base <old pack>]` produces `S7R-d-Theme-Pack-v<version>.zip` with every asset (missing icons and cursors are generated) and a fresh manifest.

Double-click **`1-Install.cmd`** (or `2-Preview-DryRun.cmd` first to see the plan without changing anything).

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-S7RdTheme.ps1            # install everything
.\Install-S7RdTheme.ps1 -DryRun                                             # show actions only
.\Install-S7RdTheme.ps1 -Verify                                             # PASS/FAIL report
.\Install-S7RdTheme.ps1 -Uninstall                                          # restore your old look
.\Install-S7RdTheme.ps1 -SkipTaskbarBadge -SkipPcName -Mode Light           # pick and choose
```
Run `Get-Help .\Install-S7RdTheme.ps1 -Full` for every option. Exit codes: `0` OK, `1` error, `2` problems found by `-Verify`.

It installs wallpapers (slideshow), accent and dark mode, lock screen, a voice sound scheme, 113 icons (Recycle Bin, This PC, folders, drives, ~85 file types), 17 cursors, Windows branding, the PC name, a Start-menu folder, the account picture, and **the S7R-d taskbar badge**.

**New in v8.3: S7R-d everywhere, 3D badge, new wallpapers and scenes**
- **More of Windows says S7R-d**, all of it restored by `-Uninstall`:
  - the system drive shows as *S7R-d (C:)* in File Explorer (only the label Explorer shows; the disk is untouched);
  - *S7R-d Network* and *S7R-d Control Panel*, next to *S7R-d Bin* and the renamed This PC;
  - the PC description reads *S7R-d | BUILT DIFFERENT*;
  - a power plan named *S7R-d* (a copy of your current plan with the same settings) is made active (`-SkipPowerPlan`);
  - right-click the desktop for **S7R-d Studio** (`-SkipDesktopMenu`).
- **Taskbar badge v8: permanent and 3D.** A per-user scheduled task starts it at sign-in and brings it back within 5 minutes if it ever stops. New looks: *Extruded 3D* (default), *Glass pill*, *Chrome* and *Neon*. There's a *BUILT DIFFERENT* tagline layout and a 3D flip animation. Right-click > *Look* switches looks instantly. *Hide until next sign-in* hides it, and Start > S7R-d > *S7R-d Taskbar Badge* shows it again.
- **8 new 4K wallpapers** (designs 23–30) with your portrait blended in translucently: contours, halftone, glitch hologram, nebula, constellation, neon tunnel, crystal glass, bolt monument. `Wallpaper-Source/make-s7rd-wallpapers.py <portrait.png>` renders them. The images aren't in the repo because they contain your photo.
- **Lively wallpaper: 5 3D scenes.** Classic bolt, hex tunnel, synthwave valley, galaxy and hex wave field. Pick one in Lively's settings, have it change every few minutes, or double-click the desktop to switch.
- Some names can't be changed safely: the Windows edition text ("Windows 11 Home/Pro") and the Microsoft account name. Changing them would need system files patched or your account edited, so the installer leaves them alone.

**New in v8.2: tone-only sound scheme**
- 27 synthesized S7R-d tones (no voices) are mapped to **66 Windows sound events**: system, sign-in, power and battery, devices, notifications, all 10 alarm and call ringtones, windows and menus, and File Explorer. Events that don't exist on a PC are skipped, so no new keys are created.
- Window, menu and click sounds are mixed about 12 dB quieter than alerts. `-NoUiSounds` turns them off, and `-VoiceSounds` restores the older voice clips.
- `Sound-Source/make-s7rd-tones.py` regenerates the tones and gives the same files every run.

**New in v8.1**
- **The taskbar badge installs automatically.** It's started as you (not as admin), starts at every sign-in, and is removed by `-Uninstall`. `-SkipTaskbarBadge` turns it off. If you close it, reopen it from Start > S7R-d > *S7R-d Taskbar Badge*. To change its options, double-click it.
- **Cursor backgrounds are made transparent automatically.** `Repair-S7RdCursors.ps1` clears solid black or white squares from every frame and size of the installed `.cur`/`.ani` files. Your package files stay unchanged, so `SHA256SUMS.txt` still matches.
- S7R-d Studio is added to Start > S7R-d.
- The full Windows 11 accent palette is written, so Start and the taskbar use matching shades.
- Safer behaviour:
  - Explorer restart and the desktop-user check only affect your own session.
  - `-SkipWallpaper` is honored by the `.theme` file.
  - Elevation always uses Windows PowerShell.
  - Uninstall deletes the `(Default)` icon values it created.

**Taskbar badge v7.1** (`TaskbarBadge\S7Rd-TaskbarBadge.ps1`, now v8.0; see above)
- Adds `-NoStart`, a *Clock and date* live-info option, and a Start-menu shortcut to start the badge again.
- Stop and uninstall only touch your own session.
- Hand-edited settings can no longer crash the options window.

## Package layout
```
S7R-d Setup.cmd           menu for everything (install, preview, verify, studio, custom, uninstall)
START-HERE.html, CHANGELOG.md   guide and version history
1-Install.cmd ... 8-Restore-ShortcutIcons.cmd   launchers (install, preview, verify, uninstall, badge, shortcut icons)
Install-S7RdTheme.ps1     full installer (admin)
Repair-S7RdCursors.ps1    transparent cursor backgrounds (run by the installer; also standalone)
S7Rd-Studio.cmd / .ps1    live editor (no admin)
TaskbarBadge\             S7Rd-TaskbarBadge.ps1 + Install/Options/Preview/Reset launchers
Apply-S7RdShortcutIcons.ps1, Sign-S7RdScripts.ps1   optional tools
Animated\Lively-Source\   editable source of the Lively 3D wallpaper
Sound-Source\            tone generator (Python)
Wallpaper-Source\        portrait wallpaper generator (Python)
Icon-Source\             3D icon set, OEM logo and account picture generator (Python)
Cursor-Source\           static cursor generator, 32-128 px (Python)
tools\build-package.py   builds the complete self-contained zip (+ SHA256SUMS.txt)
Wallpapers\ Sounds\ Icons\ Cursors\ Branding\ AccountPicture\   assets (checked against SHA256SUMS.txt)
```

Requirements: Windows 10 or 11 (designed for Windows 11) and Windows PowerShell 5.1 (built in) or PowerShell 7.

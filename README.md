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

## Installer (v5.0)

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-S7RdTheme.ps1            # install
.\Install-S7RdTheme.ps1 -SlideshowMinutes 10 -Shuffle -RestorePoint
.\Install-S7RdTheme.ps1 -DryRun                                             # show actions only
.\Install-S7RdTheme.ps1 -Verify                                             # PASS/FAIL report
.\Install-S7RdTheme.ps1 -Uninstall
.\Install-S7RdTheme.ps1 -GenerateManifest                                   # write SHA256SUMS.txt
```
Run `Get-Help .\Install-S7RdTheme.ps1 -Full` for every option. Exit codes: `0` OK, `1` error, `2` problems found by `-Verify`.

**Changes in v5.0**
- The backup is now stored per user in `%LOCALAPPDATA%\S7Rd`. A v4 backup in ProgramData is still read.
- Backup entries are checked against an allow-list, and uninstall only re-applies `.theme` files from Windows' own theme folders. A tampered `backup.json` can no longer be used to write arbitrary registry keys as admin.
- Uninstall now removes values and keys that did not exist before install. This fixes the blank Recycle Bin icon and leftover sound paths.
- `-SkipWallpaper` is now honored by the generated `.theme` file.
- The backup is saved after every step, so closing the window mid-install is safe.
- Explorer is restarted for your session only, and the installer never starts an elevated shell.
- `-Verify` checks the options you actually installed with.
- Files not listed in `SHA256SUMS.txt` are skipped (use `-AllowUnlisted` to include them).
- Old wallpapers are cleared before copying, so stale images no longer appear in the slideshow.
- The accent sets the full Windows 11 palette.
- Elevation works from PowerShell ISE and VS Code.

## Package layout
```
S7Rd-Studio.cmd           double-click launcher
S7Rd-Studio.ps1           live editor (no admin)
Install-S7RdTheme.ps1     full installer (admin)
Wallpapers\               .jpg/.png/.bmp; S7Rd-Wallpaper-Hero-4K.jpg is the default; *Lock* = lock screen
Sounds\                   S7Rd-Notify.wav, S7Rd-Startup.wav, S7Rd-Shutdown.wav (optional)
Icons\                    S7Rd-RecycleEmpty.ico, S7Rd-RecycleFull.ico, S7Rd-App.ico (optional)
```

Requirements: Windows 10 or 11 (designed for Windows 11) and Windows PowerShell 5.1 (built in) or PowerShell 7.

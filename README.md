# S7R-d [BUILT DIFFERENT]

**A complete, local-first Windows 11 theme pack and visual customization toolkit.**

S7R-d combines a live customization studio, a full installer, wallpapers, sounds, icons, cursors, taskbar integration, and safe uninstall/restore workflows in one Windows package.

> [!IMPORTANT]
> This project modifies Windows visual settings and may require administrator access for the full installer. Use a PowerShell execution policy that allows scripts, review `-DryRun` before installation, and keep a recovery point.

## Choose a tool

| Tool | Purpose | Administrator |
| --- | --- | --- |
| [S7R-d Studio](S7Rd-Studio.ps1) | Live, reversible customization of Windows colors, wallpaper, taskbar, and Explorer | No |
| [Full installer](Install-S7RdTheme.ps1) | Complete theme package with branding, assets, sounds, icons, cursors, and system integration | Yes |
| [Setup menu](S7R-d%20Setup.cmd) | Guided install, preview, verify, studio, badge, and uninstall options | Sometimes |

## Features

- Live dark/light mode and full accent palette
- 30+ photo-free 4K wallpapers and lock-screen support
- Wallpaper slideshow and optional Lively animated scenes
- Custom icons, cursors, sound scheme, account picture, and desktop branding
- S7R-d taskbar badge with quick actions and optional CPU/RAM/clock display
- Live S7R-d Studio with profiles, undo, and original-look restoration
- Dry-run previews, verification reports, and reversible uninstall
- Local operation with no telemetry or network requirement

## Quick start

### Safe preview

```cmd
2-Preview-DryRun.cmd
```

### Install from Windows

1. Extract the complete folder before running it.
2. If downloaded as a ZIP, unblock and extract all files.
3. Double-click `S7R-d Setup.cmd`.
4. Choose `1` to install or open `S7Rd-Studio.cmd` for live, per-user edits.

PowerShell equivalent:

```powershell
powershell -ExecutionPolicy Bypass -File .\Install-S7RdTheme.ps1
```

Preview or verify before making changes:

```powershell
.\Install-S7RdTheme.ps1 -DryRun
.\Install-S7RdTheme.ps1 -Verify
```

Uninstall or restore:

```powershell
.\Install-S7RdTheme.ps1 -Uninstall
```

## S7R-d Studio

Studio is the recommended option for experimenting with the theme because it does not require administrator access.

```powershell
.\S7Rd-Studio.ps1
.\S7Rd-Studio.ps1 -SelfTest
.\S7Rd-Studio.ps1 -ApplyProfile 'Midnight Ocean'
.\S7Rd-Studio.ps1 -RestoreOriginal -RestartExplorer
```

Studio can change colors, accent, wallpaper, taskbar alignment, search, widgets, clock seconds, Explorer visibility, profiles, and other supported Windows settings. Use `Ctrl+Z` to undo changes or restore the original snapshot.

## Included assets

- `Wallpapers/` - static and slideshow images
- `Icons/` - folder, drive, device, and file-type icons
- `Cursors/` - static and animated cursor sets
- `Sounds/` - custom Windows event tones
- `Animated/` - optional Lively animated wallpaper package
- `TaskbarBadge/` - badge app, launcher, installer, and settings
- `Wallpapers/` and `Icons/` source generators
- `tools/build-package.py` - builds a complete distributable ZIP

## Building a package

```bash
python tools/build-package.py --out dist --wallpapers <wallpaper-directory>
```

The package builder can create a self-contained ZIP plus a fresh `SHA256SUMS.txt`.

## Requirements

- Windows 10 or Windows 11
- Windows PowerShell 5.1 or PowerShell 7
- Administrator rights for the full installer
- Administrator rights may also be needed for system branding operations

## Documentation

- [Startup guide](START-HERE.html)
- [Changelog](CHANGELOG.md)

## Safety

The full installer creates backups before changing supported settings and provides uninstall and verification commands. Studio limits writes to an allow-list of supported display settings. System files and device drivers are not modified.

## License

MIT License. Copyright (c) 2026 Sah7r-Khan.

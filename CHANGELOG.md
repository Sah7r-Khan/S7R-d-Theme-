# Changelog

## 8.4.0
- **No personal photo anywhere in the pack.**
  - Wallpapers: 30 logo-only 4K designs (neon hexagon, synthwave, 3D bolt, aurora, neon rings, grid floor, giant title, circuit, lightning, equalizer, hex grid, spotlight, split panel, bokeh, glass card, nebula, light beams) in violet, magenta, indigo and royal, with 4 layouts.
  - The earlier photo wallpapers (the 20 originals and the portrait designs) are no longer included. Reinstalling deletes them from the installed folder and from S7R-d Studio's slideshow copies.
  - The Lively animated wallpaper no longer contains a portrait; its "Portrait visibility" setting is gone.
- **Taskbar badge quick actions** (right-click > Quick actions):
  - Next wallpaper (Ctrl+Alt+W): moves the Windows slideshow on, or steps through the S7R-d folder.
  - Light mode on/off (Ctrl+Alt+D).
  - Auto dark at night (7 PM to 7 AM), which switches only when night starts or ends, so a manual change in between is kept.
  - Open S7R-d Studio (Ctrl+Alt+S) and Open wallpapers folder.
  - Keyboard shortcuts can be turned off in the same menu.
- **Faster install:** wallpapers are checked by reading only their size, not by loading each 4K picture.

## 8.3.5
- **No more PowerShell windows:**
  - The taskbar badge, its keep-alive task, its sign-in entry and its shortcuts now start through `S7Rd-Launcher.exe`, a tiny windowless launcher compiled on your PC at install time from `TaskbarBadge/S7Rd-Launcher.cs`.
  - If the badge is already running, the 5-minute keep-alive check starts nothing at all.
  - S7R-d Studio (Start menu and desktop right-click) opens the same way, so no console window appears.
  - If the launcher can't be built, everything falls back to hidden PowerShell as before.
- **46 new wallpapers** (`Wallpaper-Source/make-s7rd-portrait-clean.py`):
  - 30 portrait designs: your photo is studio-relit (brighter, lifted shadows, a soft key light on the face, natural colours), placed right, left or centred, in violet, magenta, indigo and royal themes, across 18 backgrounds.
  - 16 logo-only designs without your photo, in 4 layouts: centred name, 3D bolt above the name, name on the left, giant title.
  - The S7R-d name always sits on a soft dark pad, so busy backgrounds never make it hard to read.
- The lock-screen image is no longer removed and re-copied on every reinstall.

## 8.3.4
- **New clean portrait wallpapers** (`Wallpaper-Source/make-s7rd-portrait-clean.py`): Studio, Neon Hex, Synthwave, Bolt Power, Aurora and Magazine.
  - Your photo stays at its own resolution and in its natural colours, with no filters on the face.
  - Glow, shapes and the wordmark sit only behind or beside you.
  - The straight cuts at the shoulders are faded out softly.
- The effect-heavy designs 23–30 (contours, halftone, glitch, shards…) are no longer in the pack.
- Your original wallpapers are included exactly as they are, with no upscaling or sharpening.
- **Installer:**
  - S7R-d wallpapers from earlier versions that are no longer in the pack are removed from the installed folder, so they leave the slideshow.
  - Fixed the 8.3.3 copy fix: when it was given a folder (Sounds, Wallpapers, Cursors) it could move the whole folder aside while a file was locked. It now always works file by file.

## 8.3.3
- Reinstalling no longer stops with "cannot be performed on a file with a user-mapped section open". Windows keeps the sounds, cursors and icons it is using open, so files that are already up to date are now skipped. A locked file that changed is moved aside and replaced. A file that still can't be replaced only gives a warning.

## 8.3.2
- **Taskbar badge 8.1, permanent autostart:**
  - The scheduled task is now registered from task XML. The old cmdlet-built 5-minute repetition was rejected on some Windows builds, so the task was never created.
  - The Run key is kept as a second autostart. At sign-in it hands over to the task, or starts the badge itself if there is no task.
  - Install and runtime errors go to `%LOCALAPPDATA%\S7Rd\TaskbarBadge\badge.log`.
  - `-Verify` now reports the scheduled task state.

## 8.3.1
- Account picture now works: Windows only lets SYSTEM write the account-picture registry values, so the installer writes them (and uninstall restores them) through a temporary SYSTEM task that is deleted right after. The picture files stay in `C:\ProgramData\S7Rd\AccountPicture`.

## 8.3
- **S7R-d everywhere:**
  - "S7R-d (C:)" display label in File Explorer;
  - S7R-d Network and S7R-d Control Panel names;
  - PC description;
  - "S7R-d" power plan (`-SkipPowerPlan`);
  - S7R-d Studio in the desktop right-click menu (`-SkipDesktopMenu`).
  - Uninstall restores all of these.
- **Taskbar badge 8.0:**
  - permanent through a per-user scheduled task (starts at sign-in, 5-minute watchdog);
  - Extruded 3D, Glass pill, Chrome and Neon looks;
  - tagline layout and 3D flip;
  - "Hide until next sign-in";
  - errors no longer close it.
- **Lively wallpaper:** 5 3D scenes (classic, hex tunnel, synthwave, galaxy, hex wave field) with auto-cycle and double-click to switch.
- **New generators:**
  - `Wallpaper-Source/` makes 8 portrait wallpapers;
  - `Icon-Source/` makes 59 3D icons, the OEM logo and the account picture;
  - `Cursor-Source/` makes 15 static cursors at 32–128 px.
- **Packaging:**
  - `S7R-d Setup.cmd` menu;
  - `START-HERE.html` guide;
  - `tools/build-package.py` builds the full, self-contained zip with a fresh `SHA256SUMS.txt`.

## 8.2
- Tone-only sound scheme: 27 synthesized S7R-d tones mapped to 66 Windows events (`-NoUiSounds`, `-VoiceSounds`).
- **Lively fixes:**
  - RAM and NET now show real values;
  - the equalizer decays when music stops;
  - no fake battery on desktops;
  - lighter on the GPU.

## 8.1
- The taskbar badge installs automatically and starts as the signed-in user.
- Cursor backgrounds are made transparent (`Repair-S7RdCursors.ps1`).
- The full Windows 11 accent palette is written, and S7R-d Studio is added to the Start menu.
- **Safety fixes:**
  - Explorer restart only affects your own session;
  - `-SkipWallpaper` is honored by the `.theme` file;
  - elevation always uses Windows PowerShell;
  - uninstall removes the icon values it created.

## 8.0
- 3D icon set for folders, drives, devices and about 85 file types; animated glint cursors; taskbar badge v7.

## 5.0
- S7R-d Studio live editor: real-time, no admin, undo, profiles, restore original look.

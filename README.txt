S7R-d [BUILT DIFFERENT] - Windows 11 Theme Pack v8.3
====================================================

WHAT IS NEW IN v8.3 - S7R-d EVERYWHERE, 3D BADGE, NEW WALLPAPERS
  * More of Windows is named S7R-d (all undone by 4-Uninstall.cmd): "S7R-d (C:)" in File Explorer
    (display label only, the disk is not touched), "S7R-d Network", "S7R-d Control Panel", PC description
    "S7R-d | BUILT DIFFERENT", a power plan called "S7R-d" (copy of your current plan, -SkipPowerPlan),
    and "S7R-d Studio" in the desktop right-click menu (-SkipDesktopMenu).
  * Taskbar badge v8.0 - PERMANENT: a scheduled task (your account only, no admin) starts it at sign-in and
    restarts it within 5 minutes if it ever stops. 3D looks: Extruded 3D, Glass pill, Chrome, Neon;
    new "BUILT DIFFERENT" tagline layout; 3D flip animation. Right-click > Look to switch.
    "Hide until next sign-in" hides it; Start > S7R-d > "S7R-d Taskbar Badge" shows it again.
  * 8 new 4K wallpapers (Rotate-23 ... Rotate-30) with your portrait blended in translucently.
    Copy them into Wallpapers\ and run "Install-S7RdTheme.ps1 -GenerateManifest" once.
  * Lively wallpaper: 5 3D scenes (classic, hex tunnel, synthwave, galaxy, hex wave field). Choose in
    Lively's customise panel, auto-change every N minutes, or double-click the desktop to switch.
  * Not changeable safely: the "Windows 11 Home/Pro" edition text and your Microsoft account name.

WHAT IS NEW IN v8.2 - SOUNDS: TONES ONLY, EVERY WINDOWS EVENT
  * 27 new S7R-d tones (no voices), all built on one brand motif (D - A - D, glassy bell + electric spark).
    They cover 66 Windows sound events: Default Beep, Asterisk, Exclamation, Critical Stop, Question, Program Error,
    UAC, theme change, sign-in, sign-out, shutdown, unlock, low / critical battery, device connect / disconnect / fail,
    print complete, notifications (default, message, SMS, mail, reminder), alarm and call ringtones (all 10 each),
    window open / close / minimise / maximise / restore, menus, and File Explorer (navigation click, empty Recycle Bin,
    blocked pop-up, information bar).
  * Window, menu and navigation sounds are deliberately very quiet. Don't want them? Install with -NoUiSounds.
  * Want the voice clips back for startup / notify / alert? Install with -VoiceSounds.
  * Sound-Source\make-s7rd-tones.py regenerates every tone (Python + numpy + scipy).
  * New .wav files are not in the old SHA256SUMS.txt yet: the installer only warns. Run
    "Install-S7RdTheme.ps1 -GenerateManifest" once to refresh the manifest.
  * Animated\S7Rd-Lively.zip fixed: RAM/NET bars now show real data, equalizer settles when music stops,
    no fake "BAT 100%" on desktops, lighter on the GPU.

WHAT IS NEW IN v8.1
  * TASKBAR BADGE IS NOW AUTOMATIC: 1-Install.cmd installs the glowing "S7R-d + bolt" next to the Start button,
    starts it, and sets it to start at every sign-in. Nothing extra to click. 4-Uninstall.cmd removes it.
    Do not want it? Run the installer with -SkipTaskbarBadge (5-/6-...TaskbarBadge.cmd still work on their own).
    Closed it by accident? Start > S7R-d > "S7R-d Taskbar Badge". Options: double-click the badge.
    New in the badge (v7.1): "Clock and date" live-info option, safer stop/uninstall (your session only).
  * S7R-d Studio (live theme editor, no admin) now also appears in Start > S7R-d when S7Rd-Studio.ps1 is in the pack.
  * Accent: full Windows 11 accent palette is written, so Start, taskbar, buttons and links all use matching violets.
  * Safer: Explorer restart and the desktop-user check only touch YOUR session; -SkipWallpaper is honored by the
    .theme file; elevation always uses Windows PowerShell (works when started from ISE / VS Code); uninstall now
    really deletes the icon values it created.

WHAT IS NEW IN v8.0  (on top of v7.0)
  ICONS - 113 icons now, and the theme reaches almost every icon you see on the PC:
    * 42 new icons: file types (TXT LOG MD INI JSON XML CSV DOC RTF ZIP ISO, image, audio, video, PowerShell, BAT,
      PY JS HTML CSS C++ C# JAVA SQL SH, DLL SYS MSI APK torrent, font, unknown/generic file), generic App, network drive,
      palette, rocket, bug, compass, bulb, chart, plus the shortcut-arrow overlay (small S7R-d bolt badge).
    * The installer now also applies: unknown/generic file, generic document, generic program, removable / network /
      disconnected / optical / RAM drives, the shortcut overlay, and about 85 file extensions (txt docx xlsx pptx pdf zip
      rar 7z iso jpg png mp3 mp4 ps1 py js html cpp dll msi apk ttf ...). Everything is backed up and restored by 4-Uninstall.
    * 7-Apply-ShortcutIcons.cmd (opt-in): gives every Desktop and Start-menu SHORTCUT the closest S7R-d icon
      (browser, mail, chat, music, games, code ...). Shows a preview first. 8-Restore-ShortcutIcons.cmd undoes it.
  HARDENING
    * Badge: second start-up guard, no duplicate timers.  Installer: every registry/file change is backed up first.
    * Optional-Sign-Scripts-This-PC.cmd: signs all scripts with a certificate that exists only on your PC (for the
      AllSigned policy / "not digitally signed" messages). Optional-Remove-Signing-Certificate.cmd removes it.

HONEST LIMITS
    * Icons that live INSIDE a program (the .exe of Chrome, Steam, Photoshop ...) are not changed on purpose - editing
      other programs' files would break them and their updates. Their SHORTCUTS can be themed with step 7.
    * Windows cannot give a public "digitally signed" status without a paid code-signing certificate. The pack is
      unsigned by default; the optional local signing above fixes the message on your own PC only.
    * Microsoft-account users: Windows may re-sync the online account picture.

QUICK START
  1. Extract the whole zip (do not run from inside the zip).
  2. Double-click 2-Preview-DryRun.cmd   -> shows the plan, changes NOTHING.
  3. Double-click 1-Install.cmd           -> accept the admin (UAC) prompt. Explorer restarts once.
  4. RESTART the PC once (PC name + sounds).  Then run 3-Verify.cmd (all PASS).
  5. The S7R-d taskbar badge is installed and started automatically by step 3 (6-Uninstall-TaskbarBadge.cmd removes
     only the badge; 5-Install-TaskbarBadge.cmd re-installs it).
     Windows 11: turn Widgets off (Settings > Personalization > Taskbar) if you want the left edge free.
  Undo everything: 4-Uninstall.cmd (restores old theme, cursors, sounds, icons, PC name).

WHAT YOU GET
  Wallpapers\   14 images in true 3840x2160: your 9 designs + 5 new 3D-logo designs,
                a faint violet portrait in the background of every image.
                Slideshow every 30 min (change with -SlideshowMinutes / -Shuffle).
  Sounds\       voice-branded scheme: "S7R-d. Built different." at startup, "S7R-d. Signing off."
                at shutdown, "S7R-d" on notifications, "Warning" on alerts, + connect/disconnect/unlock/error.
  Cursors\      19 cursors: Arrow + Hand have a live glint (use Install-StaticCursors.cmd for plain), busy + working are animated rings.
  Icons\        3D app icon + 3D Recycle Bin empty/full. Icons\3D\ = all 16 3D icons (ICO + PNG).
  Branding\     OEM logo shown in Settings > System > About.
  Animated\     realtime 3D wallpaper for the free "Lively Wallpaper" app:
                  - S7Rd-Lively.zip  (Lively: click + / drag the zip in)
                  - S7Rd-Lively\index.html  (double-click to preview in any browser)
                  - S7Rd-Live-PC-1920x1080.mp4  (plain video loop for any video-wallpaper app)
                Realtime: clock, CPU/RAM/network (Lively), battery, reacts to music, mouse parallax,
                adaptive quality, works in any resolution, portrait or landscape.
  Brand\        logos (PNG/SVG), avatar logos, colors.
  Design-Source\ layered Photoshop files (.psd) for every wallpaper + brand kit.

WHERE "S7R-d" APPEARS
  Settings > System > About (manufacturer, model, logo), winver "licensed to" (owner/organization),
  Device name (the PC name), "This PC" label, Recycle Bin label, wallpapers, lock screen, sounds,
  cursors, icons, Lively wallpaper, installer window title.
  NOT changed (Windows protects these, editing system files is unsafe): the words "Windows" in the
  title bars, Start button and boot screen.

OPTIONS
  .\Install-S7RdTheme.ps1 -PcName "S7R-d-PC"     custom PC name (max 15 chars)
  .\Install-S7RdTheme.ps1 -SkipPcName            keep the old PC name
  .\Install-S7RdTheme.ps1 -SkipCursors -SkipSounds
  .\Install-S7RdTheme.ps1 -SlideshowMinutes 10 -Shuffle
  .\Install-S7RdTheme.ps1 -Mode Light -AccentColor "#FF2D9E"
  .\Install-S7RdTheme.ps1 -RestorePoint          make a System Restore point first

NOTES
  - The PC name change needs a restart and is skipped on domain-joined (work) PCs.
    If a program or network share depends on the old PC name, use Install-KeepPCName.cmd.
  - Windows Home usually ignores the lock-screen policy: set it manually once.
  - Your original settings are saved to C:\ProgramData\S7Rd\backup.json BEFORE any change.
    Logs: C:\ProgramData\S7Rd\Logs
  - SmartScreen warning: right-click the zip > Properties > Unblock, then extract again.
  - No network/telemetry code in the script. Check:
    Select-String .\Install-S7RdTheme.ps1 -Pattern "WebClient|Invoke-WebRequest|Invoke-Expression|curl"

ROMAN URDU
  1. Zip ko poora extract karein. 2. 2-Preview-DryRun.cmd (kuch change nahi hota).
  3. 1-Install.cmd chalayein, Admin allow karein. 4. PC ek baar Restart karein. 5. 3-Verify.cmd se check.
  Wapas original: 4-Uninstall.cmd. Animated wallpaper ke liye Lively Wallpaper app mein Animated\S7Rd-Lively.zip add karein.

#Requires -Version 5.1
<#
.SYNOPSIS
    S7R-d [BUILT DIFFERENT] - Windows 11 Theme Installer (v8.2)

.DESCRIPTION
    Installs and applies the S7R-d theme: wallpapers (static or slideshow), accent
    color, dark/light mode, lock screen, sound scheme, Recycle Bin icons.
    100% local: this script makes NO network connections and sends NO data anywhere.

    v8.1 adds
      - v8.2: tone-only S7R-d sound scheme (27 synthesised sounds, no voices) for every Windows
        sound event: system, sign-in, battery, devices, notifications, alarms/calls, windows,
        menus and Explorer. -VoiceSounds brings back the voice clips, -NoUiSounds keeps clicks quiet.
      - The S7R-d taskbar badge is installed automatically (glowing S7R-d + bolt next to
        the Start button, follows accent/dark mode live). Skip it with -SkipTaskbarBadge.
        It is started as the signed-in user (never elevated) and removed by -Uninstall.
      - S7R-d Studio (live theme editor) added to Start > S7R-d when present in the package
      - Windows 11 AccentPalette + Start/taskbar shades written, so every accent surface matches
      - Explorer restart and desktop-owner check limited to YOUR session (other signed-in
        users are no longer affected)
      - -SkipWallpaper is honored by the generated .theme file
      - Elevation always relaunches Windows PowerShell (works from ISE / VS Code too)
      - Uninstall deletes (Default) values it created instead of leaving them empty
      - Cursor backgrounds are made transparent automatically (Repair-S7RdCursors.ps1)

    v6.0 adds
      - 17 matching mouse cursors (2 animated), smaller and sharper
      - Voice-branded sound scheme ("S7R-d. Built different.") for startup,
        shutdown, notifications, alerts, USB connect/disconnect, unlock, errors
      - S7R-d branding: OEM info (Settings > System > About), registered owner,
        'This PC' label, Recycle Bin label, and the PC name (-PcName, default S7R-d)
      - Faint portrait watermark in every wallpaper, 3D logos, 13+ slideshow images
      - Everything is restored by -Uninstall (including the old PC name)

    v4.0 highlights
      - Wallpaper slideshow (auto-detects every non-lock image, JPG/PNG/BMP)
      - .theme file is generated automatically (no pre-built S7Rd.theme needed)
      - Backup is taken BEFORE anything changes (v3.0 saved it after the theme
        was applied, so the "original" wallpaper in the backup was wrong)
      - Uninstall re-applies your ORIGINAL Windows theme
      - -DryRun now really changes nothing, including with -Uninstall
      - -Verify health check (PASS/FAIL report, no admin needed)
      - Wrong-profile protection, Constrained Language Mode check
      - Manifest path-traversal guard + warning for unlisted files
      - Corrupt/unreadable images are skipped instead of being installed
      - Log rotation (keeps newest 10), progress bar, results summary, exit codes
      - ASCII-only source (safe in Windows PowerShell 5.1)

.PARAMETER Uninstall          Revert everything using the saved backup.
.PARAMETER Verify             Check that the theme is installed correctly (read-only).
.PARAMETER DryRun             Show actions without changing the system.
.PARAMETER Mode               Dark (default), Light, or Keep.
.PARAMETER AccentColor        Hex color, default #8A2BE2.
.PARAMETER NoSlideshow        Use a single static wallpaper instead of the slideshow.
.PARAMETER SlideshowMinutes   Slideshow interval: 1, 10, 30 (default), 60, 360 or 1440.
.PARAMETER Shuffle            Shuffle slideshow order.
.PARAMETER RestorePoint       Create a system restore point before changes.
.PARAMETER NoExplorerRestart  Do not restart Explorer at the end.
.PARAMETER GenerateManifest   Create SHA256SUMS.txt for all package assets, then exit.
.PARAMETER Force              Continue even if the desktop user differs from the admin user.
.PARAMETER NoPause            Do not wait for Enter at the end of an elevated window.
.PARAMETER PcName            New computer name (default S7R-d, max 15 chars, letters/digits/hyphen). Needs a restart.
.PARAMETER VoiceSounds          Use the older voice clips ("S7R-d. Built different.") instead of tones where available.
.PARAMETER NoUiSounds           Leave window open/close/minimise, menu and Explorer navigation clicks silent.
.PARAMETER SkipTaskbarBadge     Do not install the S7R-d taskbar badge (TaskbarBadge\S7Rd-TaskbarBadge.ps1).
.PARAMETER SkipPowerPlan        Do not create the "S7R-d" power plan (a copy of your current plan, made active).
.PARAMETER SkipDesktopMenu      Do not add "S7R-d Studio" to the desktop right-click menu.
.PARAMETER SkipCursors / SkipBranding / SkipPcName   Skip the cursor set, the OEM/owner/label branding, or the PC rename.
.PARAMETER SkipWallpaper / SkipAccent / SkipLockScreen / SkipSounds / SkipIcons / SkipThemeFile
                              Skip individual components.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\Install-S7RdTheme.ps1
.EXAMPLE
    .\Install-S7RdTheme.ps1 -SlideshowMinutes 10 -Shuffle -RestorePoint
.EXAMPLE
    .\Install-S7RdTheme.ps1 -DryRun
.EXAMPLE
    .\Install-S7RdTheme.ps1 -Verify
.EXAMPLE
    .\Install-S7RdTheme.ps1 -Uninstall

.NOTES
    Package layout:  Wallpapers\  (images; the one with Lock/Login/Logon in its name
                                   becomes the lock screen)
                     Sounds\      (optional .wav files)
                     Icons\       (optional .ico files)
    If you edit this file, save it as "UTF-8 with BOM" or keep it ASCII.
#>
[CmdletBinding()]
param(
    [switch]$Uninstall,
    [switch]$Verify,
    [switch]$DryRun,
    [ValidateSet('Dark', 'Light', 'Keep')][string]$Mode = 'Dark',
    [ValidatePattern('^#?[0-9A-Fa-f]{6}$')][string]$AccentColor = '#8A2BE2',
    [switch]$NoSlideshow,
    [ValidateSet(1, 10, 30, 60, 360, 1440)][int]$SlideshowMinutes = 30,
    [switch]$Shuffle,
    [switch]$RestorePoint,
    [switch]$NoExplorerRestart,
    [switch]$GenerateManifest,
    [switch]$Force,
    [switch]$NoPause,
    [switch]$SkipWallpaper,
    [switch]$SkipAccent,
    [switch]$SkipLockScreen,
    [switch]$SkipSounds,
    [switch]$SkipIcons,
    [switch]$SkipThemeFile,
    [switch]$SkipCursors,
    [switch]$StaticCursors,
    [switch]$SkipBranding,
    [switch]$SkipStartMenu,
    [switch]$SkipAccountPicture,
    [switch]$SkipPcName,
    [switch]$SkipTaskbarBadge,
    [switch]$SkipPowerPlan,
    [switch]$SkipDesktopMenu,
    [switch]$VoiceSounds,
    [switch]$NoUiSounds,
    [ValidatePattern('^[A-Za-z0-9][A-Za-z0-9-]{0,14}$')][string]$PcName = 'S7R-d',
    [switch]$Elevated
)

$ErrorActionPreference = 'Stop'
$script:DryRun = [bool]$DryRun
$Version = '8.3.4'

# ---------------------------------------------------------------
# Constants and paths
# ---------------------------------------------------------------
$AppRoot       = Join-Path $env:ProgramData 'S7Rd'
$LogDir        = Join-Path $AppRoot 'Logs'
$BackupFile    = Join-Path $AppRoot 'backup.json'
$Stamp         = Get-Date -Format 'yyyyMMdd-HHmmss'
$Action        = if ($Uninstall) { 'uninstall' } elseif ($Verify) { 'verify' } else { 'install' }
$LogFile       = Join-Path $LogDir "S7Rd-$Action-$Stamp.log"

$ThemeDestRoot = Join-Path $env:SystemRoot 'Resources\Themes\S7Rd'
$WallDest      = Join-Path $ThemeDestRoot 'Wallpapers'
$IconDest      = Join-Path $ThemeDestRoot 'Icons'
$SoundDest     = Join-Path $env:SystemRoot 'Media\S7Rd'
$ThemeFileDest = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes\S7Rd.theme'

$HeroName      = 'S7Rd-Wallpaper-Hero-4K.jpg'
$SchemeKey     = '.S7Rd'
$SchemeName    = 'S7R-d (BUILT DIFFERENT)'
$ThemeGuid     = '{5E7D0A64-8A2B-4E27-9C1D-57D2D0B7A001}'

$KeyDesktop    = 'HKCU:\Control Panel\Desktop'
$KeySlide      = 'HKCU:\Control Panel\Personalization\Desktop Slideshow'
$KeyWallType   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers'
$KeyThemes     = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes'
$KeyPers       = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
$KeyDwm        = 'HKCU:\Software\Microsoft\Windows\DWM'
$KeyAccent     = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
$KeyCsp        = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\PersonalizationCSP'
$BinClsidPath  = 'HKCU:\Software\Classes\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon'
$KeyBinCls     = 'HKCU:\Software\Classes\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}'
$KeyThisPc     = 'HKCU:\Software\Classes\CLSID\{20D04FE0-3AEA-1069-A2D8-08002B30309D}'
$KeyUserFiles  = 'HKCU:\Software\Classes\CLSID\{59031a47-3f72-44a7-89c5-5595fe6b30ee}'
$KeyNetworkCls = 'HKCU:\Software\Classes\CLSID\{F02C1A0D-BE21-4350-88B0-7367FC96EF3C}'
$KeyCplCls     = 'HKCU:\Software\Classes\CLSID\{5399E694-6CE5-4D6C-8FCE-1D8870FDCBA0}'
$KeyShellIcons = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Shell Icons'
$KeyDriveIcons = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\DriveIcons'
$KeyAcctPics   = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\AccountPicture\Users'
$IconBackupFile = Join-Path $AppRoot 'icons-backup.json'
$StartMenuDir  = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\S7R-d'
$InstallerCopy = Join-Path $AppRoot 'Installer\Install-S7RdTheme.ps1'
$KeyCursors    = 'HKCU:\Control Panel\Cursors'
$KeySchemes    = 'HKCU:\Control Panel\Cursors\Schemes'
$KeyOem        = 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\OEMInformation'
$KeyNt         = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
$KeyPcName     = 'HKLM:\SYSTEM\CurrentControlSet\Control\ComputerName\ComputerName'
$KeySrvParams  = 'HKLM:\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters'
$KeyDeskMenu   = 'HKCU:\Software\Classes\DesktopBackground\Shell\S7RdStudio'
$PowerPlanFile = Join-Path $env:ProgramData 'S7Rd\powerplan.json'
$BadgeTaskName = 'S7R-d Taskbar Badge'
$CursorDest    = Join-Path $ThemeDestRoot 'Cursors'
$CursorMap     = [ordered]@{
    Arrow = 'S7Rd-Arrow.cur'; Help = 'S7Rd-Help.cur'; AppStarting = 'S7Rd-Working.ani'; Wait = 'S7Rd-Busy.ani'
    Crosshair = 'S7Rd-Cross.cur'; IBeam = 'S7Rd-IBeam.cur'; NWPen = 'S7Rd-Pen.cur'; No = 'S7Rd-No.cur'
    SizeNS = 'S7Rd-SizeNS.cur'; SizeWE = 'S7Rd-SizeWE.cur'; SizeNWSE = 'S7Rd-SizeNWSE.cur'; SizeNESW = 'S7Rd-SizeNESW.cur'
    SizeAll = 'S7Rd-SizeAll.cur'; UpArrow = 'S7Rd-UpArrow.cur'; Hand = 'S7Rd-Hand.cur'; Pin = 'S7Rd-Pin.cur'; Person = 'S7Rd-Person.cur'
}
# v6.1: animated glint on Arrow and Hand (use -StaticCursors for plain, non-animated ones)
if (-not $StaticCursors) { $CursorMap['Arrow'] = 'S7Rd-ArrowGlint.ani'; $CursorMap['Hand'] = 'S7Rd-HandGlint.ani' }
$script:OldPcName = $null

# Always relaunch/shortcut Windows PowerShell (or pwsh), never the current host (ISE, VS Code...)
$PsExe = Join-Path $PSHOME 'powershell.exe'
if (-not (Test-Path -LiteralPath $PsExe)) { $PsExe = Join-Path $PSHOME 'pwsh.exe' }
if (-not (Test-Path -LiteralPath $PsExe)) { $PsExe = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe' }
$MySession     = (Get-Process -Id $PID).SessionId
$BadgeSrc      = Join-Path $PSScriptRoot 'TaskbarBadge\S7Rd-TaskbarBadge.ps1'
$BadgeAppDir   = Join-Path $env:LOCALAPPDATA 'S7Rd\TaskbarBadge'
$BadgeInstalled = Join-Path $BadgeAppDir 'S7Rd-TaskbarBadge.ps1'
$BadgeLauncher = Join-Path $BadgeAppDir 'Start S7R-d Taskbar Badge.lnk'
$BadgeRunKey   = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$StudioSrc     = Join-Path $PSScriptRoot 'S7Rd-Studio.ps1'
$StudioCopy    = Join-Path $AppRoot 'Installer\S7Rd-Studio.ps1'
$LauncherExe   = Join-Path $AppRoot 'Installer\S7Rd-Launcher.exe'
$script:StartBadgeAtEnd = $false
$script:NewPcName = $null

# v8.2: tone-only S7R-d sound scheme for every Windows sound event (no voices).
# Events that do not exist on this PC are skipped (nothing new is created).
# -VoiceSounds uses the older voice clips for the events they cover.
$SoundMap = New-Object System.Collections.Generic.List[hashtable]
foreach ($pair in @(
    # ---- system
    @('.Default', '.Default',              'Default'),         # Default Beep
    @('.Default', 'SystemAsterisk',        'Notify'),          # Asterisk / information
    @('.Default', 'SystemExclamation',     'Alert'),           # Exclamation / warning
    @('.Default', 'SystemHand',            'Error'),           # Critical Stop
    @('.Default', 'SystemQuestion',        'Question'),
    @('.Default', 'SystemNotification',    'Notify'),
    @('.Default', 'AppGPFault',            'Error'),           # Program Error
    @('.Default', 'WindowsUAC',            'UAC'),             # User Account Control
    @('.Default', 'ChangeTheme',           'Theme'),
    # ---- sign-in / power
    @('.Default', 'WindowsLogon',          'Startup'),
    @('.Default', 'WindowsLogoff',         'Shutdown'),
    @('.Default', 'SystemExit',            'Shutdown'),
    @('.Default', 'WindowsUnlock',         'Unlock'),
    @('.Default', 'LowBatteryAlarm',       'BatteryLow'),
    @('.Default', 'CriticalBatteryAlarm',  'BatteryCritical'),
    # ---- devices
    @('.Default', 'DeviceConnect',         'Connect'),
    @('.Default', 'DeviceDisconnect',      'Disconnect'),
    @('.Default', 'DeviceFail',            'DeviceFail'),
    @('.Default', 'ProximityConnection',   'Connect'),
    @('.Default', 'PrintComplete',         'Print'),
    @('.Default', 'FaxBeep',               'Print'),
    # ---- notifications
    @('.Default', 'Notification.Default',  'Notify'),
    @('.Default', 'Notification.IM',       'Message'),
    @('.Default', 'Notification.SMS',      'Message'),
    @('.Default', 'Notification.Mail',     'Mail'),
    @('.Default', 'Notification.Reminder', 'Reminder'),
    @('.Default', 'Notification.Proximity','Connect'),
    @('.Default', 'MessageNudge',          'Message'),
    @('.Default', 'MailBeep',              'Mail'),
    # ---- windows and menus (very quiet)
    @('.Default', 'Open',                  'WindowUp'),
    @('.Default', 'Maximize',              'WindowUp'),
    @('.Default', 'RestoreUp',             'WindowUp'),
    @('.Default', 'Close',                 'WindowDown'),
    @('.Default', 'Minimize',              'WindowDown'),
    @('.Default', 'RestoreDown',           'WindowDown'),
    @('.Default', 'MenuPopup',             'Menu'),
    @('.Default', 'MenuCommand',           'Menu'),
    @('.Default', 'ShowBand',              'Popup'),
    # ---- File Explorer
    @('Explorer', 'EmptyRecycleBin',       'Recycle'),
    @('Explorer', 'Navigating',            'Navigate'),        # folder / page navigation click
    @('Explorer', 'ActivatingDocument',    'Navigate'),
    @('Explorer', 'BlockedPopup',          'Popup'),
    @('Explorer', 'SecurityBand',          'Popup'),           # information bar
    @('Explorer', 'FeedDiscovered',        'Popup'),
    @('Explorer', 'MoveMenuItem',          'Menu'),
    @('Explorer', 'SearchProvider',        'Popup')
)) { $SoundMap.Add(@{ App = $pair[0]; Event = $pair[1]; Wav = "S7Rd-Tone-$($pair[2]).wav" }) }
# looping alarm and call ringtones (Clock app alarms, incoming calls)
$SoundMap.Add(@{ App = '.Default'; Event = 'Notification.Looping.Alarm'; Wav = 'S7Rd-Tone-Alarm.wav' })
$SoundMap.Add(@{ App = '.Default'; Event = 'Notification.Looping.Call';  Wav = 'S7Rd-Tone-Call.wav' })
foreach ($n in 2..10) {
    $SoundMap.Add(@{ App = '.Default'; Event = "Notification.Looping.Alarm$n"; Wav = 'S7Rd-Tone-Alarm.wav' })
    $SoundMap.Add(@{ App = '.Default'; Event = "Notification.Looping.Call$n";  Wav = 'S7Rd-Tone-Call.wav' })
}
if ($VoiceSounds) {
    $voice = @{ 'Notification.Default' = 'S7Rd-Notify.wav'; 'Notification.IM' = 'S7Rd-Notify.wav'; 'Notification.Reminder' = 'S7Rd-Notify.wav'
                'Notification.Mail' = 'S7Rd-Notify.wav'; 'SystemAsterisk' = 'S7Rd-Notify.wav'; 'SystemExclamation' = 'S7Rd-Alert.wav'
                'SystemHand' = 'S7Rd-Error.wav'; 'DeviceConnect' = 'S7Rd-Connect.wav'; 'DeviceDisconnect' = 'S7Rd-Disconnect.wav'
                'WindowsUnlock' = 'S7Rd-Unlock.wav'; 'WindowsLogon' = 'S7Rd-Startup.wav'; 'SystemExit' = 'S7Rd-Shutdown.wav' }
    foreach ($m in $SoundMap) { if ($voice.ContainsKey($m.Event)) { $m.Wav = $voice[$m.Event] } }
}

# Values that are snapshotted BEFORE the theme is applied
$SnapshotList = @(
    @($KeyDesktop,  'Wallpaper'), @($KeyDesktop, 'WallpaperStyle'), @($KeyDesktop, 'TileWallpaper'),
    @($KeyPers,     'AppsUseLightTheme'), @($KeyPers, 'SystemUsesLightTheme'), @($KeyPers, 'ColorPrevalence'),
    @($KeyDwm,      'ColorizationColor'), @($KeyDwm, 'AccentColor'), @($KeyDwm, 'ColorPrevalence'),
    @($KeyAccent,   'AccentColorMenu'), @($KeyAccent, 'StartColorMenu'),
    @($KeyThemes,   'CurrentTheme'),
    @($KeySlide,    'Interval'), @($KeySlide, 'Shuffle'),
    @($KeyWallType, 'BackgroundType'),
    @($KeyCsp,      'LockScreenImagePath'), @($KeyCsp, 'LockScreenImageUrl'), @($KeyCsp, 'LockScreenImageStatus'),
    @($KeyCursors,  '(Default)'), @($KeyCursors, 'Scheme Source'),
    @($KeyOem,      'Manufacturer'), @($KeyOem, 'Model'), @($KeyOem, 'SupportHours'), @($KeyOem, 'Logo'),
    @($KeyNt,       'RegisteredOwner'), @($KeyNt, 'RegisteredOrganization'),
    @($KeyThisPc,   'LocalizedString'), @($KeyBinCls, '(Default)')
)
foreach ($cn in $CursorMap.Keys) { $SnapshotList += , @($KeyCursors, $cn) }

$script:Results       = New-Object System.Collections.Generic.List[object]
$script:Checks        = New-Object System.Collections.Generic.List[object]
$script:BackupEntries = New-Object System.Collections.Generic.List[object]
$script:BackupIndex   = @{}
$script:StepNo        = 0
$script:StepTotal     = 14

# ---------------------------------------------------------------
# Helpers: output
# ---------------------------------------------------------------
function Write-S7 {
    param(
        [string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERR', 'HEAD')][string]$Level = 'INFO'
    )
    $colors = @{ INFO = 'Cyan'; OK = 'Green'; WARN = 'Yellow'; ERR = 'Red'; HEAD = 'Magenta' }
    $tags   = @{ INFO = '   '; OK = ' + '; WARN = ' ! '; ERR = ' x '; HEAD = '***' }
    Write-Host ("[S7R-d]{0}{1}" -f $tags[$Level], $Message) -ForegroundColor $colors[$Level]
}

function Add-Result {
    param([string]$Step, [string]$Status, [string]$Detail = '')
    $script:Results.Add([pscustomobject]@{ Step = $Step; Status = $Status; Detail = $Detail })
}

function Add-Check {
    param([string]$Name, [bool]$Ok, [string]$Detail = '')
    $script:Checks.Add([pscustomobject]@{ Check = $Name; Result = $(if ($Ok) { 'PASS' } else { 'FAIL' }); Detail = $Detail })
}

function Show-Step {
    param([string]$Name)
    $script:StepNo++
    $pct = [Math]::Min(100, [int](($script:StepNo / $script:StepTotal) * 100))
    Write-Progress -Activity 'S7R-d Theme' -Status $Name -PercentComplete $pct
    Write-S7 "[$($script:StepNo)/$($script:StepTotal)] $Name" 'HEAD'
}

# ---------------------------------------------------------------
# Helpers: system
# ---------------------------------------------------------------
function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Initialize-Native {
    if ('S7Rd.Native' -as [type]) { return }
    Add-Type -Namespace S7Rd -Name Native -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);

[DllImport("shell32.dll")]
public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);

[DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
'@
}

function Update-ShellSettings {
    if ($script:DryRun) { return }
    Initialize-Native
    $res = [UIntPtr]::Zero
    # WM_SETTINGCHANGE broadcast so Explorer/apps re-read theme colors
    [void][S7Rd.Native]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'ImmersiveColorSet', 2, 5000, [ref]$res)
    # SHCNE_ASSOCCHANGED so icons refresh
    [S7Rd.Native]::SHChangeNotify(0x08000000, 0, [IntPtr]::Zero, [IntPtr]::Zero)
}

function Set-DesktopWallpaper {
    param([string]$Path)
    if ($script:DryRun) { return }
    Initialize-Native
    # SPI_SETDESKWALLPAPER = 20, SPIF_UPDATEINIFILE | SPIF_SENDCHANGE = 3
    [void][S7Rd.Native]::SystemParametersInfo(20, 0, $Path, 3)
}

function Update-Cursors {
    if ($script:DryRun) { return }
    Initialize-Native
    # SPI_SETCURSORS = 0x57 : reload the cursor scheme without signing out
    [void][S7Rd.Native]::SystemParametersInfo(0x0057, 0, $null, 0)
}

function ConvertTo-DWord {
    param([uint32]$Value)
    return [BitConverter]::ToInt32([BitConverter]::GetBytes($Value), 0)
}

function Get-MixedColor {
    param([int[]]$A, [int[]]$B, [double]$T)
    return @([int][Math]::Round($A[0] + ($B[0] - $A[0]) * $T), [int][Math]::Round($A[1] + ($B[1] - $A[1]) * $T), [int][Math]::Round($A[2] + ($B[2] - $A[2]) * $T))
}

function Get-AccentValues {
    param([string]$Hex)
    $h = $Hex.TrimStart('#')
    $r = [Convert]::ToInt32($h.Substring(0, 2), 16)
    $g = [Convert]::ToInt32($h.Substring(2, 2), 16)
    $b = [Convert]::ToInt32($h.Substring(4, 2), 16)
    $base = @($r, $g, $b)
    # Windows 11 AccentPalette: 8 x RGBA = light3, light2, light1, base, dark1, dark2, dark3, extra
    $shades = @(
        (Get-MixedColor $base @(255, 255, 255) 0.60),
        (Get-MixedColor $base @(255, 255, 255) 0.40),
        (Get-MixedColor $base @(255, 255, 255) 0.20),
        $base,
        (Get-MixedColor $base @(0, 0, 0) 0.12),
        (Get-MixedColor $base @(0, 0, 0) 0.35),
        (Get-MixedColor $base @(0, 0, 0) 0.60),
        @(0xF7, 0x63, 0x0C)
    )
    $palette = New-Object byte[] 32
    for ($i = 0; $i -lt 8; $i++) {
        $palette[$i * 4] = [byte]$shades[$i][0]; $palette[$i * 4 + 1] = [byte]$shades[$i][1]
        $palette[$i * 4 + 2] = [byte]$shades[$i][2]; $palette[$i * 4 + 3] = 0
    }
    $d1 = $shades[4]
    # ColorizationColor = 0xAARRGGBB ; AccentColor / AccentColorMenu = 0xAABBGGRR
    [pscustomobject]@{
        Hex       = $h.ToUpper()
        Argb      = [Convert]::ToUInt32(('FF{0:X2}{1:X2}{2:X2}' -f $r, $g, $b), 16)
        Abgr      = [Convert]::ToUInt32(('FF{0:X2}{1:X2}{2:X2}' -f $b, $g, $r), 16)
        StartAbgr = [Convert]::ToUInt32(('FF{0:X2}{1:X2}{2:X2}' -f $d1[2], $d1[1], $d1[0]), 16)
        Palette   = $palette
    }
}

function Get-RegVal {
    param([string]$Path, [string]$Name)
    try { return (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction Stop).$Name } catch { return $null }
}

# ---------------------------------------------------------------
# Helpers: file operations (honor -DryRun)
# ---------------------------------------------------------------
function New-Dir {
    param([string]$Path)
    if ($script:DryRun) { Write-S7 "DRY-RUN mkdir $Path"; return }
    New-Item -ItemType Directory -Force -Path $Path | Out-Null
}

function Copy-Asset {
    # Windows keeps sounds, cursors and icons it is using open (memory-mapped), and those files
    # cannot be overwritten ("user-mapped section open"). So: skip identical files, retry, and
    # if the file is still locked, move the old copy aside (allowed while mapped) and copy again.
    param([string]$Source, [string]$Destination)
    if ($script:DryRun) { Write-S7 "DRY-RUN copy $Source -> $Destination"; return }
    if (Test-Path -LiteralPath $Destination -PathType Container) {
        $Destination = Join-Path $Destination (Split-Path -Path $Source -Leaf)        # folder given: copy into it
    }
    $leaf = Split-Path -Path $Destination -Leaf
    foreach ($stale in @(Get-ChildItem -Path ($Destination + '.old-*') -File -ErrorAction SilentlyContinue)) {
        Remove-Item -LiteralPath $stale.FullName -Force -ErrorAction SilentlyContinue      # left by an earlier run
    }
    if (Test-Path -LiteralPath $Destination -PathType Leaf) {
        try {
            if ((Get-Item -LiteralPath $Source).Length -eq (Get-Item -LiteralPath $Destination).Length -and
                (Get-FileHash -LiteralPath $Source -Algorithm SHA256).Hash -eq (Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash) {
                return                                                                    # already up to date
            }
        } catch { }
    }
    $err = $null
    for ($i = 0; $i -lt 3; $i++) {
        try { Copy-Item -LiteralPath $Source -Destination $Destination -Force -ErrorAction Stop; return }
        catch { $err = $_; Start-Sleep -Milliseconds 400 }
    }
    try {
        $old = $Destination + '.old-' + (Get-Date -Format 'yyyyMMddHHmmss')
        Move-Item -LiteralPath $Destination -Destination $old -Force -ErrorAction Stop
        Copy-Item -LiteralPath $Source -Destination $Destination -Force -ErrorAction Stop
        Remove-Item -LiteralPath $old -Force -ErrorAction SilentlyContinue                # works once Windows lets go
        Write-S7 "$leaf was in use by Windows; replaced it by moving the old copy aside." 'INFO'
        return
    } catch { }
    Write-S7 "$leaf is in use by Windows and was kept as it is ($($err.Exception.Message)). Run the installer again after a restart to update it." 'WARN'
}

function Remove-Safe {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return }
    if ($script:DryRun) { Write-S7 "DRY-RUN remove $Path"; return }
    Remove-Item -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue
    Write-S7 "Removed $Path" 'OK'
}

function Test-Asset {
    param([string]$Path, [string]$Name)
    if (Test-Path -LiteralPath $Path) { return $true }
    Write-S7 "Missing: $Name ($Path) - skipping that step." 'WARN'
    return $false
}

function Get-ImageFiles {
    param([string]$Folder)
    if (-not (Test-Path -LiteralPath $Folder)) { return @() }
    return @(Get-ChildItem -LiteralPath $Folder -File | Where-Object { $_.Extension -match '^\.(png|jpe?g|bmp)$' })
}

# Returns $true if the image can be decoded. Warns when it is smaller than real 4K.
function Test-ImageSize {
    param([string]$Path, [int]$MinWidth = 3840, [int]$MinHeight = 2160)
    try {
        Add-Type -AssemblyName System.Drawing
        # header only (no full decode of a 4K picture): much faster with many wallpapers
        $fs = [System.IO.File]::OpenRead($Path)
        try { $img = [System.Drawing.Image]::FromStream($fs, $false, $false) } catch { $fs.Dispose(); throw }
        try {
            $leaf = Split-Path $Path -Leaf
            if ($img.Width -lt 1920 -or $img.Height -lt 1080) {
                Write-S7 ("{0} is only {1}x{2} - below Full HD, it will look blurry." -f $leaf, $img.Width, $img.Height) 'WARN'
            } elseif ($img.Width -lt $MinWidth -or $img.Height -lt $MinHeight) {
                Write-S7 ("{0} is {1}x{2} (below true 4K, Windows will upscale it)." -f $leaf, $img.Width, $img.Height) 'WARN'
            } else {
                Write-S7 ("{0} verified {1}x{2}." -f $leaf, $img.Width, $img.Height) 'OK'
            }
            return $true
        } finally { $img.Dispose(); $fs.Dispose() }
    } catch {
        Write-S7 "Unreadable or corrupt image, skipped: $Path" 'WARN'
        return $false
    }
}

# Sorts the Wallpapers folder into: lock screen image, hero image, slideshow list.
function Get-WallpaperSet {
    param([string]$Folder)
    $set = [pscustomobject]@{ Lock = $null; Hero = $null; Walls = @() }
    $valid = @()
    foreach ($f in @(Get-ImageFiles $Folder | Sort-Object Name)) {
        if (Test-ImageSize $f.FullName) { $valid += $f }
    }
    $lock = $valid | Where-Object { $_.Name -match 'lock|login|logon' } | Select-Object -First 1
    $walls = @($valid | Where-Object { -not $lock -or $_.FullName -ne $lock.FullName })
    $hero = $walls | Where-Object { $_.Name -eq $HeroName } | Select-Object -First 1
    if (-not $hero) { $hero = $walls | Where-Object { $_.Name -like '*Hero*' } | Select-Object -First 1 }
    if (-not $hero -and $walls.Count -gt 0) { $hero = $walls[0] }
    $set.Lock = $lock
    $set.Hero = $hero
    $set.Walls = $walls
    return $set
}

# ---------------------------------------------------------------
# Helpers: registry with automatic backup
# ---------------------------------------------------------------
function Import-Backup {
    if (-not (Test-Path -LiteralPath $BackupFile)) { return }
    $data = Get-Content -Raw -LiteralPath $BackupFile | ConvertFrom-Json
    if ($data.OldPcName) { $script:OldPcName = [string]$data.OldPcName }
    if ($data.NewPcName) { $script:NewPcName = [string]$data.NewPcName }
    foreach ($e in @($data.Entries)) {
        $script:BackupEntries.Add($e)
        $script:BackupIndex["$($e.Path)|$($e.Name)"] = $true
    }
}

function Export-Backup {
    if ($script:DryRun) { return }
    New-Item -ItemType Directory -Force -Path $AppRoot | Out-Null
    [object[]]$entries = $script:BackupEntries.ToArray()
    $obj = New-Object psobject
    $obj | Add-Member -NotePropertyName Version -NotePropertyValue 4
    $obj | Add-Member -NotePropertyName Updated -NotePropertyValue ((Get-Date).ToString('s'))
    $obj | Add-Member -NotePropertyName OldPcName -NotePropertyValue $script:OldPcName
    $obj | Add-Member -NotePropertyName NewPcName -NotePropertyValue $script:NewPcName
    $obj | Add-Member -NotePropertyName Entries -NotePropertyValue $entries
    $json = ConvertTo-Json -InputObject $obj -Depth 6
    Set-Content -LiteralPath $BackupFile -Value $json -Encoding UTF8
}

function Save-RegSnapshot {
    param([string]$Path, [string]$Name)
    $id = "$Path|$Name"
    if ($script:BackupIndex.ContainsKey($id)) { return }   # keep the FIRST original only

    $existed = $false; $value = $null; $kind = $null
    if (Test-Path -LiteralPath $Path) {
        $key = Get-Item -LiteralPath $Path
        $n = if ($Name -eq '(Default)') { '' } else { $Name }
        if ($key.GetValueNames() -contains $n) {
            $existed = $true
            $value = $key.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $kind  = $key.GetValueKind($n).ToString()
        }
    }
    $script:BackupEntries.Add([pscustomobject]@{
        Path = $Path; Name = $Name; Existed = $existed; Kind = $kind; Value = $value
    })
    $script:BackupIndex[$id] = $true
}

function Set-RegValue {
    param(
        [string]$Path,
        [string]$Name,
        $Value,
        [ValidateSet('String', 'ExpandString', 'DWord', 'QWord', 'Binary')][string]$Type = 'String'
    )
    if ($script:DryRun) { Write-S7 "DRY-RUN reg $Path [$Name] = $Value"; return }
    Save-RegSnapshot -Path $Path -Name $Name      # snapshot BEFORE the key is created/changed
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    if ($Name -eq '(Default)') {
        Set-ItemProperty -LiteralPath $Path -Name '(Default)' -Value $Value
    } else {
        New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Type -Value $Value -Force | Out-Null
    }
}

# ---------------------------------------------------------------
# Helpers: theme
# ---------------------------------------------------------------
function New-ThemeFile {
    param($WallSet, [bool]$UseSlideshow, [string]$AccentHex)
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add('; S7R-d [BUILT DIFFERENT] - generated by Install-S7RdTheme.ps1 v' + $Version)
    $L.Add('[Theme]')
    $L.Add('DisplayName=' + $SchemeName)
    $L.Add('ThemeId=' + $ThemeGuid)
    $L.Add('')
    $L.Add('[Control Panel\Desktop]')
    if ($WallSet.Hero -and -not $SkipWallpaper) {
        $L.Add('Wallpaper=' + (Join-Path $WallDest $WallSet.Hero.Name))
    }
    $L.Add('TileWallpaper=0')
    $L.Add('WallpaperStyle=10')
    $L.Add('Pattern=')
    $L.Add('')
    $L.Add('[VisualStyles]')
    $L.Add('Path=%SystemRoot%\resources\Themes\Aero\Aero.msstyles')
    $L.Add('ColorStyle=NormalColor')
    $L.Add('Size=NormalSize')
    $L.Add('AutoColorization=0')
    if (-not $SkipAccent) { $L.Add('ColorizationColor=0XC4' + $AccentHex) }
    if ($Mode -ne 'Keep') {
        $L.Add('SystemMode=' + $Mode)
        $L.Add('AppMode=' + $Mode)
    }
    $L.Add('')
    if ($UseSlideshow) {
        $L.Add('[Slideshow]')
        $L.Add('Interval=' + ($SlideshowMinutes * 60000))
        $L.Add('Shuffle=' + $(if ($Shuffle) { 1 } else { 0 }))
        $L.Add('ImagesRootPath=' + $WallDest)
        $i = 0
        foreach ($w in $WallSet.Walls) {
            $L.Add(('Item{0}Path={1}' -f $i, (Join-Path $WallDest $w.Name)))
            $i++
        }
        $L.Add('')
    }
    $L.Add('[MasterThemeSelector]')
    $L.Add('MTSM=RJSPBS')
    return $L.ToArray()
}

# Opens a .theme and waits until Windows reports it as the current theme.
function Invoke-ThemeApply {
    param([string]$Path, [int]$TimeoutSec = 20)
    if ($script:DryRun) { Write-S7 "DRY-RUN apply theme $Path"; return $true }
    Start-Process -FilePath $Path -ErrorAction Stop
    $ok = $false
    for ($i = 0; $i -lt ($TimeoutSec * 2); $i++) {
        Start-Sleep -Milliseconds 500
        $cur = Get-RegVal $KeyThemes 'CurrentTheme'
        if ($cur -and ([Environment]::ExpandEnvironmentVariables([string]$cur) -ieq $Path)) { $ok = $true; break }
    }
    Start-Sleep -Seconds 1
    Get-Process SystemSettings -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    return $ok
}

# ---------------------------------------------------------------
# Helpers: package integrity
# ---------------------------------------------------------------
function Test-PackageIntegrity {
    $manifest = Join-Path $PSScriptRoot 'SHA256SUMS.txt'
    if (-not (Test-Path -LiteralPath $manifest)) {
        Write-S7 'No SHA256SUMS.txt - integrity check skipped (run -GenerateManifest to create one).' 'INFO'
        return
    }
    $root = [IO.Path]::GetFullPath($PSScriptRoot).TrimEnd('\') + '\'
    $listed = @{}
    $bad = 0; $checked = 0
    foreach ($line in Get-Content -LiteralPath $manifest) {
        if ($line -match '^\s*([0-9a-fA-F]{64})\s+\*?(.+?)\s*$') {
            $expected = $Matches[1]
            $rel = $Matches[2]
            $full = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $rel))
            if (-not $full.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) {
                Write-S7 "Integrity: path outside the package ignored: $rel" 'ERR'; $bad++; continue
            }
            $listed[$full.ToLowerInvariant()] = $true
            if (-not (Test-Path -LiteralPath $full)) {
                Write-S7 "Integrity: missing $rel" 'WARN'; $bad++; continue
            }
            $actual = (Get-FileHash -LiteralPath $full -Algorithm SHA256).Hash
            if ($actual -ne $expected) {
                Write-S7 "Integrity: HASH MISMATCH $rel" 'ERR'; $bad++
            }
            $checked++
        }
    }
    if ($bad -gt 0) { throw "Package integrity check failed ($bad problem(s)). Re-download the package." }
    # Warn about files in asset folders that the manifest does not know about
    foreach ($d in 'Wallpapers', 'Sounds', 'Icons', 'Cursors', 'Branding', 'AccountPicture') {
        $p = Join-Path $PSScriptRoot $d
        if (Test-Path -LiteralPath $p) {
            foreach ($f in Get-ChildItem -LiteralPath $p -Recurse -File) {
                if (-not $listed.ContainsKey($f.FullName.ToLowerInvariant())) {
                    Write-S7 "Not in manifest (added after it was generated): $($f.FullName.Substring($root.Length))" 'WARN'
                }
            }
        }
    }
    Write-S7 "Integrity verified ($checked file(s))." 'OK'
}

# ---------------------------------------------------------------
# Optional: generate manifest, then exit (no admin needed)
# ---------------------------------------------------------------
if ($GenerateManifest) {
    $out = Join-Path $PSScriptRoot 'SHA256SUMS.txt'
    $files = @()
    foreach ($d in 'Wallpapers', 'Sounds', 'Icons', 'Cursors', 'Branding', 'AccountPicture') {
        $p = Join-Path $PSScriptRoot $d
        if (Test-Path $p) { $files += Get-ChildItem -Path $p -Recurse -File }
    }
    $lines = foreach ($f in $files) {
        $rel = $f.FullName.Substring($PSScriptRoot.Length).TrimStart('\')
        '{0}  {1}' -f (Get-FileHash -LiteralPath $f.FullName -Algorithm SHA256).Hash, $rel
    }
    $lines | Set-Content -LiteralPath $out -Encoding ASCII
    Write-S7 "Manifest written: $out ($(@($lines).Count) file(s))" 'OK'
    exit 0
}

# ---------------------------------------------------------------
# Environment guards
# ---------------------------------------------------------------
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-S7 "PowerShell is in '$($ExecutionContext.SessionState.LanguageMode)' mode (policy restricted). This installer cannot run here." 'ERR'
    exit 1
}

# ---------------------------------------------------------------
# Verify (read-only, no admin needed)
# ---------------------------------------------------------------
function Invoke-Verify {
    Write-S7 "=== S7R-d Theme VERIFY (v$Version) ===" 'HEAD'
    $wallCount = @(Get-ImageFiles $WallDest).Count
    Add-Check 'Wallpapers installed' ($wallCount -gt 0) "$wallCount image(s) in $WallDest"
    if (-not $SkipThemeFile) {
        Add-Check 'Theme file present' (Test-Path -LiteralPath $ThemeFileDest) $ThemeFileDest
        $cur = Get-RegVal $KeyThemes 'CurrentTheme'
        $curFull = if ($cur) { [Environment]::ExpandEnvironmentVariables([string]$cur) } else { '' }
        Add-Check 'S7R-d is the active theme' ($curFull -ieq $ThemeFileDest) "$curFull"
    }
    if ($Mode -ne 'Keep') {
        $want = if ($Mode -eq 'Light') { 1 } else { 0 }
        $a = Get-RegVal $KeyPers 'AppsUseLightTheme'
        $s = Get-RegVal $KeyPers 'SystemUsesLightTheme'
        Add-Check "Color mode = $Mode" (($a -eq $want) -and ($s -eq $want)) "apps=$a system=$s"
    }
    if (-not $SkipAccent) {
        $acc = Get-AccentValues $AccentColor
        $got = Get-RegVal $KeyDwm 'AccentColor'
        $ok = ($null -ne $got) -and ((ConvertTo-DWord $acc.Abgr) -eq [int]$got)
        Add-Check "Accent = #$($acc.Hex)" $ok "AccentColor=$got"
    }
    if (-not $SkipLockScreen) {
        $lp = Get-RegVal $KeyCsp 'LockScreenImagePath'
        Add-Check 'Lock screen registered' ($lp -and (Test-Path -LiteralPath $lp)) "$lp"
    }
    if (-not $SkipSounds) {
        Add-Check 'Sound scheme registered' (Test-Path -LiteralPath "HKCU:\AppEvents\Schemes\Names\$SchemeKey") $SchemeName
    }
    if (-not $SkipIcons) {
        $ico = Get-RegVal $BinClsidPath 'empty'
        Add-Check 'Recycle Bin icon' ($ico -and (Test-Path -LiteralPath $ico)) "$ico"
        $pcIco = Get-RegVal ($KeyThisPc + '\DefaultIcon') '(Default)'
        Add-Check 'This PC icon' ($pcIco -and (Test-Path -LiteralPath $pcIco)) "$pcIco"
        $fIco = Get-RegVal $KeyShellIcons '3'
        $fIcoPath = if ($fIco) { ([string]$fIco).Split(',')[0] } else { '' }
        $ftI = Get-RegVal 'HKCU:\Software\Classes\txtfile\DefaultIcon' '(Default)'
        $ftP = if ($ftI) { ([string]$ftI).Split(',')[0] } else { '' }
        Add-Check 'File-type icons (.txt)' ($ftP -and (Test-Path -LiteralPath $ftP)) "$ftI"
        Add-Check 'Folder icon (all folders)' ($fIcoPath -and (Test-Path -LiteralPath $fIcoPath)) "$fIco"
    }
    if (-not $SkipCursors) {
        $cp = Get-RegVal $KeyCursors 'Arrow'
        $cpx = if ($cp) { [Environment]::ExpandEnvironmentVariables([string]$cp) } else { '' }
        Add-Check 'Mouse cursor scheme' (($cpx -like '*S7Rd*') -and (Test-Path -LiteralPath $cpx)) "$cpx"
    }
    if (-not $SkipBranding) {
        $mf = Get-RegVal $KeyOem 'Manufacturer'
        Add-Check 'OEM branding (About / System)' ($mf -eq 'S7R-d') "$mf"
    }
    if (-not $SkipPcName) {
        $pn = Get-RegVal $KeyPcName 'ComputerName'
        Add-Check "PC name = $PcName" ($pn -ieq $PcName) "$pn (restart needed if just changed)"
    }
    if (-not $SkipTaskbarBadge) {
        Add-Check 'Taskbar badge installed (autostart)' ((Test-Path -LiteralPath $BadgeInstalled) -and (Test-BadgeAutostart)) "$BadgeInstalled"
        $bt = $null; try { $bt = Get-ScheduledTask -TaskName $BadgeTaskName -TaskPath '\' -ErrorAction Stop } catch { }
        Add-Check 'Taskbar badge permanent (scheduled task)' ([bool]$bt -and $bt.State -ne 'Disabled') $(if ($bt) { "task state: $($bt.State)" } else { 'no task - see %LOCALAPPDATA%\S7Rd\TaskbarBadge\badge.log' })
        $running = @(Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
            Where-Object { $_.CommandLine -like '*S7Rd-TaskbarBadge.ps1*' -and $_.CommandLine -notlike '*-Install*' -and $_.SessionId -eq $MySession }).Count
        Add-Check 'Taskbar badge running' ($running -gt 0) "$running process(es)"
    }
    Add-Check 'Backup available for uninstall' (Test-Path -LiteralPath $BackupFile) $BackupFile

    ($script:Checks | Format-Table -AutoSize | Out-String).TrimEnd() | Write-Host
    $failed = @($script:Checks | Where-Object { $_.Result -eq 'FAIL' }).Count
    Write-Host ''
    if ($failed -eq 0) { Write-S7 'All checks passed.' 'OK'; return 0 }
    Write-S7 "$failed check(s) failed. Re-run the installer (items you skipped on purpose can be ignored)." 'WARN'
    return 2
}

if ($Verify) { exit (Invoke-Verify) }

# ---------------------------------------------------------------
# Elevation (forwards every bound parameter)
# ---------------------------------------------------------------
if (-not $script:DryRun -and -not (Test-IsAdmin)) {
    Write-S7 'Administrator rights required - requesting elevation...' 'WARN'
    $fwd = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    foreach ($kv in $PSBoundParameters.GetEnumerator()) {
        if ($kv.Key -eq 'Elevated') { continue }
        if ($kv.Value -is [System.Management.Automation.SwitchParameter]) {
            if ($kv.Value.IsPresent) { $fwd += "-$($kv.Key)" }
        } else {
            $fwd += "-$($kv.Key)"
            $fwd += "`"$($kv.Value)`""
        }
    }
    $fwd += '-Elevated'
    try {
        Start-Process -FilePath $PsExe -ArgumentList $fwd -WorkingDirectory $PSScriptRoot -Verb RunAs
    } catch {
        Write-S7 'Elevation was cancelled. Nothing was changed.' 'ERR'
        exit 1
    }
    exit 0
}

# ---------------------------------------------------------------
# Uninstall
# ---------------------------------------------------------------
function Invoke-Uninstall {
    Import-Backup

    Show-Step 'Restoring your original Windows theme'
    $orig = $script:BackupEntries | Where-Object { $_.Path -eq $KeyThemes -and $_.Name -eq 'CurrentTheme' } | Select-Object -First 1
    if ($orig -and $orig.Existed -and $orig.Value) {
        $origPath = [Environment]::ExpandEnvironmentVariables([string]$orig.Value)
        if (($origPath -ine $ThemeFileDest) -and (Test-Path -LiteralPath $origPath)) {
            $null = Invoke-ThemeApply -Path $origPath
            Write-S7 "Original theme re-applied: $origPath" 'OK'
            Add-Result 'Original theme' 'RESTORED' (Split-Path $origPath -Leaf)
        } else {
            Add-Result 'Original theme' 'SKIPPED' 'original file not found'
        }
    } else {
        Add-Result 'Original theme' 'SKIPPED' 'not in backup'
    }

    Show-Step 'Restoring registry from backup'
    if ($script:BackupEntries.Count -gt 0) {
        $sysRestore = New-Object System.Collections.Generic.List[string]
        foreach ($e in $script:BackupEntries) {
            try {
                if ($script:DryRun) { Write-S7 "DRY-RUN restore $($e.Path) [$($e.Name)]"; continue }
                if ($e.Path -like "$KeyAcctPics\*") {
                    # only SYSTEM may write here: collected and restored in one SYSTEM task below
                    $kp = ConvertTo-PsLiteral $e.Path; $np = ConvertTo-PsLiteral $e.Name
                    if ($e.Existed) {
                        $sysRestore.Add("if (-not (Test-Path -LiteralPath $kp)) { New-Item -Path $kp | Out-Null }; New-ItemProperty -LiteralPath $kp -Name $np -Value $(ConvertTo-PsLiteral ([string]$e.Value)) -PropertyType String -Force | Out-Null")
                    } else {
                        $sysRestore.Add("Remove-ItemProperty -LiteralPath $kp -Name $np -ErrorAction SilentlyContinue")
                    }
                    continue
                }
                if (-not $e.Existed) {
                    if (Test-Path -LiteralPath $e.Path) {
                        if ($e.Name -eq '(Default)') {
                            # Remove-ItemProperty cannot delete a (Default) value; use .NET (empty name)
                            $k = Get-Item -LiteralPath $e.Path
                            $hive = if ($k.Name -like 'HKEY_LOCAL_MACHINE\*') { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
                            $sub = $k.Name.Substring($k.Name.IndexOf('\') + 1)
                            $nk = $hive.OpenSubKey($sub, $true)
                            if ($nk) { try { $nk.DeleteValue('', $false) } finally { $nk.Close() } }
                        } else {
                            Remove-ItemProperty -LiteralPath $e.Path -Name $e.Name -ErrorAction SilentlyContinue
                        }
                    }
                    continue
                }
                $val = $e.Value
                switch ($e.Kind) {
                    'Binary' { $val = [byte[]]@($val) }
                    'DWord'  { $val = [int]$val }
                    'QWord'  { $val = [long]$val }
                }
                if (-not (Test-Path -LiteralPath $e.Path)) { New-Item -Path $e.Path -Force | Out-Null }
                if ($e.Name -eq '(Default)') {
                    Set-ItemProperty -LiteralPath $e.Path -Name '(Default)' -Value $val
                } else {
                    New-ItemProperty -LiteralPath $e.Path -Name $e.Name -PropertyType $e.Kind -Value $val -Force | Out-Null
                }
            } catch {
                Write-S7 "Could not restore $($e.Path) [$($e.Name)]: $($_.Exception.Message)" 'WARN'
            }
        }
        if ($sysRestore.Count -gt 0) {
            try { Invoke-AsSystem -Script ($sysRestore -join "`r`n") -Label 'restore account picture'; Write-S7 'Original account picture restored (sign out to see it).' 'OK' }
            catch { Write-S7 "Could not restore the account picture: $($_.Exception.Message)" 'WARN' }
        }
        Write-S7 "Processed $($script:BackupEntries.Count) registry value(s)." 'OK'
        Add-Result 'Registry restore' 'OK' "$($script:BackupEntries.Count) values"
    } else {
        Write-S7 'No backup.json found - removing files only.' 'WARN'
        Add-Result 'Registry restore' 'SKIPPED' 'no backup'
    }

    if (-not $script:DryRun) { Update-Cursors }
    if ($script:OldPcName -and $script:NewPcName) {
        $curName = Get-RegVal $KeyPcName 'ComputerName'
        if ($curName -ieq $script:NewPcName) {
            if ($script:DryRun) { Write-S7 "DRY-RUN rename computer back to $($script:OldPcName)" }
            else {
                try { Rename-Computer -NewName $script:OldPcName -Force -ErrorAction Stop | Out-Null; Write-S7 "PC name restored to '$($script:OldPcName)' after restart." 'OK'; Add-Result 'PC name' 'RESTORED' 'restart required' }
                catch { Write-S7 "Could not restore PC name: $($_.Exception.Message)" 'WARN' }
            }
        }
    }

    Show-Step 'Restoring icons and removing S7R-d extras'
    foreach ($be in @($script:BackupEntries | Where-Object { $_.Name -eq '(Default)' -and -not $_.Existed -and $_.Path -like '*\DefaultIcon' })) {
        Remove-Safe $be.Path
        $parent = Split-Path -Path $be.Path -Parent
        if ($parent -and (Test-Path -LiteralPath $parent) -and ($parent -like 'HKCU:\Software\Classes\*' -or $parent -like "$KeyDriveIcons\*")) {
            $pk = Get-Item -LiteralPath $parent
            if ($pk.SubKeyCount -eq 0 -and $pk.ValueCount -eq 0) { Remove-Safe $parent }
        }
    }
    foreach ($be in @($script:BackupEntries | Where-Object { $_.Path -eq $BinClsidPath -and $_.Name -eq '(Default)' -and -not $_.Existed })) { Remove-Safe $BinClsidPath }
    Restore-FolderIcons
    Remove-Safe $KeyDeskMenu
    $sysDrive = $env:SystemDrive.TrimEnd(':')
    foreach ($k in @("$KeyDriveIcons\$sysDrive\DefaultLabel", "$KeyDriveIcons\$sysDrive")) {
        if (Test-Path -LiteralPath $k) { $dk = Get-Item -LiteralPath $k; if ($dk.SubKeyCount -eq 0 -and $dk.ValueCount -eq 0) { Remove-Safe $k } }
    }
    Remove-S7PowerPlan
    Remove-Safe $StartMenuDir
    $mySid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    Remove-Safe (Join-Path $env:PUBLIC "AccountPictures\$mySid\S7Rd-Account-32.png")
    foreach ($z in 32, 40, 48, 96, 192, 208, 240, 448) { Remove-Safe (Join-Path $env:PUBLIC "AccountPictures\$mySid\S7Rd-Account-$z.png") }
    Remove-Safe (Join-Path $AppRoot 'AccountPicture')
    Add-Result 'Icons / Start menu' 'RESTORED'

    Show-Step 'Removing the S7R-d taskbar badge'
    Remove-TaskbarBadge

    Show-Step 'Removing S7R-d sound scheme keys'
    foreach ($m in $SoundMap) {
        Remove-Safe "HKCU:\AppEvents\Schemes\Apps\$($m.App)\$($m.Event)\$SchemeKey"
    }
    Remove-Safe "HKCU:\AppEvents\Schemes\Names\$SchemeKey"
    Add-Result 'Sound scheme' 'REMOVED'

    Show-Step 'Reapplying original wallpaper'
    try {
        $wp = (Get-ItemProperty $KeyDesktop -Name Wallpaper -ErrorAction Stop).Wallpaper
        if ($wp) { Set-DesktopWallpaper -Path $wp }
        Add-Result 'Wallpaper' 'RESTORED' $wp
    } catch { Add-Result 'Wallpaper' 'WARN' 'could not reapply' }

    Show-Step 'Deleting installed files'
    foreach ($p in @($ThemeDestRoot, $SoundDest, $ThemeFileDest)) { Remove-Safe $p }
    Add-Result 'Files' 'REMOVED'

    Show-Step 'Archiving backup'
    if ((Test-Path -LiteralPath $BackupFile) -and -not $script:DryRun) {
        Move-Item -LiteralPath $BackupFile -Destination (Join-Path $AppRoot "backup.restored-$Stamp.json") -Force
    }
    Add-Result 'Backup' 'ARCHIVED'

    Show-Step 'Refreshing shell'
    Update-ShellSettings
}

# ---------------------------------------------------------------
# v7 helpers: folder icons (desktop.ini), shortcuts, account picture
# ---------------------------------------------------------------
function Read-IconBackup {
    if (Test-Path -LiteralPath $IconBackupFile) {
        try { return @(Get-Content -Raw -LiteralPath $IconBackupFile | ConvertFrom-Json) } catch { return @() }
    }
    return @()
}

function Set-FolderIcon {
    param([string]$Folder, [string]$Icon)
    if (-not $Folder -or -not (Test-Path -LiteralPath $Folder -PathType Container)) { return $false }
    if ($script:DryRun) { Write-S7 "DRY-RUN folder icon $Folder -> $Icon"; return $true }
    try {
        $ini = Join-Path $Folder 'desktop.ini'
        $existed = Test-Path -LiteralPath $ini -PathType Leaf
        $old = $null
        if ($existed) { $old = [IO.File]::ReadAllText($ini) }
        # remember the very first original only
        $bk = @(Read-IconBackup)
        if (-not ($bk | Where-Object { $_.Folder -ieq $Folder })) {
            $bk += [pscustomobject]@{ Folder = $Folder; Existed = $existed; Text = $old }
            ConvertTo-Json -InputObject @($bk) -Depth 4 | Set-Content -LiteralPath $IconBackupFile -Encoding UTF8
        }
        $lines = @()
        if ($old) { $lines = @($old -split "`r?`n") }
        $out = New-Object System.Collections.Generic.List[string]
        $inSec = $false; $hasSec = $false; $done = $false
        foreach ($ln in $lines) {
            if ($ln -match '^\s*\[(.+)\]\s*$') {
                if ($inSec -and -not $done) { $out.Add("IconResource=$Icon,0"); $done = $true }
                $inSec = ($Matches[1] -ieq '.ShellClassInfo')
                if ($inSec) { $hasSec = $true }
                $out.Add($ln); continue
            }
            if ($inSec -and $ln -match '^\s*(IconResource|IconFile|IconIndex)\s*=') { continue }
            if ($ln.Trim().Length -eq 0 -and $out.Count -eq 0) { continue }
            $out.Add($ln)
        }
        if (-not $hasSec) { $out.Insert(0, '[.ShellClassInfo]'); $out.Insert(1, "IconResource=$Icon,0") }
        elseif (-not $done) { $out.Add("IconResource=$Icon,0") }
        if ($existed) { (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal' }
        Set-Content -LiteralPath $ini -Value ($out -join "`r`n") -Encoding Unicode -Force
        (Get-Item -LiteralPath $ini -Force).Attributes = 'Hidden, System'
        $fi = Get-Item -LiteralPath $Folder -Force
        if (-not ($fi.Attributes -band [IO.FileAttributes]::ReadOnly)) { $fi.Attributes = $fi.Attributes -bor [IO.FileAttributes]::ReadOnly }
        return $true
    } catch {
        Write-S7 "Folder icon not set for $Folder : $($_.Exception.Message)" 'WARN'
        return $false
    }
}

function Restore-FolderIcons {
    foreach ($e in @(Read-IconBackup)) {
        try {
            if ($script:DryRun) { Write-S7 "DRY-RUN restore desktop.ini in $($e.Folder)"; continue }
            $ini = Join-Path $e.Folder 'desktop.ini'
            if (Test-Path -LiteralPath $ini) { (Get-Item -LiteralPath $ini -Force).Attributes = 'Normal' }
            if ($e.Existed -and $e.Text) {
                Set-Content -LiteralPath $ini -Value $e.Text -Encoding Unicode -Force
                (Get-Item -LiteralPath $ini -Force).Attributes = 'Hidden, System'
            } elseif (Test-Path -LiteralPath $ini) { Remove-Item -LiteralPath $ini -Force -ErrorAction SilentlyContinue }
        } catch { Write-S7 "Could not restore $($e.Folder): $($_.Exception.Message)" 'WARN' }
    }
    if (-not $script:DryRun) { Remove-Safe $IconBackupFile }
}

function Get-StudioCommand {
    # @(program, arguments) for S7R-d Studio: the windowless launcher, so no PowerShell window appears
    if (-not $WhatIfPreference -and -not (Test-Path -LiteralPath $LauncherExe)) {
        $cs = Join-Path $PSScriptRoot 'TaskbarBadge\S7Rd-Launcher.cs'
        if ((Test-Path -LiteralPath $cs) -and $PSVersionTable.PSEdition -ne 'Core') {
            try {
                New-Dir (Split-Path $LauncherExe)
                Add-Type -TypeDefinition (Get-Content -LiteralPath $cs -Raw) -OutputAssembly $LauncherExe -OutputType WindowsApplication -ErrorAction Stop
            } catch { Write-S7 "Windowless launcher not built ($($_.Exception.Message)); Studio opens through PowerShell." 'WARN' }
        }
    }
    if (Test-Path -LiteralPath $LauncherExe) { return @($LauncherExe, "`"$StudioCopy`"") }
    $psx = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
    return @($psx, "-NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File `"$StudioCopy`"")
}

function New-S7Shortcut {
    param([string]$Path, [string]$Target, [string]$Arguments, [string]$Icon, [string]$Description)
    if ($script:DryRun) { Write-S7 "DRY-RUN shortcut $Path"; return }
    $ws = New-Object -ComObject WScript.Shell
    $l = $ws.CreateShortcut($Path)
    $l.TargetPath = $Target; $l.Arguments = $Arguments; $l.Description = $Description
    if ($Icon -and (Test-Path -LiteralPath $Icon)) { $l.IconLocation = "$Icon,0" }
    $l.Save()
}

function Set-FileTypeIcons {
    param([string]$IcoDir)
    $map = [ordered]@{
        txt = 'File-TXT'; text = 'File-TXT'; log = 'File-LOG'; md = 'File-MD'; markdown = 'File-MD'
        ini = 'File-INI'; cfg = 'File-INI'; conf = 'File-INI'; inf = 'File-INI'
        json = 'File-JSON'; xml = 'File-XML'; xaml = 'File-XML'; csv = 'File-CSV'; tsv = 'File-CSV'
        doc = 'File-DOC'; docx = 'File-DOC'; odt = 'File-DOC'; rtf = 'File-RTF'
        xls = 'Spreadsheet'; xlsx = 'Spreadsheet'; ods = 'Spreadsheet'; ppt = 'Presentation'; pptx = 'Presentation'; odp = 'Presentation'
        pdf = 'PDF'
        zip = 'File-ZIP'; rar = 'File-ZIP'; '7z' = 'File-ZIP'; tar = 'File-ZIP'; gz = 'File-ZIP'; tgz = 'File-ZIP'; cab = 'File-ZIP'
        iso = 'File-ISO'; img = 'File-ISO'
        jpg = 'File-Image'; jpeg = 'File-Image'; png = 'File-Image'; gif = 'File-Image'; bmp = 'File-Image'; webp = 'File-Image'
        tif = 'File-Image'; tiff = 'File-Image'; heic = 'File-Image'; svg = 'File-Image'
        mp3 = 'File-Audio'; wav = 'File-Audio'; flac = 'File-Audio'; aac = 'File-Audio'; m4a = 'File-Audio'; ogg = 'File-Audio'; wma = 'File-Audio'; opus = 'File-Audio'
        mp4 = 'File-Video'; mkv = 'File-Video'; avi = 'File-Video'; mov = 'File-Video'; wmv = 'File-Video'; webm = 'File-Video'; flv = 'File-Video'; m4v = 'File-Video'
        ps1 = 'File-PowerShell'; bat = 'File-BAT'; cmd = 'File-BAT'; py = 'File-PY'; js = 'File-JS'
        html = 'File-HTML'; htm = 'File-HTML'; css = 'File-CSS'
        cpp = 'File-CPP'; c = 'File-CPP'; h = 'File-CPP'; hpp = 'File-CPP'; cs = 'File-CS'; java = 'File-JAVA'; sql = 'File-SQL'; sh = 'File-SH'
        dll = 'File-DLL'; sys = 'File-SYS'; msi = 'File-MSI'; apk = 'File-APK'; torrent = 'File-Torrent'
        ttf = 'File-Font'; otf = 'File-Font'; woff = 'File-Font'; woff2 = 'File-Font'
    }
    $n = 0
    foreach ($ext in $map.Keys) {
        $ico = Join-Path $IcoDir ('S7Rd-3D-' + $map[$ext] + '.ico')
        if (-not $script:DryRun -and -not (Test-Path -LiteralPath $ico)) { continue }
        $progs = New-Object System.Collections.Generic.List[string]
        try { $v = (Get-Item -LiteralPath "Registry::HKEY_CLASSES_ROOT\.$ext" -ErrorAction Stop).GetValue(''); if ($v) { $progs.Add([string]$v) } } catch { }
        try {
            $u = (Get-ItemProperty -LiteralPath "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\FileExts\.$ext\UserChoice" -ErrorAction Stop).ProgId
            if ($u -and $u -notlike 'Applications\*' -and $u -notlike 'AppX*' -and -not $progs.Contains([string]$u)) { $progs.Add([string]$u) }
        } catch { }
        foreach ($p in $progs) {
            try { Set-RegValue "HKCU:\Software\Classes\$p\DefaultIcon" '(Default)' "$ico,0" 'String'; $n++ } catch { }
        }
    }
    return $n
}

# Some keys (the account-picture list) can only be written by SYSTEM, not by administrators.
# The script runs once as a temporary SYSTEM task, which is deleted right after.
function Invoke-AsSystem {
    param([string]$Script, [string]$Label = 'SYSTEM task')
    if ($script:DryRun) { Write-S7 "DRY-RUN run as SYSTEM: $Label"; return }
    $name = 'S7Rd-System-' + [guid]::NewGuid().ToString('N').Substring(0, 12)
    $dir = Join-Path $env:SystemRoot 'Temp'             # admin/SYSTEM-only location for the temp script
    $ps1 = Join-Path $dir "$name.ps1"; $res = Join-Path $dir "$name.result"
    $body = "`$ErrorActionPreference = 'Stop'`r`ntry {`r`n$Script`r`n'OK' | Set-Content -LiteralPath '$res' -Encoding ASCII`r`n} catch { ('ERR ' + `$_.Exception.Message) | Set-Content -LiteralPath '$res' -Encoding ASCII }"
    Set-Content -LiteralPath $ps1 -Value $body -Encoding UTF8
    try {
        $sysPs = Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe'
        $act = New-ScheduledTaskAction -Execute $sysPs -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$ps1`""
        $pr  = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 2)
        Register-ScheduledTask -TaskName $name -TaskPath '\' -Action $act -Principal $pr -Settings $set -Force -ErrorAction Stop | Out-Null
        Start-ScheduledTask -TaskName $name -TaskPath '\' -ErrorAction Stop
        for ($i = 0; $i -lt 80 -and -not (Test-Path -LiteralPath $res); $i++) { Start-Sleep -Milliseconds 250 }
        $r = if (Test-Path -LiteralPath $res) { (Get-Content -LiteralPath $res -Raw).Trim() } else { 'ERR the SYSTEM task did not finish in 20 s' }
        if ($r -ne 'OK') { throw ($r -replace '^ERR ', '') }
    } finally {
        Unregister-ScheduledTask -TaskName $name -TaskPath '\' -Confirm:$false -ErrorAction SilentlyContinue
        Remove-Item -LiteralPath $ps1, $res -Force -ErrorAction SilentlyContinue
    }
}

function ConvertTo-PsLiteral([string]$Text) { return "'" + ($Text -replace "'", "''") + "'" }

function Set-AccountPicture {
    param([string]$SourceDir)
    $sid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    $sizes = 32, 40, 48, 96, 192, 208, 240, 448
    $found = 0
    foreach ($z in $sizes) { if (Test-Path -LiteralPath (Join-Path $SourceDir "S7Rd-Account-$z.png")) { $found++ } }
    if ($found -eq 0) { return $false }
    # Windows protects C:\Users\Public\AccountPictures\<SID>: try it first, otherwise use our own ProgramData folder
    # (the registry only stores a path, so any folder that every account can read works).
    # (C:\Users\Public\AccountPictures\<SID> is SYSTEM-only, so it is not tried any more.)
    $candidates = @((Join-Path $AppRoot 'AccountPicture'))
    $dir = $null
    foreach ($cand in $candidates) {
        try {
            New-Dir $cand
            if ($script:DryRun) { $dir = $cand; break }
            $probe = Join-Path $cand 'S7Rd-write-test.tmp'
            Set-Content -LiteralPath $probe -Value 'x' -ErrorAction Stop
            Remove-Item -LiteralPath $probe -Force -ErrorAction SilentlyContinue
            $dir = $cand; break
        } catch { Write-S7 "Cannot write to $cand ($($_.Exception.Message)); trying next folder." 'INFO' }
    }
    if (-not $dir) { throw 'no writable folder for the account picture' }
    # copy the files, snapshot the old values, then write all values in one SYSTEM task
    $key = "$KeyAcctPics\$sid"
    $lines = New-Object System.Collections.Generic.List[string]
    $lines.Add('$k = ' + (ConvertTo-PsLiteral $key))
    $lines.Add('if (-not (Test-Path -LiteralPath $k)) { New-Item -Path $k | Out-Null }')
    $done = 0
    foreach ($z in $sizes) {
        $src = Join-Path $SourceDir "S7Rd-Account-$z.png"
        if (-not (Test-Path -LiteralPath $src)) { continue }
        $dst = Join-Path $dir "S7Rd-Account-$z.png"
        Copy-Asset $src $dst
        if (-not $script:DryRun) { Save-RegSnapshot -Path $key -Name "Image$z" }
        $lines.Add("New-ItemProperty -LiteralPath `$k -Name 'Image$z' -Value $(ConvertTo-PsLiteral $dst) -PropertyType String -Force | Out-Null")
        $done++
    }
    if ($done -eq 0) { return $false }
    Invoke-AsSystem -Script ($lines -join "`r`n") -Label 'account picture registry values'
    Write-S7 "Account picture files: $dir (sign out and back in to see it everywhere)" 'INFO'
    return $true
}

# ---------------------------------------------------------------
# v8.1 helpers: taskbar badge
# ---------------------------------------------------------------
function Test-BadgeAutostart {
    try { if (Get-ScheduledTask -TaskName $BadgeTaskName -TaskPath '\' -ErrorAction Stop) { return $true } } catch { }
    return [bool](Get-ItemProperty -Path $BadgeRunKey -Name 'S7Rd-TaskbarBadge' -ErrorAction SilentlyContinue)
}

function Get-PowerGuid([string]$Text) {
    $m = [regex]::Match([string]$Text, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
    if ($m.Success) { return $m.Value } else { return $null }
}

function Set-S7PowerPlan {
    # A copy of the CURRENT plan named "S7R-d": same power settings, only the name changes.
    if ($script:DryRun) { Write-S7 'DRY-RUN create power plan "S7R-d" (copy of the active plan)'; Add-Result 'Power plan' 'DRY-RUN'; return }
    try {
        if (Test-Path -LiteralPath $PowerPlanFile) {
            $st = Get-Content -Raw -LiteralPath $PowerPlanFile | ConvertFrom-Json
            if ((& powercfg.exe /list 2>$null | Out-String) -match [regex]::Escape($st.New)) {
                & powercfg.exe /setactive $st.New 2>$null | Out-Null
                Add-Result 'Power plan' 'OK' 'S7R-d (already present)'; return
            }
        }
        $old = Get-PowerGuid (& powercfg.exe /getactivescheme 2>$null | Out-String)
        if (-not $old) { throw 'no active power plan found' }
        $new = Get-PowerGuid (& powercfg.exe /duplicatescheme $old 2>$null | Out-String)
        if (-not $new) { throw 'powercfg could not copy the plan' }
        & powercfg.exe /changename $new 'S7R-d' 'S7R-d | BUILT DIFFERENT - a copy of your previous power plan' 2>$null | Out-Null
        & powercfg.exe /setactive $new 2>$null | Out-Null
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $PowerPlanFile) | Out-Null
        (ConvertTo-Json -InputObject ([ordered]@{ Old = $old; New = $new })) | Set-Content -LiteralPath $PowerPlanFile -Encoding UTF8
        Write-S7 'Power plan "S7R-d" created and active (same settings as your previous plan).' 'OK'
        Add-Result 'Power plan' 'OK' 'S7R-d'
    } catch { Write-S7 "Power plan: $($_.Exception.Message)" 'WARN'; Add-Result 'Power plan' 'WARN' }
}

function Remove-S7PowerPlan {
    if (-not (Test-Path -LiteralPath $PowerPlanFile)) { return }
    if ($script:DryRun) { Write-S7 'DRY-RUN restore previous power plan and delete "S7R-d"'; return }
    try {
        $st = Get-Content -Raw -LiteralPath $PowerPlanFile | ConvertFrom-Json
        if ($st.Old) { & powercfg.exe /setactive $st.Old 2>$null | Out-Null }
        if ($st.New) { & powercfg.exe /delete $st.New 2>$null | Out-Null }
        Remove-Item -LiteralPath $PowerPlanFile -Force -ErrorAction SilentlyContinue
        Write-S7 'Previous power plan restored; "S7R-d" plan deleted.' 'OK'
        Add-Result 'Power plan' 'RESTORED'
    } catch { Write-S7 "Power plan: $($_.Exception.Message)" 'WARN' }
}

function Start-TaskbarBadge {
    # Opening the launcher shortcut through Explorer runs the badge as the signed-in user
    # (medium integrity) even though this installer window is elevated.
    if (-not (Test-Path -LiteralPath $BadgeLauncher)) { return }
    for ($i = 0; $i -lt 20; $i++) {
        if (@(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $MySession }).Count -gt 0) { break }
        Start-Sleep -Milliseconds 500
    }
    Start-Sleep -Seconds 2   # let the taskbar finish loading so the badge finds the Start button
    try {
        Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList "`"$BadgeLauncher`""
        Write-S7 'Taskbar badge started.' 'OK'
    } catch { Write-S7 "Taskbar badge will appear at next sign-in ($($_.Exception.Message))." 'WARN' }
}

function Remove-TaskbarBadge {
    $src = if (Test-Path -LiteralPath $BadgeInstalled) { $BadgeInstalled } elseif (Test-Path -LiteralPath $BadgeSrc) { $BadgeSrc } else { $null }
    if (-not $src) {
        Remove-ItemProperty -Path $BadgeRunKey -Name 'S7Rd-TaskbarBadge' -ErrorAction SilentlyContinue
        Add-Result 'Taskbar badge' 'SKIPPED' 'not installed'
        return
    }
    if ($script:DryRun) { Write-S7 "DRY-RUN remove taskbar badge ($BadgeAppDir)"; Add-Result 'Taskbar badge' 'DRY-RUN'; return }
    try {
        # run a temp copy: the uninstaller deletes its own folder
        $tmp = Join-Path $env:TEMP ('S7Rd-TaskbarBadge-uninstall-' + $Stamp + '.ps1')
        Copy-Item -LiteralPath $src -Destination $tmp -Force
        $out = & $PsExe -NoProfile -ExecutionPolicy Bypass -File $tmp -Uninstall 2>&1
        foreach ($l in @($out)) { if ("$l".Trim()) { Write-S7 "badge: $l" 'INFO' } }
        Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue
        Add-Result 'Taskbar badge' 'REMOVED'
    } catch { Write-S7 "Taskbar badge: $($_.Exception.Message)" 'WARN'; Add-Result 'Taskbar badge' 'WARN' }
}

# ---------------------------------------------------------------
# Install
# ---------------------------------------------------------------
function Invoke-Install {
    $wallSrc  = Join-Path $PSScriptRoot 'Wallpapers'
    $soundSrc = Join-Path $PSScriptRoot 'Sounds'
    $iconSrc  = Join-Path $PSScriptRoot 'Icons'

    # ---- 1. Preflight ------------------------------------------------
    Show-Step 'Preflight checks'
    $os = Get-CimInstance Win32_OperatingSystem
    $build = [int]$os.BuildNumber
    if ($build -lt 21996) { Write-S7 "Windows build $build detected - this theme targets Windows 11 (build 21996 or newer)." 'WARN' }
    else { Write-S7 "$($os.Caption) (build $build)" 'OK' }
    $isHome = $os.Caption -match 'Home'

    $shellUser = $null
    $me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    try {
        $ex = Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$MySession" | Select-Object -First 1
        if ($ex) {
            $o = Invoke-CimMethod -InputObject $ex -MethodName GetOwner
            $shellUser = "$($o.Domain)\$($o.User)"
        }
    } catch { $shellUser = $null }
    if ($shellUser -and ($shellUser -ne $me)) {
        $msg = "Elevated as '$me' but the desktop belongs to '$shellUser'. Per-user settings would go to the wrong profile."
        if ($Force) { Write-S7 "$msg Continuing because of -Force." 'WARN' }
        else { throw "$msg Run from the desktop user's own admin session, or use -Force." }
    }

    Test-PackageIntegrity

    $wallSet = [pscustomobject]@{ Lock = $null; Hero = $null; Walls = @() }
    if (Test-Asset $wallSrc 'Wallpapers folder') { $wallSet = Get-WallpaperSet $wallSrc }
    $useSlide = (-not $NoSlideshow) -and (-not $SkipThemeFile) -and (-not $SkipWallpaper) -and ($wallSet.Walls.Count -ge 2)
    if ($useSlide) { Write-S7 "Slideshow: $($wallSet.Walls.Count) images, every $SlideshowMinutes min$(if ($Shuffle) { ', shuffled' })." 'INFO' }

    if ($RestorePoint -and -not $script:DryRun) {
        try {
            Enable-ComputerRestore -Drive "$env:SystemDrive\" -ErrorAction SilentlyContinue
            Checkpoint-Computer -Description 'S7R-d Theme Install' -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
            Write-S7 'System restore point created.' 'OK'
            Add-Result 'Restore point' 'OK'
        } catch {
            Write-S7 "Restore point not created: $($_.Exception.Message)" 'WARN'
            Add-Result 'Restore point' 'WARN' 'not created (Windows allows one per 24h)'
        }
    }

    # ---- 2. Backup the ORIGINAL state before touching anything --------
    Show-Step 'Backing up your current settings'
    Import-Backup
    foreach ($s in $SnapshotList) { Save-RegSnapshot -Path $s[0] -Name $s[1] }
    Export-Backup
    if (-not $script:DryRun) { Write-S7 "Backup saved: $BackupFile" 'OK' }
    Add-Result 'Backup' 'OK' "$($script:BackupEntries.Count) values"

    # ---- 3. Wallpaper files ------------------------------------------
    Show-Step 'Copying wallpapers'
    if ($wallSet.Walls.Count -gt 0 -or $wallSet.Lock) {
        New-Dir $WallDest
        # remove S7R-d wallpapers from an earlier version that are no longer in the pack (the slideshow shows the whole folder)
        $keep = @($wallSet.Walls | ForEach-Object { $_.Name })
        if ($wallSet.Lock) { $keep += $wallSet.Lock.Name }
        foreach ($old in @(Get-ChildItem -LiteralPath $WallDest -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'S7Rd-*' -and $keep -notcontains $_.Name })) {
            if ($script:DryRun) { Write-S7 "DRY-RUN remove old wallpaper $($old.Name)"; continue }
            Remove-Item -LiteralPath $old.FullName -Force -ErrorAction SilentlyContinue
            Write-S7 "Removed old wallpaper $($old.Name)" 'INFO'
        }
        # copies of older pictures that S7R-d Studio made for its slideshow
        $studioSlides = Join-Path $env:LOCALAPPDATA 'S7Rd\Slideshow'
        if (-not $script:DryRun -and (Test-Path -LiteralPath $studioSlides)) {
            Get-ChildItem -LiteralPath $studioSlides -File -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -like 'S7Rd-*' -and $keep -notcontains $_.Name } |
                Remove-Item -Force -ErrorAction SilentlyContinue
        }
        foreach ($w in $wallSet.Walls) { Copy-Asset $w.FullName $WallDest }
        Write-S7 "$($wallSet.Walls.Count) wallpaper(s) installed to $WallDest" 'OK'
        Add-Result 'Wallpaper files' 'OK' "$($wallSet.Walls.Count) image(s)"
    } else { Add-Result 'Wallpaper files' 'SKIPPED' 'no usable images' }

    # ---- 4. Theme file (generated; applied first so our overrides win) --
    Show-Step 'Theme file'
    $accent = Get-AccentValues $AccentColor
    if (-not $SkipThemeFile -and $wallSet.Hero) {
        New-Dir (Split-Path $ThemeFileDest)
        $themeLines = New-ThemeFile -WallSet $wallSet -UseSlideshow $useSlide -AccentHex $accent.Hex
        if ($script:DryRun) { Write-S7 "DRY-RUN write $ThemeFileDest ($($themeLines.Count) lines)" }
        else { Set-Content -LiteralPath $ThemeFileDest -Value $themeLines -Encoding Unicode }
        $applied = Invoke-ThemeApply -Path $ThemeFileDest
        if ($applied) { Write-S7 'Theme applied.' 'OK'; Add-Result 'Theme file' 'OK' $(if ($useSlide) { 'slideshow' } else { 'static' }) }
        else { Write-S7 'Theme file written, but Windows did not confirm it. The settings below are still applied directly.' 'WARN'; Add-Result 'Theme file' 'PARTIAL' 'not confirmed' }
    } else { Add-Result 'Theme file' 'SKIPPED' }

    # ---- 5. Static desktop wallpaper ---------------------------------
    Show-Step 'Desktop wallpaper'
    if ($SkipWallpaper -or -not $wallSet.Hero) {
        Add-Result 'Wallpaper' 'SKIPPED'
    } elseif ($useSlide) {
        Write-S7 'Slideshow is handled by the theme.' 'INFO'
        Add-Result 'Wallpaper' 'OK' 'slideshow'
    } else {
        $heroDest = Join-Path $WallDest $wallSet.Hero.Name
        Set-RegValue $KeyDesktop 'Wallpaper'      $heroDest 'String'
        Set-RegValue $KeyDesktop 'WallpaperStyle' '10'      'String'   # Fill
        Set-RegValue $KeyDesktop 'TileWallpaper'  '0'       'String'
        Set-DesktopWallpaper -Path $heroDest
        Write-S7 "Wallpaper applied (Fill): $($wallSet.Hero.Name)" 'OK'
        Add-Result 'Wallpaper' 'OK' $wallSet.Hero.Name
    }

    # ---- 6. Mode + accent --------------------------------------------
    Show-Step 'Color mode and accent'
    if ($Mode -ne 'Keep') {
        $light = if ($Mode -eq 'Light') { 1 } else { 0 }
        Set-RegValue $KeyPers 'AppsUseLightTheme'    $light 'DWord'
        Set-RegValue $KeyPers 'SystemUsesLightTheme' $light 'DWord'
        Write-S7 "$Mode mode set." 'OK'
        Add-Result 'Color mode' 'OK' $Mode
    }
    if (-not $SkipAccent) {
        Set-RegValue $KeyDwm    'ColorizationColor' (ConvertTo-DWord $accent.Argb) 'DWord'
        Set-RegValue $KeyDwm    'AccentColor'       (ConvertTo-DWord $accent.Abgr) 'DWord'
        Set-RegValue $KeyDwm    'ColorPrevalence'   1 'DWord'
        Set-RegValue $KeyAccent 'AccentColorMenu'   (ConvertTo-DWord $accent.Abgr) 'DWord'
        Set-RegValue $KeyAccent 'StartColorMenu'    (ConvertTo-DWord $accent.StartAbgr) 'DWord'
        Set-RegValue $KeyAccent 'AccentPalette'     $accent.Palette 'Binary'
        Set-RegValue $KeyPers   'ColorPrevalence'   1 'DWord'
        Write-S7 "Accent color set to #$($accent.Hex)." 'OK'
        Add-Result 'Accent' 'OK' "#$($accent.Hex)"
    } else { Add-Result 'Accent' 'SKIPPED' }

    # ---- 7. Lock screen ----------------------------------------------
    Show-Step 'Lock screen'
    if ($SkipLockScreen -or -not $wallSet.Lock) {
        if (-not $SkipLockScreen) { Write-S7 'No lock screen image found (file name must contain Lock, Login or Logon).' 'WARN' }
        Add-Result 'Lock screen' 'SKIPPED'
    } else {
        New-Dir $ThemeDestRoot
        $lockDest = Join-Path $ThemeDestRoot $wallSet.Lock.Name
        Copy-Asset $wallSet.Lock.FullName $lockDest
        Set-RegValue $KeyCsp 'LockScreenImagePath'   $lockDest 'String'
        Set-RegValue $KeyCsp 'LockScreenImageUrl'    $lockDest 'String'
        Set-RegValue $KeyCsp 'LockScreenImageStatus' 1         'DWord'
        if ($isHome) {
            Write-S7 'Windows Home usually ignores this policy. Set it once in Settings > Personalization > Lock screen > Picture.' 'WARN'
            Add-Result 'Lock screen' 'PARTIAL' 'Home edition - set manually'
        } else {
            Write-S7 'Lock screen registered (visible after next lock or sign-in). Note: Windows may lock this setting; -Uninstall releases it.' 'OK'
            Add-Result 'Lock screen' 'OK'
        }
    }

    # ---- 8. Sounds ---------------------------------------------------
    Show-Step 'Sound scheme'
    $wavs = @()
    if (-not $SkipSounds -and (Test-Path -LiteralPath $soundSrc)) { $wavs = @(Get-ChildItem -LiteralPath $soundSrc -Filter '*.wav' -File) }
    if ($wavs.Count -gt 0) {
        New-Dir $SoundDest
        foreach ($w in $wavs) { Copy-Asset $w.FullName $SoundDest }

        Set-RegValue "HKCU:\AppEvents\Schemes\Names\$SchemeKey" '(Default)' $SchemeName 'String'
        $mapped = 0; $absent = 0; $missingWav = @{}
        $uiEvents = 'Open', 'Close', 'Maximize', 'Minimize', 'RestoreUp', 'RestoreDown', 'MenuPopup', 'MenuCommand', 'Navigating', 'ActivatingDocument', 'MoveMenuItem'
        foreach ($m in $SoundMap) {
            if ($NoUiSounds -and ($uiEvents -contains $m.Event)) { continue }
            # only events Windows knows on this PC (no new keys for events that do not exist here)
            if (-not (Test-Path -LiteralPath "HKCU:\AppEvents\Schemes\Apps\$($m.App)\$($m.Event)")) { $absent++; continue }
            $wavSrc = Join-Path $soundSrc $m.Wav
            if (-not (Test-Path -LiteralPath $wavSrc)) {
                if (-not $missingWav.ContainsKey($m.Wav)) { Write-S7 "Sound file missing: $($m.Wav) - its events are left unchanged." 'WARN'; $missingWav[$m.Wav] = $true }
                continue
            }
            $wavDest = Join-Path $SoundDest $m.Wav
            foreach ($sub in @('.Current', $SchemeKey)) {
                Set-RegValue "HKCU:\AppEvents\Schemes\Apps\$($m.App)\$($m.Event)\$sub" '(Default)' $wavDest 'String'
            }
            $mapped++
        }
        Set-RegValue 'HKCU:\AppEvents\Schemes' '(Default)' $SchemeKey 'String'
        Write-S7 "Sound scheme '$SchemeName' applied ($mapped event(s)$(if ($absent) { "; $absent not present on this PC" }))." 'OK'
        Write-S7 'Tip: Settings > Personalization > Themes > Sounds lets you preview each sound.' 'INFO'
        Add-Result 'Sounds' 'OK' "$mapped events"
    } else { Add-Result 'Sounds' 'SKIPPED' $(if ($SkipSounds) { '' } else { 'no .wav files' }) }

    # ---- 9. Icons ----------------------------------------------------
    Show-Step 'Icons (Recycle Bin, This PC, folders, drives, user folders)'
    $icoRoot = Join-Path $iconSrc '3D\ICO'
    $iconFiles = @()
    if (-not $SkipIcons -and (Test-Path -LiteralPath $iconSrc)) { $iconFiles = @(Get-ChildItem -LiteralPath $iconSrc -Recurse -File) }
    if ($iconFiles.Count -gt 0) {
        # v7: copy the WHOLE Icons tree (v6 only copied the top folder, so the 3D icons were never applied)
        foreach ($f in $iconFiles) {
            $rel = $f.FullName.Substring($iconSrc.Length).TrimStart('\')
            $dest = Join-Path $IconDest $rel
            New-Dir (Split-Path $dest)
            Copy-Asset $f.FullName $dest
        }
        $I3 = Join-Path $IconDest '3D\ICO'
        $applied = 0
        function Use-Ico([string]$name) { $p = Join-Path $I3 $name; if ((Test-Path -LiteralPath (Join-Path $icoRoot $name)) -or $script:DryRun) { return $p } else { return $null } }

        # Recycle Bin (v6 behaviour kept)
        $fullIco  = Join-Path $IconDest 'S7Rd-RecycleFull.ico'
        $emptyIco = Join-Path $IconDest 'S7Rd-RecycleEmpty.ico'
        if (Test-Path -LiteralPath (Join-Path $iconSrc 'S7Rd-RecycleEmpty.ico')) {
            Set-RegValue $BinClsidPath '(Default)' $emptyIco 'String'
            Set-RegValue $BinClsidPath 'empty'     $emptyIco 'String'
            Set-RegValue $BinClsidPath 'full'      $fullIco  'String'
            $applied++
        }
        # Desktop icons: This PC, User files, Network, Control Panel
        $map = @(
            @{ Key = $KeyThisPc;     Ico = 'S7Rd-3D-ThisPC.ico';   Name = 'This PC' },
            @{ Key = $KeyUserFiles;  Ico = 'S7Rd-3D-User.ico';     Name = 'User files' },
            @{ Key = $KeyNetworkCls; Ico = 'S7Rd-3D-Network.ico';  Name = 'Network' },
            @{ Key = $KeyCplCls;     Ico = 'S7Rd-3D-Settings.ico'; Name = 'Control Panel' }
        )
        foreach ($m in $map) {
            $p = Use-Ico $m.Ico
            if ($p) { Set-RegValue ($m.Key + '\DefaultIcon') '(Default)' $p 'String'; $applied++; Write-S7 "$($m.Name) icon set." 'OK' }
        }
        # Folder (closed/open) and generic drive icons: every folder in Explorer
        $fc = Use-Ico 'S7Rd-3D-Folder.ico'; $fo = Use-Ico 'S7Rd-3D-FolderOpen.ico'; $dr = Use-Ico 'S7Rd-3D-Drive.ico'
        try {
            if ($fc) { Set-RegValue $KeyShellIcons '3' "$fc,0" 'String'; $applied++ }
            if ($fo) { Set-RegValue $KeyShellIcons '4' "$fo,0" 'String' }
            if ($dr) { Set-RegValue $KeyShellIcons '8' "$dr,0" 'String' }
            $ssd = Use-Ico 'S7Rd-3D-DriveSSD.ico'
            if ($ssd) {
                $sysLetter = $env:SystemDrive.Substring(0, 1).ToUpper()
                Set-RegValue "$KeyDriveIcons\$sysLetter\DefaultIcon" '(Default)' $ssd 'String'
            }
            # v8: every other built-in generic icon (unknown file, document, program, removable/network/optical/RAM drive, shortcut arrow)
            $extra = @(
                @('0', 'S7Rd-3D-File-Unknown.ico'), @('1', 'S7Rd-3D-File-Generic.ico'), @('2', 'S7Rd-3D-App.ico'),
                @('7', 'S7Rd-3D-USB.ico'), @('9', 'S7Rd-3D-DriveNet.ico'), @('10', 'S7Rd-3D-DriveNet.ico'),
                @('11', 'S7Rd-3D-Disc.ico'), @('12', 'S7Rd-3D-Chip.ico'), @('29', 'S7Rd-3D-ShortcutOverlay.ico')
            )
            foreach ($x in $extra) {
                $xp = Use-Ico $x[1]
                if ($xp) { Set-RegValue $KeyShellIcons $x[0] "$xp,0" 'String' }
            }
            Write-S7 'Folder, drive and generic icons set.' 'OK'
        } catch { Write-S7 "Folder/drive icons need admin rights: $($_.Exception.Message)" 'WARN' }
        # Personal folders (desktop.ini): Documents, Pictures, Music, Videos, Downloads, Desktop
        $pf = @(
            @{ Path = [Environment]::GetFolderPath('MyDocuments'); Ico = 'S7Rd-3D-Documents.ico' },
            @{ Path = [Environment]::GetFolderPath('MyPictures');  Ico = 'S7Rd-3D-Pictures.ico' },
            @{ Path = [Environment]::GetFolderPath('MyMusic');     Ico = 'S7Rd-3D-Music.ico' },
            @{ Path = [Environment]::GetFolderPath('MyVideos');    Ico = 'S7Rd-3D-Videos.ico' },
            @{ Path = (Join-Path $env:USERPROFILE 'Downloads');    Ico = 'S7Rd-3D-Downloads.ico' },
            @{ Path = [Environment]::GetFolderPath('Desktop');     Ico = 'S7Rd-3D-Desktop.ico' }
        )
        $pfOk = 0
        foreach ($x in $pf) {
            $p = Use-Ico $x.Ico
            if ($p -and (Set-FolderIcon -Folder $x.Path -Icon $p)) { $pfOk++ }
        }
        Write-S7 "$pfOk personal folder icon(s) set." 'OK'
        $ftN = 0
        try { $ftN = Set-FileTypeIcons -IcoDir $I3 } catch { Write-S7 "File-type icons: $($_.Exception.Message)" 'WARN' }
        Write-S7 "$ftN file-type icon(s) set (txt, docx, pdf, zip, images, audio, video, scripts, code ...)." 'OK'
        Write-S7 "All icons copied to $I3 ($((@($iconFiles | Where-Object { $_.Extension -eq '.ico' })).Count) .ico files). App icon: $(Join-Path $IconDest 'S7Rd-App.ico')" 'INFO'
        Add-Result 'Icons' 'OK' "$applied system icons + $pfOk folders"
        if (-not $script:DryRun) {
            Start-Process 'ie4uinit.exe' -ArgumentList '-ClearIconCache' -WindowStyle Hidden -ErrorAction SilentlyContinue
            Start-Process 'ie4uinit.exe' -ArgumentList '-show' -WindowStyle Hidden -ErrorAction SilentlyContinue
        }
    } else { Add-Result 'Icons' 'SKIPPED' $(if ($SkipIcons) { '' } else { 'no icon files' }) }

    # ---- 10. Cursors -------------------------------------------------
    Show-Step 'Mouse cursors'
    $curSrc = Join-Path $PSScriptRoot 'Cursors'
    $curOk = (-not $SkipCursors) -and (Test-Path -LiteralPath $curSrc)
    if ($curOk) {
        foreach ($v in $CursorMap.Values) {
            if (-not (Test-Path -LiteralPath (Join-Path $curSrc $v))) { $curOk = $false; Write-S7 "Cursor file missing: $v" 'WARN' }
        }
    }
    if ($curOk) {
        New-Dir $CursorDest
        foreach ($cf in @(Get-ChildItem -LiteralPath $curSrc -File)) { Copy-Asset $cf.FullName $CursorDest }
        # v8.1: make every cursor background transparent (fixes solid black/white squares) on the
        # INSTALLED copies only, so the package files and SHA256SUMS.txt stay unchanged
        $repair = Join-Path $PSScriptRoot 'Repair-S7RdCursors.ps1'
        if ((Test-Path -LiteralPath $repair) -and -not $script:DryRun) {
            try {
                $rOut = & $PsExe -NoProfile -ExecutionPolicy Bypass -File $repair -Path $CursorDest 2>&1
                foreach ($l in @($rOut)) { if ("$l".Trim()) { Write-S7 ("cursor: " + "$l".Trim()) 'INFO' } }
            } catch { Write-S7 "Cursor transparency repair skipped: $($_.Exception.Message)" 'WARN' }
        }
        $curPaths = @()
        foreach ($ck in $CursorMap.Keys) {
            $cp = Join-Path $CursorDest $CursorMap[$ck]
            $curPaths += $cp
            Set-RegValue $KeyCursors $ck $cp 'ExpandString'
        }
        Set-RegValue $KeyCursors '(Default)'     $SchemeName 'String'
        Set-RegValue $KeyCursors 'Scheme Source' 1           'DWord'
        Set-RegValue $KeySchemes $SchemeName     ($curPaths -join ',') 'ExpandString'
        Update-Cursors
        Write-S7 "Cursor scheme '$SchemeName' applied (17 cursors)." 'OK'
        Add-Result 'Cursors' 'OK' '17 cursors'
    } else { Add-Result 'Cursors' 'SKIPPED' $(if ($SkipCursors) { '' } else { 'Cursors folder incomplete' }) }

    # ---- 11. Windows branding and names ------------------------------
    Show-Step 'Windows branding and names'
    if (-not $SkipBranding) {
        $oemBmp = Join-Path $PSScriptRoot 'Branding\S7Rd-OEM-Logo.bmp'
        $logoDest = $null
        if (Test-Path -LiteralPath $oemBmp) {
            New-Dir $ThemeDestRoot
            $logoDest = Join-Path $ThemeDestRoot 'S7Rd-OEM-Logo.bmp'
            Copy-Asset $oemBmp $logoDest
        }
        Set-RegValue $KeyOem 'Manufacturer' 'S7R-d'           'String'
        Set-RegValue $KeyOem 'Model'        'BUILT DIFFERENT' 'String'
        Set-RegValue $KeyOem 'SupportHours' 'Always'          'String'
        if ($logoDest) { Set-RegValue $KeyOem 'Logo' $logoDest 'String' }
        Set-RegValue $KeyNt 'RegisteredOwner'        'S7R-d'                  'String'
        Set-RegValue $KeyNt 'RegisteredOrganization' 'S7R-d | BUILT DIFFERENT' 'String'
        Set-RegValue $KeyThisPc 'LocalizedString' $PcName    'ExpandString'
        Set-RegValue $KeyBinCls '(Default)'       'S7R-d Bin' 'String'
        Set-RegValue $KeyNetworkCls 'LocalizedString' 'S7R-d Network' 'ExpandString'
        Set-RegValue $KeyCplCls 'LocalizedString' 'S7R-d Control Panel' 'ExpandString'
        # Explorer shows this instead of the volume label: "S7R-d (C:)". The disk itself is not touched.
        $sysDrive = $env:SystemDrive.TrimEnd(':')
        Set-RegValue "$KeyDriveIcons\$sysDrive\DefaultLabel" '(Default)' 'S7R-d' 'String'
        # Network computer description (Settings > About, Network, File sharing)
        Set-RegValue $KeySrvParams 'srvcomment' 'S7R-d | BUILT DIFFERENT' 'String'
        Write-S7 'OEM info, owner, This PC, Recycle Bin, Network, Control Panel, system drive and PC description set to S7R-d.' 'OK'
        Add-Result 'Branding' 'OK' 'OEM, owner, This PC, Bin, Network, Control Panel, C: label, description'

        if (-not $SkipDesktopMenu -and (Test-Path -LiteralPath $StudioSrc)) {
            $sc = Get-StudioCommand
            Set-RegValue $KeyDeskMenu 'MUIVerb' 'S7R-d Studio' 'String'
            Set-RegValue $KeyDeskMenu 'Icon' (Join-Path $IconDest 'S7Rd-App.ico') 'String'
            Set-RegValue $KeyDeskMenu 'Position' 'Top' 'String'
            Set-RegValue "$KeyDeskMenu\command" '(Default)' ("`"" + $sc[0] + "`" " + $sc[1]) 'String'
            Add-Result 'Desktop menu' 'OK' 'right-click desktop > S7R-d Studio'
        } else { Add-Result 'Desktop menu' 'SKIPPED' }

        if (-not $SkipPowerPlan) { Set-S7PowerPlan } else { Add-Result 'Power plan' 'SKIPPED' }
    } else { Add-Result 'Branding' 'SKIPPED' }

    if (-not $SkipPcName) {
        $pending = Get-RegVal $KeyPcName 'ComputerName'
        $isDomain = $false
        try { $isDomain = [bool](Get-CimInstance Win32_ComputerSystem).PartOfDomain } catch { }
        if ($isDomain) {
            Write-S7 'This PC is joined to a domain - the computer name was NOT changed.' 'WARN'
            Add-Result 'PC name' 'SKIPPED' 'domain-joined'
        } elseif ($pending -ieq $PcName) {
            Add-Result 'PC name' 'OK' "already $PcName"
        } elseif ($script:DryRun) {
            Write-S7 "DRY-RUN rename computer '$pending' -> '$PcName'"
            Add-Result 'PC name' 'DRYRUN' "$pending -> $PcName"
        } else {
            try {
                if (-not $script:OldPcName) { $script:OldPcName = $pending }
                $script:NewPcName = $PcName
                Rename-Computer -NewName $PcName -Force -ErrorAction Stop | Out-Null
                Write-S7 "PC name will become '$PcName' after a restart (was '$pending')." 'OK'
                Add-Result 'PC name' 'PARTIAL' 'restart required'
            } catch {
                Write-S7 "PC name not changed: $($_.Exception.Message)" 'WARN'
                Add-Result 'PC name' 'WARN' 'not changed'
            }
        }
    } else { Add-Result 'PC name' 'SKIPPED' }

    # ---- 11b. Start menu and account picture ---------------------------
    Show-Step 'Start menu (S7R-d folder) and account picture'
    if (-not $SkipStartMenu) {
        try {
            New-Dir $StartMenuDir
            New-Dir (Split-Path $InstallerCopy)
            Copy-Asset (Join-Path $PSScriptRoot 'Install-S7RdTheme.ps1') $InstallerCopy
            $appIco = Join-Path $IconDest 'S7Rd-App.ico'
            $psx = $PsExe
            New-S7Shortcut (Join-Path $StartMenuDir 'S7R-d Wallpapers.lnk') 'explorer.exe' "`"$WallDest`"" $appIco 'S7R-d wallpapers folder'
            New-S7Shortcut (Join-Path $StartMenuDir 'S7R-d Theme - Verify.lnk') $psx "-NoProfile -ExecutionPolicy Bypass -File `"$InstallerCopy`" -Verify" $appIco 'Check that the S7R-d theme is applied'
            if (Test-Path -LiteralPath $StudioSrc) {
                Copy-Asset $StudioSrc $StudioCopy
                $sc = Get-StudioCommand
                New-S7Shortcut (Join-Path $StartMenuDir 'S7R-d Studio.lnk') $sc[0] $sc[1] $appIco 'S7R-d Studio - live theme editor (accent, wallpaper, taskbar, profiles)'
            }
            New-S7Shortcut (Join-Path $StartMenuDir 'S7R-d Theme - Uninstall.lnk') $psx "-NoProfile -ExecutionPolicy Bypass -File `"$InstallerCopy`" -Uninstall" $appIco 'Remove the S7R-d theme and restore your old settings'
            Write-S7 "Start menu folder 'S7R-d' created (All apps > S7R-d). Right-click an item > Pin to Start." 'OK'
            Add-Result 'Start menu folder' 'OK' 'All apps > S7R-d'
        } catch { Write-S7 "Start menu shortcuts: $($_.Exception.Message)" 'WARN'; Add-Result 'Start menu folder' 'WARN' }
    } else { Add-Result 'Start menu folder' 'SKIPPED' }
    if (-not $SkipAccountPicture) {
        try {
            if (Set-AccountPicture -SourceDir (Join-Path $PSScriptRoot 'AccountPicture')) {
                Write-S7 'Account picture set (shown on the Start menu, sign-in and lock screen). Microsoft accounts may sync their online picture back.' 'OK'
                Add-Result 'Account picture' 'OK'
            } else { Add-Result 'Account picture' 'SKIPPED' 'no files' }
        } catch { Write-S7 "Account picture not set: $($_.Exception.Message)" 'WARN'; Add-Result 'Account picture' 'WARN' }
    } else { Add-Result 'Account picture' 'SKIPPED' }

    # ---- 11c. Taskbar badge (automatic) -------------------------------
    Show-Step 'Taskbar badge (S7R-d next to the Start button)'
    if ($SkipTaskbarBadge) {
        Add-Result 'Taskbar badge' 'SKIPPED'
    } elseif (-not (Test-Path -LiteralPath $BadgeSrc)) {
        Write-S7 'TaskbarBadge\S7Rd-TaskbarBadge.ps1 not found in the package - badge skipped.' 'WARN'
        Add-Result 'Taskbar badge' 'SKIPPED' 'script not in package'
    } elseif ($script:DryRun) {
        Write-S7 "DRY-RUN install taskbar badge to $BadgeAppDir (autostart at sign-in, Start menu shortcuts)"
        Add-Result 'Taskbar badge' 'DRY-RUN'
    } else {
        try {
            # Installed in a child process so it is copied, registered for autostart and given its
            # shortcuts, but NOT started here (this window is elevated). It is started at the end,
            # through Explorer, so it runs as the normal signed-in user.
            $out = & $PsExe -NoProfile -ExecutionPolicy Bypass -File $BadgeSrc -Install -NoStart 2>&1
            foreach ($l in @($out)) { if ("$l".Trim()) { Write-S7 "badge: $l" 'INFO' } }
            if ((Test-Path -LiteralPath $BadgeInstalled) -and (Test-BadgeAutostart)) {
                $script:StartBadgeAtEnd = $true
                Write-S7 'Taskbar badge installed permanently: starts at every sign-in and comes back if it is ever closed. Double-click it for options.' 'OK'
                Add-Result 'Taskbar badge' 'OK' 'permanent (scheduled task)'
            } else {
                Write-S7 'Taskbar badge did not report a complete install.' 'WARN'
                Add-Result 'Taskbar badge' 'WARN' 'run 5-Install-TaskbarBadge.cmd'
            }
        } catch { Write-S7 "Taskbar badge: $($_.Exception.Message)" 'WARN'; Add-Result 'Taskbar badge' 'WARN' }
    }

    # ---- 12. Finalize ------------------------------------------------
    Show-Step 'Saving backup and refreshing shell'
    Export-Backup
    Update-Cursors
    Update-ShellSettings
}

# ---------------------------------------------------------------
# Main
# ---------------------------------------------------------------
$exitCode = 0
$transcribing = $false
try { $Host.UI.RawUI.WindowTitle = 'S7R-d | BUILT DIFFERENT - Theme Installer v' + $Version } catch { }
try {
    if (-not $script:DryRun) {
        New-Item -ItemType Directory -Force -Path $LogDir | Out-Null
        try { Start-Transcript -Path $LogFile -Force | Out-Null; $transcribing = $true } catch { }
        Get-ChildItem -LiteralPath $LogDir -Filter 'S7Rd-*.log' -ErrorAction SilentlyContinue |
            Sort-Object LastWriteTime -Descending | Select-Object -Skip 10 |
            Remove-Item -Force -ErrorAction SilentlyContinue
    }

    $title = if ($Uninstall) { 'UNINSTALL' } else { 'INSTALL' }
    Write-S7 "=== S7R-d [BUILT DIFFERENT] Theme $title (v$Version)$(if ($script:DryRun) { ' - DRY RUN' }) ===" 'HEAD'

    if ($Uninstall) { $script:StepTotal = 9; Invoke-Uninstall } else { Invoke-Install }

    if (-not $NoExplorerRestart -and -not $script:DryRun) {
        Write-S7 'Restarting Explorer...' 'INFO'
        # only THIS session's Explorer (other signed-in users keep theirs)
        Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $MySession } |
            Stop-Process -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 700
        # v7: delete the icon cache so the new icons show immediately
        Remove-Item -LiteralPath (Join-Path $env:LOCALAPPDATA 'IconCache.db') -Force -ErrorAction SilentlyContinue
        Get-ChildItem -LiteralPath (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Explorer') -Filter 'iconcache_*.db' -Force -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
        # Windows relaunches the shell on its own (in the user context); only fall back if it does not.
        $mine = { @(Get-Process -Name explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $MySession }).Count -gt 0 }
        for ($i = 0; $i -lt 10 -and -not (& $mine); $i++) { Start-Sleep -Milliseconds 500 }
        # Fallback only when not elevated: an Explorer started from an elevated window would run elevated
        if (-not (& $mine)) {
            if (Test-IsAdmin) { Write-S7 'Explorer did not come back by itself - press Ctrl+Shift+Esc > Run new task > explorer.' 'WARN' }
            else { Start-Process explorer.exe }
        }
    }
    if ($script:StartBadgeAtEnd -and -not $script:DryRun) {
        Start-TaskbarBadge
    }

    Write-Progress -Activity 'S7R-d Theme' -Completed
    Write-Host ''
    Write-S7 'Summary' 'HEAD'
    ($script:Results | Format-Table -AutoSize | Out-String).TrimEnd() | Write-Host
    Write-Host ''
    if (-not $script:DryRun) { Write-S7 "Log: $LogFile" 'INFO' }
    if ($Uninstall) { Write-S7 'S7R-d theme removed. Sign out and in if anything still looks off.' 'OK' }
    elseif ($script:DryRun) { Write-S7 'Dry run complete - nothing was changed.' 'OK' }
    else { Write-S7 'Your PC is now BUILT DIFFERENT. Restart once (PC name + sounds) to fully apply everything. Run with -Verify to check.' 'OK' }
}
catch {
    $exitCode = 1
    Write-Progress -Activity 'S7R-d Theme' -Completed
    Write-S7 "ERROR: $($_.Exception.Message)" 'ERR'
    Write-S7 "At line $($_.InvocationInfo.ScriptLineNumber) | Log: $LogFile" 'ERR'
    if (-not $script:DryRun -and -not $Uninstall -and $script:BackupEntries.Count -gt 0) {
        try { Export-Backup; Write-S7 'Backup is saved - run with -Uninstall to roll back.' 'WARN' }
        catch { Write-S7 "Backup could not be saved: $($_.Exception.Message)" 'ERR' }
    }
}
finally {
    if ($transcribing) { try { Stop-Transcript | Out-Null } catch { } }
    if ($Elevated -and -not $NoPause) {
        Write-Host ''
        Read-Host 'Press Enter to close'
    }
}
exit $exitCode

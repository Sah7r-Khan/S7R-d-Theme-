#Requires -Version 5.1
<#
.SYNOPSIS
    S7R-d [BUILT DIFFERENT] - Windows 11 Theme Installer (v5.0)

.DESCRIPTION
    Installs and applies the S7R-d theme: wallpapers (static or slideshow), accent
    color (with a full Windows 11 accent palette), dark/light mode, lock screen,
    sound scheme, Recycle Bin icons.
    100% local: this script makes NO network connections and sends NO data anywhere.

    For live, no-admin, undoable changes use S7Rd-Studio.ps1 instead. This installer
    is the "full" path: it copies files into Windows folders and needs admin rights.

    v5.0 highlights
      - Backup lives in your own profile (%LOCALAPPDATA%\S7Rd), one per user
      - Backup entries are allow-listed: a tampered backup.json cannot write
        arbitrary registry keys during an elevated uninstall
      - Uninstall only re-applies .theme files from Windows' own theme folders
      - Uninstall now really removes values/keys that did not exist before
        (fixes the blank Recycle Bin icon and dangling sound paths)
      - -SkipWallpaper is honored by the generated .theme file too
      - Backup is saved after every step (safe if the window is closed mid-way)
      - Explorer restart only touches YOUR session, never starts an elevated shell
      - Install options are remembered: -Verify checks what you installed
      - Files not listed in SHA256SUMS.txt are skipped (use -AllowUnlisted)
      - Old wallpapers are cleared before copying, so stale images never appear
      - Windows 11 AccentPalette is generated (Start/taskbar shades match)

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
.PARAMETER AllowUnlisted      Also install asset files that are not listed in SHA256SUMS.txt.
.PARAMETER Force              Continue even if the desktop user differs from the admin user.
.PARAMETER NoPause            Do not wait for Enter at the end of an elevated window.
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
    Package layout:  Wallpapers\  (images; the one whose name contains the word
                                   Lock, Login or Logon becomes the lock screen)
                     Sounds\      (optional .wav files)
                     Icons\       (optional .ico files)
    Exit codes: 0 = OK, 1 = error, 2 = -Verify found problems.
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
    [switch]$AllowUnlisted,
    [switch]$Force,
    [switch]$NoPause,
    [switch]$SkipWallpaper,
    [switch]$SkipAccent,
    [switch]$SkipLockScreen,
    [switch]$SkipSounds,
    [switch]$SkipIcons,
    [switch]$SkipThemeFile,
    [switch]$Elevated
)

$ErrorActionPreference = 'Stop'
$script:DryRun = [bool]$DryRun
$Version = '5.0'

# ---------------------------------------------------------------
# Constants and paths
# ---------------------------------------------------------------
$AppRoot       = Join-Path $env:LOCALAPPDATA 'S7Rd'
$LogDir        = Join-Path $AppRoot 'Logs'
$BackupFile    = Join-Path $AppRoot 'backup.json'
$LegacyBackup  = Join-Path $env:ProgramData 'S7Rd\backup.json'     # v3/v4 location
$Stamp         = Get-Date -Format 'yyyyMMdd-HHmmss'
$Action        = if ($Uninstall) { 'uninstall' } elseif ($Verify) { 'verify' } else { 'install' }
$LogFile       = Join-Path $LogDir "S7Rd-$Action-$Stamp.log"

$ThemeDestRoot = Join-Path $env:SystemRoot 'Resources\Themes\S7Rd'
$WallDest      = Join-Path $ThemeDestRoot 'Wallpapers'
$IconDest      = Join-Path $ThemeDestRoot 'Icons'
$SoundDest     = Join-Path $env:SystemRoot 'Media\S7Rd'
$ThemeFileDest = Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes\S7Rd.theme'

$HeroName      = 'S7Rd-Wallpaper-Hero-4K.jpg'
$LockPattern   = '(^|[-_ .])(lock|login|logon|lockscreen)([-_ .]|$)'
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
$KeySchemes    = 'HKCU:\AppEvents\Schemes'
$BinClsidPath  = 'HKCU:\Software\Classes\CLSID\{645FF040-5081-101B-9F08-00AA002F954E}\DefaultIcon'

$SoundMap = @(
    @{ App = '.Default'; Event = 'Notification.Default'; Wav = 'S7Rd-Notify.wav'   },
    @{ App = '.Default'; Event = 'SystemAsterisk';       Wav = 'S7Rd-Notify.wav'   },
    @{ App = '.Default'; Event = 'WindowsLogon';         Wav = 'S7Rd-Startup.wav'  },
    @{ App = '.Default'; Event = 'SystemExit';           Wav = 'S7Rd-Shutdown.wav' },
    @{ App = 'Explorer'; Event = 'EmptyRecycleBin';      Wav = 'S7Rd-Notify.wav'   }
)

# Values that are snapshotted BEFORE the theme is applied
$SnapshotList = @(
    @($KeyDesktop,  'Wallpaper'), @($KeyDesktop, 'WallpaperStyle'), @($KeyDesktop, 'TileWallpaper'),
    @($KeyPers,     'AppsUseLightTheme'), @($KeyPers, 'SystemUsesLightTheme'), @($KeyPers, 'ColorPrevalence'),
    @($KeyDwm,      'ColorizationColor'), @($KeyDwm, 'AccentColor'), @($KeyDwm, 'ColorPrevalence'),
    @($KeyAccent,   'AccentColorMenu'), @($KeyAccent, 'StartColorMenu'), @($KeyAccent, 'AccentPalette'),
    @($KeyThemes,   'CurrentTheme'),
    @($KeySlide,    'Interval'), @($KeySlide, 'Shuffle'),
    @($KeyWallType, 'BackgroundType'),
    @($KeyCsp,      'LockScreenImagePath'), @($KeyCsp, 'LockScreenImageUrl'), @($KeyCsp, 'LockScreenImageStatus')
)

# Every registry value this script may ever write or restore. Anything else found in
# backup.json is ignored, so a modified backup cannot be used to write other keys.
$script:Allowed = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($s in $SnapshotList) { [void]$script:Allowed.Add("$($s[0])|$($s[1])") }
foreach ($m in $SoundMap) {
    foreach ($sub in @('.Current', $SchemeKey)) { [void]$script:Allowed.Add("$KeySchemes\Apps\$($m.App)\$($m.Event)\$sub|(Default)") }
}
foreach ($n in @("$KeySchemes\Names\$SchemeKey|(Default)", "$KeySchemes|(Default)",
                 "$BinClsidPath|(Default)", "$BinClsidPath|empty", "$BinClsidPath|full")) { [void]$script:Allowed.Add($n) }
$AllowedKinds = @('String', 'ExpandString', 'DWord', 'QWord', 'Binary', 'MultiString')

$script:Results        = New-Object System.Collections.Generic.List[object]
$script:Checks         = New-Object System.Collections.Generic.List[object]
$script:BackupEntries  = New-Object System.Collections.Generic.List[object]
$script:BackupIndex    = @{}
$script:SavedOptions   = $null
$script:ManifestListed = $null
$script:StepNo         = 0
$script:StepTotal      = 10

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
    # Persist what has been recorded so far: if the window is closed during this
    # step, every earlier change can still be rolled back.
    if ($script:StepNo -gt 0 -and $Action -eq 'install') { Export-Backup }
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

function Get-MySessionId { return (Get-Process -Id $PID).SessionId }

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
    # WM_SETTINGCHANGE broadcast so Explorer/apps re-read theme colors and taskbar settings
    foreach ($area in 'ImmersiveColorSet', 'TraySettings') {
        [void][S7Rd.Native]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, $area, 2, 5000, [ref]$res)
    }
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

# Restarts Explorer for the CURRENT session only. Never launches explorer.exe from an
# elevated process (that would give an elevated shell); Windows restarts it itself.
function Restart-SessionExplorer {
    $sid = Get-MySessionId
    Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid } |
        Stop-Process -Force -ErrorAction SilentlyContinue
    for ($i = 0; $i -lt 30; $i++) {
        Start-Sleep -Milliseconds 500
        if (Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid }) { return $true }
    }
    if (Test-IsAdmin) {
        Write-S7 'Explorer did not restart on its own. Press Ctrl+Shift+Esc > Run new task > explorer.exe (leave "administrative privileges" unticked).' 'WARN'
        return $false
    }
    Start-Process explorer.exe
    return $true
}

function ConvertTo-DWord {
    param([uint32]$Value)
    return [BitConverter]::ToInt32([BitConverter]::GetBytes($Value), 0)
}

function Get-MixedColor {
    param([int[]]$Rgb, [int[]]$Target, [double]$Amount)
    return @(0, 1, 2 | ForEach-Object { [int][Math]::Round($Rgb[$_] + ($Target[$_] - $Rgb[$_]) * $Amount) })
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

# Opens a key through .NET so the unnamed (Default) value can really be deleted.
function Open-NetKey {
    param([string]$Path, [bool]$Writable = $false)
    if ($Path -notmatch '^(HKCU|HKLM):\\(.+)$') { return $null }
    $hive = if ($Matches[1] -eq 'HKCU') { [Microsoft.Win32.Registry]::CurrentUser } else { [Microsoft.Win32.Registry]::LocalMachine }
    return $hive.OpenSubKey($Matches[2], $Writable)
}

function Remove-RegValueReal {
    param([string]$Path, [string]$Name)
    $k = Open-NetKey $Path $true
    if (-not $k) { return }
    try { $k.DeleteValue($(if ($Name -eq '(Default)') { '' } else { $Name }), $false) } finally { $k.Close() }
}

# Removes a key we created, but only while it is empty (never touches real data).
function Remove-KeyIfEmpty {
    param([string]$Path)
    $k = Open-NetKey $Path $false
    if (-not $k) { return }
    $empty = ($k.ValueCount -eq 0) -and ($k.SubKeyCount -eq 0)
    $k.Close()
    if ($empty) { Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue }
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
    param([string]$Source, [string]$Destination)
    if ($script:DryRun) { Write-S7 "DRY-RUN copy $Source -> $Destination"; return }
    Copy-Item -LiteralPath $Source -Destination $Destination -Force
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

# $true when there is no manifest, or the file is listed in it (or -AllowUnlisted).
function Test-Listed {
    param($File)
    if ($AllowUnlisted -or $null -eq $script:ManifestListed) { return $true }
    if ($script:ManifestListed.ContainsKey($File.FullName.ToLowerInvariant())) { return $true }
    Write-S7 "Skipped (not in SHA256SUMS.txt): $($File.Name). Re-run -GenerateManifest or use -AllowUnlisted." 'WARN'
    return $false
}

# Returns $true if the image can be decoded. Warns when it is smaller than real 4K.
function Test-ImageSize {
    param([string]$Path, [int]$MinWidth = 3840, [int]$MinHeight = 2160)
    try {
        Add-Type -AssemblyName System.Drawing
        $img = [System.Drawing.Image]::FromFile($Path)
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
        } finally { $img.Dispose() }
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
        if ((Test-Listed $f) -and (Test-ImageSize $f.FullName)) { $valid += $f }
    }
    $lock = $valid | Where-Object { $_.BaseName -match $LockPattern } | Select-Object -First 1
    $walls = @($valid | Where-Object { -not $lock -or $_.FullName -ne $lock.FullName })
    $hero = $walls | Where-Object { $_.Name -eq $HeroName } | Select-Object -First 1
    if (-not $hero) { $hero = $walls | Where-Object { $_.Name -like '*Hero*' } | Select-Object -First 1 }
    if (-not $hero -and $walls.Count -gt 0) { $hero = $walls[0] }
    $set.Lock = $lock
    $set.Hero = $hero
    $set.Walls = $walls
    return $set
}

# A theme file is only re-applied when it is a .theme inside Windows' own theme folders.
function Test-SafeThemePath {
    param([string]$Path)
    if (-not $Path) { return $false }
    try { $full = [IO.Path]::GetFullPath($Path) } catch { return $false }
    if ([IO.Path]::GetExtension($full) -ne '.theme') { return $false }
    $roots = @(
        ([IO.Path]::GetFullPath((Join-Path $env:SystemRoot 'Resources')).TrimEnd('\') + '\'),
        ([IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes')).TrimEnd('\') + '\')
    )
    $inRoot = $false
    foreach ($r in $roots) { if ($full.StartsWith($r, [StringComparison]::OrdinalIgnoreCase)) { $inRoot = $true } }
    return $inRoot -and (Test-Path -LiteralPath $full -PathType Leaf)
}

# ---------------------------------------------------------------
# Helpers: registry with automatic backup
# ---------------------------------------------------------------
function Test-BackupEntry {
    param($Entry)
    if (-not $Entry -or -not $Entry.Path -or -not $Entry.Name) { return $false }
    if (-not $script:Allowed.Contains("$($Entry.Path)|$($Entry.Name)")) { return $false }
    if ($Entry.Existed -and ($AllowedKinds -notcontains [string]$Entry.Kind)) { return $false }
    return $true
}

function Import-Backup {
    $file = $BackupFile
    if (-not (Test-Path -LiteralPath $file)) {
        if (-not (Test-Path -LiteralPath $LegacyBackup)) { return }
        $file = $LegacyBackup
        Write-S7 "Using backup from an older version: $LegacyBackup" 'INFO'
    }
    $data = Get-Content -Raw -LiteralPath $file | ConvertFrom-Json
    $ignored = 0
    foreach ($e in @($data.Entries)) {
        if (-not (Test-BackupEntry $e)) { $ignored++; continue }
        $id = "$($e.Path)|$($e.Name)"
        if ($script:BackupIndex.ContainsKey($id)) { continue }
        $script:BackupEntries.Add($e)
        $script:BackupIndex[$id] = $true
    }
    if ($ignored -gt 0) { Write-S7 "Ignored $ignored unexpected backup entr$(if ($ignored -eq 1) { 'y' } else { 'ies' }) (not written by this installer)." 'WARN' }
    if ($data.PSObject.Properties['Options']) { $script:SavedOptions = $data.Options }
}

function Export-Backup {
    if ($script:DryRun -or $script:BackupEntries.Count -eq 0) { return }
    New-Item -ItemType Directory -Force -Path $AppRoot | Out-Null
    [object[]]$entries = $script:BackupEntries.ToArray()
    $obj = New-Object psobject
    $obj | Add-Member -NotePropertyName Version -NotePropertyValue 5
    $obj | Add-Member -NotePropertyName Updated -NotePropertyValue ((Get-Date).ToString('s'))
    $obj | Add-Member -NotePropertyName User    -NotePropertyValue ([Security.Principal.WindowsIdentity]::GetCurrent().User.Value)
    if ($script:SavedOptions) { $obj | Add-Member -NotePropertyName Options -NotePropertyValue $script:SavedOptions }
    $obj | Add-Member -NotePropertyName Entries -NotePropertyValue $entries
    $json = ConvertTo-Json -InputObject $obj -Depth 6
    $tmp = "$BackupFile.tmp"
    Set-Content -LiteralPath $tmp -Value $json -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $BackupFile -Force     # atomic-ish replace
}

function Save-RegSnapshot {
    param([string]$Path, [string]$Name)
    $id = "$Path|$Name"
    if ($script:BackupIndex.ContainsKey($id)) { return }   # keep the FIRST original only

    $keyExisted = $false; $existed = $false; $value = $null; $kind = $null
    if (Test-Path -LiteralPath $Path) {
        $keyExisted = $true
        $key = Get-Item -LiteralPath $Path
        $n = if ($Name -eq '(Default)') { '' } else { $Name }
        if ($key.GetValueNames() -contains $n) {
            $existed = $true
            $value = $key.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            $kind  = $key.GetValueKind($n).ToString()
        }
    }
    $script:BackupEntries.Add([pscustomobject]@{
        Path = $Path; Name = $Name; KeyExisted = $keyExisted; Existed = $existed; Kind = $kind; Value = $value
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
    if (-not $script:Allowed.Contains("$Path|$Name")) { throw "Internal error: $Path [$Name] is not on the allow-list." }
    if ($script:DryRun) { Write-S7 "DRY-RUN reg $Path [$Name] = $Value"; return }
    Save-RegSnapshot -Path $Path -Name $Name      # snapshot BEFORE the key is created/changed
    if (-not (Test-Path -LiteralPath $Path)) { New-Item -Path $Path -Force | Out-Null }
    if ($Name -eq '(Default)') {
        Set-ItemProperty -LiteralPath $Path -Name '(Default)' -Value $Value
    } else {
        New-ItemProperty -LiteralPath $Path -Name $Name -PropertyType $Type -Value $Value -Force | Out-Null
    }
}

function Restore-BackupEntry {
    param($Entry)
    if (-not $Entry.Existed) {
        Remove-RegValueReal -Path $Entry.Path -Name $Entry.Name
        # v4 backups have no KeyExisted field: then never remove keys (safe default)
        if ($Entry.PSObject.Properties['KeyExisted'] -and -not $Entry.KeyExisted) { Remove-KeyIfEmpty $Entry.Path }
        return
    }
    $val = $Entry.Value
    switch ($Entry.Kind) {
        'Binary'      { $val = [byte[]]@($val) }
        'DWord'       { $val = [int]$val }
        'QWord'       { $val = [long]$val }
        'MultiString' { $val = [string[]]@($val) }
    }
    if (-not (Test-Path -LiteralPath $Entry.Path)) { New-Item -Path $Entry.Path -Force | Out-Null }
    if ($Entry.Name -eq '(Default)') {
        Set-ItemProperty -LiteralPath $Entry.Path -Name '(Default)' -Value $val
    } else {
        New-ItemProperty -LiteralPath $Entry.Path -Name $Entry.Name -PropertyType $Entry.Kind -Value $val -Force | Out-Null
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
    if (-not $SkipWallpaper -and $WallSet.Hero) {
        $L.Add('[Control Panel\Desktop]')
        $L.Add('Wallpaper=' + (Join-Path $WallDest $WallSet.Hero.Name))
        $L.Add('TileWallpaper=0')
        $L.Add('WallpaperStyle=10')
        $L.Add('Pattern=')
        $L.Add('')
    }
    $L.Add('[VisualStyles]')
    $L.Add('Path=%SystemRoot%\resources\Themes\Aero\Aero.msstyles')
    $L.Add('ColorStyle=NormalColor')
    $L.Add('Size=NormalSize')
    if (-not $SkipAccent) {
        $L.Add('AutoColorization=0')
        $L.Add('ColorizationColor=0XC4' + $AccentHex)
    }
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
    $sid = Get-MySessionId
    Get-Process SystemSettings -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid } |
        Stop-Process -Force -ErrorAction SilentlyContinue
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
            try { $full = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot $rel)) } catch { $full = '' }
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
    $script:ManifestListed = $listed
    Write-S7 "Integrity verified ($checked file(s))." 'OK'
}

# ---------------------------------------------------------------
# Optional: generate manifest, then exit (no admin needed)
# ---------------------------------------------------------------
if ($GenerateManifest) {
    $out = Join-Path $PSScriptRoot 'SHA256SUMS.txt'
    $files = @()
    foreach ($d in 'Wallpapers', 'Sounds', 'Icons') {
        $p = Join-Path $PSScriptRoot $d
        if (Test-Path $p) { $files += Get-ChildItem -Path $p -Recurse -File | Where-Object { $_.Name -ne '.gitkeep' } }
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
    Import-Backup
    # Check what was actually installed, unless the caller overrides it on the command line
    $o = $script:SavedOptions
    if ($o) {
        if (-not $script:BoundOuter.ContainsKey('Mode') -and $o.Mode) { $script:Mode = [string]$o.Mode }
        if (-not $script:BoundOuter.ContainsKey('AccentColor') -and $o.AccentColor) { $script:AccentColor = [string]$o.AccentColor }
        foreach ($sw in 'SkipWallpaper', 'SkipAccent', 'SkipLockScreen', 'SkipSounds', 'SkipIcons', 'SkipThemeFile') {
            if (-not $script:BoundOuter.ContainsKey($sw) -and $o.PSObject.Properties[$sw]) { Set-Variable -Scope Script -Name $sw -Value ([bool]$o.$sw) }
        }
        Write-S7 "Checking against the options you installed with ($($o.Installed))." 'INFO'
    }

    $wallCount = @(Get-ImageFiles $WallDest).Count
    if (-not $SkipWallpaper) { Add-Check 'Wallpapers installed' ($wallCount -gt 0) "$wallCount image(s) in $WallDest" }
    if (-not $SkipThemeFile) {
        Add-Check 'Theme file present' (Test-Path -LiteralPath $ThemeFileDest) $ThemeFileDest
        $cur = Get-RegVal $KeyThemes 'CurrentTheme'
        $curFull = if ($cur) { [Environment]::ExpandEnvironmentVariables([string]$cur) } else { '' }
        Add-Check 'S7R-d is the active theme' ($curFull -ieq $ThemeFileDest) "$curFull"
    }
    if ($script:Mode -ne 'Keep') {
        $want = if ($script:Mode -eq 'Light') { 1 } else { 0 }
        $a = Get-RegVal $KeyPers 'AppsUseLightTheme'
        $s = Get-RegVal $KeyPers 'SystemUsesLightTheme'
        Add-Check "Color mode = $($script:Mode)" (($a -eq $want) -and ($s -eq $want)) "apps=$a system=$s"
    }
    if (-not $SkipAccent) {
        $acc = Get-AccentValues $script:AccentColor
        $got = Get-RegVal $KeyDwm 'AccentColor'
        $ok = ($null -ne $got) -and ((ConvertTo-DWord $acc.Abgr) -eq [int]$got)
        Add-Check "Accent = #$($acc.Hex)" $ok "AccentColor=$got"
    }
    if (-not $SkipLockScreen) {
        $lp = Get-RegVal $KeyCsp 'LockScreenImagePath'
        Add-Check 'Lock screen registered' ([bool]($lp -and (Test-Path -LiteralPath $lp))) "$lp"
    }
    if (-not $SkipSounds) {
        Add-Check 'Sound scheme registered' (Test-Path -LiteralPath "$KeySchemes\Names\$SchemeKey") $SchemeName
    }
    if (-not $SkipIcons) {
        $ico = [string](Get-RegVal $BinClsidPath 'empty')
        $icoFile = $ico -replace ',-?\d+$', ''
        Add-Check 'Recycle Bin icon' ([bool]($icoFile -and (Test-Path -LiteralPath $icoFile))) "$ico"
    }
    Add-Check 'Backup available for uninstall' (Test-Path -LiteralPath $BackupFile) $BackupFile

    ($script:Checks | Format-Table -AutoSize | Out-String).TrimEnd() | Write-Host
    $failed = @($script:Checks | Where-Object { $_.Result -eq 'FAIL' }).Count
    Write-Host ''
    if ($failed -eq 0) { Write-S7 'All checks passed.' 'OK'; return 0 }
    Write-S7 "$failed check(s) failed. Re-run the installer (items you skipped on purpose can be ignored)." 'WARN'
    return 2
}

$script:BoundOuter = @{} + $PSBoundParameters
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
    # Always relaunch the real console host (works from ISE / VS Code too)
    $exe = if ($PSVersionTable.PSEdition -eq 'Core') { Join-Path $PSHOME 'pwsh.exe' } else { Join-Path $PSHOME 'powershell.exe' }
    try {
        $p = Start-Process -FilePath $exe -ArgumentList $fwd -WorkingDirectory $PSScriptRoot -Verb RunAs -PassThru
    } catch {
        Write-S7 'Elevation was cancelled. Nothing was changed.' 'ERR'
        exit 1
    }
    if ($NoPause) { $p.WaitForExit(); exit $p.ExitCode }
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
        if (($origPath -ine $ThemeFileDest) -and (Test-SafeThemePath $origPath)) {
            $null = Invoke-ThemeApply -Path $origPath
            Write-S7 "Original theme re-applied: $origPath" 'OK'
            Add-Result 'Original theme' 'RESTORED' (Split-Path $origPath -Leaf)
        } else {
            Add-Result 'Original theme' 'SKIPPED' 'original file not found or not in a Windows theme folder'
        }
    } else {
        Add-Result 'Original theme' 'SKIPPED' 'not in backup'
    }

    Show-Step 'Restoring registry from backup'
    if ($script:BackupEntries.Count -gt 0) {
        $failed = 0
        foreach ($e in $script:BackupEntries) {
            try {
                if ($script:DryRun) { Write-S7 "DRY-RUN restore $($e.Path) [$($e.Name)]"; continue }
                Restore-BackupEntry $e
            } catch {
                $failed++
                Write-S7 "Could not restore $($e.Path) [$($e.Name)]: $($_.Exception.Message)" 'WARN'
            }
        }
        Write-S7 "Processed $($script:BackupEntries.Count) registry value(s)." 'OK'
        Add-Result 'Registry restore' $(if ($failed) { 'PARTIAL' } else { 'OK' }) "$($script:BackupEntries.Count) values, $failed failed"
    } else {
        Write-S7 'No backup.json found - removing files only.' 'WARN'
        Add-Result 'Registry restore' 'SKIPPED' 'no backup'
    }

    Show-Step 'Removing S7R-d sound scheme keys'
    foreach ($m in $SoundMap) {
        Remove-Safe "$KeySchemes\Apps\$($m.App)\$($m.Event)\$SchemeKey"
    }
    Remove-Safe "$KeySchemes\Names\$SchemeKey"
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
    if (-not $script:DryRun) {
        foreach ($b in @($BackupFile, $LegacyBackup)) {
            if (Test-Path -LiteralPath $b) {
                Move-Item -LiteralPath $b -Destination (Join-Path (Split-Path $b) "backup.restored-$Stamp.json") -Force -ErrorAction SilentlyContinue
            }
        }
    }
    Add-Result 'Backup' 'ARCHIVED'

    Show-Step 'Refreshing shell'
    Update-ShellSettings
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
        $sid = Get-MySessionId
        $ex = Get-CimInstance Win32_Process -Filter "Name='explorer.exe' AND SessionId=$sid" | Select-Object -First 1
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
    $useSlide = (-not $NoSlideshow) -and (-not $SkipWallpaper) -and (-not $SkipThemeFile) -and ($wallSet.Walls.Count -ge 2)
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
    $script:SavedOptions = [pscustomobject]@{
        Installed = (Get-Date).ToString('s'); Version = $Version; Mode = $Mode; AccentColor = $AccentColor
        Slideshow = $useSlide; SlideshowMinutes = $SlideshowMinutes; Shuffle = [bool]$Shuffle
        SkipWallpaper = [bool]$SkipWallpaper; SkipAccent = [bool]$SkipAccent; SkipLockScreen = [bool]$SkipLockScreen
        SkipSounds = [bool]$SkipSounds; SkipIcons = [bool]$SkipIcons; SkipThemeFile = [bool]$SkipThemeFile
    }
    Export-Backup
    if (-not $script:DryRun) { Write-S7 "Backup saved: $BackupFile" 'OK' }
    Add-Result 'Backup' 'OK' "$($script:BackupEntries.Count) values"

    # ---- 3. Wallpaper files ------------------------------------------
    Show-Step 'Copying wallpapers'
    if ($SkipWallpaper) {
        Add-Result 'Wallpaper files' 'SKIPPED'
    } elseif ($wallSet.Walls.Count -gt 0) {
        # Clear images from an earlier install so they never show up in the slideshow
        foreach ($old in @(Get-ImageFiles $WallDest)) { Remove-Safe $old.FullName }
        New-Dir $WallDest
        foreach ($w in $wallSet.Walls) { Copy-Asset $w.FullName $WallDest }
        Write-S7 "$($wallSet.Walls.Count) wallpaper(s) installed to $WallDest" 'OK'
        Add-Result 'Wallpaper files' 'OK' "$($wallSet.Walls.Count) image(s)"
    } else { Add-Result 'Wallpaper files' 'SKIPPED' 'no usable images' }

    # ---- 4. Theme file (generated; applied first so our overrides win) --
    Show-Step 'Theme file'
    $accent = Get-AccentValues $AccentColor
    if (-not $SkipThemeFile -and ($wallSet.Hero -or $SkipWallpaper)) {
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
        Set-RegValue $KeyAccent 'AccentPalette'     $accent.Palette 'Binary'
        Set-RegValue $KeyAccent 'AccentColorMenu'   (ConvertTo-DWord $accent.Abgr) 'DWord'
        Set-RegValue $KeyAccent 'StartColorMenu'    (ConvertTo-DWord $accent.StartAbgr) 'DWord'
        Set-RegValue $KeyPers   'ColorPrevalence'   1 'DWord'
        Write-S7 "Accent color set to #$($accent.Hex)." 'OK'
        Add-Result 'Accent' 'OK' "#$($accent.Hex)"
    } else { Add-Result 'Accent' 'SKIPPED' }

    # ---- 7. Lock screen ----------------------------------------------
    Show-Step 'Lock screen'
    if ($SkipLockScreen -or -not $wallSet.Lock) {
        if (-not $SkipLockScreen) { Write-S7 'No lock screen image found (file name must contain the word Lock, Login or Logon).' 'WARN' }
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
    if (-not $SkipSounds -and (Test-Path -LiteralPath $soundSrc)) {
        $wavs = @(Get-ChildItem -LiteralPath $soundSrc -Filter '*.wav' -File | Where-Object { Test-Listed $_ })
    }
    if ($wavs.Count -gt 0) {
        New-Dir $SoundDest
        foreach ($w in $wavs) { Copy-Asset $w.FullName $SoundDest }
        $wavNames = @($wavs | ForEach-Object { $_.Name })

        Set-RegValue "$KeySchemes\Names\$SchemeKey" '(Default)' $SchemeName 'String'
        $mapped = 0
        foreach ($m in $SoundMap) {
            if ($wavNames -notcontains $m.Wav) {
                Write-S7 "Sound file missing: $($m.Wav) - $($m.Event) left unchanged." 'WARN'
                continue
            }
            $wavDest = Join-Path $SoundDest $m.Wav
            foreach ($sub in @('.Current', $SchemeKey)) {
                Set-RegValue "$KeySchemes\Apps\$($m.App)\$($m.Event)\$sub" '(Default)' $wavDest 'String'
            }
            $mapped++
        }
        Set-RegValue $KeySchemes '(Default)' $SchemeKey 'String'
        Write-S7 "Sound scheme '$SchemeName' applied ($mapped event(s))." 'OK'
        Write-S7 'Note: Windows 11 plays the startup sound only if it is enabled in Settings > Personalization > Themes > Sounds, and usually skips the shutdown sound.' 'INFO'
        Add-Result 'Sounds' 'OK' "$mapped events"
    } else { Add-Result 'Sounds' 'SKIPPED' $(if ($SkipSounds) { '' } else { 'no .wav files' }) }

    # ---- 9. Icons ----------------------------------------------------
    Show-Step 'Icons'
    $icons = @()
    if (-not $SkipIcons -and (Test-Path -LiteralPath $iconSrc)) {
        $icons = @(Get-ChildItem -LiteralPath $iconSrc -Filter '*.ico' -File | Where-Object { Test-Listed $_ })
    }
    if ($icons.Count -gt 0) {
        New-Dir $IconDest
        foreach ($i in $icons) { Copy-Asset $i.FullName $IconDest }
        $iconNames = @($icons | ForEach-Object { $_.Name })
        $fullIco  = Join-Path $IconDest 'S7Rd-RecycleFull.ico'
        $emptyIco = Join-Path $IconDest 'S7Rd-RecycleEmpty.ico'
        if (($iconNames -contains 'S7Rd-RecycleFull.ico') -and ($iconNames -contains 'S7Rd-RecycleEmpty.ico')) {
            Set-RegValue $BinClsidPath '(Default)' "$emptyIco,0" 'String'
            Set-RegValue $BinClsidPath 'empty'     "$emptyIco,0" 'String'
            Set-RegValue $BinClsidPath 'full'      "$fullIco,0"  'String'
            Write-S7 'Recycle Bin icons (empty/full) installed.' 'OK'
            Add-Result 'Recycle Bin icon' 'OK'
        } else {
            Write-S7 'Recycle Bin .ico files not found - skipped.' 'WARN'
            Add-Result 'Recycle Bin icon' 'SKIPPED' 'ico files missing'
        }
        if ($iconNames -contains 'S7Rd-App.ico') {
            Write-S7 "App icon: $(Join-Path $IconDest 'S7Rd-App.ico') (shortcut > Properties > Change Icon)" 'INFO'
        }
        if (-not $script:DryRun) {
            Start-Process 'ie4uinit.exe' -ArgumentList '-show' -WindowStyle Hidden -ErrorAction SilentlyContinue
        }
    } else { Add-Result 'Icons' 'SKIPPED' $(if ($SkipIcons) { '' } else { 'no icon files' }) }

    # ---- 10. Finalize ------------------------------------------------
    Show-Step 'Saving backup and refreshing shell'
    Export-Backup
    Update-ShellSettings
}

# ---------------------------------------------------------------
# Main
# ---------------------------------------------------------------
$exitCode = 0
$transcribing = $false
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

    if ($Uninstall) { $script:StepTotal = 7; Invoke-Uninstall } else { Invoke-Install }

    if (-not $NoExplorerRestart -and -not $script:DryRun) {
        Write-S7 'Restarting Explorer...' 'INFO'
        $null = Restart-SessionExplorer
    }

    Write-Progress -Activity 'S7R-d Theme' -Completed
    Write-Host ''
    Write-S7 'Summary' 'HEAD'
    ($script:Results | Format-Table -AutoSize | Out-String).TrimEnd() | Write-Host
    Write-Host ''
    if (-not $script:DryRun) { Write-S7 "Log: $LogFile" 'INFO' }
    if ($Uninstall) { Write-S7 'S7R-d theme removed. Sign out and in if anything still looks off.' 'OK' }
    elseif ($script:DryRun) { Write-S7 'Dry run complete - nothing was changed.' 'OK' }
    else { Write-S7 'Your PC is now BUILT DIFFERENT. Sign out and in once to fully apply everything. Run with -Verify to check.' 'OK' }
}
catch {
    $exitCode = 1
    Write-Progress -Activity 'S7R-d Theme' -Completed
    Write-S7 "ERROR: $($_.Exception.Message)" 'ERR'
    Write-S7 ("At line {0}{1}" -f $_.InvocationInfo.ScriptLineNumber, $(if ($script:DryRun) { '' } else { " | Log: $LogFile" })) 'ERR'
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

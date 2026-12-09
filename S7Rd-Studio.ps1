#Requires -Version 5.1
<#
.SYNOPSIS
    S7R-d Studio - live Windows 11 look-and-feel editor (v1.0)

.DESCRIPTION
    A Windows 11 style app that changes how Windows looks, in real time:
      - Dark / light mode (Windows and apps separately), transparency
      - Accent color with live preview, presets, hex and RGB sliders
        (writes the full Windows 11 AccentPalette, so Start and taskbar match)
      - Wallpaper gallery with instant apply, fit modes and slideshow
      - Taskbar & Start: alignment, search box, Task View, Widgets, clock seconds,
        "End task", Start layout
      - File Explorer: file extensions, hidden files, classic right-click menu
      - Profiles: built-in presets, save / load / import / export your own looks
      - Detects changes made in Windows Settings and stays in sync (live)
      - Undo (Ctrl+Z) for every change, and "Restore original" for everything

    Safe by design ("does not affect the computer"):
      - Runs WITHOUT administrator rights. Writes only your own per-user settings
        (HKEY_CURRENT_USER). No system files, drivers, services or other users touched.
      - Only an allow-listed set of known settings can ever be written.
      - The very first time it runs it saves a snapshot of every setting it can
        change; "Restore original" puts all of them back.
      - 100% local: no network connections, no telemetry.

    The optional "System" page runs Install-S7RdTheme.ps1 (sounds, Recycle Bin
    icons, lock screen), which is the only part that needs admin rights.

.PARAMETER ApplyProfile     Apply a profile (preset name, saved profile name, or .json path) without opening the window.
.PARAMETER RestoreOriginal  Put back every setting Studio has changed, then exit.
.PARAMETER ListProfiles     List built-in and saved profiles, then exit.
.PARAMETER ExportCurrent    Save the current look to the given .json file, then exit.
.PARAMETER RestartExplorer  With -ApplyProfile / -RestoreOriginal: refresh Explorer if a change needs it.
.PARAMETER SelfTest         Run the built-in tests (changes nothing; also runs on Linux/macOS PowerShell 7).

.EXAMPLE
    .\S7Rd-Studio.ps1
.EXAMPLE
    .\S7Rd-Studio.ps1 -ApplyProfile 'Midnight Ocean'
.EXAMPLE
    .\S7Rd-Studio.ps1 -RestoreOriginal -RestartExplorer
#>
[CmdletBinding()]
param(
    [string]$ApplyProfile,
    [switch]$RestoreOriginal,
    [switch]$ListProfiles,
    [string]$ExportCurrent,
    [switch]$RestartExplorer,
    [switch]$SelfTest
)

$ErrorActionPreference = 'Stop'
$StudioVersion = '1.0'
$IsWin = [Environment]::OSVersion.Platform -eq 'Win32NT'

# ---------------------------------------------------------------
# Paths
# ---------------------------------------------------------------
$PkgRoot      = $PSScriptRoot
$AppRoot      = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'S7Rd' } else { Join-Path ([IO.Path]::GetTempPath()) 'S7Rd-selftest' }
$SnapFile     = Join-Path $AppRoot 'studio-snapshot.json'
$SettingsFile = Join-Path $AppRoot 'studio-settings.json'
$ProfileDir   = Join-Path $AppRoot 'Profiles'
$LocalWall    = Join-Path $AppRoot 'Wallpapers'
$SlideDir     = Join-Path $AppRoot 'Slideshow'
$LogDir       = Join-Path $AppRoot 'Logs'
$StudioLog    = Join-Path $LogDir ('studio-{0}.log' -f (Get-Date -Format 'yyyyMMdd'))
$Installer    = Join-Path $PkgRoot 'Install-S7RdTheme.ps1'
$StudioTheme  = if ($env:LOCALAPPDATA) { Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes\S7Rd-Studio.theme' } else { $null }

$HeroName    = 'S7Rd-Wallpaper-Hero-4K.jpg'
$LockPattern = '(^|[-_ .])(lock|login|logon|lockscreen)([-_ .]|$)'
$ImageExt    = '^\.(png|jpe?g|bmp)$'

# ---------------------------------------------------------------
# Settings catalog (the ONLY registry values Studio can ever write)
# ---------------------------------------------------------------
$R = @{
    Pers     = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'
    Themes   = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Themes'
    Dwm      = 'HKCU\Software\Microsoft\Windows\DWM'
    Accent   = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
    Desktop  = 'HKCU\Control Panel\Desktop'
    WallType = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Wallpapers'
    Adv      = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    DevSet   = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced\TaskbarDeveloperSettings'
    Search   = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Search'
    Classic  = 'HKCU\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}'
}
$KeyPresence = '<key>'     # pseudo value name: "this key exists"

$Tweaks = [ordered]@{
    TaskbarAlign   = @{ Label = 'Taskbar alignment';       Path = $R.Adv;     Name = 'TaskbarAl';                Choices = [ordered]@{ Left = 0; Center = 1 }; Default = 'Center'; Area = 'Tray' }
    SearchMode     = @{ Label = 'Taskbar search';          Path = $R.Search;  Name = 'SearchboxTaskbarMode';     Choices = [ordered]@{ Hidden = 0; Icon = 1; Box = 2; IconLabel = 3 }; Default = 'Box'; Area = 'Tray' }
    TaskView       = @{ Label = 'Task View button';        Path = $R.Adv;     Name = 'ShowTaskViewButton';       On = 1; Off = 0; Default = $true;  Area = 'Tray' }
    Widgets        = @{ Label = 'Widgets button';          Path = $R.Adv;     Name = 'TaskbarDa';                On = 1; Off = 0; Default = $true;  Area = 'Tray' }
    ClockSeconds   = @{ Label = 'Seconds in clock';        Path = $R.Adv;     Name = 'ShowSecondsInSystemClock'; On = 1; Off = 0; Default = $false; Area = 'Tray' }
    EndTask        = @{ Label = 'End task on taskbar';     Path = $R.DevSet;  Name = 'TaskbarEndTask';           On = 1; Off = 0; Default = $false; Area = 'Tray' }
    StartLayout    = @{ Label = 'Start layout';            Path = $R.Adv;     Name = 'Start_Layout';             Choices = [ordered]@{ Default = 0; MorePins = 1; MoreRecommendations = 2 }; Default = 'Default'; Area = 'Tray'; Restart = $true }
    ShowExtensions = @{ Label = 'File name extensions';    Path = $R.Adv;     Name = 'HideFileExt';              On = 0; Off = 1; Default = $false; Area = 'Explorer' }
    ShowHidden     = @{ Label = 'Hidden files';            Path = $R.Adv;     Name = 'Hidden';                   On = 1; Off = 2; Default = $false; Area = 'Explorer' }
    ClassicMenu    = @{ Label = 'Classic right-click menu'; Path = $R.Classic; Name = $KeyPresence;              Default = $false; Area = 'Explorer'; Restart = $true }
}

$ManagedEntries = @(
    @($R.Pers, 'AppsUseLightTheme'), @($R.Pers, 'SystemUsesLightTheme'), @($R.Pers, 'EnableTransparency'), @($R.Pers, 'ColorPrevalence'),
    @($R.Dwm, 'ColorizationColor'), @($R.Dwm, 'ColorizationAfterglow'), @($R.Dwm, 'AccentColor'), @($R.Dwm, 'ColorPrevalence'),
    @($R.Accent, 'AccentPalette'), @($R.Accent, 'AccentColorMenu'), @($R.Accent, 'StartColorMenu'),
    @($R.Desktop, 'AutoColorization'), @($R.Desktop, 'Wallpaper'), @($R.Desktop, 'WallpaperStyle'), @($R.Desktop, 'TileWallpaper'),
    @($R.WallType, 'BackgroundType'), @($R.Themes, 'CurrentTheme')
)
foreach ($t in $Tweaks.Values) { $ManagedEntries += , @($t.Path, $t.Name) }
$ManagedIds = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
foreach ($m in $ManagedEntries) { [void]$ManagedIds.Add("$($m[0])|$($m[1])") }
$AllowedKinds = @('String', 'ExpandString', 'DWord', 'QWord', 'Binary', 'MultiString', 'KeyPresence')

$FitMap = [ordered]@{ Fill = @('10', '0'); Fit = @('6', '0'); Stretch = @('2', '0'); Center = @('0', '0'); Span = @('22', '0'); Tile = @('0', '1') }

$Swatches = [ordered]@{
    '#8A2BE2' = 'S7R-d Violet'; '#6B69D6' = 'Iris'; '#C239B3' = 'Orchid'; '#E3008C' = 'Magenta'
    '#E81123' = 'Crimson'; '#F7630C' = 'Ember'; '#FFB900' = 'Gold'; '#16C60C' = 'Neon Green'
    '#10B981' = 'Emerald'; '#00B7C3' = 'Teal'; '#0A84FF' = 'Ocean'; '#0078D4' = 'Windows Blue'
    '#767676' = 'Steel'; '#4C4A48' = 'Graphite'
}

$Presets = @(
    [ordered]@{ Name = 'S7R-d Built Different'; Description = 'The signature look: dark, violet accent everywhere, hero wallpaper.'
        AppsMode = 'Dark'; SystemMode = 'Dark'; Accent = '#8A2BE2'; AccentOnTaskbar = $true; AccentOnTitleBars = $true; Transparency = $true; Wallpaper = 'hero'; WallpaperStyle = 'Fill' },
    [ordered]@{ Name = 'Midnight Ocean'; Description = 'Deep dark with an ocean-blue accent.'
        AppsMode = 'Dark'; SystemMode = 'Dark'; Accent = '#0A84FF'; AccentOnTaskbar = $false; AccentOnTitleBars = $true; Transparency = $true },
    [ordered]@{ Name = 'Crimson Edge'; Description = 'Aggressive red accent on a dark UI.'
        AppsMode = 'Dark'; SystemMode = 'Dark'; Accent = '#E81123'; AccentOnTaskbar = $true; AccentOnTitleBars = $true; Transparency = $true },
    [ordered]@{ Name = 'Emerald Flow'; Description = 'Calm green accent, neutral taskbar.'
        AppsMode = 'Dark'; SystemMode = 'Dark'; Accent = '#10B981'; AccentOnTaskbar = $false; AccentOnTitleBars = $true; Transparency = $true },
    [ordered]@{ Name = 'Clean Light'; Description = 'Bright and minimal, Windows blue accent.'
        AppsMode = 'Light'; SystemMode = 'Light'; Accent = '#0078D4'; AccentOnTaskbar = $false; AccentOnTitleBars = $false; Transparency = $true },
    [ordered]@{ Name = 'Stealth'; Description = 'Graphite accent, no transparency, zero distractions.'
        AppsMode = 'Dark'; SystemMode = 'Dark'; Accent = '#4C4A48'; AccentOnTaskbar = $false; AccentOnTitleBars = $false; Transparency = $false; Widgets = $false },
    [ordered]@{ Name = 'Productivity'; Description = 'Power-user tweaks: left taskbar, extensions, End task, seconds, classic menu.'
        TaskbarAlign = 'Left'; SearchMode = 'Icon'; ShowExtensions = $true; EndTask = $true; ClockSeconds = $true; ClassicMenu = $true; Widgets = $false },
    [ordered]@{ Name = 'Windows Default'; Description = 'Back to standard Windows 11 behavior (keeps your colors).'
        TaskbarAlign = 'Center'; SearchMode = 'Box'; TaskView = $true; Widgets = $true; ClockSeconds = $false; EndTask = $false; StartLayout = 'Default'; ShowExtensions = $false; ShowHidden = $false; ClassicMenu = $false }
)

# ---------------------------------------------------------------
# Logging
# ---------------------------------------------------------------
$script:UiReady  = $false
$script:LogItems = $null
function Write-Log {
    param([string]$Message, [ValidateSet('INFO', 'OK', 'WARN', 'ERR')][string]$Level = 'INFO')
    $line = '{0:HH:mm:ss}  {1}' -f (Get-Date), $Message
    if ($IsWin -and -not $SelfTest) {
        try {
            if (-not (Test-Path -LiteralPath $LogDir)) { New-Item -ItemType Directory -Force -Path $LogDir | Out-Null }
            Add-Content -LiteralPath $StudioLog -Value "$Level $line"
        } catch { }
    }
    if ($script:UiReady) {
        $mark = @{ INFO = ''; OK = '+ '; WARN = '! '; ERR = 'x ' }[$Level]
        $script:LogItems.Insert(0, "$mark$line")
        while ($script:LogItems.Count -gt 300) { $script:LogItems.RemoveAt(300) }
        $ui.TxtStatus.Text = $Message
    } elseif (-not $SelfTest) {
        $c = @{ INFO = 'Cyan'; OK = 'Green'; WARN = 'Yellow'; ERR = 'Red' }[$Level]
        Write-Host "[S7R-d Studio] $Message" -ForegroundColor $c
    }
}

# ---------------------------------------------------------------
# Color math (pure - covered by -SelfTest)
# ---------------------------------------------------------------
function ConvertFrom-HexColor {
    param([string]$Hex)
    $h = "$Hex".Trim().TrimStart('#')
    if ($h -notmatch '^[0-9A-Fa-f]{6}$') { throw "Not a color: '$Hex' (use #RRGGBB)" }
    return , @([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}

function ConvertTo-HexColor { param([int[]]$Rgb) return ('#{0:X2}{1:X2}{2:X2}' -f $Rgb[0], $Rgb[1], $Rgb[2]) }

function Get-MixedColor {
    param([int[]]$Rgb, [int[]]$Target, [double]$Amount)
    return , @(0, 1, 2 | ForEach-Object { [int][Math]::Round($Rgb[$_] + ($Target[$_] - $Rgb[$_]) * $Amount) })
}

function ConvertTo-DWord { param([uint32]$Value) return [BitConverter]::ToInt32([BitConverter]::GetBytes($Value), 0) }

function ConvertFrom-AbgrDword {
    param([long]$Value)
    $b = [BitConverter]::GetBytes([int](ConvertTo-DWord ([uint32]($Value -band 0xFFFFFFFFL))))
    return ('#{0:X2}{1:X2}{2:X2}' -f $b[0], $b[1], $b[2])
}

function Get-AccentInfo {
    param([string]$Hex)
    $rgb = ConvertFrom-HexColor $Hex
    $white = @(255, 255, 255); $black = @(0, 0, 0)
    # Windows 11 AccentPalette: 8 x RGBA = light3, light2, light1, base, dark1, dark2, dark3, extra
    $shades = @(
        (Get-MixedColor $rgb $white 0.60), (Get-MixedColor $rgb $white 0.40), (Get-MixedColor $rgb $white 0.20),
        $rgb,
        (Get-MixedColor $rgb $black 0.12), (Get-MixedColor $rgb $black 0.35), (Get-MixedColor $rgb $black 0.60),
        @(0xF7, 0x63, 0x0C)
    )
    $palette = New-Object byte[] 32
    for ($i = 0; $i -lt 8; $i++) {
        for ($c = 0; $c -lt 3; $c++) { $palette[$i * 4 + $c] = [byte]$shades[$i][$c] }
        $palette[$i * 4 + 3] = 0
    }
    $d1 = $shades[4]
    [pscustomobject]@{
        Hex               = ConvertTo-HexColor $rgb
        Rgb               = $rgb
        Shades            = @($shades | ForEach-Object { ConvertTo-HexColor $_ })
        Palette           = $palette
        ColorizationDword = ConvertTo-DWord ([Convert]::ToUInt32(('C4{0:X2}{1:X2}{2:X2}' -f $rgb[0], $rgb[1], $rgb[2]), 16))
        AbgrDword         = ConvertTo-DWord ([Convert]::ToUInt32(('FF{0:X2}{1:X2}{2:X2}' -f $rgb[2], $rgb[1], $rgb[0]), 16))
        StartAbgrDword    = ConvertTo-DWord ([Convert]::ToUInt32(('FF{0:X2}{1:X2}{2:X2}' -f $d1[2], $d1[1], $d1[0]), 16))
    }
}

# ---------------------------------------------------------------
# Profiles (pure parts - covered by -SelfTest)
# ---------------------------------------------------------------
$ProfileMeta = @('Name', 'Description', 'Version', 'Created', '_File')
function Get-ProfileSchema {
    $s = [ordered]@{
        AppsMode = @('Dark', 'Light'); SystemMode = @('Dark', 'Light'); Accent = 'hex'
        AccentOnTaskbar = 'bool'; AccentOnTitleBars = 'bool'; Transparency = 'bool'
        Wallpaper = 'string'; WallpaperStyle = @($FitMap.Keys)
    }
    foreach ($k in $Tweaks.Keys) { $s[$k] = if ($Tweaks[$k].Choices) { @($Tweaks[$k].Choices.Keys) } else { 'bool' } }
    return $s
}

function Test-Profile {
    param($P)
    $schema = Get-ProfileSchema
    $problems = @()
    if (-not $P -or -not $P['Name']) { $problems += 'Profile has no Name' }
    foreach ($k in @($P.Keys)) {
        if ($ProfileMeta -contains $k) { continue }
        if (-not $schema.Contains($k)) { $problems += "Unknown setting '$k'"; continue }
        $v = $P[$k]; $rule = $schema[$k]
        if ($rule -is [array]) { if ($rule -notcontains [string]$v) { $problems += "$k must be one of: $($rule -join ', ')" } }
        elseif ($rule -eq 'bool') { if ($v -isnot [bool]) { $problems += "$k must be true or false" } }
        elseif ($rule -eq 'hex') { if ("$v" -notmatch '^#?[0-9A-Fa-f]{6}$') { $problems += "$k must be a color like #8A2BE2" } }
        elseif ($rule -eq 'string') { if ($v -isnot [string] -or -not $v) { $problems += "$k must be text" } }
    }
    return $problems
}

function ConvertTo-ProfileTable {
    param($Object)
    $h = [ordered]@{}
    if ($Object -is [System.Collections.IDictionary]) { foreach ($k in $Object.Keys) { $h[$k] = $Object[$k] } }
    else { foreach ($p in $Object.PSObject.Properties) { $h[$p.Name] = $p.Value } }
    return $h
}

function New-ThemeLines {
    param([string]$DisplayName, [string]$AccentHex, [string]$AppsMode, [string]$SystemMode,
          [string[]]$Images, [string]$ImagesRoot, [int]$Minutes, [bool]$Shuffle, [string]$Fit = 'Fill')
    $a = Get-AccentInfo $AccentHex
    $L = New-Object System.Collections.Generic.List[string]
    $L.Add("; generated by S7R-d Studio v$StudioVersion")
    $L.Add('[Theme]'); $L.Add("DisplayName=$DisplayName"); $L.Add('')
    if ($Images.Count -gt 0) {
        $L.Add('[Control Panel\Desktop]'); $L.Add("Wallpaper=$($Images[0])")
        $L.Add("WallpaperStyle=$($FitMap[$Fit][0])"); $L.Add("TileWallpaper=$($FitMap[$Fit][1])"); $L.Add('Pattern='); $L.Add('')
    }
    $L.Add('[VisualStyles]'); $L.Add('Path=%SystemRoot%\resources\Themes\Aero\Aero.msstyles')
    $L.Add('ColorStyle=NormalColor'); $L.Add('Size=NormalSize'); $L.Add('AutoColorization=0')
    $L.Add('ColorizationColor=0XC4' + $a.Hex.TrimStart('#'))
    $L.Add("SystemMode=$SystemMode"); $L.Add("AppMode=$AppsMode"); $L.Add('')
    if ($Images.Count -ge 2) {
        $L.Add('[Slideshow]'); $L.Add('Interval=' + ($Minutes * 60000)); $L.Add('Shuffle=' + [int]$Shuffle)
        $L.Add("ImagesRootPath=$ImagesRoot")
        for ($i = 0; $i -lt $Images.Count; $i++) { $L.Add("Item${i}Path=$($Images[$i])") }
        $L.Add('')
    }
    $L.Add('[MasterThemeSelector]'); $L.Add('MTSM=RJSPBS')
    return , $L.ToArray()
}

function Test-ManagedId { param([string]$Path, [string]$Name) return $ManagedIds.Contains("$Path|$Name") }

# ---------------------------------------------------------------
# Native helpers (Windows only)
# ---------------------------------------------------------------
function Initialize-Native {
    if ('S7RdStudio.Native' -as [type]) { return }
    Add-Type -TypeDefinition @'
using System;
using System.Diagnostics;
using System.Collections.Concurrent;
using System.Runtime.InteropServices;
namespace S7RdStudio {
    public static class Native {
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern int SystemParametersInfo(int uAction, int uParam, string lpvParam, int fuWinIni);
        [DllImport("user32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
        [DllImport("shell32.dll")]
        public static extern void SHChangeNotify(int wEventId, uint uFlags, IntPtr dwItem1, IntPtr dwItem2);
        [DllImport("dwmapi.dll")]
        public static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int value, int size);
        [StructLayout(LayoutKind.Sequential)]
        public struct MARGINS { public int Left, Right, Top, Bottom; }
        [DllImport("dwmapi.dll")]
        public static extern int DwmExtendFrameIntoClientArea(IntPtr hwnd, ref MARGINS margins);

        public static void Broadcast(string area) {
            UIntPtr r;
            SendMessageTimeout(new IntPtr(0xffff), 0x001A, UIntPtr.Zero, area, 2 /* SMTO_ABORTIFHUNG */, 1500, out r);
        }
        public static void SetWallpaper(string path) { SystemParametersInfo(20, 0, path, 3); }
        public static void RefreshShell() { SHChangeNotify(0x08000000, 0, IntPtr.Zero, IntPtr.Zero); }
        public static int SetDwmInt(IntPtr hwnd, int attr, int value) { return DwmSetWindowAttribute(hwnd, attr, ref value, 4); }
        public static void SetMica(IntPtr hwnd, bool on) {
            MARGINS m = new MARGINS();
            if (on) { m.Left = -1; m.Right = -1; m.Top = -1; m.Bottom = -1; }
            DwmExtendFrameIntoClientArea(hwnd, ref m);
            int v = on ? 2 : 1;   // DWMSBT_MAINWINDOW (Mica) / DWMSBT_NONE
            DwmSetWindowAttribute(hwnd, 38, ref v, 4);
        }
    }

    // Runs a process and collects its output on background threads; the UI drains
    // the queue with a timer, so the window never freezes.
    public class ProcRunner {
        private Process _p;
        public ConcurrentQueue<string> Lines = new ConcurrentQueue<string>();
        public bool Elevated;
        public void Start(string file, string args, bool elevated) {
            Elevated = elevated;
            ProcessStartInfo psi = new ProcessStartInfo(file, args);
            if (elevated) {
                psi.UseShellExecute = true; psi.Verb = "runas"; psi.WindowStyle = ProcessWindowStyle.Hidden;
            } else {
                psi.UseShellExecute = false; psi.CreateNoWindow = true;
                psi.RedirectStandardOutput = true; psi.RedirectStandardError = true;
            }
            _p = new Process(); _p.StartInfo = psi;
            if (!elevated) {
                _p.OutputDataReceived += (s, e) => { if (e.Data != null) Lines.Enqueue(e.Data); };
                _p.ErrorDataReceived  += (s, e) => { if (e.Data != null) Lines.Enqueue("ERR: " + e.Data); };
            }
            _p.Start();
            if (!elevated) { _p.BeginOutputReadLine(); _p.BeginErrorReadLine(); }
        }
        public bool HasExited { get { return _p == null || _p.HasExited; } }
        public int ExitCode { get { try { return (_p != null && _p.HasExited) ? _p.ExitCode : -1; } catch { return -1; } } }
    }
}
'@
}

function Test-IsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    return ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-MySessionId { return (Get-Process -Id $PID).SessionId }

function Get-PSExe {
    if ($PSVersionTable.PSEdition -eq 'Core') { return (Join-Path $PSHOME 'pwsh.exe') }
    return (Join-Path $PSHOME 'powershell.exe')
}

function Test-SafeThemePath {
    param([string]$Path)
    if (-not $Path) { return $false }
    try { $full = [IO.Path]::GetFullPath($Path) } catch { return $false }
    if ([IO.Path]::GetExtension($full) -ne '.theme') { return $false }
    $roots = @((Join-Path $env:SystemRoot 'Resources'), (Join-Path $env:LOCALAPPDATA 'Microsoft\Windows\Themes'))
    foreach ($r in $roots) {
        $rr = [IO.Path]::GetFullPath($r).TrimEnd('\') + '\'
        if ($full.StartsWith($rr, [StringComparison]::OrdinalIgnoreCase)) { return (Test-Path -LiteralPath $full -PathType Leaf) }
    }
    return $false
}

# ---------------------------------------------------------------
# Registry layer (.NET, HKCU only)
# ---------------------------------------------------------------
function Get-SubKeyPath {
    param([string]$Path)
    if ($Path -notmatch '^HKCU\\(.+)$') { throw "Only HKEY_CURRENT_USER paths are allowed: $Path" }
    return $Matches[1]
}

function Read-Entry {
    param([string]$Path, [string]$Name)
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey((Get-SubKeyPath $Path), $false)
    $st = [ordered]@{ Path = $Path; Name = $Name; KeyExists = [bool]$k; Exists = $false; Kind = $null; Value = $null }
    if (-not $k) { if ($Name -eq $KeyPresence) { $st.Kind = 'KeyPresence' }; return [pscustomobject]$st }
    try {
        if ($Name -eq $KeyPresence) { $st.Exists = $true; $st.Kind = 'KeyPresence'; return [pscustomobject]$st }
        $n = if ($Name -eq '(Default)') { '' } else { $Name }
        if ($k.GetValueNames() -contains $n) {
            $st.Exists = $true
            $st.Kind = $k.GetValueKind($n).ToString()
            $v = $k.GetValue($n, $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
            if ($st.Kind -eq 'Binary') { $v = [Convert]::ToBase64String([byte[]]$v) }
            $st.Value = $v
        }
    } finally { $k.Close() }
    return [pscustomobject]$st
}

function Write-Raw {
    param([string]$Path, [string]$Name, [string]$Kind, $Value)
    $sub = Get-SubKeyPath $Path
    $cu = [Microsoft.Win32.Registry]::CurrentUser
    if ($Name -eq $KeyPresence) {
        if ($Value) {
            $k = $cu.CreateSubKey("$sub\InprocServer32")
            try { $k.SetValue('', '', [Microsoft.Win32.RegistryValueKind]::String) } finally { $k.Close() }
        } else { $cu.DeleteSubKeyTree($sub, $false) }
        return
    }
    $n = if ($Name -eq '(Default)') { '' } else { $Name }
    if ($Kind -eq 'DWord') { $v = [int]$Value }
    elseif ($Kind -eq 'QWord') { $v = [long]$Value }
    elseif ($Kind -eq 'Binary') { if ($Value -is [string]) { $v = [Convert]::FromBase64String($Value) } else { $v = [byte[]]$Value } }
    elseif ($Kind -eq 'MultiString') { $v = [string[]]@($Value) }
    else { $v = [string]$Value }
    $k = $cu.CreateSubKey($sub)
    try { $k.SetValue($n, $v, [Microsoft.Win32.RegistryValueKind]$Kind) } finally { $k.Close() }
}

function Remove-RawValue {
    param([string]$Path, [string]$Name)
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey((Get-SubKeyPath $Path), $true)
    if (-not $k) { return }
    try { $k.DeleteValue($(if ($Name -eq '(Default)') { '' } else { $Name }), $false) } finally { $k.Close() }
}

function Remove-KeyIfEmpty {
    param([string]$Path)
    $sub = Get-SubKeyPath $Path
    $k = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey($sub, $false)
    if (-not $k) { return }
    $empty = ($k.ValueCount -eq 0) -and ($k.SubKeyCount -eq 0)
    $k.Close()
    if ($empty) { [Microsoft.Win32.Registry]::CurrentUser.DeleteSubKey($sub, $false) }
}

function Restore-Entry {
    param($Entry)
    if ($Entry.Name -eq $KeyPresence) { Write-Raw $Entry.Path $KeyPresence 'KeyPresence' ([bool]$Entry.Exists); return }
    if ($Entry.Exists) { Write-Raw $Entry.Path $Entry.Name $Entry.Kind $Entry.Value; return }
    Remove-RawValue $Entry.Path $Entry.Name
    if (-not $Entry.KeyExists) { Remove-KeyIfEmpty $Entry.Path }
}

function Get-RegNumber {
    param([string]$Path, [string]$Name, [long]$Default)
    $e = Read-Entry $Path $Name
    if ($e.Exists -and ($e.Kind -eq 'DWord' -or $e.Kind -eq 'QWord')) { return [long]$e.Value }
    if ($e.Exists -and "$($e.Value)" -match '^-?\d+$') { return [long]$e.Value }
    return $Default
}

function Get-RegString {
    param([string]$Path, [string]$Name, [string]$Default = '')
    $e = Read-Entry $Path $Name
    if ($e.Exists) { return [string]$e.Value }
    return $Default
}

# ---------------------------------------------------------------
# Snapshot ("original look") + change sets (undo)
# ---------------------------------------------------------------
$script:Snapshot   = [ordered]@{}
$script:SnapDirty  = $false
$script:SnapInfo   = ''
$script:Undo       = New-Object System.Collections.Generic.List[object]
$script:Change     = $null
$script:Areas      = New-Object 'System.Collections.Generic.HashSet[string]'
$script:NeedsRestart = $false
$script:LastNeedsRestart = $false

function Get-MySid { return [Security.Principal.WindowsIdentity]::GetCurrent().User.Value }

function Test-SnapshotEntry {
    param($E)
    if (-not $E -or -not $E.Path -or -not $E.Name) { return $false }
    if (-not (Test-ManagedId $E.Path $E.Name)) { return $false }
    if ($E.Exists -and ($AllowedKinds -notcontains [string]$E.Kind)) { return $false }
    return $true
}

function Save-Snapshot {
    New-Item -ItemType Directory -Force -Path $AppRoot | Out-Null
    $obj = [ordered]@{ Version = 1; Created = $script:SnapCreated; User = (Get-MySid); Entries = @($script:Snapshot.Values) }
    $tmp = "$SnapFile.tmp"
    Set-Content -LiteralPath $tmp -Value (ConvertTo-Json -InputObject $obj -Depth 5) -Encoding UTF8
    Move-Item -LiteralPath $tmp -Destination $SnapFile -Force
    $script:SnapDirty = $false
}

function Initialize-Snapshot {
    param([switch]$Fresh)
    $script:Snapshot = [ordered]@{}
    $script:SnapCreated = (Get-Date).ToString('s')
    if (-not $Fresh -and (Test-Path -LiteralPath $SnapFile)) {
        try {
            $data = Get-Content -Raw -LiteralPath $SnapFile | ConvertFrom-Json
            if ($data.User -and $data.User -ne (Get-MySid)) { throw 'snapshot belongs to another user' }
            $script:SnapCreated = [string]$data.Created
            foreach ($e in @($data.Entries)) {
                if (Test-SnapshotEntry $e) { $script:Snapshot["$($e.Path)|$($e.Name)"] = $e }
            }
        } catch {
            Write-Log "Snapshot file ignored ($($_.Exception.Message)); a new one was taken." 'WARN'
            $script:Snapshot = [ordered]@{}
        }
    }
    $added = 0
    foreach ($m in $ManagedEntries) {
        $id = "$($m[0])|$($m[1])"
        if (-not $script:Snapshot.Contains($id)) { $script:Snapshot[$id] = Read-Entry $m[0] $m[1]; $added++ }
    }
    if ($added -gt 0) { Save-Snapshot }
    $script:SnapInfo = 'Original look saved'
    try { $script:SnapInfo = 'Original look saved ' + ([datetime]$script:SnapCreated).ToString('d MMM yyyy, HH:mm') } catch { }
}

function Start-Change {
    param([string]$Label)
    $script:Change = [pscustomobject]@{ Label = $Label; Time = Get-Date; Entries = (New-Object System.Collections.Generic.List[object]); Ids = @{} }
    $script:Areas.Clear()
    $script:NeedsRestart = $false
}

# Remembers the current state of a value in the open change (for undo), without writing.
function Add-ChangeRecord {
    param([string]$Path, [string]$Name)
    if (-not (Test-ManagedId $Path $Name)) { throw "Internal: $Path [$Name] is not a managed setting." }
    $id = "$Path|$Name"
    $before = Read-Entry $Path $Name
    if (-not $script:Change.Ids.ContainsKey($id)) {
        $script:Change.Entries.Add($before); $script:Change.Ids[$id] = $true
    }
    if (-not $script:Snapshot.Contains($id)) { $script:Snapshot[$id] = $before; $script:SnapDirty = $true }
    return $before
}

function Write-Pref {
    param([string]$Path, [string]$Name, [string]$Kind, $Value, [string]$Area)
    if (-not $script:Change) { throw 'Internal: Write-Pref called outside a change.' }
    $null = Add-ChangeRecord $Path $Name
    try { Write-Raw $Path $Name $Kind $Value }
    catch {
        $ex = $_.Exception
        while ($ex -and -not ($ex -is [System.UnauthorizedAccessException] -or $ex -is [System.Security.SecurityException])) { $ex = $ex.InnerException }
        if ($ex) { throw "Windows protects '$Name' on this PC, so apps cannot change it. Use Windows Settings for this one." }
        throw
    }
    if ($Area) { [void]$script:Areas.Add($Area) }
}

# Which part of the shell must be told about a change to this value
function Get-EntryArea {
    param($E)
    if ($E.Path -eq $R.Desktop -and $E.Name -eq 'AutoColorization') { return 'Color' }
    if ($E.Path -eq $R.Desktop -or $E.Path -eq $R.WallType) { return 'Wallpaper' }
    if ($E.Path -eq $R.Pers -or $E.Path -eq $R.Dwm -or $E.Path -eq $R.Accent) { return 'Color' }
    foreach ($t in $Tweaks.Values) { if ($t.Path -eq $E.Path -and $t.Name -eq $E.Name) { return $t.Area } }
    return $null
}

function Test-EntryNeedsRestart {
    param($E)
    foreach ($t in $Tweaks.Values) { if ($t.Restart -and $t.Path -eq $E.Path -and $t.Name -eq $E.Name) { return $true } }
    return $false
}

function Test-EntryDiffers {
    param($A, $B)
    return ([bool]$A.Exists -ne [bool]$B.Exists) -or ("$($A.Value)" -ne "$($B.Value)")
}

function Invoke-ShellRefresh {
    param([string[]]$Areas)
    if ($Areas -contains 'Color')     { [S7RdStudio.Native]::Broadcast('ImmersiveColorSet') }
    if ($Areas -contains 'Tray')      { [S7RdStudio.Native]::Broadcast('TraySettings') }
    if ($Areas -contains 'Explorer')  { [S7RdStudio.Native]::RefreshShell() }
    if ($Areas -contains 'Wallpaper') { [S7RdStudio.Native]::SetWallpaper((Get-RegString $R.Desktop 'Wallpaper')) }
}

function Complete-Change {
    $c = $script:Change
    $script:Change = $null
    if (-not $c) { return }
    if ($c.Entries.Count -gt 0) {
        $script:Undo.Add($c)
        while ($script:Undo.Count -gt 50) { $script:Undo.RemoveAt(0) }
    }
    if ($script:SnapDirty) { Save-Snapshot }
    Invoke-ShellRefresh @($script:Areas)
    $script:LastNeedsRestart = $script:NeedsRestart
}

# Runs $Body as ONE undoable change; returns $true when Explorer needs a refresh.
function Invoke-Change {
    param([string]$Label, [scriptblock]$Body)
    Start-Change $Label
    $ok = $false
    try { $null = & $Body; $ok = $true }
    finally {
        Complete-Change
        if ($ok) { Write-Log $Label 'OK' }
    }
    return [bool]$script:LastNeedsRestart
}

function Undo-LastChange {
    if ($script:Undo.Count -eq 0) { return $null }
    $c = $script:Undo[$script:Undo.Count - 1]
    $script:Undo.RemoveAt($script:Undo.Count - 1)
    $restart = $false
    $areas = New-Object 'System.Collections.Generic.HashSet[string]'
    for ($i = $c.Entries.Count - 1; $i -ge 0; $i--) {
        $e = $c.Entries[$i]
        $cur = Read-Entry $e.Path $e.Name
        if (-not (Test-EntryDiffers $cur $e)) { continue }
        Restore-Entry $e
        $a = Get-EntryArea $e; if ($a) { [void]$areas.Add($a) }
        if (Test-EntryNeedsRestart $e) { $restart = $true }
    }
    Invoke-ShellRefresh @($areas)
    Write-Log "Undone: $($c.Label)" 'OK'
    return [pscustomobject]@{ Label = $c.Label; Restart = $restart }
}

function Restore-Original {
    $slideTheme = $null
    $bt = $script:Snapshot["$($R.WallType)|BackgroundType"]
    $ct = $script:Snapshot["$($R.Themes)|CurrentTheme"]
    if ($bt -and $bt.Exists -and [int]$bt.Value -eq 2 -and $ct -and $ct.Exists) {
        $p = [Environment]::ExpandEnvironmentVariables([string]$ct.Value)
        if (Test-SafeThemePath $p) { $slideTheme = $p }
    }
    $restart = Invoke-Change 'Restored your original look' {
        foreach ($e in @($script:Snapshot.Values)) {
            $before = Add-ChangeRecord $e.Path $e.Name
            if (-not (Test-EntryDiffers $before $e)) { continue }     # untouched: leave it (keeps Spotlight etc. running)
            Restore-Entry $e
            $a = Get-EntryArea $e; if ($a) { [void]$script:Areas.Add($a) }
            if (Test-EntryNeedsRestart $e) { $script:NeedsRestart = $true }
        }
    }
    if ($slideTheme) {
        Write-Log 'Your original wallpaper was a slideshow - re-applying its theme.' 'INFO'
        Start-Process -FilePath $slideTheme
    }
    return $restart
}

# ---------------------------------------------------------------
# High-level settings (call inside Invoke-Change)
# ---------------------------------------------------------------
function Set-ColorMode {
    param($Apps, $System)
    if ($Apps)   { Write-Pref $R.Pers 'AppsUseLightTheme'    'DWord' ([int]($Apps -eq 'Light'))   'Color' }
    if ($System) { Write-Pref $R.Pers 'SystemUsesLightTheme' 'DWord' ([int]($System -eq 'Light')) 'Color' }
}

function Set-Accent {
    param([string]$Hex)
    $a = Get-AccentInfo $Hex
    Write-Pref $R.Dwm    'ColorizationColor'     'DWord'  $a.ColorizationDword 'Color'
    Write-Pref $R.Dwm    'ColorizationAfterglow' 'DWord'  $a.ColorizationDword 'Color'
    Write-Pref $R.Dwm    'AccentColor'           'DWord'  $a.AbgrDword 'Color'
    Write-Pref $R.Accent 'AccentPalette'         'Binary' $a.Palette 'Color'
    Write-Pref $R.Accent 'AccentColorMenu'       'DWord'  $a.AbgrDword 'Color'
    Write-Pref $R.Accent 'StartColorMenu'        'DWord'  $a.StartAbgrDword 'Color'
    # Stop Windows from picking the accent from the wallpaper (keep the value's existing type)
    $auto = Read-Entry $R.Desktop 'AutoColorization'
    if ($auto.Exists -and $auto.Kind -eq 'String') { Write-Pref $R.Desktop 'AutoColorization' 'String' '0' 'Color' }
    else { Write-Pref $R.Desktop 'AutoColorization' 'DWord' 0 'Color' }
}

function Set-AccentSurfaces {
    param($Taskbar, $TitleBars)
    if ($null -ne $Taskbar)   { Write-Pref $R.Pers 'ColorPrevalence' 'DWord' ([int][bool]$Taskbar) 'Color' }
    if ($null -ne $TitleBars) { Write-Pref $R.Dwm  'ColorPrevalence' 'DWord' ([int][bool]$TitleBars) 'Color' }
}

function Set-Transparency { param([bool]$On) Write-Pref $R.Pers 'EnableTransparency' 'DWord' ([int]$On) 'Color' }

function Set-WallpaperStyle {
    param([string]$Fit)
    if (-not $FitMap.Contains($Fit)) { throw "Unknown fit '$Fit'" }
    Write-Pref $R.Desktop 'WallpaperStyle' 'String' $FitMap[$Fit][0] 'Wallpaper'
    Write-Pref $R.Desktop 'TileWallpaper'  'String' $FitMap[$Fit][1] 'Wallpaper'
}

function Set-Wallpaper {
    param([string]$File, [string]$Fit)
    if (-not (Test-Path -LiteralPath $File -PathType Leaf)) { throw "Picture not found: $File" }
    # Use a private copy so the wallpaper keeps working if the package folder moves
    New-Item -ItemType Directory -Force -Path $LocalWall | Out-Null
    $full = [IO.Path]::GetFullPath($File)
    $dest = Join-Path $LocalWall ([IO.Path]::GetFileName($full))
    if ($full -ine $dest) { Copy-Item -LiteralPath $full -Destination $dest -Force }
    Write-Pref $R.Desktop  'Wallpaper'      'String' $dest 'Wallpaper'
    Write-Pref $R.WallType 'BackgroundType' 'DWord'  0     'Wallpaper'
    if ($Fit) { Set-WallpaperStyle $Fit }
}

function Get-Tweak {
    param([string]$Key)
    $t = $Tweaks[$Key]
    if ($t.Name -eq $KeyPresence) { return [bool](Read-Entry $t.Path $KeyPresence).Exists }
    $e = Read-Entry $t.Path $t.Name
    if ($t.Choices) {
        if ($e.Exists) { foreach ($c in $t.Choices.Keys) { if ([long]$t.Choices[$c] -eq [long]$e.Value) { return $c } } }
        return $t.Default
    }
    if (-not $e.Exists) { return [bool]$t.Default }
    return ([long]$e.Value -eq [long]$t.On)
}

function Set-Tweak {
    param([string]$Key, $Value)
    $t = $Tweaks[$Key]
    if (-not $t) { throw "Unknown setting '$Key'" }
    if ($t.Name -eq $KeyPresence) { Write-Pref $t.Path $KeyPresence 'KeyPresence' ([bool]$Value) $t.Area }
    elseif ($t.Choices) {
        if (-not $t.Choices.Contains([string]$Value)) { throw "$Key must be one of: $(@($t.Choices.Keys) -join ', ')" }
        Write-Pref $t.Path $t.Name 'DWord' ([int]$t.Choices[[string]$Value]) $t.Area
    } else {
        Write-Pref $t.Path $t.Name 'DWord' ($(if ([bool]$Value) { [int]$t.On } else { [int]$t.Off })) $t.Area
    }
    if ($t.Restart) { $script:NeedsRestart = $true }
}

function Get-FitName {
    $style = Get-RegString $R.Desktop 'WallpaperStyle' '10'
    $tile  = Get-RegString $R.Desktop 'TileWallpaper' '0'
    if ($tile -eq '1') { return 'Tile' }
    foreach ($k in $FitMap.Keys) { if ($k -ne 'Tile' -and $FitMap[$k][0] -eq $style) { return $k } }
    return 'Fill'
}

function Get-State {
    $s = [ordered]@{
        AppsMode          = $(if ((Get-RegNumber $R.Pers 'AppsUseLightTheme' 1) -eq 0) { 'Dark' } else { 'Light' })
        SystemMode        = $(if ((Get-RegNumber $R.Pers 'SystemUsesLightTheme' 1) -eq 0) { 'Dark' } else { 'Light' })
        Accent            = '#0078D4'
        AccentOnTaskbar   = ((Get-RegNumber $R.Pers 'ColorPrevalence' 0) -eq 1)
        AccentOnTitleBars = ((Get-RegNumber $R.Dwm 'ColorPrevalence' 0) -eq 1)
        Transparency      = ((Get-RegNumber $R.Pers 'EnableTransparency' 1) -ne 0)
        Wallpaper         = (Get-RegString $R.Desktop 'Wallpaper')
        WallpaperStyle    = (Get-FitName)
    }
    $acc = Read-Entry $R.Dwm 'AccentColor'
    if ($acc.Exists) { $s.Accent = ConvertFrom-AbgrDword ([long]$acc.Value) }
    foreach ($k in $Tweaks.Keys) { $s[$k] = Get-Tweak $k }
    return $s
}

function Get-StateSignature { param($S) return (@($S.Values) | ForEach-Object { "$_" }) -join '|' }

# ---------------------------------------------------------------
# Wallpapers and profiles on disk
# ---------------------------------------------------------------
function Get-StudioSettings {
    $d = [ordered]@{ LiveApply = $true; ExtraFolders = @(); Mica = $false; SlideMinutes = 30; Shuffle = $false }
    if (Test-Path -LiteralPath $SettingsFile) {
        try {
            $o = Get-Content -Raw -LiteralPath $SettingsFile | ConvertFrom-Json
            foreach ($p in $o.PSObject.Properties) { if ($d.Contains($p.Name)) { $d[$p.Name] = $p.Value } }
        } catch { }
    }
    $d.ExtraFolders = @($d.ExtraFolders | Where-Object { $_ })
    return $d
}

function Save-StudioSettings {
    try {
        New-Item -ItemType Directory -Force -Path $AppRoot | Out-Null
        Set-Content -LiteralPath $SettingsFile -Value (ConvertTo-Json -InputObject $script:Settings -Depth 4) -Encoding UTF8
    } catch { }
}

function Get-GalleryImages {
    $folders = @((Join-Path $PkgRoot 'Wallpapers')) + @($script:Settings.ExtraFolders) + @($LocalWall)
    $seen = @{}
    $list = New-Object System.Collections.Generic.List[object]
    foreach ($f in $folders) {
        if (-not $f -or -not (Test-Path -LiteralPath $f)) { continue }
        foreach ($img in @(Get-ChildItem -LiteralPath $f -File -ErrorAction SilentlyContinue | Where-Object { $_.Extension -match $ImageExt } | Sort-Object Name)) {
            if ($img.BaseName -match $LockPattern) { continue }
            if ($seen.ContainsKey($img.Name.ToLowerInvariant())) { continue }
            $seen[$img.Name.ToLowerInvariant()] = $true
            $list.Add($img)
        }
    }
    return , $list.ToArray()
}

function Find-HeroImage {
    $all = @(Get-GalleryImages)
    $h = $all | Where-Object { $_.Name -eq $HeroName } | Select-Object -First 1
    if (-not $h) { $h = $all | Where-Object { $_.Name -like '*Hero*' } | Select-Object -First 1 }
    if (-not $h) { $h = $all | Select-Object -First 1 }
    if ($h) { return $h.FullName }
    return $null
}

function Resolve-ProfileWallpaper {
    param([string]$Value)
    if (-not $Value) { return $null }
    if ($Value -eq 'hero') { return Find-HeroImage }
    if ([IO.Path]::IsPathRooted($Value) -and (Test-Path -LiteralPath $Value -PathType Leaf)) { return $Value }
    $leaf = Split-Path $Value -Leaf
    $m = @(Get-GalleryImages) | Where-Object { $_.Name -ieq $leaf } | Select-Object -First 1
    if ($m) { return $m.FullName }
    return $null
}

function Get-UserProfiles {
    $out = @()
    if (-not (Test-Path -LiteralPath $ProfileDir)) { return $out }
    foreach ($f in Get-ChildItem -LiteralPath $ProfileDir -Filter '*.json' -File) {
        try {
            $p = ConvertTo-ProfileTable (Get-Content -Raw -LiteralPath $f.FullName | ConvertFrom-Json)
            if (-not (Test-Profile $p)) { $p['_File'] = $f.FullName; $out += $p }
        } catch { }
    }
    return $out
}

function Get-AllProfiles { return @($Presets) + @(Get-UserProfiles) }

function Find-Profile {
    param([string]$NameOrPath)
    if ($NameOrPath -match '\.json$' -and (Test-Path -LiteralPath $NameOrPath)) {
        return ConvertTo-ProfileTable (Get-Content -Raw -LiteralPath $NameOrPath | ConvertFrom-Json)
    }
    $p = Get-AllProfiles | Where-Object { $_['Name'] -ieq $NameOrPath } | Select-Object -First 1
    if (-not $p) { throw "No profile named '$NameOrPath'. Use -ListProfiles to see them." }
    return $p
}

function Get-SafeFileName { param([string]$Name) return (($Name -replace '[\\/:*?"<>|]', '_').Trim() + '.json') }

function Save-UserProfile {
    param([string]$Name, [string]$Path)
    $p = [ordered]@{ Name = $Name; Description = 'Saved ' + (Get-Date).ToString('d MMM yyyy, HH:mm'); Version = 1 }
    $s = Get-State
    foreach ($k in $s.Keys) { $p[$k] = $s[$k] }
    if (-not $p.Wallpaper) { $p.Remove('Wallpaper') }
    if (-not $Path) {
        New-Item -ItemType Directory -Force -Path $ProfileDir | Out-Null
        $Path = Join-Path $ProfileDir (Get-SafeFileName $Name)
    }
    Set-Content -LiteralPath $Path -Value (ConvertTo-Json -InputObject $p -Depth 4) -Encoding UTF8
    return $Path
}

function Invoke-Profile {
    param($P)
    $problems = @(Test-Profile $P)
    if ($problems.Count -gt 0) { throw "Profile '$($P['Name'])' is not valid: $($problems -join '; ')" }
    return (Invoke-Change "Profile applied: $($P['Name'])" {
        if ($P.Contains('AppsMode') -or $P.Contains('SystemMode')) { Set-ColorMode -Apps $P['AppsMode'] -System $P['SystemMode'] }
        if ($P.Contains('Accent')) { Set-Accent $P['Accent'] }
        if ($P.Contains('AccentOnTaskbar') -or $P.Contains('AccentOnTitleBars')) { Set-AccentSurfaces -Taskbar $P['AccentOnTaskbar'] -TitleBars $P['AccentOnTitleBars'] }
        if ($P.Contains('Transparency')) { Set-Transparency ([bool]$P['Transparency']) }
        if ($P.Contains('Wallpaper')) {
            $file = Resolve-ProfileWallpaper $P['Wallpaper']
            if ($file) { Set-Wallpaper $file $P['WallpaperStyle'] }
            else { Write-Log "Wallpaper '$($P['Wallpaper'])' not found - kept the current one." 'WARN' }
        } elseif ($P.Contains('WallpaperStyle')) { Set-WallpaperStyle $P['WallpaperStyle'] }
        foreach ($k in $Tweaks.Keys) { if ($P.Contains($k)) { Set-Tweak $k $P[$k] } }
    })
}

function Start-Slideshow {
    param([int]$Minutes, [bool]$Shuffle)
    $imgs = @(Get-GalleryImages)
    if ($imgs.Count -lt 2) { throw 'A slideshow needs at least 2 pictures in the gallery.' }
    New-Item -ItemType Directory -Force -Path $SlideDir | Out-Null
    Get-ChildItem -LiteralPath $SlideDir -File | Where-Object { $_.Extension -match $ImageExt } | Remove-Item -Force
    $paths = foreach ($i in $imgs) { Copy-Item -LiteralPath $i.FullName -Destination $SlideDir -Force; Join-Path $SlideDir $i.Name }
    $s = Get-State
    $lines = New-ThemeLines -DisplayName 'S7R-d Studio Slideshow' -AccentHex $s.Accent -AppsMode $s.AppsMode -SystemMode $s.SystemMode `
        -Images @($paths) -ImagesRoot $SlideDir -Minutes $Minutes -Shuffle $Shuffle -Fit $s.WallpaperStyle
    $null = Invoke-Change "Slideshow started ($($imgs.Count) pictures, every $Minutes min)" {
        # Record what the theme will change, so Undo returns to a static wallpaper
        foreach ($n in 'Wallpaper', 'WallpaperStyle', 'TileWallpaper') { $null = Add-ChangeRecord $R.Desktop $n }
        $null = Add-ChangeRecord $R.WallType 'BackgroundType'
        $null = Add-ChangeRecord $R.Themes 'CurrentTheme'
        New-Item -ItemType Directory -Force -Path (Split-Path $StudioTheme) | Out-Null
        Set-Content -LiteralPath $StudioTheme -Value $lines -Encoding Unicode
        Start-Process -FilePath $StudioTheme
    }
}

function Stop-SessionExplorer {
    $sid = Get-MySessionId
    Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid } | Stop-Process -Force -ErrorAction SilentlyContinue
}

function Test-SessionExplorer {
    $sid = Get-MySessionId
    return [bool](Get-Process explorer -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid })
}

# ---------------------------------------------------------------
# XAML
# ---------------------------------------------------------------
$Xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="S7R-d Studio" Width="1180" Height="780" MinWidth="640" MinHeight="520"
        WindowStartupLocation="CenterScreen" UseLayoutRounding="True" SnapsToDevicePixels="True"
        Background="{DynamicResource WindowBg}" Foreground="{DynamicResource Fg}"
        FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="14">
  <Window.Resources>
    <SolidColorBrush x:Key="WindowBg" Color="#FF202020"/>
    <SolidColorBrush x:Key="Card" Color="#FF2B2B2B"/>
    <SolidColorBrush x:Key="CardAlt" Color="#FF333333"/>
    <SolidColorBrush x:Key="Stroke" Color="#FF3D3D3D"/>
    <SolidColorBrush x:Key="Fg" Color="#FFFFFFFF"/>
    <SolidColorBrush x:Key="SubFg" Color="#FFABABAB"/>
    <SolidColorBrush x:Key="Hover" Color="#18FFFFFF"/>
    <SolidColorBrush x:Key="Accent" Color="#FF8A2BE2"/>
    <SolidColorBrush x:Key="AccentSoft" Color="#338A2BE2"/>
    <FontFamily x:Key="Icons">Segoe Fluent Icons, Segoe MDL2 Assets</FontFamily>

    <Style x:Key="Sub" TargetType="TextBlock">
      <Setter Property="Foreground" Value="{DynamicResource SubFg}"/>
      <Setter Property="FontSize" Value="12.5"/>
      <Setter Property="TextWrapping" Value="Wrap"/>
    </Style>
    <Style x:Key="PageTitle" TargetType="TextBlock">
      <Setter Property="FontSize" Value="28"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="FontFamily" Value="Segoe UI Variable Display, Segoe UI"/>
      <Setter Property="Margin" Value="0,0,0,2"/>
    </Style>
    <Style x:Key="H2" TargetType="TextBlock">
      <Setter Property="FontSize" Value="16"/>
      <Setter Property="FontWeight" Value="SemiBold"/>
      <Setter Property="Margin" Value="0,0,0,10"/>
    </Style>
    <Style x:Key="Icon" TargetType="TextBlock">
      <Setter Property="FontFamily" Value="{StaticResource Icons}"/>
      <Setter Property="FontSize" Value="16"/>
      <Setter Property="VerticalAlignment" Value="Center"/>
    </Style>
    <Style x:Key="CardBox" TargetType="Border">
      <Setter Property="Background" Value="{DynamicResource Card}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Stroke}"/>
      <Setter Property="BorderThickness" Value="1"/>
      <Setter Property="CornerRadius" Value="8"/>
      <Setter Property="Padding" Value="20,16"/>
      <Setter Property="Margin" Value="0,0,0,12"/>
    </Style>

    <Style x:Key="Btn" TargetType="Button">
      <Setter Property="Foreground" Value="{DynamicResource Fg}"/>
      <Setter Property="Background" Value="{DynamicResource CardAlt}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Stroke}"/>
      <Setter Property="Padding" Value="14,7"/>
      <Setter Property="Margin" Value="0,0,8,8"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="Button">
            <Border x:Name="Bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                    BorderThickness="1" CornerRadius="5" Padding="{TemplateBinding Padding}">
              <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsPressed" Value="True"><Setter TargetName="Bd" Property="Opacity" Value="0.7"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>
    <Style x:Key="AccentBtn" TargetType="Button" BasedOn="{StaticResource Btn}">
      <Setter Property="Background" Value="{DynamicResource Accent}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Accent}"/>
      <Setter Property="Foreground" Value="White"/>
    </Style>

    <Style x:Key="Nav" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{DynamicResource Fg}"/>
      <Setter Property="GroupName" Value="Nav"/>
      <Setter Property="Margin" Value="0,2"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" Background="Transparent" CornerRadius="5" Padding="12,9">
              <Grid>
                <Border x:Name="Pill" Width="3" Height="16" CornerRadius="2" Background="{DynamicResource Accent}"
                        HorizontalAlignment="Left" Margin="-12,0,0,0" Visibility="Hidden"/>
                <ContentPresenter VerticalAlignment="Center"/>
              </Grid>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="Background" Value="{DynamicResource Hover}"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource Hover}"/>
                <Setter TargetName="Pill" Property="Visibility" Value="Visible"/>
              </Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Seg" TargetType="RadioButton">
      <Setter Property="Foreground" Value="{DynamicResource Fg}"/>
      <Setter Property="Margin" Value="0,0,6,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="RadioButton">
            <Border x:Name="Bd" Background="{DynamicResource CardAlt}" BorderBrush="{DynamicResource Stroke}"
                    BorderThickness="1" CornerRadius="5" Padding="14,6">
              <ContentPresenter HorizontalAlignment="Center"/>
            </Border>
            <ControlTemplate.Triggers>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/></Trigger>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Bd" Property="Background" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Bd" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                <Setter Property="Foreground" Value="White"/>
              </Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter TargetName="Bd" Property="Opacity" Value="0.4"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style x:Key="Toggle" TargetType="CheckBox">
      <Setter Property="Foreground" Value="{DynamicResource Fg}"/>
      <Setter Property="Margin" Value="0,6"/>
      <Setter Property="Cursor" Value="Hand"/>
      <Setter Property="HorizontalAlignment" Value="Stretch"/>
      <Setter Property="Template">
        <Setter.Value>
          <ControlTemplate TargetType="CheckBox">
            <Grid Background="Transparent">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
              <ContentPresenter VerticalAlignment="Center" Margin="0,0,16,0"/>
              <Border x:Name="Track" Grid.Column="1" Width="40" Height="20" CornerRadius="10" BorderThickness="1"
                      BorderBrush="{DynamicResource SubFg}" Background="Transparent" VerticalAlignment="Center">
                <Ellipse x:Name="Knob" Width="12" Height="12" Fill="{DynamicResource SubFg}" HorizontalAlignment="Left" Margin="4,0,0,0"/>
              </Border>
            </Grid>
            <ControlTemplate.Triggers>
              <Trigger Property="IsChecked" Value="True">
                <Setter TargetName="Track" Property="Background" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Track" Property="BorderBrush" Value="{DynamicResource Accent}"/>
                <Setter TargetName="Knob" Property="Fill" Value="White"/>
                <Setter TargetName="Knob" Property="HorizontalAlignment" Value="Right"/>
                <Setter TargetName="Knob" Property="Margin" Value="0,0,4,0"/>
              </Trigger>
              <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="Track" Property="Opacity" Value="0.85"/></Trigger>
              <Trigger Property="IsEnabled" Value="False"><Setter Property="Opacity" Value="0.45"/></Trigger>
            </ControlTemplate.Triggers>
          </ControlTemplate>
        </Setter.Value>
      </Setter>
    </Style>

    <Style TargetType="TextBox">
      <Setter Property="Background" Value="{DynamicResource CardAlt}"/>
      <Setter Property="Foreground" Value="{DynamicResource Fg}"/>
      <Setter Property="BorderBrush" Value="{DynamicResource Stroke}"/>
      <Setter Property="CaretBrush" Value="{DynamicResource Fg}"/>
      <Setter Property="Padding" Value="8,5"/>
      <Setter Property="VerticalContentAlignment" Value="Center"/>
    </Style>
  </Window.Resources>

  <Grid>
    <Grid.RowDefinitions>
      <RowDefinition Height="Auto"/>
      <RowDefinition Height="*"/>
      <RowDefinition Height="Auto"/>
    </Grid.RowDefinitions>

    <!-- Explorer refresh banner -->
    <Border x:Name="Banner" Grid.Row="0" Background="{DynamicResource AccentSoft}" Padding="16,8" Visibility="Collapsed">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button x:Name="BtnBannerRestart" Style="{StaticResource AccentBtn}" Margin="8,0,0,0" Content="Refresh Explorer now"
                  ToolTip="Restarts the taskbar and desktop of your session. Open File Explorer windows will close."/>
          <Button x:Name="BtnBannerLater" Style="{StaticResource Btn}" Margin="8,0,0,0" Content="Later"/>
        </StackPanel>
        <TextBlock Style="{StaticResource Icon}" Text="&#xE946;" Margin="0,0,10,0"/>
        <TextBlock VerticalAlignment="Center" TextWrapping="Wrap"
                   Text="Some changes appear after Explorer refreshes (takes about 2 seconds)."/>
      </DockPanel>
    </Border>

    <Grid Grid.Row="1">
      <Grid.ColumnDefinitions>
        <ColumnDefinition x:Name="NavCol" Width="236"/>
        <ColumnDefinition Width="*"/>
      </Grid.ColumnDefinitions>

      <!-- Navigation -->
      <DockPanel Grid.Column="0" Margin="10,12,6,12">
        <StackPanel DockPanel.Dock="Top" Orientation="Horizontal" Margin="10,4,0,18">
          <Border Width="30" Height="30" CornerRadius="7" Background="{DynamicResource Accent}">
            <TextBlock Text="S7" Foreground="White" FontWeight="Bold" FontSize="13" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <StackPanel x:Name="NavHeaderText" Margin="10,0,0,0" VerticalAlignment="Center">
            <TextBlock Text="S7R-d Studio" FontWeight="SemiBold" FontSize="15"/>
            <TextBlock Text="BUILT DIFFERENT" Style="{StaticResource Sub}" FontSize="10.5"/>
          </StackPanel>
        </StackPanel>
        <StackPanel x:Name="NavPanel">
          <RadioButton x:Name="NavHome" Style="{StaticResource Nav}" Tag="PageHome" IsChecked="True" ToolTip="Home (Ctrl+1)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE80F;" Width="30"/><TextBlock Text="Home"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavColors" Style="{StaticResource Nav}" Tag="PageColors" ToolTip="Colors (Ctrl+2)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE790;" Width="30"/><TextBlock Text="Colors"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavWall" Style="{StaticResource Nav}" Tag="PageWall" ToolTip="Wallpaper (Ctrl+3)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE91B;" Width="30"/><TextBlock Text="Wallpaper"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavTaskbar" Style="{StaticResource Nav}" Tag="PageTaskbar" ToolTip="Taskbar and Start (Ctrl+4)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE7C4;" Width="30"/><TextBlock Text="Taskbar &amp; Start"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavExplorer" Style="{StaticResource Nav}" Tag="PageExplorer" ToolTip="File Explorer (Ctrl+5)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8B7;" Width="30"/><TextBlock Text="File Explorer"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavProfiles" Style="{StaticResource Nav}" Tag="PageProfiles" ToolTip="Profiles (Ctrl+6)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xE8F1;" Width="30"/><TextBlock Text="Profiles"/></StackPanel>
          </RadioButton>
          <RadioButton x:Name="NavSystem" Style="{StaticResource Nav}" Tag="PageSystem" ToolTip="System install and safety (Ctrl+7)">
            <StackPanel Orientation="Horizontal"><TextBlock Style="{StaticResource Icon}" Text="&#xEA18;" Width="30"/><TextBlock Text="System &amp; safety"/></StackPanel>
          </RadioButton>
        </StackPanel>
      </DockPanel>

      <!-- Pages -->
      <Grid Grid.Column="1">

        <!-- HOME -->
        <ScrollViewer x:Name="PageHome" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="Your Windows, built different"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18"
                       Text="Live control of your Windows 11 look. Every change applies instantly, only affects your user account, and can be undone."/>
            <WrapPanel>
              <Border Style="{StaticResource CardBox}" Width="230" Margin="0,0,12,12">
                <StackPanel>
                  <TextBlock Style="{StaticResource Sub}" Text="MODE"/>
                  <TextBlock x:Name="TxtStatMode" FontSize="20" FontWeight="SemiBold" Margin="0,6,0,0" Text="-"/>
                  <TextBlock x:Name="TxtStatMode2" Style="{StaticResource Sub}" Text="-"/>
                </StackPanel>
              </Border>
              <Border Style="{StaticResource CardBox}" Width="230" Margin="0,0,12,12">
                <StackPanel>
                  <TextBlock Style="{StaticResource Sub}" Text="ACCENT"/>
                  <StackPanel Orientation="Horizontal" Margin="0,6,0,0">
                    <Border x:Name="StatAccentSwatch" Width="26" Height="26" CornerRadius="13" Background="{DynamicResource Accent}" Margin="0,0,10,0"/>
                    <TextBlock x:Name="TxtStatAccent" FontSize="20" FontWeight="SemiBold" VerticalAlignment="Center" Text="-"/>
                  </StackPanel>
                  <TextBlock x:Name="TxtStatAccent2" Style="{StaticResource Sub}" Text="-"/>
                </StackPanel>
              </Border>
              <Border Style="{StaticResource CardBox}" Width="230" Margin="0,0,12,12">
                <StackPanel>
                  <TextBlock Style="{StaticResource Sub}" Text="WALLPAPER"/>
                  <Border x:Name="StatWallThumb" Height="56" CornerRadius="5" Margin="0,6,0,4" Background="{DynamicResource CardAlt}"/>
                  <TextBlock x:Name="TxtStatWall" Style="{StaticResource Sub}" TextTrimming="CharacterEllipsis" TextWrapping="NoWrap" Text="-"/>
                </StackPanel>
              </Border>
              <Border Style="{StaticResource CardBox}" Width="230" Margin="0,0,12,12">
                <StackPanel>
                  <TextBlock Style="{StaticResource Sub}" Text="SAFETY NET"/>
                  <TextBlock x:Name="TxtStatUndo" FontSize="20" FontWeight="SemiBold" Margin="0,6,0,0" Text="-"/>
                  <TextBlock x:Name="TxtStatSnap" Style="{StaticResource Sub}" Text="-"/>
                </StackPanel>
              </Border>
            </WrapPanel>

            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Quick actions"/>
                <WrapPanel>
                  <Button x:Name="BtnQuickS7" Style="{StaticResource AccentBtn}" Content="Apply the S7R-d look"/>
                  <Button x:Name="BtnQuickUndo" Style="{StaticResource Btn}" Content="Undo last change"/>
                  <Button x:Name="BtnQuickRestore" Style="{StaticResource Btn}" Content="Restore my original look"/>
                  <Button x:Name="BtnQuickExplorer" Style="{StaticResource Btn}" Content="Refresh Explorer"/>
                </WrapPanel>
              </StackPanel>
            </Border>

            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <DockPanel Margin="0,0,0,8">
                  <TextBlock DockPanel.Dock="Right" Style="{StaticResource Sub}" VerticalAlignment="Center"
                             Text="Changes made in Windows Settings show up here automatically."/>
                  <TextBlock Style="{StaticResource H2}" Margin="0" Text="Live activity"/>
                </DockPanel>
                <Border Background="{DynamicResource CardAlt}" CornerRadius="5" Padding="12,8" Height="230">
                  <ScrollViewer VerticalScrollBarVisibility="Auto">
                    <ItemsControl x:Name="LogList" FontFamily="Cascadia Mono, Consolas" FontSize="12.5"/>
                  </ScrollViewer>
                </Border>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- COLORS -->
        <ScrollViewer x:Name="PageColors" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="Colors"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="Mode, accent and transparency. Changes apply to Windows immediately."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Mode"/>
                <DockPanel Margin="0,0,0,6">
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                    <RadioButton x:Name="SegSysDark" Style="{StaticResource Seg}" GroupName="SysMode" Content="Dark"/>
                    <RadioButton x:Name="SegSysLight" Style="{StaticResource Seg}" GroupName="SysMode" Content="Light"/>
                  </StackPanel>
                  <StackPanel><TextBlock Text="Windows mode"/><TextBlock Style="{StaticResource Sub}" Text="Taskbar, Start menu and system surfaces"/></StackPanel>
                </DockPanel>
                <DockPanel Margin="0,6,0,6">
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                    <RadioButton x:Name="SegAppDark" Style="{StaticResource Seg}" GroupName="AppMode" Content="Dark"/>
                    <RadioButton x:Name="SegAppLight" Style="{StaticResource Seg}" GroupName="AppMode" Content="Light"/>
                  </StackPanel>
                  <StackPanel><TextBlock Text="App mode"/><TextBlock Style="{StaticResource Sub}" Text="Settings, File Explorer and apps that follow Windows"/></StackPanel>
                </DockPanel>
                <CheckBox x:Name="ChkTransparency" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Transparency effects"/><TextBlock Style="{StaticResource Sub}" Text="Translucent taskbar, Start and windows"/></StackPanel>
                </CheckBox>
              </StackPanel>
            </Border>

            <Grid x:Name="ColorsGrid">
              <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition x:Name="ColorsCol2" Width="*"/></Grid.ColumnDefinitions>
              <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
              <Border x:Name="AccentCard" Style="{StaticResource CardBox}" Grid.Column="0" Margin="0,0,6,12">
                <StackPanel>
                  <TextBlock Style="{StaticResource H2}" Text="Accent color"/>
                  <WrapPanel x:Name="SwatchPanel" Margin="0,0,0,10"/>
                  <StackPanel Orientation="Horizontal" Margin="0,0,0,12">
                    <Border x:Name="HexSwatch" Width="34" Height="34" CornerRadius="6" Background="{DynamicResource Accent}" Margin="0,0,10,0"/>
                    <TextBox x:Name="TxtHex" Width="110" FontFamily="Cascadia Mono, Consolas" Text="#8A2BE2" MaxLength="7"/>
                    <TextBlock x:Name="TxtHexError" Foreground="#FFFF6B6B" VerticalAlignment="Center" Margin="10,0,0,0" Text=""/>
                  </StackPanel>
                  <Grid Margin="0,0,0,4">
                    <Grid.ColumnDefinitions><ColumnDefinition Width="24"/><ColumnDefinition/><ColumnDefinition Width="40"/></Grid.ColumnDefinitions>
                    <Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions>
                    <TextBlock Text="R" Style="{StaticResource Sub}" VerticalAlignment="Center"/>
                    <Slider x:Name="SldR" Grid.Column="1" Minimum="0" Maximum="255" IsSnapToTickEnabled="True" TickFrequency="1" Margin="0,4"/>
                    <TextBlock x:Name="TxtR" Grid.Column="2" Style="{StaticResource Sub}" HorizontalAlignment="Right" VerticalAlignment="Center" Text="0"/>
                    <TextBlock Grid.Row="1" Text="G" Style="{StaticResource Sub}" VerticalAlignment="Center"/>
                    <Slider x:Name="SldG" Grid.Row="1" Grid.Column="1" Minimum="0" Maximum="255" IsSnapToTickEnabled="True" TickFrequency="1" Margin="0,4"/>
                    <TextBlock x:Name="TxtG" Grid.Row="1" Grid.Column="2" Style="{StaticResource Sub}" HorizontalAlignment="Right" VerticalAlignment="Center" Text="0"/>
                    <TextBlock Grid.Row="2" Text="B" Style="{StaticResource Sub}" VerticalAlignment="Center"/>
                    <Slider x:Name="SldB" Grid.Row="2" Grid.Column="1" Minimum="0" Maximum="255" IsSnapToTickEnabled="True" TickFrequency="1" Margin="0,4"/>
                    <TextBlock x:Name="TxtB" Grid.Row="2" Grid.Column="2" Style="{StaticResource Sub}" HorizontalAlignment="Right" VerticalAlignment="Center" Text="0"/>
                  </Grid>
                  <CheckBox x:Name="ChkLive" Style="{StaticResource Toggle}">
                    <StackPanel><TextBlock Text="Apply accent live"/><TextBlock Style="{StaticResource Sub}" Text="Windows updates while you drag. Turn off to preview first."/></StackPanel>
                  </CheckBox>
                  <Button x:Name="BtnApplyAccent" Style="{StaticResource AccentBtn}" HorizontalAlignment="Left" Margin="0,6,0,10" Content="Apply accent"/>
                  <CheckBox x:Name="ChkAccentTaskbar" Style="{StaticResource Toggle}">
                    <StackPanel><TextBlock Text="Show accent on Start and taskbar"/><TextBlock Style="{StaticResource Sub}" Text="Works when Windows mode is Dark"/></StackPanel>
                  </CheckBox>
                  <CheckBox x:Name="ChkAccentTitle" Style="{StaticResource Toggle}">
                    <StackPanel><TextBlock Text="Show accent on title bars and window borders"/></StackPanel>
                  </CheckBox>
                </StackPanel>
              </Border>
              <Border x:Name="PreviewCard" Style="{StaticResource CardBox}" Grid.Column="1" Margin="6,0,0,12" VerticalAlignment="Top">
                <StackPanel>
                  <TextBlock Style="{StaticResource H2}" Text="Live preview"/>
                  <Border x:Name="PrevDesktop" Height="250" CornerRadius="8" Background="#FF2D1B4E">
                    <Grid>
                      <Border x:Name="PrevWindow" Width="260" Height="146" VerticalAlignment="Top" HorizontalAlignment="Center" Margin="0,24,0,0"
                              CornerRadius="7" BorderThickness="1" BorderBrush="#40FFFFFF" Background="#FF2B2B2B">
                        <Grid>
                          <Grid.RowDefinitions><RowDefinition Height="28"/><RowDefinition/></Grid.RowDefinitions>
                          <Border x:Name="PrevTitle" CornerRadius="7,7,0,0" Background="#FF202020">
                            <DockPanel Margin="10,0">
                              <TextBlock x:Name="PrevTitleCtl" DockPanel.Dock="Right" FontFamily="{StaticResource Icons}" FontSize="9" VerticalAlignment="Center" Text="&#xE921;   &#xE922;   &#xE8BB;"/>
                              <TextBlock x:Name="PrevTitleText" Text="S7R-d" FontSize="11" VerticalAlignment="Center"/>
                            </DockPanel>
                          </Border>
                          <StackPanel Grid.Row="1" Margin="14,10">
                            <TextBlock x:Name="PrevBodyText" Text="Built different." FontSize="14" FontWeight="SemiBold"/>
                            <TextBlock x:Name="PrevBodySub" Text="This is how your colors will look." FontSize="11"/>
                            <StackPanel Orientation="Horizontal" Margin="0,12,0,0">
                              <Border x:Name="PrevButton" CornerRadius="4" Padding="12,4" Background="{DynamicResource Accent}">
                                <TextBlock Text="Accent button" Foreground="White" FontSize="11"/>
                              </Border>
                              <Border x:Name="PrevToggle" Width="32" Height="16" CornerRadius="8" Margin="12,0,0,0" Background="{DynamicResource Accent}">
                                <Ellipse Width="10" Height="10" Fill="White" HorizontalAlignment="Right" Margin="0,0,3,0"/>
                              </Border>
                            </StackPanel>
                          </StackPanel>
                        </Grid>
                      </Border>
                      <Border x:Name="PrevTaskbar" Height="32" VerticalAlignment="Bottom" CornerRadius="0,0,8,8" Background="#E61C1C1C">
                        <StackPanel x:Name="PrevTaskIcons" Orientation="Horizontal" HorizontalAlignment="Center" Margin="10,0">
                          <Border Width="18" Height="18" CornerRadius="4" Margin="4,0" Background="{DynamicResource Accent}"/>
                          <Border Width="18" Height="18" CornerRadius="4" Margin="4,0" Background="#66FFFFFF"/>
                          <Border Width="18" Height="18" CornerRadius="4" Margin="4,0" Background="#66FFFFFF"/>
                          <Border Width="18" Height="18" CornerRadius="4" Margin="4,0" Background="#66FFFFFF"/>
                        </StackPanel>
                      </Border>
                    </Grid>
                  </Border>
                  <TextBlock x:Name="TxtPreviewNote" Style="{StaticResource Sub}" Margin="0,8,0,0" Text=""/>
                </StackPanel>
              </Border>
            </Grid>
          </StackPanel>
        </ScrollViewer>

        <!-- WALLPAPER -->
        <ScrollViewer x:Name="PageWall" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="Wallpaper"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="Click a picture to set it instantly. Pictures come from the package's Wallpapers folder and any folders you add."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <DockPanel Margin="0,0,0,10">
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                    <Button x:Name="BtnAddFolder" Style="{StaticResource Btn}" Margin="8,0,0,0" Content="Add folder..."/>
                    <Button x:Name="BtnPickFile" Style="{StaticResource Btn}" Margin="8,0,0,0" Content="Pick a file..."/>
                    <Button x:Name="BtnRefreshGallery" Style="{StaticResource Btn}" Margin="8,0,0,0" Content="Refresh"/>
                  </StackPanel>
                  <TextBlock Style="{StaticResource H2}" Margin="0" VerticalAlignment="Center" Text="Gallery"/>
                </DockPanel>
                <WrapPanel x:Name="GalleryPanel"/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Fit"/>
                <WrapPanel>
                  <RadioButton x:Name="FitFill" Style="{StaticResource Seg}" GroupName="Fit" Tag="Fill" Content="Fill"/>
                  <RadioButton x:Name="FitFit" Style="{StaticResource Seg}" GroupName="Fit" Tag="Fit" Content="Fit"/>
                  <RadioButton x:Name="FitStretch" Style="{StaticResource Seg}" GroupName="Fit" Tag="Stretch" Content="Stretch"/>
                  <RadioButton x:Name="FitCenter" Style="{StaticResource Seg}" GroupName="Fit" Tag="Center" Content="Center"/>
                  <RadioButton x:Name="FitSpan" Style="{StaticResource Seg}" GroupName="Fit" Tag="Span" Content="Span"/>
                  <RadioButton x:Name="FitTile" Style="{StaticResource Seg}" GroupName="Fit" Tag="Tile" Content="Tile"/>
                </WrapPanel>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Slideshow"/>
                <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,10" Text="Rotates every picture in the gallery. Windows Settings opens briefly while it is applied. Undo returns to a single picture."/>
                <TextBlock Text="Change picture every" Margin="0,0,0,6"/>
                <WrapPanel>
                  <RadioButton x:Name="Int1" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="1" Content="1 min"/>
                  <RadioButton x:Name="Int10" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="10" Content="10 min"/>
                  <RadioButton x:Name="Int30" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="30" Content="30 min"/>
                  <RadioButton x:Name="Int60" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="60" Content="1 hour"/>
                  <RadioButton x:Name="Int360" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="360" Content="6 hours"/>
                  <RadioButton x:Name="Int1440" Style="{StaticResource Seg}" GroupName="SlideInt" Tag="1440" Content="1 day"/>
                </WrapPanel>
                <CheckBox x:Name="ChkShuffle" Style="{StaticResource Toggle}"><TextBlock Text="Shuffle"/></CheckBox>
                <Button x:Name="BtnSlideshow" Style="{StaticResource AccentBtn}" HorizontalAlignment="Left" Margin="0,6,0,0" Content="Start slideshow"/>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- TASKBAR -->
        <ScrollViewer x:Name="PageTaskbar" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="Taskbar &amp; Start"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="Windows 11 taskbar and Start menu options. Most apply instantly."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Taskbar"/>
                <DockPanel Margin="0,0,0,8">
                  <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
                    <RadioButton x:Name="AlignLeft" Style="{StaticResource Seg}" GroupName="Align" Content="Left"/>
                    <RadioButton x:Name="AlignCenter" Style="{StaticResource Seg}" GroupName="Align" Content="Center"/>
                  </StackPanel>
                  <TextBlock VerticalAlignment="Center" Text="Alignment"/>
                </DockPanel>
                <DockPanel Margin="0,0,0,8">
                  <WrapPanel DockPanel.Dock="Right" HorizontalAlignment="Right">
                    <RadioButton x:Name="SearchHidden" Style="{StaticResource Seg}" GroupName="Search" Content="Hidden"/>
                    <RadioButton x:Name="SearchIcon" Style="{StaticResource Seg}" GroupName="Search" Content="Icon"/>
                    <RadioButton x:Name="SearchIconLabel" Style="{StaticResource Seg}" GroupName="Search" Content="Icon + label"/>
                    <RadioButton x:Name="SearchBox" Style="{StaticResource Seg}" GroupName="Search" Content="Search box"/>
                  </WrapPanel>
                  <TextBlock VerticalAlignment="Center" Text="Search"/>
                </DockPanel>
                <CheckBox x:Name="ChkTaskView" Style="{StaticResource Toggle}"><TextBlock Text="Task View button"/></CheckBox>
                <CheckBox x:Name="ChkWidgets" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Widgets button"/><TextBlock Style="{StaticResource Sub}" Text="Some Windows versions protect this setting; Studio will tell you if so."/></StackPanel>
                </CheckBox>
                <CheckBox x:Name="ChkSeconds" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Show seconds in the clock"/><TextBlock Style="{StaticResource Sub}" Text="Windows 11 22H2 and newer"/></StackPanel>
                </CheckBox>
                <CheckBox x:Name="ChkEndTask" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="End task in taskbar right-click menu"/><TextBlock Style="{StaticResource Sub}" Text="Windows 11 23H2 and newer"/></StackPanel>
                </CheckBox>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Start menu layout"/>
                <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,10" Text="Needs an Explorer refresh."/>
                <WrapPanel>
                  <RadioButton x:Name="StartDefault" Style="{StaticResource Seg}" GroupName="StartLay" Content="Default"/>
                  <RadioButton x:Name="StartMorePins" Style="{StaticResource Seg}" GroupName="StartLay" Content="More pins"/>
                  <RadioButton x:Name="StartMoreRec" Style="{StaticResource Seg}" GroupName="StartLay" Content="More recommendations"/>
                </WrapPanel>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- EXPLORER -->
        <ScrollViewer x:Name="PageExplorer" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="File Explorer"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="Everyday Explorer preferences. Press F5 in an open Explorer window if it does not update."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <CheckBox x:Name="ChkExt" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Show file name extensions"/><TextBlock Style="{StaticResource Sub}" Text="See .exe, .jpg, .pdf - helps spot fake files"/></StackPanel>
                </CheckBox>
                <CheckBox x:Name="ChkHidden" Style="{StaticResource Toggle}"><TextBlock Text="Show hidden files and folders"/></CheckBox>
                <CheckBox x:Name="ChkClassic" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Classic right-click menu"/><TextBlock Style="{StaticResource Sub}" Text="The full Windows 10 style menu, without 'Show more options'. Needs an Explorer refresh."/></StackPanel>
                </CheckBox>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- PROFILES -->
        <ScrollViewer x:Name="PageProfiles" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="Profiles"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="A profile is a complete look in one click. Double-click a card to apply it."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <WrapPanel x:Name="ProfilePanel" Margin="0,0,0,8"/>
                <WrapPanel>
                  <Button x:Name="BtnProfileApply" Style="{StaticResource AccentBtn}" Content="Apply selected"/>
                  <Button x:Name="BtnProfileExport" Style="{StaticResource Btn}" Content="Export..."/>
                  <Button x:Name="BtnProfileImport" Style="{StaticResource Btn}" Content="Import..."/>
                  <Button x:Name="BtnProfileDelete" Style="{StaticResource Btn}" Content="Delete"/>
                </WrapPanel>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Save the current look"/>
                <StackPanel Orientation="Horizontal">
                  <TextBox x:Name="TxtProfileName" Width="260" Margin="0,0,8,8" Text="My look"/>
                  <Button x:Name="BtnProfileSave" Style="{StaticResource AccentBtn}" Content="Save profile"/>
                </StackPanel>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>

        <!-- SYSTEM -->
        <ScrollViewer x:Name="PageSystem" VerticalScrollBarVisibility="Auto" Padding="24,16,28,16" Visibility="Collapsed">
          <StackPanel MaxWidth="1100">
            <TextBlock Style="{StaticResource PageTitle}" Text="System &amp; safety"/>
            <TextBlock Style="{StaticResource Sub}" Margin="0,0,0,18" Text="Everything on the other pages works without admin rights. The full installer below is optional."/>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Full theme install (optional, admin)"/>
                <TextBlock x:Name="TxtSysInfo" Style="{StaticResource Sub}" Margin="0,0,0,12"
                           Text="Adds the S7R-d sound scheme, Recycle Bin icons and lock screen by copying files into Windows folders. Uses your current accent and mode. Fully reversible with Uninstall."/>
                <WrapPanel>
                  <Button x:Name="BtnSysInstall" Style="{StaticResource AccentBtn}" Content="Full install..."/>
                  <Button x:Name="BtnSysVerify" Style="{StaticResource Btn}" Content="Verify install"/>
                  <Button x:Name="BtnSysUninstall" Style="{StaticResource Btn}" Content="Uninstall..."/>
                </WrapPanel>
                <TextBox x:Name="SysOut" IsReadOnly="True" Height="220" Margin="0,4,0,0" TextWrapping="Wrap"
                         VerticalScrollBarVisibility="Auto" FontFamily="Cascadia Mono, Consolas" FontSize="12"
                         VerticalContentAlignment="Top" Text="Installer output appears here."/>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Safety net"/>
                <TextBlock x:Name="TxtSafety" Style="{StaticResource Sub}" Margin="0,0,0,12" Text="-"/>
                <WrapPanel>
                  <Button x:Name="BtnRestoreOriginal" Style="{StaticResource Btn}" Content="Restore my original look"/>
                  <Button x:Name="BtnNewBaseline" Style="{StaticResource Btn}" Content="Use the current look as 'original'..."/>
                  <Button x:Name="BtnOpenData" Style="{StaticResource Btn}" Content="Open data folder"/>
                </WrapPanel>
              </StackPanel>
            </Border>
            <Border Style="{StaticResource CardBox}">
              <StackPanel>
                <TextBlock Style="{StaticResource H2}" Text="Studio window"/>
                <CheckBox x:Name="ChkMica" Style="{StaticResource Toggle}">
                  <StackPanel><TextBlock Text="Mica backdrop"/><TextBlock x:Name="TxtMicaNote" Style="{StaticResource Sub}" Text="The frosted Windows 11 material behind this window (Windows 11 22H2+)."/></StackPanel>
                </CheckBox>
              </StackPanel>
            </Border>
          </StackPanel>
        </ScrollViewer>
      </Grid>
    </Grid>

    <!-- Status bar -->
    <Border Grid.Row="2" Background="{DynamicResource Card}" BorderBrush="{DynamicResource Stroke}" BorderThickness="0,1,0,0" Padding="16,6">
      <DockPanel>
        <StackPanel DockPanel.Dock="Right" Orientation="Horizontal">
          <Button x:Name="BtnUndo" Style="{StaticResource Btn}" Margin="8,0,0,0" Padding="12,4" Content="Undo  (Ctrl+Z)"/>
          <TextBlock x:Name="TxtVersion" Style="{StaticResource Sub}" VerticalAlignment="Center" Margin="12,0,0,0" Text="v1.0"/>
        </StackPanel>
        <StackPanel Orientation="Horizontal" DockPanel.Dock="Left" Margin="0,0,14,0" ToolTip="Studio watches your settings and syncs within 1.5 seconds">
          <Ellipse x:Name="LiveDot" Width="8" Height="8" Fill="#FF3FB950" VerticalAlignment="Center"/>
          <TextBlock Text="Live" Style="{StaticResource Sub}" Margin="6,0,0,0" VerticalAlignment="Center"/>
        </StackPanel>
        <TextBlock x:Name="TxtStatus" VerticalAlignment="Center" TextTrimming="CharacterEllipsis" Text="Ready"/>
      </DockPanel>
    </Border>
  </Grid>
</Window>
'@

# Named controls of the window (names inside control templates are private to the template)
function Get-XamlNames {
    $outer = [regex]::Replace($Xaml, '<ControlTemplate[\s\S]*?</ControlTemplate>', '')
    return @([regex]::Matches($outer, 'x:Name="([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
}

# Control -> setting maps (used by the UI and checked by -SelfTest)
$BoolTweakControls   = [ordered]@{ ChkTaskView = 'TaskView'; ChkWidgets = 'Widgets'; ChkSeconds = 'ClockSeconds'; ChkEndTask = 'EndTask'; ChkExt = 'ShowExtensions'; ChkHidden = 'ShowHidden'; ChkClassic = 'ClassicMenu' }
$ChoiceTweakControls = [ordered]@{
    AlignLeft = 'TaskbarAlign|Left'; AlignCenter = 'TaskbarAlign|Center'
    SearchHidden = 'SearchMode|Hidden'; SearchIcon = 'SearchMode|Icon'; SearchIconLabel = 'SearchMode|IconLabel'; SearchBox = 'SearchMode|Box'
    StartDefault = 'StartLayout|Default'; StartMorePins = 'StartLayout|MorePins'; StartMoreRec = 'StartLayout|MoreRecommendations'
}
$FitControls   = @('FitFill', 'FitFit', 'FitStretch', 'FitCenter', 'FitSpan', 'FitTile')
$SlideControls = @('Int1', 'Int10', 'Int30', 'Int60', 'Int360', 'Int1440')
$NavControls   = @('NavHome', 'NavColors', 'NavWall', 'NavTaskbar', 'NavExplorer', 'NavProfiles', 'NavSystem')

# ---------------------------------------------------------------
# Self test (no changes; any OS)
# ---------------------------------------------------------------
function Invoke-SelfTest {
    $results = New-Object System.Collections.Generic.List[object]
    function Check([string]$Name, [scriptblock]$Test) {
        try { $ok = [bool](& $Test); $msg = '' } catch { $ok = $false; $msg = $_.Exception.Message }
        $results.Add([pscustomobject]@{ Test = $Name; Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Note = $msg })
    }
    $blue = Get-AccentInfo '#0078D4'
    Check 'Accent: AccentColor is ABGR'       { $blue.AbgrDword -eq [int]0xFFD47800 }
    Check 'Accent: ColorizationColor is ARGB' { $blue.ColorizationDword -eq [int]0xC40078D4 }
    Check 'Accent: Start color is darker'     { $blue.StartAbgrDword -ne $blue.AbgrDword }
    Check 'Accent: palette is 32 bytes'       { $blue.Palette.Length -eq 32 }
    Check 'Accent: palette base at index 3'   { ($blue.Palette[12] -eq 0x00) -and ($blue.Palette[13] -eq 0x78) -and ($blue.Palette[14] -eq 0xD4) }
    Check 'Accent: shades get lighter/darker' { ($blue.Shades[0] -ne $blue.Hex) -and ($blue.Shades[6] -ne $blue.Hex) }
    Check 'Accent: ABGR round-trip'           { (ConvertFrom-AbgrDword ([long]$blue.AbgrDword)) -eq '#0078D4' }
    Check 'Accent: ABGR round-trip (violet)'  { (ConvertFrom-AbgrDword ([long](Get-AccentInfo '8a2be2').AbgrDword)) -eq '#8A2BE2' }
    Check 'Accent: rejects bad hex'           { try { $null = Get-AccentInfo 'zzz'; $false } catch { $true } }
    Check 'Profiles: all presets valid'       { -not (@($Presets | ForEach-Object { Test-Profile $_ }) | Where-Object { $_ }) }
    Check 'Profiles: bad profile rejected'    { @(Test-Profile ([ordered]@{ Name = 'x'; Accent = 'blue'; AppsMode = 'Pink'; Nope = 1; Widgets = 'yes' })).Count -eq 4 }
    Check 'Profiles: JSON round-trip'         {
        $p = $Presets[0]
        $q = ConvertTo-ProfileTable (ConvertTo-Json -InputObject $p | ConvertFrom-Json)
        (@(Test-Profile $q).Count -eq 0) -and ((ConvertTo-Json $p) -eq (ConvertTo-Json $q))
    }
    Check 'Allow-list: blocks other keys'     { -not (Test-ManagedId 'HKCU\Software\Microsoft\Windows\CurrentVersion\Run' 'Evil') }
    Check 'Allow-list: covers every tweak'    { -not ($Tweaks.Values | Where-Object { -not (Test-ManagedId $_.Path $_.Name) }) }
    Check 'Allow-list: HKCU only'             { -not ($ManagedEntries | Where-Object { $_[0] -notmatch '^HKCU\\' }) }
    Check 'Snapshot entry validation'         {
        (Test-SnapshotEntry ([pscustomobject]@{ Path = $R.Pers; Name = 'AppsUseLightTheme'; Exists = $true; Kind = 'DWord' })) -and
        -not (Test-SnapshotEntry ([pscustomobject]@{ Path = 'HKCU\Software\X'; Name = 'Y'; Exists = $true; Kind = 'DWord' })) -and
        -not (Test-SnapshotEntry ([pscustomobject]@{ Path = $R.Pers; Name = 'AppsUseLightTheme'; Exists = $true; Kind = 'Link' }))
    }
    Check 'Lock-screen name pattern'          { ('S7Rd-Lock' -match $LockPattern) -and ('my_login_bg' -match $LockPattern) -and -not ('Clock' -match $LockPattern) -and -not ('Blocks' -match $LockPattern) }
    Check 'Theme file: slideshow + colors'    {
        $t = New-ThemeLines -DisplayName 'T' -AccentHex '#8A2BE2' -AppsMode 'Dark' -SystemMode 'Light' -Images @('C:\a.jpg', 'C:\b.jpg') -ImagesRoot 'C:\' -Minutes 10 -Shuffle $true
        ($t -contains '[Slideshow]') -and ($t -contains 'Item1Path=C:\b.jpg') -and ($t -contains 'Interval=600000') -and
        ($t -contains 'ColorizationColor=0XC48A2BE2') -and ($t -contains 'SystemMode=Light') -and ($t -contains 'Shuffle=1')
    }
    Check 'Theme file: no slideshow for 1'    { -not ((New-ThemeLines -DisplayName 'T' -AccentHex '#000000' -AppsMode 'Dark' -SystemMode 'Dark' -Images @('C:\a.jpg') -ImagesRoot 'C:\' -Minutes 1 -Shuffle $false) -contains '[Slideshow]') }
    Check 'XAML is well-formed'               { [bool]([xml]$Xaml) }
    $names = @(Get-XamlNames)
    Check 'XAML: names are unique'            { ($names | Sort-Object -Unique).Count -eq $names.Count }
    $src = Get-Content -Raw -LiteralPath $PSCommandPath
    $used = @([regex]::Matches($src, '\$ui\.([A-Za-z0-9]+)') | ForEach-Object { $_.Groups[1].Value }) +
            @($BoolTweakControls.Keys) + @($ChoiceTweakControls.Keys) + $FitControls + $SlideControls + $NavControls
    $missing = @($used | Sort-Object -Unique | Where-Object { $names -notcontains $_ })
    Check "XAML: every control used exists$(if ($missing) { ' (missing: ' + ($missing -join ', ') + ')' })" { $missing.Count -eq 0 }
    Check 'Control maps point at real tweaks' {
        -not (@($BoolTweakControls.Values) + @($ChoiceTweakControls.Values | ForEach-Object { ($_ -split '\|')[0] }) | Where-Object { -not $Tweaks.Contains($_) }) -and
        -not ($ChoiceTweakControls.Values | Where-Object { $p = $_ -split '\|'; -not $Tweaks[$p[0]].Choices.Contains($p[1]) })
    }
    Check 'Swatches are valid colors'         { -not (@($Swatches.Keys) | Where-Object { $_ -notmatch '^#[0-9A-F]{6}$' }) }

    $results | Format-Table -AutoSize | Out-String -Width 200 | Write-Host
    $fail = @($results | Where-Object { $_.Result -eq 'FAIL' }).Count
    Write-Host ("{0} passed, {1} failed" -f ($results.Count - $fail), $fail)
    return $(if ($fail) { 1 } else { 0 })
}

if ($SelfTest) { exit (Invoke-SelfTest) }

# ---------------------------------------------------------------
# Command-line modes (no window)
# ---------------------------------------------------------------
if (-not $IsWin) { Write-Error 'S7R-d Studio runs on Windows 10/11. (Use -SelfTest on other systems.)'; exit 1 }
if ($ExecutionContext.SessionState.LanguageMode -ne 'FullLanguage') {
    Write-Host "PowerShell is in '$($ExecutionContext.SessionState.LanguageMode)' mode (restricted by policy). S7R-d Studio cannot run here." -ForegroundColor Red
    exit 1
}

Initialize-Native
$script:Settings = Get-StudioSettings
Initialize-Snapshot

$cliMode = $ListProfiles -or $ExportCurrent -or $ApplyProfile -or $RestoreOriginal
if ($cliMode) {
    $code = 0
    try {
        $restart = $false
        if ($ListProfiles) {
            foreach ($p in Get-AllProfiles) { Write-Host ("{0,-26} {1}" -f $p['Name'], $p['Description']) }
        }
        if ($ExportCurrent) { $f = Save-UserProfile -Name 'Exported look' -Path $ExportCurrent; Write-Log "Current look saved to $f" 'OK' }
        if ($ApplyProfile) { $restart = (Invoke-Profile (Find-Profile $ApplyProfile)) -or $restart }
        if ($RestoreOriginal) { $restart = (Restore-Original) -or $restart }
        if ($restart) {
            if ($RestartExplorer) {
                Stop-SessionExplorer
                for ($i = 0; $i -lt 20 -and -not (Test-SessionExplorer); $i++) { Start-Sleep -Milliseconds 500 }
                if (-not (Test-SessionExplorer) -and -not (Test-IsAdmin)) { Start-Process explorer.exe }
                Write-Log 'Explorer refreshed.' 'OK'
            } else { Write-Log 'Some changes appear after Explorer refreshes (add -RestartExplorer, or sign out and in).' 'WARN' }
        }
    } catch { Write-Log $_.Exception.Message 'ERR'; $code = 1 }
    exit $code
}

# ---------------------------------------------------------------
# Window
# ---------------------------------------------------------------
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    Start-Process -FilePath (Get-PSExe) -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-STA', '-File', "`"$PSCommandPath`"") -WindowStyle Hidden
    exit 0
}

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml, System.Windows.Forms

try {
    $win = [Windows.Markup.XamlReader]::Parse($Xaml)
} catch {
    [System.Windows.MessageBox]::Show("S7R-d Studio could not build its window:`n$($_.Exception.Message)", 'S7R-d Studio', 'OK', 'Error') | Out-Null
    exit 1
}
$ui = @{}
foreach ($n in Get-XamlNames) { $ui[$n] = $win.FindName($n) }

$script:LogItems = New-Object System.Collections.ObjectModel.ObservableCollection[string]
$ui.LogList.ItemsSource = $script:LogItems
$ui.TxtVersion.Text = "v$StudioVersion"
$script:UiReady = $true
$script:Syncing = $false
$script:State = $null
$script:LastSig = ''
$script:PendingAccent = '#8A2BE2'
$script:AccentDirty = $false
$script:Hwnd = [IntPtr]::Zero
$script:SelectedProfile = $null
$script:ThumbQueue = New-Object System.Collections.Generic.Queue[object]
$script:Runner = $null
$script:ExplorerWait = 0
$script:BrushCache = @{}
$script:OsBuild = [Environment]::OSVersion.Version.Build

$Palettes = @{
    Dark  = @{ WindowBg = '#FF202020'; Card = '#FF2B2B2B'; CardAlt = '#FF333333'; Stroke = '#FF3D3D3D'; Fg = '#FFFFFFFF'; SubFg = '#FFABABAB'; Hover = '#18FFFFFF' }
    Light = @{ WindowBg = '#FFF3F3F3'; Card = '#FFFFFFFF'; CardAlt = '#FFF7F7F7'; Stroke = '#FFE3E3E3'; Fg = '#FF1B1B1B'; SubFg = '#FF5F5F5F'; Hover = '#0C000000' }
}

function New-Brush {
    param([string]$Hex)
    $b = New-Object Windows.Media.SolidColorBrush ([Windows.Media.Color]([Windows.Media.ColorConverter]::ConvertFromString($Hex)))
    $b.Freeze()
    return $b
}

function Get-ImageBrush {
    param([string]$Path, [int]$Width = 480)
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Leaf)) { return $null }
    $key = "$Path|$Width|$((Get-Item -LiteralPath $Path).LastWriteTimeUtc.Ticks)"
    if ($script:BrushCache.ContainsKey($key)) { return $script:BrushCache[$key] }
    try {
        $img = New-Object Windows.Media.Imaging.BitmapImage
        $img.BeginInit()
        $img.UriSource = New-Object Uri ($Path)
        $img.DecodePixelWidth = $Width
        $img.CacheOption = [Windows.Media.Imaging.BitmapCacheOption]::OnLoad     # does not lock the file
        $img.CreateOptions = [Windows.Media.Imaging.BitmapCreateOptions]::IgnoreColorProfile
        $img.EndInit(); $img.Freeze()
        $brush = New-Object Windows.Media.ImageBrush ($img)
        $brush.Stretch = 'UniformToFill'
        $brush.Freeze()
        if ($script:BrushCache.Count -gt 80) { $script:BrushCache.Clear() }
        $script:BrushCache[$key] = $brush
        return $brush
    } catch { return $null }
}

function Set-StudioLook {
    param([bool]$Dark, [string]$AccentHex)
    $pal = if ($Dark) { $Palettes.Dark } else { $Palettes.Light }
    foreach ($k in $pal.Keys) { $win.Resources[$k] = New-Brush $pal[$k] }
    $a = (ConvertFrom-HexColor $AccentHex)
    $win.Resources['Accent'] = New-Brush ('#FF{0:X2}{1:X2}{2:X2}' -f $a[0], $a[1], $a[2])
    $win.Resources['AccentSoft'] = New-Brush ('#40{0:X2}{1:X2}{2:X2}' -f $a[0], $a[1], $a[2])
    if ($script:Settings.Mica -and $script:OsBuild -ge 22621) { $win.Resources['WindowBg'] = New-Brush '#00000000' }
    if ($script:Hwnd -ne [IntPtr]::Zero) {
        try {
            [void][S7RdStudio.Native]::SetDwmInt($script:Hwnd, 20, [int]$Dark)          # dark title bar
            if ($script:OsBuild -ge 22000 -and -not ($script:Settings.Mica -and $script:OsBuild -ge 22621)) {
                $c = ConvertFrom-HexColor ($pal.WindowBg -replace '^#FF', '#')
                [void][S7RdStudio.Native]::SetDwmInt($script:Hwnd, 35, ($c[2] -shl 16) -bor ($c[1] -shl 8) -bor $c[0])   # caption color (COLORREF)
            }
        } catch { }
    }
}

function Set-Mica {
    param([bool]$On)
    if ($script:Hwnd -eq [IntPtr]::Zero) { return }
    $src = [Windows.Interop.HwndSource]::FromHwnd($script:Hwnd)
    if ($On -and $script:OsBuild -ge 22621) {
        $src.CompositionTarget.BackgroundColor = [Windows.Media.Colors]::Transparent
        [S7RdStudio.Native]::SetMica($script:Hwnd, $true)
        [void][S7RdStudio.Native]::SetDwmInt($script:Hwnd, 35, -1)    # DWMWA_COLOR_DEFAULT
    } else {
        [S7RdStudio.Native]::SetMica($script:Hwnd, $false)
    }
}

function Invoke-UiAction {
    param([string]$What, [scriptblock]$Body)
    try { $null = & $Body }
    catch {
        Write-Log "$What - $($_.Exception.Message)" 'ERR'
        try { Sync-UI } catch { }
    }
}

function Show-RestartBanner { param([bool]$Needed) if ($Needed) { $ui.Banner.Visibility = 'Visible' } }

# --- Accent editing -------------------------------------------------
function Update-SwatchRings {
    foreach ($b in $ui.SwatchPanel.Children) {
        if ($b.Tag -eq $script:PendingAccent) { $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Fg') }
        else { $b.BorderBrush = New-Brush '#00000000' }
    }
}

function Set-PendingAccent {
    param([string]$Hex, [string]$Source, [switch]$NoApply)
    $script:PendingAccent = (ConvertTo-HexColor (ConvertFrom-HexColor $Hex))
    $script:AccentDirty = ($Source -ne 'sync') -and $script:State -and ($script:PendingAccent -ne $script:State.Accent)
    $rgb = ConvertFrom-HexColor $script:PendingAccent
    $was = $script:Syncing
    $script:Syncing = $true
    try {
        if ($Source -ne 'hex') { $ui.TxtHex.Text = $script:PendingAccent }
        $ui.TxtHexError.Text = ''
        if ($Source -ne 'slider') { $ui.SldR.Value = $rgb[0]; $ui.SldG.Value = $rgb[1]; $ui.SldB.Value = $rgb[2] }
        $ui.TxtR.Text = $rgb[0]; $ui.TxtG.Text = $rgb[1]; $ui.TxtB.Text = $rgb[2]
        $ui.HexSwatch.Background = New-Brush $script:PendingAccent
        Update-SwatchRings
    } finally { $script:Syncing = $was }
    $dark = if ($script:State) { $script:State.AppsMode -eq 'Dark' } else { $true }
    Set-StudioLook $dark $script:PendingAccent
    Update-Preview
    if (-not $NoApply -and $ui.ChkLive.IsChecked) { $script:AccentTimer.Stop(); $script:AccentTimer.Start() }
}

function Invoke-ApplyAccent {
    if (-not $script:State -or $script:PendingAccent -eq $script:State.Accent) { return }
    $hex = $script:PendingAccent
    Invoke-UiAction 'Accent' {
        $null = Invoke-Change "Accent color $hex" { Set-Accent $hex }
        Sync-UI
    }
}

# --- Preview ---------------------------------------------------------
function Update-Preview {
    if (-not $script:State) { return }
    $appsDark = [bool]$ui.SegAppDark.IsChecked
    $sysDark  = [bool]$ui.SegSysDark.IsChecked
    $info     = Get-AccentInfo $script:PendingAccent
    $alpha    = if ($ui.ChkTransparency.IsChecked) { 'D9' } else { 'FF' }
    $ui.PrevWindow.Background = New-Brush $(if ($appsDark) { '#FF2B2B2B' } else { '#FFFFFFFF' })
    $fg = New-Brush $(if ($appsDark) { '#FFFFFFFF' } else { '#FF1B1B1B' })
    $ui.PrevBodyText.Foreground = $fg
    $ui.PrevBodySub.Foreground = New-Brush $(if ($appsDark) { '#FFABABAB' } else { '#FF5F5F5F' })
    if ($ui.ChkAccentTitle.IsChecked) {
        $ui.PrevTitle.Background = New-Brush ('#FF' + $info.Hex.TrimStart('#'))
        $ui.PrevTitleText.Foreground = New-Brush '#FFFFFFFF'; $ui.PrevTitleCtl.Foreground = New-Brush '#FFFFFFFF'
    } else {
        $ui.PrevTitle.Background = New-Brush $(if ($appsDark) { '#FF202020' } else { '#FFF3F3F3' })
        $ui.PrevTitleText.Foreground = $fg; $ui.PrevTitleCtl.Foreground = $fg
    }
    if ($ui.ChkAccentTaskbar.IsChecked -and $sysDark) { $tb = '#' + $alpha + $info.Shades[5].TrimStart('#') }
    elseif ($sysDark) { $tb = '#' + $alpha + '1C1C1C' } else { $tb = '#' + $alpha + 'F3F3F3' }
    $ui.PrevTaskbar.Background = New-Brush $tb
    $ui.PrevTaskIcons.HorizontalAlignment = $(if ($ui.AlignLeft.IsChecked) { 'Left' } else { 'Center' })
    $iconFill = New-Brush $(if ($sysDark) { '#66FFFFFF' } else { '#55000000' })
    for ($i = 1; $i -lt $ui.PrevTaskIcons.Children.Count; $i++) { $ui.PrevTaskIcons.Children[$i].Background = $iconFill }
    $wb = Get-ImageBrush $script:State.Wallpaper 640
    if ($wb) { $ui.PrevDesktop.Background = $wb }
    else {
        $g = New-Object Windows.Media.LinearGradientBrush
        $g.StartPoint = '0,0'; $g.EndPoint = '1,1'
        $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.Color]([Windows.Media.ColorConverter]::ConvertFromString($info.Shades[6]))), 0.0))
        $g.GradientStops.Add((New-Object Windows.Media.GradientStop ([Windows.Media.Color]([Windows.Media.ColorConverter]::ConvertFromString('#FF101010'))), 1.0))
        $ui.PrevDesktop.Background = $g
    }
    $ui.TxtPreviewNote.Text = $(if ($script:PendingAccent -ne $script:State.Accent) { "Preview: $($script:PendingAccent) (not applied yet)" } else { "Showing your current Windows colors." })
}

# --- Dashboard -------------------------------------------------------
function Update-Dashboard {
    $s = $script:State
    $ui.TxtStatMode.Text  = $(if ($s.SystemMode -eq $s.AppsMode) { $s.SystemMode } else { 'Mixed' })
    $ui.TxtStatMode2.Text = "Windows: $($s.SystemMode)  |  Apps: $($s.AppsMode)"
    $ui.StatAccentSwatch.Background = New-Brush $s.Accent
    $ui.TxtStatAccent.Text = $s.Accent
    $name = $Swatches[$s.Accent]
    $ui.TxtStatAccent2.Text = $(if ($name) { $name } else { 'Custom color' }) + $(if ($s.AccentOnTaskbar) { ' | on taskbar' } else { '' })
    $wb = Get-ImageBrush $s.Wallpaper 320
    if ($wb) { $ui.StatWallThumb.Background = $wb } else { $ui.StatWallThumb.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'CardAlt') }
    $ui.TxtStatWall.Text = $(if ($s.Wallpaper) { [IO.Path]::GetFileName($s.Wallpaper) + " ($($s.WallpaperStyle))" } else { 'Solid color' })
    $n = $script:Undo.Count
    $ui.TxtStatUndo.Text = $(if ($n -eq 1) { '1 change' } else { "$n changes" }) + ' to undo'
    $ui.TxtStatSnap.Text = $script:SnapInfo
    $ui.TxtSafety.Text = "$($script:SnapInfo). 'Restore my original look' puts back all $($script:Snapshot.Count) settings Studio can change. Data: $AppRoot"
    $ui.BtnUndo.IsEnabled = $n -gt 0
    $ui.BtnQuickUndo.IsEnabled = $n -gt 0
}

# --- Gallery ---------------------------------------------------------
function Update-GalleryHighlight {
    $cur = if ($script:State.Wallpaper) { [IO.Path]::GetFileName($script:State.Wallpaper) } else { '' }
    foreach ($b in $ui.GalleryPanel.Children) {
        if ($b -isnot [Windows.Controls.Border]) { continue }
        if ([IO.Path]::GetFileName([string]$b.Tag) -ieq $cur) { $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') }
        else { $b.BorderBrush = New-Brush '#00000000' }
    }
}

$OnThumbClick = {
    $src = $this
    $file = [string]$src.Tag
    $fit = Get-FitName
    Invoke-UiAction 'Wallpaper' {
        $null = Invoke-Change "Wallpaper: $([IO.Path]::GetFileName($file))" { Set-Wallpaper $file $fit }
        Sync-UI
    }
}

function Build-Gallery {
    $ui.GalleryPanel.Children.Clear()
    $script:ThumbQueue.Clear()
    $imgs = @(Get-GalleryImages)
    if ($imgs.Count -eq 0) {
        $t = New-Object Windows.Controls.TextBlock
        $t.Style = $win.FindResource('Sub')
        $t.Text = "No pictures yet. Put .jpg/.png files in '$(Join-Path $PkgRoot 'Wallpapers')', or click Add folder / Pick a file."
        [void]$ui.GalleryPanel.Children.Add($t)
        return
    }
    foreach ($f in $imgs) {
        $b = New-Object Windows.Controls.Border
        $b.Width = 200; $b.Height = 113; $b.CornerRadius = 6; $b.Margin = '0,0,12,12'
        $b.BorderThickness = 3; $b.Cursor = 'Hand'; $b.Tag = $f.FullName
        $b.ToolTip = "$($f.Name)`n$($f.DirectoryName)"
        $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'CardAlt')
        $b.add_MouseLeftButtonUp($OnThumbClick)
        [void]$ui.GalleryPanel.Children.Add($b)
        $script:ThumbQueue.Enqueue($b)
    }
    Update-GalleryHighlight
    $script:ThumbTimer.Start()
}

# --- Profiles --------------------------------------------------------
function Update-ProfileSelection {
    foreach ($b in $ui.ProfilePanel.Children) {
        if ($script:SelectedProfile -and $b.Tag['Name'] -eq $script:SelectedProfile['Name']) { $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Accent') }
        else { $b.SetResourceReference([Windows.Controls.Border]::BorderBrushProperty, 'Stroke') }
    }
    $isUser = $script:SelectedProfile -and $script:SelectedProfile.Contains('_File')
    $ui.BtnProfileDelete.IsEnabled = [bool]$isUser
    $ui.BtnProfileApply.IsEnabled = [bool]$script:SelectedProfile
    $ui.BtnProfileExport.IsEnabled = [bool]$script:SelectedProfile
}

$OnProfileClick = {
    param($s, $e)
    $script:SelectedProfile = $s.Tag
    Update-ProfileSelection
    if ($e.ClickCount -ge 2) { Invoke-SelectedProfile }
}

function Build-Profiles {
    $ui.ProfilePanel.Children.Clear()
    foreach ($p in Get-AllProfiles) {
        $b = New-Object Windows.Controls.Border
        $b.Width = 240; $b.MinHeight = 96; $b.CornerRadius = 8; $b.Margin = '0,0,12,12'; $b.Padding = '14,12'
        $b.BorderThickness = 2; $b.Cursor = 'Hand'; $b.Tag = $p
        $b.SetResourceReference([Windows.Controls.Border]::BackgroundProperty, 'CardAlt')
        $sp = New-Object Windows.Controls.StackPanel
        $row = New-Object Windows.Controls.StackPanel; $row.Orientation = 'Horizontal'
        $dot = New-Object Windows.Controls.Border; $dot.Width = 18; $dot.Height = 18; $dot.CornerRadius = 9; $dot.Margin = '0,0,8,0'
        $dot.Background = New-Brush $(if ($p['Accent']) { [string]$p['Accent'] } else { '#FF767676' })
        $name = New-Object Windows.Controls.TextBlock; $name.Text = $p['Name']; $name.FontWeight = 'SemiBold'; $name.VerticalAlignment = 'Center'
        [void]$row.Children.Add($dot); [void]$row.Children.Add($name)
        $desc = New-Object Windows.Controls.TextBlock; $desc.Style = $win.FindResource('Sub'); $desc.Margin = '0,6,0,0'
        $desc.Text = $(if ($p.Contains('_File')) { "Saved | $($p['Description'])" } else { $p['Description'] })
        [void]$sp.Children.Add($row); [void]$sp.Children.Add($desc)
        $b.Child = $sp
        $b.add_MouseLeftButtonDown($OnProfileClick)
        [void]$ui.ProfilePanel.Children.Add($b)
    }
    if ($script:SelectedProfile) {
        $script:SelectedProfile = Get-AllProfiles | Where-Object { $_['Name'] -eq $script:SelectedProfile['Name'] } | Select-Object -First 1
    }
    Update-ProfileSelection
}

function Invoke-SelectedProfile {
    $p = $script:SelectedProfile
    if (-not $p) { return }
    Invoke-UiAction "Profile '$($p['Name'])'" {
        $restart = Invoke-Profile $p
        Show-RestartBanner $restart
        Sync-UI
    }
}

# --- Sync ------------------------------------------------------------
function Sync-UI {
    $s = Get-State
    $script:State = $s
    $script:Syncing = $true
    try {
        $ui.SegSysDark.IsChecked = $s.SystemMode -eq 'Dark'; $ui.SegSysLight.IsChecked = $s.SystemMode -eq 'Light'
        $ui.SegAppDark.IsChecked = $s.AppsMode -eq 'Dark';   $ui.SegAppLight.IsChecked = $s.AppsMode -eq 'Light'
        $ui.ChkTransparency.IsChecked = $s.Transparency
        $ui.ChkAccentTaskbar.IsChecked = $s.AccentOnTaskbar
        $ui.ChkAccentTitle.IsChecked = $s.AccentOnTitleBars
        foreach ($c in $BoolTweakControls.Keys) { $ui[$c].IsChecked = [bool]$s[$BoolTweakControls[$c]] }
        foreach ($c in $ChoiceTweakControls.Keys) { $p = $ChoiceTweakControls[$c] -split '\|'; $ui[$c].IsChecked = ($s[$p[0]] -eq $p[1]) }
        foreach ($c in $FitControls) { $ui[$c].IsChecked = ($ui[$c].Tag -eq $s.WallpaperStyle) }
    } finally { $script:Syncing = $false }
    # Keep an un-applied preview color; otherwise follow Windows
    if (-not $script:AccentTimer.IsEnabled -and -not ($script:AccentDirty -and $s.Accent -ne $script:PendingAccent)) { Set-PendingAccent $s.Accent 'sync' -NoApply }
    Set-StudioLook ($s.AppsMode -eq 'Dark') $script:PendingAccent
    Update-Preview
    Update-Dashboard
    Update-GalleryHighlight
    $script:LastSig = Get-StateSignature $s
}

# --- System page -----------------------------------------------------
function Start-Installer {
    param([string]$Arguments, [bool]$Elevated, [string]$Title)
    if (-not (Test-Path -LiteralPath $Installer)) { throw "Install-S7RdTheme.ps1 was not found next to Studio ($PkgRoot)." }
    if ($script:Runner -and -not $script:Runner.HasExited) { throw 'The installer is already running.' }
    $argLine = "-NoProfile -ExecutionPolicy Bypass -File `"$Installer`" $Arguments -NoPause"
    $r = New-Object S7RdStudio.ProcRunner
    try { $r.Start((Get-PSExe), $argLine, $Elevated) }
    catch { throw $(if ($Elevated) { 'Administrator permission was not given. Nothing was changed.' } else { $_.Exception.Message }) }
    $script:Runner = $r
    $script:RunnerTitle = $Title
    $script:RunnerStart = Get-Date
    foreach ($b in 'BtnSysInstall', 'BtnSysVerify', 'BtnSysUninstall') { $ui[$b].IsEnabled = $false }
    $ui.SysOut.Text = "$Title started at $((Get-Date).ToString('HH:mm:ss'))$(if ($Elevated) { ' (running as administrator in the background)' })...`r`n"
    $script:ProcTimer.Start()
    Write-Log "$Title started" 'INFO'
}

function Complete-Installer {
    $r = $script:Runner
    if ($r.Elevated) {
        $log = Get-ChildItem -LiteralPath $LogDir -Filter 'S7Rd-*.log' -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -ge $script:RunnerStart.AddSeconds(-5) } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
        if ($log) {
            # Transcript = header, script output, footer: keep only the script output
            $all = @(Get-Content -LiteralPath $log.FullName)
            $out = New-Object System.Collections.Generic.List[string]
            $on = $false
            foreach ($l in $all) {
                if (-not $on -and $l -match '^\[S7R-d\]') { $on = $true }
                elseif ($on -and $l -match '^\*{10,}') { break }
                if ($on) { $out.Add($l) }
            }
            $ui.SysOut.AppendText(($out -join "`r`n") + "`r`n")
        } else { $ui.SysOut.AppendText("No log was found in $LogDir.`r`n") }
    }
    $code = $r.ExitCode
    $msg = switch ($code) { 0 { 'finished successfully' } 2 { 'found problems (see above)' } default { "ended with code $code" } }
    $ui.SysOut.AppendText("`r`n$($script:RunnerTitle) $msg.`r`n")
    $ui.SysOut.ScrollToEnd()
    Write-Log "$($script:RunnerTitle) $msg" $(if ($code -eq 0) { 'OK' } else { 'WARN' })
    foreach ($b in 'BtnSysInstall', 'BtnSysVerify', 'BtnSysUninstall') { $ui[$b].IsEnabled = $true }
    Sync-UI
}

# --- Explorer refresh ------------------------------------------------
function Restart-ExplorerUi {
    $ui.Banner.Visibility = 'Collapsed'
    Write-Log 'Refreshing Explorer...' 'INFO'
    Stop-SessionExplorer
    $script:ExplorerWait = 0
    $script:ExplorerTimer.Start()
}

# ---------------------------------------------------------------
# Timers
# ---------------------------------------------------------------
$script:AccentTimer = New-Object Windows.Threading.DispatcherTimer
$script:AccentTimer.Interval = [TimeSpan]::FromMilliseconds(350)
$script:AccentTimer.add_Tick({ $script:AccentTimer.Stop(); Invoke-ApplyAccent })

$script:WatchTimer = New-Object Windows.Threading.DispatcherTimer
$script:WatchTimer.Interval = [TimeSpan]::FromMilliseconds(1500)
$script:WatchTimer.add_Tick({
    try {
        if ($script:AccentTimer.IsEnabled) { return }
        $sig = Get-StateSignature (Get-State)
        if ($sig -ne $script:LastSig) {
            Write-Log 'Windows settings changed outside Studio - synced.' 'INFO'
            Sync-UI
        }
        $ui.LiveDot.Fill = New-Brush '#FF3FB950'
    } catch { $ui.LiveDot.Fill = New-Brush '#FFF85149' }
})

$script:ThumbTimer = New-Object Windows.Threading.DispatcherTimer
$script:ThumbTimer.Interval = [TimeSpan]::FromMilliseconds(15)
$script:ThumbTimer.add_Tick({
    if ($script:ThumbQueue.Count -eq 0) { $script:ThumbTimer.Stop(); return }
    $b = $script:ThumbQueue.Dequeue()
    $brush = Get-ImageBrush ([string]$b.Tag) 400
    if ($brush) { $b.Background = $brush } else { $b.Opacity = 0.4; $b.ToolTip = "$($b.ToolTip)`n(could not be read)" }
})

$script:ProcTimer = New-Object Windows.Threading.DispatcherTimer
$script:ProcTimer.Interval = [TimeSpan]::FromMilliseconds(200)
$script:ProcTimer.add_Tick({
    $r = $script:Runner
    if (-not $r) { $script:ProcTimer.Stop(); return }
    $line = $null; $any = $false
    while ($r.Lines.TryDequeue([ref]$line)) { $ui.SysOut.AppendText($line + "`r`n"); $any = $true }
    if ($any) { $ui.SysOut.ScrollToEnd() }
    if ($r.HasExited) {
        while ($r.Lines.TryDequeue([ref]$line)) { $ui.SysOut.AppendText($line + "`r`n") }
        $script:ProcTimer.Stop()
        Complete-Installer
    }
})

$script:ExplorerTimer = New-Object Windows.Threading.DispatcherTimer
$script:ExplorerTimer.Interval = [TimeSpan]::FromMilliseconds(500)
$script:ExplorerTimer.add_Tick({
    $script:ExplorerWait++
    if (Test-SessionExplorer) { $script:ExplorerTimer.Stop(); Write-Log 'Explorer refreshed.' 'OK'; return }
    if ($script:ExplorerWait -ge 12) {
        $script:ExplorerTimer.Stop()
        if (-not (Test-IsAdmin)) { Start-Process explorer.exe; Write-Log 'Explorer started.' 'OK' }
        else { Write-Log 'Explorer did not restart. Press Ctrl+Shift+Esc > Run new task > explorer.exe' 'WARN' }
    }
})

$script:SettingsCloseTimer = New-Object Windows.Threading.DispatcherTimer
$script:SettingsCloseTimer.Interval = [TimeSpan]::FromSeconds(5)
$script:SettingsCloseTimer.add_Tick({
    $script:SettingsCloseTimer.Stop()
    $sid = Get-MySessionId
    Get-Process SystemSettings -ErrorAction SilentlyContinue | Where-Object { $_.SessionId -eq $sid } | Stop-Process -Force -ErrorAction SilentlyContinue
    Sync-UI
})

# ---------------------------------------------------------------
# Wiring
# ---------------------------------------------------------------
# Navigation
foreach ($n in $NavControls) {
    $ui[$n].add_Checked({
        $target = [string]$this.Tag
        foreach ($m in $NavControls) { $ui[$ui[$m].Tag].Visibility = 'Collapsed' }
        $ui[$target].Visibility = 'Visible'
    })
}

# Mode + colors
$OnMode = {
    if ($script:Syncing) { return }
    $src = $this
    if (-not $src.IsChecked) { return }
    $isSys = $src.GroupName -eq 'SysMode'
    $mode = [string]$src.Content
    Invoke-UiAction 'Mode' {
        if ($isSys) { $null = Invoke-Change "Windows mode: $mode" { Set-ColorMode -System $mode } }
        else        { $null = Invoke-Change "App mode: $mode" { Set-ColorMode -Apps $mode } }
        Sync-UI
    }
}
foreach ($c in 'SegSysDark', 'SegSysLight', 'SegAppDark', 'SegAppLight') { $ui[$c].add_Checked($OnMode) }

$OnColorToggle = {
    if ($script:Syncing) { return }
    $src = $this
    $on = [bool]$src.IsChecked
    Invoke-UiAction 'Colors' {
        switch ($src.Name) {
            'ChkTransparency'  { $null = Invoke-Change "Transparency: $(if ($on) { 'On' } else { 'Off' })" { Set-Transparency $on } }
            'ChkAccentTaskbar' { $null = Invoke-Change "Accent on Start and taskbar: $(if ($on) { 'On' } else { 'Off' })" { Set-AccentSurfaces -Taskbar $on } }
            'ChkAccentTitle'   { $null = Invoke-Change "Accent on title bars: $(if ($on) { 'On' } else { 'Off' })" { Set-AccentSurfaces -TitleBars $on } }
        }
        Sync-UI
    }
}
foreach ($c in 'ChkTransparency', 'ChkAccentTaskbar', 'ChkAccentTitle') { $ui[$c].add_Checked($OnColorToggle); $ui[$c].add_Unchecked($OnColorToggle) }

foreach ($hex in $Swatches.Keys) {
    $b = New-Object Windows.Controls.Border
    $b.Width = 34; $b.Height = 34; $b.CornerRadius = 17; $b.Margin = '0,0,8,8'; $b.Cursor = 'Hand'
    $b.BorderThickness = 3; $b.Background = New-Brush $hex; $b.Tag = $hex; $b.ToolTip = "$($Swatches[$hex])  $hex"
    $b.add_MouseLeftButtonUp({ Set-PendingAccent ([string]$this.Tag) 'swatch' })
    [void]$ui.SwatchPanel.Children.Add($b)
}

$OnSlider = {
    if ($script:Syncing) { return }
    Set-PendingAccent (ConvertTo-HexColor @([int]$ui.SldR.Value, [int]$ui.SldG.Value, [int]$ui.SldB.Value)) 'slider'
}
foreach ($c in 'SldR', 'SldG', 'SldB') { $ui[$c].add_ValueChanged($OnSlider) }

$ui.TxtHex.add_TextChanged({
    if ($script:Syncing) { return }
    $t = $ui.TxtHex.Text.Trim()
    if ($t -match '^#?[0-9A-Fa-f]{6}$') { Set-PendingAccent $t 'hex' }
    else { $ui.TxtHexError.Text = 'Use #RRGGBB' }
})

$ui.ChkLive.add_Checked({ if (-not $script:Syncing) { $script:Settings.LiveApply = $true; Save-StudioSettings; Invoke-ApplyAccent } })
$ui.ChkLive.add_Unchecked({ if (-not $script:Syncing) { $script:Settings.LiveApply = $false; Save-StudioSettings } })
$ui.BtnApplyAccent.add_Click({ $script:AccentTimer.Stop(); Invoke-ApplyAccent })

# Tweaks
$OnBoolTweak = {
    if ($script:Syncing) { return }
    $src = $this
    $key = $BoolTweakControls[$src.Name]
    $on = [bool]$src.IsChecked
    Invoke-UiAction $Tweaks[$key].Label {
        $restart = Invoke-Change "$($Tweaks[$key].Label): $(if ($on) { 'On' } else { 'Off' })" { Set-Tweak $key $on }
        Show-RestartBanner $restart
        Sync-UI
    }
}
foreach ($c in $BoolTweakControls.Keys) { $ui[$c].add_Checked($OnBoolTweak); $ui[$c].add_Unchecked($OnBoolTweak) }

$OnChoiceTweak = {
    if ($script:Syncing) { return }
    $src = $this
    if (-not $src.IsChecked) { return }
    $p = $ChoiceTweakControls[$src.Name] -split '\|'
    Invoke-UiAction $Tweaks[$p[0]].Label {
        $restart = Invoke-Change "$($Tweaks[$p[0]].Label): $($src.Content)" { Set-Tweak $p[0] $p[1] }
        Show-RestartBanner $restart
        Sync-UI
    }
}
foreach ($c in $ChoiceTweakControls.Keys) { $ui[$c].add_Checked($OnChoiceTweak) }

# Wallpaper
$OnFit = {
    if ($script:Syncing) { return }
    $src = $this
    if (-not $src.IsChecked) { return }
    $fit = [string]$src.Tag
    Invoke-UiAction 'Fit' { $null = Invoke-Change "Wallpaper fit: $fit" { Set-WallpaperStyle $fit }; Sync-UI }
}
foreach ($c in $FitControls) { $ui[$c].add_Checked($OnFit) }

$OnSlideInt = { if (-not $script:Syncing -and $this.IsChecked) { $script:Settings.SlideMinutes = [int]$this.Tag; Save-StudioSettings } }
foreach ($c in $SlideControls) { $ui[$c].add_Checked($OnSlideInt) }
$ui.ChkShuffle.add_Checked({ $script:Settings.Shuffle = $true; Save-StudioSettings })
$ui.ChkShuffle.add_Unchecked({ $script:Settings.Shuffle = $false; Save-StudioSettings })

$ui.BtnSlideshow.add_Click({
    Invoke-UiAction 'Slideshow' {
        Start-Slideshow ([int]$script:Settings.SlideMinutes) ([bool]$script:Settings.Shuffle)
        $script:SettingsCloseTimer.Start()
    }
})

$ui.BtnAddFolder.add_Click({
    $dlg = New-Object System.Windows.Forms.FolderBrowserDialog
    $dlg.Description = 'Choose a folder with wallpapers'
    if ($dlg.ShowDialog() -eq 'OK') {
        $script:Settings.ExtraFolders = @(@($script:Settings.ExtraFolders) + $dlg.SelectedPath | Select-Object -Unique)
        Save-StudioSettings
        Build-Gallery
        Write-Log "Folder added: $($dlg.SelectedPath)" 'OK'
    }
})

$ui.BtnPickFile.add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'Pictures|*.jpg;*.jpeg;*.png;*.bmp'
    if ($dlg.ShowDialog($win)) {
        $file = $dlg.FileName
        $fit = Get-FitName
        Invoke-UiAction 'Wallpaper' {
            $null = Invoke-Change "Wallpaper: $([IO.Path]::GetFileName($file))" { Set-Wallpaper $file $fit }
            Build-Gallery
            Sync-UI
        }
    }
})
$ui.BtnRefreshGallery.add_Click({ $script:BrushCache.Clear(); Build-Gallery })

# Profiles
$ui.BtnProfileApply.add_Click({ Invoke-SelectedProfile })
$ui.BtnProfileSave.add_Click({
    $name = $ui.TxtProfileName.Text.Trim()
    if (-not $name) { Write-Log 'Type a name for the profile first.' 'WARN'; return }
    if ($Presets | Where-Object { $_['Name'] -ieq $name }) { Write-Log "'$name' is a built-in profile name - choose another." 'WARN'; return }
    Invoke-UiAction 'Save profile' {
        $f = Save-UserProfile $name
        Write-Log "Profile '$name' saved." 'OK'
        Build-Profiles
    }
})
$ui.BtnProfileDelete.add_Click({
    $p = $script:SelectedProfile
    if (-not $p -or -not $p.Contains('_File')) { return }
    if ([System.Windows.MessageBox]::Show("Delete the profile '$($p['Name'])'?", 'S7R-d Studio', 'YesNo', 'Question') -ne 'Yes') { return }
    Remove-Item -LiteralPath $p['_File'] -Force
    $script:SelectedProfile = $null
    Write-Log "Profile '$($p['Name'])' deleted." 'OK'
    Build-Profiles
})
$ui.BtnProfileExport.add_Click({
    $p = $script:SelectedProfile
    if (-not $p) { return }
    $dlg = New-Object Microsoft.Win32.SaveFileDialog
    $dlg.Filter = 'S7R-d profile|*.json'; $dlg.FileName = Get-SafeFileName $p['Name']
    if ($dlg.ShowDialog($win)) {
        $copy = [ordered]@{}; foreach ($k in $p.Keys) { if ($k -ne '_File') { $copy[$k] = $p[$k] } }
        Set-Content -LiteralPath $dlg.FileName -Value (ConvertTo-Json -InputObject $copy -Depth 4) -Encoding UTF8
        Write-Log "Exported '$($p['Name'])' to $($dlg.FileName)" 'OK'
    }
})
$ui.BtnProfileImport.add_Click({
    $dlg = New-Object Microsoft.Win32.OpenFileDialog
    $dlg.Filter = 'S7R-d profile|*.json'
    if ($dlg.ShowDialog($win)) {
        $file = $dlg.FileName
        Invoke-UiAction 'Import profile' {
            $p = ConvertTo-ProfileTable (Get-Content -Raw -LiteralPath $file | ConvertFrom-Json)
            $problems = @(Test-Profile $p)
            if ($problems.Count) { throw "Not a valid profile: $($problems -join '; ')" }
            New-Item -ItemType Directory -Force -Path $ProfileDir | Out-Null
            Copy-Item -LiteralPath $file -Destination (Join-Path $ProfileDir (Get-SafeFileName $p['Name'])) -Force
            Write-Log "Imported profile '$($p['Name'])'." 'OK'
            Build-Profiles
        }
    }
})

# Home + undo + restore
$ui.BtnQuickS7.add_Click({
    $script:SelectedProfile = $Presets[0]
    Invoke-SelectedProfile
    Update-ProfileSelection
})
$DoUndo = {
    Invoke-UiAction 'Undo' {
        $r = Undo-LastChange
        if (-not $r) { Write-Log 'Nothing to undo.' 'INFO'; return }
        Show-RestartBanner $r.Restart
        Sync-UI
    }
}
$ui.BtnUndo.add_Click($DoUndo)
$ui.BtnQuickUndo.add_Click($DoUndo)
$DoRestore = {
    if ([System.Windows.MessageBox]::Show("Put back every setting Studio can change, as it was on: $($script:SnapInfo -replace '^Original look saved ', '')?`n`nYou can undo this too.", 'S7R-d Studio', 'YesNo', 'Question') -ne 'Yes') { return }
    Invoke-UiAction 'Restore' { Show-RestartBanner (Restore-Original); Sync-UI }
}
$ui.BtnQuickRestore.add_Click($DoRestore)
$ui.BtnRestoreOriginal.add_Click($DoRestore)
$ui.BtnQuickExplorer.add_Click({ Restart-ExplorerUi })
$ui.BtnBannerRestart.add_Click({ Restart-ExplorerUi })
$ui.BtnBannerLater.add_Click({ $ui.Banner.Visibility = 'Collapsed' })

# System page
$ui.BtnSysVerify.add_Click({ Invoke-UiAction 'Verify' { Start-Installer '-Verify' $false 'Verify' } })
$ui.BtnSysInstall.add_Click({
    $s = $script:State
    $mode = if ($s.SystemMode -eq $s.AppsMode) { $s.SystemMode } else { 'Keep' }
    $msg = "The full install copies the S7R-d wallpapers, sounds and icons into Windows folders and asks for administrator permission.`n`nAccent: $($s.Accent)   Mode: $mode`n`nContinue?"
    if ([System.Windows.MessageBox]::Show($msg, 'S7R-d Studio', 'YesNo', 'Question') -ne 'Yes') { return }
    Invoke-UiAction 'Full install' { Start-Installer "-AccentColor `"$($s.Accent)`" -Mode $mode" $true 'Full install' }
})
$ui.BtnSysUninstall.add_Click({
    if ([System.Windows.MessageBox]::Show('Remove the full S7R-d install (sounds, icons, lock screen, theme files) and restore the settings it changed?', 'S7R-d Studio', 'YesNo', 'Warning') -ne 'Yes') { return }
    Invoke-UiAction 'Uninstall' { Start-Installer '-Uninstall' $true 'Uninstall' }
})
if (-not (Test-Path -LiteralPath $Installer)) {
    foreach ($b in 'BtnSysInstall', 'BtnSysVerify', 'BtnSysUninstall') { $ui[$b].IsEnabled = $false }
    $ui.TxtSysInfo.Text = "Install-S7RdTheme.ps1 was not found next to Studio, so the full install is unavailable. Everything else works."
}
$ui.BtnOpenData.add_Click({ New-Item -ItemType Directory -Force -Path $AppRoot | Out-Null; Start-Process explorer.exe $AppRoot })
$ui.BtnNewBaseline.add_Click({
    if ([System.Windows.MessageBox]::Show("Make the CURRENT look your new 'original'? 'Restore my original look' will then return to how things look right now.", 'S7R-d Studio', 'YesNo', 'Warning') -ne 'Yes') { return }
    Invoke-UiAction 'New baseline' { Initialize-Snapshot -Fresh; Write-Log 'Current look saved as your new original.' 'OK'; Update-Dashboard }
})
$ui.ChkMica.add_Checked({ if (-not $script:Syncing) { $script:Settings.Mica = $true; Save-StudioSettings; Set-Mica $true; Sync-UI } })
$ui.ChkMica.add_Unchecked({ if (-not $script:Syncing) { $script:Settings.Mica = $false; Save-StudioSettings; Set-Mica $false; Sync-UI } })
if ($script:OsBuild -lt 22621) { $ui.ChkMica.IsEnabled = $false; $ui.TxtMicaNote.Text = 'Needs Windows 11 22H2 or newer.' }

# Responsive layout
$win.add_SizeChanged({
    $w = $win.ActualWidth
    $compact = $w -lt 900
    $ui.NavCol.Width = New-Object Windows.GridLength ($(if ($compact) { 62 } else { 236 }))
    $ui.NavHeaderText.Visibility = $(if ($compact) { 'Collapsed' } else { 'Visible' })
    foreach ($n in $NavControls) { $ui[$n].Content.Children[1].Visibility = $(if ($compact) { 'Collapsed' } else { 'Visible' }) }
    if ($w -lt 1120) {
        [Windows.Controls.Grid]::SetColumn($ui.PreviewCard, 0); [Windows.Controls.Grid]::SetRow($ui.PreviewCard, 1)
        [Windows.Controls.Grid]::SetColumnSpan($ui.AccentCard, 2); $ui.AccentCard.Margin = '0,0,0,12'; $ui.PreviewCard.Margin = '0,0,0,12'
        [Windows.Controls.Grid]::SetColumnSpan($ui.PreviewCard, 2)
        $ui.ColorsCol2.Width = New-Object Windows.GridLength 0
    } else {
        [Windows.Controls.Grid]::SetColumn($ui.PreviewCard, 1); [Windows.Controls.Grid]::SetRow($ui.PreviewCard, 0)
        [Windows.Controls.Grid]::SetColumnSpan($ui.AccentCard, 1); [Windows.Controls.Grid]::SetColumnSpan($ui.PreviewCard, 1)
        $ui.AccentCard.Margin = '0,0,6,12'; $ui.PreviewCard.Margin = '6,0,0,12'
        $ui.ColorsCol2.Width = New-Object Windows.GridLength (1, [Windows.GridUnitType]::Star)
    }
})

# Keyboard
$win.add_PreviewKeyDown({
    param($s, $e)
    $ctrl = ([Windows.Input.Keyboard]::Modifiers -band [Windows.Input.ModifierKeys]::Control) -ne 0
    if ($ctrl -and $e.Key -eq 'Z' -and -not ($e.OriginalSource -is [Windows.Controls.TextBox])) { & $DoUndo; $e.Handled = $true }
    elseif ($e.Key -eq 'F5') { $script:BrushCache.Clear(); Sync-UI; Build-Gallery; Build-Profiles; Write-Log 'Refreshed.' 'INFO'; $e.Handled = $true }
    elseif ($ctrl -and $e.Key -ge 'D1' -and $e.Key -le 'D7') { $ui[$NavControls[[int]$e.Key - [int][Windows.Input.Key]::D1]].IsChecked = $true; $e.Handled = $true }
})

# Window lifetime
$win.add_SourceInitialized({
    $script:Hwnd = (New-Object Windows.Interop.WindowInteropHelper $win).Handle
    if ($script:Settings.Mica) { Set-Mica $true }
})
$win.add_Closed({
    foreach ($t in $script:WatchTimer, $script:ThumbTimer, $script:ProcTimer, $script:AccentTimer, $script:ExplorerTimer, $script:SettingsCloseTimer) { $t.Stop() }
    Save-StudioSettings
})
$win.Dispatcher.add_UnhandledException({
    param($s, $e)
    $e.Handled = $true
    try { Write-Log "Unexpected error: $($e.Exception.Message)" 'ERR' } catch { }
})

# ---------------------------------------------------------------
# Start
# ---------------------------------------------------------------
$script:Syncing = $true
$ui.ChkLive.IsChecked = [bool]$script:Settings.LiveApply
$ui.ChkShuffle.IsChecked = [bool]$script:Settings.Shuffle
$ui.ChkMica.IsChecked = [bool]$script:Settings.Mica -and $script:OsBuild -ge 22621
foreach ($c in $SlideControls) { $ui[$c].IsChecked = ([int]$ui[$c].Tag -eq [int]$script:Settings.SlideMinutes) }
$script:Syncing = $false

Sync-UI
Build-Gallery
Build-Profiles
Write-Log "S7R-d Studio v$StudioVersion ready. $($script:SnapInfo)." 'OK'
if (Test-IsAdmin) { Write-Log 'Running as administrator is not needed - Studio only changes your own settings.' 'WARN' }
$script:WatchTimer.Start()

[void]$win.ShowDialog()

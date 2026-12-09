<#
.SYNOPSIS
    S7R-d [BUILT DIFFERENT] - Taskbar Badge v8.1
    Shows the S7R-d name and bolt directly on the Windows taskbar: NO background, no box,
    only glowing text and the bolt symbol, with a full options window and live behaviour.

.DESCRIPTION
    No admin rights needed. Nothing in Windows is patched: the badge is a transparent,
    always-on-top window placed over the taskbar. It follows the Start button, DPI changes,
    resolution changes, taskbar auto-hide, Windows accent colour and light/dark mode in real time.
    Right-click the badge for the menu, double-click it (or use the Start-menu shortcut
    "S7R-d Taskbar Badge Options") for the full options window. Every change applies instantly.

.EXAMPLE
    .\S7Rd-TaskbarBadge.ps1 -Install      # copy, start now, start at every sign-in, add Start-menu shortcut
    .\S7Rd-TaskbarBadge.ps1               # just run it once (preview)
    .\S7Rd-TaskbarBadge.ps1 -Options      # open the options window (starts the badge if needed)
    .\S7Rd-TaskbarBadge.ps1 -ResetSettings
    .\S7Rd-TaskbarBadge.ps1 -Uninstall    # stop, remove autostart, shortcuts, files and settings
    .\S7Rd-TaskbarBadge.ps1 -Install -NoStart   # used by Install-S7RdTheme.ps1 (it starts the badge itself)

.NOTES
    v8.1: the scheduled task is registered from task XML (works on every Windows 10/11 build) and the
    Run key is kept as a second autostart that hands over to the task; install and runtime errors
    are written to %LOCALAPPDATA%\S7Rd\TaskbarBadge\badge.log; a failed first draw no longer leaves
    the badge without its timers.
    v8.0: 3D looks (Extruded 3D, Glass pill, Chrome, Neon), a Tagline layout, a 3D flip animation.
    Permanent on the taskbar: a per-user scheduled task starts the badge at sign-in and brings it
    back within 5 minutes if it is ever closed by a crash (falls back to the Run key if Task
    Scheduler is unavailable). "Hide until next sign-in" hides it without quitting; the Start-menu
    shortcut "S7R-d Taskbar Badge" shows it again instantly. Errors inside the badge never close it.
    v7.1: installed automatically by the main theme installer; -NoStart; a "S7R-d Taskbar Badge"
    Start-menu shortcut to bring the badge back after closing it; stop/uninstall only touch YOUR
    session; always launched with Windows PowerShell (not ISE/VS Code); live clock option.
#>
[CmdletBinding()]
param(
    [switch]$Install,
    [switch]$Uninstall,
    [switch]$Options,
    [switch]$ResetSettings,
    [switch]$ClickThrough,
    [switch]$NoStart,
    [switch]$Show,
    [string]$Text,
    # v6 parameters, accepted and ignored so old shortcuts keep working
    [string]$Style,
    [int]$OffsetX = -9999,
    [switch]$NoGlint
)

$AppDir       = Join-Path $env:LOCALAPPDATA 'S7Rd\TaskbarBadge'
$AppPs1       = Join-Path $AppDir 'S7Rd-TaskbarBadge.ps1'
$SettingsFile = Join-Path $AppDir 'settings.json'
$RunKey       = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$RunName      = 'S7Rd-TaskbarBadge'
$TaskName     = 'S7R-d Taskbar Badge'
$MenuDir      = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\S7R-d'
$MenuLink     = Join-Path $MenuDir 'S7R-d Taskbar Badge Options.lnk'
$MenuStart    = Join-Path $MenuDir 'S7R-d Taskbar Badge.lnk'
$LaunchLink   = Join-Path $AppDir 'Start S7R-d Taskbar Badge.lnk'
# Always Windows PowerShell (or pwsh), never the current host (ISE, VS Code, ...)
$HostExe      = Join-Path $PSHOME 'powershell.exe'
if (-not (Test-Path -LiteralPath $HostExe)) { $HostExe = Join-Path $PSHOME 'pwsh.exe' }
if (-not (Test-Path -LiteralPath $HostExe)) { $HostExe = (Get-Process -Id $PID).Path }
$MySession    = (Get-Process -Id $PID).SessionId
$Launcher     = Join-Path $AppDir 'S7Rd-Launcher.exe'   # windowless: no PowerShell window ever appears

function Install-Launcher {
    # Compiles TaskbarBadge\S7Rd-Launcher.cs into a tiny windowless exe (Windows PowerShell 5.1 only).
    $cs = Join-Path $PSScriptRoot 'S7Rd-Launcher.cs'
    if (-not (Test-Path -LiteralPath $cs)) { Write-BadgeLog 'S7Rd-Launcher.cs not found - using powershell.exe directly.'; return }
    if ($PSVersionTable.PSEdition -eq 'Core') { Write-BadgeLog 'Launcher needs Windows PowerShell 5.1 to compile - using powershell.exe directly.'; return }
    $tmp = Join-Path $AppDir ('S7Rd-Launcher-' + [guid]::NewGuid().ToString('N') + '.exe')
    try {
        Add-Type -TypeDefinition (Get-Content -LiteralPath $cs -Raw) -OutputAssembly $tmp -OutputType WindowsApplication -ErrorAction Stop
        try { Move-Item -LiteralPath $tmp -Destination $Launcher -Force -ErrorAction Stop }
        catch { if (-not (Test-Path -LiteralPath $Launcher)) { throw } }   # old copy in use: keep it
        Write-BadgeLog 'Windowless launcher built.'
    } catch {
        Write-BadgeLog ('Windowless launcher could not be built: ' + $_.Exception.Message)
    } finally {
        if (Test-Path -LiteralPath $tmp) { Remove-Item -LiteralPath $tmp -Force -ErrorAction SilentlyContinue }
    }
}

function Get-LaunchCommand([string]$extra) {
    # @(program, arguments): the windowless launcher when it exists, else hidden powershell.exe
    if (Test-Path -LiteralPath $Launcher) {
        $a = '"' + $AppPs1 + '"'
        if ($extra) { $a += ' ' + $extra }
        return @($Launcher, $a)
    }
    return @($HostExe, (Get-HostArgs $extra))
}

function Stop-Badge {
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe' OR Name='pwsh.exe'" -ErrorAction SilentlyContinue |
        Where-Object { $_.CommandLine -like '*S7Rd-TaskbarBadge.ps1*' -and $_.ProcessId -ne $PID -and $_.SessionId -eq $MySession } |
        ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
}

function Get-HostArgs([string]$extra) {
    $a = '-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $AppPs1 + '"'
    if ($extra) { $a += ' ' + $extra }
    return $a
}

function New-BadgeShortcut([string]$Path, [string]$Extra, [string]$Desc) {
    try {
        New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
        $ws = New-Object -ComObject WScript.Shell
        $lnk = $ws.CreateShortcut($Path)
        $cmd = Get-LaunchCommand $Extra
        $lnk.TargetPath = $cmd[0]
        $lnk.Arguments = $cmd[1]
        $lnk.WorkingDirectory = $AppDir
        $lnk.WindowStyle = 7                      # minimized: no console flash
        $lnk.Description = $Desc
        $ico = Join-Path $AppDir 'S7Rd-App.ico'
        if (Test-Path -LiteralPath $ico) { $lnk.IconLocation = $ico + ',0' }
        $lnk.Save()
    } catch { }
}

function New-OptionsShortcut {
    New-BadgeShortcut $MenuLink '-Options' 'S7R-d taskbar badge options'
    New-BadgeShortcut $MenuStart '-Show' 'Show the S7R-d taskbar badge'
    New-BadgeShortcut $LaunchLink '-Show' 'Show the S7R-d taskbar badge'
}

# ---- permanence: a per-user scheduled task (sign-in + 5-minute watchdog), Run key as fallback
function Get-BadgeTask {
    try { return (Get-ScheduledTask -TaskName $TaskName -TaskPath '\' -ErrorAction Stop) } catch { return $null }
}
function Write-BadgeLog([string]$Msg) {
    try {
        New-Item -ItemType Directory -Force -Path $AppDir | Out-Null
        $f = Join-Path $AppDir 'badge.log'
        if ((Test-Path -LiteralPath $f) -and (Get-Item -LiteralPath $f).Length -gt 256KB) { Remove-Item -LiteralPath $f -Force }
        Add-Content -LiteralPath $f -Value ((Get-Date -Format 's') + '  ' + $Msg) -Encoding UTF8
    } catch { }
}
function ConvertTo-XmlText([string]$t) { return [System.Security.SecurityElement]::Escape($t) }
function Register-BadgeTask {
    # Built from task XML: the cmdlet trigger objects behave differently between Windows builds
    # (an endless repetition is rejected on some), XML is read the same way everywhere.
    try {
        $id = [System.Security.Principal.WindowsIdentity]::GetCurrent()
        $sid = $id.User.Value
        $start = (Get-Date).Date.ToString('yyyy-MM-ddTHH:mm:ss')
        $taskCmd = Get-LaunchCommand ''
        $xml = @"
<?xml version="1.0" encoding="UTF-16"?>
<Task version="1.3" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">
  <RegistrationInfo>
    <Author>S7R-d</Author>
    <Description>Keeps the S7R-d badge on the taskbar: starts it at sign-in and brings it back within 5 minutes if it stops. Remove with S7Rd-TaskbarBadge.ps1 -Uninstall.</Description>
  </RegistrationInfo>
  <Triggers>
    <LogonTrigger>
      <Enabled>true</Enabled>
      <UserId>$sid</UserId>
      <Delay>PT5S</Delay>
    </LogonTrigger>
    <TimeTrigger>
      <Enabled>true</Enabled>
      <StartBoundary>$start</StartBoundary>
      <Repetition>
        <Interval>PT5M</Interval>
        <StopAtDurationEnd>false</StopAtDurationEnd>
      </Repetition>
    </TimeTrigger>
  </Triggers>
  <Principals>
    <Principal id="Author">
      <UserId>$sid</UserId>
      <LogonType>InteractiveToken</LogonType>
      <RunLevel>LeastPrivilege</RunLevel>
    </Principal>
  </Principals>
  <Settings>
    <MultipleInstancesPolicy>IgnoreNew</MultipleInstancesPolicy>
    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>
    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>
    <AllowHardTerminate>true</AllowHardTerminate>
    <StartWhenAvailable>true</StartWhenAvailable>
    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>
    <IdleSettings><StopOnIdleEnd>false</StopOnIdleEnd><RestartOnIdle>false</RestartOnIdle></IdleSettings>
    <AllowStartOnDemand>true</AllowStartOnDemand>
    <Enabled>true</Enabled>
    <Hidden>false</Hidden>
    <RunOnlyIfIdle>false</RunOnlyIfIdle>
    <DisallowStartOnRemoteAppSession>false</DisallowStartOnRemoteAppSession>
    <UseUnifiedSchedulingEngine>true</UseUnifiedSchedulingEngine>
    <WakeToRun>false</WakeToRun>
    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>
    <Priority>7</Priority>
    <RestartOnFailure><Interval>PT1M</Interval><Count>10</Count></RestartOnFailure>
  </Settings>
  <Actions Context="Author">
    <Exec>
      <Command>$(ConvertTo-XmlText $taskCmd[0])</Command>
      <Arguments>$(ConvertTo-XmlText $taskCmd[1])</Arguments>
      <WorkingDirectory>$(ConvertTo-XmlText $AppDir)</WorkingDirectory>
    </Exec>
  </Actions>
</Task>
"@
        Register-ScheduledTask -TaskName $TaskName -TaskPath '\' -Xml $xml -Force -ErrorAction Stop | Out-Null
        if (-not (Get-BadgeTask)) { throw 'the task was not found after registering it' }
        Write-BadgeLog ('Scheduled task registered for ' + $id.Name + ' (' + $sid + ').')
        return $true
    } catch {
        $script:TaskError = $_.Exception.Message
        Write-BadgeLog ('Scheduled task could not be registered: ' + $_.Exception.Message)
        return $false
    }
}
function Set-RunKeyBackup {
    # second autostart: at sign-in it hands over to the task (-Show), or runs the badge itself if there is no task
    $cmd = Get-LaunchCommand '-Show'
    New-ItemProperty -Path $RunKey -Name $RunName -Value ('"' + $cmd[0] + '" ' + $cmd[1]) -PropertyType String -Force | Out-Null
}
function Remove-BadgeTask {
    try { Unregister-ScheduledTask -TaskName $TaskName -TaskPath '\' -Confirm:$false -ErrorAction Stop } catch { }
}
function Test-Autostart {
    $t = Get-BadgeTask
    if ($t) { return ($t.State -ne 'Disabled') }
    return [bool](Get-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue)
}
function Set-Autostart([bool]$On) {
    $t = Get-BadgeTask
    if ($t) {
        try { if ($On) { Enable-ScheduledTask -InputObject $t | Out-Null } else { Disable-ScheduledTask -InputObject $t | Out-Null } } catch { }
    }
    if ($On) { Set-RunKeyBackup } else { Remove-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue }
}
function Start-BadgeProcess {
    # through the task when it exists, so the watchdog sees the badge as running
    $t = Get-BadgeTask
    if ($t -and $t.State -ne 'Disabled') {
        try { Start-ScheduledTask -InputObject $t -ErrorAction Stop; return } catch { }
    }
    $cmd = Get-LaunchCommand ''
    Start-Process -FilePath $cmd[0] -WindowStyle Hidden -ArgumentList $cmd[1]
}

if ($ResetSettings) {
    if (Test-Path -LiteralPath $SettingsFile) { Remove-Item -LiteralPath $SettingsFile -Force -ErrorAction SilentlyContinue }
    Write-Host 'S7R-d badge settings reset to defaults.' -ForegroundColor Green
    return
}

if ($Uninstall) {
    Remove-BadgeTask
    Stop-Badge
    Remove-ItemProperty -Path $RunKey -Name $RunName -ErrorAction SilentlyContinue
    foreach ($l in $MenuLink, $MenuStart) { if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force -ErrorAction SilentlyContinue } }
    if ((Test-Path -LiteralPath $MenuDir) -and -not (Get-ChildItem -LiteralPath $MenuDir -Force -ErrorAction SilentlyContinue)) { Remove-Item -LiteralPath $MenuDir -Force -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $AppDir) { Remove-Item -LiteralPath $AppDir -Recurse -Force -ErrorAction SilentlyContinue }
    Write-Host 'S7R-d taskbar badge removed (scheduled task, autostart, shortcuts, files and settings).' -ForegroundColor Green
    return
}

if ($Install) {
    Stop-Badge
    New-Item -ItemType Directory -Force -Path $AppDir | Out-Null
    Copy-Item -LiteralPath $PSCommandPath -Destination $AppPs1 -Force
    $icoSrc = Join-Path (Split-Path -Parent $PSScriptRoot) 'Icons\S7Rd-App.ico'
    if (-not (Test-Path -LiteralPath $icoSrc)) { $icoSrc = Join-Path $PSScriptRoot 'Icons\S7Rd-App.ico' }
    if (Test-Path -LiteralPath $icoSrc) { Copy-Item -LiteralPath $icoSrc -Destination (Join-Path $AppDir 'S7Rd-App.ico') -Force }
    $csSrc = Join-Path $PSScriptRoot 'S7Rd-Launcher.cs'
    if (Test-Path -LiteralPath $csSrc) { Copy-Item -LiteralPath $csSrc -Destination (Join-Path $AppDir 'S7Rd-Launcher.cs') -Force }
    Write-BadgeLog ('Install v8.2 from ' + $PSCommandPath)
    Install-Launcher
    Set-RunKeyBackup
    if (Register-BadgeTask) {
        $how = 'permanent: scheduled task "' + $TaskName + '" starts it at sign-in and brings it back within 5 minutes'
    } else {
        $how = 'starts at every sign-in (Run key); scheduled task failed: ' + $script:TaskError
    }
    New-OptionsShortcut
    if ($NoStart) {
        Write-Host ('S7R-d taskbar badge installed (' + $how + ').') -ForegroundColor Green
        return
    }
    Start-BadgeProcess
    Write-Host ('S7R-d taskbar badge installed and started (' + $how + ').') -ForegroundColor Green
    Write-Host 'Options: double-click the badge, or Start menu > S7R-d > "S7R-d Taskbar Badge Options".' -ForegroundColor DarkGray
    Write-Host 'Remove completely: -Uninstall' -ForegroundColor DarkGray
    return
}

if ($Show -and (Test-Path -LiteralPath $AppPs1) -and ($PSCommandPath -ieq $AppPs1)) {
    $shown = $false
    try { $ev = [System.Threading.EventWaitHandle]::OpenExisting('Local\S7Rd-TaskbarBadge-Show'); [void]$ev.Set(); $shown = $true } catch { }
    if (-not $shown) {
        $t = Get-BadgeTask
        if ($t -and $t.State -ne 'Disabled') {
            try { Start-ScheduledTask -InputObject $t -ErrorAction Stop; return } catch { }
        }
    } else { return }
    # no task (or disabled): fall through and run the badge in this process
}

# =====================================================================  RUN MODE
$createdNew = $false
$mutex = New-Object System.Threading.Mutex($true, 'Local\S7Rd-TaskbarBadge', [ref]$createdNew)
if (-not $createdNew) {
    if ($Options) {
        try { $evt = [System.Threading.EventWaitHandle]::OpenExisting('Local\S7Rd-TaskbarBadge-Options'); [void]$evt.Set() } catch { }
    } elseif ($Show) {
        try { $evt = [System.Threading.EventWaitHandle]::OpenExisting('Local\S7Rd-TaskbarBadge-Show'); [void]$evt.Set() } catch { }
    }
    return
}
$script:optEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\S7Rd-TaskbarBadge-Options')
$script:showEvent = New-Object System.Threading.EventWaitHandle($false, [System.Threading.EventResetMode]::AutoReset, 'Local\S7Rd-TaskbarBadge-Show')
$script:userHidden = $false

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Xaml
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

Add-Type @"
using System;
using System.Runtime.InteropServices;
public static class S7Win {
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool SetProcessDpiAwarenessContext(IntPtr value);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr FindWindow(string cls, string name);
    [DllImport("shell32.dll")] public static extern int SHQueryUserNotificationState(out int state);
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int left, top, right, bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct APPBARDATA {
        public int cbSize; public IntPtr hWnd; public uint uCallbackMessage; public uint uEdge; public RECT rc; public IntPtr lParam;
    }
    [DllImport("shell32.dll")] public static extern UIntPtr SHAppBarMessage(uint msg, ref APPBARDATA d);
    // {left, top, right, bottom, edge} of the primary taskbar, or null
    public static int[] Taskbar() {
        APPBARDATA d = new APPBARDATA();
        d.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        UIntPtr r = SHAppBarMessage(5, ref d);   // ABM_GETTASKBARPOS
        if (r == UIntPtr.Zero) return null;
        return new int[] { d.rc.left, d.rc.top, d.rc.right, d.rc.bottom, (int)d.uEdge };
    }
    public static bool TaskbarAutoHide() {
        APPBARDATA d = new APPBARDATA();
        d.cbSize = Marshal.SizeOf(typeof(APPBARDATA));
        UIntPtr r = SHAppBarMessage(4, ref d);   // ABM_GETSTATE
        return (((int)r) & 1) != 0;
    }
    public static IntPtr TrayWindow() { return FindWindow("Shell_TrayWnd", null); }
    // 1 = normal; 2 busy, 3 full-screen D3D, 4 presentation mode
    public static int Quns() { int s; if (SHQueryUserNotificationState(out s) != 0) return 1; return s; }

    [DllImport("kernel32.dll")] static extern bool GetSystemTimes(out long idle, out long kernel, out long user);
    static long pi = 0, pk = 0, pu = 0; static bool primed = false;
    public static int Cpu() {
        long i, k, u;
        if (!GetSystemTimes(out i, out k, out u)) return 0;
        long di = i - pi, dk = k - pk, du = u - pu;
        pi = i; pk = k; pu = u;
        if (!primed) { primed = true; return 0; }
        long tot = dk + du;
        if (tot <= 0) return 0;
        long v = (tot - di) * 100 / tot;
        if (v < 0) v = 0; if (v > 100) v = 100;
        return (int)v;
    }
    [StructLayout(LayoutKind.Sequential)] public struct MEMORYSTATUSEX {
        public uint dwLength; public uint dwMemoryLoad; public ulong ullTotalPhys; public ulong ullAvailPhys;
        public ulong ullTotalPageFile; public ulong ullAvailPageFile; public ulong ullTotalVirtual; public ulong ullAvailVirtual; public ulong ullAvailExtendedVirtual;
    }
    [DllImport("kernel32.dll")] static extern bool GlobalMemoryStatusEx(ref MEMORYSTATUSEX m);
    public static int Ram() {
        MEMORYSTATUSEX m = new MEMORYSTATUSEX();
        m.dwLength = (uint)Marshal.SizeOf(typeof(MEMORYSTATUSEX));
        if (!GlobalMemoryStatusEx(ref m)) return 0;
        return (int)m.dwMemoryLoad;
    }
}
"@

Add-Type @"
using System;
using System.Runtime.InteropServices;
[StructLayout(LayoutKind.Sequential)] public struct S7WRect { public int L, T, R, B; }
[ComImport, Guid("B92B56A9-8B55-4E14-9A89-0199BBB6F93B"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
public interface IS7DesktopWallpaper {
    void SetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID, [MarshalAs(UnmanagedType.LPWStr)] string wallpaper);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetWallpaper([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    [return: MarshalAs(UnmanagedType.LPWStr)] string GetMonitorDevicePathAt(uint monitorIndex);
    uint GetMonitorDevicePathCount();
    S7WRect GetMonitorRECT([MarshalAs(UnmanagedType.LPWStr)] string monitorID);
    void SetBackgroundColor(uint color);
    uint GetBackgroundColor();
    void SetPosition(int position);
    int GetPosition();
    void SetSlideshow(IntPtr items);
    IntPtr GetSlideshow();
    void SetSlideshowOptions(int options, uint slideshowTick);
    void GetSlideshowOptions(out int options, out uint slideshowTick);
    void AdvanceSlideshow([MarshalAs(UnmanagedType.LPWStr)] string monitorID, int direction);
    int GetStatus();
    void Enable([MarshalAs(UnmanagedType.Bool)] bool enable);
}
[ComImport, Guid("C2CF3110-460E-4fc1-B9D0-8A1C0C9CC4BD")] public class S7DesktopWallpaperCo { }
public static class S7Quick {
    static IS7DesktopWallpaper Dw() { return (IS7DesktopWallpaper)new S7DesktopWallpaperCo(); }
    // true when a Windows slideshow is running and was advanced
    public static bool NextSlide() {
        var w = Dw();
        try { if ((w.GetStatus() & 2) == 0) return false; w.AdvanceSlideshow(null, 0); return true; }
        finally { Marshal.ReleaseComObject(w); }
    }
    public static void SetWallpaper(string path) {
        var w = Dw();
        try { w.SetWallpaper(null, path); } finally { Marshal.ReleaseComObject(w); }
    }
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr SendMessageTimeout(IntPtr h, uint msg, UIntPtr w, string l, uint flags, uint timeout, out UIntPtr result);
    public static void BroadcastSetting(string area) {
        UIntPtr r; SendMessageTimeout((IntPtr)0xFFFF, 0x1A, UIntPtr.Zero, area, 2, 200, out r);
    }
    [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    [DllImport("user32.dll")] public static extern bool UnregisterHotKey(IntPtr h, int id);
}
"@

# per-monitor DPI (Windows 10 1703+), falls back to system DPI
try { if (-not [S7Win]::SetProcessDpiAwarenessContext([IntPtr](-4))) { [void][S7Win]::SetProcessDPIAware() } } catch { try { [void][S7Win]::SetProcessDPIAware() } catch { } }

# ------------------------------------------------------------------ settings
$script:Defaults = [ordered]@{
    Style = 'BoltText'; Finish = '3D'; Text = 'S7R-d'; FontSize = 17
    Color = 'Accent'; CustomHex = '#B57CFF'; Opacity = 100
    Glow = $true; GlowStrength = 60
    Animation = 'All'
    Position = 'Start'; OffsetX = 14; OffsetY = 0
    Metrics = 'Off'
    AutoContrast = $true; HideFullscreen = $true; ClickThrough = $false; Tooltip = $true
    AutoNight = $false; NightFrom = 19; NightTo = 7; Hotkeys = $true
}
$script:S = @{}
foreach ($k in $script:Defaults.Keys) { $script:S[$k] = $script:Defaults[$k] }
if (Test-Path -LiteralPath $SettingsFile) {
    try {
        $j = Get-Content -Raw -LiteralPath $SettingsFile | ConvertFrom-Json
        foreach ($k in @($script:Defaults.Keys)) {
            if ($null -ne $j.$k) { $script:S[$k] = $j.$k }
        }
    } catch { }
}
if ($Text) { $script:S['Text'] = $Text }
if ($ClickThrough) { $script:S['ClickThrough'] = $true }
if ($NoGlint) { $script:S['Animation'] = 'Pulse' }

function Save-Settings {
    try {
        New-Item -ItemType Directory -Force -Path $AppDir | Out-Null
        $o = [ordered]@{}
        foreach ($k in $script:Defaults.Keys) { $o[$k] = $script:S[$k] }
        ($o | ConvertTo-Json) | Set-Content -LiteralPath $SettingsFile -Encoding UTF8
    } catch { }
}

# ------------------------------------------------------------------ colour helpers
function Get-WinAccent {
    try {
        $v = (Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\DWM' -Name AccentColor -ErrorAction Stop).AccentColor
        $u = [BitConverter]::ToUInt32([BitConverter]::GetBytes([int]$v), 0)
        return @([int]($u -band 255), [int](($u -shr 8) -band 255), [int](($u -shr 16) -band 255))
    } catch { return @(138, 43, 226) }
}
function Test-LightTaskbar {
    try {
        $p = Get-ItemProperty -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' -ErrorAction Stop
        $accentBar = ($p.ColorPrevalence -eq 1)
        return (($p.SystemUsesLightTheme -eq 1) -and (-not $accentBar))
    } catch { return $false }
}
function Convert-Hex([string]$hex) {
    $h = $hex.Trim().TrimStart('#')
    if ($h.Length -ne 6 -or $h -notmatch '^[0-9A-Fa-f]{6}$') { return $null }
    return @([Convert]::ToInt32($h.Substring(0, 2), 16), [Convert]::ToInt32($h.Substring(2, 2), 16), [Convert]::ToInt32($h.Substring(4, 2), 16))
}
function Mix([int[]]$a, [int[]]$b, [double]$t) {
    return @([int]($a[0] + ($b[0] - $a[0]) * $t), [int]($a[1] + ($b[1] - $a[1]) * $t), [int]($a[2] + ($b[2] - $a[2]) * $t))
}
function New-Col([int[]]$c, [int]$a = 255) { return [System.Windows.Media.Color]::FromArgb($a, $c[0], $c[1], $c[2]) }
function New-Solid([int[]]$c, [int]$a = 255) {
    $b = New-Object System.Windows.Media.SolidColorBrush (New-Col $c $a)
    return $b
}

# ------------------------------------------------------------------ badge window
$badgeXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        ShowInTaskbar="False" Topmost="True" ResizeMode="NoResize" ShowActivated="False"
        SizeToContent="WidthAndHeight" UseLayoutRounding="True" SnapsToDevicePixels="True"
        Title="S7R-d Taskbar Badge">
  <Grid x:Name="Root" Background="#01000000">
    <Border x:Name="Plate" Margin="4,3,4,3" CornerRadius="15" BorderThickness="1" Visibility="Collapsed"/>
    <Grid x:Name="Stage" VerticalAlignment="Center" Margin="14,6,14,6">
      <Grid.Effect>
        <DropShadowEffect x:Name="Fx" Color="#FF9A5CFF" BlurRadius="12" ShadowDepth="0" Opacity="0.6"/>
      </Grid.Effect>
      <Grid x:Name="DepthHost" IsHitTestVisible="False"/>
      <StackPanel x:Name="Content" Orientation="Horizontal" VerticalAlignment="Center">
        <Viewbox x:Name="BoltBox" Height="24" Margin="0,0,7,0" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
          <Canvas Width="14" Height="22">
            <Path x:Name="Bolt" Data="M 9,0 L 1,12 L 6,12 L 3.5,22 L 13,8 L 7.5,8 Z" StrokeLineJoin="Round"/>
          </Canvas>
        </Viewbox>
        <StackPanel Orientation="Vertical" VerticalAlignment="Center">
          <TextBlock x:Name="Label" FontFamily="Segoe UI Variable Display, Segoe UI" FontWeight="Bold" FontSize="17"/>
          <TextBlock x:Name="Metric" FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="10" Margin="1,-1,0,0" Visibility="Collapsed"/>
        </StackPanel>
      </StackPanel>
    </Grid>
  </Grid>
</Window>
'@

$script:win = [System.Windows.Markup.XamlReader]::Parse($badgeXaml)
$script:ui = @{}
foreach ($n in 'Root', 'Plate', 'Stage', 'DepthHost', 'Content', 'Fx', 'BoltBox', 'Bolt', 'Label', 'Metric') { $script:ui[$n] = $script:win.FindName($n) }

# one shared transform: the front bolt and every extrusion layer flip together (3D flip animation)
$script:flip = New-Object System.Windows.Media.ScaleTransform(1, 1)
$script:ui.BoltBox.RenderTransform = $script:flip

# extrusion layer: same layout as the front face, drawn darker and offset down-right
$depthXaml = @'
<StackPanel xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Orientation="Horizontal" VerticalAlignment="Center">
  <Viewbox Height="24" Margin="0,0,7,0" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
    <Canvas Width="14" Height="22"><Path Data="M 9,0 L 1,12 L 6,12 L 3.5,22 L 13,8 L 7.5,8 Z" StrokeLineJoin="Round"/></Canvas>
  </Viewbox>
  <StackPanel Orientation="Vertical" VerticalAlignment="Center">
    <TextBlock FontFamily="Segoe UI Variable Display, Segoe UI" FontWeight="Bold" FontSize="17"/>
    <TextBlock FontFamily="Segoe UI Variable Text, Segoe UI" FontSize="10" Margin="1,-1,0,0" Visibility="Collapsed" Foreground="Transparent"/>
  </StackPanel>
</StackPanel>
'@
$script:depth = @()

function Update-Depth([int[]]$col, [bool]$on) {
    $ui = $script:ui
    $host_ = $ui.DepthHost
    if (-not $on) { $host_.Children.Clear(); $script:depth = @(); return }
    $n = 5
    if ($script:depth.Count -ne $n) {
        $host_.Children.Clear(); $script:depth = @()
        for ($i = $n; $i -ge 1; $i--) {
            $l = [System.Windows.Markup.XamlReader]::Parse($depthXaml)
            [void]$host_.Children.Add($l)
            $script:depth += , @($i, $l)
        }
    }
    $k = [double]$script:S.FontSize / 17.0
    foreach ($d in $script:depth) {
        $i = $d[0]; $l = $d[1]
        $vb = $l.Children[0]; $tx = $l.Children[1].Children[0]; $mt = $l.Children[1].Children[1]
        $l.RenderTransform = New-Object System.Windows.Media.TranslateTransform((0.42 * $i * $k), (0.62 * $i * $k))
        $shade = Mix $col @(0, 0, 0) (0.38 + 0.09 * $i)
        $br = New-Solid $shade
        $vb.Child.Children[0].Fill = $br
        $vb.Height = $ui.BoltBox.Height; $vb.Margin = $ui.BoltBox.Margin; $vb.Visibility = $ui.BoltBox.Visibility
        $vb.RenderTransform = $script:flip
        $tx.Text = $ui.Label.Text; $tx.FontSize = $ui.Label.FontSize; $tx.Visibility = $ui.Label.Visibility; $tx.Foreground = $br
        $mt.FontSize = $ui.Metric.FontSize; $mt.Visibility = $ui.Metric.Visibility; $mt.Text = $ui.Metric.Text
    }
}

$script:tt = $null
$script:paused = $false
$script:lastRect = $null
$script:startEl = $null
$script:lastAccent = ''
$script:lastLight = $null
$script:pulseOn = $false

function Update-Look {
    $S = $script:S
    $ui = $script:ui
    $accent = Get-WinAccent
    $light = Test-LightTaskbar
    $script:lastAccent = ($accent -join ',')
    $script:lastLight = $light

    switch ($S.Color) {
        'Violet' { $glowC = @(138, 43, 226); $mainC = @(226, 200, 255) }
        'White'  { $glowC = @(181, 124, 255); $mainC = @(255, 255, 255) }
        'Custom' {
            $cc = Convert-Hex $S.CustomHex
            if (-not $cc) { $cc = @(181, 124, 255) }
            $glowC = $cc; $mainC = (Mix $cc @(255, 255, 255) 0.45)
        }
        default  { $glowC = $accent; $mainC = (Mix $accent @(255, 255, 255) 0.6) }
    }
    $hi = @(255, 255, 255)
    if ($S.AutoContrast -and $light) {
        $mainC = (Mix $glowC @(0, 0, 0) 0.55)
        $hi = (Mix $glowC @(255, 255, 255) 0.25)
        $glowAlpha = 0.45
    } else { $glowAlpha = 1.0 }

    $finish = [string]$S.Finish
    if ($finish -notin @('3D', 'Glass', 'Chrome', 'Neon')) { $finish = '3D' }

    # text brush: soft gradient with a highlight band that the shimmer animation slides across
    $g = New-Object System.Windows.Media.LinearGradientBrush
    $g.StartPoint = New-Object System.Windows.Point(0, 0)
    $g.EndPoint = New-Object System.Windows.Point(1, 0)
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $mainC), 0.0)))
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $mainC), 0.40)))
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $hi), 0.50)))
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $mainC), 0.60)))
    [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $mainC), 1.0)))
    $script:tt = New-Object System.Windows.Media.TranslateTransform(-1.5, 0)
    $g.RelativeTransform = $script:tt
    if ($finish -eq 'Chrome') {
        # polished metal: bright top, dark horizon line, coloured bounce light at the bottom
        $g = New-Object System.Windows.Media.LinearGradientBrush
        $g.StartPoint = New-Object System.Windows.Point(0, 0)
        $g.EndPoint = New-Object System.Windows.Point(0, 1)
        foreach ($st in @(@($hi, 0.0), @((Mix $mainC @(255, 255, 255) 0.5), 0.38), @((Mix $glowC @(0, 0, 0) 0.45), 0.52), @($mainC, 0.72), @((Mix $hi $glowC 0.3), 1.0))) {
            [void]$g.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $st[0]), $st[1])))
        }
        $script:tt = $null
    }
    $ui.Label.Foreground = $g

    # bolt brush: vertical white -> colour
    $bg = New-Object System.Windows.Media.LinearGradientBrush
    $bg.StartPoint = New-Object System.Windows.Point(0, 0)
    $bg.EndPoint = New-Object System.Windows.Point(0, 1)
    [void]$bg.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $hi), 0.0)))
    [void]$bg.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $mainC), 1.0)))
    $ui.Bolt.Fill = $bg
    if ($finish -eq 'Chrome') { $ui.Bolt.Fill = $g }
    if ($finish -eq 'Neon') {
        # neon tube: bright core with a thin coloured rim
        $ui.Bolt.Stroke = (New-Solid $glowC); $ui.Bolt.StrokeThickness = 0.9
    } else { $ui.Bolt.Stroke = $null; $ui.Bolt.StrokeThickness = 0 }
    $ui.Metric.Foreground = (New-Solid (Mix $mainC @(255, 255, 255) 0.1) 215)

    $ui.Label.Text = [string]$S.Text
    $ui.Label.FontSize = [double]$S.FontSize
    $ui.BoltBox.Height = [Math]::Round([double]$S.FontSize * 1.42)
    $ui.Metric.FontSize = [Math]::Max(9, [Math]::Round([double]$S.FontSize * 0.6))

    switch ($S.Style) {
        'TextOnly' { $ui.BoltBox.Visibility = 'Collapsed'; $ui.Label.Visibility = 'Visible' }
        'BoltOnly' { $ui.BoltBox.Visibility = 'Visible'; $ui.Label.Visibility = 'Collapsed'; $ui.BoltBox.Margin = '0,0,0,0' }
        default    { $ui.BoltBox.Visibility = 'Visible'; $ui.Label.Visibility = 'Visible'; $ui.BoltBox.Margin = '0,0,7,0' }
    }
    if ($S.Metrics -ne 'Off') { $ui.Metric.Visibility = 'Visible' }
    elseif ($S.Style -eq 'Tagline') {
        $ui.Metric.Visibility = 'Visible'; $ui.Metric.Text = 'BUILT DIFFERENT'
        $ui.Metric.FontSize = [Math]::Max(7, [Math]::Round([double]$S.FontSize * 0.44))
    } else { $ui.Metric.Visibility = 'Collapsed' }

    # finish: extrusion layers (3D, Glass, Chrome) and the frosted glass plate
    Update-Depth $glowC ($finish -ne 'Neon')
    if ($finish -eq 'Glass') {
        $pl = New-Object System.Windows.Media.LinearGradientBrush
        $pl.StartPoint = New-Object System.Windows.Point(0, 0)
        $pl.EndPoint = New-Object System.Windows.Point(0, 1)
        [void]$pl.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col (Mix $glowC @(255, 255, 255) 0.55) 92), 0.0)))
        [void]$pl.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $glowC 46), 0.5)))
        [void]$pl.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col (Mix $glowC @(0, 0, 0) 0.6) 120), 1.0)))
        $ui.Plate.Background = $pl
        $rim = New-Object System.Windows.Media.LinearGradientBrush
        $rim.StartPoint = New-Object System.Windows.Point(0, 0)
        $rim.EndPoint = New-Object System.Windows.Point(0, 1)
        [void]$rim.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col @(255, 255, 255) 150), 0.0)))
        [void]$rim.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $glowC 90), 0.6)))
        [void]$rim.GradientStops.Add((New-Object System.Windows.Media.GradientStop((New-Col $glowC 30), 1.0)))
        $ui.Plate.BorderBrush = $rim
        $ui.Plate.Visibility = 'Visible'
    } else { $ui.Plate.Visibility = 'Collapsed' }

    # glow
    $fx = $ui.Fx
    $fx.BeginAnimation([System.Windows.Media.Effects.DropShadowEffect]::BlurRadiusProperty, $null)
    if ($S.Glow) {
        $str = [double]$S.GlowStrength / 100.0
        $fx.Color = New-Col $glowC
        $fx.Opacity = [Math]::Min(1.0, (0.25 + 0.75 * $str) * $glowAlpha)
        $fx.BlurRadius = 5 + 16 * $str
        $ui.Stage.Effect = $fx
    } else {
        $ui.Stage.Effect = $null
    }

    $script:win.Opacity = [Math]::Max(0.3, [Math]::Min(1.0, [double]$S.Opacity / 100.0))

    # tooltip
    if ($S.Tooltip) {
        if (-not $script:tip) { $script:tip = New-Object System.Windows.Controls.ToolTip }
        $script:win.ToolTip = $script:tip
    } else { $script:win.ToolTip = $null }

    # click-through: set / clear WS_EX_TRANSPARENT on the live window
    if ($script:hwnd) {
        $ex = [S7Win]::GetWindowLong($script:hwnd, -20)
        if ($S.ClickThrough) { $ex = $ex -bor 0x20 } else { $ex = $ex -band (-bnot 0x20) }
        [void][S7Win]::SetWindowLong($script:hwnd, -20, $ex)
    }
    Start-Animations
    $script:lastRect = $null
    if ($script:hwnd) { Update-Placement }
}

function Start-Animations {
    $S = $script:S
    $fx = $script:ui.Fx
    $fx.BeginAnimation([System.Windows.Media.Effects.DropShadowEffect]::BlurRadiusProperty, $null)
    $script:ui.Bolt.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $null)
    $script:flip.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $null)
    if ($script:paused -or $S.Animation -eq 'None') { return }
    if (($S.Animation -in @('All', 'Both', 'Pulse')) -and $S.Glow) {
        try {
            $base = 5 + 16 * ([double]$S.GlowStrength / 100.0)
            $a = New-Object System.Windows.Media.Animation.DoubleAnimation(($base * 0.55), ($base * 1.35), [TimeSpan]::FromSeconds(1.7))
            $a.AutoReverse = $true
            $a.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
            $fx.BeginAnimation([System.Windows.Media.Effects.DropShadowEffect]::BlurRadiusProperty, $a)
        } catch { }
    }
    if ($S.Animation -in @('All', 'Both', 'Pulse')) {
        try {
            $b = New-Object System.Windows.Media.Animation.DoubleAnimation(0.72, 1.0, [TimeSpan]::FromSeconds(1.2))
            $b.AutoReverse = $true
            $b.RepeatBehavior = [System.Windows.Media.Animation.RepeatBehavior]::Forever
            $script:ui.Bolt.BeginAnimation([System.Windows.UIElement]::OpacityProperty, $b)
        } catch { }
    }
    Invoke-Sweep
}

function Invoke-Sweep {
    if ($script:paused) { return }
    $an = $script:S.Animation
    if (($an -in @('All', 'Both', 'Shimmer')) -and $script:tt) {
        try {
            $sw = New-Object System.Windows.Media.Animation.DoubleAnimation(-1.5, 1.5, [TimeSpan]::FromMilliseconds(1300))
            $sw.EasingFunction = New-Object System.Windows.Media.Animation.QuadraticEase
            $script:tt.BeginAnimation([System.Windows.Media.TranslateTransform]::XProperty, $sw)
        } catch { }
    }
    if ($an -in @('All', 'Flip')) {
        # 3D coin flip of the bolt around its vertical axis
        try {
            $fl = New-Object System.Windows.Media.Animation.DoubleAnimation(1.0, -1.0, [TimeSpan]::FromMilliseconds(420))
            $fl.AutoReverse = $true
            $fl.EasingFunction = New-Object System.Windows.Media.Animation.SineEase
            $script:flip.BeginAnimation([System.Windows.Media.ScaleTransform]::ScaleXProperty, $fl)
        } catch { }
    }
}

# ------------------------------------------------------------------ placement
function Get-StartButtonRect {
    try {
        $h = [S7Win]::TrayWindow()
        if ($h -eq [IntPtr]::Zero) { return $null }
        if (-not $script:startEl) {
            $root = [System.Windows.Automation.AutomationElement]::FromHandle($h)
            $cond = New-Object System.Windows.Automation.PropertyCondition([System.Windows.Automation.AutomationElement]::AutomationIdProperty, 'StartButton')
            $script:startEl = $root.FindFirst([System.Windows.Automation.TreeScope]::Descendants, $cond)
            if (-not $script:startEl) { return $null }
        }
        $r = $script:startEl.Current.BoundingRectangle
        if ($r.IsEmpty -or $r.Width -lt 4) { $script:startEl = $null; return $null }
        return $r
    } catch { $script:startEl = $null; return $null }
}

function Update-Placement {
    $w = $script:win
    if (-not $script:hwnd) { return }
    $src = [System.Windows.PresentationSource]::FromVisual($w)
    if (-not $src) { return }
    $scale = $src.CompositionTarget.TransformToDevice.M11
    $pw = [int][Math]::Ceiling($w.ActualWidth * $scale)
    $ph = [int][Math]::Ceiling($w.ActualHeight * $scale)
    if ($pw -lt 4 -or $ph -lt 4) { return }

    $tb = [S7Win]::Taskbar()
    if (-not $tb) {
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $tb = @($b.Left, $wa.Bottom, $b.Right, $b.Bottom, 3)
    }
    $thick = [Math]::Abs($tb[3] - $tb[1])
    if (($tb[4] -eq 1 -or $tb[4] -eq 3) -and $thick -lt 12) { return }
    $edge = $tb[4]
    $S = $script:S
    $offx = [int]([double]$S.OffsetX * $scale)
    $offy = [int]([double]$S.OffsetY * $scale)

    if ($edge -eq 0 -or $edge -eq 2) {                 # vertical taskbar: top, centred
        $x = $tb[0] + [int](([Math]::Abs($tb[2] - $tb[0]) - $pw) / 2) + $offy
        $y = $tb[1] + $offx
    } else {
        $x = $tb[0] + $offx
        $y = $tb[1] + [int](($thick - $ph) / 2) + $offy
        if ($S.Position -eq 'Right') {
            $x = $tb[2] - [int](380 * $scale) - $pw - $offx
        } elseif ($S.Position -eq 'Start') {
            $sr = Get-StartButtonRect
            if ($sr) {
                $cand = [int]($sr.Left) - $pw - [int](4 * $scale) - $offx
                if ($cand -gt ($tb[0] + [int](8 * $scale))) { $x = $cand }
            }
        }
    }
    $rect = "$x,$y,$pw,$ph"
    if ($rect -ne $script:lastRect) {
        $script:lastRect = $rect
        # SWP_NOACTIVATE 0x10 | SWP_SHOWWINDOW 0x40 ; HWND_TOPMOST = -1
        [void][S7Win]::SetWindowPos($script:hwnd, [IntPtr](-1), $x, $y, $pw, $ph, 0x50)
    } else {
        # keep above the taskbar without moving: NOMOVE 2 | NOSIZE 1 | NOACTIVATE 0x10 | SHOWWINDOW 0x40
        [void][S7Win]::SetWindowPos($script:hwnd, [IntPtr](-1), 0, 0, 0, 0, 0x53)
    }
}

function Update-Metrics {
    $S = $script:S
    $cpu = [S7Win]::Cpu(); $ram = [S7Win]::Ram()
    if ($S.Metrics -eq 'CPU') { $script:ui.Metric.Text = ('CPU ' + $cpu + '%') }
    elseif ($S.Metrics -eq 'CPU+RAM') { $script:ui.Metric.Text = ('CPU ' + $cpu + '%  RAM ' + $ram + '%') }
    elseif ($S.Metrics -eq 'Clock') { $script:ui.Metric.Text = (Get-Date -Format 'HH:mm  ddd d MMM') }
    foreach ($d in $script:depth) { $d[1].Children[1].Children[1].Text = $script:ui.Metric.Text }
    if ($script:tip) {
        $script:tip.Content = ('S7R-d  |  BUILT DIFFERENT' + "`n" + 'CPU ' + $cpu + '%   RAM ' + $ram + '%' + "`n" + (Get-Date -Format 'ddd d MMM  HH:mm') + "`n" + 'Double-click: options   Right-click: menu')
    }
}

# ------------------------------------------------------------------ quick actions
$WallFolder = Join-Path $env:SystemRoot 'Resources\Themes\S7Rd\Wallpapers'
$StudioPs1  = Join-Path $env:ProgramData 'S7Rd\Installer\S7Rd-Studio.ps1'
$PersKey    = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize'

function Invoke-NextWallpaper {
    # the running Windows slideshow when there is one, otherwise the next picture in the S7R-d folder
    try { if ([S7Quick]::NextSlide()) { return } } catch { Write-BadgeLog ('Next slide: ' + $_.Exception.Message) }
    $pics = @(Get-ChildItem -LiteralPath $WallFolder -File -ErrorAction SilentlyContinue |
        Where-Object { $_.Extension -match '^\.(jpe?g|png|bmp)$' -and $_.BaseName -notmatch 'lock|login|logon' } | Sort-Object Name)
    if ($pics.Count -eq 0) { return }
    $cur = [string](Get-ItemProperty -Path 'HKCU:\Control Panel\Desktop' -Name WallPaper -ErrorAction SilentlyContinue).WallPaper
    $i = -1
    for ($k = 0; $k -lt $pics.Count; $k++) { if ($pics[$k].FullName -ieq $cur) { $i = $k; break } }
    $next = $pics[($i + 1) % $pics.Count].FullName
    try { [S7Quick]::SetWallpaper($next) } catch { Write-BadgeLog ('Set wallpaper: ' + $_.Exception.Message) }
}

function Test-LightMode {
    return ([int](Get-ItemProperty -Path $PersKey -Name AppsUseLightTheme -ErrorAction SilentlyContinue).AppsUseLightTheme -eq 1)
}

function Set-LightMode([bool]$Light) {
    $v = [int]$Light
    Set-ItemProperty -Path $PersKey -Name AppsUseLightTheme -Value $v -Type DWord -ErrorAction SilentlyContinue
    Set-ItemProperty -Path $PersKey -Name SystemUsesLightTheme -Value $v -Type DWord -ErrorAction SilentlyContinue
    try { [S7Quick]::BroadcastSetting('ImmersiveColorSet') } catch { }
}

function Test-NightNow {
    $h = (Get-Date).Hour; $a = [int]$script:S.NightFrom; $b = [int]$script:S.NightTo
    if ($a -le $b) { return ($h -ge $a -and $h -lt $b) }
    return ($h -ge $a -or $h -lt $b)
}

function Update-AutoNight([bool]$Force) {
    # switches only when night starts or ends, so a manual change in between is respected
    if (-not $script:S.AutoNight) { $script:lastNight = $null; return }
    $n = Test-NightNow
    if ($Force -or $n -ne $script:lastNight) {
        $script:lastNight = $n
        if ((Test-LightMode) -eq $n) { Set-LightMode (-not $n) }
    }
}

function Start-S7Script([string]$Ps1) {
    if (-not (Test-Path -LiteralPath $Ps1)) { return }
    if (Test-Path -LiteralPath $Launcher) { Start-Process -FilePath $Launcher -ArgumentList ('"' + $Ps1 + '"') }
    else { Start-Process -FilePath $HostExe -WindowStyle Hidden -ArgumentList ('-NoProfile -STA -WindowStyle Hidden -ExecutionPolicy Bypass -File "' + $Ps1 + '"') }
}

# Ctrl+Alt+W next wallpaper, Ctrl+Alt+D dark/light, Ctrl+Alt+S Studio
$script:HotkeyMap = @{ 1 = 0x57; 2 = 0x44; 3 = 0x53 }
function Register-Hotkeys {
    if (-not $script:hwnd) { return }
    foreach ($id in $script:HotkeyMap.Keys) { [void][S7Quick]::UnregisterHotKey($script:hwnd, $id) }
    if (-not $script:S.Hotkeys) { return }
    $bad = @()
    foreach ($id in $script:HotkeyMap.Keys) {
        if (-not [S7Quick]::RegisterHotKey($script:hwnd, $id, 0x4003, [uint32]$script:HotkeyMap[$id])) { $bad += $id }
    }
    if ($bad.Count) { Write-BadgeLog ('Shortcut(s) already used by another app: ' + ($bad -join ',')) }
}
function Invoke-Hotkey([int]$Id) {
    switch ($Id) {
        1 { Invoke-NextWallpaper }
        2 { Set-LightMode (-not (Test-LightMode)) }
        3 { Start-S7Script $StudioPs1 }
    }
}

# ------------------------------------------------------------------ context menu
$menu = New-Object System.Windows.Controls.ContextMenu
$miTitle = New-Object System.Windows.Controls.MenuItem; $miTitle.Header = 'S7R-d  BUILT DIFFERENT'; $miTitle.IsEnabled = $false
$miOpt = New-Object System.Windows.Controls.MenuItem; $miOpt.Header = 'Options...'
$miOpt.Add_Click({ Show-Options })
$miPause = New-Object System.Windows.Controls.MenuItem; $miPause.Header = 'Pause animation'; $miPause.IsCheckable = $true
$miPause.Add_Click({ $script:paused = [bool]$this.IsChecked; Start-Animations })
$miMet = New-Object System.Windows.Controls.MenuItem; $miMet.Header = 'Show live CPU / RAM'; $miMet.IsCheckable = $true
$miMet.Add_Click({
    if ($this.IsChecked) { $script:S.Metrics = 'CPU+RAM' } else { $script:S.Metrics = 'Off' }
    Save-Settings; Update-Look; Update-Metrics
})
$miLook = New-Object System.Windows.Controls.MenuItem; $miLook.Header = 'Look'
$script:lookItems = @()
foreach ($pair in @(@('3D', 'Extruded 3D'), @('Glass', 'Glass pill'), @('Chrome', 'Chrome'), @('Neon', 'Neon (flat glow)'))) {
    $mi = New-Object System.Windows.Controls.MenuItem; $mi.Header = $pair[1]; $mi.Tag = $pair[0]; $mi.IsCheckable = $true
    $mi.Add_Click({ $script:S.Finish = [string]$this.Tag; Save-Settings; Update-Look; Update-Metrics })
    [void]$miLook.Items.Add($mi); $script:lookItems += $mi
}
$miQuick = New-Object System.Windows.Controls.MenuItem; $miQuick.Header = 'Quick actions'
$qNext = New-Object System.Windows.Controls.MenuItem; $qNext.Header = 'Next wallpaper'; $qNext.InputGestureText = 'Ctrl+Alt+W'
$qNext.Add_Click({ Invoke-NextWallpaper })
$qMode = New-Object System.Windows.Controls.MenuItem; $qMode.Header = 'Light mode'; $qMode.IsCheckable = $true; $qMode.InputGestureText = 'Ctrl+Alt+D'
$qMode.Add_Click({ Set-LightMode ([bool]$this.IsChecked) })
$qNight = New-Object System.Windows.Controls.MenuItem; $qNight.IsCheckable = $true
$qNight.Add_Click({ $script:S.AutoNight = [bool]$this.IsChecked; Save-Settings; Update-AutoNight $true })
$qStudio = New-Object System.Windows.Controls.MenuItem; $qStudio.Header = 'Open S7R-d Studio'; $qStudio.InputGestureText = 'Ctrl+Alt+S'
$qStudio.Add_Click({ Start-S7Script $StudioPs1 })
$qFolder = New-Object System.Windows.Controls.MenuItem; $qFolder.Header = 'Open wallpapers folder'
$qFolder.Add_Click({ if (Test-Path -LiteralPath $WallFolder) { Start-Process -FilePath (Join-Path $env:SystemRoot 'explorer.exe') -ArgumentList ('"' + $WallFolder + '"') } })
$qKeys = New-Object System.Windows.Controls.MenuItem; $qKeys.Header = 'Keyboard shortcuts'; $qKeys.IsCheckable = $true
$qKeys.Add_Click({ $script:S.Hotkeys = [bool]$this.IsChecked; Save-Settings; Register-Hotkeys })
foreach ($q in @($qNext, $qMode, $qNight, (New-Object System.Windows.Controls.Separator), $qStudio, $qFolder, (New-Object System.Windows.Controls.Separator), $qKeys)) { [void]$miQuick.Items.Add($q) }
$miExit = New-Object System.Windows.Controls.MenuItem; $miExit.Header = 'Hide until next sign-in'
$miExit.Add_Click({ $script:userHidden = $true; $script:win.Visibility = 'Hidden' })
[void]$menu.Items.Add($miTitle); [void]$menu.Items.Add($miQuick); [void]$menu.Items.Add($miOpt); [void]$menu.Items.Add($miLook); [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator))
[void]$menu.Items.Add($miPause); [void]$menu.Items.Add($miMet); [void]$menu.Items.Add((New-Object System.Windows.Controls.Separator)); [void]$menu.Items.Add($miExit)
$menu.Add_Opened({
    $miMet.IsChecked = ($script:S.Metrics -ne 'Off')
    $qMode.IsChecked = (Test-LightMode)
    $qNight.IsChecked = [bool]$script:S.AutoNight
    $qNight.Header = ('Auto dark at night ({0}:00 - {1}:00)' -f $script:S.NightFrom, $script:S.NightTo)
    $qKeys.IsChecked = [bool]$script:S.Hotkeys
    foreach ($mi in $script:lookItems) { $mi.IsChecked = ([string]$mi.Tag -eq [string]$script:S.Finish) }
})
$script:win.ContextMenu = $menu
$script:win.Add_MouseDoubleClick({ Show-Options })

# ------------------------------------------------------------------ options window
$optXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="S7R-d Taskbar Badge - Options" Width="520" SizeToContent="Height" ResizeMode="NoResize"
        WindowStartupLocation="CenterScreen" Background="#FFF5F1FC" FontFamily="Segoe UI" FontSize="13" UseLayoutRounding="True">
  <Grid>
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <Border Grid.Row="0" Padding="22,16,22,14">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="1,1">
          <GradientStop Color="#FF2A0E66" Offset="0"/><GradientStop Color="#FF6B2FD0" Offset="1"/>
        </LinearGradientBrush>
      </Border.Background>
      <StackPanel Orientation="Horizontal">
        <Viewbox Height="38" Margin="0,0,12,0">
          <Canvas Width="14" Height="22"><Path Data="M 9,0 L 1,12 L 6,12 L 3.5,22 L 13,8 L 7.5,8 Z" Fill="#FFEBD9FF"/></Canvas>
        </Viewbox>
        <StackPanel VerticalAlignment="Center">
          <TextBlock Text="S7R-d  Taskbar Badge" Foreground="White" FontSize="21" FontWeight="Bold"/>
          <TextBlock Text="B U I L T   D I F F E R E N T" Foreground="#FFC9A6FF" FontFamily="Consolas" FontSize="10.5" Margin="1,2,0,0"/>
        </StackPanel>
      </StackPanel>
    </Border>
    <StackPanel Grid.Row="1" Margin="22,14,22,18">
      <TextBlock Text="APPEARANCE" Foreground="#FF6B2FD0" FontWeight="Bold" FontSize="11"/>
      <Grid Margin="0,6,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="130"/><ColumnDefinition Width="*"/><ColumnDefinition Width="60"/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Text="Layout" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbStyle" Grid.Row="0" Grid.Column="1" Grid.ColumnSpan="2" Height="24">
          <ComboBoxItem Content="Bolt + text"/><ComboBoxItem Content="Text only"/><ComboBoxItem Content="Bolt only (chip)"/><ComboBoxItem Content="Bolt + text + BUILT DIFFERENT"/>
        </ComboBox>
        <TextBlock Grid.Row="6" Text="Look" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbFinish" Grid.Row="6" Grid.Column="1" Grid.ColumnSpan="2" Height="24">
          <ComboBoxItem Content="Extruded 3D"/><ComboBoxItem Content="Glass pill (3D on frosted glass)"/><ComboBoxItem Content="Chrome (polished 3D metal)"/><ComboBoxItem Content="Neon (flat glow)"/>
        </ComboBox>
        <TextBlock Grid.Row="1" Text="Text" VerticalAlignment="Center"/>
        <TextBox x:Name="tbText" Grid.Row="1" Grid.Column="1" Grid.ColumnSpan="2" Height="24" MaxLength="14" VerticalContentAlignment="Center"/>
        <TextBlock Grid.Row="2" Text="Size" VerticalAlignment="Center"/>
        <Slider x:Name="slSize" Grid.Row="2" Grid.Column="1" Minimum="12" Maximum="30" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
        <TextBlock x:Name="lbSize" Grid.Row="2" Grid.Column="2" Text="17" VerticalAlignment="Center" HorizontalAlignment="Right"/>
        <TextBlock Grid.Row="3" Text="Colour" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbColor" Grid.Row="3" Grid.Column="1" Height="24">
          <ComboBoxItem Content="Follow Windows accent"/><ComboBoxItem Content="S7R-d violet"/><ComboBoxItem Content="White"/><ComboBoxItem Content="Custom (hex)"/>
        </ComboBox>
        <TextBox x:Name="tbHex" Grid.Row="3" Grid.Column="2" Height="24" Margin="6,0,0,0" MaxLength="7" VerticalContentAlignment="Center" Text="#B57CFF"/>
        <TextBlock Grid.Row="4" Text="Opacity" VerticalAlignment="Center"/>
        <Slider x:Name="slOpacity" Grid.Row="4" Grid.Column="1" Minimum="40" Maximum="100" VerticalAlignment="Center"/>
        <TextBlock x:Name="lbOpacity" Grid.Row="4" Grid.Column="2" Text="100%" VerticalAlignment="Center" HorizontalAlignment="Right"/>
        <CheckBox x:Name="chGlow" Grid.Row="5" Content="Glow" VerticalAlignment="Center"/>
        <Slider x:Name="slGlow" Grid.Row="5" Grid.Column="1" Minimum="10" Maximum="100" VerticalAlignment="Center"/>
        <TextBlock x:Name="lbGlow" Grid.Row="5" Grid.Column="2" Text="60%" VerticalAlignment="Center" HorizontalAlignment="Right"/>
      </Grid>

      <TextBlock Text="MOTION AND POSITION" Foreground="#FF6B2FD0" FontWeight="Bold" FontSize="11" Margin="0,12,0,0"/>
      <Grid Margin="0,6,0,0">
        <Grid.ColumnDefinitions><ColumnDefinition Width="130"/><ColumnDefinition Width="*"/><ColumnDefinition Width="60"/></Grid.ColumnDefinitions>
        <Grid.RowDefinitions>
          <RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/><RowDefinition Height="32"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Text="Animation" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbAnim" Grid.Row="0" Grid.Column="1" Grid.ColumnSpan="2" Height="24">
          <ComboBoxItem Content="Everything (shimmer, pulse, 3D flip)"/><ComboBoxItem Content="Shimmer + pulse"/><ComboBoxItem Content="Shimmer only"/><ComboBoxItem Content="Pulse only"/><ComboBoxItem Content="3D flip only"/><ComboBoxItem Content="None (static)"/>
        </ComboBox>
        <TextBlock Grid.Row="1" Text="Position" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbPos" Grid.Row="1" Grid.Column="1" Grid.ColumnSpan="2" Height="24">
          <ComboBoxItem Content="Next to the Start button (follows it)"/><ComboBoxItem Content="Left edge of the taskbar"/><ComboBoxItem Content="Right side (before the tray)"/>
        </ComboBox>
        <TextBlock Grid.Row="2" Text="Horizontal offset" VerticalAlignment="Center"/>
        <Slider x:Name="slOffX" Grid.Row="2" Grid.Column="1" Minimum="-100" Maximum="600" VerticalAlignment="Center"/>
        <TextBlock x:Name="lbOffX" Grid.Row="2" Grid.Column="2" Text="14" VerticalAlignment="Center" HorizontalAlignment="Right"/>
        <TextBlock Grid.Row="3" Text="Vertical offset" VerticalAlignment="Center"/>
        <Slider x:Name="slOffY" Grid.Row="3" Grid.Column="1" Minimum="-20" Maximum="20" TickFrequency="1" IsSnapToTickEnabled="True" VerticalAlignment="Center"/>
        <TextBlock x:Name="lbOffY" Grid.Row="3" Grid.Column="2" Text="0" VerticalAlignment="Center" HorizontalAlignment="Right"/>
        <TextBlock Grid.Row="4" Text="Live info" VerticalAlignment="Center"/>
        <ComboBox x:Name="cbMet" Grid.Row="4" Grid.Column="1" Grid.ColumnSpan="2" Height="24">
          <ComboBoxItem Content="Off"/><ComboBoxItem Content="CPU"/><ComboBoxItem Content="CPU + RAM"/><ComboBoxItem Content="Clock and date"/>
        </ComboBox>
      </Grid>

      <TextBlock Text="BEHAVIOUR" Foreground="#FF6B2FD0" FontWeight="Bold" FontSize="11" Margin="0,12,0,4"/>
      <CheckBox x:Name="chContrast" Content="Adapt text to a light taskbar automatically" Margin="0,3,0,0"/>
      <CheckBox x:Name="chFull" Content="Hide while a full-screen app or game is running" Margin="0,5,0,0"/>
      <CheckBox x:Name="chTip" Content="Show tooltip with live CPU / RAM and time" Margin="0,5,0,0"/>
      <CheckBox x:Name="chThru" Content="Click-through (no menu; open options from the Start menu)" Margin="0,5,0,0"/>
      <CheckBox x:Name="chStart" Content="Keep on the taskbar permanently (start at sign-in, come back if closed)" Margin="0,5,0,0"/>

      <StackPanel Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,16,0,0">
        <Button x:Name="btReset" Content="Reset to defaults" Padding="14,5" Margin="0,0,8,0"/>
        <Button x:Name="btClose" Content="Close" Padding="26,5" IsDefault="True"/>
      </StackPanel>
    </StackPanel>
  </Grid>
</Window>
'@

$script:optWin = $null
$script:loading = $false
$script:saveTimer = $null

function Set-Setting([string]$k, $v) {
    if ($script:loading) { return }
    $script:S[$k] = $v
    Update-Look
    Update-Metrics
    if (-not $script:saveTimer) {
        $script:saveTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:saveTimer.Interval = [TimeSpan]::FromMilliseconds(600)
        $script:saveTimer.Add_Tick({ $script:saveTimer.Stop(); Save-Settings })
    }
    $script:saveTimer.Stop(); $script:saveTimer.Start()
}

function Get-Idx([hashtable]$Map, $Value) {
    $k = [string]$Value
    if ($Map.ContainsKey($k)) { return [int]$Map[$k] }
    return 0                                  # unknown / hand-edited value: first entry
}

function Sync-OptionsUi {
    $S = $script:S; $o = $script:o
    $script:loading = $true
    $o.cbStyle.SelectedIndex = Get-Idx @{ BoltText = 0; TextOnly = 1; BoltOnly = 2; Tagline = 3 } $S.Style
    $o.cbFinish.SelectedIndex = Get-Idx @{ '3D' = 0; Glass = 1; Chrome = 2; Neon = 3 } $S.Finish
    $o.tbText.Text = [string]$S.Text
    $o.slSize.Value = [double]$S.FontSize; $o.lbSize.Text = [string][int]$S.FontSize
    $o.cbColor.SelectedIndex = Get-Idx @{ Accent = 0; Violet = 1; White = 2; Custom = 3 } $S.Color
    $o.tbHex.Text = [string]$S.CustomHex; $o.tbHex.IsEnabled = ($S.Color -eq 'Custom')
    $o.slOpacity.Value = [double]$S.Opacity; $o.lbOpacity.Text = ([string][int]$S.Opacity + '%')
    $o.chGlow.IsChecked = [bool]$S.Glow; $o.slGlow.Value = [double]$S.GlowStrength; $o.lbGlow.Text = ([string][int]$S.GlowStrength + '%'); $o.slGlow.IsEnabled = [bool]$S.Glow
    $o.cbAnim.SelectedIndex = Get-Idx @{ All = 0; Both = 1; Shimmer = 2; Pulse = 3; Flip = 4; None = 5 } $S.Animation
    $o.cbPos.SelectedIndex = Get-Idx @{ Start = 0; Left = 1; Right = 2 } $S.Position
    $o.slOffX.Value = [double]$S.OffsetX; $o.lbOffX.Text = [string][int]$S.OffsetX
    $o.slOffY.Value = [double]$S.OffsetY; $o.lbOffY.Text = [string][int]$S.OffsetY
    $o.cbMet.SelectedIndex = Get-Idx @{ Off = 0; CPU = 1; 'CPU+RAM' = 2; Clock = 3 } $S.Metrics
    $o.chContrast.IsChecked = [bool]$S.AutoContrast
    $o.chFull.IsChecked = [bool]$S.HideFullscreen
    $o.chTip.IsChecked = [bool]$S.Tooltip
    $o.chThru.IsChecked = [bool]$S.ClickThrough
    $o.chStart.IsChecked = (Test-Autostart)
    $o.chStart.IsEnabled = (Test-Path -LiteralPath $AppPs1)
    $script:loading = $false
}

function Show-Options {
    if ($script:optWin) { try { $script:optWin.Activate(); return } catch { $script:optWin = $null } }
    $w = [System.Windows.Markup.XamlReader]::Parse($optXaml)
    $o = @{}
    foreach ($n in 'cbStyle', 'cbFinish', 'tbText', 'slSize', 'lbSize', 'cbColor', 'tbHex', 'slOpacity', 'lbOpacity', 'chGlow', 'slGlow', 'lbGlow', 'cbAnim', 'cbPos', 'slOffX', 'lbOffX', 'slOffY', 'lbOffY', 'cbMet', 'chContrast', 'chFull', 'chTip', 'chThru', 'chStart', 'btReset', 'btClose') {
        $o[$n] = $w.FindName($n)
    }
    $script:o = $o
    $script:optWin = $w
    Sync-OptionsUi

    $o.cbStyle.Add_SelectionChanged({ if ($script:o.cbStyle.SelectedIndex -ge 0) { Set-Setting 'Style' (@('BoltText', 'TextOnly', 'BoltOnly', 'Tagline')[$script:o.cbStyle.SelectedIndex]) } })
    $o.cbFinish.Add_SelectionChanged({ if ($script:o.cbFinish.SelectedIndex -ge 0) { Set-Setting 'Finish' (@('3D', 'Glass', 'Chrome', 'Neon')[$script:o.cbFinish.SelectedIndex]) } })
    $o.tbText.Add_TextChanged({ $t = $script:o.tbText.Text; if ($t.Trim().Length -gt 0) { Set-Setting 'Text' $t } })
    $o.slSize.Add_ValueChanged({ $script:o.lbSize.Text = [string][int]$script:o.slSize.Value; Set-Setting 'FontSize' ([int]$script:o.slSize.Value) })
    $o.cbColor.Add_SelectionChanged({
        $i = $script:o.cbColor.SelectedIndex
        if ($i -ge 0) { $script:o.tbHex.IsEnabled = ($i -eq 3); Set-Setting 'Color' (@('Accent', 'Violet', 'White', 'Custom')[$i]) }
    })
    $o.tbHex.Add_TextChanged({ if (Convert-Hex $script:o.tbHex.Text) { Set-Setting 'CustomHex' $script:o.tbHex.Text.Trim() } })
    $o.slOpacity.Add_ValueChanged({ $script:o.lbOpacity.Text = ([string][int]$script:o.slOpacity.Value + '%'); Set-Setting 'Opacity' ([int]$script:o.slOpacity.Value) })
    $o.chGlow.Add_Click({ $script:o.slGlow.IsEnabled = [bool]$script:o.chGlow.IsChecked; Set-Setting 'Glow' ([bool]$script:o.chGlow.IsChecked) })
    $o.slGlow.Add_ValueChanged({ $script:o.lbGlow.Text = ([string][int]$script:o.slGlow.Value + '%'); Set-Setting 'GlowStrength' ([int]$script:o.slGlow.Value) })
    $o.cbAnim.Add_SelectionChanged({ if ($script:o.cbAnim.SelectedIndex -ge 0) { Set-Setting 'Animation' (@('All', 'Both', 'Shimmer', 'Pulse', 'Flip', 'None')[$script:o.cbAnim.SelectedIndex]) } })
    $o.cbPos.Add_SelectionChanged({ if ($script:o.cbPos.SelectedIndex -ge 0) { Set-Setting 'Position' (@('Start', 'Left', 'Right')[$script:o.cbPos.SelectedIndex]) } })
    $o.slOffX.Add_ValueChanged({ $script:o.lbOffX.Text = [string][int]$script:o.slOffX.Value; Set-Setting 'OffsetX' ([int]$script:o.slOffX.Value) })
    $o.slOffY.Add_ValueChanged({ $script:o.lbOffY.Text = [string][int]$script:o.slOffY.Value; Set-Setting 'OffsetY' ([int]$script:o.slOffY.Value) })
    $o.cbMet.Add_SelectionChanged({ if ($script:o.cbMet.SelectedIndex -ge 0) { Set-Setting 'Metrics' (@('Off', 'CPU', 'CPU+RAM', 'Clock')[$script:o.cbMet.SelectedIndex]) } })
    $o.chContrast.Add_Click({ Set-Setting 'AutoContrast' ([bool]$script:o.chContrast.IsChecked) })
    $o.chFull.Add_Click({ Set-Setting 'HideFullscreen' ([bool]$script:o.chFull.IsChecked) })
    $o.chTip.Add_Click({ Set-Setting 'Tooltip' ([bool]$script:o.chTip.IsChecked) })
    $o.chThru.Add_Click({ Set-Setting 'ClickThrough' ([bool]$script:o.chThru.IsChecked) })
    $o.chStart.Add_Click({ Set-Autostart ([bool]$script:o.chStart.IsChecked) })
    $o.btReset.Add_Click({
        foreach ($k in $script:Defaults.Keys) { $script:S[$k] = $script:Defaults[$k] }
        Sync-OptionsUi; Update-Look; Update-Metrics; Save-Settings
    })
    $o.btClose.Add_Click({ $script:optWin.Close() })
    $w.Add_Closed({ Save-Settings; $script:optWin = $null })
    $w.Show()
    [void]$w.Activate()
}

# ------------------------------------------------------------------ window events
$script:win.Add_SourceInitialized({
    $script:hwnd = (New-Object System.Windows.Interop.WindowInteropHelper($script:win)).Handle
    $ex = [S7Win]::GetWindowLong($script:hwnd, -20)
    $ex = $ex -bor 0x80 -bor 0x08000000          # TOOLWINDOW (no Alt-Tab) | NOACTIVATE (never steals focus)
    if ($script:S.ClickThrough) { $ex = $ex -bor 0x20 }
    [void][S7Win]::SetWindowLong($script:hwnd, -20, $ex)
    try {
        $src = [System.Windows.Interop.HwndSource]::FromHwnd($script:hwnd)
        $src.AddHook([System.Windows.Interop.HwndSourceHook] {
            param($h, $msg, $wp, $lp, $handled)
            if ($msg -eq 0x0312) { try { Invoke-Hotkey ([int]$wp) | Out-Null } catch { Write-BadgeLog ('Shortcut: ' + $_.Exception.Message) } }
            return [IntPtr]::Zero
        })
        Register-Hotkeys
    } catch { Write-BadgeLog ('Shortcuts unavailable: ' + $_.Exception.Message) }
})
$script:win.Add_SizeChanged({ $script:lastRect = $null; Update-Placement })
$script:win.Add_DpiChanged({ $script:lastRect = $null; Update-Placement })

$script:win.Add_ContentRendered({
    if ($script:fast) { return }
    # a failure in the first draw must not stop the timers below from starting
    try { Update-Look } catch { Write-BadgeLog ('Update-Look: ' + $_.Exception.Message) }
    try { Update-Metrics } catch { }
    try { Update-Placement } catch { Write-BadgeLog ('Update-Placement: ' + $_.Exception.Message) }

    # fast loop: placement / visibility (250 ms) so the badge reacts almost instantly
    $script:fast = New-Object System.Windows.Threading.DispatcherTimer
    $script:fast.Interval = [TimeSpan]::FromMilliseconds(250)
    $script:fast.Add_Tick({
        try {
            if ($script:showEvent.WaitOne(0)) { $script:userHidden = $false; $script:lastRect = $null }
            if ($script:optEvent.WaitOne(0)) { $script:userHidden = $false; Show-Options }
            $state = [S7Win]::Quns()
            $hide = $script:userHidden -or ($script:S.HideFullscreen -and $state -ge 2 -and $state -le 4)
            if (-not $hide -and [S7Win]::TaskbarAutoHide()) {
                $tbp = [S7Win]::Taskbar()
                if ($tbp -and (([Math]::Abs($tbp[3] - $tbp[1]) -lt 12) -or ([Math]::Abs($tbp[2] - $tbp[0]) -lt 12))) { $hide = $true }
            }
            if ($hide) {
                if ($script:win.Visibility -ne 'Hidden') { $script:win.Visibility = 'Hidden' }
            } else {
                if ($script:win.Visibility -ne 'Visible') { $script:win.Visibility = 'Visible'; $script:lastRect = $null }
                Update-Placement
            }
        } catch { }
    })
    $script:fast.Start()

    # slow loop (1 s): live metrics, accent colour and light/dark mode changes
    $script:slow = New-Object System.Windows.Threading.DispatcherTimer
    $script:slow.Interval = [TimeSpan]::FromMilliseconds(1000)
    $script:slow.Add_Tick({
        try {
            Update-Metrics
            $min = (Get-Date).ToString('HHmm')
            if ($min -ne $script:nightMinute) { $script:nightMinute = $min; Update-AutoNight $false }
            $acc = (Get-WinAccent) -join ','
            $lt = Test-LightTaskbar
            if ($acc -ne $script:lastAccent -or $lt -ne $script:lastLight) { Update-Look }
        } catch { }
    })
    $script:slow.Start()

    # shimmer sweep every ~6 s
    $script:sweepTimer = New-Object System.Windows.Threading.DispatcherTimer
    $script:sweepTimer.Interval = [TimeSpan]::FromSeconds(6)
    $script:sweepTimer.Add_Tick({ Invoke-Sweep })
    $script:sweepTimer.Start()

    if ($Options) { Show-Options }
})

$script:win.Add_Closed({ try { Save-Settings } catch { } })

$app = New-Object System.Windows.Application
$app.ShutdownMode = 'OnMainWindowClose'
# a failure inside any handler must never take the badge off the taskbar
$app.Add_DispatcherUnhandledException({ param($sender, $e) $e.Handled = $true; Write-BadgeLog ('Handled error: ' + $e.Exception.Message) })
Write-BadgeLog ('Badge started (PID ' + $PID + ', session ' + $MySession + ').')
[void]$app.Run($script:win)
try { $mutex.ReleaseMutex() } catch { }

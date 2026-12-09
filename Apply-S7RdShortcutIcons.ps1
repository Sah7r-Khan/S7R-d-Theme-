<#
.SYNOPSIS
    S7R-d - gives every Desktop and Start-menu shortcut an S7R-d 3D icon (opt-in, fully reversible).

.DESCRIPTION
    Windows keeps the real icon of a program inside its .exe. The theme installer already replaces folders,
    drives, file types and system icons. This tool covers the last group: SHORTCUTS (Desktop + Start menu).
    Each shortcut gets the closest S7R-d icon (browser, mail, chat, music, game, code ...) or the generic
    S7R-d app icon. The original icon of every shortcut is saved first, so -Restore puts everything back.

    SAFE BY DEFAULT: without -Apply it only shows a PREVIEW table and changes nothing.
    Skipped on purpose: Store/UWP shortcuts (no file target), taskbar-pinned shortcuts, and anything that cannot be saved.

.EXAMPLE
    .\Apply-S7RdShortcutIcons.ps1                 # preview only
    .\Apply-S7RdShortcutIcons.ps1 -Apply          # apply (Desktop + Start menu)
    .\Apply-S7RdShortcutIcons.ps1 -Apply -Scope Desktop
    .\Apply-S7RdShortcutIcons.ps1 -Restore        # undo
#>
[CmdletBinding()]
param(
    [switch]$Apply,
    [switch]$Restore,
    [ValidateSet('Both', 'Desktop', 'StartMenu')][string]$Scope = 'Both'
)

$ErrorActionPreference = 'Stop'
$IconDir = Join-Path $env:SystemRoot 'Resources\Themes\S7Rd\Icons\3D\ICO'
if (-not (Test-Path -LiteralPath $IconDir)) { $IconDir = Join-Path $PSScriptRoot 'Icons\3D\ICO' }
if (-not (Test-Path -LiteralPath $IconDir)) { Write-Host 'S7R-d icons not found. Run 1-Install.cmd first.' -ForegroundColor Red; exit 1 }
$BackupDir = Join-Path $env:LOCALAPPDATA 'S7Rd'
$BackupFile = Join-Path $BackupDir 'shortcut-icons-backup.json'

$rules = @(
    @{ Re = 'chrome|edge|firefox|opera|brave|vivaldi|browser|tor browser'; Ico = 'Browser' },
    @{ Re = 'outlook|thunderbird|mail|gmail'; Ico = 'Mail' },
    @{ Re = 'word|writer|wordpad'; Ico = 'File-DOC' },
    @{ Re = 'excel|calc\b|spreadsheet|sheets'; Ico = 'Spreadsheet' },
    @{ Re = 'powerpoint|impress|slides'; Ico = 'Presentation' },
    @{ Re = 'acrobat|pdf|foxit|sumatra|reader'; Ico = 'PDF' },
    @{ Re = 'teams|slack|discord|telegram|whatsapp|zoom|skype|messenger|signal|viber|chat'; Ico = 'Chat' },
    @{ Re = 'vlc|media player|movies|video|potplayer|kmplayer|mpv|netflix'; Ico = 'Videos' },
    @{ Re = 'spotify|music|groove|itunes|winamp|audio|sound|podcast'; Ico = 'Music' },
    @{ Re = 'photo|paint|gimp|photoshop|lightroom|illustrator|canva|picture|image|snip'; Ico = 'Pictures' },
    @{ Re = 'camera|webcam|obs'; Ico = 'Camera' },
    @{ Re = 'calculator'; Ico = 'Calculator' },
    @{ Re = 'notepad|onenote|sticky|notes|obsidian|notion'; Ico = 'Notepad' },
    @{ Re = 'terminal|powershell|command prompt|cmd|bash|wsl|ubuntu|putty'; Ico = 'Terminal' },
    @{ Re = 'visual studio|vscode|code|pycharm|intellij|android studio|sublime|vim|git|python|node|docker|postman|eclipse'; Ico = 'Code' },
    @{ Re = 'steam|epic games|game|xbox|battle\.net|origin|riot|minecraft|pubg|fortnite'; Ico = 'Gamepad' },
    @{ Re = 'settings|control panel|configuration'; Ico = 'Settings' },
    @{ Re = 'store|market|shop'; Ico = 'Store' },
    @{ Re = 'antivirus|defender|security|malware|kaspersky|norton|avast|bitdefender|firewall'; Ico = 'Shield' },
    @{ Re = 'vpn|wireguard|proton|nord|express'; Ico = 'Lock' },
    @{ Re = 'onedrive|google drive|dropbox|mega|cloud|icloud'; Ico = 'Cloud' },
    @{ Re = 'calendar|outlook calendar'; Ico = 'Calendar' },
    @{ Re = 'clock|alarm|timer|stopwatch'; Ico = 'Clock' },
    @{ Re = 'winrar|7-zip|7zip|zip|archive|peazip'; Ico = 'Archive' },
    @{ Re = 'torrent|qbittorrent|utorrent'; Ico = 'File-Torrent' },
    @{ Re = 'remote|rdp|anydesk|teamviewer|vnc'; Ico = 'Monitor' },
    @{ Re = 'disk|cleaner|ccleaner|defrag|partition|crystal|benchmark'; Ico = 'DriveSSD' },
    @{ Re = 'download|idm|internet download'; Ico = 'Downloads' },
    @{ Re = 'maps|earth|navigation'; Ico = 'Pin' },
    @{ Re = 'phone|link to windows|your phone|dialer'; Ico = 'Phone' },
    @{ Re = 'printer|scan|epson|canon|hp smart'; Ico = 'Printer' },
    @{ Re = 'wifi|network|router'; Ico = 'WiFi' },
    @{ Re = 'search|everything|finder'; Ico = 'Search' },
    @{ Re = 'design|figma|blender|3d|autocad|sketchup'; Ico = 'Palette' },
    @{ Re = 'task manager|monitor|hwinfo|cpu-z|gpu-z|afterburner'; Ico = 'Chart' }
)

function Get-ShortcutFolders {
    $list = New-Object System.Collections.Generic.List[string]
    if ($Scope -in 'Both', 'Desktop') {
        $list.Add([Environment]::GetFolderPath('Desktop')); $list.Add([Environment]::GetFolderPath('CommonDesktopDirectory'))
    }
    if ($Scope -in 'Both', 'StartMenu') {
        $list.Add([Environment]::GetFolderPath('Programs')); $list.Add([Environment]::GetFolderPath('CommonPrograms'))
    }
    return @($list | Where-Object { $_ -and (Test-Path -LiteralPath $_) } | Select-Object -Unique)
}

function Select-IconName([string]$name, [string]$target) {
    $hay = ($name + ' ' + [IO.Path]::GetFileNameWithoutExtension($target)).ToLower()
    foreach ($r in $rules) { if ($hay -match $r.Re) { return $r.Ico } }
    if ($target -and (Test-Path -LiteralPath $target -PathType Container)) { return 'Folder' }
    return 'App'
}

$ws = New-Object -ComObject WScript.Shell
$bk = @()
if (Test-Path -LiteralPath $BackupFile) { try { $bk = @(Get-Content -Raw -LiteralPath $BackupFile | ConvertFrom-Json) } catch { $bk = @() } }

if ($Restore) {
    if ($bk.Count -eq 0) { Write-Host 'Nothing to restore (no backup found).' -ForegroundColor Yellow; return }
    $ok = 0; $fail = 0
    foreach ($e in $bk) {
        try {
            if (-not (Test-Path -LiteralPath $e.Path)) { continue }
            $l = $ws.CreateShortcut($e.Path); $l.IconLocation = [string]$e.Icon; $l.Save(); $ok++
        } catch { $fail++ }
    }
    Remove-Item -LiteralPath $BackupFile -Force -ErrorAction SilentlyContinue
    Write-Host "Restored $ok shortcut icon(s). Failed: $fail." -ForegroundColor Green
    return
}

$rows = @(); $skipped = 0
foreach ($dir in Get-ShortcutFolders) {
    foreach ($f in Get-ChildItem -LiteralPath $dir -Filter '*.lnk' -Recurse -File -ErrorAction SilentlyContinue) {
        if ($f.FullName -like '*User Pinned*') { $skipped++; continue }
        try {
            $l = $ws.CreateShortcut($f.FullName)
            $t = [string]$l.TargetPath
            if (-not $t -or -not (Test-Path -LiteralPath $t)) { $skipped++; continue }    # Store/UWP or broken shortcut
            if ($l.IconLocation -like ($IconDir + '*')) { continue }                        # already themed
            $name = [IO.Path]::GetFileNameWithoutExtension($f.Name)
            $ico = Select-IconName $name $t
            $icoPath = Join-Path $IconDir ('S7Rd-3D-' + $ico + '.ico')
            if (-not (Test-Path -LiteralPath $icoPath)) { $icoPath = Join-Path $IconDir 'S7Rd-3D-App.ico'; $ico = 'App' }
            $rows += [pscustomobject]@{ Shortcut = $name; Icon = $ico; Path = $f.FullName; OldIcon = [string]$l.IconLocation; IcoPath = $icoPath }
        } catch { $skipped++ }
    }
}

if (-not $Apply) {
    Write-Host ''
    Write-Host 'PREVIEW (nothing changed). Run with -Apply to apply, -Restore to undo.' -ForegroundColor Cyan
    $rows | Select-Object Shortcut, Icon | Sort-Object Shortcut | Format-Table -AutoSize
    Write-Host ("{0} shortcut(s) would change, {1} skipped (Store apps / pinned / broken)." -f $rows.Count, $skipped)
    return
}

New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null
$have = @{}; foreach ($e in $bk) { $have[[string]$e.Path] = $true }
$done = 0; $fail = 0
foreach ($r in $rows) {
    try {
        if (-not $have.ContainsKey($r.Path)) { $bk += [pscustomobject]@{ Path = $r.Path; Icon = $r.OldIcon } ; $have[$r.Path] = $true }
        ConvertTo-Json -InputObject @($bk) -Depth 3 | Set-Content -LiteralPath $BackupFile -Encoding UTF8
        $l = $ws.CreateShortcut($r.Path); $l.IconLocation = ($r.IcoPath + ',0'); $l.Save(); $done++
    } catch { $fail++ }
}
Write-Host ("Applied S7R-d icons to {0} shortcut(s); {1} could not be changed (needs admin or protected); {2} skipped." -f $done, $fail, $skipped) -ForegroundColor Green
Write-Host 'Undo any time:  Apply-S7RdShortcutIcons.ps1 -Restore' -ForegroundColor DarkGray
& ie4uinit.exe -show 2>$null

#Requires -Version 5.1
<#
.SYNOPSIS
    S7R-d - make the background of .cur / .ani cursors transparent.

.DESCRIPTION
    For every 32-bit frame in every .cur and .ani file:
      1. pixels that are almost invisible (alpha 0-4) become fully transparent;
      2. if the frame has a SOLID background (all four corners opaque and the same colour,
         e.g. a black or white square), that colour is flood-filled away from the edges,
         so the cursor itself (even black parts inside it) is kept;
      3. the AND mask is rebuilt to match, so older apps also show it transparent.
    Hotspots, frame timing and sizes are not changed. Files that need nothing are not rewritten.
    Pure byte editing: no network, no extra modules.

    Install-S7RdTheme.ps1 runs this automatically on the INSTALLED copies
    (C:\Windows\Resources\Themes\S7Rd\Cursors), so the package files and SHA256SUMS stay valid.

.EXAMPLE
    .\Repair-S7RdCursors.ps1 -Path .\Cursors -OutDir .\Cursors-Fixed   # check / fix copies
.EXAMPLE
    .\Repair-S7RdCursors.ps1 -Path .\Cursors -WhatIf                     # report only
#>
[CmdletBinding()]
param(
    [string]$Path = (Join-Path $PSScriptRoot 'Cursors'),
    [string]$OutDir,                 # write fixed files here; default = fix in place
    [int]$Tolerance = 24,            # colour distance still counted as "background"
    [switch]$WhatIf
)

function Repair-Dib32 {
    # $b = whole file bytes; $o = offset of BITMAPINFOHEADER; returns $true if changed
    param([byte[]]$b, [int]$o, [int]$len, [int]$tol)
    $hs  = [BitConverter]::ToInt32($b, $o)
    $W   = [BitConverter]::ToInt32($b, $o + 4)
    $H   = [Math]::Abs([BitConverter]::ToInt32($b, $o + 8)) / 2
    $bpp = [BitConverter]::ToInt16($b, $o + 14)
    if ($bpp -ne 32 -or $W -le 0 -or $H -le 0 -or $W -gt 512) { return $false }
    $px = $o + $hs
    $mrow = [int]([Math]::Floor(($W + 31) / 32) * 4)
    $mk = $px + $W * $H * 4
    if ($mk + $mrow * $H -gt $o + $len) { $mrow = 0 }       # no AND mask present
    $changed = $false
    $n = $W * $H

    # 1. near-invisible -> fully transparent
    for ($i = 0; $i -lt $n; $i++) {
        $a = $px + $i * 4
        if ($b[$a + 3] -le 4 -and ($b[$a] -ne 0 -or $b[$a + 1] -ne 0 -or $b[$a + 2] -ne 0 -or $b[$a + 3] -ne 0)) {
            $b[$a] = 0; $b[$a + 1] = 0; $b[$a + 2] = 0; $b[$a + 3] = 0; $changed = $true
        }
    }

    # 2. solid background: flood fill from the border
    $corners = @(0, ($W - 1), (($H - 1) * $W), (($H - 1) * $W + $W - 1))
    $c0 = $px + $corners[0] * 4
    $solid = $true
    foreach ($ci in $corners) {
        $a = $px + $ci * 4
        if ($b[$a + 3] -lt 250) { $solid = $false; break }
        $d = [Math]::Abs($b[$a] - $b[$c0]) + [Math]::Abs($b[$a + 1] - $b[$c0 + 1]) + [Math]::Abs($b[$a + 2] - $b[$c0 + 2])
        if ($d -gt $tol) { $solid = $false; break }
    }
    if ($solid) {
        $bgB = [int]$b[$c0]; $bgG = [int]$b[$c0 + 1]; $bgR = [int]$b[$c0 + 2]
        $seen = New-Object bool[] $n
        $stack = New-Object System.Collections.Generic.Stack[int]
        for ($x = 0; $x -lt $W; $x++) { $stack.Push($x); $stack.Push(($H - 1) * $W + $x) }
        for ($y = 0; $y -lt $H; $y++) { $stack.Push($y * $W); $stack.Push($y * $W + $W - 1) }
        while ($stack.Count -gt 0) {
            $i = $stack.Pop()
            if ($seen[$i]) { continue }
            $seen[$i] = $true
            $a = $px + $i * 4
            if ($b[$a + 3] -ne 0) {
                $d = [Math]::Abs($b[$a] - $bgB) + [Math]::Abs($b[$a + 1] - $bgG) + [Math]::Abs($b[$a + 2] - $bgR)
                if ($d -gt $tol) { continue }
                $b[$a] = 0; $b[$a + 1] = 0; $b[$a + 2] = 0; $b[$a + 3] = 0; $changed = $true
            }
            $x = $i % $W; $y = [int][Math]::Floor($i / $W)
            if ($x -gt 0) { $stack.Push($i - 1) }
            if ($x -lt $W - 1) { $stack.Push($i + 1) }
            if ($y -gt 0) { $stack.Push($i - $W) }
            if ($y -lt $H - 1) { $stack.Push($i + $W) }
        }
    }

    # 3. AND mask = 1 where transparent
    if ($mrow -gt 0) {
        for ($y = 0; $y -lt $H; $y++) {
            for ($x = 0; $x -lt $W; $x++) {
                $transparent = ($b[$px + ($y * $W + $x) * 4 + 3] -eq 0)
                $mi = $mk + $y * $mrow + [int][Math]::Floor($x / 8)
                $bit = [byte](0x80 -shr ($x % 8))
                $old = $b[$mi]
                if ($transparent) { $b[$mi] = $b[$mi] -bor $bit } else { $b[$mi] = $b[$mi] -band (-bnot $bit -band 0xFF) }
                if ($b[$mi] -ne $old) { $changed = $true }
            }
        }
    }
    return $changed
}

function Repair-CurData {
    # .cur / .ico container starting at $o (ICONDIR); returns @(changedFrames, skippedFrames)
    param([byte[]]$b, [int]$o, [int]$tol)
    $count = [BitConverter]::ToUInt16($b, $o + 4)
    $ch = 0; $sk = 0
    for ($k = 0; $k -lt $count; $k++) {
        $e = $o + 6 + $k * 16
        $size = [BitConverter]::ToInt32($b, $e + 8)
        $off  = [BitConverter]::ToInt32($b, $e + 12)
        $img = $o + $off
        if ($img + 8 -gt $b.Length) { $sk++; continue }
        if ($b[$img] -eq 0x89 -and $b[$img + 1] -eq 0x50) { $sk++; continue }   # PNG frame: left as is
        if (Repair-Dib32 -b $b -o $img -len $size -tol $tol) { $ch++ }
    }
    return @($ch, $sk)
}

function Repair-AniChunks {
    param([byte[]]$b, [int]$start, [int]$end, [int]$tol, [ref]$stat)
    $j = $start
    while ($j + 8 -le $end) {
        $id = [Text.Encoding]::ASCII.GetString($b, $j, 4)
        $sz = [BitConverter]::ToInt32($b, $j + 4)
        if ($id -eq 'LIST') { Repair-AniChunks $b ($j + 12) ($j + 8 + $sz) $tol $stat }
        elseif ($id -eq 'icon') {
            $r = Repair-CurData -b $b -o ($j + 8) -tol $tol
            $stat.Value[0] += $r[0]; $stat.Value[1] += $r[1]; $stat.Value[2]++
        }
        $j += 8 + $sz + ($sz -band 1)
    }
}

if (-not (Test-Path -LiteralPath $Path)) { Write-Host "Cursor folder not found: $Path" -ForegroundColor Yellow; exit 1 }
if ($OutDir -and -not $WhatIf) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }
$total = 0
foreach ($f in @(Get-ChildItem -LiteralPath $Path -File | Where-Object { $_.Extension -in '.cur', '.ani' })) {
    try {
        $b = [IO.File]::ReadAllBytes($f.FullName)
        $stat = @(0, 0, 0)
        if ($f.Extension -eq '.ani') {
            if ([Text.Encoding]::ASCII.GetString($b, 0, 4) -ne 'RIFF') { Write-Host "  ? $($f.Name): not a RIFF file" -ForegroundColor Yellow; continue }
            Repair-AniChunks $b 12 $b.Length $Tolerance ([ref]$stat)
        } else {
            $r = Repair-CurData -b $b -o 0 -tol $Tolerance
            $stat = @($r[0], $r[1], 1)
        }
        $frames = if ($f.Extension -eq '.ani') { $stat[2] } else { 1 }
        if ($stat[0] -gt 0) {
            $total++
            $dest = if ($OutDir) { Join-Path $OutDir $f.Name } else { $f.FullName }
            if ($WhatIf) { Write-Host "  * $($f.Name): $($stat[0]) image(s) need a transparent background" -ForegroundColor Cyan }
            else { [IO.File]::WriteAllBytes($dest, $b); Write-Host "  + $($f.Name): background made transparent ($($stat[0]) image(s) in $frames frame(s))" -ForegroundColor Green }
        } else {
            Write-Host "  = $($f.Name): already transparent$(if ($stat[1]) { " ($($stat[1]) PNG frame(s) left as is)" })" -ForegroundColor DarkGray
            if ($OutDir -and -not $WhatIf) { Copy-Item -LiteralPath $f.FullName -Destination (Join-Path $OutDir $f.Name) -Force }
        }
    } catch { Write-Host "  x $($f.Name): $($_.Exception.Message)" -ForegroundColor Red }
}
Write-Host "Cursors repaired: $total" -ForegroundColor Magenta

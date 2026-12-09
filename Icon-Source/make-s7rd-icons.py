#!/usr/bin/env python3
"""S7R-d [BUILT DIFFERENT] - 3D icon set generator.

Renders every icon the installer uses (desktop, folders, drives, devices, ~50 file
types, Recycle Bin, app) as glossy extruded 3D icons in the S7R-d palette and writes
multi-size .ico files (16-256 px).

    python3 make-s7rd-icons.py [package_root]      # writes <root>/Icons/...
    python3 make-s7rd-icons.py . --sheet sheet.png  # plus a contact sheet
"""
import math, os, sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageChops

S = 1024                      # working canvas (supersampled 4x for 256 px)
SIZES = [16, 20, 24, 32, 40, 48, 64, 96, 128, 256]
VIOLET, LAV, FACET, DEEP, BG = (138, 43, 226), (181, 124, 255), (226, 200, 255), (112, 52, 214), (11, 11, 14)
PINK = (255, 45, 158)
FONT = next((f for f in ['/usr/share/fonts/truetype/inter/Inter-Bold.ttf', '/usr/share/fonts/opentype/inter/Inter-Bold.otf',
                         '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'] if os.path.exists(f)), None)
BOLT = [(0.64, 0.0), (0.07, 0.55), (0.43, 0.55), (0.25, 1.0), (0.93, 0.36), (0.54, 0.36)]



def shift(im, dx, dy):
    """Move an image without wrap-around (ImageChops.offset wraps)."""
    out = Image.new(im.mode, im.size, 0)
    out.paste(im, (int(dx), int(dy)))
    return out

def font(px):
    return ImageFont.truetype(FONT, int(px)) if FONT else ImageFont.load_default()


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def vgrad(size, top, bot):
    w, h = size
    g = Image.new('RGB', (1, h))
    for y in range(h):
        g.putpixel((0, y), mix(top, bot, y / max(1, h - 1)))
    return g.resize((w, h))


def mask_of(draw_fn):
    m = Image.new('L', (S, S), 0)
    draw_fn(ImageDraw.Draw(m))
    return m


def bolt_pts(cx, cy, h):
    w = h * 0.62
    return [(cx + (x - 0.5) * w, cy + (y - 0.5) * h) for x, y in BOLT]


def solid3d(mask, top, bot, depth=40, side=None, gloss=True, shadow=True):
    """Extruded, glossy 3D body from a flat mask."""
    out = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    if shadow:
        sh = mask.filter(ImageFilter.GaussianBlur(34)).point(lambda v: int(v * 0.55))
        sh = shift(sh, 0, depth + 26)
        out.paste((8, 0, 20, 255), (0, 0), sh)
    side = side or mix(bot, (0, 0, 0), 0.45)
    for d in range(depth, 0, -3):                      # extrusion, darker further back
        col = mix(side, (0, 0, 0), d / depth * 0.35)
        out.paste(col + (255,), (0, 0), shift(mask, 0, d))
    out.paste(vgrad((S, S), top, bot), (0, 0), mask)
    if gloss:                                          # top highlight, clipped to the face
        hl = Image.new('L', (S, S), 0)
        ImageDraw.Draw(hl).ellipse((-S * 0.25, -S * 0.62, S * 1.25, S * 0.42), fill=78)
        hl = ImageChops.multiply(hl.filter(ImageFilter.GaussianBlur(30)), mask)
        out.paste((255, 255, 255, 255), (0, 0), hl)
        rim = ImageChops.subtract(mask, shift(mask, 0, 10)).filter(ImageFilter.GaussianBlur(3))
        out.paste((255, 255, 255, 255), (0, 0), rim.point(lambda v: int(v * 0.55)))
    return out


def glyph(img, mask, color=(255, 255, 255), glow=True, depth=10):
    """Draw a small raised glyph (white with a coloured shadow) on top of a body."""
    if glow:
        gl = mask.filter(ImageFilter.GaussianBlur(18)).point(lambda v: int(v * 0.6))
        img.paste(LAV + (255,), (0, 0), gl)
    for d in range(depth, 0, -2):
        img.paste(DEEP + (255,), (0, 0), shift(mask, 0, d))
    img.paste(vgrad((S, S), color, mix(color, FACET, 0.45)), (0, 0), mask)
    return img


# ------------------------------------------------------------------ shapes
def tile_mask(r=0.2, pad=0.1):
    p = S * pad
    return mask_of(lambda d: d.rounded_rectangle((p, p, S - p, S - p - 40), radius=S * r, fill=255))


def page_mask():
    def f(d):
        x0, y0, x1, y1, c = S * 0.2, S * 0.08, S * 0.8, S * 0.88, S * 0.17
        d.rounded_rectangle((x0, y0, x1, y1), radius=46, fill=255)
        d.polygon([(x1 - c, y0 - 2), (x1 + 2, y0 - 2), (x1 + 2, y0 + c)], fill=0)
    return mask_of(f)


def folder_masks(open_=False):
    back = mask_of(lambda d: (d.rounded_rectangle((S * 0.08, S * 0.16, S * 0.46, S * 0.34), radius=40, fill=255),
                              d.rounded_rectangle((S * 0.08, S * 0.24, S * 0.92, S * 0.84), radius=56, fill=255)))
    if open_:
        front = mask_of(lambda d: d.polygon([(S * 0.16, S * 0.42), (S * 0.97, S * 0.42), (S * 0.86, S * 0.86), (S * 0.05, S * 0.86)], fill=255))
    else:
        front = mask_of(lambda d: d.rounded_rectangle((S * 0.08, S * 0.36, S * 0.92, S * 0.86), radius=56, fill=255))
    return back, front


def folder(open_=False, emblem=None):
    back, front = folder_masks(open_)
    img = solid3d(back, mix(DEEP, (0, 0, 0), 0.15), mix(DEEP, (0, 0, 0), 0.5), depth=20, gloss=False)
    if open_:   # a sheet of paper peeking out
        pg = mask_of(lambda d: d.rounded_rectangle((S * 0.2, S * 0.2, S * 0.8, S * 0.6), radius=24, fill=255))
        img.alpha_composite(solid3d(pg, (250, 246, 255), (214, 198, 240), depth=6, shadow=False, gloss=False))
    img.alpha_composite(solid3d(front, LAV, VIOLET, depth=34, shadow=False))
    if emblem:
        img = glyph(img, emblem)
    return img


def page(label, band, sym=None):
    m = page_mask()
    img = solid3d(m, (252, 250, 255), (218, 206, 240), depth=28, side=(150, 120, 200))
    # folded corner
    c = S * 0.17
    corner = mask_of(lambda d: d.polygon([(S * 0.8 - c, S * 0.08), (S * 0.8 - c, S * 0.08 + c), (S * 0.8, S * 0.08 + c)], fill=255))
    img.paste((190, 170, 230, 255), (0, 0), corner)
    # label band
    bm = mask_of(lambda d: d.rounded_rectangle((S * 0.1, S * 0.52, S * 0.9, S * 0.78), radius=40, fill=255))
    img.alpha_composite(solid3d(bm, mix(band, (255, 255, 255), 0.15), mix(band, (0, 0, 0), 0.3), depth=16, shadow=False))
    if label:
        f = font(S * (0.17 if len(label) <= 3 else 0.14 if len(label) == 4 else 0.115))
        tm = mask_of(lambda d: d.text((S * 0.5, S * 0.655), label, font=f, anchor='mm', fill=255))
        img = glyph(img, tm, glow=False, depth=6)
    if sym:
        img = glyph(img, sym, color=mix(band, (255, 255, 255), 0.1), glow=False, depth=4)
    return img


def tile(top=LAV, bot=DEEP, emblem=None):
    img = solid3d(tile_mask(), top, bot, depth=44)
    if emblem is not None:
        img = glyph(img, emblem)
    return img


def slab(emblem=None, led=(120, 255, 170)):
    m = mask_of(lambda d: d.rounded_rectangle((S * 0.08, S * 0.34, S * 0.92, S * 0.7), radius=60, fill=255))
    img = solid3d(m, (70, 40, 120), (26, 12, 52), depth=70, side=VIOLET)
    stripe = mask_of(lambda d: d.rounded_rectangle((S * 0.14, S * 0.58, S * 0.6, S * 0.62), radius=12, fill=255))
    img.paste(LAV + (255,), (0, 0), stripe)
    ld = mask_of(lambda d: d.ellipse((S * 0.76, S * 0.55, S * 0.84, S * 0.63), fill=255))
    img.paste(led + (255,), (0, 0), ld.filter(ImageFilter.GaussianBlur(10)))
    img.paste(led + (255,), (0, 0), ld)
    if emblem is not None:
        img = glyph(img, emblem, depth=6)
    return img


# ------------------------------------------------------------------ emblems (masks)
def m_bolt(cx=0.5, cy=0.5, h=0.56):
    return mask_of(lambda d: d.polygon(bolt_pts(S * cx, S * cy, S * h), fill=255))


def m_text(t, cx=0.5, cy=0.58, size=0.2):
    return mask_of(lambda d: d.text((S * cx, S * cy), t, font=font(S * size), anchor='mm', fill=255))


def m_poly(pts):
    return mask_of(lambda d: d.polygon([(S * x, S * y) for x, y in pts], fill=255))


def m_union(*ms):
    out = ms[0]
    for m in ms[1:]:
        out = ImageChops.lighter(out, m)
    return out


def m_note(cx=0.5, cy=0.6, k=1.0):
    def f(d):
        d.ellipse((S * (cx - 0.15 * k), S * (cy + 0.02 * k), S * (cx + 0.01 * k), S * (cy + 0.14 * k)), fill=255)
        d.rectangle((S * (cx - 0.02 * k), S * (cy - 0.24 * k), S * (cx + 0.02 * k), S * (cy + 0.08 * k)), fill=255)
        d.polygon([(S * (cx - 0.02 * k), S * (cy - 0.24 * k)), (S * (cx + 0.16 * k), S * (cy - 0.16 * k)), (S * (cx + 0.16 * k), S * (cy - 0.08 * k)), (S * (cx + 0.02 * k), S * (cy - 0.15 * k))], fill=255)
    return mask_of(f)


def m_play(cx=0.5, cy=0.6, k=1.0):
    return m_poly([(cx - 0.1 * k, cy - 0.14 * k), (cx + 0.14 * k, cy), (cx - 0.1 * k, cy + 0.14 * k)])


def m_mount(cx=0.5, cy=0.62, k=1.0):
    def f(d):
        d.polygon([(S * (cx - 0.2 * k), S * (cy + 0.12 * k)), (S * (cx - 0.06 * k), S * (cy - 0.08 * k)), (S * (cx + 0.04 * k), S * (cy + 0.04 * k)),
                   (S * (cx + 0.1 * k), S * (cy - 0.03 * k)), (S * (cx + 0.2 * k), S * (cy + 0.12 * k))], fill=255)
        d.ellipse((S * (cx + 0.06 * k), S * (cy - 0.2 * k), S * (cx + 0.16 * k), S * (cy - 0.1 * k)), fill=255)
    return mask_of(f)


def m_down(cx=0.5, cy=0.6, k=1.0):
    return m_union(m_poly([(cx - 0.04 * k, cy - 0.18 * k), (cx + 0.04 * k, cy - 0.18 * k), (cx + 0.04 * k, cy), (cx + 0.12 * k, cy),
                           (cx, cy + 0.14 * k), (cx - 0.12 * k, cy), (cx - 0.04 * k, cy)]),
                   mask_of(lambda d: d.rectangle((S * (cx - 0.14 * k), S * (cy + 0.17 * k), S * (cx + 0.14 * k), S * (cy + 0.21 * k)), fill=255)))


def m_monitor(cx=0.5, cy=0.6, k=1.0, hole=True):
    def f(d):
        d.rounded_rectangle((S * (cx - 0.2 * k), S * (cy - 0.16 * k), S * (cx + 0.2 * k), S * (cy + 0.1 * k)), radius=20 * k, fill=255)
        if hole:
            d.rectangle((S * (cx - 0.16 * k), S * (cy - 0.12 * k), S * (cx + 0.16 * k), S * (cy + 0.06 * k)), fill=0)
        d.rectangle((S * (cx - 0.03 * k), S * (cy + 0.1 * k), S * (cx + 0.03 * k), S * (cy + 0.16 * k)), fill=255)
        d.rounded_rectangle((S * (cx - 0.1 * k), S * (cy + 0.15 * k), S * (cx + 0.1 * k), S * (cy + 0.19 * k)), radius=8, fill=255)
    return mask_of(f)


def m_doclines(cx=0.5, cy=0.6, k=1.0):
    def f(d):
        d.rounded_rectangle((S * (cx - 0.13 * k), S * (cy - 0.18 * k), S * (cx + 0.13 * k), S * (cy + 0.18 * k)), radius=16, fill=255)
        for i in range(4):
            y = cy - 0.1 * k + i * 0.065 * k
            d.rectangle((S * (cx - 0.08 * k), S * y, S * (cx + (0.08 if i < 3 else 0.02) * k), S * (y + 0.022 * k)), fill=0)
    return mask_of(f)


def m_person(cx=0.5, cy=0.5, k=1.0):
    def f(d):
        d.ellipse((S * (cx - 0.11 * k), S * (cy - 0.24 * k), S * (cx + 0.11 * k), S * (cy - 0.02 * k)), fill=255)
        d.pieslice((S * (cx - 0.24 * k), S * (cy + 0.02 * k), S * (cx + 0.24 * k), S * (cy + 0.5 * k)), 180, 360, fill=255)
    return mask_of(f)


def m_globe(cx=0.5, cy=0.5, k=1.0):
    r = 0.24 * k; w = 22 * k
    def f(d):
        bb = (S * (cx - r), S * (cy - r), S * (cx + r), S * (cy + r))
        d.ellipse(bb, outline=255, width=int(w))
        d.ellipse((S * (cx - r * 0.45), S * (cy - r), S * (cx + r * 0.45), S * (cy + r)), outline=255, width=int(w * 0.8))
        d.line((S * (cx - r), S * cy, S * (cx + r), S * cy), fill=255, width=int(w * 0.8))
        d.line((S * (cx - r * 0.86), S * (cy - r * 0.5), S * (cx + r * 0.86), S * (cy - r * 0.5)), fill=255, width=int(w * 0.6))
        d.line((S * (cx - r * 0.86), S * (cy + r * 0.5), S * (cx + r * 0.86), S * (cy + r * 0.5)), fill=255, width=int(w * 0.6))
    return mask_of(f)


def m_gear(cx=0.5, cy=0.5, k=1.0):
    def f(d):
        R, r, n = 0.25 * k, 0.19 * k, 8
        pts = []
        for i in range(n * 4):
            a = i / (n * 4) * math.tau
            rr = R if (i % 4) in (1, 2) else r
            pts.append((S * (cx + math.cos(a) * rr), S * (cy + math.sin(a) * rr)))
        d.polygon(pts, fill=255)
        d.ellipse((S * (cx - 0.08 * k), S * (cy - 0.08 * k), S * (cx + 0.08 * k), S * (cy + 0.08 * k)), fill=0)
    return mask_of(f)


# ------------------------------------------------------------------ icon catalogue
def build():
    I = {}
    I['S7Rd-App'] = tile(emblem=m_bolt(0.5, 0.47, 0.6))
    I['S7Rd-3D-App'] = tile(LAV, (80, 30, 170), emblem=m_union(m_bolt(0.5, 0.47, 0.5)))
    I['S7Rd-3D-ThisPC'] = tile((90, 60, 150), (30, 14, 60), emblem=m_union(m_monitor(0.5, 0.46, 1.6), m_bolt(0.5, 0.4, 0.2)))
    I['S7Rd-3D-User'] = tile(emblem=m_person(0.5, 0.48, 1.1))
    I['S7Rd-3D-Network'] = tile((120, 90, 230), (40, 20, 110), emblem=m_globe(0.5, 0.46, 1.25))
    I['S7Rd-3D-Settings'] = tile((90, 60, 150), (30, 14, 60), emblem=m_gear(0.5, 0.46, 1.25))
    I['S7Rd-3D-Folder'] = folder()
    I['S7Rd-3D-FolderOpen'] = folder(True)
    I['S7Rd-3D-Documents'] = folder(emblem=m_doclines(0.5, 0.61, 0.95))
    I['S7Rd-3D-Pictures'] = folder(emblem=m_mount(0.5, 0.6, 1.1))
    I['S7Rd-3D-Music'] = folder(emblem=m_note(0.5, 0.62, 1.0))
    I['S7Rd-3D-Videos'] = folder(emblem=m_play(0.5, 0.61, 1.1))
    I['S7Rd-3D-Downloads'] = folder(emblem=m_down(0.5, 0.58, 1.0))
    I['S7Rd-3D-Desktop'] = folder(emblem=m_monitor(0.5, 0.58, 0.95, hole=True))
    I['S7Rd-3D-Drive'] = slab()
    I['S7Rd-3D-DriveSSD'] = slab(m_bolt(0.36, 0.47, 0.16))
    I['S7Rd-3D-DriveNet'] = slab(m_globe(0.32, 0.47, 0.34), led=(120, 200, 255))
    usb = m_union(mask_of(lambda d: d.rounded_rectangle((S * 0.34, S * 0.3, S * 0.66, S * 0.84), radius=60, fill=255)))
    img = solid3d(usb, (90, 60, 150), (30, 14, 60), depth=40, side=VIOLET)
    plug = mask_of(lambda d: d.rectangle((S * 0.39, S * 0.12, S * 0.61, S * 0.31), fill=255))
    img.alpha_composite(solid3d(plug, (240, 240, 250), (170, 160, 190), depth=10, shadow=False))
    I['S7Rd-3D-USB'] = glyph(img, m_bolt(0.5, 0.58, 0.22), depth=4)
    disc = mask_of(lambda d: (d.ellipse((S * 0.1, S * 0.08, S * 0.9, S * 0.88), fill=255), d.ellipse((S * 0.44, S * 0.42, S * 0.56, S * 0.54), fill=0)))
    img = solid3d(disc, (235, 220, 255), (150, 110, 230), depth=22, side=DEEP)
    ring = mask_of(lambda d: d.ellipse((S * 0.33, S * 0.31, S * 0.67, S * 0.65), outline=255, width=22))
    img.paste(LAV + (255,), (0, 0), ring)
    I['S7Rd-3D-Disc'] = img
    chip = mask_of(lambda d: ([d.rectangle((S * (0.2 + i * 0.13), S * 0.1, S * (0.26 + i * 0.13), S * 0.9), fill=255) for i in range(5)],
                              [d.rectangle((S * 0.1, S * (0.2 + i * 0.13), S * 0.9, S * (0.26 + i * 0.13)), fill=255) for i in range(5)]))
    img = solid3d(chip, (210, 200, 230), (130, 120, 160), depth=10, gloss=False)
    body = mask_of(lambda d: d.rounded_rectangle((S * 0.2, S * 0.2, S * 0.8, S * 0.8), radius=50, fill=255))
    img.alpha_composite(solid3d(body, (60, 34, 110), (20, 8, 44), depth=26, shadow=False, side=VIOLET))
    I['S7Rd-3D-Chip'] = glyph(img, m_bolt(0.5, 0.48, 0.36), depth=6)
    # shortcut overlay: small arrow badge in the lower-left corner, rest transparent
    ov = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    bm = mask_of(lambda d: d.rounded_rectangle((S * 0.02, S * 0.62, S * 0.36, S * 0.96), radius=60, fill=255))
    ov.alpha_composite(solid3d(bm, LAV, DEEP, depth=14, shadow=False))
    arr = mask_of(lambda d: (d.line((S * 0.1, S * 0.88, S * 0.25, S * 0.73), fill=255, width=40),
                             d.polygon([(S * 0.16, S * 0.7), (S * 0.29, S * 0.69), (S * 0.28, S * 0.82)], fill=255)))
    I['S7Rd-3D-ShortcutOverlay'] = glyph(ov, arr, glow=False, depth=4)
    # recycle bin
    def bin_(full):
        body = m_poly([(0.2, 0.3), (0.8, 0.3), (0.73, 0.9), (0.27, 0.9)])
        img = solid3d(body, (110, 70, 200), (40, 16, 90), depth=30, side=VIOLET)
        stripes = mask_of(lambda d: [d.rounded_rectangle((S * x, S * 0.4, S * (x + 0.05), S * 0.82), radius=12, fill=255) for x in (0.33, 0.475, 0.62)])
        img.paste(mix(LAV, DEEP, 0.4) + (255,), (0, 0), stripes)
        if full:
            pap = m_union(m_poly([(0.26, 0.26), (0.46, 0.1), (0.56, 0.22), (0.4, 0.32)]), m_poly([(0.5, 0.3), (0.62, 0.08), (0.76, 0.18), (0.66, 0.32)]))
            img.alpha_composite(solid3d(pap, (255, 255, 255), (210, 196, 240), depth=8, shadow=False, gloss=False))
        lid = mask_of(lambda d: (d.rounded_rectangle((S * 0.14, S * 0.22, S * 0.86, S * 0.31), radius=20, fill=255),
                                 d.rounded_rectangle((S * 0.42, S * 0.15, S * 0.58, S * 0.23), radius=12, fill=255)))
        img.alpha_composite(solid3d(lid, LAV, VIOLET, depth=14, shadow=False))
        return glyph(img, m_bolt(0.5, 0.6, 0.24), depth=4)
    I['S7Rd-RecycleEmpty'] = bin_(False)
    I['S7Rd-RecycleFull'] = bin_(True)
    # files
    files = {
        'File-Unknown': ('?', (120, 110, 140)), 'File-Generic': ('', VIOLET), 'File-TXT': ('TXT', (110, 90, 170)),
        'File-LOG': ('LOG', (100, 100, 130)), 'File-MD': ('MD', (70, 70, 90)), 'File-INI': ('INI', (90, 90, 120)),
        'File-JSON': ('{ }', (200, 140, 30)), 'File-XML': ('XML', (230, 110, 40)), 'File-CSV': ('CSV', (40, 160, 90)),
        'File-DOC': ('DOC', (40, 100, 220)), 'File-RTF': ('RTF', (60, 110, 200)), 'Spreadsheet': ('XLS', (30, 150, 80)),
        'Presentation': ('PPT', (225, 90, 40)), 'PDF': ('PDF', (220, 40, 60)), 'File-ZIP': ('ZIP', (200, 150, 30)),
        'File-ISO': ('ISO', (90, 90, 120)), 'File-Image': ('', (60, 160, 200)), 'File-Audio': ('', PINK),
        'File-Video': ('', (200, 40, 90)), 'File-PowerShell': ('PS', (30, 80, 170)), 'File-BAT': ('BAT', (60, 60, 70)),
        'File-PY': ('PY', (50, 110, 180)), 'File-JS': ('JS', (210, 180, 20)), 'File-HTML': ('HTML', (225, 80, 40)),
        'File-CSS': ('CSS', (40, 110, 220)), 'File-CPP': ('C++', (40, 90, 170)), 'File-CS': ('C#', (110, 50, 180)),
        'File-JAVA': ('JAVA', (200, 70, 40)), 'File-SQL': ('SQL', (40, 130, 160)), 'File-SH': ('SH', (50, 50, 60)),
        'File-DLL': ('DLL', (110, 100, 130)), 'File-SYS': ('SYS', (120, 60, 60)), 'File-MSI': ('MSI', (60, 120, 200)),
        'File-APK': ('APK', (60, 170, 80)), 'File-Torrent': ('TOR', (60, 150, 90)), 'File-Font': ('Aa', (90, 60, 160)),
    }
    syms = {'File-Image': m_mount(0.5, 0.32, 0.8), 'File-Audio': m_note(0.5, 0.33, 0.8), 'File-Video': m_play(0.5, 0.31, 0.9),
            'File-Generic': m_bolt(0.5, 0.33, 0.28)}
    for name, (label, band) in files.items():
        I['S7Rd-3D-' + name] = page(label, mix(band, VIOLET, 0.25), syms.get(name))
    for name in ('File-Image', 'File-Audio', 'File-Video', 'File-Generic'):
        lab = {'File-Image': 'IMG', 'File-Audio': 'AUDIO', 'File-Video': 'VIDEO', 'File-Generic': 'FILE'}[name]
        I['S7Rd-3D-' + name] = page(lab, mix(files[name][1], VIOLET, 0.25), syms[name])
    return I


def save_ico(img, path):
    """Multi-size .ico: each size downsampled separately and lightly sharpened."""
    base = img.resize((256, 256), Image.LANCZOS)
    frames = []
    for z in SIZES:
        f = img.resize((z, z), Image.LANCZOS)
        if z <= 32:
            f = f.filter(ImageFilter.UnsharpMask(radius=0.6, percent=60, threshold=0))
        frames.append(f)
    base.save(path, format='ICO', sizes=[(z, z) for z in SIZES], append_images=frames[:-1])


def brand_assets(root, app):
    """Branding/S7Rd-OEM-Logo.bmp (Settings > About) and AccountPicture/S7Rd-Account-*.png."""
    bdir = os.path.join(root, 'Branding'); adir = os.path.join(root, 'AccountPicture')
    os.makedirs(bdir, exist_ok=True); os.makedirs(adir, exist_ok=True)
    oem = Image.new('RGBA', (120, 120), (255, 255, 255, 255))
    oem.alpha_composite(app.resize((112, 112), Image.LANCZOS), (4, 2))
    oem.convert('RGB').save(os.path.join(bdir, 'S7Rd-OEM-Logo.bmp'))
    # account picture: glowing 3D bolt on a deep violet radial background (Windows crops it to a circle)
    A = 896
    bg = Image.new('RGB', (A, A), BG)
    glow = Image.new('L', (A, A), 0)
    ImageDraw.Draw(glow).ellipse((A * 0.12, A * 0.12, A * 0.88, A * 0.88), fill=255)
    bg.paste(DEEP, (0, 0), glow.filter(ImageFilter.GaussianBlur(A * 0.16)).point(lambda v: int(v * 0.85)))
    bm = Image.new('L', (S, S), 0)
    ImageDraw.Draw(bm).polygon(bolt_pts(S * 0.5, S * 0.46, S * 0.74), fill=255)
    b3 = glyph(Image.new('RGBA', (S, S), (0, 0, 0, 0)), bm, depth=30)
    pic = bg.convert('RGBA')
    pic.alpha_composite(b3.resize((int(A * 0.86), int(A * 0.86)), Image.LANCZOS), (int(A * 0.07), int(A * 0.06)))
    for z in (32, 40, 48, 96, 192, 208, 240, 448):
        pic.resize((z, z), Image.LANCZOS).convert('RGB').save(os.path.join(adir, 'S7Rd-Account-%d.png' % z))


def main():
    root = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('--') else '.'
    sheet = sys.argv[sys.argv.index('--sheet') + 1] if '--sheet' in sys.argv else None
    top = os.path.join(root, 'Icons'); d3 = os.path.join(top, '3D', 'ICO'); png = os.path.join(top, '3D', 'PNG')
    for p in (top, d3, png):
        os.makedirs(p, exist_ok=True)
    icons = build()
    for name, img in icons.items():
        dest = top if name in ('S7Rd-App', 'S7Rd-RecycleEmpty', 'S7Rd-RecycleFull') else d3
        save_ico(img, os.path.join(dest, name + '.ico'))
        img.resize((256, 256), Image.LANCZOS).save(os.path.join(png, name + '.png'))
    print('wrote %d icons to %s' % (len(icons), top))
    brand_assets(root, icons['S7Rd-App'])
    if sheet:
        names = list(icons)
        cols = 10; rows = (len(names) + cols - 1) // cols
        sh = Image.new('RGBA', (cols * 140, rows * 160), BG + (255,))
        dr = ImageDraw.Draw(sh); f = font(11)
        for i, n in enumerate(names):
            x, y = (i % cols) * 140, (i // cols) * 160
            sh.alpha_composite(icons[n].resize((112, 112), Image.LANCZOS), (x + 14, y + 8))
            sh.alpha_composite(icons[n].resize((32, 32), Image.LANCZOS), (x + 4, y + 120))
            dr.text((x + 70, y + 150), n.replace('S7Rd-3D-', '').replace('S7Rd-', ''), font=f, anchor='mm', fill=(200, 180, 240))
        sh.convert('RGB').save(sheet)


if __name__ == '__main__':
    main()

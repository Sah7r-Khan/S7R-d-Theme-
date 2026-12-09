#!/usr/bin/env python3
"""S7R-d [BUILT DIFFERENT] - static cursor set generator.

Writes the 15 static .cur files the installer maps (Arrow, Help, Cross, IBeam, Pen, No,
4 resize cursors, Move, UpArrow, Hand, Pin, Person). Each file holds 32, 48, 64, 96 and
128 px images (32-bit colour + alpha, transparent background) so cursors stay sharp at
every display scale and cursor size. The animated .ani cursors are separate files.

    python3 make-s7rd-cursors.py [package_root] [--sheet sheet.png]
"""
import math, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops
from scipy import ndimage

K = 4                          # supersampling factor
U = 32                         # design grid: 32 x 32 units
SIZES = [32, 48, 64, 96, 128]
VIOLET, LAV, FACET, DEEP = (138, 43, 226), (181, 124, 255), (226, 200, 255), (112, 52, 214)
BOLT = [(0.64, 0.0), (0.07, 0.55), (0.43, 0.55), (0.25, 1.0), (0.93, 0.36), (0.54, 0.36)]



def shift(im, dx, dy):
    """Move an image without wrap-around (ImageChops.offset wraps)."""
    out = Image.new(im.mode, im.size, 0)
    out.paste(im, (int(dx), int(dy)))
    return out

def P(pts, n):
    s = n * K / U
    return [(x * s, y * s) for x, y in pts]


def render(shapes, n, hot):
    """shapes: list of (kind, data, fill) in design units. Returns RGBA n x n."""
    W = n * K
    fill_m = Image.new('L', (W, W), 0)
    d = ImageDraw.Draw(fill_m)
    s = n * K / U
    for kind, data in shapes:
        if kind == 'poly':
            d.polygon(P(data, n), fill=255)
        elif kind == 'line':
            (x0, y0, x1, y1, w) = data
            d.line((x0 * s, y0 * s, x1 * s, y1 * s), fill=255, width=max(1, int(w * s)))
        elif kind == 'ellipse':
            x0, y0, x1, y1 = data
            d.ellipse((x0 * s, y0 * s, x1 * s, y1 * s), fill=255)
        elif kind == 'ring':
            x0, y0, x1, y1, w = data
            d.ellipse((x0 * s, y0 * s, x1 * s, y1 * s), outline=255, width=int(w * s))
        elif kind == 'rrect':
            x0, y0, x1, y1, r = data
            d.rounded_rectangle((x0 * s, y0 * s, x1 * s, y1 * s), radius=r * s, fill=255)
        elif kind == 'text':
            from PIL import ImageFont
            cx, cy, t, sz = data
            fp = next((f for f in ['/usr/share/fonts/truetype/inter/Inter-Bold.ttf', '/usr/share/fonts/opentype/inter/Inter-Bold.otf',
                                   '/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf'] if os.path.exists(f)), None)
            fnt = ImageFont.truetype(fp, int(sz * s)) if fp else ImageFont.load_default()
            d.text((cx * s, cy * s), t, font=fnt, anchor='mm', fill=255)
        elif kind == 'cut':
            d.polygon(P(data, n), fill=0)
    # white outline (1.4 units) + soft shadow + gradient violet body + gloss
    ow = 1.3 * s                                   # outline width in supersampled pixels
    dist = ndimage.distance_transform_edt(np.asarray(fill_m) < 128)
    outline = Image.fromarray(np.clip((ow + 1 - dist) * 255, 0, 255).astype(np.uint8))
    out = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    sh = shift(outline, int(0.6 * s), int(1.0 * s)).filter(ImageFilter.GaussianBlur(1.2 * s)).point(lambda v: int(v * 0.5))
    out.paste((10, 0, 25, 255), (0, 0), sh)
    out.paste((255, 255, 255, 255), (0, 0), outline)
    g = Image.new('RGB', (1, W))
    for y in range(W):
        t = y / (W - 1)
        g.putpixel((0, y), tuple(int(LAV[i] + (DEEP[i] - LAV[i]) * min(1, t * 1.4)) for i in range(3)))
    out.paste(g.resize((W, W)), (0, 0), fill_m)
    gl = Image.new('L', (W, W), 0)
    ImageDraw.Draw(gl).polygon([(0, 0), (W * 0.62, 0), (0, W * 0.62)], fill=70)
    out.paste((255, 255, 255, 255), (0, 0), ImageChops.multiply(gl, fill_m))
    out = np.asarray(out.resize((n, n), Image.LANCZOS)).copy()
    out[out[..., 3] <= 6] = 0                      # fully clear the faint resampling fringe
    return Image.fromarray(out, 'RGBA')


ARROW = [(1, 1), (1, 23), (6.5, 17.8), (10.2, 26.2), (13.6, 24.8), (10, 16.6), (17.2, 16.6)]


def arrow_plus(extra):
    return [('poly', ARROW)] + extra


def double_arrow(angle):
    a = math.radians(angle); c, sn = math.cos(a), math.sin(a)
    base = [(-12, 0), (-6, -6), (-6, -2.2), (6, -2.2), (6, -6), (12, 0), (6, 6), (6, 2.2), (-6, 2.2), (-6, 6)]
    return [('poly', [(16 + x * c - y * sn, 16 + x * sn + y * c) for x, y in base])]


def bolt(cx, cy, h):
    w = h * 0.62
    return ('poly', [(cx + (x - 0.5) * w, cy + (y - 0.5) * h) for x, y in BOLT])


CURSORS = {
    'S7Rd-Arrow': (arrow_plus([]), (1, 1)),
    'S7Rd-Help': (arrow_plus([('text', (23.5, 22, '?', 15))]), (1, 1)),
    'S7Rd-Pin': (arrow_plus([('ellipse', (18, 13, 29, 24)), ('poly', [(19, 21), (28, 21), (23.5, 31)]), ('cut', [(21.5, 16.5), (25.5, 16.5), (25.5, 20.5), (21.5, 20.5)])]), (1, 1)),
    'S7Rd-Person': (arrow_plus([('ellipse', (19.5, 13, 26.5, 20)), ('rrect', (17, 21, 29, 31, 5))]), (1, 1)),
    'S7Rd-Cross': ([('rrect', (14.8, 2, 17.2, 12, 1)), ('rrect', (14.8, 20, 17.2, 30, 1)), ('rrect', (2, 14.8, 12, 17.2, 1)),
                    ('rrect', (20, 14.8, 30, 17.2, 1)), ('ellipse', (14.9, 14.9, 17.1, 17.1))], (16, 16)),
    'S7Rd-IBeam': ([('rrect', (14.9, 4, 17.1, 28, 1)), ('rrect', (10, 2.5, 22, 5, 1.2)), ('rrect', (10, 27, 22, 29.5, 1.2))], (16, 16)),
    'S7Rd-Pen': ([('poly', [(2, 30), (4, 22), (22, 4), (28, 10), (10, 28)]), ('cut', [(5.5, 23.5), (8.5, 26.5), (4, 28)])], (2, 30)),
    'S7Rd-No': ([('ring', (4, 4, 28, 28, 3.4)), ('poly', [(8.6, 6.2), (25.8, 23.4), (23.4, 25.8), (6.2, 8.6)])], (16, 16)),
    'S7Rd-SizeNS': (double_arrow(90), (16, 16)),
    'S7Rd-SizeWE': (double_arrow(0), (16, 16)),
    'S7Rd-SizeNWSE': (double_arrow(45), (16, 16)),
    'S7Rd-SizeNESW': (double_arrow(-45), (16, 16)),
    'S7Rd-SizeAll': (double_arrow(0) + double_arrow(90) + [('ellipse', (13.5, 13.5, 18.5, 18.5))], (16, 16)),
    'S7Rd-UpArrow': ([('poly', [(16, 1), (26, 12), (19.5, 12), (19.5, 30), (12.5, 30), (12.5, 12), (6, 12)])], (16, 1)),
    'S7Rd-Hand': ([('rrect', (9, 1, 14, 18, 2.5)), ('rrect', (13.6, 8, 18.2, 19, 2.3)), ('rrect', (17.8, 9.5, 22.4, 20, 2.3)),
                   ('rrect', (22, 11, 26.4, 21, 2.2)), ('poly', [(3, 15.5), (6, 13.5), (10, 18)]), ('rrect', (6.5, 15, 26.4, 30, 6))], (11, 1)),
}


def cur_bytes(images, hot):
    """CUR container of 32-bit DIB images (+ AND mask) with per-size hotspots."""
    entries, blobs = [], []
    off = 6 + 16 * len(images)
    for im in images:
        n = im.size[0]
        px = im.tobytes('raw', 'BGRA')
        rows = [px[y * n * 4:(y + 1) * n * 4] for y in range(n)][::-1]       # bottom-up
        a = np.asarray(im.getchannel('A'))
        mrow = ((n + 31) // 32) * 32
        m = np.zeros((n, mrow), dtype=np.uint8); m[:, :n] = (a == 0)
        mask = np.packbits(m[::-1], axis=1).tobytes()
        hdr = struct.pack('<IiiHHIIiiII', 40, n, n * 2, 1, 32, 0, len(rows) * n * 4 + len(mask), 0, 0, 0, 0)
        blob = hdr + b''.join(rows) + mask
        hx, hy = int(round(hot[0] * n / U)), int(round(hot[1] * n / U))
        entries.append(struct.pack('<BBBBHHII', n % 256, n % 256, 0, 0, min(hx, n - 1), min(hy, n - 1), len(blob), off))
        off += len(blob); blobs.append(blob)
    return struct.pack('<HHH', 0, 2, len(images)) + b''.join(entries) + b''.join(blobs)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('--') else '.'
    out = os.path.join(root, 'Cursors'); os.makedirs(out, exist_ok=True)
    sheet = []
    for name, (shapes, hot) in CURSORS.items():
        ims = [render(shapes, n, hot) for n in SIZES]
        with open(os.path.join(out, name + '.cur'), 'wb') as f:
            f.write(cur_bytes(ims, hot))
        sheet.append((name, ims[2]))
    print('wrote %d cursors to %s' % (len(CURSORS), out))
    if '--sheet' in sys.argv:
        sh = Image.new('RGBA', (len(sheet) * 80, 90), (240, 236, 248, 255))
        for i, (n, im) in enumerate(sheet):
            sh.alpha_composite(im, (i * 80 + 8, 12))
        sh.convert('RGB').save(sys.argv[sys.argv.index('--sheet') + 1])


if __name__ == '__main__':
    main()

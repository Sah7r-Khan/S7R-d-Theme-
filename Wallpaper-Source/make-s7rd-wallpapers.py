#!/usr/bin/env python3
"""
S7R-d [BUILT DIFFERENT] - advanced 4K wallpaper generator (designs 23-30).

Your portrait is used as a TRANSPARENT layer in every design - never pasted as a photo:
it is turned into contour lines, halftone dots, a glitch hologram, nebula light,
a constellation, a tunnel apparition, crystal glass and a monument reflection.

    python3 make-s7rd-wallpapers.py <portrait-transparent.png> [outdir] [--size 3840x2160]

Needs: numpy, scipy, pillow. Brand fonts: Inter Bold (wordmark), DejaVu Sans Mono (tagline);
falls back to any bold sans if they are missing. Deterministic (fixed seeds).
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage
from scipy.spatial import cKDTree

# ------------------------------------------------------------------ brand
VIOLET = np.array([0x8A, 0x2B, 0xE2]) / 255
LAVENDER = np.array([0xB5, 0x7C, 0xFF]) / 255
FACET = np.array([0xE2, 0xC8, 0xFF]) / 255
DEEP = np.array([0x70, 0x34, 0xD6]) / 255
BG = np.array([0x0B, 0x0B, 0x0E]) / 255
MAGENTA = np.array([0xFF, 0x2D, 0x9E]) / 255
CYAN = np.array([0x4D, 0x7C, 0xFF]) / 255
BOLT = [(0.370, 0), (0.944, 0), (0.537, 0.419), (1, 0.419), (0.185, 1), (0.407, 0.533), (0, 0.533)]

W, H = 3840, 2160


def font(names, size):
    for n in names:
        for d in ('/usr/share/fonts/opentype/inter', '/usr/share/fonts/truetype/dejavu', 'C:/Windows/Fonts', '/usr/share/fonts/truetype'):
            p = os.path.join(d, n)
            if os.path.exists(p):
                return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def F_BOLD(s): return font(['Inter-Bold.otf', 'InterDisplay-Bold.otf', 'segoeuib.ttf', 'DejaVuSans-Bold.ttf'], s)
def F_MONO(s): return font(['DejaVuSansMono.ttf', 'consola.ttf'], s)


# ------------------------------------------------------------------ helpers
def grid():
    y, x = np.mgrid[0:H, 0:W].astype(np.float32)
    return x / W, y / H


def blur(a, sigma):
    """Fast large blur: downscale, gaussian, upscale."""
    if sigma < 6:
        return ndimage.gaussian_filter(a, (sigma, sigma, 0) if a.ndim == 3 else sigma)
    f = max(1, int(sigma / 4))
    small = a[::f, ::f]
    small = ndimage.gaussian_filter(small, (sigma / f, sigma / f, 0) if a.ndim == 3 else sigma / f)
    return ndimage.zoom(small, (a.shape[0] / small.shape[0], a.shape[1] / small.shape[1]) + ((1,) if a.ndim == 3 else ()), order=1)[:a.shape[0], :a.shape[1]]


def base(c0=BG, c1=np.array([0x2A, 0x0F, 0x52]) / 255, cx=0.62, cy=0.55, r=0.9):
    x, y = grid()
    d = np.sqrt(((x - cx) * W / H) ** 2 + (y - cy) ** 2) / r
    t = np.clip(1 - d, 0, 1) ** 1.6
    img = c0[None, None, :] * (1 - t[..., None]) + c1[None, None, :] * t[..., None]
    return img.astype(np.float32)


def vignette(img, strength=0.55):
    x, y = grid()
    d = np.sqrt(((x - 0.5) * 1.2) ** 2 + (y - 0.5) ** 2)
    return img * (1 - strength * np.clip((d - 0.35) / 0.5, 0, 1) ** 1.5)[..., None]


def stars(img, n=1400, seed=1, bright=0.9):
    rng = np.random.default_rng(seed)
    layer = np.zeros((H, W), np.float32)
    xs = rng.integers(0, W, n); ys = rng.integers(0, H, n)
    layer[ys, xs] = rng.random(n) ** 3 * bright
    layer = ndimage.gaussian_filter(layer, 1.2) * 6
    return img + layer[..., None] * FACET[None, None, :]


def add_glow(img, light, sigma=30, amount=1.0):
    return img + blur(light, sigma) * amount + light


def gradient_map(lum, stops):
    """lum 0..1 -> RGB through colour stops [(pos, rgb), ...]."""
    out = np.zeros(lum.shape + (3,), np.float32)
    pos = [s[0] for s in stops]
    for c in range(3):
        out[..., c] = np.interp(lum, pos, [s[1][c] for s in stops])
    return out


def load_portrait(path, height, x_center, y_top=0.0):
    """Portrait scaled to `height` px, placed on a W x H canvas. Returns (lum, alpha) planes."""
    im = Image.open(path).convert('RGBA')
    s = height / im.height
    im = im.resize((max(1, int(im.width * s)), int(height)), Image.LANCZOS)
    cv = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    cv.paste(im, (int(x_center * W - im.width / 2), int(y_top * H)), im)
    a = np.asarray(cv).astype(np.float32) / 255
    lum = (a[..., 0] * 0.3 + a[..., 1] * 0.59 + a[..., 2] * 0.11)
    return lum, a[..., 3]


def fade_mask(bottom=0.35, left=None, right=None):
    x, y = grid()
    m = np.ones((H, W), np.float32)
    if bottom:
        m *= np.clip((1 - y) / bottom, 0, 1) ** 1.2
    if left is not None:
        m *= np.clip((x - left[0]) / (left[1] - left[0]), 0, 1)
    if right is not None:
        m *= np.clip((right[1] - x) / (right[1] - right[0]), 0, 1)
    return m


def ghost(img, lum, alpha, opacity=0.3, stops=None, mask=None):
    stops = stops or [(0, BG), (0.35, DEEP * 0.55), (0.7, LAVENDER * 0.9), (1, FACET)]
    col = gradient_map(np.clip(lum * 1.25, 0, 1), stops)
    a = alpha * opacity * (mask if mask is not None else 1)
    return img * (1 - a[..., None]) + col * a[..., None]


def bolt_poly(cx, cy, h):
    w = h * 0.625
    return [(cx + (px - 0.5) * w, cy + (py - 0.5) * h) for px, py in BOLT]


def draw_bolt3d(img, cx, cy, h, depth=None, glow=1.0, angle=(0.55, 0.75)):
    """Extruded 3D bolt: side walls, gradient face, rim light and glow."""
    depth = depth or h * 0.09
    ss = 2
    L = Image.new('RGBA', (W * ss // 2, H * ss // 2), (0, 0, 0, 0))  # half-res work layer then up
    sc = ss / 2
    d = ImageDraw.Draw(L)
    steps = int(depth)
    for i in range(steps, 0, -1):
        t = i / steps
        ox, oy = angle[0] * i, angle[1] * i
        c = (1 - t) * DEEP + t * (DEEP * 0.45)
        d.polygon([((x + ox) * sc, (y + oy) * sc) for x, y in bolt_poly(cx, cy, h)], fill=tuple(int(v * 255) for v in c) + (255,))
    face = Image.new('L', L.size, 0)
    ImageDraw.Draw(face).polygon([(x * sc, y * sc) for x, y in bolt_poly(cx, cy, h)], fill=255)
    fa = np.asarray(face).astype(np.float32) / 255
    yy = np.linspace(0, 1, L.size[1])[:, None]
    t = np.clip((yy * L.size[1] / sc - (cy - h / 2)) / h, 0, 1)
    grad = gradient_map(t * np.ones_like(fa), [(0, np.array([1.0, 0.92, 1.0])), (0.22, FACET), (0.23, np.array([0xC6, 0xA2, 0xFF]) / 255), (1, DEEP)])
    Ln = np.asarray(L).astype(np.float32) / 255
    rgb = Ln[..., :3] * (1 - fa[..., None]) + grad * fa[..., None]
    alpha = np.maximum(Ln[..., 3], fa)
    edge = np.clip(fa - ndimage.grey_erosion(fa, size=(3, 3)), 0, 1)
    rgb = rgb + edge[..., None] * 0.6
    rgb = np.asarray(Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)).astype(np.float32) / 255
    alpha = np.asarray(Image.fromarray((alpha * 255).astype(np.uint8)).resize((W, H), Image.LANCZOS)).astype(np.float32) / 255
    halo = blur(alpha[..., None] * VIOLET[None, None, :], h * 0.12) * 1.6 * glow
    img = img + halo
    return img * (1 - alpha[..., None]) + rgb * alpha[..., None]


def wordmark(img, x, y, size=210, align='left', tagline=True, glow=0.9):
    """S7R-d wordmark (lavender hyphen) + BUILT DIFFERENT tagline, with violet glow and depth."""
    pil = Image.fromarray((np.clip(img, 0, 1) * 255).astype(np.uint8))
    layer = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    fb = F_BOLD(size)
    parts = [('S7R', (255, 255, 255)), ('-', (0xB5, 0x7C, 0xFF)), ('d', (255, 255, 255))]
    widths = [d.textlength(p, font=fb) for p, _ in parts]
    total = sum(widths) + size * 0.04
    x0 = x - total / 2 if align == 'center' else x
    # 3D depth: stacked offsets
    for k in range(int(size * 0.07), 0, -1):
        cx = x0
        shade = (int(150 - 100 * k / (size * 0.07)), int(90 - 70 * k / (size * 0.07)), int(240 - 120 * k / (size * 0.07)), 255)
        for (p, _), w in zip(parts, widths):
            d.text((cx + k * 0.6, y + k * 0.8), p, font=fb, fill=shade)
            cx += w + (size * 0.02 if p == '-' or p == 'S7R' else 0)
    cx = x0
    for (p, col), w in zip(parts, widths):
        d.text((cx, y), p, font=fb, fill=col + (255,))
        cx += w + (size * 0.02 if p == '-' or p == 'S7R' else 0)
    if tagline:
        fm = F_MONO(int(size * 0.15))
        tag = '   '.join(' '.join(w) for w in ['BUILT', 'DIFFERENT'])
        tw = d.textlength(tag, font=fm)
        tx = x - tw / 2 if align == 'center' else x0 + size * 0.03
        d.text((tx, y + size * 1.18), tag, font=fm, fill=(0xB5, 0x7C, 0xFF, 220))
    a = np.asarray(layer).astype(np.float32) / 255
    g = blur(a[..., 3:4] * VIOLET[None, None, :], size * 0.18) * 1.4 * glow
    out = np.asarray(pil).astype(np.float32) / 255 + g
    return out * (1 - a[..., 3:4]) + a[..., :3] * a[..., 3:4]


def lockup(img, x=0.07, y=0.70, size=200):
    """Brand lockup: 3D bolt beside the S7R-d wordmark, bottom-left."""
    img = draw_bolt3d(img, W * x + size * 0.42, H * y + size * 0.62, size * 1.55)
    return wordmark(img, W * x + size * 1.05, H * y, size)


def save(img, path):
    img = np.clip(img, 0, 1)
    # subtle film grain, kills banding in the dark gradients
    rng = np.random.default_rng(99)
    img = np.clip(img + (rng.random(img.shape[:2], dtype=np.float32)[..., None] - 0.5) / 255 * 2.2, 0, 1)
    Image.fromarray((img * 255).astype(np.uint8)).save(path, quality=93, subsampling=0, optimize=True)


# ------------------------------------------------------------------ designs
def d23_contours(P):
    img = vignette(base(cx=0.68))
    lum, a = load_portrait(P, H * 1.05, 0.70)
    sm = ndimage.gaussian_filter(lum * a, 6)
    n = 26
    v = sm * n
    fr = np.abs(v - np.round(v))
    gm = np.hypot(*np.gradient(v)) + 1e-4
    line = np.clip(1 - fr / (gm * 1.6), 0, 1) * (a > 0.05) * fade_mask(0.3)
    col = gradient_map(np.clip(sm * 1.3, 0, 1), [(0, DEEP), (0.6, LAVENDER), (1, FACET)])
    img = add_glow(img, line[..., None] * col * 0.75, 10, 0.9)
    img = ghost(img, lum, a, 0.12, mask=fade_mask(0.4))
    return lockup(img)


def d24_halftone(P):
    img = vignette(base(cx=0.7, r=1.0))
    lum, a = load_portrait(P, H * 1.08, 0.68)
    cell = 22
    y, x = np.mgrid[0:H, 0:W]
    cy = (y // cell) * cell + cell // 2
    cx = ((x + (y // cell % 2) * cell // 2) // cell) * cell + cell // 2 - (y // cell % 2) * cell // 2
    cy = np.clip(cy, 0, H - 1); cx = np.clip(cx, 0, W - 1)
    v = ndimage.gaussian_filter(lum * a, 3)[cy, cx] * fade_mask(0.35)[cy, cx]
    r = np.sqrt(v) * cell * 0.62
    dist = np.hypot(x - cx, y - cy)
    dot = np.clip(r - dist + 0.5, 0, 1) * (r > 0.8)
    col = gradient_map(np.clip(v * 1.4, 0, 1), [(0, DEEP), (0.5, VIOLET), (1, FACET)])
    img = add_glow(img, dot[..., None] * col, 8, 0.6)
    return lockup(img)


def d25_glitch(P):
    img = vignette(base(cx=0.5, cy=0.5))
    lum, a = load_portrait(P, H * 1.0, 0.5)
    rng = np.random.default_rng(25)
    mask = fade_mask(0.35)
    holo = np.zeros((H, W, 3), np.float32)
    for ch, off, c in [(0, -14, MAGENTA), (1, 0, LAVENDER), (2, 14, CYAN)]:
        sh = np.roll(lum * a * mask, off, axis=1)
        holo += sh[..., None] * c[None, None, :] * 0.55
    # horizontal slice displacement
    y0 = 0
    while y0 < H:
        hgt = int(rng.integers(8, 90)); dx = int(rng.normal(0, 30)) if rng.random() < 0.35 else 0
        holo[y0:y0 + hgt] = np.roll(holo[y0:y0 + hgt], dx, axis=1)
        y0 += hgt
    scan = (0.75 + 0.25 * (np.arange(H) % 6 < 3))[:, None, None]
    img = add_glow(img, holo * scan * 0.5, 14, 0.55)
    # scan bars
    for _ in range(6):
        yb = int(rng.integers(0, H)); img[yb:yb + 3] += LAVENDER * 0.25
    return lockup(img, 0.06, 0.72, 190)


def d26_nebula(P):
    rng = np.random.default_rng(26)
    acc = np.zeros((H, W), np.float32)
    q = 4                                              # work at quarter resolution, then upscale once
    small = np.zeros((H // q, W // q), np.float32)
    for sigma, amp in [(90, 1.0), (45, 0.55), (22, 0.32), (11, 0.18), (5, 0.1)]:
        n = ndimage.gaussian_filter(rng.random(small.shape).astype(np.float32), sigma)
        small += amp * (n - n.mean()) / (n.std() + 1e-6)
    acc = ndimage.zoom(small, (H / small.shape[0], W / small.shape[1]), order=1)[:H, :W]
    acc = (acc - acc.min()) / (acc.max() - acc.min())
    neb = np.clip((acc - 0.28) * 1.9, 0, 1) ** 1.3
    col = gradient_map(acc, [(0, BG), (0.3, DEEP * 0.45), (0.5, VIOLET * 0.9), (0.7, MAGENTA * 0.55 + VIOLET * 0.45), (0.92, LAVENDER), (1, FACET)])
    img = base() * 0.6 + col * neb[..., None] * 0.9
    img = stars(img, 2600, 26)
    lum, a = load_portrait(P, H * 1.0, 0.72)
    light = (lum * a * fade_mask(0.35))[..., None] * (LAVENDER * 0.8 + FACET * 0.2)
    img = img + light * 0.38 * (0.5 + neb[..., None])       # screen-like: lit by the nebula
    img = vignette(img, 0.5)
    return lockup(img)


def d27_constellation(P):
    img = stars(vignette(base(cx=0.7)), 900, 27, 0.6)
    lum, a = load_portrait(P, H * 1.05, 0.70)
    sm = ndimage.gaussian_filter(lum * a, 2)
    edge = np.hypot(ndimage.sobel(sm, 0), ndimage.sobel(sm, 1)) * fade_mask(0.3)
    rng = np.random.default_rng(27)
    p = edge.ravel() ** 1.3; p /= p.sum()
    idx = rng.choice(p.size, 2600, replace=False, p=p)
    pts = np.stack([idx % W, idx // W], 1).astype(np.float32)
    tree = cKDTree(pts)
    pairs = tree.query_pairs(34)
    L = Image.new('L', (W, H), 0); dr = ImageDraw.Draw(L)
    for i, j in pairs:
        dr.line([tuple(pts[i]), tuple(pts[j])], fill=70, width=2)
    for x, y in pts:
        r = rng.uniform(1.5, 4.0)
        dr.ellipse([x - r, y - r, x + r, y + r], fill=255)
    lines = np.asarray(L).astype(np.float32)[..., None] / 255
    img = add_glow(img, lines * (LAVENDER * 0.8 + FACET * 0.2), 9, 1.0)
    img = ghost(img, lum, a, 0.10, mask=fade_mask(0.4))
    return lockup(img)


def d28_tunnel(P):
    x, y = grid()
    X = (x - 0.5) * W / H; Y = y - 0.46
    r = np.sqrt(X ** 2 + Y ** 2) + 1e-4
    th = np.arctan2(Y, X)
    z = 0.35 / r                                   # depth
    rings = np.abs(np.sin(z * math.pi * 2.2)) ** 40
    spokes = np.abs(np.sin(th * 12)) ** 60
    fog = np.clip(1 - z / 9, 0, 1)
    light = (rings * 0.9 + spokes * 0.35 * np.clip(z / 3, 0, 1)) * fog * np.clip(r * 3, 0, 1)
    col = gradient_map(np.clip(fog, 0, 1), [(0, DEEP), (0.5, VIOLET), (1, LAVENDER)])
    img = base(cx=0.5, cy=0.46, r=0.7) * 0.7
    img = add_glow(img, light[..., None] * col, 12, 1.1)
    img += (np.clip(0.12 - r, 0, 1) / 0.12)[..., None] ** 2 * FACET * 0.6          # light at the end
    lum, a = load_portrait(P, H * 0.62, 0.5, 0.12)
    img = ghost(img, lum, a, 0.42, stops=[(0, BG * 0), (0.4, DEEP), (0.8, LAVENDER), (1, FACET)], mask=fade_mask(0.42))
    img = vignette(img, 0.6)
    return wordmark(img, W * 0.5, H * 0.76, 210, align='center')


def d29_crystal(P):
    rng = np.random.default_rng(29)
    seeds = rng.random((900, 2)) * [W, H]
    tree = cKDTree(seeds)
    yy, xx = np.mgrid[0:H:2, 0:W:2]
    q = np.stack([xx.ravel(), yy.ravel()], 1)
    dd, ii = tree.query(q, k=2)
    edge = np.clip(1 - (dd[:, 1] - dd[:, 0]) / 3.5, 0, 1).reshape(xx.shape)
    shade = rng.random(len(seeds))[ii[:, 0]].reshape(xx.shape)
    edge = ndimage.zoom(edge, 2, order=1)[:H, :W]; shade = ndimage.zoom(shade, 2, order=0)[:H, :W]
    x, y = grid()
    density = np.clip(x * 1.3 - 0.1, 0, 1)
    img = base(cx=0.7) * (0.75 + 0.5 * shade[..., None] * density[..., None])
    img += (shade * density)[..., None] * VIOLET * 0.22
    lum, a = load_portrait(P, H * 1.05, 0.70)
    # portrait seen through glass: each shard shifts it slightly
    shift = ((shade - 0.5) * 24).astype(int)
    rows = np.arange(H)[:, None]; cols = np.clip(np.arange(W)[None, :] + shift, 0, W - 1)
    lumg, ag = lum[rows, cols], a[rows, cols]
    img = ghost(img, lumg, ag, 0.30, mask=fade_mask(0.38))
    img = add_glow(img, (edge * density * 0.55)[..., None] * LAVENDER, 6, 0.8)
    img = vignette(img, 0.5)
    return lockup(img)


def d30_monument(P):
    x, y = grid()
    floor_y = 0.70
    img = base(cx=0.5, cy=0.45, r=0.8)
    lum, a = load_portrait(P, H * 0.95, 0.5, -0.02)
    img = ghost(img, lum, a, 0.26, mask=fade_mask(0.30) * np.clip((floor_y - y) / 0.15, 0, 1))
    # perspective floor grid
    fy = np.clip(y - floor_y, 1e-4, None)
    zf = 0.08 / fy
    gx = np.abs(((x - 0.5) * zf * 9) % 1 - 0.5)
    gz = np.abs((zf * 3) % 1 - 0.5)
    gridl = (np.clip(1 - gx / (0.02 * zf), 0, 1) + np.clip(1 - gz / (0.03 * zf), 0, 1)) * (y > floor_y) * np.clip(1 - zf / 6, 0, 1)
    img = add_glow(img, np.clip(gridl, 0, 1)[..., None] * VIOLET * 0.55, 8, 0.8)
    img[int(floor_y * H):int(floor_y * H) + 3] += LAVENDER * 0.6
    img = draw_bolt3d(img, W * 0.5, H * 0.40, 900, depth=80)
    # glossy reflection of everything above the floor
    fl = int(floor_y * H)
    refl = img[max(0, 2 * fl - H):fl][::-1]
    n = min(len(refl), H - fl)
    fade = np.linspace(0.38, 0, n)[:, None, None]
    img[fl:fl + n] = img[fl:fl + n] * (1 - fade) + refl[:n] * fade
    img = vignette(img, 0.55)
    return wordmark(img, W * 0.5, H * 0.78, 190, align='center')


DESIGNS = [
    ('S7Rd-Rotate-23-PortraitContours-4K.jpg', d23_contours),
    ('S7Rd-Rotate-24-Halftone-4K.jpg', d24_halftone),
    ('S7Rd-Rotate-25-GlitchHologram-4K.jpg', d25_glitch),
    ('S7Rd-Rotate-26-Nebula-4K.jpg', d26_nebula),
    ('S7Rd-Rotate-27-Constellation-4K.jpg', d27_constellation),
    ('S7Rd-Rotate-28-NeonTunnel-4K.jpg', d28_tunnel),
    ('S7Rd-Rotate-29-CrystalGlass-4K.jpg', d29_crystal),
    ('S7Rd-Rotate-30-BoltMonument-4K.jpg', d30_monument),
]

if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    if '--size' in sys.argv:
        W, H = map(int, sys.argv[sys.argv.index('--size') + 1].split('x'))
        args = [a for a in args if 'x' not in a or os.path.exists(a)]
    if not args:
        sys.exit(__doc__)
    portrait = args[0]
    out = args[1] if len(args) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'Wallpapers')
    only = os.environ.get('ONLY')
    os.makedirs(out, exist_ok=True)
    for name, fn in DESIGNS:
        if only and only not in name:
            continue
        save(fn(portrait), os.path.join(out, name))
        print('wrote', name)

#!/usr/bin/env python3
"""S7R-d wallpapers, 3840x2160: 30 clean portrait designs + 30 logo-only designs (no photo).

Your photo is never filtered or distorted. It is only RELIT like a studio photo
(exposure, lifted shadows, a soft key light on the face, natural colours kept)
and placed at its own resolution with clean cut-out edges. All styling (light,
glow, shapes, wordmark) sits BEHIND or BESIDE the portrait, never on the face.

    python3 make-s7rd-portrait-clean.py <portrait_cutout.png> [outdir]
    ONLY=Studio python3 make-s7rd-portrait-clean.py portrait.png .     # matching designs only
    LIGHT=0     python3 make-s7rd-portrait-clean.py portrait.png .     # keep the photo as shot
"""
import importlib.util, math, os, sys
import numpy as np
from PIL import Image, ImageDraw

_spec = importlib.util.spec_from_file_location('wp', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make-s7rd-wallpapers.py'))
wp = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(wp)
W, H = wp.W, wp.H
BG, VIOLET, LAV, FACET, DEEP, MAG = wp.BG, wp.VIOLET, wp.LAVENDER, wp.FACET, wp.DEEP, wp.MAGENTA
C = lambda h: np.array([int(h[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255

THEMES = {   # main glow, accent, background tint
    'violet':  (VIOLET, LAV, C('#2C0F55')),
    'magenta': (MAG * 0.8 + VIOLET * 0.2, C('#FF7AD0'), C('#3A0A3A')),
    'indigo':  (C('#5B4BFF'), C('#8FB4FF'), C('#141A55')),
    'royal':   (C('#7A2BFF'), C('#FFC2F0'), C('#250B4A')),
}


# ------------------------------------------------------------------ portrait
def relight(rgb, amount=1.0):
    """Studio relight: exposure, lifted shadows, soft face key light. Hue is preserved."""
    if amount <= 0:
        return rgb
    h, w = rgb.shape[:2]
    L = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    L2 = 1 - (1 - np.clip(L * (1 + 0.22 * amount), 0, 1)) ** (1 + 0.55 * amount)
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.sqrt(((xx - w * 0.5) / (w * 0.34)) ** 2 + ((yy - h * 0.42) / (h * 0.30)) ** 2)
    L2 = np.clip(L2 * (1 + 0.16 * amount * np.exp(-d ** 2 * 1.4)), 0, 1)
    L2 = np.where(L2 > 0.85, 0.85 + (L2 - 0.85) * 0.5, L2)            # soft highlight shoulder
    out = rgb * np.minimum((L2 + 1e-4) / (L + 1e-4), 3.0)[..., None]
    m = out.mean(-1, keepdims=True)
    return np.clip(m + (out - m) * (1 + 0.03 * amount), 0, 1)


class Portrait:
    _cache = {}

    def __init__(self, path, x_center=0.70, light=1.0):
        key = (path, light)
        if key not in Portrait._cache:
            a = np.asarray(Image.open(path).convert('RGBA')).astype(np.float32) / 255
            h_, w_ = a.shape[:2]
            xs = np.arange(w_, dtype=np.float32)
            side = np.clip(np.minimum(xs, w_ - 1 - xs) / (w_ * 0.16), 0, 1) ** 1.4   # soften the straight shoulder cuts
            low = np.clip((np.arange(h_, dtype=np.float32)[:, None] / h_ - 0.62) / 0.38, 0, 1)
            a[..., 3] *= 1 - (1 - side[None, :]) * low
            a[..., :3] = relight(a[..., :3], light)
            Portrait._cache[key] = a
        a = Portrait._cache[key]
        self.h, self.w = a.shape[:2]
        self.x0 = int(x_center * W - self.w / 2); self.y0 = H - self.h
        self.rgb = np.zeros((H, W, 3), np.float32); self.a = np.zeros((H, W), np.float32)
        xs0, xs1 = max(0, self.x0), min(W, self.x0 + self.w)
        self.rgb[self.y0:, xs0:xs1] = a[:, xs0 - self.x0:xs1 - self.x0, :3]
        self.a[self.y0:, xs0:xs1] = a[:, xs0 - self.x0:xs1 - self.x0, 3]
        self.cx = x_center * W
        self.face_y = self.y0 + self.h * 0.45

    def rim(self, color, width=26, amount=1.0):
        halo = wp.blur(self.a[..., None], width) * (1 - self.a[..., None])
        return halo * color[None, None, :] * 1.6 * amount

    def over(self, bg):
        return bg * (1 - self.a[..., None]) + self.rgb * self.a[..., None]


# ------------------------------------------------------------------ helpers
def layer(draw_fn):
    m = Image.new('L', (W, H), 0); draw_fn(ImageDraw.Draw(m))
    return np.asarray(m).astype(np.float32)[..., None] / 255


def neon(img, draw_fn, color, sigma=36, core=1.0):
    a = layer(draw_fn)
    return img + wp.blur(a * color[None, None, :], sigma) * 1.5 + a * (color * 0.45 + 0.55)[None, None, :] * core


def rng(seed):
    return np.random.default_rng(seed)


def brand(img, P, T, style='auto'):
    """Wordmark on the free side of the picture."""
    if style == 'none':
        return img
    def backing(x):                              # soft dark pad so busy backgrounds never fight the text
        m = layer(lambda d: d.ellipse(((x - 0.05) * W, 0.60 * H, (x + 0.28) * W, 0.89 * H), fill=255))
        return img * (1 - 0.55 * wp.blur(m, 110))
    if P.cx < W * 0.42:                          # portrait on the left -> text on the right
        return wp.lockup(backing(0.66), 0.66, 0.68, 200)
    if P.cx > W * 0.58:
        return wp.lockup(backing(0.07), 0.07, 0.68, 210)
    return wp.wordmark(img, W * 0.5, H * 0.07, 150, align='center')


# ------------------------------------------------------------------ backgrounds (behind the portrait)
def bg_studio(P, T):
    img = wp.base(BG, T[2] * 1.3, cx=P.cx / W, cy=0.42, r=0.75)
    return wp.vignette(img, 0.5)


def bg_neonhex(P, T):
    img = wp.stars(wp.base(BG, T[2], cx=P.cx / W, cy=0.5, r=0.8), 1500, 3, 0.7)
    cx, cy = P.cx, P.face_y - 60
    hexp = lambda r: [(cx + r * math.cos(math.radians(60 * i + 30)), cy + r * math.sin(math.radians(60 * i + 30))) for i in range(7)]
    img = neon(img, lambda d: d.line(hexp(900), fill=255, width=16, joint='curve'), T[0], 40)
    img = neon(img, lambda d: d.line(hexp(1060), fill=110, width=5, joint='curve'), T[1], 18, 0.5)
    return wp.vignette(img, 0.45)


def bg_synthwave(P, T):
    img = wp.base(BG, T[2], cx=0.5, cy=0.55, r=1.0)
    hz = int(H * 0.66)
    n = 1400; yy = np.linspace(0, 1, n)[:, None] * np.ones((1, n))
    col = wp.gradient_map(yy, [(0, np.array([1.0, 0.9, 0.95])), (0.45, T[1]), (1, T[0])])
    sm = Image.new('L', (n, n), 0); d = ImageDraw.Draw(sm); d.ellipse((0, 0, n - 1, n - 1), fill=255)
    for k in range(9):
        y = 760 + k * 70; d.rectangle((0, y, n, y + 8 + k * 5), fill=0)
    S = np.zeros((H, W, 3), np.float32); A = np.zeros((H, W), np.float32)
    sx, sy = int(P.cx - n / 2), int(P.face_y - 820)
    y0, y1, x0, x1 = max(0, sy), min(H, sy + n), max(0, sx), min(W, sx + n)
    S[y0:y1, x0:x1] = col[y0 - sy:y1 - sy, x0 - sx:x1 - sx]
    A[y0:y1, x0:x1] = np.asarray(sm).astype(np.float32)[y0 - sy:y1 - sy, x0 - sx:x1 - sx] / 255
    A[hz:] = 0
    img = img + wp.blur(A[..., None] * T[1][None, None, :], 80) * 0.6
    img = img * (1 - A[..., None]) + S * A[..., None]
    vx = W * 0.5
    def grid(d):
        for i in range(-30, 31):
            d.line((vx + i * 30, hz, vx + i * 420, H), fill=200, width=4)
        for k in range(1, 22):
            y = hz + (H - hz) * (k / 21) ** 2.2
            d.line((0, y, W, y), fill=200, width=max(2, int(2 + k / 4)))
    ga = layer(grid); ga[:hz] = 0
    img[hz:] *= 0.55
    img = img + wp.blur(ga * T[0][None, None, :], 10) * 1.2 + ga * T[1][None, None, :] * 0.8
    return neon(img, lambda d: d.line((0, hz, W, hz), fill=255, width=6), T[1], 30, 0.8)


def bg_bolt(P, T):
    img = wp.base(BG, T[2] * 1.2, cx=0.55, cy=0.45, r=0.9)
    side = -1 if P.cx >= W * 0.5 else 1
    img = wp.draw_bolt3d(img, P.cx + side * 520, H * 0.47, 1700, glow=1.3)
    return wp.vignette(img, 0.4)


def bg_aurora(P, T):
    img = wp.stars(wp.base(BG, T[2], cx=0.5, cy=0.4, r=1.0), 1200, 5, 0.6)
    x, y = wp.grid()
    for c, yc, amp, f, ph, w in [(T[0], 0.32, 0.07, 3.1, 0.0, 0.05), (T[1], 0.40, 0.05, 2.3, 1.7, 0.035), (LAV, 0.27, 0.06, 4.2, 3.1, 0.03)]:
        centre = yc + amp * np.sin(x * f * math.tau / 2 + ph) + 0.02 * np.sin(x * 11 + ph)
        band = np.exp(-((y - centre) / w) ** 2) * (0.5 + 0.5 * np.sin(x * 7 + ph * 2)) ** 2
        img = img + band[..., None] * c[None, None, :] * 0.85
    return wp.vignette(img, 0.45)


def bg_magazine(P, T):
    img = wp.base(BG, T[2], cx=0.5, cy=0.5, r=0.9)
    m = layer(lambda d: d.text((W * 0.5, H * 0.40), 'S7R-d', font=wp.F_BOLD(900), anchor='mm', fill=255))
    yy = np.linspace(0, 1, H)[:, None] * np.ones((1, W))
    face = wp.gradient_map(np.clip(yy * 1.6 - 0.2, 0, 1), [(0, FACET), (0.5, T[1]), (1, T[0])])
    img = img + wp.blur(m * T[0][None, None, :], 60) * 1.2
    return wp.vignette(img * (1 - m) + face * m, 0.4)


def bg_rings(P, T):
    img = wp.base(BG, T[2], cx=P.cx / W, cy=0.45, r=0.8)
    cx, cy = P.cx, P.face_y - 80
    for k, r in enumerate([620, 800, 1000, 1240, 1520]):
        img = neon(img, lambda d, r=r, k=k: d.ellipse((cx - r, cy - r, cx + r, cy + r), outline=255, width=max(3, 12 - k * 2)),
                   T[0] if k % 2 == 0 else T[1], 30, 0.9 - k * 0.12)
    return wp.vignette(img, 0.45)


def bg_beams(P, T):
    img = wp.base(BG, T[2], cx=0.5, cy=0.5, r=1.0)
    r = rng(7)
    for i in range(9):
        x0 = r.uniform(-0.2, 1.1) * W; w = r.uniform(20, 120)
        img = neon(img, lambda d, x0=x0, w=w: d.line((x0, -100, x0 + H * 0.9, H + 100), fill=int(r.uniform(90, 255)), width=int(w)),
                   T[i % 2], 60, 0.25)
    return wp.vignette(img, 0.5)


def bg_tron(P, T):
    img = wp.base(BG, T[2], cx=0.5, cy=0.62, r=0.8)
    hz = int(H * 0.58)
    def floor(d):
        for i in range(-40, 41):
            d.line((W / 2 + i * 22, hz, W / 2 + i * 520, H), fill=180, width=3)
        for k in range(1, 26):
            y = hz + (H - hz) * (k / 25) ** 2.4
            d.line((0, y, W, y), fill=180, width=2 + k // 6)
    ga = layer(floor); ga[:hz] = 0
    img = img + wp.blur(ga * T[0][None, None, :], 8) + ga * T[1][None, None, :] * 0.6
    x, y = wp.grid()
    img = img + (np.exp(-((y - 0.58) / 0.06) ** 2) * 0.9)[..., None] * T[1][None, None, :]
    return wp.vignette(img, 0.4)


def bg_bokeh(P, T):
    img = wp.base(BG, T[2], cx=P.cx / W, cy=0.4, r=0.9)
    r = rng(11); L = np.zeros((H, W, 3), np.float32)
    for i in range(70):
        cx, cy, rad = r.uniform(0, W), r.uniform(0, H), r.uniform(30, 160)
        a = layer(lambda d: d.ellipse((cx - rad, cy - rad, cx + rad, cy + rad), fill=int(r.uniform(60, 200))))
        L += a * (T[0] if i % 3 else T[1])[None, None, :]
    return wp.vignette(img + wp.blur(L, 14) * 0.7, 0.4)


def bg_split(P, T):
    img = wp.base(BG, T[2] * 0.8, cx=0.5, cy=0.5, r=1.0)
    left = P.cx > W * 0.5
    poly = [(0, 0), (W * 0.47, 0), (W * 0.36, H), (0, H)] if left else [(W, 0), (W * 0.53, 0), (W * 0.64, H), (W, H)]
    m = layer(lambda d: d.polygon(poly, fill=255))
    x, y = wp.grid()
    g = wp.gradient_map(np.clip(y * 0.8 + (x if left else 1 - x) * 0.3, 0, 1), [(0, T[0] * 0.75), (1, T[2] * 0.6)])
    img = img * (1 - m) + g * m
    edge = [poly[1], poly[2]]
    return neon(img, lambda d: d.line(edge, fill=255, width=8), T[1], 30, 0.9)


def bg_lightning(P, T):
    img = wp.stars(wp.base(BG, T[2], cx=0.5, cy=0.3, r=1.0), 900, 8, 0.5)
    r = rng(21)
    def bolt(d, x):
        pts = [(x, 0)]; y = 0
        while y < H * 0.85:
            y += r.uniform(60, 140); x += r.uniform(-90, 90); pts.append((x, y))
            if r.random() < 0.25:
                bx, by = x, y
                for _ in range(4):
                    bx += r.uniform(-120, 120); by += r.uniform(50, 110); d.line([(x, y), (bx, by)], fill=150, width=3)
        d.line(pts, fill=255, width=7, joint='curve')
    for x in (W * 0.12, W * 0.88, W * (0.30 if P.cx > W * 0.5 else 0.70)):
        img = neon(img, lambda d, x=x: bolt(d, x), T[1], 40, 1.0)
    return wp.vignette(img, 0.4)


def bg_circuit(P, T):
    img = wp.base(BG, T[2], cx=P.cx / W, cy=0.5, r=0.9)
    r = rng(5)
    def traces(d):
        for _ in range(90):
            x, y = r.uniform(0, W), r.uniform(0, H)
            for _ in range(int(r.integers(3, 8))):
                if r.random() < 0.5: nx, ny = x + r.choice([-1, 1]) * r.uniform(80, 400), y
                else: nx, ny = x, y + r.choice([-1, 1]) * r.uniform(80, 300)
                d.line((x, y, nx, ny), fill=170, width=4); x, y = nx, ny
            d.ellipse((x - 12, y - 12, x + 12, y + 12), fill=255)
    return wp.vignette(neon(img, traces, T[0], 10, 0.7), 0.5)


def bg_spotlight(P, T):
    img = wp.base(BG, T[2] * 0.6, cx=0.5, cy=0.5, r=1.0)
    x, y = wp.grid()
    xc = P.cx / W
    cone = np.clip(1 - np.abs((x - xc) * W / H) / (0.08 + y * 0.42), 0, 1) ** 1.5 * np.clip(1.15 - y, 0, 1)
    img = img + cone[..., None] * (T[1] * 0.55)[None, None, :]
    fl = np.exp(-(((x - xc) * W / H) / 0.42) ** 2 - ((y - 0.97) / 0.05) ** 2)
    return wp.vignette(img + fl[..., None] * T[0][None, None, :] * 0.9, 0.5)


def bg_nebula(P, T):
    r = rng(17)
    n = r.standard_normal((H // 8, W // 8)).astype(np.float32)
    f = sum(wp.ndimage.gaussian_filter(n, s) * w for s, w in [(18, 1.0), (8, 0.5), (3, 0.2)])
    f = (f - f.min()) / (f.max() - f.min())
    f = np.asarray(Image.fromarray((f * 255).astype(np.uint8)).resize((W, H), Image.BICUBIC)).astype(np.float32) / 255
    col = wp.gradient_map(f, [(0, BG), (0.45, T[2]), (0.65, T[0] * 0.8), (0.85, T[1]), (1, FACET)])
    return wp.vignette(wp.stars(col * 0.85, 1800, 9, 0.8), 0.45)


def bg_bars(P, T):
    img = wp.base(BG, T[2], cx=0.5, cy=0.6, r=1.0)
    r = rng(3); n = 48; bw = W / n
    def bars(d):
        for i in range(n):
            h = (0.25 + 0.6 * abs(math.sin(i * 0.37)) * r.uniform(0.6, 1.0)) * H * 0.7
            d.rounded_rectangle((i * bw + 10, H - h, (i + 1) * bw - 10, H), radius=12, fill=int(120 + 100 * (i % 2)))
    a = layer(bars)
    yy = np.linspace(0, 1, H)[:, None, None]
    img = img + a * (T[1] * (1 - yy) + T[0] * yy) * 0.55 + wp.blur(a * T[0][None, None, :], 30) * 0.6
    return wp.vignette(img, 0.45)


def bg_hexgrid(P, T):
    img = wp.base(BG, T[2], cx=P.cx / W, cy=0.45, r=0.8)
    s = 110
    def hexes(d):
        for row in range(-1, int(H / (s * 1.5)) + 2):
            for col in range(-1, int(W / (s * 1.732)) + 2):
                cx = col * s * 1.732 + (row % 2) * s * 0.866; cy = row * s * 1.5
                pts = [(cx + s * 0.92 * math.cos(math.radians(60 * i + 30)), cy + s * 0.92 * math.sin(math.radians(60 * i + 30))) for i in range(7)]
                d.line(pts, fill=255, width=3)
    a = layer(hexes)
    x, y = wp.grid()
    fall = np.exp(-(((x - P.cx / W) * W / H) ** 2 + (y - 0.45) ** 2) / 0.18)
    img = img + a * (T[0] * 0.25 + T[1] * 0.35 * fall[..., None]) + wp.blur(a * fall[..., None] * T[0][None, None, :], 12) * 0.8
    return wp.vignette(img, 0.5)


def bg_glasscard(P, T):
    img = bg_aurora(P, T)
    cx = P.cx
    x0, x1, y0, y1 = cx - 900, cx + 900, H * 0.14, H + 80
    m = layer(lambda d: d.rounded_rectangle((x0, y0, x1, y1), radius=90, fill=255))
    frost = wp.blur(img, 40) * 0.8 + 0.06
    img = img * (1 - m) + frost * m
    return neon(img, lambda d: d.rounded_rectangle((x0, y0, x1, y1), radius=90, outline=255, width=5), T[1], 16, 0.7)


BG_FUNCS = {'Studio': bg_studio, 'NeonHex': bg_neonhex, 'Synthwave': bg_synthwave, 'BoltPower': bg_bolt, 'Aurora': bg_aurora,
            'Magazine': bg_magazine, 'NeonRings': bg_rings, 'LightBeams': bg_beams, 'GridFloor': bg_tron, 'Bokeh': bg_bokeh,
            'SplitPanel': bg_split, 'Lightning': bg_lightning, 'Circuit': bg_circuit, 'Spotlight': bg_spotlight, 'Nebula': bg_nebula,
            'Equalizer': bg_bars, 'HexGrid': bg_hexgrid, 'GlassCard': bg_glasscard}

# name, background, theme, portrait x-centre, brand style
DESIGNS = [
    ('Studio', 'violet', 0.70), ('NeonHex', 'violet', 0.68), ('Synthwave', 'magenta', 0.68), ('BoltPower', 'violet', 0.70),
    ('Aurora', 'violet', 0.70), ('Magazine', 'violet', 0.50), ('NeonRings', 'violet', 0.70), ('LightBeams', 'royal', 0.68),
    ('GridFloor', 'indigo', 0.68), ('Bokeh', 'magenta', 0.70), ('SplitPanel', 'violet', 0.68), ('Lightning', 'indigo', 0.70),
    ('Circuit', 'violet', 0.70), ('Spotlight', 'royal', 0.50), ('Nebula', 'violet', 0.70), ('Equalizer', 'magenta', 0.70),
    ('HexGrid', 'indigo', 0.70), ('GlassCard', 'violet', 0.70),
    # mirrored layouts and colour variants
    ('Studio', 'magenta', 0.30), ('NeonHex', 'indigo', 0.32), ('BoltPower', 'royal', 0.30), ('Aurora', 'magenta', 0.30),
    ('NeonRings', 'magenta', 0.50), ('Synthwave', 'indigo', 0.50), ('Nebula', 'magenta', 0.30), ('Spotlight', 'violet', 0.30),
    ('Lightning', 'violet', 0.50), ('Magazine', 'indigo', 0.50), ('SplitPanel', 'royal', 0.32), ('GlassCard', 'indigo', 0.30),
]


# logo-only designs (no photo): background, theme, layout
#   center = big name in the middle, stack = 3D bolt above the name, left = name on the left, giant = huge title
PLAIN = [('NeonHex', 'violet', 'stack'), ('Synthwave', 'magenta', 'center'), ('BoltPower', 'violet', 'left'),
         ('Aurora', 'indigo', 'center'), ('NeonRings', 'royal', 'stack'), ('GridFloor', 'violet', 'center'),
         ('Magazine', 'indigo', 'giant'), ('Circuit', 'magenta', 'center'), ('Lightning', 'violet', 'stack'),
         ('Equalizer', 'violet', 'center'), ('HexGrid', 'royal', 'left'), ('Spotlight', 'magenta', 'stack'),
         ('SplitPanel', 'indigo', 'left'), ('Bokeh', 'violet', 'center'), ('GlassCard', 'magenta', 'stack'),
         ('Nebula', 'violet', 'giant'),
         ('Studio', 'violet', 'stack'), ('LightBeams', 'royal', 'center'), ('Bokeh', 'magenta', 'stack'),
         ('Aurora', 'magenta', 'giant'), ('NeonHex', 'indigo', 'center'), ('Synthwave', 'indigo', 'stack'),
         ('Lightning', 'indigo', 'giant'), ('Circuit', 'violet', 'left'), ('Equalizer', 'magenta', 'stack'),
         ('HexGrid', 'violet', 'center'), ('Spotlight', 'royal', 'giant'), ('GridFloor', 'magenta', 'stack'),
         ('NeonRings', 'indigo', 'center'), ('Nebula', 'magenta', 'stack')]


class NoPhoto:
    """Stands in for the portrait: the scene centres on the screen and nothing is pasted."""
    def __init__(self):
        self.cx, self.face_y = W * 0.5, H * 0.5
        self.a = np.zeros((H, W), np.float32)

    def rim(self, *a, **k):
        return 0

    def over(self, bg):
        return bg


def render_plain(bgname, theme, layout):
    T = THEMES[theme]
    img = BG_FUNCS[bgname](NoPhoto(), T)
    def pad(box, k=0.55, sigma=140):
        m = layer(lambda d: d.ellipse(box, fill=255))
        return img * (1 - k * wp.blur(m, sigma))
    if layout == 'left':
        img = pad((W * 0.02, H * 0.58, W * 0.36, H * 0.90))
        return wp.lockup(img, 0.07, 0.68, 230)
    if layout == 'stack':
        img = pad((W * 0.30, H * 0.12, W * 0.70, H * 0.88))
        img = wp.draw_bolt3d(img, W * 0.5, H * 0.36, 820, glow=1.1)
        return wp.wordmark(img, W * 0.5, H * 0.66, 230, align='center')
    if layout == 'giant':
        if bgname != 'Magazine':
            m = layer(lambda d: d.text((W * 0.5, H * 0.46), 'S7R-d', font=wp.F_BOLD(820), anchor='mm', fill=255))
            yy = np.linspace(0, 1, H)[:, None] * np.ones((1, W))
            face = wp.gradient_map(np.clip(yy * 1.6 - 0.2, 0, 1), [(0, FACET), (0.5, T[1]), (1, T[0])])
            img = pad((W * 0.12, H * 0.20, W * 0.88, H * 0.74), 0.5)
            img = img + wp.blur(m * T[0][None, None, :], 60) * 1.2
            img = img * (1 - m) + face * m
        t = layer(lambda d: d.text((W * 0.5, H * 0.80), 'B U I L T    D I F F E R E N T', font=wp.F_MONO(80), anchor='mm', fill=235))
        return img * (1 - t) + FACET[None, None, :] * t
    img = pad((W * 0.22, H * 0.30, W * 0.78, H * 0.70))
    return wp.wordmark(img, W * 0.5, H * 0.44, 360, align='center')


def render(src, bgname, theme, xc, light):
    T = THEMES[theme]
    P = Portrait(src, xc, light)
    img = BG_FUNCS[bgname](P, T)
    img = P.over(img + P.rim(T[1], 26, 0.85))
    if bgname == 'Magazine':
        t = layer(lambda d: d.text((W * 0.5, H * 0.13), 'B U I L T    D I F F E R E N T', font=wp.F_MONO(64), anchor='mm', fill=230))
        return img * (1 - t) + FACET[None, None, :] * t
    return brand(img, P, T)


def main():
    src = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else '.'
    os.makedirs(out, exist_ok=True)
    only = os.environ.get('ONLY'); light = float(os.environ.get('LIGHT', '1'))
    for i, (bgname, theme, xc) in enumerate(DESIGNS, 1):
        name = '%02d-%s-%s' % (i, bgname, theme.capitalize())
        if only and only.lower() not in name.lower():
            continue
        img = np.clip(render(src, bgname, theme, xc, light), 0, 1)
        path = os.path.join(out, 'S7Rd-Portrait-%s-4K.jpg' % name)
        Image.fromarray((img * 255 + 0.5).astype(np.uint8)).save(path, quality=95, subsampling=0, optimize=True)
        print('wrote', path, flush=True)
    for i, (bgname, theme, layout) in enumerate(PLAIN, 1):
        name = '%02d-%s-%s' % (i, bgname, theme.capitalize())
        if only and only.lower() not in ('logo-' + name).lower():
            continue
        img = np.clip(render_plain(bgname, theme, layout), 0, 1)
        path = os.path.join(out, 'S7Rd-Logo-%s-4K.jpg' % name)
        Image.fromarray((img * 255 + 0.5).astype(np.uint8)).save(path, quality=95, subsampling=0, optimize=True)
        print('wrote', path, flush=True)


if __name__ == '__main__':
    main()

#!/usr/bin/env python3
"""S7R-d clean portrait wallpapers (3840x2160).

Your photo is never filtered: it is placed at its own resolution, in its own colours,
with clean cut-out edges. All styling (light, glow, shapes, wordmark) sits BEHIND or
BESIDE the portrait, never on the face.

    python3 make-s7rd-portrait-clean.py <portrait_cutout.png> [outdir]
    ONLY=Studio python3 make-s7rd-portrait-clean.py portrait.png .   # one design
"""
import importlib.util, math, os, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

_spec = importlib.util.spec_from_file_location('wp', os.path.join(os.path.dirname(os.path.abspath(__file__)), 'make-s7rd-wallpapers.py'))
wp = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(wp)
W, H = wp.W, wp.H
BG, VIOLET, LAV, FACET, DEEP, MAG = wp.BG, wp.VIOLET, wp.LAVENDER, wp.FACET, wp.DEEP, wp.MAGENTA


class Portrait:
    """Cut-out at native size (no upscaling = no softness), bottom-aligned."""
    def __init__(self, path, x_center=0.70, scale=1.0):
        im = Image.open(path).convert('RGBA')
        if scale != 1.0:
            im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
        # the photo's shoulders end in straight vertical cuts: fade them out softly
        a = np.asarray(im).astype(np.float32)
        h_, w_ = a.shape[:2]
        xs = np.arange(w_, dtype=np.float32)
        side = np.clip(np.minimum(xs, w_ - 1 - xs) / (w_ * 0.16), 0, 1) ** 1.4
        ys = np.arange(h_, dtype=np.float32)[:, None]
        low = np.clip((ys / h_ - 0.62) / 0.38, 0, 1)            # only below the chin
        a[..., 3] *= 1 - (1 - side[None, :]) * low
        im = Image.fromarray(a.astype(np.uint8), 'RGBA')
        self.w, self.h = im.size
        self.x0 = int(x_center * W - self.w / 2)
        self.y0 = H - self.h
        cv = Image.new('RGBA', (W, H), (0, 0, 0, 0))
        cv.paste(im, (self.x0, self.y0))
        a = np.asarray(cv).astype(np.float32) / 255
        self.rgb, self.a = a[..., :3], a[..., 3]
        self.cx = x_center * W
        self.face_y = self.y0 + self.h * 0.45           # eyes/nose height in this cut-out

    def rim(self, color=LAV, width=26, amount=1.0):
        """Coloured light hugging the silhouette, drawn behind the subject only."""
        halo = wp.blur(self.a[..., None], width) * (1 - self.a[..., None])
        return halo * color[None, None, :] * 1.6 * amount

    def over(self, bg):
        return bg * (1 - self.a[..., None]) + self.rgb * self.a[..., None]


def glow_layer(draw_fn, color, sigma, core=1.0):
    m = Image.new('L', (W, H), 0)
    draw_fn(ImageDraw.Draw(m))
    a = np.asarray(m).astype(np.float32)[..., None] / 255
    return wp.blur(a * color[None, None, :], sigma) * 1.5 + a * (color * 0.5 + 0.5)[None, None, :] * core


def d_studio(P):
    img = wp.base(BG, np.array([0x3A, 0x14, 0x70]) / 255, cx=P.cx / W, cy=0.42, r=0.75)
    img = wp.vignette(img, 0.5) + P.rim(LAV, 30, 0.9)
    img = P.over(img)
    img = wp.draw_bolt3d(img, W * 0.115, H * 0.70, 300)
    return wp.wordmark(img, W * 0.165, H * 0.62, 230)


def d_neonhex(P):
    img = wp.stars(wp.base(BG, np.array([0x22, 0x0B, 0x44]) / 255, cx=P.cx / W, cy=0.5, r=0.8), 1500, 3, 0.7)
    cx, cy, r = P.cx, P.face_y - 60, 900
    pts = [(cx + r * math.cos(math.radians(60 * i + 30)), cy + r * math.sin(math.radians(60 * i + 30))) for i in range(7)]
    img = img + glow_layer(lambda d: d.line(pts, fill=255, width=16, joint='curve'), VIOLET, 40)
    r2 = 1060
    pts2 = [(cx + r2 * math.cos(math.radians(60 * i + 30)), cy + r2 * math.sin(math.radians(60 * i + 30))) for i in range(7)]
    img = img + glow_layer(lambda d: d.line(pts2, fill=110, width=5, joint='curve'), MAG * 0.6 + VIOLET * 0.4, 18, 0.5)
    img = P.over(wp.vignette(img, 0.45) + P.rim(LAV, 24, 0.8))
    return wp.lockup(img, 0.06, 0.70, 200)


def d_synthwave(P):
    img = wp.base(BG, np.array([0x2C, 0x0A, 0x4A]) / 255, cx=0.5, cy=0.55, r=1.0)
    hz = int(H * 0.66)
    # sun behind the head
    sun = Image.new('RGB', (1400, 1400), 0); sm = Image.new('L', (1400, 1400), 0)
    g = np.linspace(0, 1, 1400)[:, None]
    col = wp.gradient_map(g * np.ones((1, 1400)), [(0, np.array([1.0, 0.85, 1.0])), (0.45, np.array([1.0, 0.37, 0.77])), (1, DEEP)])
    ImageDraw.Draw(sm).ellipse((0, 0, 1399, 1399), fill=255)
    d = ImageDraw.Draw(sm)
    for k in range(9):
        y = 760 + k * 70; d.rectangle((0, y, 1400, y + 8 + k * 5), fill=0)
    S = np.zeros((H, W, 3), np.float32); A = np.zeros((H, W), np.float32)
    sx, sy = int(P.cx - 700), int(P.face_y - 820)
    ys, xs = slice(max(0, sy), min(H, sy + 1400)), slice(max(0, sx), min(W, sx + 1400))
    S[ys, xs] = col[ys.start - sy:ys.stop - sy, xs.start - sx:xs.stop - sx]
    A[ys, xs] = np.asarray(sm).astype(np.float32)[ys.start - sy:ys.stop - sy, xs.start - sx:xs.stop - sx] / 255
    A[hz:] = 0
    img = img + wp.blur(A[..., None] * MAG[None, None, :], 80) * 0.6
    img = img * (1 - A[..., None]) + S * A[..., None]
    # perspective grid
    gl = Image.new('L', (W, H), 0); d = ImageDraw.Draw(gl)
    vx = W * 0.5
    for i in range(-30, 31):
        d.line((vx + i * 30, hz, vx + i * 420, H), fill=200, width=4)
    for k in range(1, 22):
        y = hz + (H - hz) * (k / 21) ** 2.2
        d.line((0, y, W, y), fill=200, width=max(2, int(2 + k / 4)))
    ga = np.asarray(gl).astype(np.float32)[..., None] / 255
    ga[:hz] = 0
    img[hz:] = img[hz:] * 0.55
    img = img + wp.blur(ga * VIOLET[None, None, :], 10) * 1.2 + ga * LAV[None, None, :] * 0.8
    img = img + glow_layer(lambda d: d.line((0, hz, W, hz), fill=255, width=6), MAG, 30, 0.8)
    img = P.over(img + P.rim(np.array([1.0, 0.45, 0.8]), 26, 0.8))
    return wp.wordmark(img, W * 0.07, H * 0.16, 260)


def d_bolt(P):
    img = wp.base(BG, np.array([0x30, 0x10, 0x5C]) / 255, cx=0.55, cy=0.45, r=0.9)
    img = wp.draw_bolt3d(img, P.cx - 520, H * 0.47, 1700, glow=1.3)
    img = P.over(wp.vignette(img, 0.4) + P.rim(LAV, 26, 0.9))
    return wp.wordmark(img, W * 0.06, H * 0.70, 230)


def d_aurora(P):
    img = wp.stars(wp.base(BG, np.array([0x1E, 0x0A, 0x3C]) / 255, cx=0.5, cy=0.4, r=1.0), 1200, 5, 0.6)
    x, y = wp.grid()
    for k, (c, yc, amp, f, ph, w) in enumerate([(VIOLET, 0.32, 0.07, 3.1, 0.0, 0.05), (MAG, 0.40, 0.05, 2.3, 1.7, 0.035), (LAV, 0.27, 0.06, 4.2, 3.1, 0.03)]):
        centre = yc + amp * np.sin(x * f * math.tau / 2 + ph) + 0.02 * np.sin(x * 11 + ph)
        band = np.exp(-((y - centre) / w) ** 2) * (0.5 + 0.5 * np.sin(x * 7 + ph * 2)) ** 2
        rays = np.clip(1 - (y - centre) / 0.25, 0, 1) * (y > centre) * band.max(axis=0, keepdims=True) * 0
        img = img + (band + rays)[..., None] * c[None, None, :] * 0.85
    img = P.over(wp.vignette(img, 0.45) + P.rim(LAV, 24, 0.8))
    return wp.lockup(img, 0.07, 0.70, 210)


def d_magazine(P):
    """Huge wordmark BEHIND the subject, like a magazine cover."""
    img = wp.base(BG, np.array([0x26, 0x0C, 0x4C]) / 255, cx=0.5, cy=0.5, r=0.9)
    lay = Image.new('L', (W, H), 0); d = ImageDraw.Draw(lay)
    fnt = wp.F_BOLD(900)
    d.text((W * 0.5, H * 0.40), 'S7R-d', font=fnt, anchor='mm', fill=255)
    m = np.asarray(lay).astype(np.float32)[..., None] / 255
    yy = np.linspace(0, 1, H)[:, None, None]
    face = wp.gradient_map(np.clip(yy[..., 0] * np.ones((1, W)) * 1.6 - 0.2, 0, 1), [(0, FACET), (0.5, LAV), (1, DEEP)])
    img = img + wp.blur(m * VIOLET[None, None, :], 60) * 1.2
    img = img * (1 - m) + face * m
    img = P.over(wp.vignette(img, 0.4) + P.rim(LAV, 24, 0.7))
    fm = wp.F_MONO(64)
    t = Image.new('L', (W, H), 0)
    ImageDraw.Draw(t).text((W * 0.5, H * 0.13), 'B U I L T    D I F F E R E N T', font=fm, anchor='mm', fill=230)
    ta = np.asarray(t).astype(np.float32)[..., None] / 255
    return img * (1 - ta) + FACET[None, None, :] * ta


DESIGNS = [('01-Studio', d_studio, 0.70), ('02-NeonHex', d_neonhex, 0.68), ('03-Synthwave', d_synthwave, 0.68),
           ('04-BoltPower', d_bolt, 0.70), ('05-Aurora', d_aurora, 0.70), ('06-Magazine', d_magazine, 0.50)]


def main():
    src = sys.argv[1]; out = sys.argv[2] if len(sys.argv) > 2 else '.'
    os.makedirs(out, exist_ok=True)
    only = os.environ.get('ONLY')
    for name, fn, xc in DESIGNS:
        if only and only.lower() not in name.lower():
            continue
        img = fn(Portrait(src, xc))
        path = os.path.join(out, 'S7Rd-Portrait-%s-4K.jpg' % name)
        img = np.clip(img, 0, 1)
        Image.fromarray((img * 255 + 0.5).astype(np.uint8)).save(path, quality=96, subsampling=0, optimize=True)
        print('wrote', path)


if __name__ == '__main__':
    main()

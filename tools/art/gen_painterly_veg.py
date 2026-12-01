"""Painterly vegetation and oasis textures for the journey (owner: keep the old
plants, change their textures). Run:

    python3 tools/art/gen_painterly_veg.py

Writes game/art/painterly/<name>.png with the SAME atlas layouts as the
pixel-art sprites in game/art/pixel/ (cards root at the bottom centre of each
cell), so Vegetation / Oasis geometry and UVs are unchanged. Every shape is
painted from scratch with smooth, anti-aliased vector strokes (4x supersampled)
and soft gradients: dark roots and cores, light warm tips, a subtle darker
rim, low-frequency brush noise. Tiling textures are seamless.
"""
import math
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DST = os.path.join(ROOT, "game", "art", "painterly")
SS = 4  # supersampling


def hexc(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (a,)


def lerp(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(len(a)))


def ramp3(pal, t):
    a, b, c = (hexc(p) for p in pal)
    return lerp(a, b, t / 0.5) if t < 0.5 else lerp(b, c, (t - 0.5) / 0.5)


GRASS = ["#3b4520", "#7f8c3c", "#e0cc72"]
LEAF = ["#22341a", "#5e7d2e", "#cfc760"]
PALM = ["#1d3a1c", "#4d7d30", "#c4cc62"]
REED = ["#213f1e", "#5a8c3c", "#cfd078"]
TWIG = ["#332016", "#6e4a30", "#b58a60"]
BOOT = ["#3a2616", "#80603c", "#cba576"]
DATES = ["#481c0a", "#a8521e", "#f0a858"]


class Atlas:
    def __init__(self, cell_w, cell_h, cols, rows):
        self.cw, self.ch, self.cols, self.rows = cell_w * SS, cell_h * SS, cols, rows
        self.img = Image.new("RGBA", (self.cw * cols, self.ch * rows), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)

    def origin(self, i):
        return (i % self.cols) * self.cw, (i // self.cols) * self.ch

    def save(self, name, tint_rim=True):
        img = self.img.resize((self.img.width // SS, self.img.height // SS), Image.LANCZOS)
        a = np.asarray(img, dtype=np.float32) / 255.0
        if tint_rim:
            # painted outline: darken colour slightly where alpha falls off
            al = a[..., 3]
            soft = np.asarray(Image.fromarray((al * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(1.6)), dtype=np.float32) / 255.0
            a[..., :3] *= (0.8 + 0.2 * np.clip(soft * 1.6 - 0.3, 0, 1))[..., None]
        # brush noise
        rng = np.random.default_rng(abs(hash(name)) % 10000)
        n = rng.random((max(2, img.height // 10), max(2, img.width // 10))).astype(np.float32)
        n = np.asarray(Image.fromarray((n * 255).astype(np.uint8)).resize(img.size, Image.BICUBIC), dtype=np.float32) / 255.0
        a[..., :3] *= (0.94 + 0.1 * n)[..., None]
        # bleed colour under transparent texels (no dark fringes in mips)
        rgb = Image.fromarray((np.clip(a[..., :3], 0, 1) * 255).astype(np.uint8))
        bled = np.asarray(rgb.filter(ImageFilter.MaxFilter(7)), dtype=np.float32) / 255.0
        a[..., :3] = np.where(a[..., 3:4] > 0.05, a[..., :3], bled)
        os.makedirs(DST, exist_ok=True)
        Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(DST, name + ".png"))
        print(name, img.size)


def blade(d, x0, y0, length, width, curve, pal, steps=24, lean=0.0):
    """A tapered curved blade from root (x0, y0) upward; colour root -> tip."""
    pts_l, pts_r = [], []
    for k in range(steps + 1):
        t = k / steps
        x = x0 + (curve * t * t + lean * t) * length
        y = y0 - t * length
        w = width * (1 - t) ** 0.85 + width * 0.04
        dx = 2 * curve * t + lean
        nx, ny = 1.0, dx
        ln = math.hypot(nx, ny)
        pts_l.append((x - w * nx / ln, y - w * ny / ln * 0.0))
        pts_r.append((x + w * nx / ln, y))
    # paint in bands so the gradient follows the blade
    for k in range(steps):
        t = (k + 0.5) / steps
        col = ramp3(pal, 0.12 + 0.85 * t)
        poly = [pts_l[k], pts_l[k + 1], pts_r[k + 1], pts_r[k]]
        d.polygon(poly, fill=col)


def ellipse(d, cx, cy, rx, ry, col, angle=0.0, n=28):
    pts = []
    for k in range(n):
        a = 2 * math.pi * k / n
        x, y = rx * math.cos(a), ry * math.sin(a)
        ca, sa = math.cos(angle), math.sin(angle)
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    d.polygon(pts, fill=col)


def grass():
    at = Atlas(64, 64, 6, 2)
    rng = random.Random(3)
    for i in range(12):
        ox, oy = at.origin(i)
        root = (ox + at.cw * 0.5, oy + at.ch - 2)
        for b in range(rng.randint(2, 4)):
            blade(at.d, root[0] + rng.uniform(-6, 6) * SS, root[1], at.ch * rng.uniform(0.55, 0.97),
                  rng.uniform(2.6, 4.2) * SS, rng.uniform(-0.35, 0.35), GRASS, lean=rng.uniform(-0.15, 0.15))
    at.save("veg_grass")


def flower():
    at = Atlas(64, 64, 2, 1)
    for i, petal in enumerate([hexc("#f2d27a"), hexc("#e8946a")]):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        blade(at.d, cx, oy + at.ch - 2, at.ch * 0.7, 2.0 * SS, 0.1, GRASS)
        hy = oy + at.ch * 0.3
        for k in range(6):
            a = k * math.pi / 3
            ellipse(at.d, cx + math.cos(a) * 7 * SS, hy + math.sin(a) * 7 * SS, 6 * SS, 3.5 * SS, petal, a)
        ellipse(at.d, cx, hy, 4 * SS, 4 * SS, hexc("#8a4a1e"))
    at.save("veg_flower")


def leaf_spray(name, cols, cell_w, cell_h, n_leaflets, pal, seed):
    """Acacia: a small twig with pairs of oval leaflets (bipinnate look)."""
    at = Atlas(cell_w, cell_h, cols, 1)
    rng = random.Random(seed)
    for i in range(cols):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        top = oy + at.ch * 0.08
        bot = oy + at.ch - 2
        at.d.line([(cx, bot), (cx + rng.uniform(-3, 3) * SS, top)], fill=hexc(TWIG[1]), width=max(2, int(1.2 * SS)))
        for k in range(n_leaflets):
            t = (k + 0.5) / n_leaflets
            y = bot - (bot - top) * t
            for s in (-1, 1):
                col = ramp3(pal, 0.25 + 0.6 * t + rng.uniform(-0.1, 0.1))
                ellipse(at.d, cx + s * at.cw * 0.2, y, at.cw * 0.2, at.ch / n_leaflets * 0.42, col, s * 0.35)
    at.save(name)


def palm_leaflet():
    at = Atlas(48, 256, 3, 1)
    rng = random.Random(9)
    for i in range(3):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        steps = 40
        for k in range(steps):
            t0, t1 = k / steps, (k + 1) / steps
            w0 = at.cw * 0.46 * math.sin(math.pi * min(1.0, t0 * 1.15 + 0.04)) ** 0.7
            w1 = at.cw * 0.46 * math.sin(math.pi * min(1.0, t1 * 1.15 + 0.04)) ** 0.7
            y0 = oy + at.ch - 2 - t0 * (at.ch - 4)
            y1 = oy + at.ch - 2 - t1 * (at.ch - 4)
            col = ramp3(PALM, 0.15 + 0.8 * t1 + (i - 1) * 0.05)
            at.d.polygon([(cx - w0, y0), (cx - w1, y1), (cx + w1, y1), (cx + w0, y0)], fill=col)
        at.d.line([(cx, oy + at.ch - 2), (cx, oy + 4)], fill=hexc(PALM[2], 200), width=max(1, SS))
    at.save("veg_palm_leaflet")


def reed():
    at = Atlas(48, 128, 3, 1)
    rng = random.Random(4)
    for i in range(3):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        for b in range(3):
            blade(at.d, cx + rng.uniform(-8, 8) * SS, oy + at.ch - 2, at.ch * rng.uniform(0.7, 0.98),
                  rng.uniform(2.4, 3.4) * SS, rng.uniform(-0.15, 0.15), REED)
        if i != 1:
            ellipse(at.d, cx + 1 * SS, oy + at.ch * 0.22, 3.4 * SS, 10 * SS, hexc("#6a3e20"))
    at.save("veg_reed")


def twig():
    at = Atlas(64, 64, 3, 1)
    rng = random.Random(5)

    def branch(x, y, ang, length, depth, width):
        if depth == 0 or length < 3 * SS:
            return
        x2 = x + math.cos(ang) * length
        y2 = y - math.sin(ang) * length
        col = ramp3(TWIG, 0.3 + 0.15 * (4 - depth))
        at.d.line([(x, y), (x2, y2)], fill=col, width=max(1, int(width)))
        for s in (-1, 1):
            branch(x2, y2, ang + s * rng.uniform(0.35, 0.7), length * rng.uniform(0.55, 0.75), depth - 1, width * 0.65)

    for i in range(3):
        ox, oy = at.origin(i)
        branch(ox + at.cw * 0.5, oy + at.ch - 2, math.pi / 2 + rng.uniform(-0.2, 0.2), at.ch * 0.38, 4, 2.6 * SS)
    at.save("veg_twig")


def palm_boot():
    at = Atlas(64, 20, 4, 1)
    for i in range(4):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        steps = 12
        for k in range(steps):
            t0, t1 = k / steps, (k + 1) / steps
            w0 = at.cw * 0.48 * (1 - t0 * 0.8)
            w1 = at.cw * 0.48 * (1 - t1 * 0.8)
            y0 = oy + at.ch - 1 - t0 * (at.ch - 2)
            y1 = oy + at.ch - 1 - t1 * (at.ch - 2)
            at.d.polygon([(cx - w0, y0), (cx - w1, y1), (cx + w1, y1), (cx + w0, y0)], fill=ramp3(BOOT, 0.2 + 0.7 * t1))
        for f in range(6):
            fx = cx + (f - 2.5) * at.cw * 0.12
            at.d.line([(fx, oy + at.ch - 1), (cx + (fx - cx) * 0.3, oy + 2)], fill=hexc(BOOT[0], 160), width=max(1, SS // 2))
    at.save("veg_palm_boot")


def dates():
    at = Atlas(48, 36, 2, 1)
    rng = random.Random(6)
    for i in range(2):
        ox, oy = at.origin(i)
        cx = ox + at.cw * 0.5
        at.d.line([(cx, oy + 1), (cx, oy + at.ch * 0.4)], fill=hexc("#c8a050"), width=max(1, SS))
        for k in range(16):
            x = cx + rng.uniform(-0.32, 0.32) * at.cw
            y = oy + at.ch * rng.uniform(0.35, 0.9)
            ellipse(at.d, x, y, 2.6 * SS, 3.6 * SS, ramp3(DATES, rng.uniform(0.25, 0.85)))
    at.save("veg_dates")


def tile_voronoi(name, size, pal_plate, crack, n_cells, stretch, seed):
    """Seamless painted bark: plates (voronoi, stretched along the trunk)."""
    rng = np.random.default_rng(seed)
    pts = rng.random((n_cells, 2))
    ys, xs = np.mgrid[0:size, 0:size] / size
    d1 = np.full((size, size), 9.0)
    d2 = np.full((size, size), 9.0)
    idx = np.zeros((size, size), dtype=int)
    for k, (px, py) in enumerate(pts):
        for ox in (-1, 0, 1):
            for oy in (-1, 0, 1):
                dx = (xs - (px + ox))
                dy = (ys - (py + oy)) * stretch
                d = np.sqrt(dx * dx + dy * dy)
                closer = d < d1
                d2 = np.where(closer, d1, np.minimum(d2, d))
                idx = np.where(closer, k, idx)
                d1 = np.where(closer, d, d1)
    e = d2 - d1
    tone = rng.random(n_cells)[idx]
    a, b, c = (np.array(hexc(p)[:3], dtype=np.float32) / 255 for p in pal_plate)
    col = a + (b - a) * tone[..., None]
    col = col + (c - col) * (np.clip((e - 0.02) / 0.08, 0, 1) * np.clip((0.2 - e) / 0.12, 0, 1))[..., None] * 0.5
    crack_c = np.array(hexc(crack)[:3], dtype=np.float32) / 255
    col = crack_c + (col - crack_c) * np.clip((e - 0.006) / 0.02, 0, 1)[..., None]
    out = np.dstack([np.clip(col, 0, 1), np.ones((size, size))])
    os.makedirs(DST, exist_ok=True)
    Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(os.path.join(DST, name + ".png"))
    print(name, (size, size))


def tile_palm_bark(size=256):
    ys, xs = np.mgrid[0:size, 0:size] / size
    # diamond leaf scars (seamless: periodic in x and y)
    u = (xs * 4 + ys * 4) % 1.0
    v = (xs * 4 - ys * 4) % 1.0
    du = np.minimum(u, 1 - u)
    dv = np.minimum(v, 1 - v)
    edge = np.minimum(du, dv)
    a, b, c = (np.array(hexc(p)[:3], dtype=np.float32) / 255 for p in ["#2e1e14", "#7c5c3e", "#c49c6c"])
    t = np.clip(edge / 0.25, 0, 1)
    col = a + (b - a) * np.clip(t * 1.6, 0, 1)[..., None]
    col = col + (c - col) * (np.clip((t - 0.5) / 0.5, 0, 1) * 0.6)[..., None]
    out = np.dstack([col, np.ones((size, size))])
    Image.fromarray((out * 255).astype(np.uint8), "RGBA").save(os.path.join(DST, "veg_bark_palm.png"))
    print("veg_bark_palm", (size, size))


def tile_noise(name, size, pal, cell, seed):
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    amp = 1.0
    tot = 0.0
    for o in range(4):
        g = rng.random((cell * 2 ** o, cell * 2 ** o)).astype(np.float32)
        big = np.tile(g, (3, 3))
        up = np.asarray(Image.fromarray((big * 255).astype(np.uint8)).resize((size * 3, size * 3), Image.BICUBIC), dtype=np.float32)[size:2 * size, size:2 * size] / 255.0
        acc += up * amp
        tot += amp
        amp *= 0.5
    t = acc / tot
    t = (t - t.min()) / (t.max() - t.min())
    a, b, c = (np.array(hexc(p)[:3], dtype=np.float32) / 255 for p in pal)
    col = np.where(t[..., None] < 0.5, a + (b - a) * (t / 0.5)[..., None], b + (c - b) * ((t - 0.5) / 0.5)[..., None])
    out = np.dstack([col, np.ones((size, size))])
    Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA").save(os.path.join(DST, name + ".png"))
    print(name, (size, size))


def main():
    grass()
    flower()
    leaf_spray("veg_leaf", 6, 48, 48, 4, LEAF, 1)
    leaf_spray("veg_leaf_fine", 8, 48, 36, 5, LEAF, 2)
    palm_leaflet()
    reed()
    twig()
    palm_boot()
    dates()
    tile_voronoi("veg_bark_acacia", 256, ["#5a2c18", "#8a4a26", "#d08a52"], "#1e0e08", 22, 0.45, 11)
    tile_palm_bark()
    tile_noise("sand_128", 512, ["#cf8a6c", "#dc967a", "#eab090"], 4, 21)
    tile_noise("sandstone_128", 512, ["#6a3c2a", "#9a6248", "#c8906c"], 6, 22)
    tile_noise("earth_128", 512, ["#4a3424", "#6e5238", "#9a7a56"], 6, 23)


if __name__ == "__main__":
    main()

"""The face's skin at 4K, in millimetres: python3 skin.py -> work/face_{c,h,r}.png
Reom's light and dark skin (CC-BY) mixed to a sun-browned Saharan tone, then
colour zones, pores, skin lines, wrinkles, sun spots, a scar and dust."""
import numpy as np, sys
from PIL import Image
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter as G, zoom
Image.MAX_IMAGE_PIXELS = None
T = 'res/cmdb/characters/reom/textures/'; N = 4096; K = N / 700.0; MM = 16.3      # px per mm on the face
rng = np.random.default_rng(12)
ld = lambda p, m='RGB': np.asarray(Image.open(T + p).convert(m).resize((N, N), Image.LANCZOS)).astype(np.float32) / 255
L, D, P, M = ld('4K/LightSkin_Face_BaseColor.jpg'), ld('4K/DarkSkin_Face_BaseColor.jpg'), ld('4K/Face_ChannelPack.png'), ld('Head_ScalpBeardShadowMask.png')
lin = lambda c: np.where(c <= .04045, c / 12.92, ((c + .055) / 1.055) ** 2.4); srgb = lambda c: np.where(c <= .0031308, c * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055)
y, x = np.mgrid[0:N, 0:N].astype(np.float32) / K                                             # in 700ths, as I measured the map
ss = lambda a, lo, hi: (lambda t: t * t * (3 - 2 * t))(np.clip((a - lo) / (hi - lo), 0, 1))
blob = lambda cx, cy, rx, ry=None: np.exp(-(((x - cx) / rx) ** 2 + ((y - cy) / (ry or rx)) ** 2))
pair = lambda cx, cy, rx, ry=None: blob(350 - cx, cy, rx, ry) + blob(350 + cx, cy, rx, ry)


def noise(scale, seed, octaves=4):
    r = np.random.default_rng(seed); o = np.zeros((N, N), np.float32); a = 1; t = 0
    for k in range(octaves):
        n = max(3, int(700 / scale * 2 ** k)); 
        if n > 1400: break
        g = r.random((n + 3, n + 3)).astype(np.float32); z = zoom(g, (N + 64) / n, order=3 if n < 300 else 1)[:N, :N]; o += (z - .5) * a; t += a; a *= .55
    return o / t * 2


# ---------------------------------------------------------------- relief, mm
h = np.zeros((N, N), np.float32); cav = np.zeros((N, N), np.float32)


def line(pts, width, depth, soft=1.0, taper=True, jag=.8):
    """A wrinkle through pts (700ths): width and depth in mm."""
    global h, cav
    pts = np.asarray(pts, float) * K; d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(pts, axis=0), axis=1))]; n = int(d[-1] / 2) + 2; t = np.linspace(0, d[-1], n)
    from scipy.interpolate import CubicSpline
    cs = CubicSpline(d, pts) if len(pts) > 2 else None; q = cs(t) if cs is not None else np.stack([np.interp(t, d, pts[:, k]) for k in (0, 1)], 1)
    w = np.cumsum(rng.normal(size=n)); w = G(w - np.linspace(w[0], w[-1], n), 6); q[:, 1] += w / (abs(w).max() + 1e-6) * jag * MM * .35
    s = width * MM; x0, y0 = np.maximum(q.min(0) - 4 * s, 0).astype(int); x1, y1 = np.minimum(q.max(0) + 4 * s, N - 1).astype(int)
    yy, xx = np.mgrid[y0:y1, x0:x1]; dd, i = cKDTree(q).query(np.stack([xx, yy], -1).reshape(-1, 2), distance_upper_bound=4 * s); dd = dd.reshape(xx.shape); i = np.minimum(i.reshape(xx.shape), n - 1); u = i / (n - 1)
    tp = np.sin(np.pi * np.clip(u, .02, .98)) ** .6 if taper else np.minimum(1, (1 - u) * 3); a = tp * depth * (.75 + .25 * np.sin(u * 9 + rng.uniform(0, 6)))
    v = np.exp(-(dd / s) ** 2) * a; h[y0:y1, x0:x1] -= v.astype(np.float32); h[y0:y1, x0:x1] += (np.exp(-((dd - 1.9 * s) / (1.1 * s)) ** 2) * a * .32 * soft).astype(np.float32); cav[y0:y1, x0:x1] = np.maximum(cav[y0:y1, x0:x1], np.exp(-(dd / (s * .9)) ** 2) * tp * min(1, depth / .35))


for k, (yy, a, b, dp) in enumerate(((146, 262, 440, .20), (163, 248, 452, .30), (181, 252, 446, .34), (198, 270, 400, .22))):
    xs = np.linspace(a, b, 7); line([(q, yy + 5 * np.sin((q - 350) / 100 * 2.2 + k) - 9 * (1 - ((q - 350) / 110) ** 2) + rng.uniform(-1.5, 1.5)) for q in xs], .55, dp)
line([(339, 206), (337, 222), (341, 238)], .55, .48); line([(361, 209), (364, 224), (360, 236)], .5, .40); line([(349, 214), (350, 226)], .4, .18)
for sx in (-1, 1):
    X = lambda q: 350 + sx * q
    for a, ln, dp in ((-34, 30, .20), (-17, 38, .30), (0, 42, .34), (15, 36, .28), (31, 26, .20)):
        a = np.radians(a + rng.uniform(-4, 4)); o = 147 + rng.uniform(0, 5); line([(X(o + np.cos(a) * ln * u), 262 + np.tan(a) * 16 + np.sin(a) * ln * u + 3.5 * u * u) for u in (.0, .35, .7, 1)], .36, dp * 1.0)
    line([(X(50), 271), (X(70), 281), (X(92), 285), (X(112), 280)], .55, .11); line([(X(58), 283), (X(76), 293), (X(98), 295)], .6, .08); line([(X(64), 274), (X(92), 278), (X(120), 271)], .32, .10)
    line([(X(43), 338), (X(57), 366), (X(72), 398), (X(84), 428)], 1.5, .55); line([(X(82), 436), (X(91), 452), (X(93), 470)], .8, .30)
    line([(X(120), 330), (X(128), 365), (X(122), 398)], 1.1, .16)
    line([(X(8), 246), (X(16), 250)], .4, .16)
for yy, dp in ((556, .35), (584, .42), (612, .28)): line([(q, yy - 20 * ((q - 350) / 200) ** 2 + rng.uniform(-3, 3)) for q in np.linspace(170, 530, 8)], .8, dp)
# the scar: through the outer brow and down the cheekbone (his right)
sc = [(238, 205), (234, 222), (228, 246), (216, 292), (209, 322), (205, 352)]; line(sc, .55, .26, jag=1.0)
scar = np.zeros((N, N), np.float32); d_, _ = cKDTree(np.concatenate([np.linspace(np.array(a), np.array(b), 60) for a, b in zip(sc[:-1], sc[1:])]) * K).query(np.stack([x * K, y * K], -1)[int(195 * K):int(360 * K), int(190 * K):int(250 * K)].reshape(-1, 2)); a_ = np.exp(-(d_ / (.85 * MM)) ** 2).reshape(int(360 * K) - int(195 * K), int(250 * K) - int(190 * K)); scar[int(195 * K):int(360 * K), int(190 * K):int(250 * K)] = a_
scar *= 1 - pair(92, 259, 40, 15) * (abs(y - 259) < 17)
# pores: bigger on nose and cheeks, none on lids and lips
nose, cheek = np.minimum(1, blob(350, 335, 40, 36) + pair(24, 350, 22, 18)), np.minimum(1, pair(88, 335, 52, 48)); fore = blob(350, 170, 120, 55); chin = blob(350, 505, 90, 40)
lids, lips = np.minimum(1, pair(92, 258, 50, 20)), ((x - 350) / 80) ** 2 + ((y - 443) / 36) ** 2 < 1
lips = G(lips.astype(np.float32), 10); keep = (1 - lids) * (1 - lips)
yx = np.stack([x * K, y * K], -1).reshape(-1, 2)


def cells(spacing, seed):
    r = np.random.default_rng(seed); s = spacing * MM; g = np.arange(0, N + s, s); p = np.stack(np.meshgrid(g, g), -1).reshape(-1, 2); p = p + r.uniform(-.48, .48, p.shape) * s; amp = r.random(len(p)).astype(np.float32)
    d, i = cKDTree(p).query(yx, k=2, workers=-1); return d[:, 0].reshape(N, N).astype(np.float32) / MM, d[:, 1].reshape(N, N).astype(np.float32) / MM, amp[i[:, 0]].reshape(N, N)


d1, d2, am = cells(.78, 1); po = np.exp(-(d1 / (.13 + .08 * nose + .04 * cheek)) ** 2) * (am ** 1.6) * (.040 + .085 * nose + .065 * cheek + .020 * fore + .03 * chin) * keep; h -= po
fine1, fine2, fa = cells(.42, 2); h -= np.exp(-(((fine2 - fine1) / .075) ** 2)) * .018 * (1 - .5 * lips); h -= np.exp(-(fine1 / .08) ** 2) * (fa > .55) * .022 * keep
h += noise(9, 5, 3) * .045 * keep + noise(30, 6, 2) * .05 * keep
h += (P[..., 1] - G(P[..., 1], 24)) * 1.1 + (P[..., 2] - .5) * .55 * (1 - lids * .5) * (y < 545)      # Reom's own fine relief and age folds
vl = np.exp(-((G(noise(2.2, 9, 1), (18, 1)) + .0) / .10) ** 2); h -= lips * vl * .10
# ---------------------------------------------------------------- colour
c = lin(L) * (1 - .70) + lin(D) * .70
def tint(m, col, a):
    global c
    c = c * (1 - (m * a)[..., None]) + (c * np.array(col, np.float32)) * (m * a)[..., None]
c *= np.array([.90, .91, .82], np.float32)
tint(np.minimum(1, nose + cheek * .8 + pair(262, 300, 40, 70)), (1.13, .90, .84), .50); tint(fore, (1.05, 1.0, .86), .5); tint(lids, (.72, .66, .70), .55); tint(pair(92, 283, 42, 13), (.78, .72, .78), .55)
beard = G(M[..., 2], 26); tint(beard, (.66, .72, .80), .55); tint(np.clip(G(M[..., 1], 34) * 1.05, 0, 1), (.24, .25, .27), .92); tint(lips, (.78, .86, .74), .9)
tint(np.clip(.5 + noise(70, 21, 4), 0, 1), (.80, .76, .74), .40); tint(np.clip(noise(26, 22, 3) * 1.6, 0, 1), (1.16, .92, .84), .35); tint(np.clip(noise(7, 23, 2) * 1.8, 0, 1), (.84, .80, .78), .35)
r2 = np.random.default_rng(31); sp = np.zeros((N, N), np.float32)                             # sun spots and moles
for k in range(260):
    cx, cy = (350 + r2.normal(0, 95), 300 + r2.normal(0, 75)) if k < 220 else (r2.uniform(140, 560), r2.uniform(120, 640)); ra = r2.uniform(.18, .75) * MM * (1.5 if k % 37 == 0 else 1); xi, yi = int(cx * K), int(cy * K); w = int(ra * 3) + 2
    if w < xi < N - w and w < yi < N - w:
        yy, xx = np.mgrid[-w:w, -w:w]; sp[yi - w:yi + w, xi - w:xi + w] = np.maximum(sp[yi - w:yi + w, xi - w:xi + w], np.exp(-((xx ** 2 + yy ** 2 * r2.uniform(.7, 1.4)) / ra ** 2) ** 1.4) * r2.uniform(.25, .9))
tint(sp * (1 - lips), (.52, .42, .38), .75)
tint(np.clip(cav, 0, 1), (.62, .50, .46), .65); tint(np.clip(po / .09, 0, 1), (.60, .50, .46), .65); tint(np.exp(-(((fine2 - fine1) / .06) ** 2)), (.88, .85, .83), .30); tint(scar, (1.42, 1.18, 1.10), .85)
ear = G((abs(x - 350) > 205).astype(np.float32) * (abs(y - 320) < 85), 40); tint(ear, (.92, .80, .84), .7)
LL = lin(L); red = G(((LL[..., 0] > 5 * LL[..., 1]) & (abs(y - 259) < 22)).astype(np.float32), 5); c = c * (1 - red[..., None] * .8) + np.array([.42, .22, .17], np.float32) * (red[..., None] * .8)
dust = np.clip(noise(40, 41, 4) * .9 + .25 + .5 * fore + .4 * pair(120, 320, 50, 50) - .6 * beard, 0, 1) * (1 - lids) * (1 - lips); c = c * (1 - .16 * dust[..., None]) + np.array([.46, .33, .21], np.float32) * (.16 * dust[..., None])
rough = np.clip(.50 + (.5 - P[..., 0]) * -.25 + .10 * noise(12, 51, 3) - .10 * nose - .06 * fore + .10 * dust - .14 * lips + .05 * beard, .28, .85)
im = lambda a, f: Image.fromarray(a).save('work/' + f); im((np.clip(srgb(np.clip(c, 0, 1)), 0, 1) * 255 + .5).astype(np.uint8), 'face_c.png'); im((np.clip(rough, 0, 1) * 255).astype(np.uint8), 'face_r.png')
hh = np.clip((h + 1.0) / 2.0, 0, 1); im((hh * 65535).astype(np.uint16), 'face_h.png'); print('height mm', h.min().round(2), h.max().round(2), 'std', h.std().round(3)); np.save('work/face_masks.npy', dict(beard=beard[::4, ::4], scar=scar[::4, ::4]), allow_pickle=True)
S = Image.new('RGB', (1800, 900)); S.paste(Image.open('work/face_c.png').crop((900, 700, 3200, 3000)).resize((900, 900)), (0, 0)); g = h[700:3000, 900:3200]; S.paste(Image.fromarray((np.clip((g + .4) / .6, 0, 1) * 255).astype(np.uint8)).resize((900, 900)).convert('RGB'), (900, 0)); S.save('out/skin.jpg', quality=92)

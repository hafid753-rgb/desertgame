"""Tiling cloth, leather and wool, drawn here: python3 textures.py <outdir>
Each: <name>_c (grey, times the vertex colour), _n (OpenGL normal), _r (ORM)."""
import os, sys
import numpy as np
from PIL import Image
out = sys.argv[1]; os.makedirs(out, exist_ok=True); N = 1024; rng = np.random.default_rng(3)
y, x = np.mgrid[0:N, 0:N] / N


def noise(beta, lo=1, hi=512, ax=1.0, ay=1.0):
    f = np.fft.fftfreq(N) * N; k = np.hypot(f[None] * ax, f[:, None] * ay); a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1.0) ** -beta, 0)
    z = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * a).real; return z / z.std()


def save(n, c, h, depth, rough):
    gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * depth, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * depth
    nn = np.stack([-gx, gy, np.ones_like(h)], -1); nn /= np.linalg.norm(nn, axis=-1, keepdims=True)
    im = lambda a: Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8))
    im(np.repeat(c[..., None], 3, 2)).save(f'{out}/{n}_c.png'); im(nn * .5 + .5).save(f'{out}/{n}_n.png'); im(np.stack([np.ones_like(h), rough, np.zeros_like(h)], -1)).save(f'{out}/{n}_r.png')


def weave(T, twill, slub):
    """T threads a side. -> height 0..1"""
    j, i = np.floor(y * T), np.floor(x * T); u, v = x * T - i, y * T - j
    over = ((i + j) % 3 < 2) if twill else ((i + j) % 2 < 1)
    w = np.sin(np.pi * u) ** .6 * (.72 + .28 * np.cos((v - .5) * 2.4)); e = np.sin(np.pi * v) ** .6 * (.72 + .28 * np.cos((u - .5) * 2.4))
    a, b = rng.random(T), rng.random(T); th = np.where(over, w * (.8 + slub * a[i.astype(int) % T]), e * (.62 + slub * b[j.astype(int) % T])); return th


h = weave(144, True, .35); f = noise(.6, 60, 500) * .05
save('canvas', .82 + .10 * (h - .6) + .018 * noise(1.0, 4, 60) + f * .5, h + f, 1.5, .86 + .05 * noise(1, 2, 40) * .5)
h = weave(112, False, .6); s1 = noise(.8, 8, 300, .12, 1) * .10 + noise(.8, 8, 300, 1, .12) * .10
save('scarf', .82 + .13 * (h - .55) + .35 * s1, h + s1, 1.6, np.full((N, N), .90))
# leather: a cell grain, creases, rubbed places
P = rng.random((2600, 2)); from scipy.spatial import cKDTree
Q = np.concatenate([P + d for d in [(a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]]); d, _ = cKDTree(Q).query(np.stack([x + .004 * noise(1.5, 2, 30), y + .004 * noise(1.5, 2, 30)], -1).reshape(-1, 2), k=2)
g = np.clip((d[:, 1] - d[:, 0]).reshape(N, N) / .010, 0, 1) ** .5; cr = np.exp(-(noise(1.3, 3, 60) / .06) ** 2); wear = np.clip(noise(1.6, 2, 80) * .5 + .3, 0, 1)
save('leather', .74 + .10 * (g - .7) - .16 * cr + .13 * wear + .02 * noise(.5, 100, 500), g * .8 - cr * .5 + .1 * noise(1, 20, 200), 1.6, .50 + .16 * (1 - wear) + .12 * cr)
w = noise(.9, 20, 400, .35, 1) * .5 + noise(.9, 20, 400, 1, .35) * .5; st = weave(70, False, .3)
save('wool', .78 + .08 * w + .10 * (st - .5), .25 * st + .16 * w, 1.8, np.full((N, N), .97)); print('textures done')

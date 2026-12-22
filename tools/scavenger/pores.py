"""A tile of skin for close range: 25 mm, 1024 x 1024, repeats. Red and green: the normal, blue: how open the skin is (pores and creases dark)."""
import numpy as np
from PIL import Image
from scipy.spatial import cKDTree
N, MM = 1024, 25.0; rng = np.random.default_rng(8); y, x = np.mgrid[0:N, 0:N] / N
def noise(lo, hi, beta=1.0): f = np.fft.fftfreq(N) * N; k = np.hypot(f[None], f[:, None]); a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1.0) ** -beta, 0); z = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * a).real; return z / z.std()
wx, wy = .0035 * noise(3, 40), .0035 * noise(3, 40); Q = np.stack([(x + wx) % 1, (y + wy) % 1], -1).reshape(-1, 2)
def cells(n, relax=6):
    P = rng.random((n, 2))
    for _ in range(relax):                                                   # spread them evenly
        T = np.concatenate([P + d for d in [(a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]]); d, i = cKDTree(T).query(P, k=7); P = (P - .18 * (T[i[:, 1:]].mean(1) - P)) % 1
    T = np.concatenate([P + d for d in [(a, b) for a in (-1, 0, 1) for b in (-1, 0, 1)]]); d, i = cKDTree(T).query(Q, k=2); return d[:, 0].reshape(N, N) * MM, d[:, 1].reshape(N, N) * MM, (i[:, 0] % n).reshape(N, N)
a, b, i = cells(int((MM / .95) ** 2)); s = rng.uniform(.45, 1.25, i.max() + 1)[i]; pore = np.exp(-(a / (.13 * s)) ** 2) * s; c, d, _ = cells(int((MM / .62) ** 2)); line = np.exp(-((d - c) / .07) ** 2); h = -.055 * pore - .022 * line * (.6 + .4 * np.clip(noise(2, 12), -1, 1)) + .006 * noise(8, 120, .8)          # millimetres
g = N / MM; gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / 2 * g, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) / 2 * g; n = np.stack([-gx, gy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); o = np.clip(1 - .75 * pore - .30 * line, 0, 1); Image.fromarray((np.clip(np.stack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, o], -1), 0, 1) * 255 + .5).astype(np.uint8)).save('work/pores.png'); print('>> pores', o.mean().round(3))

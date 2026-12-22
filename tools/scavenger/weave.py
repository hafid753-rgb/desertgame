"""A tile of plain canvas for close range: 4 cm of cloth, 1024 x 1024. Red and green: the normal, blue: the thread's height."""
import numpy as np
from PIL import Image
N = 1024; T = 52; rng = np.random.default_rng(3); y, x = np.mgrid[0:N, 0:N] / N
def noise(lo, hi, beta=.8, ax=1.0, ay=1.0): f = np.fft.fftfreq(N) * N; k = np.hypot(f[None] * ax, f[:, None] * ay); a = np.where((k >= lo) & (k <= hi), np.maximum(k, 1.0) ** -beta, 0); z = np.fft.ifft2(np.fft.fft2(rng.normal(size=(N, N))) * a).real; return z / z.std()
wx, wy = .0016 * noise(2, 24, 1.4), .0016 * noise(2, 24, 1.4); X, Y = (x + wx) % 1, (y + wy) % 1; j, i = np.floor(Y * T).astype(int) % T, np.floor(X * T).astype(int) % T; u, v = X * T % 1, Y * T % 1; over = (i + j) % 2 < 1; a, b = rng.random(T), rng.random(T); ta, tb = .82 + .36 * a[i], .78 + .36 * b[j]
warp = np.clip(1 - ((u - .5) / (.47 * ta)) ** 2, 0, 1) ** .5 * (.66 + .34 * np.cos((v - .5) * np.pi * .9)); weft = np.clip(1 - ((v - .5) / (.47 * tb)) ** 2, 0, 1) ** .5 * (.66 + .34 * np.cos((u - .5) * np.pi * .9)); h = np.where(over, warp, weft); h = h + .05 * noise(120, 480, .3) + .10 * noise(3, 20, 1.0) * .5; h = (h - h.min()) / (h.max() - h.min())
gx, gy = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 5.2, (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 5.2; n = np.stack([-gx, gy, np.ones_like(h)], -1); n /= np.linalg.norm(n, axis=-1, keepdims=True); Image.fromarray((np.clip(np.stack([n[..., 0] * .5 + .5, n[..., 1] * .5 + .5, h], -1), 0, 1) * 255 + .5).astype(np.uint8)).save('work/weave.png'); print('>> weave', h.mean().round(2))

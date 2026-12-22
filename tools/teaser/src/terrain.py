"""The whole desert as one height function (metres), hero crest at the origin.
Sinuous linear dunes run away to the north; he sits on the brink of a crescent."""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import dune
C = __file__.rsplit("/", 2)[0] + "/cache/"; FLOOR = -17.
_r = np.random.default_rng(42); _P = _r.permutation(4096); _G = _r.uniform(0, 2 * np.pi, 4096)


def noise(x, y):
    """2-D gradient noise, about -1..1"""
    xi, yi = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64); u, v = x - xi, y - yi; f = lambda t: t * t * t * (t * (6 * t - 15) + 10); a, b = f(u), f(v)
    def g(ix, iy, dx, dy): h = _G[(_P[ix & 4095] + iy) & 4095]; return np.cos(h) * dx + np.sin(h) * dy
    n00, n10, n01, n11 = g(xi, yi, u, v), g(xi + 1, yi, u - 1, v), g(xi, yi + 1, u, v - 1), g(xi + 1, yi + 1, u - 1, v - 1); return ((n00 * (1 - a) + n10 * a) * (1 - b) + (n01 * (1 - a) + n11 * a) * b) * 1.5


def smax(a, b, k): h = np.clip(.5 + .5 * (a - b) / k, 0, 1); return b * (1 - h) + a * h + k * h * (1 - h)
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def ridges(x, y, lam, H, seed, wander, gentle=15., steep=31., round_=.8):
    """long sinuous ridges along y; the slip face swaps sides with every bend"""
    s = seed * 17.3; d = lam * (.24 * np.sin(2 * np.pi * y / (lam * 2.3) + s) + .11 * np.sin(2 * np.pi * y / (lam * .97) + 2.1 * s) + wander * noise(x / (lam * 2.6) + s, y / (lam * 3.1) - s)); dd = lam * (.24 * np.cos(2 * np.pi * y / (lam * 2.3) + s) + .11 * 2.3 * np.cos(2 * np.pi * y / (lam * .97) + 2.1 * s)) / lam
    u = (x + d) / lam; k = np.floor(u + .5); out = np.full(np.shape(x), -1e9)
    for q in (-1, 0, 1):
        kk = k + q; e = (u - kk) * lam + lam * .22 * noise(kk * 7.7 + s, y / (lam * 1.4)); h = H * (.62 + .55 * noise(kk * 3.1 + s, y / (lam * 1.7) + s) + .16 * noise(kk * 5.9 - s, y / (lam * .6))); lee = ss(-.28, .28, dd + .35 * noise(kk * 2.3, y / lam)); sl, sr = np.tan(np.radians(gentle + (steep - gentle) * lee)), np.tan(np.radians(steep - (steep - gentle) * lee)); a = np.sqrt(e * e + round_ ** 2) - round_; out = np.maximum(out, h - np.where(e > 0, sl, sr) * a)
    return out


def sea(x, y):
    base = 1.6 * noise(x / 130., y / 160.) + .7 * noise(x / 47., y / 53.)
    a = ridges(x, y, 205., 30., 1.0, .55); b = ridges(x * .94 + y * .34 + 60., y * .94 - x * .34, 78., 10., 2.0, .45, 13., 30., .5) + .35 * np.maximum(a, 0); c = ridges(x * .86 - y * .5, y * .86 + x * .5, 29., 2.6, 3.0, .4, 11., 26., .3)
    h = smax(a, base, 7.); h = smax(h, b, 4.); h = h + .55 * np.maximum(smax(c, 0 * c, 1.2), 0) * ss(-2, 6, h); return h


def brink(x):
    """how far forward (toward -y) the hero crest curves on each side, and how much it drops"""
    l = np.sqrt(x * x + 25.) - 5.; return .0150 * l ** 2 / (1 + l / 60.), .0032 * l ** 2 / (1 + l / 45.)


def summit(x):
    """he sits on the dune's high point: the crest falls away on both sides"""
    l, r = np.maximum(x - 1.25, 0), np.maximum(-x - 1.35, 0); g = lambda q, k: k * q ** 1.45 / (1 + q / 14.); return g(l, .105) + g(r, .060)


def hero(x, y):
    f, dr = brink(x); dr = dr + summit(np.asarray(x, float)); return dune.crest(np.clip(x, -30, 30), y + f) - dr


def ripples(x, y):
    """wind ripples: about 9 cm apart, a few mm high, forking; gentle side long, lee short"""
    w = .55 * noise(x / .55, y / .42) + .9 * noise(x / 1.7 + 9., y / 1.3) + 2.0 * noise(x / 5.5 - 4., y / 4.5); ph = (y + .10 * x) / .092 + w * 1.15; a = .55 + .75 * noise(x / .9 + 31., y / .7) + .35 * noise(x / 3.1, y / 2.7 + 11.); t = ph - np.floor(ph); s = np.where(t < .68, t / .68, (1 - t) / .32); s = s * s * (3 - 2 * s); return .0062 * np.clip(a, .12, 1.4) * (s - .5)


def _tracks():
    """his footprints: up the back of the dune to where he sat down"""
    rng = np.random.default_rng(8); s = np.arange(0, 13.2, .43); P = []
    for i, d in enumerate(s):
        y = .62 + d * .985; x = .06 + .055 * d + .55 * np.sin(d * .33 + .4) - .55 * np.sin(.4); h = np.arctan2(.055 + .55 * .33 * np.cos(d * .33 + .4), .985); sd = 1 if i % 2 else -1; P.append((x + sd * .075 * np.cos(h) + rng.normal(0, .008), y - sd * .075 * np.sin(h) + rng.normal(0, .015), -h + sd * .10 + rng.normal(0, .05), rng.uniform(.85, 1.15), sd))
    return P


TRACKS = _tracks()


def prints(x, y):
    """pressed soles with pushed-up rims, softened by the wind the farther back they are"""
    z = np.zeros(np.shape(x))
    for cx, cy, a, k, sd in TRACKS:
        m = (abs(x - cx) < .30) & (abs(y - cy) < .30)
        if not m.any(): continue
        dx, dy = x[m] - cx, y[m] - cy; c, s = np.cos(a), np.sin(a); u, v = dx * c - dy * s, dx * s + dy * c                                # v along the foot, toes toward -y
        toe = np.exp(-(((u) / .037) ** 2 + ((v + .048) / .046) ** 2) ** 1.5); heel = np.exp(-(((u) / .027) ** 2 + ((v - .060) / .034) ** 2) ** 1.5); arch = np.exp(-(((u + sd * .010) / .019) ** 2 + (v / .062) ** 2) ** 1.4); big = np.exp(-(((u - sd * -.016) / .013) ** 2 + ((v + .100) / .014) ** 2) ** 1.4); toe = np.maximum(toe, .9 * big); r = np.sqrt((u / .058) ** 2 + (v / .125) ** 2); rim = np.exp(-((r - 1.12) / .22) ** 2) * (1 + .7 * np.clip(v / .12, -1, 1)); age = np.exp(-max(cy - .6, 0) / 9.)
        z[m] += k * age * (-.017 * np.maximum(np.maximum(toe, 1.15 * heel), .60 * arch) + .0036 * rim)
    return z


def flows(x, y):
    """the slip face below him: tongues of sand that ran and stopped, with raised banks and a swollen toe"""
    rng = np.random.default_rng(77); z = np.zeros(np.shape(x)); yy = y + .0
    for i in range(210):
        big = i < 60; w = rng.uniform(.10, .26) if big else rng.uniform(.035, .11); x0 = rng.uniform(-11.5, 11.5); y0 = -rng.uniform(1.0, 9.) if not big else -rng.uniform(.9, 5.5); L = rng.uniform(1.2, 5.) if big else rng.uniform(.5, 2.4); k = rng.uniform(.55, 1.25) * (1. if big else .62); s0 = rng.uniform(0, 99)
        m = (abs(x - x0) < 2.6 * w + .25) & (yy < y0 + .2) & (yy > y0 - L - 3 * w)
        if not m.any(): continue
        X, Y = x[m], yy[m]; v = (y0 - Y) / L; ww = w * (.55 + .55 * ss(0, .5, v) + .30 * np.exp(-((v - .95) / .10) ** 2)); u = (X - x0 - .10 * noise(Y / 1.3 + s0, np.full_like(Y, s0)) - .02 * noise(Y / .22, np.full_like(Y, s0 + 5.))) / ww; end = 1 - ss(.0, 1.6, (y0 - L - Y) / w + 1.2 * u * u); a = abs(u); on = ss(-.02, .22, v) * end
        z[m] += k * on * (-.0085 * np.clip(1 - a * a, 0, 1) * (1 - ss(.70, .95, v)) + .0062 * np.exp(-((a - 1.05) / .24) ** 2) + .0135 * np.exp(-((v - .97) / (.35 * w / L * 2.2 + .02)) ** 2) * np.clip(1 - .7 * a * a, 0, 1))
    return z


def height(x, y, fine=True):
    x, y = np.asarray(x, float), np.asarray(y, float); h = hero(x, y); so = ss(-10, 60, y); s = FLOOR + sea(x, y - 40.) * ss(18, 95, np.hypot(x * .8, y + 6.)) * (1 - so * (.62 - .30 * ss(500, 1500, np.hypot(x, y)))); far = np.hypot(x, y); z = smax(h, s, 2.5) if np.ndim(x) else smax(h, s, 2.5); z = np.where(far < 6., h, z * ss(6, 16, far) + h * (1 - ss(6, 16, far)))
    if fine:
        r = far < 60; f, _ = brink(x); lee = 1 - ss(-1.15, -.35, y + f)                                       # the slip face is smooth
        d = np.zeros(np.shape(x)); near = np.exp(-((np.asarray(x) - .0) / .42) ** 4 - ((np.asarray(y) + .16) / .42) ** 4)
        flow = .0045 * noise(x / .16 + 3., y / 1.9) + .0075 * noise(x / .42, y / 3.1 + 7.) + .0016 * noise(x / .06, y / .5); d[r] = ripples(x[r], y[r]) * (1 - lee[r]) * (1 - .85 * near[r]) + prints(x[r], y[r]) + (flow * lee * ss(0, .5, abs(np.asarray(x)) + abs(np.asarray(y) + .3) * .5))[r]
        low = ss(-1.15, -1.75, y + f) * r
        if np.ndim(x) and (low > 0).any(): d = d + low * (flows(x, y) + .0014 * noise(np.asarray(x) / .045, np.asarray(y) / .30) + .0030 * noise(np.asarray(x) / .85 + 5., np.asarray(y) / 5.))
        z = z + d - dune.dent(x, y); z = z + .010 * noise(x / .31, y / .29) * near * .5
    return z


if __name__ == "__main__":
    import matplotlib; matplotlib.use("Agg"); import matplotlib.pyplot as plt
    g = np.linspace(-1100, 1100, 1100); X, Y = np.meshgrid(g, np.linspace(-2000, 200, 1100)); Z = height(X, Y, False); c = 2.; gy, gx = np.gradient(Z, 2.); nz = 1 / np.sqrt(1 + gx ** 2 + gy ** 2); L = np.array([-.62, -.62, .40]); L /= np.linalg.norm(L); a = np.clip((-gx * L[0] - gy * L[1] + L[2]) * nz, 0, 1)
    g2 = np.linspace(-60, 60, 1100); X, Y = np.meshgrid(g2, g2 - 25); Z2 = height(X, Y, False); q = g2[1] - g2[0]; gy, gx = np.gradient(Z2, q); nz = 1 / np.sqrt(1 + gx ** 2 + gy ** 2); b = np.clip((-gx * L[0] - gy * L[1] + L[2]) * nz, 0, 1)
    g3 = np.linspace(-1.6, 1.6, 1100); X, Y = np.meshgrid(g3, g3 + 1.2); Z3 = height(X, Y); q = g3[1] - g3[0]; gy, gx = np.gradient(Z3, q); nz = 1 / np.sqrt(1 + gx ** 2 + gy ** 2); d = np.clip((-gx * L[0] - gy * L[1] + L[2]) * nz, 0, 1); plt.imsave(C + "../out/terr.png", np.concatenate([a[:, ::-1], b[:, ::-1], d[:, ::-1]], 1), cmap="gray"); print("relief", Z.min().round(1), Z.max().round(1), "near", Z2.min().round(1), Z2.max().round(2)); print("sight line north, x=0:", [(int(-y), float(height(np.array([0.]), np.array([y]), False)[0].round(1))) for y in (0, -2, -10, -20, -30, -40, -60, -100, -200, -400)])

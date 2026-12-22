"""The close-up's tone curve and its inverse, so a colour read off the owner's
clip can be turned into the light that will come out as exactly that colour."""
import numpy as np
A1 = np.array([[.842479, .0784336, .0792237], [.0423282, .878469, .0791661], [.0423757, .0784336, .879143]]); A2 = np.linalg.inv(A1)
EXPOSE, POWER, SAT, LIFT = 4., 1.02, 1.12, .0085; TINT = np.array([1.05, .95, 1.])


def agx(x, power=1.0, sat=1.0, slope=1.0):
    v = np.maximum(x @ A1.T, 1e-10); v = np.clip((np.log2(v) + 12.47393) / 16.5, 0, 1); v2 = v * v; v4 = v2 * v2; y = 15.5 * v4 * v2 - 40.14 * v4 * v + 31.96 * v4 - 6.868 * v2 * v + .4298 * v2 + .1191 * v - .00232; y = np.clip(y, 0, 1) ** power * slope; l = y @ np.array([.2126, .7152, .0722]); y = l[..., None] + (y - l[..., None]) * sat; y = np.clip(y, 0, None) ** 2.2 @ A2.T; return np.clip(y, 0, 1)


def srgb(x): return np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
def lin(d): d = np.asarray(d, float); return np.where(d <= .04045, d / 12.92, ((d + .055) / 1.055) ** 2.4)
def face(x, power=POWER, sat=SAT, lift=LIFT): return srgb(lift * TINT + agx(x, power, sat) * (1 - lift))


_c = {}
def inv(rgb, exposed=False):
    """display 0..255 -> scene light (divide by exposure unless exposed)"""
    k = tuple(float(q) for q in rgb)
    if k not in _c:
        from scipy.optimize import least_squares
        d = np.array(k) / 255.; f = lambda u: (face(np.exp(u)[None])[0] - d) * 255; x0 = np.log(np.maximum(lin(d), 2e-3) * 1.2); best = None
        for s in (0., -1.2, 1.):
            r = least_squares(f, x0 + s, bounds=(-11, 5), xtol=1e-10, ftol=1e-10)
            if best is None or r.cost < best.cost: best = r
        _c[k] = np.exp(best.x)
    return _c[k] * (1. if exposed else 1 / EXPOSE)


if __name__ == "__main__":
    for q in ((42, 40, 41), (74, 86, 111), (82, 114, 157), (138, 52, 58), (120, 118, 122), (34, 22, 26), (28, 26, 33)): x = inv(q); print(q, "->", x.round(5), "back", (face(x * EXPOSE) * 255).round(1))

"""Height of the scarf's gauze: long gathered pleats that split and merge, cross
creases, a fine crumple. uv in metres (length x width). -> cache/hawli_h.png (16 bit), cache/hawli_n.png fine part"""
import sys, numpy as np, cv2
from scipy.ndimage import gaussian_filter, map_coordinates
C = __file__.rsplit("/", 2)[0] + "/cache/"; L, W, PX = 2.0, .28, 2600                          # metres, metres, px per metre
h, w = int(W * PX), int(L * PX); rng = np.random.default_rng(8); y, x = np.mgrid[0:h, 0:w] / PX


def nz(sx, sy, seed):
    """smooth noise with correlation sx along the length and sy across it (m)"""
    r = np.random.default_rng(seed); q = r.normal(0, 1, (int(W / sy) + 6, int(L / sx) + 6)); g = map_coordinates(q, [y / sy + 2, x / sx + 2], order=3); return g / g.std()


warp = .010 * nz(.16, .06, 1) + .0035 * nz(.05, .03, 2)
def pleat(lam, seed, long_):
    """pleats of wavelength ~lam across the width; phase drifts so they split and merge"""
    ph = 2 * np.pi * (y + warp) / lam + 2.2 * nz(long_, lam * 2.2, seed) + 1.1 * nz(long_ * .4, lam * 1.4, seed + 1); s = .5 + .5 * np.cos(ph); return s ** 1.7 * (0.55 + .45 * np.clip(.5 + .5 * nz(long_ * .6, lam * 3, seed + 2), 0, 1))


H = 1.00 * pleat(.024, 11, .34) + .48 * pleat(.0115, 21, .17) + .20 * pleat(.0058, 31, .08)
u = x * np.cos(.5) + y * np.sin(.5); cr = np.abs(nz(.055, .040, 41)); H += .42 * np.exp(-(cr / .16) ** 2) * np.clip(nz(.10, .06, 42), 0, 1.6)                                                  # creases where it has been folded and wrung
H += .13 * nz(.012, .006, 51) + .06 * nz(.005, .0028, 61); H = (H - H.min()) / np.ptp(H); cv2.imwrite(C + "hawli_h.png", (H * 65535).astype(np.uint16)); print("scarf height", H.shape, "std", H.std().round(3)); cv2.imwrite(C + "../out/hawli_h.png", cv2.resize((H * 255).astype(np.uint8), None, fx=.35, fy=.35, interpolation=cv2.INTER_AREA))

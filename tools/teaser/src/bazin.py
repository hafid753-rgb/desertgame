"""Starch and iron: the height map of the robe's cloth. Bazin is folded into a
square and beaten flat, so it wears a grid of sharp creases, softened where he
moves, over the small facets of stiff cotton. Writes cache/bazin_h.png (16 bit)."""
import sys, numpy as np, cv2
C = __file__.rsplit("/", 2)[0] + "/cache/"; mm = 1.0                                          # pixels per millimetre


def noise(sh, s, seed, an=(1., 1.)):
    r = np.random.default_rng(seed); n = r.normal(size=sh).astype(np.float32); n = cv2.GaussianBlur(n, (0, 0), sigmaX=s * an[0], sigmaY=s * an[1], borderType=cv2.BORDER_REFLECT); return (n - n.mean()) / n.std()


def build():
    d = np.load(C + "daraa_mesh.npz"); hw, L = float(d["half_w"]), float(d["length"]); W, H = int(2 * hw * 1000 * mm), int(2 * L * 1000 * mm); v, u = np.mgrid[0:H, 0:W].astype(np.float32); u = u / mm / 1000 - hw; v = v / mm / 1000 - L; h = np.zeros((H, W), np.float32); r = np.random.default_rng(12)
    wu, wv = noise((H, W), 60, 1) * .0016, noise((H, W), 60, 2) * .0016
    # the ironed grid: mountain, valley, mountain...
    def line(q, k, amp, soft): return amp * k * np.exp(-np.sqrt(q ** 2 + .0009 ** 2) / soft)
    for i, c in enumerate(np.arange(-3, 4) * .1165): a = np.clip(.62 + .32 * noise((H, W), 70, 30 + i, (.4, 1.6)), .08, 1.2); h += line(u - c - .004 * np.sin(v * 2.1 + i) - wu, (-1) ** i, .00135, .0065) * a
    for i, c in enumerate(np.arange(-4, 5) * .222 + .03): a = np.clip(.58 + .32 * noise((H, W), 70, 60 + i, (1.6, .4)), .06, 1.2); h += line(v - c - .003 * np.sin(u * 5 + i) - wv, (-1) ** (i // 2), .00125, .0060) * a
    # stiff facets: ridges of a few octaves, crossed so they read as crushed cotton, not as leather
    for s, A, sd in ((26, .00105, 3), (13, .00055, 4), (6.5, .00026, 5)):
        for an, k in (((1.7, .8), 0), ((.8, 1.7), 1)): n = noise((H, W), s, sd * 10 + k, an); h += A * .7 * (np.exp(-np.abs(n) * 2.2) - .42)
    # gathered where it is sewn: neck and side seams
    e = np.minimum(np.abs(np.abs(u) - hw), np.abs(np.abs(v) - L)); h += .00045 * np.exp(-e / .010) * np.sin(2 * np.pi * (u + v) / .0125 + 1.5 * noise((H, W), 9, 90))
    lo, hi = np.percentile(h, [.02, 99.98]); h = np.clip((h - lo) / (hi - lo), 0, 1); cv2.imwrite(C + "bazin_h.png", (h[::-1] * 65535).astype(np.uint16)); np.save(C + "bazin_h.npy", np.array([hw, L, hi - lo])); print("bazin", W, H, "height %.2f mm" % ((hi - lo) * 1000))


if __name__ == "__main__": build()

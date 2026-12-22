"""the film's hair (Chiang's model), averaged over the width of a strand: how much comes back round the hair by azimuth, for hairs that lean towards
the eye by different angles, and averaged over the film's lighter and darker hairs (Random Color .18). -> data/hair.json (old, one angle, one hair), data/boy/hair_lobes.tex data"""
import json, numpy as np
P = __import__("os").environ["FILM_WORK"] + "/gm/proj/game/film/data/"
def lobes(mel, red, rough, rrough, ior=1.55, n=2001, k=25, th=0.):
    """th: how far the hair leans towards the eye (0 = seen from the side)"""
    q = -np.log(max(1 - mel, 1e-4)); sig = q * (1 - red) * np.array([.506, .841, 1.653]) + q * red * np.array([.343, .733, 1.924]); v = (.726 * rough + .812 * rough ** 2 + 3.7 * rough ** 20) ** 2; s = .626657069 * (.265 * rrough + 1.194 * rrough ** 2 + 5.372 * rrough ** 22)
    ct, st = np.cos(th), np.sin(th); ior_ = np.sqrt(ior ** 2 - st ** 2) / ct; ctt = np.sqrt(1 - (st / ior) ** 2)
    h = (np.arange(n) + .5) / n * 2 - 1; gi = np.arcsin(h); gt = np.arcsin(h / ior_); c = np.cos(gi) * ct; g = np.sqrt(ior ** 2 - 1 + c * c); F = .5 * ((g - c) / (g + c)) ** 2 * (1 + ((c * (g + c) - 1) / (c * (g - c) + 1)) ** 2); T = np.exp(-sig[None] * (2 * np.cos(gt) / ctt)[:, None]); A = [np.repeat(F[:, None], 3, 1), ((1 - F) ** 2)[:, None] * T]; A.append(A[1] * T * F[:, None]); A.append(A[2] * F[:, None] * T / np.maximum(1 - F[:, None] * T, 1e-3))
    ph = np.linspace(0, np.pi, k); cdf = lambda x: 1 / (1 + np.exp(-x / s)); nrm = cdf(np.pi) - cdf(-np.pi); log = lambda x: (lambda y: np.exp(-np.abs(y) / s) / (s * (1 + np.exp(-np.abs(y) / s)) ** 2) / nrm)((x + np.pi) % (2 * np.pi) - np.pi); out = []
    for p in range(4):
        N = np.stack([log(x - (2 * p * gt - 2 * gi + p * np.pi)) for x in ph]) if p < 3 else np.full((k, n), 1 / (2 * np.pi)); out.append(np.einsum("xh,hc->xc", N, A[p]) / n)
    return dict(v=v, R=out[0].tolist(), TT=out[1].tolist(), TRT=(out[2]).tolist(), rest=out[3].tolist(), sigma=sig.tolist())
if __name__ == "__main__":
    r = lobes(.994, .30, .23, .34, ior=1.48); json.dump(r, open(P + "hair.json", "w")); np.set_printoptions(precision=4, suppress=True); print("v", r["v"], "sigma", r["sigma"]); print("phi, R, TT rgb, TRT rgb, rest"); 
    for i, x in enumerate(np.linspace(0, 180, 25)): print("%5.1f" % x, np.array(r["R"][i])[:1], np.array(r["TT"][i]), np.array(r["TRT"][i]), np.array(r["rest"][i]))

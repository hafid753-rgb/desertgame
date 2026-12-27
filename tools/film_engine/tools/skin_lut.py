"""the measured skin (skin_ball.py) as a small picture for the graphics card, and how round his head is at every point
-> proj/game/film/data/skin_lut.tex   96 wide (how it faces the lamp, -1..1), rows: 8 a small lamp, 8 the wide soft lamp, 8 even light; the 8: flat .. a ball of .35 cm (square root of the roundness); 2 rows: brighter the more edge-on it is seen, 0..1
-> proj/game/film/data/boy/head_curve.buf   per point of the head: square root of the roundness / 2.9 a cm
-> brdf.json skin_soft, head_soft"""
import os, json, struct, numpy as np
from scipy.spatial import cKDTree
S = os.environ["FILM_WORK"]; D = S + "/gm/proj/game/film/data/"; O = D + "boy/"; z = np.load(S + "/gm/data/skin_ball.npz"); R = z["R"]; nl = z["nl"]; W = 96; KM = 2.9
F = np.stack([z["head_%.2f" % r] for r in R]).astype(float); k = 1 / R; o = np.argsort(k); k = k[o]; F = F[o]; F = np.concatenate([(F[0] - (F[1] - F[0]) * k[0] / (k[1] - k[0]))[None], F]); k = np.concatenate([[0], k]); F = np.maximum(F, 0)
v_ = np.load(S + "/gm/data/skin_view.npz"); V = np.mean([v_[q] for q in v_.files], 0); V[0] = 2 * V[1] - V[2]; vx = (np.arange(16) + .5) / 16; seen = lambda nv: np.stack([np.interp(nv, vx, V[:, q]) for q in range(3)], -1)
for i, q in enumerate(nl):                                              # the balls were measured over the whole width: take out how they were seen
    m = .93 ** 2 - q * q
    if m > 0: u = np.linspace(0, np.sqrt(m), 64); F[:, i] /= seen(np.sqrt(np.clip(1 - u * u - q * q, 0, 1))).mean(0)
    else: F[:, i] /= seen(np.array([np.sqrt(max(1 - q * q, 0))]))[0]
ok = nl < .885; near = ok & (nl > .60)                                       # the last ring of the balls is cut by their edge: from there on as the rings before it go
for i in range(len(F)):
    for q in range(3): c_ = np.polyfit(nl[near], F[i, near, q], 1); j = np.where(ok)[0][-1]; F[i, ~ok, q] = F[i, j, q] + (nl[~ok] - nl[j]) * c_[0] * .85
rows = KM * (np.arange(8) / 7) ** 2; G = np.stack([np.stack([np.interp(rows, k, F[:, i, c]) for c in range(3)], -1) for i in range(40)], 1)                                         # 8 x 40 x 3
c = np.linspace(-1, 1, 2001); T = np.zeros((8, 2001, 3))
for r in range(8):
    for q in range(3): f = G[r, :, q]; e = f[-1] + (f[-1] - f[-3]) / 2 * .5; T[r, :, q] = np.interp(c, np.r_[-1, nl, 1], np.r_[f[0], f, e])
x = (np.arange(W) + .5) / W * 2 - 1; at = lambda v: np.stack([np.stack([np.interp(v, c, T[r, :, q]) for q in range(3)], -1) for r in range(8)])
sun = at(x); g = np.random.default_rng(1); u = np.linspace(.02, .98, 24); a = np.arccos(1 - u * (1 - np.cos(.4))); ph = (np.arange(24) + .5) / 24 * 2 * np.pi; A, P = np.meshgrid(a, ph); s0 = np.sqrt(1 - x * x)
soft = sum(at(np.clip(x * np.cos(al) + s0 * np.sin(al) * np.cos(p), -1, 1)) for al, p in zip(A.ravel(), P.ravel())) / A.size / np.cos(A).mean(); even = np.repeat((2 * np.trapezoid(T, c, axis=1))[:, None], W, 1)
L = np.concatenate([sun, soft, even, np.repeat(seen((np.arange(W) + .5) / W)[None], 2, 0)]).astype(np.float32); print("even light, flat .. round", even[:, 0].round(3).tolist()); b = open(D + "skin_lut.tex", "wb"); b.write(struct.pack("<III", W, 26, 3)); L.astype(np.float16).tofile(b); b.close(); print(L.shape, L.max())
man = json.load(open(O + "boy.json")); sk = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 12); nh = man["parts"]["head"]["fine"][1]; r = man["head_rest"]; p = (sk[:nh, :3].astype(float) - np.array(r["T"])) / r["S"]; n = sk[:nh, 4:7].astype(float); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
t = cKDTree(p); H = np.zeros(nh)
for i, q in enumerate(t.query_ball_point(p, .55)):
    q = np.array([j for j in q if j != i])
    if len(q) < 4: d_, q = t.query(p[i], 9); q = q[1:]
    d = p[i] - p[q]; l2 = np.maximum((d * d).sum(1), 1e-6); f = n[q] @ n[i] > -.3; w = np.exp(-l2 / .12) * f + 1e-9; H[i] = (2 * (d @ n[i]) / l2 * w).sum() / w.sum()
j = t.query(p, 7)[1]; H = H[j].mean(1); H = np.clip(H, 0, KM); print("roundness 1/cm 5/25/50/75/95%", np.percentile(H, (5, 25, 50, 75, 95)).round(3)); np.sqrt(H / KM).astype(np.float32).tofile(O + "head_curve.buf")
C7 = np.array([0.0698, 0.1392, 0.2419, 0.3746, 0.5736, 0.8192, 0.9903]); xv = (np.arange(40) + .5) / 40; j_ = json.load(open(D + "brdf.json"))
for nme, key in (("body", "skin_soft"), ("head", "head_soft")): v = np.interp(C7, xv[1:], z[nme + "_3.50_nv"][1:]); j_[key] = [[round(float(q), 4), 0.] for q in v]; print(key, v.round(3))
json.dump(j_, open(D + "brdf.json", "w"))

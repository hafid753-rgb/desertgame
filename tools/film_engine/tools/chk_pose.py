"""what the graphics card worked out against the film's own points"""
import sys, json, numpy as np
from scipy.spatial import cKDTree
S = __import__("os").environ["FILM_WORK"] + "/gm/"; o = sys.argv[1]; f = sys.argv[2]; m = json.load(open(S + "proj/game/film/data/boy/boy.json")); b = np.fromfile(o + (".place" if len(sys.argv) < 4 else "." + sys.argv[3]), np.float32).reshape(-1, 4)[:m["fine"]]; P = b[:, :3].astype(float); q = np.load(S + "data/f%s.npz" % f)
if f == "0440": Q = np.load(S + "data/pose440.npy"); a, c = m["parts"]["hawli"]["fine"]; d = np.linalg.norm(P - Q, axis=1) * 1e3; d2 = np.delete(d, np.arange(a, a + c)); print("against the packer: all but the scarf, mm: median %.4f max %.4f; scarf (it carries its relief here) median %.3f max %.3f" % (np.median(d2), d2.max(), np.median(d[a:a + c]), d[a:a + c].max()))
F = np.fromfile(o + ".facing", np.float16).reshape(-1, 4)[:m["fine"]].astype(float); F = np.stack([F[:, 0], -F[:, 2], F[:, 1]], 1)
for n, k in (("daraa", "daraa"), ("hawli", "hawli"), ("serwal", "serwal"), ("body", "body"), ("head", "skin")):
    a, c = m["parts"][n]["fine"]; V = q[k + "|V"]; t = cKDTree(V); d, i = t.query(P[a:a + c]); N = np.zeros_like(V); np.add.at(N, q[k + "|loop"], q[k + "|N"]); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); ang = np.degrees(np.arccos(np.clip((N[i] * F[a:a + c]).sum(1), -1, 1))); print("%-7s place mm: median %.4f 99%% %.3f max %.3f   facing off by deg: median %.2f 95%% %.1f" % (n, np.median(d) * 1e3, np.percentile(d, 99) * 1e3, d.max() * 1e3, np.median(ang), np.percentile(ang, 95)))

"""the horizon round every point of the desert, carried over from one order of triangles to another (after split() in to_godot.py changed them)"""
import sys, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; C = S + "/tz/cache/"; src = open(S + "/gm/tools/to_godot.py").read(); g = {}
exec(src[src.index("def split(V, F):"):src.index("def cover(V, H):")], {"np": np}, g); split = g["split"]
def order(V, I, kind):
    c = V[I].mean(1); r = np.hypot(c[:, 0], c[:, 1]); key = np.floor(c[:, 0] / 1.7).astype(int) * 1000 + np.floor(c[:, 1] / 1.7).astype(int) if kind == "near" else np.floor(np.log(r + 1) * 3.2).astype(int) * 1000 + np.floor(np.degrees(np.arctan2(c[:, 1], c[:, 0])) / 15).astype(int); o = np.argsort(key, kind="stable"); I, key = I[o], key[o]; cut = np.r_[0, np.where(np.diff(key))[0] + 1, len(I)]; return np.concatenate([np.unique(I[a:b]) for a, b in zip(cut, cut[1:])])
for n in ("near", "far_b"):
    q = np.load(C + "terr_%s.npz" % n); V, F = q["V"].astype(np.float64), q["F"]; H = np.load(S + "/gm/data/hor_%s.npy" % n); old = order(V, np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]), n); print(n, "old order", len(old), "horizon rows", len(H), flush=True); assert len(old) == len(H)
    P = np.zeros((len(V), H.shape[1]), H.dtype); P[old] = H; new = order(V, split(V, F), n); assert np.isin(new, old).all(); np.save(S + "/gm/data/hor_%s_before.npy" % n, H); np.save(S + "/gm/data/hor_%s.npy" % n, P[new]); print("new", len(new))

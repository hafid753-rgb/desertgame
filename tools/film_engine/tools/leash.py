"""How far a point of the robe's shoulders or of the scarf's coil may ever get from the place on him where it lies: from the film's own cloth, frames 304-612.
run with simenv python, after live_data.py   ->  data/live/leash.buf (for each point of the cloth: nearest point of his shape, longest distance; 0 = free)"""
import os, sys, json, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); C = S + "/tz/cache/"; O = S + "/gm/proj/game/film/data/live/"
from scipy.spatial import cKDTree
man = json.load(open(O + "live.json")); n = man["points"]; ns = man["shape"]
rest = np.fromfile(O + "rest.buf", np.float32).reshape(-1, 4); assert len(rest) == n
rec = np.fromfile(O + "skin.buf", np.float32).reshape(-1, 16); rec = rec[-ns:]            # his shape for the clothes is the last part
bones = np.fromfile(O + "bones_film.buf", np.float32); nb = len(man["bones"]); hd = np.fromfile(O + "bone_rest.buf", np.float32).reshape(-1, 6)[:, :3]
nf = 612 - 304 + 1; bones = bones.reshape(nf, -1); print("bones", bones.shape, nb)
D = bones[:, :nb * 9].reshape(nf, nb, 3, 3) if bones.shape[1] == nb * 12 else None
B = bones.reshape(nf, nb, 12); D = B[:, :, :9].reshape(nf, nb, 3, 3); X = B[:, :, 9:]
P = rec[:, :3].astype(float); off = rec[:, 3:4]; N = rec[:, 4:7]
def unpack(a): a = np.rint(a).astype(np.int64); return np.stack([a % 128, a // 128 % 128, a // 16384], 1)
w = np.concatenate([rec[:, 8:11], rec[:, 12:15]], 1).astype(float); o = np.concatenate([unpack(rec[:, 11]), unpack(rec[:, 15])], 1); print("weights sum", w.sum(1).min(), w.sum(1).max(), "bones used up to", o.max())
P0 = P + off * N
def him(k): d = D[k][o]; x = X[k][o]; return (w[:, :, None] * (np.einsum("pbij,pbj->pbi", d, P0[:, None] - hd[o]) + x)).sum(1)
ds, hs = np.load(C + "daraa_sim.npz"), np.load(C + "hawli_sim.npz"); f0 = int(np.load(C + "anim.npz")["fr"][0]); at = lambda f: np.concatenate([ds["V"][f - f0], hs["V"][f - f0]]).astype(float)
names = man["bones"]; main = o[np.arange(ns), w.argmax(1)]; free = np.array([names[k].startswith(("lowerarm", "wrist", "hand", "finger", "metacarpal", "foot", "toe")) for k in main]) | (P[:, 2] < .25); may = np.where(~free)[0]; print("places he offers:", len(may), "of", ns, "(not his forearms, hands and feet: they go where the robe does not)", sorted({names[k].split(".")[0] for k in main[may]}))
A = [him(k) for k in range(0, nf, 4)]; Q = [at(304 + k) for k in range(0, nf, 4)]
gap = np.array([cKDTree(a).query(q)[0] for a, q in zip(A, Q)]); print("how near the cloth comes to him, share within 2 cm in every picture:", (gap.max(0) < .02).mean())
# the place on him: the one a point is nearest to on the whole
near = np.array([may[cKDTree(a[may]).query(q)[1]] for a, q in zip(A, Q)]); home = np.zeros(n, int); far = np.zeros(n)
for i in range(n):
    c, k = np.unique(near[:, i], return_counts=True); c = c[np.argsort(-k)[:6]]
    d = np.array([[np.linalg.norm(q[i] - a[j]) for a, q in zip(A[::4], Q[::4])] for j in c]); j = d.max(1).argmin(); home[i] = c[j]; far[i] = d.max(1)[j]
robe = rest[:, 2] < .5; collar = robe & (abs(rest[:, 0]) < .22) & (rest[:, 1] > -.10) & (rest[:, 1] < .10); wrap = man["wrap"]; coil = ~robe & (rest[:, 0] < wrap - .02); low = robe & ~collar
# neighbours on the cloth get much the same place and the same freedom: smooth the limit along the weave (never below what the film needs)
q_ = np.fromfile(O + "quads.buf", np.uint32).reshape(-1, 4).astype(int); e = np.concatenate([q_[:, [0, 1]], q_[:, [1, 2]], q_[:, [2, 3]], q_[:, [3, 0]]]); lim = far + np.where(collar | coil, .035, .035 + .10 * np.clip((abs(rest[:, 1]) - .10) / .60, 0, 1)); need = lim.copy()
for _ in range(12):
    t = np.zeros(n); c = np.zeros(n); [(np.add.at(t, e[:, a], lim[e[:, 1 - a]]), np.add.at(c, e[:, a], 1)) for a in (0, 1)]; lim = np.maximum(need, .5 * lim + .5 * t / np.maximum(c, 1))
for nm, m in (("robe, shoulders", collar), ("robe below", low), ("scarf, coil", coil)): print(nm, m.sum(), "points; farthest in the film: median", np.median(far[m]).round(3), "most", far[m].max().round(3), "  limit: median", np.median(lim[m]).round(3), "most", lim[m].max().round(3), "  his place, height", P[home[m]][:, 2].min().round(2), P[home[m]][:, 2].max().round(2))
keep = (collar & (far < .12)) | (coil & (far < .12)) | low; u = np.zeros((n, 2), np.uint32); u[:, 0] = home; u[:, 1] = np.where(keep, lim, 0.).astype(np.float32).view(np.uint32); u.tofile(O + "leash.buf"); print("held", keep.sum(), "of", n)
for a, b in ((-.98, -.7), (-.7, -.4), (-.4, -.1), (.1, .4), (.4, .7), (.7, .98)): m = low & (rest[:, 1] >= a) & (rest[:, 1] < b); print("  pattern y %.1f..%.1f" % (a, b), "limit", np.percentile(lim[m], [5, 50, 95]).round(2), "place height", np.percentile(P[home[m]][:, 2], [5, 50, 95]).round(2))

"""what lights the cloth that lights the cloth: for every part (and side), the mean T and G of the places its rays end on. Added to u####.npz as part|MT, part|MG.  bounce.py f,f,..."""
import sys, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from transfer import *


def run(f, n=5000, k=64):
    z = np.load(D + "f%04d.npz" % f); u = {a: b for a, b in np.load(D + "u%04d.npz" % f).items()}; d = parts(z, BODY); sc, col = scene_of(d); F, TT, GG, o = [], {0: [], 1: []}, {0: [], 1: []}, 0; X = []
    for a, q in d.items():
        if "tri" not in q: continue
        t = q["loop"][q["tri"]]; F.append(t + o); o += len(q["V"]); X.append(q["V"]); m = len(q["V"])
        for s, e in ((0, ""), (1, "_b")): TT[s].append(u.get(a + e + "|T", u.get(a + "|T", np.zeros((m, 9))))); GG[s].append(u.get(a + e + "|G", u.get(a + "|G", np.zeros((m, 9)))))
    F, X = np.concatenate(F), np.concatenate(X); TT, GG = [np.concatenate(TT[s]) for s in (0, 1)], [np.concatenate(GG[s]) for s in (0, 1)]; fn = np.cross(X[F[:, 1]] - X[F[:, 0]], X[F[:, 2]] - X[F[:, 0]]); r = np.random.default_rng(3); dirs = cosdirs(k); lum = col @ np.array([.3, .5, .2])
    for a in ("daraa", "hawli", "serwal", "body", "skin"):
        q = d[a]; N = vnormal(q); i = r.choice(len(N), n)
        for s, e in ((1, ""),) + (((-1, "_b"),) if a in ("daraa", "hawli") else ()):
            P, M = q["V"][i], N[i] * s; A, B = frame(M); w = (dirs[None, :, 0:1] * A[:, None] + dirs[None, :, 1:2] * B[:, None] + dirs[None, :, 2:3] * M[:, None]).reshape(-1, 3).astype(np.float32); p = np.repeat(P + M * .0012, k, 0).astype(np.float32); h = sc.run(p, w, query="INTERSECT"); g = h >= 0; h, w = h[g], w[g]; back = ((fn[h] * w).sum(1) > 0).astype(int); W = lum[h]; out = []
            for Q in (TT, GG): v = np.where(back[:, None] == 1, Q[1][F[h]].mean(1), Q[0][F[h]].mean(1)); out.append((v * W[:, None]).sum(0) / W.sum())
            u[a + e + "|MT"], u[a + e + "|MG"] = [x.astype(np.float32) for x in out]; print(f, a + e, "mean light where its rays end: open %.3f sand %.3f" % (out[0][0] / .282095, out[1][0] / .282095), flush=True)
    np.savez(D + "u%04d.npz" % f, **u)


if __name__ == "__main__":
    for f in sys.argv[1].split(","): run(int(f))

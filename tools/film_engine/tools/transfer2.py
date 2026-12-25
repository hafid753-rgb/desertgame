"""Light carried to every point of him, as nine numbers for each way it can take:
  T  straight from the sky, past his own clothes and the dunes
  G  from any far light (sky, moon, meteor), off the sand round him - with his shadow on it - and up to the point
  B  colour of his own clothes where they fill the view
All three hold for any light that will ever shine on him.   transfer2.py frames [rays] [second rays]"""
import sys, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from transfer import *


def go(sc, P, N, dirs, col, ground, nsec=3, eps=.0012, chunk=1_500_000, seed=1):
    """ground: embree scene of the sand (with face normals)"""
    gs, gn = ground; n, k = len(P), len(dirs); T, Gd, B, O = np.zeros((n, 9)), np.zeros((n, 9)), np.zeros((n, 3)), np.zeros(n); rg = np.random.default_rng(seed); r = rg.uniform(0, 2 * np.pi, n); step = max(1, chunk // k); c, s = np.cos(r), np.sin(r)
    for i in range(0, n, step):
        j = slice(i, min(n, i + step)); X, Y = frame(N[j]); cx, sx = c[j, None], s[j, None]; lx = dirs[None, :, 0] * cx - dirs[None, :, 1] * sx; ly = dirs[None, :, 0] * sx + dirs[None, :, 1] * cx; w = lx[..., None] * X[:, None] + ly[..., None] * Y[:, None] + dirs[None, :, 2:3] * N[j][:, None]; o = np.repeat((P[j] + N[j] * eps)[:, None], k, 1); W = w.reshape(-1, 3).astype(np.float32); Q = o.reshape(-1, 3).astype(np.float32)
        h = sc.run(Q, W, query="INTERSECT"); v = h < 0; m = np.where(v & (W[:, 2] < .35))[0]; low = np.zeros(len(W), bool)
        if len(m):
            R = gs.run(Q[m], W[m], query="INTERSECT", output=1); hit = R["primID"] >= 0; u = m[hit]; low[u] = True; q = Q[u] + W[u] * R["tfar"][hit][:, None]; gN = gn[R["primID"][hit]]; q = q + gN * .004; near = np.hypot(q[:, 0], q[:, 1]) < 9.; e = np.zeros((len(u), 9)); a, b = frame(gN)
            for _ in range(nsec):
                x1, x2 = rg.random(len(u)), rg.random(len(u)) * 2 * np.pi; rr = np.sqrt(x1); l = a * (rr * np.cos(x2))[:, None] + b * (rr * np.sin(x2))[:, None] + gN * np.sqrt(1 - x1)[:, None]; vis = np.ones(len(u)); vis[near] = sc.run(q[near].astype(np.float32), l[near].astype(np.float32), query="INTERSECT") < 0; e += sh9(l) * vis[:, None] / nsec
            np.add.at(Gd, i + u // k, e / k)
        sky = (v & ~low).reshape(w.shape[:2]); vv = v.reshape(sky.shape); T[j] = (sh9(w) * sky[..., None]).mean(1); O[j] = vv.mean(1); hh = h.reshape(sky.shape); B[j] = np.where(vv[..., None], 0, col[np.where(vv, 0, hh)]).mean(1)
    return T, Gd, B, O


def sand():
    z = np.load(D + "terr.npz") if False else None; S_ = S + "/tz/cache/"; a = np.load(S_ + "terrain.npz"); k = [q for q in a.files]; raise SystemExit(str({q: a[q].shape for q in k}))


if __name__ == "__main__":
    import struct
    def pack(p):                                                             # the engine's own tiles
        b = open(p, "rb").read(); n = struct.unpack("<I", b[4:8])[0]; at = 8; V, F, o = [], [], 0
        for _ in range(n): v, m = struct.unpack("<II", b[at:at + 8]); at += 8; V.append(np.frombuffer(b[at:at + v * 12], np.float32).reshape(-1, 3)); at += v * 24; F.append(np.frombuffer(b[at:at + m * 4], np.int32).reshape(-1, 3)[:, ::-1] + o); at += m * 4; o += v
        V, F = np.concatenate(V), np.concatenate(F); return np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1), F
    V, F = pack(S + "/gm/proj/game/film/data/terr_near.pack"); c = V[F].mean(1); F = F[np.hypot(c[:, 0], c[:, 1]) < 11]; X = V[F]; gn = np.cross(X[:, 1] - X[:, 0], X[:, 2] - X[:, 0]); gn /= np.linalg.norm(gn, axis=1, keepdims=True); gn *= np.sign(gn[:, 2:3]); gs = rtcs.EmbreeScene(); TriangleMesh(gs, X.astype(np.float32)); print("sand", len(F), flush=True); nr = int(sys.argv[2]) if len(sys.argv) > 2 else 96; ns = int(sys.argv[3]) if len(sys.argv) > 3 else 3
    for f in sys.argv[1].split(","):
        t0 = time.time(); z = np.load(D + "f%04d.npz" % int(f)); d = parts(z, BODY); sc, col = scene_of(d); dirs = cosdirs(nr); o = {}
        for a in ("daraa", "hawli", "serwal", "body", "skin"):
            q = d[a]; N = vnormal(q); T, G_, B, O = go(sc, q["V"], N, dirs, col, (gs, gn), ns); o[a + "|T"], o[a + "|G"], o[a + "|B"], o[a + "|O"] = (x.astype(np.float32) for x in (T, G_, B, O)); print(f, a, len(N), "open %.2f sky %.2f sand %.2f" % (O.mean(), T[:, 0].mean() / .282095, G_[:, 0].mean() / .282095), round(time.time() - t0, 1), flush=True)
        np.savez(D + "u%04d.npz" % int(f), **o)

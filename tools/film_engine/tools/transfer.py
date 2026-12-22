"""How much of every part of the sky (and of the lit ground) each point of him sees past his own clothes: nine numbers a vertex.
Traced once; in the game any light may shine on it.   transfer.py frame [rays]"""
import sys, time, numpy as np
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh
S = __import__("os").environ["FILM_WORK"] + ""; D = S + "/gm/data/"
BODY = ("daraa", "hawli", "serwal", "body", "skin", "blade", "guard", "grip", "pommel")
ALB = dict(daraa=(.050, .112, .230), hawli=(.53, .455, .33), serwal=(.03, .036, .062), body=(.27, .125, .07), skin=(.25, .12, .07), blade=(.3, .3, .3), guard=(.3, .2, .08), grip=(.03, .015, .01), pommel=(.3, .2, .08), hair=(.012, .009, .008))


def cosdirs(n, seed=0):
    r = np.random.default_rng(seed); k = np.arange(n) + .5; u = k / n; a = k * 2.399963; q = np.sqrt(u); return np.stack([q * np.cos(a), q * np.sin(a), np.sqrt(1 - u)], 1)


def frame(N):
    s = np.sign(N[:, 2:3]); s[s == 0] = 1; a = -1 / (s + N[:, 2:3]); b = N[:, :1] * N[:, 1:2] * a; return np.concatenate([1 + s * N[:, :1] ** 2 * a, s * b, -s * N[:, :1]], 1), np.concatenate([b, s + N[:, 1:2] ** 2 * a, -N[:, 1:2]], 1)


def sh9(d): x, y, z = d[..., 0], d[..., 1], d[..., 2]; return np.stack([np.ones_like(x), y, z, x, x * y, y * z, 3 * z * z - 1, x * z, x * x - y * y], -1) * np.array([.282095, .488603, .488603, .488603, 1.092548, 1.092548, .315392, 1.092548, .546274])


def trace(scene, P, N, dirs, tri_col, eps=.0012, chunk=2_000_000):
    """-> transfer (n, 9), colour of what is seen instead (n, 3), share of open directions"""
    n, k = len(P), len(dirs); T = np.zeros((n, 9)); B = np.zeros((n, 3)); O = np.zeros(n); r = np.random.default_rng(1).uniform(0, 2 * np.pi, n); step = max(1, chunk // k); c, s = np.cos(r), np.sin(r)
    for i in range(0, n, step):
        j = slice(i, min(n, i + step)); X, Y = frame(N[j]); cx, sx = c[j, None], s[j, None]; lx = dirs[None, :, 0] * cx - dirs[None, :, 1] * sx; ly = dirs[None, :, 0] * sx + dirs[None, :, 1] * cx; w = lx[..., None] * X[:, None] + ly[..., None] * Y[:, None] + dirs[None, :, 2:3] * N[j][:, None]; o = np.repeat((P[j] + N[j] * eps)[:, None], k, 1)
        h = scene.run(o.reshape(-1, 3).astype(np.float32), w.reshape(-1, 3).astype(np.float32), query="INTERSECT").reshape(w.shape[:2]); v = h < 0; T[j] = (sh9(w) * v[..., None]).mean(1); O[j] = v.mean(1); B[j] = np.where(v[..., None], 0, tri_col[np.where(v, 0, h)]).mean(1)
    return T, B, O


def parts(z, names=None):
    o = {}
    for k in z.files:
        a, b = k.split("|")
        if names is None or a in names: o.setdefault(a, {})[b] = z[k]
    return o


def scene_of(d, hair=None):
    V, F, C, n = [], [], [], 0
    for a, q in d.items():
        if "tri" not in q: continue
        t = q["loop"][q["tri"]]; V.append(q["V"]); F.append(t + n); C.append(np.repeat(np.array(ALB[a.split(".")[0]])[None], len(t), 0)); n += len(q["V"])
    V, F, C = np.concatenate(V), np.concatenate(F), np.concatenate(C); s = rtcs.EmbreeScene(); TriangleMesh(s, V[F].astype(np.float32)); return s, C


def vnormal(q): N = np.zeros((len(q["V"]), 3)); np.add.at(N, q["loop"], q["N"]); return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)


if __name__ == "__main__":
    for f in sys.argv[1].split(","):
        t0 = time.time(); z = np.load(D + "f%04d.npz" % int(f)); d = parts(z, BODY); sc, col = scene_of(d); dirs = cosdirs(int(sys.argv[2]) if len(sys.argv) > 2 else 96); o = {}
        for a in ("daraa", "hawli", "serwal", "body", "skin"):
            q = d[a]; N = vnormal(q); T, B, O = trace(sc, q["V"], N, dirs, col); o[a + "|T"] = T.astype(np.float32); o[a + "|B"] = B.astype(np.float32); T2, B2, O2 = trace(sc, q["V"], -N, dirs[::3], col) if a in ("daraa", "hawli") else (T * 0, B * 0, O * 0); o[a + "|T2"] = T2.astype(np.float32); print(f, a, len(N), "open %.2f inside %.2f" % (O.mean(), O2.mean()), round(time.time() - t0, 1), flush=True)
        np.savez(D + "t%04d.npz" % int(f), **o)

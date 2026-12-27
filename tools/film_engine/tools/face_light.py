"""What light gets to every point of his face in the close-up, from every direction, once and for all: face_light.py [frame]   (rtenv)
-> data/face/light.npz   dirs (head's own axes), id: the points of the once refined head that the lens can see, T: share x cosine x size of the direction, hit: what stands there otherwise"""
import os, sys, json, struct, time, numpy as np
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh
from numba import njit, prange, set_num_threads
S = os.environ["FILM_WORK"]; D = S + "/gm/data/face/"; C = S + "/tz/cache/"; sys.path.insert(0, S + "/tz/src"); set_num_threads(2)
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)
S_, T_, HB = .0104, np.array([6.305070102885183e-05, -0.04398187216504515, 1.1808961453260285]), np.array([0.0, -0.04327629921646246, 1.172033598874585]); BA = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]])


def sphere(n): i = np.arange(n) + .5; z = 1 - 2 * i / n; a = 2 * np.pi * i / ((1 + 5 ** .5) / 2); r = np.sqrt(1 - z * z); return np.stack([r * np.cos(a), r * np.sin(a), z], 1)
def normals(V, F): n = np.cross(V[F[:, 2]] - V[F[:, 0]], V[F[:, 3]] - V[F[:, 1]]); return unit(np.stack([np.bincount(F.ravel(), np.repeat(n[:, j], 4), len(V)) for j in range(3)], 1))
def to_head(W, r): R, X = np.array(r["head"]["R"]).reshape(3, 3), np.array(r["head"]["X"]); return (((W - X) @ R) + HB - T_) / S_ @ BA


def hair(step=.18):                                              # thickness of hair, twice as fine as hair_vol.py has it
    b = open(S + "/gm/proj/game/film/data/boy/hair.buf", "rb").read(); n, M, K = struct.unpack("<III", b[:12]); P = np.frombuffer(b[12:12 + n * M * 16], np.float32).reshape(n, M, 4); R = P[..., 3].astype(float); P = P[..., :3].astype(float); lo = P.min((0, 1)) - .4; N = np.ceil((P.max((0, 1)) + .4 - lo) / step).astype(int); V = np.zeros(N, np.float32); splat(P, R, V, lo, step, 60000 / n); return V, lo, step


@njit(cache=True)
def splat(P, R, V, lo, h, many):
    for i in range(P.shape[0]):
        for j in range(P.shape[1] - 1):
            a, c = P[i, j], P[i, j + 1]; L = np.sqrt(((c - a) ** 2).sum()); w = 2 * (R[i, j] + R[i, j + 1]) / 2 * L * many * .7854 / h ** 3
            for q in range(3):
                x = (a + (c - a) * (q + .5) / 3 - lo) / h - .5; k0, k1, k2 = int(np.floor(x[0])), int(np.floor(x[1])), int(np.floor(x[2])); f0, f1, f2 = x[0] - k0, x[1] - k1, x[2] - k2
                for u in range(8):
                    t0, t1, t2 = u & 1, (u >> 1) & 1, (u >> 2) & 1; p0, p1, p2 = k0 + t0, k1 + t1, k2 + t2
                    if 0 <= p0 < V.shape[0] and 0 <= p1 < V.shape[1] and 0 <= p2 < V.shape[2]: V[p0, p1, p2] += w / 3 * (f0 if t0 else 1 - f0) * (f1 if t1 else 1 - f1) * (f2 if t2 else 1 - f2)


@njit(parallel=True, cache=True)
def through(V, lo, h, X, dirs, on, skip, out):                   # how much a hair volume lets through
    st = h * 1.1; hi = np.array([V.shape[0] * h, V.shape[1] * h, V.shape[2] * h])
    for i in prange(len(X)):
        for k in range(len(dirs)):
            if not on[i, k]: continue
            d = dirs[k]; t1 = 1e9
            for a in range(3):
                if abs(d[a]) > 1e-9: t1 = min(t1, max(-(X[i, a] - lo[a]) / d[a], (hi[a] - (X[i, a] - lo[a])) / d[a]))
            s = 0.; t = skip + st * .5
            while t < t1 and s < 6.:
                p0, p1, p2 = int((X[i, 0] + d[0] * t - lo[0]) / h), int((X[i, 1] + d[1] * t - lo[1]) / h), int((X[i, 2] + d[2] * t - lo[2]) / h)
                if 0 <= p0 < V.shape[0] and 0 <= p1 < V.shape[1] and 0 <= p2 < V.shape[2]: s += V[p0, p1, p2] * st
                t += st
            out[i, k] = np.exp(-s)


if __name__ == "__main__":
    t0 = time.time(); f = int(sys.argv[1]) if len(sys.argv) > 1 else 120; ND = 1024; z = np.load(D + "shape.npz"); fr = z["fr"]; j = int(np.where(fr == f)[0][0]); rows = json.load(open(D + "frames.json")); r = rows[j]; P = z["R0"] + z["D"][j].astype(np.float32); Ff = z["Ff"]; vn = normals(P.astype(float), Ff); n1 = int(Ff[:, 0].max()) + 1
    seen = np.zeros(len(P), bool)
    for q in rows[::6]: v = unit(np.array(q["cam_head"]) - z["R0"]); seen |= (v * z["vn"]).sum(1) > -.20

    order = np.argsort(Ff[:, 2], kind="stable"); Q1 = Ff[order][:, 0]; cnt = np.bincount(Ff[:, 2] - Ff[:, 2].min()); st = np.r_[0, np.cumsum(cnt)[:-1]]; quads = Ff[order]; T1 = []
    q4 = quads.reshape(-1, 4, 4) if (cnt == 4).all() else None; assert q4 is not None, np.unique(cnt)
    e_next, e_prev, a_ = q4[:, :, 1], q4[:, :, 3], q4[:, :, 0]; ring = np.zeros((len(q4), 4), np.int64); ring[:, 0] = a_[:, 0]; cur = e_next[:, 0]
    for k in range(1, 4): m = e_prev == cur[:, None]; w = m.argmax(1); assert m.any(1).all(); ring[:, k] = a_[np.arange(len(a_)), w]; cur = e_next[np.arange(len(a_)), w]
    T1 = np.concatenate([ring[:, [0, 1, 2]], ring[:, [0, 2, 3]]]); id1 = np.arange(n1); print("points", len(id1), "of", n1, round(time.time() - t0, 1), "s", flush=True)
    e = np.load(D + "eye.npz"); g = sphere(1500); from scipy.spatial import ConvexHull; tb = ConvexHull(g).simplices; V, F, kind = [P[:n1]], [T1], [np.zeros(len(T1), int)]; o = n1
    for k in "LR": V.append(g * float(e[k + "R"]) * .995 + e[k + "c"]); F.append(tb + o); kind.append(np.ones(len(tb), int)); o += len(g)
    import pc2
    for nme, kd in (("hawli", 2), ("daraa", 3), ("body", 4)): m = np.load(C + nme + "_mesh.npz")["F"].astype(np.int64); W, s0 = pc2.read(C + nme + ".pc2"); w = to_head(np.asarray(W[f - int(s0)], float), r); V.append(w); m = m[(m >= 0).all(1)] if m.shape[1] == 4 else m; F += [m[:, [0, 1, 2]] + o, m[:, [0, 2, 3]] + o]; kind += [np.full(len(m), kd)] * 2; o += len(w); print(nme, w.min(0).round(1), w.max(0).round(1))
    V = np.concatenate(V).astype(np.float32); F = np.concatenate(F); kind = np.concatenate(kind)
    hd = np.isin(kind, (4,)) & (V[F][:, :, 1].min(1) > -9.); F, kind = F[~hd], kind[~hd]                 # the body's own neck stands inside the head's
    sc = rtcs.EmbreeScene(); TriangleMesh(sc, V[F]); dirs = sphere(ND); X, N = P[id1].astype(float), vn[id1]; NL = N @ dirs.T; hit = np.full((len(X), ND), -1, np.int32); step = 1500
    for i in range(0, len(X), step):
        s = slice(i, min(len(X), i + step)); on = NL[s] > 0; a, k = np.where(on); h = sc.run((X[s][a] + N[s][a] * .02).astype(np.float32), dirs[k].astype(np.float32), query="INTERSECT"); q = np.full(on.shape, -1, np.int32); q[a, k] = h; hit[s] = q
    print("rays done", round(time.time() - t0, 1), "s", flush=True); H, lo, h = hair(); free = (hit < 0) & (NL > 0); tr = np.zeros((len(X), ND), np.float32); through(H, lo, h, X + N * .04, dirs, free, .05, tr); print("hair done", round(time.time() - t0, 1), "s", flush=True)
    dw = 4 * np.pi / ND; T0 = (tr * np.maximum(NL, 0) * dw).astype(np.float32); what = np.where(hit >= 0, kind[np.maximum(hit, 0)], -1); near = np.where((hit >= 0) & (what == 0), F[np.maximum(hit, 0), 0], -1); back = np.full(n1, -1); back[id1] = np.arange(len(id1)); own = np.where(near >= 0, back[np.maximum(near, 0)], -1)
    cloth = np.stack([(np.maximum(NL, 0) * dw * (what == k)).sum(1) for k in (2, 3, 4)], 1); np.savez(D + "light.npz", dirs=dirs, id=id1, T=T0.astype(np.float16), own=own.astype(np.int32), cos=np.maximum(NL, 0).astype(np.float16), cloth=cloth, ring=ring, frame=f, seen=seen[:n1]); print("open", (T0.sum(1) / np.pi).mean(), "by hair cut", 1 - tr[free].mean(), "scarf", cloth.mean(0), round(time.time() - t0, 1), "s")

"""Light carried to every point of him (both faces of the cloth), and to every spot of the desert. True for any light:
  T  straight from the sky, past his clothes and the dunes          G  from any far light, off the sand - with his shadow on it - and up
  B  colour of his own clothes where they fill the view             S  (desert) this night's sky and moon, already added up, first bounce included
transfer3.py boy f,f,... [rays] | desert [rays]"""
import sys, time, struct, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from transfer import *
P_ = S + "/gm/proj/game/film/data/"; HOR = np.load(D + "horizon.npy"); SKY = np.load(D + "sky_world.npy")[::2, ::2].astype(np.float64) * .44; SAND = np.array([.434, .283, .177])
FR, FV = np.array([0, 2.5, 5, 9, 16, 30, 60, 150, 400, 1500, 5000.]), np.array([1, 1, .84, .66, .50, .37, .27, .165, .095, .055, .035]); fall = lambda r: np.interp(np.log(r + 1), np.log(FR + 1), FV)
MOON = np.array([-np.sin(np.radians(60)) * np.cos(np.radians(23)), -np.cos(np.radians(60)) * np.cos(np.radians(23)), np.sin(np.radians(23))]); EM = np.array([.42, .64, 1.]) * .72
K9 = np.array([.282095] + [.488603] * 3 + [1.092548] * 2 + [.315392, 1.092548, .546274]); A9 = np.array([1.] + [2 / 3] * 3 + [.25] * 5)
def flat(n): return sh9(n) * A9                                               # what an open patch facing n gets from each of the nine
def sky(d): q = d * [-1, -1, 1]; h, w = SKY.shape[:2]; u = (np.arctan2(q[..., 1], -q[..., 0]) / (2 * np.pi) + .5) % 1.; v = np.arctan2(q[..., 2], np.hypot(q[..., 0], q[..., 1])) / np.pi + .5; return SKY[np.clip(((1 - v) * h).astype(int), 0, h - 1), np.clip((u * w).astype(int), 0, w - 1)]


def pack(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[4:8])[0]; at = 8; V, F, o = [], [], 0
    for _ in range(n): v, m = struct.unpack("<II", b[at:at + 8]); at += 8; V.append(np.frombuffer(b[at:at + v * 12], np.float32).reshape(-1, 3)); at += v * 24; F.append(np.frombuffer(b[at:at + m * 4], np.int32).reshape(-1, 3)[:, ::-1] + o); at += m * 4; o += v
    V, F = np.concatenate(V), np.concatenate(F); return np.stack([V[:, 0], -V[:, 2], V[:, 1]], 1), F


def solid(X):
    gn = np.cross(X[:, 1] - X[:, 0], X[:, 2] - X[:, 0]).astype(np.float64); gn /= np.maximum(np.linalg.norm(gn, axis=1, keepdims=True), 1e-20); gn *= np.where(gn[:, 2:3] < 0, -1, 1); s = rtcs.EmbreeScene(); TriangleMesh(s, X.astype(np.float32)); return s, gn.astype(np.float32)


def lobe(N, rg, n):
    a, b = frame(N); x1, x2 = rg.random(n), rg.random(n) * 2 * np.pi; rr = np.sqrt(x1); return a * (rr * np.cos(x2))[:, None] + b * (rr * np.sin(x2))[:, None] + N * np.sqrt(1 - x1)[:, None]


def boy(sc, P, N, dirs, col, ground, nsec=3, eps=.0012, chunk=1_500_000, seed=1):
    gs, gn = ground; n, k = len(P), len(dirs); T, Gd, B, O = np.zeros((n, 9)), np.zeros((n, 9)), np.zeros((n, 3)), np.zeros(n); rg = np.random.default_rng(seed); r = rg.uniform(0, 2 * np.pi, n); step = max(1, chunk // k); c, s = np.cos(r), np.sin(r); FL = flat(np.array([[0, 0, 1.]]))[0]
    for i in range(0, n, step):
        j = slice(i, min(n, i + step)); X, Y = frame(N[j]); cx, sx = c[j, None], s[j, None]; lx = dirs[None, :, 0] * cx - dirs[None, :, 1] * sx; ly = dirs[None, :, 0] * sx + dirs[None, :, 1] * cx; w = lx[..., None] * X[:, None] + ly[..., None] * Y[:, None] + dirs[None, :, 2:3] * N[j][:, None]; o = np.repeat((P[j] + N[j] * eps)[:, None], k, 1); W = w.reshape(-1, 3).astype(np.float32); Q = o.reshape(-1, 3).astype(np.float32)
        h = sc.run(Q, W, query="INTERSECT"); v = h < 0; m = np.where(v & (W[:, 2] < .35))[0]; low = np.zeros(len(W), bool)
        if len(m):
            R = gs.run(Q[m], W[m], query="INTERSECT", output=1); hit = R["primID"] >= 0; u = m[hit]; low[u] = True; q = Q[u] + W[u] * R["tfar"][hit][:, None]; gN = gn[R["primID"][hit]].astype(np.float64); q = q + gN * .004; rq = np.hypot(q[:, 0], q[:, 1]); near = rq < 9.; e = np.zeros((len(u), 9))
            for _ in range(nsec): l = lobe(gN, rg, len(u)); vis = np.ones(len(u)); vis[near] = sc.run(q[near].astype(np.float32), l[near].astype(np.float32), query="INTERSECT") < 0; e += sh9(l) * vis[:, None] / nsec
            np.add.at(Gd, i + u // k, e * fall(rq)[:, None] / k)
            u = m[~hit]; az = ((np.degrees(np.arctan2(W[u, 1], W[u, 0])) % 360) * 2).astype(int) % 720; el = np.degrees(np.arcsin(np.clip(W[u, 2], -1, 1))); u, el = u[el < HOR[az]], el[el < HOR[az]]; low[u] = True; rq = np.maximum((Q[u, 2] + .5) / np.maximum(-np.sin(np.radians(el)), .004), 11.); np.add.at(Gd, i + u // k, FL[None] * fall(rq)[:, None] / k)
        skyv = (v & ~low).reshape(w.shape[:2]); vv = v.reshape(skyv.shape); T[j] = (sh9(w) * skyv[..., None]).mean(1); O[j] = vv.mean(1); hh = h.reshape(skyv.shape); B[j] = np.where(vv[..., None], 0, col[np.where(vv, 0, hh)]).mean(1)
    return T, Gd, B, O


def lamp(sc, P, N, k=24, d=(-140., 35.), half=.4):
    """share of one wide lamp behind him that his own clothes let through to each point"""
    a, e = np.radians(d); D0 = np.array([[-np.sin(a) * np.cos(e), -np.cos(a) * np.cos(e), np.sin(e)]]); X, Y = frame(D0); r = np.sqrt((np.arange(k) + .5) / k) * np.sin(half); t = np.arange(k) * 2.399963; w = X * (r * np.cos(t))[:, None] + Y * (r * np.sin(t))[:, None] + D0 * np.sqrt(1 - r * r)[:, None]; got, tot = np.zeros(len(P)), np.zeros(len(P))
    for v in w: c = np.maximum(N @ v, 0); i = np.where(c > 0)[0]; h = sc.run((P[i] + N[i] * .0012).astype(np.float32), np.repeat(v[None], len(i), 0).astype(np.float32), query="OCCLUDED"); got[i] += c[i] * (h < 0); tot += c
    return np.where(tot > 0, got / np.maximum(tot, 1e-9), 0.)


def desert(sc, gn, P, N, k, seed=5, chunk=1_200_000):
    """-> this night's light (sky + what sky and moon throw back off other sand), nine numbers for any other far light thrown back"""
    n = len(P); S_, Mo, Gd = np.zeros((n, 3)), np.zeros(n), np.zeros((n, 9)); rg = np.random.default_rng(seed); dirs = cosdirs(k); step = chunk // k
    for i in range(0, n, step):
        j = slice(i, min(n, i + step)); X, Y = frame(N[j]); r = rg.uniform(0, 2 * np.pi, len(X))[:, None]; cx, sx = np.cos(r), np.sin(r); lx = dirs[None, :, 0] * cx - dirs[None, :, 1] * sx; ly = dirs[None, :, 0] * sx + dirs[None, :, 1] * cx; w = lx[..., None] * X[:, None] + ly[..., None] * Y[:, None] + dirs[None, :, 2:3] * N[j][:, None]; W = w.reshape(-1, 3); rr = np.linalg.norm(P[j], axis=1); e_ = .004 + rr * 2e-4; Q = np.repeat((P[j] + N[j] * e_[:, None])[:, None], k, 1).reshape(-1, 3); a = np.repeat(np.arange(i, j.stop), k); L = np.zeros((len(W), 3)); m = np.where(W[:, 2] < .75)[0]; up = np.ones(len(W), bool)
        R = sc.run(Q[m].astype(np.float32), W[m].astype(np.float32), query="INTERSECT", output=1); hit = R["primID"] >= 0; u = m[hit]; up[u] = False; L[up] = np.where(W[up, 2:3] > 0, sky(W[up]), 0.)
        q = Q[u] + W[u] * R["tfar"][hit][:, None]; gN = gn[R["primID"][hit]].astype(np.float64); q = q + gN * (.004 + np.linalg.norm(q, axis=1) * 2e-4)[:, None]; fr = fall(np.hypot(q[:, 0], q[:, 1])); x = gN @ MOON; f = np.where(x > 0)[0]; lit = sc.run(q[f].astype(np.float32), np.repeat(MOON[None], len(f), 0).astype(np.float32), query="INTERSECT") < 0; m_ = np.zeros(len(u)); m_[f] = x[f] * lit * fr[f] / np.pi; np.add.at(Mo, a[u], m_ / k); l = lobe(gN, rg, len(u)); vis = sc.run(q.astype(np.float32), l.astype(np.float32), query="INTERSECT") < 0; vis &= l[:, 2] > 0; L[u] = np.where(vis[:, None], sky(l), 0.) * SAND * fr[:, None]; np.add.at(Gd, a[u], sh9(l) * (vis * fr)[:, None] / k); np.add.at(S_, a, L / k)
    return S_, Mo, Gd


if __name__ == "__main__":
    t0 = time.time(); V, F = pack(P_ + "terr_near.pack")
    if sys.argv[1] == "boy":
        c = V[F].mean(1); gs = solid(V[F[np.hypot(c[:, 0], c[:, 1]) < 11]]); nr = int(sys.argv[3]) if len(sys.argv) > 3 else 96
        for f in sys.argv[2].split(","):
            z = np.load(D + "f%04d.npz" % int(f)); d = parts(z, BODY); sc, col = scene_of(d); dirs = cosdirs(nr); o = {}
            for a in ("daraa", "hawli", "serwal", "body", "skin"):
                q = d[a]; N = vnormal(q)
                for side, s_ in (("", 1),) + ((("_b", -1),) if a in ("daraa", "hawli") else ()):
                    T, G_, B, O = boy(sc, q["V"], N * s_, dirs, col, gs); [o.__setitem__(a + side + "|" + k, x.astype(np.float32)) for k, x in zip("TGBO", (T, G_, B, O))]; o[a + side + "|F"] = lamp(sc, q["V"], N * s_).astype(np.float32); print(f, a + side, len(N), "open %.2f sky %.2f sand %.2f" % (O.mean(), T[:, 0].mean() / .282095, G_[:, 0].mean() / .282095), round(time.time() - t0, 1), flush=True)
            np.savez(D + "u%04d.npz" % int(f), **o)
    else:
        k = int(sys.argv[2]) if len(sys.argv) > 2 else 96; V2, F2 = pack(P_ + "terr_far_b.pack"); X = np.concatenate([V[F], V2[F2]]); del V, F, V2, F2; sc, gn = solid(X); del X; print("sand", len(gn), round(time.time() - t0, 1), flush=True)
        def points(x, y): sh = x.shape; o = np.stack([x.ravel(), y.ravel(), np.full(x.size, 400.)], 1).astype(np.float32); R = sc.run(o, np.repeat(np.array([[0, 0, -1.]], np.float32), len(o), 0), query="INTERSECT", output=1); ok = R["primID"] >= 0; z = np.where(ok, 400 - R["tfar"], 0.); return np.stack([x, y, z.reshape(sh)], -1), ok.reshape(sh)
        def facing(P): a = np.gradient(P, axis=1); b = np.gradient(P, axis=0); n = np.cross(a, b); n /= np.maximum(np.linalg.norm(n, axis=-1, keepdims=True), 1e-20); return n * np.where(n[..., 2:] < 0, -1, 1)
        x, y = np.meshgrid(-9.8 + (np.arange(640) + .5) * 19.6 / 640, -4.9 + (np.arange(480) + .5) * 14.7 / 480); u, v = np.meshgrid(np.arange(640) * 2 * np.pi / 640, (np.arange(288) + .5) / 288)      # near: a plain map; far: rings, closer together near him
        for nm, x, y in (("near", x, y), ("far", 4. * np.exp(v * np.log(1300.)) * np.cos(u), 4. * np.exp(v * np.log(1300.)) * np.sin(u))):
            P, ok = points(x, y); N = facing(P); s, mo, g = desert(sc, gn, P.reshape(-1, 3), N.reshape(-1, 3), k); np.savez(D + "desert_%s.npz" % nm, M=mo.reshape(x.shape).astype(np.float32), S=s.reshape(*x.shape, 3).astype(np.float32), G=g.reshape(*x.shape, 9).astype(np.float32), ok=ok, N=N.astype(np.float32), P=P.astype(np.float32)); print(nm, x.shape, "found", ok.mean().round(3), "mean", s.mean(0).round(5), round(time.time() - t0, 1), flush=True)

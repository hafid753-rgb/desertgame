"""The light that falls on his eyes in the close-up, traced for every moment: on the white, and on the iris behind the clear dome. The lids, their lashes, brow, nose and hair stand in its way; his skin gives some of it back.
face_eye.py [check]   (rtenv, after face_lamp.py)  -> game/film/data/face/eyelight.tex: a tile of 16 (from his right to his left along the slit) x 8 (from under the upper lid down to the lower one, closer together at the top) for each frame, side by side;
from the top: his left eye's white, his left iris, his right eye's white, his right iris. check: beside the film's own layers (data/face/eyepx.npz)"""
import sys, json, struct, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_lit import *; from face_lamp import named
NU, NV = 16, 8; UP = (np.arange(NV) + .5) / NV; SV = UP ** 2; SU = (np.arange(NU) + .5) / NU; LIMB = .575; PART = dict(key=.81, fill=.54, rim=.20, sky=.89, sand=.44, own=.40)          # how much of each the film's own layers show (check)
KINDS = ("key", "fill", "rim", "sky", "sand", "own")


def disc(d, h, n):                                               # n directions spread evenly over a round lamp of half-width h
    i = np.arange(n) + .5; z = 1 - (1 - np.cos(h)) * i / n; a = i * 2.399963; r = np.sqrt(1 - z * z); u = unit(np.cross(d, [0., 1., 0.] if abs(d[1]) < .9 else [1., 0., 0.])); v = np.cross(d, u); return r[:, None] * (np.cos(a)[:, None] * u + np.sin(a)[:, None] * v) + z[:, None] * d
def cosine(n): i = np.arange(n) + .5; r = np.sqrt(i / n); a = i * 2.399963; return np.stack([r * np.cos(a), r * np.sin(a), np.sqrt(1 - i / n)], 1)
def frame_of(n): t = unit(np.cross(n, np.where(np.abs(n[:, 1:2]) < .9, [[0., 1., 0.]], [[1., 0., 0.]]))); return np.stack([t, np.cross(n, t), n], 1)                       # rows: two sides and the way it faces
def turn(a): cy, sy, cp, sp = np.cos(a[0]), np.sin(a[0]), np.cos(a[1]), np.sin(a[1]); return np.array([[cy, -sp * sy, cp * sy], [0, cp, sp], [-sy, -sp * cy, cp * cy]])


def prisms(P, r):                                                # hairs as three-sided rods: triangles
    t = unit(np.gradient(P, axis=1)); s = unit(np.cross(t, [.3, .1, 1.])); q = np.cross(t, s); a = np.arange(3) * 2 * np.pi / 3; c = P[:, :, None] + (r[None, :, None, None] * 1.21) * (np.cos(a)[:, None] * s[:, :, None] + np.sin(a)[:, None] * q[:, :, None]); b = np.roll(c, -1, 2); A, B, C, D_ = c[:, :-1], b[:, :-1], b[:, 1:], c[:, 1:]; return np.concatenate([np.stack([A, B, C], -2), np.stack([A, C, D_], -2)]).reshape(-1, 3, 3)


class Eyes:
    def __init__(s):
        z = np.load(D + "shape.npz"); s.R0 = z["R0"]; s.Dm = z["D"]; s.fr = z["fr"]; q = np.load(D + "light.npz"); ring = q["ring"]; s.n1 = int(ring.max()) + 1; s.T1 = np.concatenate([ring[:, [0, 1, 2]], ring[:, [0, 2, 3]]]); s.id = q["id"]; hz = np.load(D + "hairs.npz"); s.hz = {k: hz[k] for k in hz.files if k.startswith("lash")}; s.e = np.load(D + "eye.npz"); L = np.load(D + "lamp.npz"); s.id1 = np.load(D + "geo.npz")["id1"]; s.U, s.C, s.lf = L["U"], L["C"], L["frames"]; s.A = np.load(D + "sss.npz")["A"][s.id1]; s.back = np.full(s.n1, -1); m = s.id1 < s.n1; s.back[s.id1[m]] = np.where(m)[0]; s.H = hair(); g = sphere(4000); from scipy.spatial import ConvexHull; s.g = g; s.tb = ConvexHull(g).simplices
    def points(s, r, e):                                         # where the tile's points lie on this eye: on the white, on the iris; which way they face
        l = r["lid"][e]; x0, x1 = l["x0"], l["x1"]; gx = np.linspace(0, 1, 24); R = float(s.e[e + "R"]); c = s.e[e + "c"]; zl = float(s.e[e + "zl"]); M = turn(r["rot"][e]); U, Q = np.meshgrid(SU, SV); x = x0 + U * (x1 - x0); up, lo = np.interp(U, gx, l["up"]), np.interp(U, gx, l["lo"]); y = up - Q * (up - lo); dx, dy = x - c[0], y - c[1]; W = np.stack([dx, dy, np.sqrt(np.maximum(R * R - dx * dx - dy * dy, .04))], -1); n = unit(W); q = W.copy()
        for _ in range(12):
            a = q @ M; k = np.hypot(a[..., 0], a[..., 1]); f = np.minimum(1, .54 / np.maximum(k, 1e-6)); want = zl - .070 - .050 * (1 - (np.minimum(k, .54) / .552) ** 2); q[..., 2] += (want - a[..., 2]) / max(M[2, 2], .3)
        a = q @ M; k = np.hypot(a[..., 0], a[..., 1]); f = np.minimum(1, .54 / np.maximum(k, 1e-6)); a[..., :2] *= f[..., None]; a[..., 2] = zl - .070 - .050 * (1 - (np.minimum(k, .54) / .552) ** 2); I = a @ M.T; ax = np.broadcast_to(M[:, 2], I.shape); return (W * (1 + .004 / R) + c).reshape(-1, 3), n.reshape(-1, 3), (I + c).reshape(-1, 3), ax.reshape(-1, 3)
    def scene(s, j, ball):
        P = (s.R0[: s.n1] + s.Dm[j][: s.n1].astype(np.float32)); tr = [P[s.T1]]; kd = [np.zeros(len(s.T1), int)]; r = rows[j]
        for k, v in s.hz.items(): up = k.endswith("up"); t = np.linspace(0, 1, v.shape[2]); p = prisms(v[j].astype(float), (.0056 if up else .0031) * (1 - .90 * t ** 1.5)); tr.append(p); kd.append(np.ones(len(p), int))
        if ball:
            for e in "LR": M = turn(r["rot"][e]); g = s.g; keep = (g[s.tb][:, :, 2].min(1) < np.cos(1.0 * float(s.e[e + "phiL"]))); tr.append((g @ M.T * float(s.e[e + "R"]) + s.e[e + "c"])[s.tb[keep]]); kd.append(np.full(int(keep.sum()), 2))
        sc = rtcs.EmbreeScene(); TriangleMesh(sc, np.concatenate(tr).astype(np.float32)); return sc, np.concatenate(kd), P
    def light(s, j, nb=96, layers=(0, 1)):
        r = rows[j]; out = np.zeros((4, NU * NV, 3)); parts = {k: np.zeros((4, NU * NV, 3)) for k in KINDS}; H, lo, h = s.H; skin = s.U @ s.C[int(np.where(s.lf == r["f"])[0][0])].T * s.A; dirs = sphere(1024); env, g = surround(r, dirs)
        pts = [s.points(r, e) for e in "LR"]
        for lay in layers:
            X = np.concatenate([p[2 * lay] for p in pts]); N = np.concatenate([p[2 * lay + 1] for p in pts]); sc, kd, P = s.scene(j, lay == 1); nb1 = nb * 2; i0 = [0 + lay, 2 + lay]
            def see(o, d): return sc.run(o.astype(np.float32), d.astype(np.float32), query="INTERSECT")
            for k, (d, c, hw, kind) in named(r).items():
                if kind == "acc": continue
                hd = headdir(r, d); n = 96 if hw > .3 else 32 if hw > .12 else 8; hh = max(hw, .012); q = disc(hd, hh, n); nl = np.maximum(N @ q.T, 0); a, b = np.where(nl > 0); v = np.zeros(nl.shape); hit = see(X[a], q[b]); v[a, b] = hit < 0; fre = v > 0; t = np.ones(nl.shape, np.float32); through(H, lo, h, X.astype(float), q, fre, .3, t); v = v * t; L0 = (1 + np.cos(hw)) / 2 / (np.pi * np.sin(hh) ** 2); E = (nl * v).sum(1) * L0 * 2 * np.pi * (1 - np.cos(hh)) / n
                for i in (0, 1): parts[kind][i0[i]] += E[i * NU * NV: (i + 1) * NU * NV, None] * c * PART[kind]
            q = cosine(nb1); F_ = frame_of(N); d = np.einsum("kj,njm->nkm", q, F_).reshape(-1, 3); o = np.repeat(X, nb1, 0); hit = see(o, d); w = np.pi / nb1; near = np.argmax(dirs @ d[: 1].T) if False else None; free = hit < 0; k = np.zeros(len(d), int); fi = np.where(free)[0]
            for a in range(0, len(fi), 20000): k[fi[a:a + 20000]] = np.argmax(d[fi[a:a + 20000]] @ dirs.T, 1)
            R = np.array(r["head"]["R"]).reshape(3, 3); up = (np.stack([d[:, 0], -d[:, 2], d[:, 1]], 1) @ R.T)[:, 2] > 0; e_ = env[k] * free[:, None]; hs = (hit >= 0) & (kd[np.maximum(hit, 0)] == 0); vi = s.back[s.T1[np.where(hs, hit, 0), 0]]; sk = np.where((hs & (vi >= 0))[:, None], skin[np.maximum(vi, 0)], 0.)
            for nm, val in (("sky", e_ * up[:, None]), ("sand", e_ * ~up[:, None]), ("own", sk)):
                g_ = val.reshape(len(X), nb1, 3).sum(1) * w
                for i in (0, 1): parts[nm][i0[i]] += g_[i * NU * NV: (i + 1) * NU * NV] * PART[nm]
        return sum(parts.values()), parts


def to_px(r, X, W=1920, H=806):                                  # points in his head's centimetres -> pixels of the film
    d = X - np.array(r["cam_head"]); b = np.stack([d[:, 0], -d[:, 2], d[:, 1]], 1); w = b @ np.array(r["head"]["R"]).reshape(3, 3).T; c = w @ np.array(r["cam"]["R"]).reshape(3, 3); f = r["cam"]["lens"] / 36.; return np.stack([(c[:, 0] / -c[:, 2] * f + .5) * W, (.5 * H / W - c[:, 1] / -c[:, 2] * f) * W], 1)


def film_white(r, W_, z):                                        # what the film's layers say falls on the white at these points
    f = r["f"]; px = z["%d|px" % f].astype(int); im = np.full((806, 1920, 3), np.nan, np.float32); ok = z["%d|dcol" % f].astype(np.float32).max(1) > .08; im[px[ok, 1], px[ok, 0]] = z["%d|dlight" % f].astype(np.float32)[ok] * np.pi; p = np.rint(to_px(r, W_) - .5).astype(int); got = np.full((len(p), 3), np.nan); n = 2 if f < 190 else 1
    for i in range(NU, len(p)):
        x, y = p[i]
        if 2 < x < 1917 and 2 < y < 803: b = im[y - n: y + n + 1, x - n: x + n + 1].reshape(-1, 3); g = np.isfinite(b[:, 0]); got[i] = b[g].mean(0) if g.sum() > .88 * len(b) else np.nan
    return got


def filled(A, w, sy=.9, sx=1.4):                                 # gaps closed from their neighbours
    from scipy.ndimage import gaussian_filter; m = np.isfinite(A) & (w > 0); q = np.where(m, A, 0) * w; return gaussian_filter(q, (sy, sx), mode="nearest") / np.maximum(gaussian_filter(np.where(m, w, 0.), (sy, sx), mode="nearest"), 1e-3)


if __name__ == "__main__":
    t0 = time.time(); rows = json.load(open(D + "frames.json")); E = Eyes(); at = {r["f"]: j for j, r in enumerate(rows)}; z = np.load(D + "eyepx.npz"); have = sorted({int(k.split("|")[0]) for k in z.files}); print("read %.0f s, film frames" % (time.time() - t0), len(have), flush=True)
    if "check" in sys.argv:
        from scipy.optimize import nnls; A, B = [], []
        for f in have[::6]:
            r = rows[at[f]]; L, parts = E.light(at[f])
            for e in (0, 1):
                got = film_white(r, E.points(r, "LR"[e])[0], z); m = np.isfinite(got[:, 0]); mine = L[2 * e][m]; A.append(got[m]); B.append(np.stack([parts[k][2 * e][m] for k in KINDS], 1)); print(f, "LR"[e], "points", m.sum(), "film", got[m].mean(0).round(4), "traced", mine.mean(0).round(4), "ratio", (mine.mean(0) / got[m].mean(0)).round(2), flush=True)
        A, B = np.concatenate(A), np.concatenate(B); w = 1 / (A.mean(1) + .01); x = nnls(np.concatenate([B[:, :, c] * w[:, None] for c in range(3)]), np.concatenate([A[:, c] * w for c in range(3)]))[0]; print(KINDS, "would fit best times", x.round(2)); sys.exit()
    n = 306; T = np.zeros((n, 4, NV, NU, 3), np.float32); old = D + "eyelight.npz"
    if "again" in sys.argv or "iris" in sys.argv: T = np.load(old)["T"]
    if "again" not in sys.argv:
        for f in range(n):
            if "iris" in sys.argv: T[f, 1::2] = E.light(at[f], layers=(1,))[0].reshape(4, NV, NU, 3)[1::2]
            else: T[f] = E.light(at[f])[0].reshape(4, NV, NU, 3)
            if f % 60 == 0: print(f, "%.0f s" % (time.time() - t0), flush=True)
        np.savez(old, T=T)
    U, Q = np.meshgrid(SU * 2 - 1, UP * 2 - 1); base = np.stack([np.ones_like(U), U, Q, U * Q, U * U, Q * Q], -1).reshape(-1, 6); K = np.zeros((n, 2, NV, NU))
    for e in (0, 1):
        R = []
        for f in have: r = rows[at[f]]; got = film_white(r, E.points(r, "LR"[e])[0], z).mean(1).reshape(NV, NU); R.append(np.log(np.clip(got / np.maximum(T[f, 2 * e].mean(-1), 1e-5), .2, 4.)))
        R = np.array(R); cnt = np.isfinite(R).sum(0); med = np.nanmedian(np.where(cnt[None] > 4, R, np.nan), 0); M0 = filled(med, np.minimum(cnt, 20.)); C_ = []
        for q in R:
            m = np.isfinite(q); y = (q - M0)[m]; b = base[m.ravel()]; w = 1. / (1 + np.abs(y) / .15); lam = np.diag([2., 4, 4, 8, 8, 8]); C_.append(np.linalg.solve((b * w[:, None]).T @ b + lam, (b * w[:, None]).T @ y) if m.sum() > 6 else np.full(6, np.nan))
        C_ = np.array(C_); good = np.isfinite(C_[:, 0]); C_ = np.stack([np.interp(np.arange(n), np.array(have)[good], C_[good, i]) for i in range(6)], 1); C_[240:] *= np.clip((300 - np.arange(240, n)) / 60., 0, 1)[:, None]; K[:, e] = np.clip(M0 + (C_ @ base.T).reshape(n, NV, NU), np.log(.35), np.log(1.8)); left = np.array([np.nanmean(np.abs(q - K[f, e])) for q, f in zip(R, have)]); print("LR"[e], "film / traced, the usual:"); print(np.exp(M0).round(2)); print("left over", np.nanmean(left).round(3), "before", np.nanmean(np.abs(R)).round(3), "strength over time", np.exp(C_[have, 0]).round(2))
    o = T.copy(); o[:, 1::2] *= 1.12                               # (the iris: held against the film at 50 and 112)
    for e in (0, 1): o[:, 2 * e] *= np.exp(K[:, e])[..., None]
    im = np.ones((4 * NV, n * NU, 4), np.float16); im[..., :3] = o.transpose(1, 2, 0, 3, 4).reshape(4 * NV, n * NU, 3); open(S + "/gm/proj/game/film/data/face/eyelight.tex", "wb").write(np.array([n * NU, 4 * NV, 4], np.uint32).tobytes() + im.tobytes()); print("written", im.shape, im[..., :3].max(), "%.0f s" % (time.time() - t0))

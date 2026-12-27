"""Everything the film scene loads: vertex caches of body, trousers and cloth,
the desert meshes, the cloth textures. usage: prep.py [geo] [cloth] [terr] [tex]"""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import rig as R, pc2, terrain as T, dune
from scipy.ndimage import gaussian_filter1d, gaussian_filter
from PIL import Image, ImageDraw, ImageFilter
C = R.C
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def lbs(rg, P, W, D, X):
    top = np.argsort(-W, 1)[:, :6]; w = np.take_along_axis(W, top, 1); w = w / w.sum(1, keepdims=True); out = np.zeros((len(D), len(P), 3), np.float32)
    for f in range(len(D)):
        Tn = X[f] - np.einsum("bij,bj->bi", D[f], rg.h)
        for k in range(6): b = top[:, k]; out[f] += w[:, k, None] * (np.einsum("nij,nj->ni", D[f][b], P) + Tn[b])
    return out


def tuck(V, F, P, W, nm):
    """skin that is always under the robe or the trousers is drawn in a little, so it can never show through a fold"""
    g = lambda *k: W[:, [i for i, n in enumerate(nm) if n.startswith(k)]].sum(1); trunk = g("spine", "clavicle", "shoulder", "pelvis", "root", "breast"); arm = g("upperarm"); leg = g("upperleg"); w = np.clip(trunk + arm + leg, 0, 1); w = w * np.maximum(ss(.075, .100, abs(P[:, 0])), ss(.90, .84, P[:, 2])) * ss(1.09, 1.07, P[:, 2]); T = np.concatenate([F[:, [0, 1, 2]], F[:, [0, 2, 3]]]); T = T[(T >= 0).all(1)]; d = (.0075 * w)[:, None].astype(np.float32); print("tucked", int((w > .5).sum()), "of", len(w), "z", P[:, 2].max())
    for f in range(len(V)):
        n = np.cross(V[f][T[:, 1]] - V[f][T[:, 0]], V[f][T[:, 2]] - V[f][T[:, 0]]); N = np.zeros_like(V[f])
        for c in range(3): np.add.at(N, T[:, c], n)
        V[f] -= N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12) * d
    return V


def geo():
    z = np.load(C + "anim.npz"); rg = R.Rig(); fr = z["fr"]; D, X = z["D"].astype(float), z["X"].astype(float); vid = z["vid"]; W = rg.W; nm = rg.names; hd = W[:, [i for i, n in enumerate(nm) if n.startswith(("neck", "head", "jaw", "eye", "oris", "tongue", "special", "levator", "orbicularis", "risorius", "temporalis", "oculi"))]].sum(1)
    F = rg.F[rg.grp == "body"]; keep = np.array([hd[f[f >= 0]].max() < .55 for f in F]); F = F[keep]; used = np.unique(F[F >= 0]); rm = np.full(len(rg.P), -1); rm[used] = np.arange(len(used)); bi = np.full(len(rg.P), -1); bi[vid] = np.arange(len(vid)); V = tuck(z["V"][:, bi[used]].astype(np.float32), np.where(F >= 0, rm[F], -1), rg.P[used], W[used], nm); pc2.write(C + "body.pc2", V, fr[0]); FF = np.where(F >= 0, rm[F], -1); Pr = rg.P[used]; fing = W[:, [i for i, n in enumerate(nm) if n.startswith("finger")]].sum(1)[used]; np.savez(C + "body_mesh.npz", F=FF, rest=Pr, fing=fing, V0=V[0]); print("body", V.shape)
    # loose trousers from the tights proxy
    F = rg.F[rg.grp == "helper-tights"]; zc = np.array([rg.P[f[f >= 0], 2].mean() for f in F]); xc = np.array([abs(rg.P[f[f >= 0], 0]).mean() for f in F]); F = F[(zc > .175) & (zc < .70) & (xc < .24)]; used = np.unique(F[F >= 0]); rm = np.full(len(rg.P), -1); rm[used] = np.arange(len(used)); FF = np.where(F >= 0, rm[F], -1); P = rg.P[used].copy(); N = np.zeros_like(P)
    for f in FF: q = f[f >= 0]; n = np.cross(P[q[1]] - P[q[0]], P[q[-1]] - P[q[0]]); N[q] += n
    for sg in (-1, 1):
        m = np.sign(P[:, 0]) == sg; zs = P[:, 2]; ax = rg.j("upperleg01.L" if sg > 0 else "upperleg01.R"); kn = rg.j("lowerleg01.L" if sg > 0 else "lowerleg01.R"); an = rg.j("foot.L" if sg > 0 else "foot.R"); c = np.stack([np.interp(zs, [an[2], kn[2], ax[2]], [an[i], kn[i], ax[i]]) for i in (0, 1)], 1); r = P[:, :2] - c; l = np.linalg.norm(r, axis=1, keepdims=True); leg = zs < .60; infl = np.interp(zs, [.17, .19, .24, .36, .50, .60, .70], [.016, .019, .026, .034, .036, .024, .010]); a = np.arctan2(r[:, 1], r[:, 0]); fold = .0035 * np.sin(a * 7 + zs * 9) * ss(.16, .3, zs) + .003 * np.sin(zs * 95 + 2 * a) * ss(.17, .22, zs); k = m & leg; P[k, :2] = (c + r / np.maximum(l, 1e-6) * (l + (infl + fold)[:, None]))[k]
        k = m & ~leg; n = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12); P[k] += (n * infl[:, None] * np.sign((n * np.c_[r, 0 * zs]).sum(1, keepdims=True)))[k]
    V = lbs(rg, P, W[used], D, X); pc2.write(C + "serwal.pc2", V, fr[0]); np.savez(C + "serwal_mesh.npz", F=FF, V0=V[0], rest=P); print("serwal", V.shape)


def under(V, rest, S, wrap, srest, X):
    """where the robe's collar would show through the scarf wound over it, it is laid back beneath"""
    from scipy.spatial import cKDTree
    k = np.where((abs(rest[:, 0]) < .20) & (rest[:, 1] > -.16) & (rest[:, 1] < .13))[0]; w = srest[:, 0] < wrap + .10; F = S["F"]; F = F[w[F].all(1)]; n_ = 0
    for f in range(len(V)):
        q = S["V"][f][F].astype(float); c = q.mean(1); n = np.cross(q[:, 2] - q[:, 0], q[:, 3] - q[:, 1]); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12); o = c - (X[f] + [0, 0, -.05]); n *= np.sign((n * o).sum(1, keepdims=True)); p = V[f][k].astype(float); d, j = cKDTree(c).query(p, k=6); mv = np.zeros(len(p)); go = np.zeros_like(p)
        for m in range(6): r_ = p - c[j[:, m]]; h = (r_ * n[j[:, m]]).sum(1); t = np.linalg.norm(r_ - h[:, None] * n[j[:, m]], axis=1); hit = (h > -.0035) & (h < .022) & (t < .009); a = np.where(hit, h + .0045, 0.); up = a > mv; mv = np.where(up, a, mv); go = np.where(up[:, None], n[j[:, m]], go)
        V[f][k] -= (go * mv[:, None]).astype(np.float32); n_ = max(n_, int((mv > .004).sum()))
    print("collar points laid under the scarf, at most", n_); return V


def cloth():
    for nm, sig in (("daraa", .65), ("hawli", .75)):
        q = np.load(C + nm + "_sim.npz"); V = gaussian_filter1d(q["V"].astype(np.float32), sig, axis=0, mode="nearest"); F = q["F"].copy(); rest = q["rest"].copy(); n = V.shape[1]
        if nm == "daraa": S = np.load(C + "hawli_sim.npz"); S = {k: S[k] for k in S.files}; S["V"] = gaussian_filter1d(S["V"].astype(np.float32), .75, axis=0, mode="nearest"); z_ = np.load(C + "anim.npz"); nb = [str(b) for b in np.load(C + "body.npz")["bones"]].index("neck02"); V = under(V, rest, S, float(S["wrap"]), S["rest"], z_["X"][:, nb].astype(float))
        rm = np.arange(n); sew = q["sew"]
        for a, b in (sew if len(sew) else []): V[:, a] = (V[:, a] + V[:, b]) / 2; rm[b] = a
        uvF = rest[F]; F = rm[F]; used = np.unique(F); m = np.full(n, -1); m[used] = np.arange(len(used)); F = m[F]; V = V[:, used]; pc2.write(C + nm + ".pc2", V, q["n0"]); np.savez(C + nm + "_mesh.npz", F=F, uv=uvF.astype(np.float32), V0=V[0], **{k: q[k] for k in ("half_w", "length", "neck", "wrap", "tail", "width") if k in q}); print(nm, V.shape, len(F))


def spaced(lo, hi, d0, core, grow, dmax):
    """1-D nodes: fine inside |core|, coarser away from it"""
    def side(end):
        x, d, o = core, d0, []
        while x < end: o.append(x); d = min(d * grow, dmax); x += d
        return np.array(o + [end])
    mid = np.arange(-core, core, d0); return np.unique(np.concatenate([-side(-lo)[::-1], mid, side(hi)]))


def quads(ny, nx):
    i = np.arange(ny * nx).reshape(ny, nx); return np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)


def terr():
    xs = spaced(-10., 10., .0115, 1.05, 1.006, .045); ys = np.arange(-5.0, 10.001, .0112); X, Y = np.meshgrid(xs, ys); Z = np.zeros_like(X)
    for i in range(0, len(ys), 80): Z[i:i + 80] = T.height(X[i:i + 80], Y[i:i + 80])
    e = np.minimum(ss(10, 9.2, abs(X)), np.minimum(ss(-5, -4.2, Y), ss(10, 9.2, Y))); Z = Z * e + T.height(X, Y, False) * (1 - e); print("near", X.shape, X.size); np.savez(C + "terr_near.npz", V=np.stack([X, Y, Z], -1).reshape(-1, 3).astype(np.float32), F=quads(*X.shape).astype(np.int32))
    # rings out to the horizon
    r = np.concatenate([np.arange(3.5, 60, .22), 60 * 1.0068 ** np.arange(0, int(np.log(5200 / 60) / np.log(1.0068)) + 1)]); a = np.linspace(0, 2 * np.pi, 1801); A, Rr = np.meshgrid(a, r); X, Y = Rr * np.cos(A), Rr * np.sin(A); Z = T.height(X, Y, False); ins = np.minimum(np.minimum(10 - abs(X), Y + 5), 10 - Y); Z = Z - .06 * ss(.0, .5, ins); F = quads(*X.shape); hole = (ins.ravel()[F] > 1.2).all(1); V = np.stack([X, Y, Z], -1).reshape(-1, 3); np.savez(C + "terr_far.npz", V=V.astype(np.float32), F=F[~hole].astype(np.int32)); print("far", X.shape, X.size, "max r", r[-1])


def terrf():
    """the near sand of the close-up: the crest and the whole slip face the lens backs down"""
    xs = spaced(-13., 13., .0115, 1.05, 1.006, .040); ys = np.concatenate([-np.arange(3.6, 13.2, .0165)[::-1], np.arange(-3.59, 2.4, .0115), np.arange(2.4, 6., .05)]); X, Y = np.meshgrid(xs, ys); Z = np.zeros_like(X)
    for i in range(0, len(ys), 80): Z[i:i + 80] = T.height(X[i:i + 80], Y[i:i + 80])
    e = np.minimum(ss(13, 12, abs(X)), np.minimum(ss(-13.2, -12.4, Y), ss(6, 5, Y))); Z = Z * e + T.height(X, Y, False) * (1 - e); print("near, face", X.shape, X.size); np.savez(C + "terr_near_f.npz", V=np.stack([X, Y, Z], -1).reshape(-1, 3).astype(np.float32), F=quads(*X.shape).astype(np.int32))
    r = np.concatenate([np.arange(3.5, 60, .22), 60 * 1.0068 ** np.arange(0, int(np.log(5200 / 60) / np.log(1.0068)) + 1)]); a = np.linspace(0, 2 * np.pi, 1801); A, Rr = np.meshgrid(a, r); X, Y = Rr * np.cos(A), Rr * np.sin(A); Z = T.height(X, Y, False); ins = np.minimum(np.minimum(13 - abs(X), Y + 13.2), 6 - Y); Z = Z - .06 * ss(.0, .5, ins); F = quads(*X.shape); hole = (ins.ravel()[F] > 1.2).all(1); np.savez(C + "terr_far_f.npz", V=np.stack([X, Y, Z], -1).reshape(-1, 3).astype(np.float32), F=F[~hole].astype(np.int32))


def terrb():
    """the sector the back shot looks into, finely meshed so the crests run clean"""
    r = np.concatenate([np.arange(3.5, 60, .15), 60 * 1.0034 ** np.arange(0, int(np.log(420 / 60) / np.log(1.0034))), 420 * 1.0068 ** np.arange(0, int(np.log(5200 / 420) / np.log(1.0068)) + 1)]); a = np.radians(-90. + np.arange(-66., 66.001, .092)); A, Rr = np.meshgrid(a, r); X, Y = Rr * np.cos(A), Rr * np.sin(A); Z = np.zeros_like(X)
    for i in range(0, len(r), 100): Z[i:i + 100] = T.height(X[i:i + 100], Y[i:i + 100], False)
    dr = np.gradient(r); far = np.where(r > 38)[0]                                               # a crest between two rings would break into teeth: every ring takes the highest ground of its own strip
    for o in np.linspace(-.5, .5, 9):
        for i in range(far[0], len(r), 100): q = r[i:i + 100, None] + o * dr[i:i + 100, None]; Z[i:i + 100] = np.maximum(Z[i:i + 100], T.height(q * np.cos(A[i:i + 100]), q * np.sin(A[i:i + 100]), False))
    w = np.exp(-((X + 14.) / 7.) ** 4 - ((Y + 303.) / 13.) ** 4); k = w > .01; m = sum(T.height(X[k] + o, Y[k], False) for o in (-15., -12., -9., 9., 12., 15.)) / 6; Z[k] = Z[k] * (1 - w[k]) + m * w[k]      # one gully that caught the moon like a post
    ins = np.minimum(np.minimum(10 - abs(X), Y + 5), 10 - Y); Z = Z - .06 * ss(.0, .5, ins); F = quads(*X.shape); hole = (ins.ravel()[F] > 1.2).all(1); V1 = np.stack([X, Y, Z], -1).reshape(-1, 3); F1 = F[~hole]
    r = np.concatenate([np.arange(3.5, 60, .5), 60 * 1.02 ** np.arange(0, int(np.log(1500 / 60) / np.log(1.02)) + 1)]); a = np.radians(-90. + np.arange(66., 294.001, .4)); A, Rr = np.meshgrid(a, r); X, Y = Rr * np.cos(A), Rr * np.sin(A); Z = T.height(X, Y, False); ins = np.minimum(np.minimum(10 - abs(X), Y + 5), 10 - Y); Z = Z - .06 * ss(.0, .5, ins); F = quads(*X.shape); hole = (ins.ravel()[F] > 1.2).all(1); V2 = np.stack([X, Y, Z], -1).reshape(-1, 3); F2 = F[~hole] + len(V1)
    np.savez(C + "terr_far_b.npz", V=np.concatenate([V1, V2]).astype(np.float32), F=np.concatenate([F1, F2]).astype(np.int32)); print("far, back shot", len(V1), len(V2))


# ------------------------------------------------------------------ the cloth's own ornament
def star8(d, cx, cy, r, **k):
    a = np.arange(16) * np.pi / 8 + np.pi / 8; q = np.where(np.arange(16) % 2 == 0, r, r * .62); d.polygon([(cx + q_ * np.cos(a_), cy + q_ * np.sin(a_)) for q_, a_ in zip(q, a)], **k)


def tex():
    d = np.load(C + "daraa_mesh.npz"); hw, L, (nh, nv, nb) = float(d["half_w"]), float(d["length"]), d["neck"]; mm = 2.2; W, H = int(2 * hw * 1000 * mm), int(2 * L * 1000 * mm); px = lambda u, v: ((u + hw) * 1000 * mm, (v + L) * 1000 * mm); gold = Image.new("L", (W, H), 0); g = ImageDraw.Draw(gold); hem = Image.new("L", (W, H), 0); hd = ImageDraw.Draw(hem); th = np.linspace(0, 1, 260); k_ = 1000 * mm
    def edge(o):
        """the neck's cut edge pushed outward by o metres (closed curve)"""
        s = 1 + o / nh; a = [((nh + o) * (1 - t) ** .9, -t * (nv + o * 2.1)) for t in th]; b = [((nh + o) * np.cos(t * np.pi), (nb + o) * np.sin(t * np.pi)) for t in th]; return np.array([(x, y) for x, y in a] + [(-x, y) for x, y in a[::-1]] + [(x, y) for x, y in b[::-1]])
    def line(P, w, c=255, dr=g): dr.line([px(*q) for q in P], fill=c, width=max(1, int(w * mm)), joint="curve")
    front = lambda o: np.array([(-(nh + o) * (1 - t) ** .9, -t * (nv + o * 2.1)) for t in th] + [((nh + o) * (1 - t) ** .9, -t * (nv + o * 2.1)) for t in th[::-1]]); back = lambda o: np.array([((nh + o) * np.cos(t * np.pi), (nb + o) * np.sin(t * np.pi)) for t in th])
    for f in (front, back):
        for o, w in ((.0035, 4.2), (.0105, 1.3), (.0300, 1.3), (.0345, 2.6)): line(f(o), w)
        P = f(.0200); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        for q in np.arange(.006, s[-1], .0165):
            c = [np.interp(q, s, P[:, i]) for i in (0, 1)]; x, y = px(*c); r = 6.4 * mm; star8(g, x, y, r, fill=255); star8(g, x, y, r * .55, fill=0); g.ellipse([x - 1.2 * mm, y - 1.2 * mm, x + 1.2 * mm, y + 1.2 * mm], fill=255)
        P2 = f(.0420); s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P2, axis=0), axis=1))]
        for q in np.arange(.003, s[-1], .0098): c = np.array([np.interp(q, s, P2[:, i]) for i in (0, 1)]); P3 = f(.0350); c2 = np.array([np.interp(q / s[-1], np.linspace(0, 1, len(P3)), P3[:, i]) for i in (0, 1)]); n = c - c2; n /= np.linalg.norm(n) + 1e-9; tt = np.array([-n[1], n[0]]); g.polygon([px(*(c2 + tt * .0040)), px(*(c2 - tt * .0040)), px(*(c2 + n * .0098))], fill=255)
    def panel(cx, cy, w, h, pocket=True):
        for o, wd in ((0, 2.4), (.0050, 1.0), (.0170, 1.0), (.0205, 1.8)): x0, y0 = px(cx - w / 2 + o, cy - h / 2 + o); x1, y1 = px(cx + w / 2 - o, cy + h / 2 - o); g.rectangle([x0, y0, x1, y1], outline=255, width=int(wd * mm))
        for i, (a, b, n) in enumerate((((cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), int(w / .0118)), ((cx - w / 2, cy + h / 2), (cx + w / 2, cy + h / 2), int(w / .0118)), ((cx - w / 2, cy - h / 2), (cx - w / 2, cy + h / 2), int(h / .0118)), ((cx + w / 2, cy - h / 2), (cx + w / 2, cy + h / 2), int(h / .0118)))):
            for j in range(1, n): t = j / n; q = np.array(a) * (1 - t) + np.array(b) * t; q = q + (np.array([cx, cy]) - q) * np.array([.0110 / (w / 2) if i > 1 else 0, .0110 / (h / 2) if i < 2 else 0]); x, y = px(*q); r = 4.2 * mm; g.polygon([(x, y - r), (x + r * .8, y), (x, y + r), (x - r * .8, y)], fill=255); g.ellipse([x - mm, y - mm, x + mm, y + mm], fill=0)
        x, y = px(cx, cy); R0 = min(w, h) * .29 * k_
        for r, wd in ((1., 3.0), (.84, 1.6), (.40, 2.4)): star8_line(g, x, y, R0 * r, int(wd * mm))
        for k in range(8): a = k * np.pi / 4 + np.pi / 8; c = (x + R0 * .64 * np.cos(a), y + R0 * .64 * np.sin(a)); r = R0 * .13; g.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], outline=255, width=int(1.1 * mm)); a2 = a + np.pi / 8; c = (x + R0 * 1.16 * np.cos(a2), y + R0 * 1.16 * np.sin(a2)); star8(g, *c, R0 * .13, fill=255)
        star8(g, x, y, R0 * .27, fill=255); star8(g, x, y, R0 * .13, fill=0)
    panel(.115, -.330, .170, .190); panel_back = (0., .225)
    x, y = px(*panel_back); R0 = .062 * k_                                                     # the star on his back
    for r, wd in ((1., 3.4), (.86, 1.7), (.45, 2.6)): star8_line(g, x, y, R0 * r, int(wd * mm))
    star8(g, x, y, R0 * .30, fill=255); star8(g, x, y, R0 * .15, fill=0)
    for k in range(8): a = k * np.pi / 4 + np.pi / 8; r = R0 * .12; c = (x + R0 * .67 * np.cos(a), y + R0 * .67 * np.sin(a)); g.ellipse([c[0] - r, c[1] - r, c[0] + r, c[1] + r], outline=255, width=int(1.1 * mm))
    for q in np.arange(-.05, .0501, .0125): X_, Y_ = px(q, panel_back[1] + .080 + .010 * np.cos(q / .05 * np.pi / 2)); r = 3.4 * mm; g.polygon([(X_, Y_ - r), (X_ + r * .8, Y_), (X_, Y_ + r), (X_ - r * .8, Y_)], fill=255)
    for e in (.012,):                                                                          # hems: turned edge and its stitch line
        for a, b in (((-hw, -L + e), (hw, -L + e)), ((-hw, L - e), (hw, L - e)), ((-hw + e, -L), (-hw + e, L)), ((hw - e, -L), (hw - e, L))): hd.line([px(*a), px(*b)], fill=255, width=int(1.6 * mm))
    n = int(.052 * k_); tile = Image.new("L", (n * 4, n * 4), 0); t = ImageDraw.Draw(tile)                                                    # bazin damask: stars and lozenges in the weave
    for i in range(-1, 3):
        for j in range(-1, 3): cx, cy = (i + .5 * (j % 2)) * n * 2 + n, j * n * 2 + n; star8(t, cx, cy, n * .86, fill=255); star8(t, cx, cy, n * .62, fill=0); star8(t, cx, cy, n * .34, fill=255); cx += n; r = n * .30; t.polygon([(cx, cy - r * 1.6), (cx + r, cy), (cx, cy + r * 1.6), (cx - r, cy)], fill=255)
    tile = np.asarray(tile.resize((n * 2, n * 2), Image.LANCZOS)); jac = np.tile(tile, (H // tile.shape[0] + 1, W // tile.shape[1] + 1))[:H, :W]
    ga = np.asarray(gold.filter(ImageFilter.GaussianBlur(.8))); Image.fromarray(np.stack([ga, np.asarray(hem.filter(ImageFilter.GaussianBlur(1.2))), jac], -1)).transpose(Image.FLIP_TOP_BOTTOM).save(C + "daraa_tex.png"); print("cloth texture", W, H)


def star8_line(g, x, y, r, w):
    for o in (0, np.pi / 4): a = np.arange(5) * np.pi / 2 + o; g.line([(x + r * np.cos(q), y + r * np.sin(q)) for q in a], fill=255, width=w, joint="curve")


if __name__ == "__main__":
    for k in (sys.argv[1:] or ["geo", "cloth", "terr", "tex"]): globals()[k]()

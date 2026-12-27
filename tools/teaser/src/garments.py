"""Pattern pieces of the clothes and their first placement round the standing boy.
daraa: one wide sheet folded at the shoulders, V neck, sides open to the shins."""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import rig as R
C = R.C


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def daraa(V, F_part, half_w=.455, length=.985, h=.0125, seam=.24):
    """V: body in the first frame (n,3). returns dict(P0 first placement, rest flat pattern, F quads, uv, tags)"""
    yc = float(np.median(V[(V[:, 2] > .85) & (abs(V[:, 0] - V[:, 0].mean()) < .12), 1])); xc = .03; X = V - [xc, yc, 0]
    # top line of the shoulders and arms at every x
    xs = np.linspace(-half_w - .03, half_w + .03, 121); top = np.zeros_like(xs)
    for i, x in enumerate(xs): k = abs(X[:, 0] - x) < .012; q = X[k & (X[:, 2] < 1.075)]; top[i] = q[:, 2].max() if len(q) else np.nan
    ok = np.isfinite(top); top = np.interp(xs, xs[ok], top[ok]); neck = abs(xs) < .062; top[neck] = np.interp(xs[neck], xs[~neck], top[~neck]); k = np.exp(-.5 * (np.arange(-6, 7) / 2.4) ** 2); top = np.convolve(np.pad(top, 6, "edge"), k / k.sum(), "valid") + .016
    s = np.concatenate([[0], np.cumsum(np.hypot(np.diff(xs), np.diff(top)))]); s -= np.interp(0, xs, s)                       # arc length along the shoulder line
    nu = int(round(half_w / h)); us = np.arange(-nu, nu + 1) * h; nv = int(round(length / h)); vs = np.arange(-nv, nv + 1) * h; x_of = np.interp(us, s, xs); z_of = np.interp(x_of, xs, top); U, VV = np.meshgrid(us, vs, indexing="ij"); Xg = np.broadcast_to(x_of[:, None], U.shape); Zs = np.broadcast_to(z_of[:, None], U.shape)
    av = abs(VV)
    # how deep the body is in front and behind at every x, near the shoulder line
    def depth(sg):
        e = np.full(len(xs), .045)
        for i, x in enumerate(xs):
            k = (abs(X[:, 0] - x) < .016) & (X[:, 2] < top[i] + .02) & (X[:, 2] > top[i] - (.30 if abs(x) < .17 else .11))
            if k.any(): e[i] = max(e[i], (sg * X[k, 1]).max() + .014)
        e = np.array([e[max(0, i - 4):i + 5].max() for i in range(len(e))]); return np.convolve(np.pad(e, 6, "edge"), k_ / k_.sum(), "valid")
    k_ = np.exp(-.5 * (np.arange(-6, 7) / 2.0) ** 2); df, dk = np.interp(x_of, xs, depth(-1)), np.interp(x_of, xs, depth(1)); d = np.where(VV < 0, df[:, None], dk[:, None])
    low = ss(.30, .62, av); edge = np.clip(1 - (abs(U) / half_w) ** 2.2, 0, 1); d = d * (1 - low) + (.180 * edge) * low
    r = np.clip(av / np.maximum(d, 1e-3) / 1.35, 0, 1); y = np.sign(VV) * d * np.sin(r * np.pi / 2); drop = np.maximum(av - d * 1.15, 0) + d * .15 * (1 - np.cos(r * np.pi / 2)); P = np.stack([Xg + xc, y + yc, Zs - drop], -1)          # v < 0 is the front (-y)
    # neck opening: a V in front, a shallow curve behind
    hw, dv, db = .078, .175, .035
    inside = np.where(VV < 0, (abs(U) < hw * (1 - av / dv) ** .85 * 1.0) if False else (abs(U) < hw * np.clip(1 - av / dv, 0, 1) ** .9), (U / hw) ** 2 + (av / db) ** 2 < 1)
    ids = np.arange(U.size).reshape(U.shape); q = np.stack([ids[:-1, :-1], ids[1:, :-1], ids[1:, 1:], ids[:-1, 1:]], -1).reshape(-1, 4); uc, vc = U.ravel()[q].mean(1), VV.ravel()[q].mean(1); ic = np.where(vc < 0, abs(uc) < hw * np.clip(1 + vc / dv, 0, 1) ** .9, (uc / hw) ** 2 + (vc / db) ** 2 < 1); q = q[~ic]
    P = P.reshape(-1, 3); rest = np.stack([U.ravel(), VV.ravel(), np.zeros(U.size)], 1)
    # snap the cut edge onto the neck curve
    cnt = np.zeros(U.size, int); np.add.at(cnt, q.ravel(), 1); e = {}
    for f in q:
        for a, b in zip(f, np.roll(f, -1)): e[(min(a, b), max(a, b))] = e.get((min(a, b), max(a, b)), 0) + 1
    bd = np.unique([i for k, n in e.items() if n == 1 for i in k]); th = np.linspace(0, 1, 400); curve = np.concatenate([np.stack([sx * hw * (1 - th) ** .9, -th * dv], 1) for sx in (1, -1)] + [np.stack([hw * np.cos(th * np.pi), db * np.sin(th * np.pi)], 1)]); neckb = [i for i in bd if abs(rest[i, 0]) < hw + h * 1.5 and -dv - h * 1.5 < rest[i, 1] < db + h * 1.5]
    PG = P.reshape(U.shape + (3,))
    from scipy.interpolate import RegularGridInterpolator as RGI
    at = RGI((us, vs), PG)
    for i in neckb: c = curve[np.argmin(np.linalg.norm(curve - rest[i, :2], axis=1))]; rest[i, :2] = c; P[i] = at(np.clip(c, [us[0], vs[0]], [us[-1], vs[-1]]))[0]
    # side seams: over the last `seam` metres the front edge is sewn to the back edge
    used = np.unique(q); m = np.full(U.size, -1); m[used] = np.arange(len(used)); sew = [(m[ids[iu, iv]], m[ids[iu, len(vs) - 1 - iv]]) for iu in (0, len(us) - 1) for iv in range(len(vs)) if vs[iv] < 0 and -vs[iv] > length - seam]
    return dict(P0=P[used], rest=rest[used], F=m[q], u=rest[used, :2], n=len(used), sew=np.array(sew), half_w=half_w, length=length, neck=np.array([hw, dv, db]))


def scarf(V, b, vid, h=.0100, width=.26, tail=.78, turns=1.62):
    """the hawli: one long strip wound loosely round the neck, its end left to hang behind his left shoulder"""
    X = V; n = [str(q) for q in b["bones"]]; W = b["W"][vid]; k = W[:, [i for i, q in enumerate(n) if q.startswith("neck")]].sum(1) > .5; c = X[k].mean(0); a = X[k][:, 2]
    r0, r1 = .098, .128; na = int(turns * 2 * np.pi * (r0 + r1) / 2 / h); ang = np.linspace(0, turns * 2 * np.pi, na + 1); r = r0 + (r1 - r0) * ang / ang[-1]; th = np.radians(104) + ang[-1] - ang                    # wound front -> right -> nape, its end leaves over the back of the left shoulder
    # th measured from +x (his left) toward +y (his back)
    path = np.stack([c[0] + r * np.cos(th), c[1] + .012 + r * 1.05 * np.sin(th)], 1); s = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))]); L = s[-1]; ns = int(L / h); ss_ = np.arange(ns + 1) * h; P2 = np.stack([np.interp(ss_, s, path[:, i]) for i in (0, 1)], 1)
    nt = int(tail / h); nw = int(width / h); z0 = c[2] + .000; rows = []; rest = []; wv = np.arange(nw + 1) * h
    out = P2[-1] - [c[0], c[1]]; out /= np.linalg.norm(out); tan = P2[-1] - P2[-2]; tan /= np.linalg.norm(tan)
    for i in range(ns + 1 + nt):
        if i <= ns: base = P2[i]; q = np.stack([np.full(nw + 1, base[0]), np.full(nw + 1, base[1]), z0 + wv], 1); q[:, :2] += (base - c[:2]) / np.linalg.norm(base - c[:2]) * (.030 * (1 - wv / width))[:, None]
        else: d = (i - ns) * h; base = P2[ns] + tan * d; q = np.stack([np.full(nw + 1, base[0]), np.full(nw + 1, base[1]), z0 + wv], 1); q[:, :2] += out * (.030 * (1 - wv / width))[:, None]
        rows.append(q); rest.append(np.stack([np.full(nw + 1, i * h), wv], 1))
    m = len(rows); P = np.array(rows).reshape(-1, 3); R_ = np.array(rest).reshape(-1, 2); ids = np.arange(m * (nw + 1)).reshape(m, nw + 1); q = np.stack([ids[:-1, :-1], ids[1:, :-1], ids[1:, 1:], ids[:-1, 1:]], -1).reshape(-1, 4)
    wd_ = nw + 1; q4 = [int(round(nw * k / 4)) for k in range(5)]; gath = lambda i: float(np.interp((i - ns) / nt, (-.1, .25, .7, .92, 1.), (.40, .46, .60, .56, .66))); ties = [(i * wd_ + a, i * wd_ + b, (b - a) * h * gath(i) * (1. if b - a == nw else 1.12)) for i in range(ns - 6, ns + 1 + nt, 3) for a, b in ((0, nw), *zip(q4[:-1], q4[1:]))]      # worn gauze hangs in long folds, it never flies flat: its edges are held closer than the cloth is wide
    return dict(name="hawli", ties=ties, P0=P, rest=R_, F=q, h=h, rho=.062, bend=0.9e-5, k_stretch=450., k_shear=6., spans=(5, 15), meta=dict(wrap=L, tail=tail, width=width))


def outfit(V, b, vid):
    d = daraa(V, None, h=.0100); d.update(name="daraa", rest=d["rest"][:, :2], h=.0100, rho=.15, bend=2.6e-5, k_stretch=700., k_shear=14., spans=(5, 15), meta=dict(half_w=d["half_w"], length=d["length"], neck=d["neck"])); return [d, scarf(V, b, vid)]


def stitches(x, pieces, piece, rest, n=90, seed=5):
    """hidden pins that keep the wound scarf from working loose: one turn to the turn it lies on, and three to the robe's neck"""
    from scipy.spatial import cKDTree
    k = [i for i, p in enumerate(pieces) if p["name"] == "hawli"]
    if not k: return [], []
    L = pieces[k[0]]["meta"]["wrap"]; me = np.where(piece == k[0])[0]; r = rest[me]; wrap = r[:, 0] < L * 1.0; ids = me[wrap]; rs = r[wrap]; tr = cKDTree(x[ids]); rng = np.random.default_rng(seed); I, D = [], []
    pr = tr.query_pairs(.019, output_type="ndarray"); pr = pr[abs(rs[pr[:, 0], 0] - rs[pr[:, 1], 0]) > .30]
    if len(pr): pr = pr[rng.permutation(len(pr))]
    taken = []
    for a, b in pr:                                                                         # spread them out
        c = (x[ids[a]] + x[ids[b]]) / 2
        if any(np.linalg.norm(c - q) < .022 for q in taken): continue
        taken.append(c); I.append((ids[a], ids[b])); D.append(max(np.linalg.norm(x[ids[a]] - x[ids[b]]), .0092))
        if len(I) >= n: break
    d0 = np.where(piece == 0)[0]; ne = d0[(abs(rest[d0, 0]) < .13) & (rest[d0, 1] > .0) & (rest[d0, 1] < .07)]; t2 = cKDTree(x[ne]); m = 0
    for a in rng.permutation(len(ids)):
        d, j = t2.query(x[ids[a]])
        if d < .016 and all(np.linalg.norm(x[ids[a]] - q) > .035 for q in taken): taken.append(x[ids[a]]); I.append((ids[a], ne[j])); D.append(max(d, .0095)); m += 1
        if m >= 5: break
    return I, D


def stats(g):
    P, r, F = g["P0"], g["rest"], g["F"]; E = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 3]], F[:, [3, 0]]]), 1), axis=0); a, b = np.linalg.norm(P[E[:, 0]] - P[E[:, 1]], axis=1), np.linalg.norm(r[E[:, 0]] - r[E[:, 1]], axis=1); ok = b > 1e-6; k = (a / np.maximum(b, 1e-9))[ok]; print("verts", len(P), "quads", len(F), "| start/rest edge ratio: median %.3f  5%% %.3f  95%% %.3f max %.2f" % (np.median(k), *np.percentile(k, [5, 95]), k.max()))

"""Numpy side of the boy's head: expressions, surface binding, hair, lashes,
brows, fuzz, glitter and constellations. Everything in head space, cm
(x to his left, y up, z forward), origin of the ICT model."""
import numpy as np
from scipy.spatial import cKDTree


def ss(a, b, x):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def unit(v, ax=-1):
    return v / np.maximum(np.linalg.norm(v, axis=ax, keepdims=True), 1e-12)


def catmull(pts, t):
    """pts (m,3), t in [0, m-1] -> points"""
    m = len(pts); i = np.clip(np.floor(t).astype(int), 0, m - 2); f = (t - i)[:, None]
    g = lambda k: pts[np.clip(k, 0, m - 1)]
    p0, p1, p2, p3 = g(i - 1), g(i), g(i + 1), g(i + 2)
    return .5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)


def catmull_clark(F, nv, uv=None):
    """one step on a quad/tri mesh (-1 = no 4th corner). Returns sparse S with
    V2 = S @ V, quads F2, uv2 (per corner), parent face. Old vertices keep
    their index."""
    from scipy.sparse import coo_matrix, csr_matrix, vstack
    m = len(F); c = np.where(F[:, 3] >= 0, 4, 3); cor = np.concatenate([np.stack([np.full(k, i), np.arange(k)], 1) for i, k in ((i, c[i]) for i in range(m))]) if m < 1 else None
    fi = np.repeat(np.arange(m), c); st = np.concatenate([[0], np.cumsum(c)[:-1]]); ci = np.arange(len(fi)) - st[fi]; a = F[fi, ci]; nx = (ci + 1) % c[fi]; pv = (ci - 1) % c[fi]; b = F[fi, nx]
    E = np.stack([np.minimum(a, b), np.maximum(a, b)], 1); ue, ei = np.unique(E, axis=0, return_inverse=True); ei = ei.ravel(); ne = len(ue); cnt = np.bincount(ei, minlength=ne)
    SF = coo_matrix((1. / c[fi], (fi, a)), (m, nv)).tocsr(); mid = coo_matrix((np.full(2 * ne, .5), (np.repeat(np.arange(ne), 2), ue.ravel())), (ne, nv)).tocsr()
    EF = coo_matrix((np.ones(len(fi)), (ei, fi)), (ne, m)).tocsr() @ SF; inn = cnt == 2
    from scipy.sparse import diags
    SE = diags(np.where(inn, .5, 1.)) @ mid + diags(np.where(inn, .25, 0.)) @ EF
    val = np.bincount(a, minlength=nv).astype(float); bnd = np.zeros(nv, bool); bnd[ue[~inn].ravel()] = True; iv = np.where(val > 0, 1 / np.maximum(val, 1), 0)
    Q = diags(iv) @ (coo_matrix((np.ones(len(fi)), (a, fi)), (nv, m)).tocsr() @ SF); eval_ = np.bincount(ue.ravel(), minlength=nv).astype(float); R = diags(1 / np.maximum(eval_, 1)) @ (coo_matrix((np.ones(2 * ne), (ue.ravel(), np.repeat(np.arange(ne), 2))), (nv, ne)).tocsr() @ mid)
    I = diags(np.ones(nv)); inside = (val > 0) & ~bnd; SV = diags(np.where(inside, iv, 0)) @ Q + diags(np.where(inside, 2 * iv, 0)) @ R + diags(np.where(inside, (val - 3) * iv, np.where(bnd, .75, 1.))) @ I
    be = ue[~inn]; SV = SV + coo_matrix((np.full(2 * len(be), .125), (np.concatenate([be[:, 0], be[:, 1]]), np.concatenate([be[:, 1], be[:, 0]]))), (nv, nv))
    S = vstack([SV.tocsr(), SE.tocsr(), SF]).tocsr(); prev = st[fi] + pv; F2 = np.stack([a, nv + ei, nv + ne + fi, nv + ei[prev]], 1); uv2 = None
    if uv is not None:
        ua = uv[fi, ci]; ub = uv[fi, nx]; up = uv[fi, pv]; um = np.stack([np.bincount(fi, ua[:, k], m) / c for k in (0, 1)], 1)[fi]; uv2 = np.stack([ua, (ua + ub) / 2, um, (ua + up) / 2], 1)
    return S, F2, uv2, fi


class Kid:
    def __init__(self, path, levels=2):
        import heapq
        d = np.load(path)
        self.N = d["N"]; self.EX = d["EX"].astype(np.float64); self.names = [str(n) for n in d["names"]]
        self.F, self.FT, self.VT, self.mat = d["F"], d["FT"], d["VT"], d["mat"]; self.mats = [str(m) for m in d["mats"]]
        self.lmi = d["lm"]; self.lm = self.N[self.lmi]; self.eyeL, self.eyeR = d["eyeL"], d["eyeR"]
        bh = self.mat == self.mats.index("M_BackHead"); sel = ((self.mat == self.mats.index("M_Face")) | bh) & (self.F.max(1) < 11248)      # outer skin only
        F, uv, mi = self.F[sel], self.VT[np.maximum(self.FT[sel], 0)], bh[sel].astype(int); uv = uv - np.where(mi, 1., 0.)[:, None, None] * [1, 0]
        # lid margins (upper, lower) as edge paths through the landmarks
        adj = {}
        for f in F[self.N[F[:, 0], 2] > 5]:
            f = [int(i) for i in f if i >= 0]
            for a, b in zip(f, f[1:] + f[:1]): adj.setdefault(a, set()).add(b); adj.setdefault(b, set()).add(a)
        def path(a, b):
            D, P, h = {a: 0}, {}, [(0, a)]
            while h:
                q, u = heapq.heappop(h)
                if u == b: break
                for v in adj[u]:
                    n = q + np.linalg.norm(self.N[u] - self.N[v])
                    if n < D.get(v, 1e9): D[v] = n; P[v] = u; heapq.heappush(h, (n, v))
            r = [b]
            while r[-1] != a: r.append(P[r[-1]])
            return r[::-1]
        L = [int(i) for i in self.lmi]; self.loop = {}
        for e, up, lo in (("L", (42, 43, 44, 45), (42, 47, 46, 45)), ("R", (39, 38, 37, 36), (39, 40, 41, 36))):          # inner corner -> outer corner
            for nm, ids in (("up", up), ("lo", lo)):
                q = []
                for a, b in zip(ids, ids[1:]): q += path(L[a], L[b])[:-1]
                self.loop[e + nm] = np.array(q + [L[ids[-1]]])
        S = None; nv = len(self.N)
        for _ in range(levels):
            Si, F, uv, par = catmull_clark(F, nv, uv); S = Si if S is None else Si @ S; nv = Si.shape[0]; mi = mi[par]
        used = np.unique(F); rm = np.full(nv, -1); rm[used] = np.arange(len(used)); self.S = S[used]; self.Ff = rm[F]; self.uvf = uv; self.mif = mi; self.fine_of = rm          # coarse vertex -> fine index
        self._lids(); self.T = np.concatenate([self.Ff[:, :3], self.Ff[:, [0, 2, 3]]])
        self.R0 = self.fine(self.N); N = self.R0; a, b, c = (N[self.T[:, k]] for k in range(3)); n = np.cross(b - a, c - a)
        self.area = .5 * np.linalg.norm(n, axis=1); self.tn = unit(n); self.cen = (a + b + c) / 3; self.vn = self.normals(N)
        rng = np.random.default_rng(1); t = rng.choice(len(self.T), 60000, p=self.area / self.area.sum())
        r1 = np.sqrt(rng.random(60000)); r2 = rng.random(60000); w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1)
        self.sp = np.einsum("nk,nkj->nj", w, N[self.T[t]]); self.sn = unit(np.einsum("nk,nkj->nj", w, self.vn[self.T[t]]))
        self.tree = cKDTree(self.sp)

    def _lids(self):
        """rest-pose lid coordinates on the fine mesh: distance from the margin
        and place along it; the crease and fold are sculpted in these"""
        Q = self.S @ self.N; self.lid = []; self.margin = np.zeros(len(Q)); self.under = np.zeros(len(Q))
        for e, c, sg in (("L", self.eyeL, 1.), ("R", self.eyeR, -1.)):
            near = np.where(np.linalg.norm(Q - c[:3], axis=1) < 2.7)[0]; P = Q[near]; r = np.linalg.norm(P - c[:3], axis=1); pu = catmull(self.N[self.loop[e + "up"]], np.linspace(0, len(self.loop[e + "up"]) - 1, 400)); pl = catmull(self.N[self.loop[e + "lo"]], np.linspace(0, len(self.loop[e + "lo"]) - 1, 400))
            du, iu = cKDTree(pu).query(P); dl, il = cKDTree(pl).query(P); u = iu / 399.; ul = il / 399.
            ax = (P[:, 0] - pu[0, 0]) / (pu[-1, 0] - pu[0, 0]); base = pu[0, 1] + (pu[-1, 1] - pu[0, 1]) * np.clip(ax, -.4, 1.5); above = P[:, 1] - base            # 0 at the inner corner, 1 at the outer
            skin = ss(.03, .10, r - c[3])                                      # front of the lid, not its edge
            q0 = np.interp(u, [0, .12, .35, .6, .85, 1], [.17, .24, .315, .33, .30, .26]); amp = np.interp(ax, [-.12, .02, .16, .4, .8, 1.0, 1.16, 1.30], [0, .35, .8, 1, 1, .85, .45, 0]) * ss(-.02, .14, above) * skin
            m = np.maximum(ss(.155, .085, du) , ss(.150, .080, dl)) * ss(.135, .075, r - c[3]); self.margin[near] = np.maximum(self.margin[near], m)
            tr = np.exp(-(((dl - .55) / .30) ** 2)) * (above < 0)
            self.seal = getattr(self, "seal", {}); self.seal[e] = (near, np.exp(-(du / .42) ** 2) * ss(-.10, .10, above + .06), u)
            self.lid.append((e, near, du - q0, amp, dl, ul, tr, c, skin * (above < .02))); self.under[near] = np.maximum(self.under[near], np.exp(-((dl - .50) / .35) ** 2) * (above < 0))

    def opening(self, V, e):
        return np.linalg.norm(V[self.loop[e + "up"]].mean(0) - V[self.loop[e + "lo"]].mean(0))

    def fine(self, V):
        """coarse skin -> fine skin with the lids' crease, fold and soft lower lid"""
        P = self.S @ V
        for e, near, s, amp, dl, ul, tr, c, low in self.lid:
            op = ss(.05, .62, self.opening(V, e)); d = P[near] - c[:3]; n = unit(d); k = amp * (.22 + .78 * op); down = np.array([0, -1., 0]); down = down - n * (n @ down)[:, None]
            o = -.060 * np.exp(-(s / .038) ** 2) + (.042 * np.exp(-((s - .125) / .095) ** 2)) + .012 * np.exp(-((s + .16) / .08) ** 2); hang = op * (.055 * np.exp(-((s - .085) / .085) ** 2) * (s > -.05))
            P[near] += n * (o * k)[:, None] + down * (hang * amp)[:, None]
            g = low * np.interp(ul, [0, .06, .25, .5, .8, .96, 1], [0, .15, .8, 1, .7, .08, 0]); P[near] += n * (g * (-.016 * np.exp(-((dl - .40) / .045) ** 2) + .012 * np.exp(-((dl - .24) / .09) ** 2)))[:, None]
        return P

    def close(self, V, P, e, f):
        """full blink: bring the upper margin down on to the lower one"""
        if f <= 0: return
        near, m, u = self.seal[e]; q = np.linspace(0, 1, 60); a = catmull(P[self.fine_of[self.loop[e + "up"]]], q * (len(self.loop[e + "up"]) - 1)); b = catmull(P[self.fine_of[self.loop[e + "lo"]]], q * (len(self.loop[e + "lo"]) - 1)); g = b - a; g[:, 1] += .015
        P[near] += np.stack([np.interp(u, q, g[:, j]) for j in range(3)], 1) * (m * f)[:, None]

    def verts(self, w):
        V = self.N.copy()
        for k, x in w.items():
            if x == 0: continue
            for n in ([k] if k in self.names else [k + "_L", k + "_R"]):
                V += x * self.EX[self.names.index(n)]
        return V

    def sdist(self, p):
        d, i = self.tree.query(p, workers=-1); n = self.sn[i]; return np.einsum("ij,ij->i", p - self.sp[i], n), n

    def sample(self, n, mask, rng):
        """n random surface points where mask(points, normals) (0..1) accepts"""
        out_t, out_w = [], []; got = 0
        pr = self.area / self.area.sum()
        while got < n:
            m = max(4 * n, 4000); t = rng.choice(len(self.T), m, p=pr); r1 = np.sqrt(rng.random(m)); r2 = rng.random(m)
            w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], 1); p = np.einsum("nk,nkj->nj", w, self.R0[self.T[t]]); nn = unit(np.einsum("nk,nkj->nj", w, self.vn[self.T[t]]))
            k = rng.random(m) < mask(p, nn); out_t.append(t[k]); out_w.append(w[k]); got += k.sum()
        return np.concatenate(out_t)[:n], np.concatenate(out_w)[:n]

    def frame(self, V, t, w, vn=None):
        """points and frames (tangent, bitangent, normal) at bound points; V is a FINE mesh"""
        tri = V[self.T[t]]; p = np.einsum("nk,nkj->nj", w, tri)
        if vn is None: vn = self.normals(V)
        n = unit(np.einsum("nk,nkj->nj", w, vn[self.T[t]]))
        up = np.array([0., 1., 0.]); up = np.where(np.abs(n @ up)[:, None] > .93, np.array([0., 0., 1.]), up)
        tx = unit(np.cross(np.broadcast_to(up, n.shape), n)); ty = np.cross(n, tx)
        return p, tx, ty, n

    def normals(self, V):
        f = self.Ff; n = np.cross(V[f[:, 2]] - V[f[:, 0]], V[f[:, 3]] - V[f[:, 1]]); vn = np.stack([np.bincount(f.ravel(), np.repeat(n[:, j], 4), len(V)) for j in range(3)], 1); return unit(vn)


# ------------------------------------------------------------------ lashes
class Lashes:
    """grown along the front edge of each lid. Roots are bound to the skin; every
    hair is a curve in the lid's own frame (along the edge, out from the eyeball,
    across), so a blink carries them. Upper ones leave the lid forward and a
    little down, then sweep up; they fan from the nose outward and lean on their
    neighbours in twos and threes, the way real ones do."""
    def __init__(s, kid, rng, n_up=190, n_lo=50, pts=13):
        s.kid, s.items = kid, []; V = kid.R0
        for e, c in (("L", kid.eyeL), ("R", kid.eyeR)):
            for band, n in (("up", n_up), ("lo", n_lo)):
                up = band == "up"; M = s.edge(V, e, band); q = np.linspace(.15 if up else .22, .985 if up else .95, n); q = np.clip(q + rng.normal(0, .35 / n, n), .10, .99); i = q * (len(M) - 1); m = np.stack([np.interp(i, np.arange(len(M)), M[:, j]) for j in range(3)], 1); d = m - c[:3]; r = np.linalg.norm(d, axis=1); nn = d / r[:, None]
                row = rng.random(n); tgt = m + nn * (.145 - (r - c[3]))[:, None] + np.array([0, 1. if up else -1., 0]) * (.004 + .020 * row)[:, None]                                          # two loose rows on the front corner of the lid
                near = np.where(np.linalg.norm(V - c[:3], axis=1) < c[3] + .45)[0]; dd = cKDTree(M).query(V[near])[0]; rr = np.linalg.norm(V[near] - c[:3], axis=1) - c[3]; ok = near[(dd < .22) & (rr > .10)]; di, ix = cKDTree(V[ok]).query(tgt, k=3); w = 1 / (di + .004); w /= w.sum(1, keepdims=True)
                if up: L = np.interp(q, [.12, .3, .55, .78, .93, 1.], [.40, .60, .80, .88, .78, .62]) * rng.uniform(.82, 1.08, n); t0 = np.radians(rng.normal(-20, 4, n)); t1 = np.radians(rng.normal(46, 7, n)); f0 = np.radians(np.interp(q, [.1, .5, 1.], [-14, 4, 24]) + rng.normal(0, 4, n)); f1 = np.radians(np.interp(q, [.1, .35, .65, 1.], [-34, -6, 20, 50]) + rng.normal(0, 7, n))
                else: L = np.interp(q, [.2, .5, .8, 1.], [.17, .28, .38, .30]) * rng.uniform(.55, 1.15, n); t0 = np.radians(rng.normal(8, 6, n)); t1 = np.radians(rng.normal(30, 9, n)); f0 = np.radians(np.interp(q, [.2, 1.], [-12, 22]) + rng.normal(0, 7, n)); f1 = np.radians(np.interp(q, [.2, .5, 1.], [-20, 8, 44]) + rng.normal(0, 9, n))
                k = 2.7 if up else 2.3; cl = (np.round(np.arange(n) / k + rng.normal(0, .12, n)) * k).clip(0, n - 1); lean = np.interp(cl, np.arange(n), q) - q; arc = np.linalg.norm(np.diff(M, axis=0), axis=1).sum(); s.items.append(dict(e=e, band=band, q=q, i=ok[ix], w=w, L=L, t0=t0, t1=t1, f0=f0, f1=f1, lean=lean * arc * (.62 if up else .5), c=np.asarray(c[:3]), pts=pts, sgn=1. if up else -1.))

    def edge(s, V, e, band, n=300):
        """the lid's edge from the inner to the outer corner, evenly spaced"""
        k = s.kid; M = V[k.fine_of[k.loop[e + band]]]; M = catmull(M, np.linspace(0, len(M) - 1, 600)); l = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(M, axis=0), axis=1))]); return np.stack([np.interp(np.linspace(0, l[-1], n), l, M[:, j]) for j in range(3)], 1)

    def roots(s, V): return [(np.einsum("nk,nkj->nj", o["w"], V[o["i"]]), o["band"]) for o in s.items]

    def eval(s, Vc, V):
        out = []
        for o in s.items:
            M = s.edge(V, o["e"], o["band"]); T = unit(np.gradient(np.stack([np.convolve(np.pad(M[:, j], 8, mode="edge"), np.ones(17) / 17, "valid") for j in range(3)], 1), axis=0)); i = o["q"] * (len(M) - 1); at = lambda A: np.stack([np.interp(i, np.arange(len(M)), A[:, j]) for j in range(3)], 1)
            m, a = at(M), unit(at(T)); n = unit(m - o["c"]); a = unit(a - n * np.einsum("ij,ij->i", a, n)[:, None]); u = np.cross(a, n); u = u * np.where(u[:, 1] * o["sgn"] < 0, -1., 1.)[:, None]; P = [np.einsum("nk,nkj->nj", o["w"], V[o["i"]])]; h = 1. / (o["pts"] - 1)
            for j in range(o["pts"] - 1):
                x = (j + .5) * h; th = o["t0"] + (o["t1"] - o["t0"]) * x ** .85; f = o["f0"] + (o["f1"] - o["f0"]) * x; D = (np.cos(th) * np.cos(f))[:, None] * n + (np.cos(th) * np.sin(f))[:, None] * a + np.sin(th)[:, None] * u; P.append(P[-1] + D * (o["L"] * h)[:, None] + a * (o["lean"] * ((x + h / 2) ** 1.5 - max(x - h / 2, 0) ** 1.5))[:, None])
            out.append((np.stack(P, 1), o["band"]))
        return out


# -------------------------------------------- short hairs bound to the skin
class Bound:
    def __init__(s, kid, t, w, dirs, bend, length, pts, radius, sink=.03):
        """dirs: rest-space growth directions (unit), bend: rest-space pull added toward the tip"""
        s.kid, s.t, s.w = kid, t, w; p, tx, ty, n = kid.frame(kid.R0, t, w, kid.vn)
        u = np.linspace(0, 1, pts)[None, :, None]; d = unit(dirs)[:, None] + bend[:, None] * u; d = unit(d)
        seg = (length / (pts - 1))[:, None, None] * d; off = np.cumsum(seg, 1) - seg; off = off - n[:, None] * sink
        s.loc = np.stack([np.einsum("npj,nj->np", off, b) for b in (tx, ty, n)], -1); s.rad = radius; s.pts = pts

    def eval(s, V, vn=None):
        p, tx, ty, n = s.kid.frame(V, s.t, s.w, vn)
        return p[:, None] + s.loc[..., :1] * tx[:, None] + s.loc[..., 1:2] * ty[:, None] + s.loc[..., 2:] * n[:, None]


def brows(kid, rng, n=1250):
    """thick, straight and low: the arch is nearly flat and the head of the brow sits close to the eye"""
    out = []; hu = [0, .08, .28, .62, .86, 1]; hv = [.30, .50, .54, .47, .33, .12]
    for side, e in ((-1, kid.eyeR), (1, kid.eyeL)):
        ex, ey = e[0], e[1]; X = np.array([-1.80, -1.10, -.20, .75, 1.58, 2.20]); Y = np.array([1.60, 1.74, 1.87, 1.96, 1.86, 1.55]); xy = np.stack([ex + side * X, ey + Y], 1); skin = kid.R0[kid.R0[:, 2] > 2]; j = cKDTree(skin[:, :2]).query(xy, k=4)[1]; c = np.concatenate([xy, skin[j][:, :, 2].mean(1)[:, None]], 1)
        cd = catmull(c, np.linspace(0, len(c) - 1, 240)); tr = cKDTree(cd[:, :2]); last = len(cd) - 1
        def prof(p): d, i = tr.query(p[:, :2]); u = i / last; return d, i, u, (p[:, 1] - cd[i, 1]) / np.interp(u, hu, hv)
        def mask(p, nn): d, i, u, v = prof(p); return ss(1.05, .50, np.abs(v)) * (p[:, 2] > 3) * (np.sign(p[:, 0]) == side) * (i > 0) * (i < last) * (d < .8) * np.interp(u, [0, .06, .16, .4, 1], [.12, .45, .85, 1, .95])
        t, w = kid.sample(n, mask, rng); p, tx, ty, nn = kid.frame(kid.R0, t, w, kid.vn); d, i, u, v = prof(p); v = np.clip(v, -1, 1); tan = unit(np.gradient(cd, axis=0))[i]
        up = np.array([0, 1., 0]); rise = np.interp(u, [0, .1, .28, .6, 1], [1.7, 1.0, .46, .10, -.18]) - .40 * v * (u > .15)
        dirs = unit(tan + up * rise[:, None] + rng.normal(0, .19, (n, 3))); dirs = unit(dirs - nn * np.einsum("ij,ij->i", dirs, nn)[:, None] + nn * rng.uniform(.14, .34, n)[:, None]); bend = tan * .60 - up * .20 - nn * .36
        L = np.interp(u, [0, .15, .5, .8, 1], [.52, .74, .76, .64, .44]) * rng.uniform(.55, 1.15, n); out.append(Bound(kid, t, w, dirs, bend, L, 7, .0033))
    return out


def fuzz(kid, rng, n=26000):
    lm = kid.lm
    def mask(p, nn):
        m = ss(3.0, 5.0, p[:, 2]) + .8 * ss(1, 3, p[:, 2]); m = np.clip(m, 0, 1) * ss(-9.5, -7.5, p[:, 1]) * ss(9.4, 8.6, p[:, 1])
        lip = ((p[:, 0] / 2.35) ** 2 + ((p[:, 1] - lm[62][1]) / .85) ** 2) < 1
        for e in (kid.eyeL, kid.eyeR): m = m * (((p[:, 0] - e[0]) / 1.55) ** 2 + ((p[:, 1] - e[1]) / .8) ** 2 > 1)
        return m * ~lip
    t, w = kid.sample(n, mask, rng); p, tx, ty, nn = kid.frame(kid.R0, t, w, kid.vn)
    side = np.sign(p[:, 0])[:, None] * np.array([1., 0, 0]); down = np.array([0, -1., 0])
    flow = np.where((p[:, 1] > 5.2)[:, None], side * .8 + np.array([0, .5, 0]), side * .75 + down * .85)
    d = flow - nn * np.einsum("ij,ij->i", flow, nn)[:, None]; d = unit(d) + nn * rng.uniform(.45, 1.0, n)[:, None] + rng.normal(0, .12, (n, 3))
    jaw = ss(4.0, 6.4, np.abs(p[:, 0])); L = rng.uniform(.09, .17, n) * (1 + .7 * jaw)
    return Bound(kid, t, w, d, -nn * .5 + unit(flow) * .3, L, 4, .00075)


# --------------------------------------------------------------- head hair
def hairline(p):
    """>0 inside the scalp (cm above the hairline)"""
    ax = np.abs(p[:, 0]); f = np.interp(ax, [0, 2.2, 4.2, 5.4, 6.3, 7.4], [9.0, 8.8, 8.0, 6.6, 4.4, 2.8])
    back = ss(3.0, -2.0, p[:, 2]); low = np.interp(p[:, 2], [-9, -4, 0, 2.5], [-3.6, -2.2, 3.4, 3.4])
    return p[:, 1] - (f * (1 - back) + low * back)


class Hair:
    """guides grown over the head under gravity, then a mass of strands that
    interpolate, clump and wave. Dynamics: guides as damped chains."""
    def __init__(s, kid, rng, n=42000, guides=420, pts=20, length=1.0, part=1.3):
        s.kid, s.pts = kid, pts; K = pts
        m = lambda p, nn: ss(-.1, .5, hairline(p)) * (p[:, 1] > -3.8)
        t, w = kid.sample(guides * 6, m, rng); p, *_ , nn = kid.frame(kid.R0, t, w, kid.vn)
        pick = [int(np.argmax(p[:, 1]))]; dd = np.linalg.norm(p - p[pick[0]], axis=1)      # farthest points: even guides
        for _ in range(guides - 1):
            j = int(np.argmax(dd)); pick.append(j); dd = np.minimum(dd, np.linalg.norm(p - p[j], axis=1))
        s.groot, gn = p[pick], nn[pick]; r = s.groot
        # growth: from a crown whorl; the top falls to the sides of the part and over the brow
        crown = np.array([.8, 11.6, -4.2]); side = np.where(r[:, 0] > part, 1., -1.)
        flow = unit((r - crown) * [1, .35, 1.]); front = ss(1.0, 6.5, r[:, 2]) * ss(6.5, 9, r[:, 1])
        flow = unit(flow * (1 - .75 * front)[:, None] + front[:, None] * np.stack([side * 1.15, 0 * side, .55 + 0 * side], 1))
        flow = flow - gn * np.einsum("ij,ij->i", flow, gn)[:, None]
        L = np.interp(r[:, 1], [-4, 0, 4, 8, 12], [3.6, 5.2, 7.0, 9.2, 10.6]) * length * rng.uniform(.72, 1.14, guides)
        L = L * (1 - .34 * ss(7.4, 9.0, r[:, 1]) * ss(4.0, 7.0, r[:, 2]))                 # shorter fringe locks
        s.L = L; seg = L / (K - 1); x = r - gn * .12; d = unit(gn * .85 + unit(flow) * 1.0 + rng.normal(0, .16, (guides, 3)))
        P = [x]; layer = .22 + .85 * ss(3, 12, r[:, 1]) + rng.uniform(0, .75, guides)
        for k in range(1, K):
            u = k / (K - 1); g = np.array([0, -1., 0]) * (.10 + .55 * u); d = unit(d + g + unit(flow) * .16 * (1 - u) + rng.normal(0, .035, (guides, 3)))
            x = x + d * seg[:, None]; sd, sn = kid.sdist(x); need = layer * ss(0, .22, u); push = np.maximum(need - sd, 0); near = sd < 6
            x = x + sn * (push * near)[:, None]; sh = shoulder(x, .5); x = x + sh; d = unit(x - P[-1]); x = P[-1] + d * seg[:, None]; P.append(x)
        s.rest = np.stack(P, 1); s.seg = seg; s.x = s.rest.copy(); s.v = np.zeros_like(s.x)
        # strands
        t, w = kid.sample(n, m, rng); p, *_, nn = kid.frame(kid.R0, t, w, kid.vn); s.root = p - nn * .08
        tr = cKDTree(s.groot); dist, gi = tr.query(p, k=3)
        same = np.sign(s.groot[gi][:, :, 0] - part) == np.sign(p[:, :1] - part); near = (p[:, 2] > -1) & (p[:, 1] > 7)
        ww = 1 / (dist + .15) ** 2 * np.where(near[:, None] & ~same, .02, 1.); s.gw = ww / ww.sum(1, keepdims=True); s.gi = gi
        nc = 1500; ci = rng.choice(n, nc, replace=False); _, s.cl = cKDTree(p[ci]).query(p); s.cc = ci[s.cl]
        u = np.linspace(0, 1, K); s.u = u; s.k = rng.uniform(.80, 1.0, n) * np.where(rng.random(n) < .12, rng.uniform(.45, .9, n), 1)
        s.tight = rng.uniform(.62, .90, nc)[s.cl] * np.where(rng.random(n) < .07, .25, 1.)
        ph = rng.uniform(0, 6.28, nc)[s.cl] + rng.normal(0, .35, n); fr = rng.uniform(1.0, 2.1, nc)[s.cl]; am = rng.uniform(.20, .58, nc)[s.cl]
        a = ph[:, None] + 6.28 * fr[:, None] * u; amp = am[:, None] * ss(.08, .75, u) * (1 + .45 * u)
        fz = np.cumsum(rng.normal(0, 1, (n, K, 3)), 1) / np.sqrt(K); fz = fz - fz[:, :1]
        fly = np.where(rng.random(n) < .045, rng.uniform(1.4, 3.2, n), 1.)
        s.det = np.stack([amp * np.cos(a), .35 * amp * np.sin(2 * a), amp * np.sin(a)], -1) + fz * (.10 * fly)[:, None, None] * ss(.05, .5, u)[None, :, None]

    def strands(s, sel=None):
        """positions (n, K, 3) from the current guides"""
        G = s.x - s.x[:, :1]; i = slice(None) if sel is None else sel; out = np.einsum("nk,nkpj->npj", s.gw[i], G[s.gi[i]])
        cc = s.cc[i]; Gc = np.einsum("nk,nkpj->npj", s.gw[cc], G[s.gi[cc]]); c = (s.tight[i][:, None] * ss(.02, .85, s.u))[..., None]
        P = s.root[i][:, None] + out * s.k[i][:, None, None]; C = s.root[cc][:, None] + Gc * s.k[i][:, None, None]
        P = P + (C - P) * c * .93 + s.det[i]; p = P.reshape(-1, 3); sd, sn = s.kid.sdist(p); lim = np.broadcast_to(.02 + .25 * ss(.03, .3, s.u), P.shape[:2]).reshape(-1)
        push = np.where((sd < lim) & (sd > -3), lim - sd, 0); P = (p + sn * push[:, None]).reshape(P.shape); P[:, 0] = s.root[i]; return P

    def step(s, dt, wind, stiff=22., damp=3.2, sub=4, grav=0.):
        """one frame of dynamics; wind(p, t) -> cm/s^2 acceleration (head space)"""
        h = dt / sub; K = s.pts; k = stiff * (1.25 - np.linspace(0, 1, K)) ** 1.6 + 3.0
        for _ in range(sub):
            a = (s.rest - s.x) * k[None, :, None] * 9 + wind(s.x) * ss(.05, .8, np.linspace(0, 1, K))[None, :, None]
            s.v = (s.v + a * h) * np.exp(-damp * h); q = s.x + s.v * h; q[:, 0] = s.rest[:, 0]; q[:, 1] = s.rest[:, 1]
            for j in range(2, K):
                q[:, j] = q[:, j - 1] + unit(q[:, j] - q[:, j - 1]) * s.seg[:, None]
            p = q[:, 2:].reshape(-1, 3); sd, sn = s.kid.sdist(p); push = np.where((sd < .35) & (sd > -3), .35 - sd, 0); q[:, 2:] = (p + sn * push[:, None]).reshape(q[:, 2:].shape)
            s.v = (q - s.x) / h; s.x = q


def shoulder(p, pad):
    """push out of the shoulders / scarf under the neck: an ellipsoid pair"""
    out = np.zeros_like(p)
    for c, r in ((np.array([0, -15.5, -1.0]), np.array([15., 6.2, 7.5])),):
        q = (p - c) / (r + pad); l = np.linalg.norm(q, axis=1); m = l < 1; out[m] = (q[m] / np.maximum(l[m], 1e-6)[:, None] - q[m]) * (r + pad)
    return out

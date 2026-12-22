"""Garment volumes: loose tubes round trunk and limbs, joined smoothly, as an even triangle mesh ready to drape."""
import numpy as np
from scipy.spatial import ConvexHull
from scipy.ndimage import gaussian_filter as G, map_coordinates as MC
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
NP = 128; PHI = np.arange(NP) / NP * 2 * np.pi


def hull_r(q):
    """Radius of the convex hull of 2D points round 0, for every PHI."""
    if len(q) < 6: return np.full(NP, np.nan)
    h = q[ConvexHull(q).vertices]; e = np.roll(h, -1, 0) - h; n = np.stack([e[:, 1], -e[:, 0]], 1); n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12; d = (n * h).sum(1); u = np.stack([np.cos(PHI), np.sin(PHI)], 1); c = u @ n.T
    with np.errstate(divide='ignore', invalid='ignore'): r = np.where(c > 1e-6, d[None] / c, np.inf)
    return r.min(1)


class Tube:
    """A garment tube along a polyline axis. ease(t) metres; t runs 0..1 along it."""
    def __init__(self, P, axis, ease, steps=140, side=(1, 0, 0), smooth=(2.5, 2.0), pad=.02, ends=(0.0, 0.0), rmax=.40, rmin=None):
        axis = np.asarray(axis, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(axis, axis=0), axis=1))]; self.L = d[-1]; t = np.linspace(-ends[0], 1 + ends[1], steps); s = t * self.L
        ext = lambda k: np.interp(s, d, axis[:, k]) + np.where(s < 0, s * nrm(axis[1] - axis[0])[k], 0) + np.where(s > d[-1], (s - d[-1]) * nrm(axis[-1] - axis[-2])[k], 0)
        C = np.stack([ext(k) for k in range(3)], 1); C = np.stack([G(C[:, k], steps * .035, mode='nearest') for k in range(3)], 1); T = nrm(np.gradient(C, axis=0)); X = nrm(np.asarray(side, float) - T * (T @ np.asarray(side, float))[:, None]); Y = np.cross(T, X); r = []
        for i in range(steps):
            q = P - C[i]; h = q @ T[i]; m = (abs(h) < max(.008, self.L / steps * .8)); q2 = np.stack([q[m] @ X[i], q[m] @ Y[i]], 1); q2 = q2[np.linalg.norm(q2, axis=1) < rmax]; r.append(hull_r(q2))
        r = np.array(r); 
        for j in range(NP): v = r[:, j]; ok = np.isfinite(v); r[:, j] = np.interp(np.arange(steps), np.nonzero(ok)[0], v[ok])
        e = np.array([ease(a) for a in t]); e = e if e.ndim == 2 else e[:, None]; r = r + e
        if rmin is not None: r = np.maximum(r, np.array([rmin(a) for a in t])[:, None])
        r = G(r, smooth, mode=('nearest', 'wrap')); self.C, self.T, self.X, self.Y, self.r, self.t = C, T, X, Y, r, t

    def dist(self, Q):
        """Signed distance (approx.) of points, and where along the tube they are."""
        from scipy.spatial import cKDTree
        i = cKDTree(self.C).query(Q)[1]
        for _ in range(2): f = ((Q - self.C[i]) * self.T[i]).sum(1) / (self.L * (self.t[1] - self.t[0])); i = np.clip(np.round(i + f * .9).astype(int), 0, len(self.C) - 1)
        q = Q - self.C[i]; a, b = (q * self.X[i]).sum(1), (q * self.Y[i]).sum(1); rho = np.hypot(a, b); ph = (np.arctan2(b, a) / (2 * np.pi) * NP) % NP; R = MC(np.pad(self.r, ((0, 0), (0, 1)), 'wrap'), [i.astype(float), ph], order=1); h = (q * self.T[i]).sum(1); over = np.where((i == 0) & (h < 0), -h, np.where((i == len(self.C) - 1) & (h > 0), h, 0)); return np.maximum(rho - R, over - .004), self.t[i]


def smin(a, b, k):
    h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)


def surface(fn, lo, hi, step=.004, blur=1.0, edge=None):
    """The zero surface of fn(points), even triangles of about `edge` metres."""
    from skimage.measure import marching_cubes
    ax = [np.arange(a, b, step) for a, b in zip(lo, hi)]; shp = [len(a) for a in ax]; D = np.empty(shp, np.float32)
    for i, x in enumerate(ax[0]):
        y, z = np.meshgrid(ax[1], ax[2], indexing='ij'); D[i] = fn(np.stack([np.full(y.size, x), y.ravel(), z.ravel()], 1)).reshape(shp[1:])
    D = G(D, blur); V, F, _, _ = marching_cubes(D, 0.0, spacing=(step,) * 3); V = V + np.asarray(lo); 
    return remesh(V, F[:, ::-1], edge or step * 1.1)


def remesh(V, F, edge, it=6):
    import pymeshlab as ml
    ms = ml.MeshSet(); ms.add_mesh(ml.Mesh(V, F)); ms.meshing_remove_duplicate_vertices(); ms.meshing_isotropic_explicit_remeshing(iterations=it, targetlen=ml.PureValue(edge), checksurfdist=False); m = ms.current_mesh(); V, F = m.vertex_matrix(), m.face_matrix(); a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; return V, F if (np.cross(b - a, c - a) * (a - V.mean(0))).sum() > 0 else F[:, ::-1]


def biggest(V, F):
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components as cc
    n = len(V); e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]]]); k, l = cc(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False); b = np.bincount(l).argmax(); keep = l == b; m = np.cumsum(keep) - 1; F = F[keep[F].all(1)]; return V[keep], m[F]


def clip(V, F, s):
    """Keep the side where s > 0; triangles crossed by s = 0 are cut on it."""
    V, F, s = np.asarray(V, float), np.asarray(F, int), np.asarray(s, float); P = s > 0; c = P[F].sum(1); keep = [F[c == 3]]; new = []; idx = {}; nv = len(V)
    def cut(a, b):
        k = (a, b) if a < b else (b, a)
        if k not in idx: t = s[a] / (s[a] - s[b]); idx[k] = nv + len(new); new.append(V[a] + (V[b] - V[a]) * t)
        return idx[k]
    out = []
    for f in F[(c == 1) | (c == 2)]:
        p = P[f]; 
        if p.sum() == 1: i = int(np.nonzero(p)[0][0]); a, b, d = f[i], f[(i + 1) % 3], f[(i + 2) % 3]; out.append([a, cut(a, b), cut(a, d)])
        else: i = int(np.nonzero(~p)[0][0]); a, b, d = f[i], f[(i + 1) % 3], f[(i + 2) % 3]; x, y = cut(a, b), cut(a, d); out += [[x, b, d], [x, d, y]]
    F2 = np.concatenate(keep + ([np.array(out)] if out else [])); V2 = np.concatenate([V, np.array(new)]) if new else V; u = np.unique(F2); m = -np.ones(len(V2), int); m[u] = np.arange(len(u)); return V2[u], m[F2]

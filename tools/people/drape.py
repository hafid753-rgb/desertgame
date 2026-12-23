"""Python's side of drape.c: what lies underneath as a distance field, the cloth's own flat lengths, a run."""
import ctypes, os, subprocess, tempfile, time
import numpy as np
from scipy.spatial import cKDTree
HERE = os.path.dirname(os.path.abspath(__file__)); SO = os.path.join(tempfile.gettempdir(), 'people_drape.so')
if not os.path.exists(SO) or os.path.getmtime(SO) < os.path.getmtime(HERE + '/drape.c'): subprocess.check_call(['gcc', '-O3', '-march=native', '-ffast-math', '-shared', '-fPIC', HERE + '/drape.c', '-o', SO, '-lm'])
LIB = ctypes.CDLL(SO); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)


def vnorm(V, F): n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, k], n) for k in range(3)]; return nrm(N)


class Field:
    """Signed distance to meshes [(V, F)], and how far off them cloth may be (`limit`, metres; belts and straps lower it)."""
    def __init__(s, meshes, lo=(-.72, -.34, .02), hi=(.72, .36, 1.95), h=.006, band=.055):
        s.h, s.lo = h, np.asarray(lo, float); s.shape = tuple(int(np.ceil((b - a) / h)) + 1 for a, b in zip(lo, hi)); s.sd = np.full(s.shape, band, np.float32); s.band = band; [s.add(V, F) for V, F in meshes]; s.lim = np.full(s.shape, 1e3, np.float32)

    def cells(s, P, reach):
        """Grid points within `reach` of the points P."""
        g = np.zeros(s.shape, bool); i = np.clip(np.round((P - s.lo) / s.h).astype(int), 0, np.array(s.shape) - 1); g[tuple(i.T)] = True; from scipy.ndimage import binary_dilation, distance_transform_edt as EDT; return np.nonzero(EDT(~g, sampling=s.h) <= reach + s.h)

    def add(s, V, F, outer=None):
        """Points on the faces with the surface's own normals; the sign is the side of the nearest one."""
        V, F = np.asarray(V, float), np.asarray(F, int); N = vnorm(V, F); a, b, c = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; ar = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2; k = np.maximum(np.ceil(np.sqrt(ar) / .004).astype(int), 1); P, M = [V], [N]
        for m in np.unique(k):
            f = F[k == m]
            for i in range(m):
                for j in range(m - i): u, w = (i + 1 / 3) / m, (j + 1 / 3) / m; P.append(V[f[:, 0]] * (1 - u - w) + V[f[:, 1]] * u + V[f[:, 2]] * w); M.append(nrm(N[f[:, 0]] * (1 - u - w) + N[f[:, 1]] * u + N[f[:, 2]] * w))
        P, M = np.concatenate(P), np.concatenate(M); T = cKDTree(P); ix = s.cells(P, s.band); Q = s.lo + np.stack(ix, 1) * s.h; d, i = T.query(Q, k=4, workers=2); sg = ((Q[:, None] - P[i]) * M[i]).sum(2); w = 1 / (d + .002) ** 2; side = np.sign((sg * w).sum(1)); fl = np.abs((sg * w).sum(1) / w.sum(1)); dd = np.where(d[:, 0] < .006, fl, d[:, 0]) * side; new = np.full(s.shape, s.band, np.float32); new[ix] = np.clip(dd, -s.band, s.band)
        from scipy.ndimage import label
        s.sd = np.minimum(s.sd, new); return s

    def inside(s, body):
        """Deep inside a closed body nothing is far from the surface: fill what the narrow band leaves open."""
        from scipy.ndimage import binary_fill_holes; s.sd[binary_fill_holes(s.sd < 0) & (s.sd >= s.band * .999)] = -s.band; return s

    def ring(s, axis_z, half, gap, xmax=.26):
        """A belt round the trunk at height axis_z."""
        z = s.lo[2] + np.arange(s.shape[2]) * s.h; x = s.lo[0] + np.arange(s.shape[0]) * s.h; k = np.abs(z - axis_z) <= half; ix = np.ix_(np.abs(x) < xmax, np.ones(s.shape[1], bool), k); s.lim[ix] = np.minimum(s.lim[ix], gap)

    def where(s, fn, gap):
        """Wherever fn(x, y, z) says so: a strap drawn on the front or the back."""
        x, y, z = np.meshgrid(*(s.lo[k] + np.arange(s.shape[k]) * s.h for k in range(3)), indexing='ij', sparse=True); m = np.broadcast_to(fn(x, y, z), s.shape); s.lim[m] = np.minimum(s.lim[m], gap)

    def cuff(s, at, z0, half, gap, r=.13):
        """A band round one leg."""
        x, y, z = (s.lo[k] + np.arange(s.shape[k]) * s.h for k in range(3)); m = np.hypot(x[:, None] - at[0], y[None] - at[1])[:, :, None] < r; m = m & (np.abs(z - z0) <= half)[None, None]; s.lim[m] = np.minimum(s.lim[m], gap)

    def strap(s, path, width, gap):
        """A strap along a path: under it the cloth lies close."""
        P = np.asarray(path, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; t = np.linspace(0, d[-1], int(d[-1] / .004) + 2); P = np.stack([np.interp(t, d, P[:, k]) for k in range(3)], 1); ix = s.cells(P, width / 2 + .035); Q = s.lo + np.stack(ix, 1) * s.h; dd = cKDTree(P).query(Q)[0]; m = dd < np.hypot(width / 2, .030); s.lim[tuple(i[m] for i in ix)] = np.minimum(s.lim[tuple(i[m] for i in ix)], gap)

    def at(s, P):
        from scipy.ndimage import map_coordinates as MC
        return MC(s.sd, ((np.asarray(P) - s.lo) / s.h).T, order=1, mode='nearest')


def flat_pairs(F, W):
    """The two points across every inner edge and how far apart they lie when the cloth is flat (W: its own shape)."""
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]); o = np.concatenate([F[:, 2], F[:, 0], F[:, 1]]); k = np.sort(e, 1); od = np.lexsort((k[:, 1], k[:, 0])); k, o = k[od], o[od]; m = (k[1:] == k[:-1]).all(1); i = np.nonzero(m)[0]; a, b, c, d = k[i, 0], k[i, 1], o[i], o[i + 1]; L = lambda p, q: np.linalg.norm(W[p] - W[q], axis=1); l = np.maximum(L(a, b), 1e-9)
    def foot(c): p, q = L(a, c), L(b, c); u = (l * l + p * p - q * q) / (2 * l); return u, np.sqrt(np.maximum(p * p - u * u, 0))
    (u1, h1), (u2, h2) = foot(c), foot(d); return np.stack([c, d], 1), np.hypot(u1 - u2, h1 + h2)


def run(X, F, field, rest=None, scale=None, pin=None, hold=None, target=None, seconds=2.0, sub=900, stretch=2e-8, squash=1.0, bend=3e-6, thick=.003, fric=.30, self_r=None, damp=2.0, press=.5, g=-9.81, wind=None, V0=None, note=''):
    """X: where the cloth starts; rest: its own shape (lengths are taken from it), scale: per edge on top of that.
    pin: 1 fixed; hold: 0..1 per step towards target."""
    t0 = time.time(); X = np.ascontiguousarray(X, np.float32).copy(); F = np.asarray(F, int); W = np.asarray(X if rest is None else rest, float); e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0).astype(np.int32); L = np.linalg.norm(W[e[:, 0]] - W[e[:, 1]], axis=1); L = L * scale(e) if scale is not None else L; B, Lb = flat_pairs(F, W); rg = np.random.default_rng(0); q = rg.permutation(len(e)); e, L = e[q], L[q]; q = rg.permutation(len(B)); B, Lb = B[q].astype(np.int32), Lb[q]; n = len(X); w = np.ones(n, np.float32); w[np.zeros(n, bool) if pin is None else np.asarray(pin) > .5] = 0; hold = np.zeros(n, np.float32) if hold is None else np.asarray(hold, np.float32); target = X if target is None else np.asarray(target); f4 = lambda a: np.ascontiguousarray(a, np.float32); P = lambda a, t=ctypes.c_float: a.ctypes.data_as(ctypes.POINTER(t)); r = float(np.median(L) * .85 if self_r is None else self_r); v = np.zeros_like(X) if V0 is None else f4(V0); keep = [f4(L), f4(Lb), f4(np.broadcast_to(bend, len(B))), f4(target), f4(W), np.ascontiguousarray(e), np.ascontiguousarray(B), f4(field.sd), f4(field.lim), None if wind is None else f4(wind)]; c = ctypes.c_float; i_ = ctypes.c_int; steps = int(seconds * sub); has = bool((field.lim < 1e2).any())
    k = LIB.drape(i_(n), P(X), P(v), P(w), i_(len(e)), P(keep[5], i_), P(keep[0]), c(stretch), c(squash), i_(len(B)), P(keep[6], i_), P(keep[1]), P(keep[2]), *[i_(a) for a in field.shape], *[c(a) for a in field.lo], c(field.h), P(keep[7]), P(keep[8]) if has else None, P(keep[3]), P(hold), P(keep[4]), i_(steps), c(1 / sub), c(g), c(thick), c(fric), c(r), c(damp), i_(6), c(press), P(keep[9]) if wind is not None else None)
    print('>> drape', note, n, 'points', steps, 'steps', k, 'touching', 'moving %.3f m/s' % float(np.linalg.norm(v, axis=1).mean()), 'longest edge x%.2f' % float(np.percentile(np.linalg.norm(X[e[:, 0]] - X[e[:, 1]], axis=1) / np.maximum(L, 1e-9), 99.5)), round(time.time() - t0, 1), 's', flush=True); return X.astype(float)


def smooth(X, F, n, field=None, gap=.003):
    """The mesh's own jitter off the folds (Taubin), never into what lies underneath."""
    from scipy.sparse import coo_matrix
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); a = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(X),) * 2); a = (a + a.T).tocsr(); g = np.maximum(np.asarray(a.sum(1)), 1); X = np.asarray(X, float)
    for _ in range(n):
        for l in (.55, -.57): X = X + l * (a @ X / g - X)
    if field is not None:
        from scipy.ndimage import map_coordinates as MC
        G = np.gradient(field.sd, field.h)
        for _ in range(3): q = ((X - field.lo) / field.h).T; d = MC(field.sd, q, order=1, mode='nearest'); n_ = nrm(np.stack([MC(k, q, order=1, mode='nearest') for k in G], 1)); X = X + n_ * np.clip(gap - d, 0, .01)[:, None] * (d > -.03)[:, None]
    return X

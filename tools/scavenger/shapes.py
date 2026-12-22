"""Straps, panels, bags and rings laid on a surface. Plain numpy; every part is
dict(V, F, mat, col, bone): col a base colour, bone a rule for its weights."""
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree


def nrm(a):
    return a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def ss(a, x, y):
    t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)


class Surf:
    """Meshes to lay things on; normals smoothed so a strap ignores small folds."""
    def __init__(self, *parts):
        V, F, k = [], [], 0
        for p in parts:
            V.append(np.asarray(p['V'])); F += [[i + k for i in f] for f in p['F']]; k += len(p['V'])
        self.V, self.F = np.concatenate(V), F
        self.t = BVHTree.FromPolygons([Vector(v) for v in self.V], F)

    def near(self, p):
        c, n, i, d = self.t.find_nearest(Vector(p)); return np.array(c), np.array(n)

    def ray(self, o, d, dist=1.0):
        h = self.t.ray_cast(Vector(o), Vector(d), dist); return (np.array(h[0]), np.array(h[1])) if h[0] else (None, None)

    def height(self, p):
        c, n = self.near(p); return (p - c) @ n, n


def resample(P, step):
    P = np.asarray(P, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    t = np.linspace(0, d[-1], max(3, int(round(d[-1] / step)) + 1)); return np.stack([np.interp(t, d, P[:, k]) for k in range(3)], 1)


def spline(P, step):
    """Catmull-Rom through P, evenly sampled."""
    P = np.asarray(P, float); Q = np.r_[[2 * P[0] - P[1]], P, [2 * P[-1] - P[-2]]]; out = []
    for i in range(1, len(Q) - 2):
        for t in np.linspace(0, 1, 24, endpoint=False):
            a, b, c, d = Q[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return resample(np.array(out + [P[-1]]), step)


def lay(surf, P, width, lift=.002, step=.012, closed=False, tight=60, ends=(True, True), up=None):
    """A path pulled tight over the surface: smooth where it can, never inside.
    -> points, normals, sides"""
    P = [p for p in P if p is not None]
    P = spline(P, step) if not closed else resample(spline(np.r_[P, [P[0]]], step), step)[:-1]
    n = len(P); P0 = P.copy()
    N = np.array([surf.near(p)[1] for p in P])
    for it in range(tight):
        if closed:
            Q = .5 * P + .25 * (np.roll(P, 1, 0) + np.roll(P, -1, 0)); T = nrm(np.roll(P, -1, 0) - np.roll(P, 1, 0)); N = nrm(N * .4 + .3 * (np.roll(N, 1, 0) + np.roll(N, -1, 0)))
        else:
            Q = P.copy(); Q[1:-1] = .5 * P[1:-1] + .25 * (P[:-2] + P[2:])
            if not ends[0]: Q[0] = P[0]
            T = nrm(np.gradient(P, axis=0)); M = N.copy(); M[1:-1] = .4 * N[1:-1] + .3 * (N[:-2] + N[2:]); N = nrm(M)
        # slide along the wrong way only sideways a little: keep to the drawn line
        S = nrm(np.cross(T, N)); drift = ((Q - P0) * S).sum(1); Q -= S * (drift * .35)[:, None]
        for i in range(n):
            if not closed and i in (0, n - 1):
                Q[i] = P0[i]; continue
            low = 1.0
            for k in (-.45, 0, .45):
                h, nn = surf.height(Q[i] + S[i] * k * width)
                low = min(low, h if abs(h) < .08 else 1.0)
                if k == 0: N[i] = nrm(N[i] * .7 + nn * .3)
            if low < lift: Q[i] = Q[i] + N[i] * (lift - low) * .8
        P = Q
    T = nrm(np.roll(P, -1, 0) - np.roll(P, 1, 0)) if closed else nrm(np.gradient(P, axis=0))
    if up is not None:
        N = nrm(N * .2 + np.asarray(up, float) * .8)
    N = nrm(N - T * (N * T).sum(1)[:, None]); return P, N, nrm(np.cross(T, N))


def strip(P, N, S, width, thick, closed=False, mat='Leather', col=(.2, .12, .07), bone='body', round_=.25, crown=0.0, wmul=None):
    """A strap: rounded edges, both faces."""
    e = min(thick * round_ * 2, width * .2); h = width / 2
    prof = [(-h, thick * .3), (-h, thick * .7), (-h + e, thick), (-h * .45, thick + crown * .8), (0, thick + crown), (h * .45, thick + crown * .8), (h - e, thick), (h, thick * .7), (h, thick * .3), (h - e, 0), (-h + e, 0)]
    m = len(prof); n = len(P); wm = np.ones(n) if wmul is None else wmul
    V = np.concatenate([[P[i] + S[i] * a * wm[i] + N[i] * b for a, b in prof] for i in range(n)])
    F = [[i * m + j, i * m + (j + 1) % m, ((i + 1) % n) * m + (j + 1) % m, ((i + 1) % n) * m + j] for i in range(n if closed else n - 1) for j in range(m)]
    if not closed:
        F += [list(range(m))[::-1], [(n - 1) * m + j for j in range(m)]]
    return dict(V=V, F=fix(V, F, P, N, thick), mat=mat, col=col, bone=bone)


def fix(V, F, P=None, N=None, thick=0):
    """Faces turned outward (closed parts): by signed volume."""
    V = np.asarray(V); c = V.mean(0); vol = 0
    for f in F:
        a = V[f[0]] - c
        for i in range(1, len(f) - 1): vol += a @ np.cross(V[f[i]] - c, V[f[i + 1]] - c)
    return F if vol > 0 else [f[::-1] for f in F]


def tube(P, r, k=8, closed=False, **kw):
    P = np.asarray(P, float); n = len(P)
    T = nrm(np.roll(P, -1, 0) - np.roll(P, 1, 0)) if closed else nrm(np.gradient(P, axis=0))
    r = np.broadcast_to(r, (n,)); a = np.array([0, 0, 1.]) if abs(T[0][2]) < .9 else np.array([1., 0, 0]); X = []
    x = nrm(np.cross(a, T[0]))
    for t in T:
        x = nrm(x - t * (x @ t)); X.append(x)
    X = np.array(X); Y = np.cross(T, X); th = np.arange(k) / k * 2 * np.pi
    V = np.concatenate([P[i] + r[i] * (np.cos(th)[:, None] * X[i] + np.sin(th)[:, None] * Y[i]) for i in range(n)])
    F = [[i * k + j, i * k + (j + 1) % k, ((i + 1) % n) * k + (j + 1) % k, ((i + 1) % n) * k + j] for i in range(n if closed else n - 1) for j in range(k)]
    if not closed: F += [list(range(k))[::-1], [(n - 1) * k + j for j in range(k)]]
    return dict(V=V, F=fix(V, F), **kw)


def buckle(c, along, normal, w, h, r=.0022, prong=True, **kw):
    """A square ring with rounded corners and a prong. w across the strap."""
    n = nrm(np.asarray(normal, float)); y = nrm(np.asarray(along, float) - n * (np.dot(along, n))); x = np.cross(y, n); R = min(w, h) * .22; pts = []
    for sx, sy, a0 in ((1, 1, 0), (-1, 1, 90), (-1, -1, 180), (1, -1, 270)):
        for a in np.radians(np.linspace(a0, a0 + 90, 5)):
            pts.append(c + x * (sx * (w / 2 - R) + R * np.cos(a)) + y * (sy * (h / 2 - R) + R * np.sin(a)))
    out = [tube(np.array(pts), r, 7, True, **kw)]
    if prong: out.append(tube(np.array([c - y * h * .5 + n * r, c + n * r * 1.8, c + y * h * .52 + n * r * 1.2]), r * .75, 6, **kw))
    return out


def button(c, normal, r=.0065, t=.003, **kw):
    n = nrm(np.asarray(normal, float)); x = nrm(np.cross(n, [0, .3, 1.])); y = np.cross(n, x); V, F = [], []; k = 14; rings = [(1, 0), (1, .7), (.86, 1), (.66, .72), (0.0, .66)]
    for q, h in rings[:-1]:
        V += [c + r * q * (np.cos(a) * x + np.sin(a) * y) + n * t * h for a in np.arange(k) / k * 2 * np.pi]
    V.append(c + n * t * .66); m = len(rings) - 1
    F = [[i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j] for i in range(m - 1) for j in range(k)] + [[(m - 1) * k + j, (m - 1) * k + (j + 1) % k, len(V) - 1] for j in range(k)]
    return dict(V=np.array(V), F=F, **kw)


def panel(surf, c, up, out, w, h, puff=.004, thick=.003, n=(14, 16), corner=.15, shape=None, lift=.0015, soft=3, **kw):
    """A sewn patch or pocket: a grid thrown on the surface along -out, its
    edge turned down onto the cloth. shape(u, v) -> (du, dv) moves the outline."""
    out = nrm(np.asarray(out, float)); up = nrm(np.asarray(up, float) - out * np.dot(up, out)); x = np.cross(up, out); nu, nv = n
    U, Vv = np.meshgrid(np.linspace(-1, 1, nu + 1), np.linspace(-1, 1, nv + 1)); r = corner
    # square to rounded square
    u, v = U * (1 - r * .5 * np.abs(Vv) ** 6), Vv * (1 - r * .5 * np.abs(U) ** 6)
    if shape: u, v = shape(u, v)
    O = np.asarray(c, float) + (u * w / 2)[..., None] * x + (v * h / 2)[..., None] * up
    H = np.zeros(U.shape); ok = np.zeros(U.shape, bool)
    for i in np.ndindex(U.shape):
        p, _ = surf.ray(O[i] + out * .12, -out, .30)
        if p is not None: H[i] = (p - O[i]) @ out; ok[i] = True
    H[~ok] = H[ok].min() if ok.any() else 0
    top = H.copy()
    for _ in range(soft):      # stiffer than the cloth under it
        q = np.pad(top, 1, 'edge'); top = np.maximum(H, .5 * top + .125 * (q[:-2, 1:-1] + q[2:, 1:-1] + q[1:-1, :-2] + q[1:-1, 2:]))
    edge = np.maximum(np.abs(U), np.abs(Vv)); dome = puff * (1 - edge ** 3)
    G = O + (top + lift + thick + dome)[..., None] * out
    V = list(G.reshape(-1, 3)); W = nu + 1; F = [[j * W + i, j * W + i + 1, (j + 1) * W + i + 1, (j + 1) * W + i] for j in range(nv) for i in range(nu)]
    loop = [(0, i) for i in range(nu)] + [(j, nu) for j in range(nv)] + [(nv, i) for i in range(nu, 0, -1)] + [(j, 0) for j in range(nv, 0, -1)]
    a = [j * W + i for j, i in loop]; k = len(V)
    for j, i in loop:
        cen = O.reshape(-1, 3).mean(0); d = O[j, i] - cen; V.append(O[j, i] + nrm(d) * .0012 + (top[j, i] + lift + thick * .55) * out)
    for j, i in loop: V.append(O[j, i] + (H[j, i] - .003) * out)
    m = len(loop)
    for q in range(m):
        F.append([a[(q + 1) % m], a[q], k + q, k + (q + 1) % m]); F.append([k + (q + 1) % m, k + q, k + m + q, k + m + (q + 1) % m])
    V = np.array(V); f = F[len(F) // 3]; f0 = F[0]
    if np.cross(V[f0[1]] - V[f0[0]], V[f0[2]] - V[f0[0]]) @ out < 0: F = [q[::-1] for q in F]
    p = dict(V=V, F=F, **kw); p['edge'] = V[[k + q for q in range(m)]]; p['grid'] = G; p['out'] = out; return p


def stitches(P, N, gap=.0055, length=.0034, r=.00045, **kw):
    """A row of thread along a line on the surface."""
    P = np.asarray(P, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; V, F = [], []
    for s in np.arange(gap / 2, d[-1] - length, gap):
        a, b = (np.array([np.interp(q, d, P[:, k]) for k in range(3)]) for q in (s, s + length)); n = nrm(np.array([np.interp(s, d, N[:, k]) for k in range(3)])); t = nrm(np.cross(b - a, n)); k = len(V)
        V += [a - t * r, a + t * r, b + t * r, b - t * r, (a + b) / 2 + n * r * 1.6]; F += [[k, k + 1, k + 4], [k + 1, k + 2, k + 4], [k + 2, k + 3, k + 4], [k + 3, k, k + 4]]
    if not V: V = np.zeros((0, 3))
    V = np.array(V); 
    if F and np.cross(V[F[0][1]] - V[F[0][0]], V[F[0][2]] - V[F[0][0]]) @ N[0] < 0: F = [f[::-1] for f in F]
    return dict(V=V, F=F, **kw)


def press(V, P, N, S, width, clear=.001, soft=.010):
    """Cloth under a strap goes under the strap."""
    from scipy.spatial import cKDTree
    d, i = cKDTree(P).query(V); r = V - P[i]; a = np.abs((r * S[i]).sum(1)); h = (r * N[i]).sum(1)
    w = 1 - ss(a, width / 2, width / 2 + soft); m = (d < width * .9 + .02) & (h > -clear) & (h < .04)
    V = V.copy(); V[m] -= N[i[m]] * ((h[m] + clear) * w[m])[:, None]; return V


def block(half, seg=22, power=6.0):
    """A rounded box as one closed quad mesh."""
    import itertools
    V, F, idx = [], [], {}
    g = np.linspace(-1, 1, seg + 1)
    def vid(p):
        k = tuple(np.round(p, 5))
        if k not in idx: idx[k] = len(V); V.append(p)
        return idx[k]
    for ax in range(3):
        for s in (-1, 1):
            for i, j in itertools.product(range(seg), range(seg)):
                q = []
                for a, b in ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)):
                    p = np.zeros(3); p[ax] = s; p[(ax + 1) % 3] = g[a]; p[(ax + 2) % 3] = g[b]; q.append(vid(p))
                F.append(q if s > 0 else q[::-1])
    V = np.array(V); l = (np.abs(V) ** power).sum(1) ** (1 / power); return V / l[:, None] * np.asarray(half), F

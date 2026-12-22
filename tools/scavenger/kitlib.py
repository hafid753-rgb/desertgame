"""Straps, shells, lathes and windings, each knowing its own length and width in metres (st) for painting."""
from shapes import *
import numpy as np
A3 = lambda *a: np.array(a, float)


def strap(P, N, S, width, thick, closed=False, wmul=None, **kw):
    p = strip(P, N, S, width, thick, closed, wmul=wmul); m = len(p['V']) // len(P); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]; e = min(thick * .5, width * .2); h = width / 2; ac = np.array([-h, -h, -h + e, -h * .45, 0, h * .45, h - e, h, h, h - e, -h + e]); face = np.array([1, 1, 1, 1, 1, 1, 1, 1, 0, 0, 0.])
    wm = np.ones(len(P)) if wmul is None else np.asarray(wmul); p['st'] = np.stack([np.repeat(d, m), (ac[None] * wm[:, None]).ravel()], 1); p['wid'] = np.repeat(width * wm, m); p['len'] = float(d[-1]); p.pop('col', None); p.update(kw); return p


def lathe(prof, C, axis, up, n=40, arc=None, **kw):
    """prof: (radius, height) from the inside out; round `axis` at C."""
    ax = nrm(np.asarray(axis, float)); x = nrm(np.asarray(up, float) - ax * np.dot(up, ax)); y = np.cross(ax, x); th = np.arange(n) / n * 2 * np.pi; V = np.concatenate([C + r * (np.cos(th)[:, None] * x + np.sin(th)[:, None] * y) + ax * h for r, h in prof]); m = len(prof); F = [[k * n + j, k * n + (j + 1) % n, (k + 1) * n + (j + 1) % n, (k + 1) * n + j] for k in range(m - 1) for j in range(n)]
    if prof[0][0] < 1e-6: pass
    q = V[F[len(F) // 2]]; mid = q.mean(0) - C; return dict(V=V, F=F, **kw)


def shell(grid, thick, **kw):
    """A curved plate from a grid (nu, nv, 3) of its outer face, turned edges, thickness inwards."""
    G = np.asarray(grid, float); nu, nv = G.shape[:2]; du = np.gradient(G, axis=0); dv = np.gradient(G, axis=1); n = nrm(np.cross(du, dv)); I = G - n * thick; b = thick * .35; V = list(G.reshape(-1, 3)) + list(I.reshape(-1, 3)); F = []; id_ = lambda i, j, k=0: k * nu * nv + i * nv + j
    for i in range(nu - 1):
        for j in range(nv - 1): F.append([id_(i, j), id_(i + 1, j), id_(i + 1, j + 1), id_(i, j + 1)]); F.append([id_(i, j, 1), id_(i, j + 1, 1), id_(i + 1, j + 1, 1), id_(i + 1, j, 1)])
    loop = [(i, 0) for i in range(nu)] + [(nu - 1, j) for j in range(1, nv)] + [(i, nv - 1) for i in range(nu - 2, -1, -1)] + [(0, j) for j in range(nv - 2, 0, -1)]
    for a, c in zip(loop, loop[1:] + loop[:1]): F.append([id_(*c), id_(*a), id_(*a, 1), id_(*c, 1)])
    su = np.r_[0, np.cumsum(np.linalg.norm(np.diff(G[:, nv // 2], axis=0), axis=1))]; sv = np.r_[0, np.cumsum(np.linalg.norm(np.diff(G[nu // 2], axis=0), axis=1))]; st = np.stack(np.meshgrid(su - su[-1] / 2, sv - sv[-1] / 2, indexing='ij'), -1).reshape(-1, 2)
    p = dict(V=np.array(V), F=F, st=np.r_[st, st], rim=np.array([G[i, j] for i, j in loop]), rn=np.array([n[i, j] for i, j in loop]), grid=G, nrm=n, **kw); return p


def rivet(c, n, r=.0042, h=.0022, k=12, **kw):
    n = nrm(np.asarray(n, float)); x = nrm(np.cross(n, [0, .3, 1.])); y = np.cross(n, x); th = np.arange(k) / k * 2 * np.pi; V = []
    for q, z in ((1.0, 0), (.96, .35), (.75, .78), (.42, .97)): V += [c + r * q * (np.cos(a) * x + np.sin(a) * y) + n * h * z for a in th]
    V.append(c + n * h); m = 4; F = [[i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j] for i in range(m - 1) for j in range(k)] + [[(m - 1) * k + j, (m - 1) * k + (j + 1) % k, m * k] for j in range(k)]; return dict(V=np.array(V), F=F, **kw)


def wind(surf, axis, turns, width, thick, X, ph0=0.0, lift=.0004, step=.007, far=.14, wob=0.0, seed=1, over=1.0, tight=8, **kw):
    """A band wound round a limb along `axis` (polyline), each turn over the last."""
    rng = np.random.default_rng(seed); axis = np.asarray(axis, float); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(axis, axis=0), axis=1))]; n = int(turns * 40); f = np.linspace(0, 1, n); t = f * d[-1]; C = np.stack([np.interp(t, d, axis[:, k]) for k in range(3)], 1); T = nrm(np.gradient(C, axis=0)); X = np.asarray(X, float); x = nrm(X - T * (T @ X)[:, None]); y = np.cross(T, x); ph = ph0 + f * turns * 2 * np.pi; r1, r2 = rng.uniform(0, 6, 2); w_ = wob * (np.sin(ph * .63 + r1) + .6 * np.sin(ph * 1.7 + r2)); P = []; K = []
    for i in range(n):
        dr = np.cos(ph[i]) * x[i] + np.sin(ph[i]) * y[i]; c = C[i] + T[i] * w_[i]; h, _ = surf.ray(c + dr * far, -dr, far * 1.0)
        if h is not None: P.append(h); K.append(f[i] * turns)
    P = np.array(P); p, nn, s = lay(surf, P, width * .6, lift, step, tight=tight); k = np.interp(np.linspace(0, 1, len(p)), np.linspace(0, 1, len(K)), K); up = np.minimum(k, over) * thick * 1.15 + (k % 1) * thick * .25; p = p + nn * up[:, None]; q = strap(p, nn, s, width, thick, **kw); q['path'] = (p, nn, s); return q


def rag(q, amp, seed=0):
    """Uneven edges for torn cloth bands."""
    r = np.random.default_rng(seed); s, a = q['st'].T; e = np.abs(a) / (q['wid'] / 2); d = amp * (np.sin(s * 210 + r.uniform(0, 6)) * .5 + np.sin(s * 470 + r.uniform(0, 6)) * .35 + np.sin(s * 90 + r.uniform(0, 6)) * .6) * np.clip((e - .7) / .3, 0, 1); p, n, w = q['path']; i = np.clip(np.searchsorted(np.r_[0, np.cumsum(np.linalg.norm(np.diff(p, axis=0), axis=1))], s), 0, len(p) - 1); q['V'] = q['V'] + w[i] * (np.sign(a) * d)[:, None]; return q


def tag(p, **kw): p.update(kw); return p

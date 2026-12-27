"""Short tight curls. Each lock is a small ribbon of hairs wound round its own
centreline; the centrelines are the simulated guides (same interface as the
old groom: x, rest, u, strands(), step())."""
import numpy as np
from scipy.spatial import cKDTree
from kidgeo import ss, unit


def hairline(p):
    """>0 inside the scalp (cm above the hairline)"""
    ax = np.abs(p[:, 0]); f = np.interp(ax, [0, 1.5, 3.0, 4.3, 5.3, 6.1, 7.2], [9.45, 9.40, 9.10, 8.25, 6.7, 4.7, 2.9]); back = ss(3.0, -2.0, p[:, 2]); low = np.interp(p[:, 2], [-9, -4, 0, 2.5], [-3.4, -2.0, 3.4, 3.4]); return p[:, 1] - (f * (1 - back) + low * back)


def wob(p, seed=5, k=8):
    r = np.random.default_rng(seed); D = unit(r.normal(size=(k, 3))) * r.uniform(1.2, 4.5, k)[:, None]; ph = r.uniform(0, 6.28, k); return np.sin(p @ D.T + ph).mean(1) * 1.6


class Curls:
    def __init__(s, kid, rng, n=60000, clumps=1900, K=11, M=40, length=1.0):
        s.kid, s.K, s.M, s.n = kid, K, M, n; s.pts = K
        m = lambda p, nn: ss(-.18, .42, hairline(p) + .22 * wob(p)) * (p[:, 1] > -3.6); t, w = kid.sample(14000, m, rng); p, *_, nn = kid.frame(kid.R0, t, w, kid.vn)
        top = ss(5.6, 10.6, p[:, 1]); sp = .31 + .22 * top; pick = [int(np.argmax(p[:, 1]))]; dd = np.linalg.norm(p - p[pick[0]], axis=1) / sp                       # denser, smaller locks low on the sides
        for _ in range(clumps - 1): j = int(np.argmax(dd)); pick.append(j); dd = np.minimum(dd, np.linalg.norm(p - p[j], axis=1) / sp)
        g, gn = p[pick], nn[pick]; C = clumps; top = ss(5.4, 10.4, g[:, 1]); front = ss(3.5, 7.0, g[:, 2]) * ss(7.6, 9.6, g[:, 1]); s.groot = g; crown = np.array([.7, 11.8, -4.0])
        side = np.sign(g[:, 0] + rng.normal(0, .8, C)); flow = unit((g - crown) * [1, .4, 1.]); flow = unit(flow * (1 - .6 * front)[:, None] + front[:, None] * np.stack([side * .55, 0 * side - .1, .9 + 0 * side], 1)); flow = unit(flow - gn * np.einsum("ij,ij->i", flow, gn)[:, None])
        L = (.95 + 2.15 * top + .30 * front) * length * rng.uniform(.68, 1.26, C); s.L = L; s.seg = L / (K - 1)
        d = unit(gn * 1.0 + flow * (.25 + .35 * front)[:, None] + rng.normal(0, .34, (C, 3))); x = g - gn * .05; P = [x]; layer = (.08 + 1.10 * top * rng.random(C) ** .8 + .12 * rng.random(C))
        for k in range(1, K):
            u = k / (K - 1); d = unit(d + np.array([0, -1., 0]) * (.03 + .30 * u) * (L / 3.2)[:, None] + flow * .10 + rng.normal(0, .13, (C, 3))); x = x + d * s.seg[:, None]; sd, sn = kid.sdist(x); need = layer * ss(0, .35, u) + .02; push = np.where((sd < need) & (sd > -4), need - sd, 0); x = x + sn * push[:, None]; low = np.maximum(6.9 - x[:, 1], 0) * front * (x[:, 2] > 4); x[:, 1] += low; d = unit(x - P[-1]); x = P[-1] + d * s.seg[:, None]; P.append(x)
        s.rest = np.stack(P, 1); s.x = s.rest.copy(); s.v = np.zeros_like(s.x)
        # the coil of every lock
        Rc = (.125 + .185 * top) * rng.uniform(.75, 1.30, C); pitch = (.40 + .42 * top) * rng.uniform(.78, 1.25, C); hand = rng.choice([-1., 1.], C); ph0 = rng.uniform(0, 6.283, C)
        ts, ws = kid.sample(n, m, rng); rp, *_, rn = kid.frame(kid.R0, ts, ws, kid.vn); s.root = rp - rn * .05; _, ci = cKDTree(g / 1.).query(rp); s.ci = ci
        fz = rng.random(n); frizz = np.where(fz < .13, rng.uniform(1.15, 2.0, n), 1.); fly = fz < .030; lam = rng.uniform(.74, 1.0, n) * np.where(fly, 1.25, 1.); s.lam = lam; s.u = np.linspace(0, 1, M); U = np.clip(lam[:, None] * s.u[None], 0, 1.3)
        s.i = np.minimum(np.floor(U * (K - 1)).astype(int), K - 2); s.f = (U * (K - 1) - s.i).astype(np.float32)
        # centreline and rotation-minimising frames, finely sampled
        Q = 61; q = np.linspace(0, 1, Q); cl = s._cr(s.rest, q); T = unit(np.gradient(cl, axis=1)); N = np.empty_like(cl); a = np.array([.31, .22, .92]); N[:, 0] = unit(np.cross(T[:, 0], a)); 
        for j in range(1, Q): v = N[:, j - 1] - T[:, j] * np.einsum("ij,ij->i", N[:, j - 1], T[:, j])[:, None]; N[:, j] = unit(v)
        Bn = np.cross(T, N); qi = np.minimum((U * (Q - 1)).astype(int), Q - 2); qf = (U * (Q - 1) - qi)[..., None]; pick_ = lambda A: A[ci[:, None], qi] * (1 - qf) + A[ci[:, None], qi + 1] * qf
        c, tt, nn_, bb = pick_(cl), unit(pick_(T)), unit(pick_(N)), unit(pick_(Bn)); arc = U * L[ci][:, None]
        ang = ph0[ci][:, None] + hand[ci][:, None] * 6.283 * arc / pitch[ci][:, None] + (rng.normal(0, .20, n) + np.where(fz < .13, rng.normal(0, 1.0, n), 0))[:, None] + .35 * np.sin(6.283 * (U * rng.uniform(.4, 1.1, C)[ci][:, None] + rng.random(C)[ci][:, None]))
        rad = Rc[ci][:, None] * frizz[:, None] * ss(0., .26, U) * (1 - .22 * U); er = np.cos(ang)[..., None] * nn_ + np.sin(ang)[..., None] * bb
        ax = rng.normal(0, 1, n) * (.050 + .030 * top[ci]); br = rng.normal(0, 1, n) * .022; noise = np.cumsum(rng.normal(0, 1, (n, M, 3)), 1) / np.sqrt(M); noise = (noise - noise[:, :1]) * (.020 + .040 * np.where(fz < .13, 1, 0) + .10 * fly)[:, None, None]
        curl = c + er * (rad + br[:, None] * ss(0, .3, U))[..., None] + tt * (ax[:, None] * ss(0, .35, U))[..., None] + noise * ss(.05, .6, U)[..., None]
        grow = s.root[:, None] + (rn * .85 + .15 * unit(c[:, min(8, M - 1)] - s.root))[:, None] * arc[..., None]; mix = ss(0., .24, U)[..., None]; P = grow * (1 - mix) + curl * mix
        flat = P.reshape(-1, 3); sd, sn = kid.sdist(flat); lim = np.broadcast_to(.012 + .05 * ss(.02, .2, s.u), (n, M)).reshape(-1); push = np.where((sd < lim) & (sd > -4), lim - sd, 0); P = (flat + sn * push[:, None]).reshape(P.shape); P[:, 0] = s.root; s.P0 = P.astype(np.float32)

    @staticmethod
    def _cr(x, q):
        K = x.shape[1]; t = q * (K - 1); i = np.minimum(np.floor(t).astype(int), K - 2); f = (t - i)[None, :, None]; g = lambda k: x[:, np.clip(k, 0, K - 1)]; a, b, c, d = g(i - 1), g(i), g(i + 1), g(i + 2); return .5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f ** 2 + (3 * b - a - 3 * c + d) * f ** 3)

    def strands(s, sel=None):
        D = (s.x - s.rest).astype(np.float32); f = s.f[..., None]; ci = s.ci[:, None]; return s.P0 + D[ci, s.i] * (1 - f) + D[ci, s.i + 1] * f

    def step(s, dt, wind, stiff=46., damp=5.0, sub=4, grav=0.):
        h = dt / sub; K = s.K; k = stiff * (1.25 - np.linspace(0, 1, K)) ** 1.4 + 9.0
        for _ in range(sub):
            a = (s.rest - s.x) * k[None, :, None] * 9 + wind(s.x) * ss(.05, .8, np.linspace(0, 1, K))[None, :, None]; s.v = (s.v + a * h) * np.exp(-damp * h); q = s.x + s.v * h; q[:, 0] = s.rest[:, 0]; q[:, 1] = s.rest[:, 1]
            for j in range(2, K): q[:, j] = q[:, j - 1] + unit(q[:, j] - q[:, j - 1]) * s.seg[:, None]
            s.v = (q - s.x) / h; s.x = q
        p = s.x[:, 2:].reshape(-1, 3); sd, sn = s.kid.sdist(p); push = np.where((sd < .10) & (sd > -3), .10 - sd, 0); s.x[:, 2:] = (p + sn * push[:, None]).reshape(s.x[:, 2:].shape)

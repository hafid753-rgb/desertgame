"""Hair as tapered ribbons grown from masks painted in the face's own map."""
from lib import *
import numpy as np
from PIL import Image
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)
ss = lambda a, lo, hi: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(a, float) - lo) / (hi - lo), 0, 1))


def surface(V, F, uv, mi, keep=3, level=2):
    """The smooth skin: triangles with map coordinates (in 700ths, y down)."""
    o = mesh('tmp', V, F, mi, uv, [bpy.data.materials.new('x%d' % i) for i in range(11)]); m = o.modifiers.new('s', 'SUBSURF'); m.levels = level; dg = bpy.context.evaluated_depsgraph_get(); me = o.evaluated_get(dg).to_mesh(); me.calc_loop_triangles()
    n = len(me.vertices); P = np.empty(n * 3); me.vertices.foreach_get('co', P); N = np.empty(n * 3); me.vertices.foreach_get('normal', N); T = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get('vertices', T); TL = np.empty(len(me.loop_triangles) * 3, int); me.loop_triangles.foreach_get('loops', TL); tm = np.empty(len(me.loop_triangles), int); me.loop_triangles.foreach_get('material_index', tm); U = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get('uv', U)
    P, N, T, TL, U = P.reshape(-1, 3), N.reshape(-1, 3), T.reshape(-1, 3), TL.reshape(-1, 3), U.reshape(-1, 2); k = tm == keep; bpy.data.objects.remove(o); return dict(P=P[T[k]], N=N[T[k]], U=np.stack([U[TL[k]][..., 0] * 700, (1 - U[TL[k]][..., 1]) * 700], -1))


def grow(S, mask, per_cm2, rng):
    """Roots where mask(x, y) in 0..1 says; -> P, N, xy, and the skin's own right and up."""
    a, b, c = S['P'][:, 0], S['P'][:, 1], S['P'][:, 2]; ar = np.linalg.norm(np.cross(b - a, c - a), axis=1) / 2; cen = S['U'].mean(1); m = mask(cen[:, 0], cen[:, 1]); ex = ar * 1e4 * per_cm2 * np.maximum(m, mask(*S['U'][:, 0].T)) * 1.15; k = rng.poisson(ex); t = np.repeat(np.arange(len(k)), k)
    r1, r2 = rng.random(len(t)) ** .5, rng.random(len(t)); w = np.stack([1 - r1, r1 * (1 - r2), r1 * r2], -1)[..., None]; P = (S['P'][t] * w).sum(1); N = nrm((S['N'][t] * w).sum(1)); U = (S['U'][t] * w).sum(1)
    d1, d2 = S['P'][t, 1] - S['P'][t, 0], S['P'][t, 2] - S['P'][t, 0]; u1, u2 = S['U'][t, 1] - S['U'][t, 0], S['U'][t, 2] - S['U'][t, 0]; det = u1[:, 0] * u2[:, 1] - u1[:, 1] * u2[:, 0]; det = np.where(abs(det) < 1e-9, 1e-9, det); X = nrm((d1 * u2[:, 1:] - d2 * u1[:, 1:]) / det[:, None]); Y = nrm((d2 * u1[:, :1] - d1 * u2[:, :1]) / det[:, None]); ok = rng.random(len(t)) < mask(U[:, 0], U[:, 1]); return P[ok], N[ok], U[ok], X[ok], -Y[ok]


def ribbons(P, N, D, L, up, width, rng, seg=4, curl=0.0, turns=1.0, clump=0.0, cell=.003, sag=0.0, bend=1.6, stray=.25, tone=(.10, .075, .058), tip=1.5, vary=.35, lift=0.0):
    """Strands: D direction along the skin, up how far they stand off it."""
    n = len(P); t = np.linspace(0, 1, seg + 1)[None, :, None]; D = nrm(D + rng.normal(0, stray, D.shape)); D = nrm(D - N * (D * N).sum(1)[:, None]); L = L[:, None, None]; upv = np.broadcast_to(up, n)[:, None, None]
    Q = P[:, None] + D[:, None] * L * t + N[:, None] * L * upv * (t - .42 * t ** bend) + np.array([0, 0, -1.]) * L * sag * t ** 2 + N[:, None] * lift
    if np.any(curl):
        ph = rng.uniform(0, 6.283, n)[:, None, None]; B = np.cross(D, N)[:, None]; f = 6.283 * np.broadcast_to(turns, n)[:, None, None] * t; r = np.broadcast_to(curl, n)[:, None, None] * ss(t, 0, .35); Q = Q + (np.cos(f + ph) - np.cos(ph)) * B * r + (np.sin(f + ph) - np.sin(ph)) * N[:, None] * r * .8
    if clump:
        from scipy.spatial import cKDTree
        k = np.unique(np.round(P / cell).astype(int), axis=0, return_index=True)[1]; i = k[cKDTree(P[k]).query(P)[1]]; Q = Q + (Q[i] - Q) * (clump * t ** 1.3)
    T = nrm(np.gradient(Q, axis=1)); W = nrm(np.cross(T, N[:, None] + rng.normal(0, .35, (n, 1, 3)))); w = (width * rng.uniform(.75, 1.25, n))[:, None, None] * (1 - .92 * t ** 1.8); a, b = Q - W * w / 2, Q + W * w / 2
    V = np.stack([a, b], 2).reshape(n, -1, 3); m = 2 * (seg + 1); base = np.array([[2 * s, 2 * s + 1, 2 * s + 3, 2 * s + 2] for s in range(seg)]); F = (base[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 4)
    g = (rng.uniform(1 - vary, 1 + vary, n)[:, None] * (.55 + (tip - .55) * np.linspace(0, 1, seg + 1)[None]))[..., None] * np.array(tone); C = np.repeat(g[:, :, None], 2, 2).reshape(-1, 3); NN = np.repeat(N, m, 0); return dict(V=V.reshape(-1, 3), F=F, C=C, N=NN)


def join(parts):
    k = 0; V, F, C, N = [], [], [], []
    for p in parts: V.append(p['V']); F.append(p['F'] + k); C.append(p['C']); N.append(p['N']); k += len(p['V'])
    return dict(V=np.concatenate(V), F=np.concatenate(F), C=np.concatenate(C), N=np.concatenate(N))


def groom(S, J, seed=5):
    rng = np.random.default_rng(seed); M = np.asarray(Image.open(REOM + 'textures/Head_ScalpBeardShadowMask.png').convert('RGB').resize((700, 700))).astype(float) / 255; from scipy.ndimage import gaussian_filter as G
    at = lambda m: (lambda x, y: m[np.clip(np.asarray(y).astype(int), 0, 699), np.clip(np.asarray(x).astype(int), 0, 699)]); out = {}
    # brows
    bx, by, bw = [34, 58, 90, 118, 142, 158], [231, 221, 212, 209, 217, 229], [7, 12, 12, 10, 7, 2.5]
    def brow(x, y):
        q = abs(np.asarray(x) - 350); c = np.interp(q, bx, by); w = np.interp(q, bx, bw, 0, 0); m = ss(w - abs(y - c), -1.5, 4.5) * (q > 30) * (q < 160); return m * (1 - .95 * np.exp(-((np.asarray(x) - 234 + (y - 214) * .08) / 3.2) ** 2))
    P, N, U, X, Y = grow(S, brow, 210, rng); q = abs(U[:, 0] - 350); sx = np.sign(U[:, 0] - 350); a = np.interp(q, [34, 60, 100, 140, 160], [72, 42, 14, -22, -38]); top = (U[:, 1] - np.interp(q, bx, by)); a = np.radians(a - top * 2.2 * -1 * .8); D = X * (sx * np.cos(a))[:, None] + Y * np.sin(a)[:, None]
    out['brows'] = ribbons(P, N, D, np.interp(q, [34, 80, 158], [.0062, .0092, .0070]) * rng.uniform(.7, 1.1, len(P)), .16, .00016, rng, 3, stray=.16, tone=(.050, .036, .028), tip=1.3, lift=.0001)
    # lashes
    L = []
    for s, sx in (('L', 1), ('R', -1)):
        for k, (n, ln, z) in dict(T=(95, .0090, 1), B=(60, .0052, -1)).items():
            pts = np.array([J['lid.%s.%s_head' % (k, s)]] + [J['lid.%s.%s%s_tail' % (k, s, e)] for e in ('', '.001', '.002', '.003')]); from scipy.interpolate import CubicSpline
            pts = pts if abs(pts[0, 0]) > abs(pts[-1, 0]) else pts[::-1]; cs = CubicSpline(np.linspace(0, 1, 5), pts); u = np.sort(rng.uniform(.03, .90, n)); p = cs(u); e = J['eye.%s_head' % s]; o = nrm(p - e); d = nrm(o * [1, 1, .25] + np.array([sx * (.75 - 1.1 * u), 0 * u, 0 * u]).T * .55 + [0, 0, .10 * z]); l = ln * (.62 + .45 * np.sin(np.pi * np.clip(1.05 - u, 0, 1))) * rng.uniform(.8, 1.1, n); t = np.linspace(0, 1, 5)[None, :, None]
            Q = p[:, None] + d[:, None] * l[:, None, None] * t + np.array([0, 0, z]) * l[:, None, None] * t ** 2 * (.62 if z > 0 else .35); W = nrm(np.cross(np.gradient(Q, axis=1), [0, 0, 1.])); w = .00016 * (1 - .9 * t); V = np.stack([Q - W * w / 2, Q + W * w / 2], 2).reshape(-1, 3); F = np.concatenate([np.array([[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(4)]) + 10 * j for j in range(n)]); L.append(dict(V=V, F=F, C=np.full((len(V), 3), .02), N=np.repeat(d, 10, 0)))
    out['lashes'] = join(L)
    # beard: short and boxed, thinner towards its edges
    be = G(M[..., 2], 4.0); yy, xx = np.mgrid[0:700, 0:700]; qx = abs(xx - 350.); be = be * ss(yy, 300 + np.interp(qx, [60, 110, 190], [118, 92, 0]), 330 + np.interp(qx, [60, 110, 190], [128, 98, 0])) ; mo = np.exp(-((yy - (408 + (qx / 80) ** 2 * 20)) / 12.) ** 2) * (qx < 88) * ss(qx, 3, 9); soul = np.exp(-((xx - 350) / 9.) ** 2) * ss(yy, 478, 486); be = np.maximum(np.maximum(G(be * (yy > 470) + be * (qx > 88) * (yy <= 470), 3), mo), soul * .9); be = np.clip(be, 0, 1) * (1 - ss(yy, 548, 566)); beard = at(be)
    P, N, U, X, Y = grow(S, beard, 95, rng); q = abs(U[:, 0] - 350); sx = np.sign(U[:, 0] - 350); y = U[:, 1]; mus = ss(y, 432, 418) * ss(q, 95, 80); chin = ss(q, 95, 30) * ss(y, 480, 505); D = -Y + X * (sx * (.95 * mus - .15 * (1 - mus) + .10))[:, None]; L_ = (.0048 + .0042 * ss(y, 430, 520) + .0042 * chin) * (1 - mus) + .0058 * mus; ed = beard(U[:, 0], y); L_ = L_ * (.45 + .55 * ed) * rng.uniform(.6, 1.15, len(P))
    grey = rng.random(len(P)) < .05 + .13 * chin; b = ribbons(P, N, D, L_, .42 - .14 * mus, .00017, rng, 3, curl=.0005, turns=.9, clump=.35, cell=.0028, sag=.12, stray=.22, tone=(.052, .038, .030), tip=1.7, vary=.4); b['C'][np.repeat(grey, 8)] = np.array([.30, .28, .26]) * rng.uniform(.7, 1.2, (np.repeat(grey, 8).sum(), 1)); out['beard'] = b; out['beard_mask'] = be
    # hair: a grown-out crop, curls on top running into short sides
    sc = G(M[..., 1], 3.5); qx = abs(xx - 350.); line_ = 92 + 26 * np.exp(-((qx - 122) / 30.) ** 2) * -1 + 14 * (qx / 130) ** 2; sc = sc * ss(line_ - yy + (qx > 150) * 999, -10, 14) * np.where(yy < 200, 1, 1); hair = at(sc); e = J['eye.L_head']; H = []
    for kind, dens, seg in (('top', 40, 6), ('side', 95, 3)):
        P, N, U, X, Y = grow(S, hair, dens, rng); z = P[:, 2] - e[2]; sd = ss(abs(P[:, 0]), .046, .078); bk = ss(P[:, 1], .085, .165); ht = ss(z, .035, .112); top = np.clip(ht * (1 - .55 * sd) * (1 - .35 * bk) * 1.15, 0, 1) ** 1.1; k = rng.random(len(P)) < (ss(top, .10, .55) if kind == 'top' else 1 - ss(top, .25, .75)); P, N, U, X, Y, top, z = (q[k] for q in (P, N, U, X, Y, top, z)); ed = ss(hair(U[:, 0], U[:, 1]), .1, .9)
        away = nrm(P - np.array([.010, .060, e[2] + .115])); D = away * [.9, .7, .35] * top[:, None] + np.array([.22, -.32, .0]) * top[:, None] + (np.array([0, .45, -.9])) * (1 - top)[:, None]; L_ = (.0062 + .0215 * top) * (.40 + .60 * ed) * rng.uniform(.62, 1.15, len(P))
        h = ribbons(P, N, D, L_, .30 + .42 * top, .00034 if kind == 'top' else .00022, rng, seg, curl=.0003 + .0036 * top, turns=.5 + 1.5 * top, clump=.30 + .38 * top.mean(), cell=.0062 if kind == 'top' else .003, sag=.10, stray=.26, tone=(.026, .019, .016), tip=1.7, vary=.35); gr = rng.random(len(P)) < .008 + .035 * (1 - top); m = np.repeat(gr, 2 * (seg + 1)); h['C'][m] = np.array([.24, .225, .21]) * rng.uniform(.7, 1.1, (m.sum(), 1)); H.append(h)
    out['hair'] = join(H); out['hair_mask'] = sc; return out

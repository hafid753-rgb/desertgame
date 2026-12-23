"""The haouli: metres of cotton wound round the head, layer over layer, its end drawn over the face or under the chin.
Every turn is a band on the skull that rides over the turns before it; pleats run along it.
python3 haouli.py <scavenger pipeline dir> <open|veiled|loose> [who=person] -> <dir>/work/w_wrap_<who or kind>.npy, w_veil_<...>.npy  {V, F, s (which layer, along, across)}"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); KIND = sys.argv[2]
from lib import *
import noise3 as nz
from scipy.spatial import ConvexHull
from scipy.ndimage import gaussian_filter as G, gaussian_filter1d as G1, map_coordinates as MC
t0 = time.time(); WHO = next((a[4:] for a in sys.argv if a.startswith('who=')), ''); OUT = WHO or KIND; f = np.load('work/%s.npy' % ('p_' + WHO if WHO else 'fit'), allow_pickle=True).item(); V = f['V']; R = np.load('work/reom.npy', allow_pickle=True).item(); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12); log = lambda *a: print('>>', *a, round(time.time() - t0, 1), 's', flush=True)
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
C0 = np.array([0, .066, 1.735]); NT, NP_ = 900, 420; TH = np.linspace(0, 2 * np.pi, NT, endpoint=False); EL = np.radians(np.linspace(-62, 90, NP_)); th, el = np.meshgrid(TH, EL, indexing='ij'); DIR = np.stack([np.sin(th) * np.cos(el), -np.cos(th) * np.cos(el), np.sin(el)], -1)


def hull(P):
    """How far the convex hull of P reaches from C0 in every direction."""
    q = P - C0; e = ConvexHull(q).equations; d = DIR.reshape(-1, 3) @ e[:, :3].T
    with np.errstate(divide='ignore'): r = np.where(d > 1e-6, -e[:, 3][None] / d, np.inf)
    return r.min(1).reshape(NT, NP_)


# ---- each turn: height in front, at the back, how much higher on his left, half width, thickness, pleats
TURNS = {'open': [(1.792, 1.690, .06, .036, .0085, 3), (1.786, 1.676, -.16, .032, .0080, 2), (1.806, 1.716, .20, .034, .0085, 3), (1.800, 1.700, -.05, .030, .0080, 2), (1.822, 1.752, -.22, .034, .0080, 3), (1.788, 1.668, .12, .030, .0095, 2), (1.812, 1.728, .02, .026, .0085, 2)],
         'veiled': [(1.790, 1.684, -.08, .038, .0090, 3), (1.784, 1.672, .18, .032, .0085, 2), (1.808, 1.720, -.22, .036, .0090, 3), (1.798, 1.694, .08, .032, .0085, 2), (1.826, 1.760, .20, .036, .0085, 3), (1.784, 1.662, -.12, .033, .0100, 3), (1.808, 1.716, .03, .028, .0090, 2), (1.792, 1.684, .22, .026, .0085, 2)],
         'loose': [(1.788, 1.670, .10, .040, .0110, 3), (1.796, 1.690, -.24, .036, .0105, 3), (1.812, 1.722, .24, .038, .0110, 3), (1.790, 1.664, -.06, .034, .0115, 2), (1.820, 1.750, -.10, .034, .0100, 2)]}[KIND]
SEED = {'open': 3, 'veiled': 11, 'loose': 21}[KIND] + sum(map(ord, WHO)) % 97; HAIR = .0050; MOST = {'open': .034, 'veiled': .036, 'loose': .036}[KIND]
skull = V[(V[:, 2] > 1.60)]; R0 = G(hull(skull), (16, 12), mode=('wrap', 'nearest')) + HAIR; H = np.zeros((NT, NP_)); LAY = np.zeros((NT, NP_)); SA = np.zeros((NT, NP_, 2)); Q0 = C0 + DIR * R0[..., None]


def round_pole(A, k=1.6):
    """Evens out along the circles, more where they are small: near the crown the grid is far finer than the cloth."""
    A = A.copy(); c = np.cos(EL)
    for j in np.nonzero(c < .75)[0]: A[:, j] = G1(A[:, j], min(k / max(c[j], 1e-3), NT / 3), mode='wrap')
    return A


def band(H, zf, zb, q, w, T, pl, k):
    yf, yb = -.045, .175; p = (zf - zb) / (yf - yb); n = nrm(np.array([-q, -p, 1.])); c = (zf - p * yf); Q = C0 + DIR * (R0 + round_pole(G(H, (14, 10), mode=('wrap', 'nearest'))))[..., None]; a = ((Q[..., 2] - (c + p * Q[..., 1] + q * Q[..., 0])) * n[2])          # across the turn, metres
    s = np.unwrap(np.arctan2(Q[..., 0], -(Q[..., 1] - C0[1])), axis=0); L = s * .105; rg = np.random.default_rng(SEED + k); wob = lambda sc, ph: np.sin(s * sc + ph); wv = w * (1 + .12 * wob(2, rg.uniform(0, 6)) + .07 * wob(5, rg.uniform(0, 6))); a = a + .0045 * wob(1, rg.uniform(0, 6)) + .0030 * wob(3, rg.uniform(0, 6)); u = a / wv; q_ = Q - C0; rin = np.linalg.norm(q_ - (q_ @ n)[..., None] * n, axis=-1); crown = ss(rin, .040, .072); m = (np.abs(u) < 1) & (rin > .040)
    # what it lies on, taken along the turn and evened out, so it bridges the steps underneath
    under = np.zeros(NT)
    for i in range(NT): v = H[i][m[i]]; under[i] = np.percentile(v, 72) if len(v) else 0
    under = G1(np.maximum(under, G1(under, 22, mode='wrap')), 12, mode='wrap'); base = np.maximum(under[:, None] * .94 * crown, H * .985)
    P = np.stack([np.cos(s) * .105, np.sin(s) * .105, a], -1).reshape(-1, 3) + k * .7; r1 = nz.fbm(P, (70, 70, 15), 3, SEED + 7 * k).reshape(NT, NP_); r2 = nz.fbm(P, (38, 38, 6.5), 3, SEED + 7 * k + 1).reshape(NT, NP_); r3 = nz.fbm(P, (16, 16, 3.2), 2, SEED + 7 * k + 2).reshape(NT, NP_); drift = nz.fbm(np.stack([np.cos(s) * .105, np.sin(s) * .105, a * 0 + k], -1).reshape(-1, 3), 130, 2, SEED + 40 + k).reshape(NT, NP_)
    prof = np.clip(1 - np.abs(u) ** 3.2, 0, 1) ** .42; pleat = np.abs(np.sin(np.pi * (pl * .5 * u + .55 * drift + .10 * r1))) ** .55; t = (T * prof * (.62 + .38 * pleat) + prof ** .5 * (.0016 * r1 + .0010 * r2 + .00045 * r3)) * crown; new = np.where(m, base + t, 0); top = new > H; H2 = np.where(top, new, H); LAY[top & m] = k + 1; SA[top & m] = np.stack([L, a], -1)[top & m]; return H2


# the first layer lies over the whole head like a cloth laid on it, gathered towards the back
z0 = Q0[..., 2]; edge = np.interp(np.abs((np.degrees(TH) + 180) % 360 - 180), [0, 40, 80, 120, 180], [1.772, 1.768, 1.700, 1.664, 1.650])[:, None]; cap = ss(z0 - edge, -.002, .006); P = (Q0 - C0).reshape(-1, 3); ph = th * 9 + 1.4 * np.sin(th * 2 + SEED); H = cap * (.0040 + .0014 * np.abs(np.sin(ph)) * np.cos(el) + .0011 * nz.fbm(P, (60, 60, 60), 4, SEED).reshape(NT, NP_)); LAY[cap > .5] = .5; SA[...] = np.stack([th * .1, el * .1], -1)
rt = np.random.default_rng(SEED); mir = 1 if not WHO or rt.random() < .5 else -1
for k, b in enumerate(TURNS): b = list(b); b[2] *= mir; (b.__setitem__(0, b[0] + rt.uniform(-.003, .003)), b.__setitem__(1, b[1] + rt.uniform(-.006, .006)), b.__setitem__(2, b[2] + rt.uniform(-.04, .04))) if WHO else None; H = band(H, *b, k)
H = np.maximum(H, 0); cover = LAY > 0; Hs = G(H, (26, 18), mode=('wrap', 'nearest')); H = MOST * (1 - np.exp(-Hs / MOST)) + 1.25 * (H - Hs)
# the lowest turn hugs the head: it swells out from the skin like a roll, no brim standing off
low = np.array([np.nonzero(c)[0].min() if c.any() else 0 for c in cover]); low = G1(low.astype(float), 6, mode='wrap'); up = np.maximum(np.arange(NP_)[None] - low[:, None], 0) * (EL[1] - EL[0]) * R0; H = np.minimum(H, .0035 + np.sqrt(2 * .016 * up)); H = np.where(cover, H, 0); H = .55 * H + .45 * G(H, (1.2, .8), mode=('wrap', 'nearest')); H = round_pole(H); top_ = ss(np.degrees(el), 60, 76); H = H * (1 - top_) + G(round_pole(H, 9.0), (0, 16), mode=('wrap', 'nearest')) * top_; E = np.where(cover, 1.0, 0.0); E = G(E, (1.6, 1.2), mode=('wrap', 'nearest')); lift = np.where(cover, H * ss(E, .30, .80), 0); X = C0 + DIR * (R0 - HAIR * (1 - ss(E, .25, .75)) * 1.5 + lift)[..., None]; keep = E > .18
# faces, the pole closed
ids = np.arange(NT * NP_).reshape(NT, NP_); a, b, c, d = ids, np.roll(ids, -1, 0), np.roll(np.roll(ids, -1, 0), -1, 1), np.roll(ids, -1, 1); q = np.stack([a, b, c, d], -1)[:, :-1].reshape(-1, 4); k_ = keep.ravel()[q].all(1); q = q[k_]; F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); u = np.unique(F); mp = -np.ones(NT * NP_, int); mp[u] = np.arange(len(u)); WV, WF, WS = X.reshape(-1, 3)[u], mp[F], np.c_[LAY.ravel()[u], SA.reshape(-1, 2)[u]]; ar = np.linalg.norm(np.cross(WV[WF[:, 1]] - WV[WF[:, 0]], WV[WF[:, 2]] - WV[WF[:, 0]]), axis=1); WF = WF[ar > 1e-12]
np.save('work/w_wrap_%s.npy' % OUT, dict(V=WV, F=WF, s=WS), allow_pickle=True); log('wrap', len(WV), 'points', 'top', WV[:, 2].max().round(3), 'front edge', WV[(np.abs(WV[:, 0]) < .01) & (WV[:, 1] < 0), 2].min().round(3), 'thickest', round(float(H.max() * 1000), 1), 'mm')
# ------------------------------------------------------------------ the end: across the face, or under the chin
NZ = 260; Z = np.linspace(1.475, 1.722, NZ); ax = np.array([0, .046]); tt, zz = np.meshgrid(TH, Z, indexing='ij'); fq = [q for q, m in zip(R['F'], R['mi']) if m in (3, 4)]; sk = np.concatenate([V[np.unique(np.concatenate(fq))]] + [np.array([V[q].mean(0) for q in fq])] + [np.array([(V[q[i]] * (1 - k) + V[q[(i + 1) % len(q)]] * k) for q in fq for i in range(len(q))]) for k in (.25, .5, .75)]); RR = np.zeros((NT, NZ))
for j, z in enumerate(Z):
    p = sk[np.abs(sk[:, 2] - z) < .008]; p = p[(np.abs(p[:, 0]) < np.interp(z, [1.52, 1.60, 1.66], [.062, .072, .105]))]; p = p[:, :2] - ax; h = p[ConvexHull(p).vertices]; e = np.roll(h, -1, 0) - h; n = np.stack([e[:, 1], -e[:, 0]], 1); n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12; dd = (n * h).sum(1); u_ = np.stack([np.sin(TH), -np.cos(TH)], 1); c_ = u_ @ n.T
    with np.errstate(divide='ignore', invalid='ignore'): RR[:, j] = np.where(c_ > 1e-6, dd[None] / c_, np.inf).min(1)
RR = G(RR, (6, 3), mode=('wrap', 'nearest')); a_ = np.abs((np.degrees(tt) + 180) % 360 - 180)
if KIND == 'veiled': top = np.interp(a_[:, 0], [0, 12, 35, 60, 85, 110, 180], [1.700, 1.697, 1.690, 1.700, 1.716, 1.712, 1.690])
elif KIND == 'open': top = np.interp(a_[:, 0], [0, 25, 45, 65, 85, 110, 180], [1.606, 1.612, 1.636, 1.676, 1.712, 1.708, 1.670])
else: top = np.interp(a_[:, 0], [0, 30, 60, 90, 180], [1.585, 1.588, 1.600, 1.625, 1.640])
# from what it touches it hangs straight to the next thing it touches, a little hollow between
Rh = RR.copy()
for i in range(NT):
    m = Z <= top[i] + .004; z, r = Z[m], RR[i][m]; pts = np.stack([z, r], 1); hull_ = []
    for p in pts:                                                            # the outer envelope of the profile
        while len(hull_) >= 2 and (hull_[-1][0] - hull_[-2][0]) * (p[1] - hull_[-2][1]) - (hull_[-1][1] - hull_[-2][1]) * (p[0] - hull_[-2][0]) >= 0: hull_.pop()
        hull_.append(p)
    hull_ = np.array(hull_); env = np.interp(z, hull_[:, 0], hull_[:, 1]); Rh[i][m] = r + (env - r) * .80; Rh[i][~m] = Rh[i][m][-1]
Rh = G(Rh, (5, 2), mode=('wrap', 'nearest')); lo_z = Z[0]; vv = np.linspace(0, 1, NZ); zz = lo_z + (top[:, None] - lo_z) * vv[None]; Rh = np.stack([np.interp(zz[i], Z, Rh[i]) for i in range(NT)]); tt = np.repeat(TH[:, None], NZ, 1); a_ = np.abs((np.degrees(tt) + 180) % 360 - 180)          # its rows run along its upper edge
side = np.sin(np.radians(np.clip(a_, 0, 90))); sag = zz + .070 * side ** 2 * (1 if KIND != 'loose' else .4); P = np.stack([np.cos(tt) * .085, np.sin(tt) * .085, sag], -1).reshape(-1, 3); f3 = lambda mm, o, k: nz.fbm(P, mm, o, SEED + k).reshape(NT, NZ); r0, r1, r2, r3 = f3((110, 110, 34), 3, 60), f3((60, 60, 13), 3, 61), f3((28, 28, 5.5), 3, 62), f3((80, 80, 60), 2, 63)
ph = sag / .024 + 1.9 * r0 + .8 * r3 + .3 * np.sin(tt * 2 + SEED); fold = (.5 + .5 * np.cos(2 * np.pi * ph)) ** 1.5 * np.clip(.55 + .9 * r3, .08, 1.1); fine = (.5 + .5 * np.cos(2 * np.pi * (ph * 2.3 + 1.3 * r1))) ** 1.6 * np.clip(.4 + .8 * r0, 0, 1); dn = ss(top[:, None] - zz, .0, .024); H2 = .0040 + dn * (.0066 * fold * (.55 + .6 * ss(1.66 - zz, 0, .1)) + .0016 * fine + .0018 * r1 + .0008 * r2); hem = np.exp(-((top[:, None] - .0045 - zz) / .0045) ** 2); H2 = H2 + .0014 * hem
d_ = top[:, None] - zz; rim = np.clip(1 - d_ / .003, 0, 1); rr = Rh + H2 * np.sqrt(np.clip(1 - rim ** 2, 0, 1)); X2 = np.stack([ax[0] + np.sin(tt) * rr, ax[1] - np.cos(tt) * rr, zz], -1); ids = np.arange(NT * NZ).reshape(NT, NZ); q = np.stack([ids, np.roll(ids, -1, 0), np.roll(np.roll(ids, -1, 0), -1, 1), np.roll(ids, -1, 1)], -1)[:, :-1].reshape(-1, 4); F = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]]); u = np.arange(NT * NZ); VV, VF = X2.reshape(-1, 3), F
np.save('work/w_veil_%s.npy' % OUT, dict(V=VV, F=VF, s=np.c_[np.full(len(u), 20.), (tt * .085).ravel()[u], P[u][:, 2]]), allow_pickle=True); log('veil', len(VV), 'points')
if 'look' in sys.argv:
    clear(); import view; hd = view.mesh('head', V, [q for q, m in zip(R['F'], R['mi']) if m in (0, 3, 4) and V[q].mean(0)[2] > 1.35], (.5, .35, .26, 1)); w = view.mesh('w', WV, WF.tolist(), (.16, .17, .20, 1)); v = view.mesh('v', VV, VF.tolist(), (.17, .18, .21, 1)); sc = np.load('work/scarf.npy', allow_pickle=True).item(); view.mesh('s', sc['V'], sc['F'], (.18, .19, .22, 1)); bpy.context.scene.display.shading.show_specular_highlight = False
    view.shots('/tmp/ha_' + OUT, [(0, 1.66, .50), (45, 1.66, .50), (100, 1.66, .50), (180, 1.66, .50)], (560, 620)); sheet(['/tmp/ha_%s_%d.jpg' % (OUT, i) for i in range(4)], '/tmp/ha_%s.jpg' % OUT, 4); log('look')

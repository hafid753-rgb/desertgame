"""Belts, pouches, scrap armour, knee guard, wraps, harness - on the draped clothes. python3 gear2.py -> work/gear2.npy"""
import sys, os
from lib import *
import cloth as C, vol, stuffed
from kitlib import *
f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; J = joints(V); R = reom(); clear(); parts = []; ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True).item()
COAT, SH, PA = ld('coat'), ld('shirt'), ld('pants'); BO = np.load('work/boots.npy', allow_pickle=True); rng = np.random.default_rng(4); L3 = A3
def put(p, **kw):
    for q in (p if isinstance(p, list) else [p]): parts.append(tag(q, **kw))
def fl(g): return dict(V=g['V'], F=[list(map(int, q)) for q in g['F']])
tr_ = lambda g, k: dict(V=g['V'], F=[list(map(int, q)) for q in g['F'] if k(g['V'][q].mean(0))])
for s_ in 'lr':
    k0, a0 = A['calf_' + s_], A['foot_' + s_]; P_ = PA['V']; m = (P_[:, 0] > 0) == (s_ == 'l'); f_ = (P_[:, 2] - a0[2]) / (k0[2] - a0[2]); c_ = a0 + (k0 - a0) * f_[:, None]; r_ = P_ - c_; r_[:, 2] = 0; L_ = np.linalg.norm(r_, axis=1); lim = np.interp(P_[:, 2], [.27, .36, .43, .50], [.063, .066, .076, .2]); k_ = np.where(m & (P_[:, 2] < .5) & (L_ > lim), (lim + (L_ - lim) * .22) / np.maximum(L_, 1e-6), 1.0); P_[:] = np.where((k_ < 1)[:, None], np.c_[c_[:, :2] + r_[:, :2] * k_[:, None], P_[:, 2]], P_)
from scipy.spatial import cKDTree
bo_ = C.obj('b_', V, [q for q, m in zip(R['F'], R['mi']) if m in (5, 6)]); C.subdiv(bo_, 1); bv, bn = C.verts(bo_), C.norms(bo_); bpy.data.objects.remove(bo_); tt = cKDTree(bv)
for _ in range(3): d_, i_ = tt.query(PA['V']); s_ = ((PA['V'] - bv[i_]) * bn[i_]).sum(1); m = (PA['V'][:, 2] < .52) & (s_ < .007) & (d_ < .05); PA['V'][m] += bn[i_[m]] * (.0072 - s_[m])[:, None]
np.save('work/pants2.npy', PA, allow_pickle=True)
trunk = Surf(tr_(COAT, lambda p: abs(p[0]) < .24 and p[2] > .55), tr_(SH, lambda p: abs(p[0]) < .20), tr_(PA, lambda p: p[2] > .80)); C0 = L3(0, .012, 0)


def ring(surf, zfun, n=72, r0=.36, a0=0.0, a1=360.0, c=C0):
    """Points round the trunk; angle 0 in front, 90 his left. zfun(angle in degrees) -> height"""
    P = []
    for a in np.linspace(a0, a1, n, endpoint=(a1 - a0) < 359.9):
        t = np.radians(a); d = L3(np.sin(t), -np.cos(t), 0); o = c + L3(0, 0, zfun(a)); h, _ = surf.ray(o + d * r0, -d, r0)
        if h is not None: P.append(h)
    return np.array(P)


def at(surf, a, z, r0=.36, c=C0):
    t = np.radians(a); d = L3(np.sin(t), -np.cos(t), 0); h, n = surf.ray(c + L3(0, 0, z) + d * r0, -d, r0); return h, d


def rbox(w, h, d, seg=14, power=7.0, sag=.0, puff=.0):
    P, F = block((w / 2, h / 2, d / 2), seg, power); y = P[:, 1] / (h / 2); P[:, 2] += np.sign(P[:, 2]) * puff * (1 - (P[:, 0] / (w / 2)) ** 2) * (1 - y ** 2) * 1.0; P[:, 0] *= 1 + sag * (-y) * .5; P[:, 2] *= 1 + sag * (-y); return P, F


def frame(c, up, out): out = nrm(np.asarray(out, float)); up = nrm(up - out * np.dot(up, out)); return np.stack([np.cross(up, out), up, out], 1), np.asarray(c, float)


def pouch(c, up, out, w, h, d, name, mat='Canvas', flap=.52, buck=True, bone='hips', sag=.10):
    """A belt pouch: soft box, flap over the front, strap and buckle, loops."""
    M, c = frame(c, up, out); c = c + M[:, 2] * d / 2; P, F = stuffed.fill(w * .96, h * .97, d * .92, 22, grow=.05, seed=len(parts)); r = np.random.default_rng(len(parts)); P[:, 2] *= 1 - sag * P[:, 1] / h; put(dict(V=P @ M.T + c, F=F), mat=mat, part=name + '_box', bone=bone, loc=P, dim=(w, h, d))
    nu, nv = 13, 18; u = np.linspace(-1, 1, nu); L = [(-d / 2 + .004, h / 2 + .0032), (0, h / 2 + .0040), (d / 2 - .004, h / 2 + .0030), (d / 2 + d * .05 + .0036, h / 2 - .008), (d / 2 + d * .10 + .0042, h / 2 - h * flap * .5), (d / 2 + d * .11 + .0048, h / 2 - h * flap)]; prof = resample(np.array([(a, b, 0) for a, b in L]), .001); s = np.linspace(0, len(prof) - 1, nv).astype(int); G = np.zeros((nv, nu, 3))
    for i, k in enumerate(s):
        t = i / (nv - 1); ww = (w / 2 + .0025) * (1 + .02 * t); drop = .010 * (1 - np.abs(u) ** 2.2) * ss(t, .7, 1); bend = (abs(u) ** 4) * .003 * ss(t, .35, .6); G[i] = np.stack([u * ww * (1 - .05 * ss(t, .85, 1) * abs(u) ** 6), prof[k, 1] - drop, prof[k, 0] - bend + .0012 * np.sin(u * 5 + r.uniform(0, 6)) * t], 1)
    g = shell(G, .0026); put(dict(V=g['V'] @ M.T + c, F=fixout(g['V'], g['F'], M, c), st=g['st']), mat=mat, part=name + '_flap', bone=bone, dim=(w, h, d)); rim = g['rim'] @ M.T + c
    zf = d / 2 + d * .11 + .0055; a, b = h / 2 - h * flap * .35, -h * .24
    if buck:
        q = np.array([[0, a, zf - .001], [0, (a * 2 + b) / 3, zf + .001], [0, (a + b * 2) / 3, zf + .001], [0, b, zf - .004], [0, b - .018, d / 2 + d * .08]]) @ M.T + c; q = spline(q, .005); put(strap(q, np.repeat(M[:, 2][None], len(q), 0), np.repeat(M[:, 0][None], len(q), 0), min(.018, w * .24), .0020), mat='Leather', part=name + '_strap', bone=bone); put(buckle(L3(0, h / 2 - h * flap - .012, zf + .002) @ M.T + c, M[:, 1], M[:, 2], min(.025, w * .32), .019, .0015), mat='Brass', part=name + '_buckle', bone=bone)
    return M, c


def fixout(VV, F, M=None, c=None):
    """Shells: is the first grid face pointing where the grid is? (closed mesh: by volume)"""
    return fix(np.asarray(VV), F)


# ------------------------------------------------------------------ belts
BELT = 1.045; p, n, s = lay(trunk, ring(trunk, lambda a: BELT + .004 * np.cos(np.radians(a))), .046, .0022, .009, True, 40); fr = int(np.argmin(p[:, 1] + abs(p[:, 0]) * 2)); put(strap(p, n, s, .046, .0044, True), mat='Leather', part='belt', bone='hips', path=(p, n, s)); BP = (p, n, s)
b0 = p[fr] + n[fr] * .0052; put(buckle(b0, p[(fr + 1) % len(p)] - p[fr - 1], n[fr], .062, .050, .0030), mat='Steel', part='belt_buckle', bone='hips')
for k in range(5): q = (fr - 6 - k * 3) % len(p); put(rivet(p[q] + n[q] * .0040, n[q], .0032, .0012, 10), mat='Brass', part='belt_eye', bone='hips')
q0 = lay(trunk, ring(trunk, lambda a: BELT - .001, 14, a0=-14, a1=-58), .040, .0070, .009, False, 20); put(strap(*q0, .038, .0040), mat='Leather', part='belt_end', bone='hips')
wf = lambda a: 1.004 - .062 * (.5 - .5 * np.cos(np.radians(a + 90) - np.pi)) if False else 1.012 - .050 * (.5 + .5 * np.cos(np.radians(a + 78))); p2, n2, s2 = lay(trunk, ring(trunk, wf), .030, .0030, .009, True, 40); put(strap(p2, n2, s2, .030, .0026, True), mat='Webbing', part='belt2', bone='hips', path=(p2, n2, s2)); k = int(np.argmin(np.linalg.norm(p2 - at(trunk, -24, wf(-24))[0], axis=1))); put(buckle(p2[k] + n2[k] * .003, p2[(k + 1) % len(p2)] - p2[k - 1], n2[k], .040, .022, .0020), mat='Steel', part='belt2_buckle', bone='hips')
UP = L3(0, 0, 1.)
for i, (a, z, w, h, d, nm, mt) in enumerate(((38, .985, .074, .108, .034, 'mag1', 'Canvas'), (62, .982, .074, .108, .034, 'mag2', 'Canvas'), (-52, .975, .088, .092, .040, 'tool', 'Leather'), (128, .980, .120, .100, .050, 'hip', 'Canvas'))):
    c, d_ = at(trunk, a, z); hh = [at(trunk, a + da, z + dz)[0] for da in (-9, 0, 9) for dz in (-.035, 0, .04)]; c = c + d_ * max(0, max((q - c) @ d_ for q in hh if q is not None)) * .8; pouch(c, UP + d_ * -.05, d_, w, h, d, nm, mt)
    for sx in (-1, 1): M, c_ = frame(c, UP, d_); q = np.array([[sx * w * .27, .040, .004], [sx * w * .27, .068, .009], [sx * w * .27, .075, .002]]) @ M.T + c; put(strap(spline(q, .006), np.repeat(d_[None], len(spline(q, .006)), 0), np.repeat(M[:, 0][None], len(spline(q, .006)), 0), .014, .002), mat='Leather', part=nm + '_loop', bone='hips')
# ------------------------------------------------------------------ knife on the right hip, hanging from the belt
c, d_ = at(trunk, -88, BELT); lo_, _ = at(trunk, -90, .80); ax_ = nrm(lo_ - c + d_ * .012); M, _ = frame(c, -ax_, d_); o = c + d_ * .021 + L3(0, .0, -.098); M = M @ np.array(__import__('mathutils').Matrix.Rotation(np.radians(9), 3, 'Z'))
def ell(rows, k=22): return np.array([[cx + a * np.cos(t), y, b * np.sin(t)] for y, a, b, cx in rows for t in np.arange(k) / k * 2 * np.pi]), [[i * k + j, i * k + (j + 1) % k, (i + 1) * k + (j + 1) % k, (i + 1) * k + j] for i in range(len(rows) - 1) for j in range(k)] + [list(range(k))[::-1], [(len(rows) - 1) * k + j for j in range(k)]]
sv, sf = ell([(-.004, .021, .0085, 0), (-.010, .0225, .0095, 0), (-.060, .0225, .0085, 0), (-.120, .0215, .0075, .001), (-.160, .0185, .0065, .003), (-.185, .0115, .0055, .007), (-.196, .0050, .0040, .010)]); put(dict(V=sv @ M.T + o, F=fix(sv, sf)), mat='Leather', part='sheath', bone='hip_r', loc=sv)
hv, hf = ell([(.004, .0125, .0085, 0), (.010, .0118, .0090, 0), (.030, .0135, .0100, .001), (.055, .0120, .0095, 0), (.082, .0140, .0100, -.001), (.096, .0165, .0105, -.002), (.101, .0140, .0085, -.002)]); put(dict(V=hv @ M.T + o, F=fix(hv, hf)), mat='Cord', part='knife_grip', bone='hip_r', loc=hv)
gv, gf = block((.024, .0032, .0085), 8, 5.0); put(dict(V=gv @ M.T + o, F=gf), mat='Steel', part='knife_guard', bone='hip_r')
for y in (-.018, -.062): lp = np.array([[.0245 * np.cos(t), y, .0112 * np.sin(t)] for t in np.arange(28) / 28 * 2 * np.pi]) @ M.T + o; nn = nrm(lp - (o + M[:, 1] * y)); put(strap(lp, nn, np.repeat(M[:, 1][None], 28, 0), .013, .0018, True), mat='Leather', part='sheath_band', bone='hip_r')
q = spline(np.array([[0, -.040, -.010], [0, -.005, -.0125], [0, .045, -.0135], [0, .085, -.012], [0, .112, -.013]]) @ M.T + o, .006); put(strap(q, np.repeat(d_[None], len(q), 0), np.repeat(M[:, 0][None], len(q), 0), .032, .0026), mat='Leather', part='sheath_hang', bone='hip_r')
# ------------------------------------------------------------------ canteen at the back right
c, d_ = at(trunk, -138, .965); M, c = frame(c, UP, d_); c = c + M[:, 2] * .030; n_ = 40; prof = [(.0008, .027), (.030, .0275), (.050, .0255), (.060, .0200), (.0645, .0100), (.0650, 0), (.0645, -.0100), (.060, -.0200), (.050, -.0245), (.030, -.0255), (.0008, -.0255)]; cv = np.concatenate([[[r_ * np.cos(t), r_ * np.sin(t) * 1.02, h_] for t in np.arange(n_) / n_ * 2 * np.pi] for r_, h_ in prof]); cf = [[k * n_ + j, k * n_ + (j + 1) % n_, (k + 1) * n_ + (j + 1) % n_, (k + 1) * n_ + j] for k in range(len(prof) - 1) for j in range(n_)]; put(dict(V=cv @ M.T + c, F=fix(cv, cf)), mat='Felt', part='canteen', bone='hip_back', loc=cv)
nk = lathe([(.0135, 0), (.0135, .012), (.0165, .013), (.0168, .028), (.0150, .031), (.0008, .0315)], L3(0, .062, 0), (0, 1, 0), (0, 0, 1), 24); put(dict(V=nk['V'] @ M.T + c, F=fix(nk['V'], nk['F'])), mat='Steel', part='canteen_cap', bone='hip_back'); t = np.arange(60) / 60 * 2 * np.pi; rp = np.stack([.0665 * np.cos(t), .0675 * np.sin(t), 0 * t], 1); put(strap(rp @ M.T + c, nrm(rp) @ M.T, np.repeat(M[:, 2][None], 60, 0), .020, .0022, True), mat='Leather', part='canteen_band', bone='hip_back')
for sx in (-1, 1): q = spline(np.array([[sx * .040, .050, .004], [sx * .036, .078, .002], [sx * .034, .098, -.012]]) @ M.T + c, .006); put(strap(q, np.repeat(d_[None], len(q), 0), np.repeat(M[:, 0][None], len(q), 0), .014, .002), mat='Leather', part='canteen_loop', bone='hip_back')
# ------------------------------------------------------------------ scrap armour on the left shoulder
a, e, h = A['upperarm_l'], A['lowerarm_l'], A['hand_l']; u = nrm(e - a); out = nrm(L3(0, 0, 1) - u * u[2]); fw = nrm(np.cross(u, out)); fw = fw if fw[1] < 0 else -fw; La = np.linalg.norm(e - a); lsl = Surf(tr_(COAT, lambda p: p[0] > .10 and p[2] > 1.05), tr_(SH, lambda p: p[0] > .10 and p[2] > 1.05))


def lame(s0, s1, half, lift, nu=11, nv=25, dome=.0, corner=.22, dents=.0012, seed=0, flare=.004, tilt=0.0):
    """A bent plate over the arm: s along the arm in metres, half its angle to each side."""
    r = np.random.default_rng(seed); su, ph = np.linspace(0, 1, nu), np.linspace(-1, 1, nv); G = np.zeros((nu, nv, 3)); R_ = np.zeros((nu, nv)); D = np.zeros((nu, nv, 3)); O = np.zeros((nu, nv, 3))
    for i, q in enumerate(su):
        for j, w in enumerate(ph):
            sh = corner * (abs(w) ** 5) * (.5 - q) * (s1 - s0); s_ = s0 + (s1 - s0) * q + sh + tilt * w * (s1 - s0); an = np.radians(half[0] + (half[1] - half[0]) * q) * w; d = np.cos(an) * out + np.sin(an) * fw; o_ = a + u * s_; hit, _ = lsl.ray(o_ + d * .24, -d, .235); O[i, j], D[i, j] = o_, d; R_[i, j] = np.linalg.norm(hit - o_) if hit is not None else np.nan
    m = np.nanmedian(R_); R_ = np.where(np.isfinite(R_), R_, m); from scipy.ndimage import gaussian_filter as GF, maximum_filter as MF
    R2 = GF(MF(R_, 3), (2.2, 3.0), mode='nearest'); R2 = np.maximum(R2, R_ + .001) + lift + dome * (1 - ph[None] ** 2) * np.sin(np.pi * np.clip(su, 0, 1))[:, None] + flare * ss(su, .72, 1)[:, None]; X_, Y_ = np.meshgrid(su, ph, indexing='ij')
    for _ in range(5): cx, cy = r.uniform(.1, .9), r.uniform(-.8, .8); R2 -= dents * r.uniform(.4, 1.6) * np.exp(-((X_ - cx) / r.uniform(.12, .3)) ** 2 - ((Y_ - cy) / r.uniform(.10, .25)) ** 2)
    return O + D * R2[..., None], D


def plate(G, D, thick, name, mat, rivets=(), bolts=(), bone='shoulder_l'):
    g = shell(G, thick); 
    if (g['nrm'] * D).sum(-1).mean() < 0: G = G[:, ::-1]; D = D[:, ::-1]; g = shell(G, thick)
    put(dict(V=g['V'], F=fix(g['V'], g['F']), st=g['st'], grid=G), mat=mat, part=name, bone=bone); nn = g['nrm']
    for i, j in rivets: put(rivet(G[i, j], nn[i, j], .0042, .0024), mat='Steel', part=name + '_rivet', bone=bone)
    for i, j in bolts:
        c = G[i, j]; n_ = nn[i, j]; put(lathe([(.0095, 0), (.0095, .0012), (.0088, .0018), (.0058, .0018)], c, n_, u, 20), mat='Steel', part=name + '_washer', bone=bone); hx = lathe([(.0060, .0016), (.0060, .0052), (.0050, .0060), (.0008, .0061)], c, n_, u, 6); put(hx, mat='Steel', part=name + '_bolt', bone=bone)
    return G, nn


g3 = plate(*lame(.158, .236, (92, 84), .0075, 9, 29, seed=3, dents=.0010, flare=.002), .0065, 'arm3', 'Tyre', rivets=[(4, 3), (4, 25)])
g2 = plate(*lame(.108, .186, (100, 92), .0125, 9, 29, seed=2, dents=.0022, flare=.003, tilt=.04), .0018, 'arm2', 'Scrap', rivets=[(4, 2), (4, 5), (4, 23), (4, 26)])
g1 = plate(*lame(.052, .136, (104, 98), .0180, 10, 31, seed=1, dents=.0020, flare=.004, tilt=-.03), .0019, 'arm1', 'Rust', rivets=[(5, 2), (5, 5), (5, 25), (5, 28), (8, 15)])
def cap(nu=22, nv=35, up_=58, down=.082, half=(62, 104), lift=.012, r0=.094, seed=7):
    """The big plate: a dome over the shoulder joint that runs on down the arm. Trimmed corners, an uneven torch-cut edge."""
    r = np.random.default_rng(seed); q = np.linspace(0, 1, nu); w = np.linspace(-1, 1, nv); G = np.zeros((nu, nv, 3)); O = G.copy(); D = G.copy(); R_ = np.zeros((nu, nv)); sp_ = .52
    for i, t in enumerate(q):
        for j, v in enumerate(w):
            t2 = np.clip(t + .10 * abs(v) ** 6 * (1 - 2 * t), 0, 1); an = np.radians(np.interp(t2, [0, sp_, 1], [half[0], half[1], half[1] - 6])) * v; side = np.cos(an) * out + np.sin(an) * fw
            if t2 < sp_: b_ = np.radians(up_ * (1 - t2 / sp_)); O[i, j] = a; D[i, j] = np.cos(b_) * side - np.sin(b_) * u
            else: O[i, j] = a + u * down * (t2 - sp_) / (1 - sp_); D[i, j] = side
            hit, _ = lsl.ray(O[i, j] + D[i, j] * .24, -D[i, j], .235); R_[i, j] = np.linalg.norm(hit - O[i, j]) if hit is not None else .06
    from scipy.ndimage import gaussian_filter as GF, maximum_filter as MF
    R2 = GF(MF(R_, 3), (3, 4), mode='nearest') + lift; R2 = np.maximum(R2, R_ + .004); T_, W_ = np.meshgrid(q, w, indexing='ij'); R2 = np.where(R2 > r0, R2, R2 * .35 + r0 * .65); R2 = GF(R2, (1.2, 1.5), mode='nearest') + .007 * ss(T_, .86, 1) + .006 * ss(T_, .16, 0)
    ridge = np.exp(-((T_ - .60) / .035) ** 2) * .0032 * (1 - abs(W_) ** 8); R2 = R2 + ridge
    for _ in range(7): cx, cy = r.uniform(.1, .95), r.uniform(-.85, .85); R2 -= .0030 * r.uniform(.4, 1.5) * np.exp(-((T_ - cx) / r.uniform(.06, .16)) ** 2 - ((W_ - cy) / r.uniform(.07, .18)) ** 2)
    return O + D * R2[..., None], D


g0 = plate(*cap(), .0022, 'arm0', 'Yellow', rivets=[(4, 3), (4, 31), (18, 3), (18, 31), (18, 11), (18, 23)], bolts=[(3, 13), (3, 21)])
# a raised lip on the neck side of the top plate turns a blade away
G0, N0 = g0; lip = resample(G0[0], .006); put(tube(lip + N0[0].mean(0) * .001, .0036, 8), mat='Yellow', part='arm0_lip', bone='shoulder_l')
np.save('work/g_plates.npy', dict(g0=g0, g1=g1, g2=g2, g3=g3), allow_pickle=True)
# its strap: from the front corner over the chest, under the right arm, up the back
F_, K_ = G0[14, 0], G0[14, -1]; fr_, bk_ = (F_, K_) if F_[1] < K_[1] else (K_, F_); front = [fr_ + L3(-.004, -.002, -.012)]
for a_, z_ in ((26, 1.385), (8, 1.345), (-12, 1.300), (-34, 1.255), (-58, 1.222), (-84, 1.205), (-108, 1.210), (-132, 1.236), (-156, 1.278), (180, 1.330), (156, 1.390), (138, 1.440)): front.append(at(trunk, a_, z_, .30)[0])
front.append(bk_ + L3(-.004, .002, -.012)); sp = lay(trunk, front, .026, .0030, .010, False, 50); put(strap(*sp, .026, .0028), mat='Leather', part='arm_strap', bone='body', path=sp); k = int(len(sp[0]) * .335); put(buckle(sp[0][k] + sp[1][k] * .004, sp[0][k + 1] - sp[0][k - 1], sp[1][k], .036, .026, .0020), mat='Brass', part='arm_strap_buckle', bone='body')
# a strap round the arm under the plates holds them down
arc = []
for t in np.arange(40) / 40 * 2 * np.pi: d = np.cos(t) * out + np.sin(t) * fw; hit, _ = lsl.ray(a + u * .195 + d * .20, -d, .195); arc.append(hit)
ap = lay(lsl, [q for q in arc if q is not None], .022, .0020, .008, True, 25); put(strap(*ap, .022, .0024, True), mat='Leather', part='arm_band', bone='upperarm_l'); k = int(np.argmin(ap[0] @ out)); put(buckle(ap[0][k] + ap[1][k] * .003, ap[0][(k + 1) % len(ap[0])] - ap[0][k - 1], ap[1][k], .030, .022, .0017), mat='Brass', part='arm_band_buckle', bone='upperarm_l')
# ------------------------------------------------------------------ knee guard, left
kn, ank, hip = A['calf_l'], A['foot_l'], A['thigh_l']; leg = Surf(tr_(PA, lambda p: p[0] > .0 and p[2] < .85)); kz = kn[2]; f0 = L3(0, -1, 0); G = np.zeros((17, 19, 3)); D = np.zeros((17, 19, 3))
for i, zz in enumerate(np.linspace(.088, -.090, 17)):
    c = kn + (hip - kn) * (zz / np.linalg.norm(hip - kn)) if zz > 0 else kn + (ank - kn) * (-zz / np.linalg.norm(ank - kn))
    for j, w in enumerate(np.linspace(-1, 1, 19)):
        an = np.radians(66 - 20 * abs(zz / .09) ** 2.4) * w; z2 = zz * (1 - .16 * abs(w) ** 3); c2 = c + UP * (z2 - zz); d = L3(np.sin(an), -np.cos(an), 0); hit, _ = leg.ray(c2 + d * .20, -d, .195); G[i, j] = hit if hit is not None else c2 + d * .075; D[i, j] = d
from scipy.ndimage import gaussian_filter as GF, maximum_filter as MF
Rk = ((G - kn) * D).sum(-1); base = GF(MF(Rk, 3), (3, 3), mode='nearest'); iz, jw = np.meshgrid(np.linspace(1, -1, 17), np.linspace(-1, 1, 19), indexing='ij'); pad = base + .006 + .016 * np.clip(1 - (iz ** 2 + jw ** 2 * .9), 0, 1) ** .8; Gp = G + D * (pad - Rk)[..., None]; g = shell(Gp, .010); put(dict(V=g['V'], F=fix(g['V'], g['F']), st=g['st']), mat='Rubber', part='knee_pad', bone='knee_l')
sel = np.s_[2:15, 3:16]; Gs = (G + D * (pad - Rk + .0040 + .007 * np.exp(-(iz / .16) ** 2) * (1 - jw ** 4))[..., None])[sel]; gp = plate(Gs, D[sel], .0020, 'knee_plate', 'Scrap', rivets=[(1, 1), (1, 11), (11, 1), (11, 11)], bone='knee_l')
for zz, w in ((.052, .026), (-.056, .026)):
    c = kn + ((hip - kn) if zz > 0 else (ank - kn)) * (abs(zz) / np.linalg.norm((hip - kn) if zz > 0 else (ank - kn))); q = []
    for t in np.radians(np.linspace(58, 302, 26)): d = L3(np.sin(t), -np.cos(t), 0); hit, _ = leg.ray(c + d * .20, -d, .195); q.append(hit)
    q = [x for x in q if x is not None]; kp = lay(leg, q, w, .0024, .009, False, 25); put(strap(*kp, w, .0026), mat='Webbing', part='knee_strap', bone='knee_l'); k = int(len(kp[0]) * .16); put(buckle(kp[0][k] + kp[1][k] * .003, kp[0][k + 1] - kp[0][k - 1], kp[1][k], w + .010, .018, .0018), mat='Steel', part='knee_buckle', bone='knee_l')
# ------------------------------------------------------------------ rags wound round the boot tops
bt = {s: [q for q in BO if q['side'] == s and q['part'] in ('upper', 'collar', 'tongue')] for s in 'lr'}
for s, sx in (('l', 1), ('r', -1)):
    k0, a0 = A['calf_' + s], A['foot_' + s]; ls = Surf(tr_(PA, lambda p: p[0] * sx > 0 and p[2] < .55), *[fl(q) for q in bt[s]]); c = lambda z: a0 + (k0 - a0) * ((z - a0[2]) / (k0[2] - a0[2])); z0, z1, tn = (.232, .400, 5.2) if s == 'l' else (.238, .372, 4.2)
    put(rag(wind(ls, [c(z0), c((z0 + z1) / 2), c(z1)], tn, .046, .0014, (0, -1, 0), 2.2 * sx, lift=.0008, step=.010, far=.16, wob=.006, seed=21 + sx, over=1.4, tight=10), .0014, 5 + sx), mat='Rag', part='leg_wrap', bone='calf_' + s)
    cr = wind(ls, [c(z0 + .02), c(z1 - .03)], 2.4, .007, .0035, (0, -1, 0), 1.0 * sx, lift=.0072, step=.008, far=.18, wob=.004, seed=31 + sx, over=1.0, tight=10); put(cr, mat='Cord', part='leg_cord', bone='calf_' + s)
np.save('work/gear2.npy', parts, allow_pickle=True); print('DONE gear2', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts')
COL = dict(Leather=(.26, .15, .08, 1), Canvas=(.36, .33, .24, 1), Steel=(.42, .42, .43, 1), Brass=(.55, .42, .2, 1), Webbing=(.24, .22, .16, 1), Cord=(.45, .38, .26, 1), Felt=(.30, .29, .24, 1), Yellow=(.72, .48, .06, 1), Rust=(.36, .18, .09, 1), Scrap=(.40, .39, .37, 1), Tyre=(.09, .09, .09, 1), Rubber=(.10, .10, .10, 1), Rag=(.52, .46, .36, 1))
if len(sys.argv) < 2:
    clear(); sys.path.insert(0, '.'); import view
    view.mesh('body', V, R['F'], (.5, .35, .26, 1)); view.mesh('coat', COAT['V'], COAT['F'].tolist(), (.42, .36, .28, 1)); view.mesh('sh', SH['V'], SH['F'].tolist(), (.46, .45, .42, 1)); view.mesh('pa', PA['V'], PA['F'].tolist(), (.25, .23, .21, 1))
    for i, q in enumerate(BO): view.mesh('b%d' % i, q['V'], q['F'], (.20, .13, .08, 1))
    for i, q in enumerate(parts): view.mesh('p%d' % i, q['V'], q['F'], COL[q['mat']])
    v = [(0, 1.18, 1.0), (50, 1.18, 1.0), (180, 1.18, 1.0), (-70, 1.18, 1.0), (0, .45, .95), (60, .45, .95), (180, .45, .95), (-60, .45, .95)]; bpy.context.scene.display.shading.show_specular_highlight = False; view.shots('out/g2', v, (600, 620)); sheet(['out/g2_%d.jpg' % i for i in range(8)], 'out/g2.jpg', 4)

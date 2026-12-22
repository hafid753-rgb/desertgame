"""Heavy desert boots, from his own foot: python3 boots.py -> work/boots.npy (list of parts)."""
import sys, time
from lib import *
import cloth as C, vol
from shapes import *
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter as G
f = np.load('work/fit.npy', allow_pickle=True).item(); V = f['V']; A = f['A']; R = reom(); clear(); L3 = lambda *a: np.array(a, float)
F0 = [q for q, m in zip(R['F'], R['mi']) if m == 6 and V[q][:, 0].mean() > 0 and V[q][:, 2].mean() < .42]; ids = sorted({i for q in F0 for i in q}); mm = {i: k for k, i in enumerate(ids)}; o = C.obj('foot', V[ids], [[mm[i] for i in q] for q in F0]); C.subdiv(o, 2); P, N = C.verts(o), C.norms(o); T = cKDTree(P)
SOLE = .030; TOPZ = .285


def sdf(Q, off):
    d, i = T.query(Q); s = ((Q - P[i]) * N[i]).sum(1); return np.where(s > 0, d, -d) - off


low_ = P[P[:, 2] < .10]; toe = low_[low_[:, 1] < low_[:, 1].min() + .05]; tc = toe.mean(0); ymin = low_[:, 1].min(); heel = P[:, 1][P[:, 2] < .10].max(); an = A['foot_l']; print('foot from', ymin, 'to', heel, 'toe centre', tc)
lo, hi = L3(P[:, 0].min() - .04, ymin - .045, .018), L3(P[:, 0].max() + .04, heel + .045, .36); st = .0032; ax = [np.arange(a, b, st) for a, b in zip(lo, hi)]; X, Y, Z = np.meshgrid(*ax, indexing='ij'); Q = np.stack([X, Y, Z], -1).reshape(-1, 3)
z = Q[:, 2]; D = sdf(Q, .0065 + .0045 * ss(z, .10, .16)).reshape(X.shape); D = G(D, 3.2)                     # toes and hollows filled
# toe box: roomy and round
fx = np.interp(Y, [ymin - .02, ymin + .05, ymin + .10], [tc[0], tc[0] - .001, tc[0] - .002]); e = np.sqrt(((X - fx) / .049) ** 2 + ((Y - (ymin + .047)) / .060) ** 2 + ((Z - .046) / .031) ** 2); D = vol.smin(D, (e - 1) * .034, .022)
# shaft: a straight padded tube up from the ankle
c = L3(an[0] - .001, an[1] + .004, 0); q = np.hypot((X - c[0] - (Z - .15) * -.03) / .92, Y - c[1] - (Z - .15) * -.06); sh = q - np.interp(Z, [.10, .14, .17, .24, .285, .31], [.041, .046, .0495, .0555, .0585, .058]); sh = np.maximum(sh, .115 - Z); D = vol.smin(D, sh, .034)
D = np.maximum(D, SOLE - .004 - Z); D = G(D, 1.0)
from skimage.measure import marching_cubes
W, F, _, _ = marching_cubes(D, 0, spacing=(st,) * 3); W = W + lo; W, F = vol.remesh(W, F[:, ::-1], .0042); W, F = vol.biggest(W, F); b = C.obj('boot', W, F.tolist()); C.trim(b, (0, 0, TOPZ), (0, .10, 1)); W, F = C.verts(b), [list(p.vertices) for p in b.data.polygons]; Nn = C.norms(b); print('upper', len(W))
# leather gives: creases over the toes' bend and in front of the ankle
def crease(c0, reach, way, gap, high, seed):
    r = np.random.default_rng(seed); q = W - c0; n = sum(np.sin(W @ nrm(r.normal(size=3)) * 6.283 / (.05 + .02 * k) + r.uniform(0, 6)) for k in range(4)) / 4; ph = (q @ nrm(L3(*way)) + .006 * n) / gap * 6.283; r_ = 1 - np.abs(np.sin(ph / 2)); return np.exp(-((q / L3(*reach)) ** 2).sum(1)) * (r_ ** 1.5 - .35) * high * (.7 + .5 * n)
vy = ymin + .098; dsp = crease(L3(tc[0], vy, .085), (.055, .032, .04), (0, 1, .25), .0135, -.0040, 1) + crease(L3(an[0], an[1] - .062, .150), (.055, .045, .036), (0, -.35, 1), .017, .0050, 2) + crease(L3(an[0], an[1] + .055, .165), (.05, .04, .045), (0, .2, 1), .021, .0036, 3); W = W + Nn * dsp[:, None]
parts = [dict(V=W, F=F, mat='Boot', part='upper', bone='boot')]; up = Surf(parts[0])
# ------------------------------------------------------------- sole
sl = W[(abs(W[:, 2] - .040) < .0035)]; ce = L3(sl[:, 0].mean(), (sl[:, 1].min() + sl[:, 1].max()) / 2); n = 220; ph = np.arange(n) / n * 2 * np.pi; q = sl[:, :2] - ce; a = np.arctan2(q[:, 1] / 2.6, q[:, 0]); rr = np.hypot(q[:, 0], q[:, 1] / 2.6); rd = np.array([rr[np.abs(np.angle(np.exp(1j * (a - p)))) < .09].max(initial=0) for p in ph]); rd = np.where(rd == 0, np.nan, rd); ok = np.isfinite(rd); rd = np.interp(ph, ph[ok], rd[ok], period=2 * np.pi); rd = np.real(np.fft.ifft(np.fft.fft(rd) * (abs(np.fft.fftfreq(n) * n) < 14)))
out = lambda g: np.stack([ce[0] + (rd + g) * np.cos(ph), ce[1] + (rd + g) * np.sin(ph) * 2.6], 1)
yn = lambda y: (y - (ymin - .01)) / (heel - ymin + .02); arch = lambda y: ss(yn(y), .50, .56) * (1 - ss(yn(y), .66, .72)); toeup = lambda y: .010 * (1 - ss(yn(y), .0, .24)) ** 2


def layer(rings, part, mat, teeth=None, capped=True):
    """rings: (outward, height, follow) from top to bottom"""
    VV = []
    for g, h, lift in rings:
        o2 = out(g); 
        if teeth is not None and lift == 'lug': o2 = out(g - teeth)
        zz = h + toeup(o2[:, 1]) + (arch(o2[:, 1]) * .0085 if lift == 'lug' else 0); VV.append(np.c_[o2, zz])
    m = len(VV); VV = np.concatenate(VV); FF = [[k * n + j, (k + 1) * n + j, (k + 1) * n + (j + 1) % n, k * n + (j + 1) % n] for k in range(m - 1) for j in range(n)]
    if capped:
        cy = np.linspace(ymin, heel, 1); k0 = len(VV); bot = VV[(m - 1) * n:]; VV = np.r_[VV, [[*bot.mean(0)]]]; FF += [[(m - 1) * n + (j + 1) % n, (m - 1) * n + j, k0][::-1] for j in range(n)]
    return dict(V=VV, F=FF, mat=mat, part=part, bone='boot')


s_ = np.cumsum(np.r_[0, np.linalg.norm(np.diff(out(0), axis=0), axis=1)]); per = s_[-1] + .004; teeth = .0042 * (np.sin(s_ / per * 2 * np.pi * round(per / .0165)) > -.15)
parts.append(layer([(-.004, .0345, 0), (.0038, .0340, 0), (.0052, .0322, 0), (.0052, .0288, 0), (.0040, .0270, 0)], 'welt', 'Rubber', capped=False)); parts.append(layer([(.0036, .0272, 0), (.0046, .0255, 0), (.0050, .0170, 0), (.0056, .0150, 0), (.0056, .0125, 0), (.0062, .0110, 'lug'), (.0058, .0010, 'lug'), (.0030, .0, 'lug')], 'sole', 'Rubber', teeth))
# ------------------------------------------------------------- the throat: facings, tongue, eyelets, laces, heel loop
front = []
ya, yb = ymin + .092, an[1] - .070; print('>> throat from', ya, yb, 'tc', tc, 'an', an, 'box', W.min(0), W.max(0), [int((up.ray(L3(x_, y_, .40), (0, 0, -1), .5)[0] is not None)) for x_ in (.16, .17, .18) for y_ in (-.05, -.03, 0, .02)])
for k in np.linspace(0, 1, 8):
    h, _ = up.ray(L3(tc[0] * (1 - k) + an[0] * k, ya * (1 - k) + yb * k, .40), (0, 0, -1), .5); front.append(h)
for zz in np.linspace(front[-1][2] + .022, TOPZ - .012, 9):
    h, _ = up.ray(L3(an[0], -.5, zz), (0, 1, 0), .9); front.append(h)
front = [q for q in front if q is not None]
front = np.array(front); cen, cn, cs = lay(up, front, .05, .0004, .006, tight=30); print('throat', len(cen))
def side_path(off, lift, width):
    pts = []
    for i in range(0, len(cen), 3):
        q_, _ = up.near(cen[i] + cs[i] * off); pts.append(q_)
    return lay(up, pts, width, lift, .006, tight=10)
gap = .0125
t_ = strip(cen + cn * -.0005, cn, cs, .046, .0022, mat='Boot', bone='boot'); t_['part'] = 'tongue'; parts.append(t_)
eye = {}
for sg in (1, -1):
    p, nn, s1 = side_path(sg * (gap + .010), .0006, .020); q_ = strip(p, nn, s1, .021, .0026, mat='Boot', bone='boot', round_=.35); q_['part'] = 'facing'; q_['uvs'] = True; parts.append(q_); ii = np.linspace(2, len(p) - 3, 8).astype(int); eye[sg] = [(p[i] - s1[i] * 0 + nn[i] * .0028, nn[i]) for i in ii]
    for i in ii: b_ = button(p[i] + nn[i] * .0022, nn[i], .0046, .0016, mat='Metal', bone='boot'); b_['part'] = 'eyelet'; parts.append(b_)
def lace(pts): 
    q_ = tube(spline(np.array(pts), .004), .0019, 6, mat='Lace', bone='boot'); q_['part'] = 'lace'; parts.append(q_)
for i in range(8):
    (a1, n1), (b1, m1) = eye[1][i], eye[-1][i]; up_ = nrm(n1 + m1)
    if i == 0: lace([a1, (a1 + b1) / 2 + up_ * .0045, b1])
    if i < 7:
        (a2, n2), (b2, m2) = eye[1][i + 1], eye[-1][i + 1]; u2 = nrm(n2 + m2); lace([a1, a1 * .72 + b2 * .28 + up_ * .0042, (a1 + b2) / 2 + up_ * .0062, a1 * .28 + b2 * .72 + u2 * .0046, b2]); lace([b1, b1 * .72 + a2 * .28 + up_ * .0036, (b1 + a2) / 2 + up_ * .0040, b1 * .28 + a2 * .72 + u2 * .0038, a2])
# knot
(a1, n1), (b1, m1) = eye[1][7], eye[-1][7]; k0 = (a1 + b1) / 2; u_ = nrm(n1 + m1); x_ = nrm(a1 - b1); d_ = L3(0, 0, -1)
for sx in (1, -1): lace([a1 if sx > 0 else b1, k0 + u_ * .006 + x_ * sx * .004, k0 + u_ * .011 + x_ * sx * .014 + d_ * .006, k0 + u_ * .011 + x_ * sx * .025 + d_ * .017, k0 + u_ * .010 + x_ * sx * .017 + d_ * .028, k0 + u_ * .008 + x_ * sx * .003 + d_ * .004]); lace([k0 + u_ * .009, k0 + u_ * .012 + x_ * sx * .010 + d_ * .015, k0 + u_ * .010 + x_ * sx * .014 + d_ * .040])
hl = [up.ray(L3(an[0] - .001, .5, zz), (0, -1, 0), .9)[0] for zz in (TOPZ - .045, TOPZ - .020)]; tp = L3(an[0] - .001, hl[1][1] - .002, TOPZ + .012); q_ = strip(*[(lambda P_: (P_, np.repeat(L3(0, 1, 0)[None], len(P_), 0), np.repeat(L3(1, 0, 0)[None], len(P_), 0)))(spline([hl[0] + L3(0, .001, 0), hl[1] + L3(0, .004, 0), tp + L3(0, .002, 0), tp + L3(0, -.006, -.012)], .005))][0], .017, .0018, mat='Boot', bone='boot'); q_['part'] = 'loop'; parts.append(q_)
# collar roll
from collections import Counter
rimz = W[(W[:, 2] + (W[:, 1] - 0) * .10 > TOPZ - .0012)]; c2 = rimz.mean(0); a = np.arctan2(rimz[:, 1] - c2[1], rimz[:, 0] - c2[0]); od = np.argsort(a); rp = resample(rimz[od], .006); rp = np.stack([G(rp[:, k], 2, mode='wrap') for k in range(3)], 1); q_ = tube(rp, .0042, 8, True, mat='Boot', bone='boot'); q_['part'] = 'collar'; parts.append(q_)
for p in parts:
    p['F'] = [[int(i) for i in q_] for q_ in p['F']]
right = []
for p in parts: q_ = dict(p); q_['V'] = np.asarray(p['V']) * [-1, 1, 1]; q_['F'] = [g[::-1] for g in p['F']]; q_['side'] = 'r'; p['side'] = 'l'; right.append(q_)
np.save('work/boots.npy', parts + right, allow_pickle=True); print('DONE boots', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts each')
clear(); sys.path.insert(0, '.'); import view
col = dict(Boot=(.33, .22, .14, 1), Rubber=(.10, .10, .10, 1), Metal=(.55, .47, .30, 1), Lace=(.45, .38, .28, 1))
for i, p in enumerate(parts + right): view.mesh('p%d' % i, p['V'], p['F'], col[p['mat']])
view.shots('out/bt', [(0, .15, .42), (50, .15, .42), (90, .15, .42), (200, .15, .42)], (640, 600)); sheet(['out/bt_%d.jpg' % i for i in range(4)], 'out/bt.jpg', 4)

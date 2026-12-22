"""What everything is made of and what the desert did to it. Each recipe gets the texels of one material and gives
colour (linear), roughness, metal and height in millimetres. All patterns live in the world's millimetres."""
import numpy as np
from types import SimpleNamespace as NS
from scipy.spatial import cKDTree
import noise3 as nz
from noise3 import fbm as F, cells
ss = lambda a, lo, hi: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(a, np.float32) - lo) / (hi - lo), 0, 1)).astype(np.float32)
def S(h): return np.array([(lambda x: x / 12.92 if x <= .04045 else ((x + .055) / 1.055) ** 2.4)(int(h[i:i + 2], 16) / 255) for i in (0, 2, 4)], np.float32)
def mix(a, b, t): return a + (np.asarray(b, np.float32) - a) * np.clip(t, 0, 1)[:, None]
def full(c, h): return np.repeat(S(h)[None], c.n, 0)
bell = lambda x, w: np.exp(-(x / w) ** 2)
FIT = np.load('work/fit.npy', allow_pickle=True).item()['A']; nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
SAND, MUD, GRIME = S('BE9F74'), S('5C4630'), S('2B2118')


def edges(V, Fc):
    """Points every 1.5 mm along the open edges of a cloth."""
    e = np.sort(np.concatenate([Fc[:, [0, 1]], Fc[:, [1, 2]], Fc[:, [2, 0]]]), 1); u, c = np.unique(e, axis=0, return_counts=True); b = u[c == 1]; a_, b_ = V[b[:, 0]], V[b[:, 1]]; n = np.maximum(np.ceil(np.linalg.norm(b_ - a_, axis=1) / .0015).astype(int), 1); k = np.repeat(np.arange(len(b)), n); t = np.concatenate([np.arange(m) / m for m in n]) if len(n) else np.zeros(0); return a_[k] + (b_[k] - a_[k]) * t[:, None]


def prepare(q, name):
    V, Fc = np.asarray(q['V'], float), np.asarray(q['F'], int); x = NS(all=None, front=None, torn=None, cuff=None, lo=V.min(0), hi=V.max(0))
    if name in ('coat', 'shirt', 'pants', 'scarf', 'glove_l', 'glove_r'):
        E = edges(V, Fc); x.all = cKDTree(E) if len(E) else None
        if name == 'coat': f = (E[:, 1] < .03) & (abs(E[:, 0]) < .125) & (E[:, 2] > .70) & (E[:, 2] < 1.50); cu = E[:, 0] > .40; to = (E[:, 2] < .86) & ~f & (abs(E[:, 0]) < .35) | (E[:, 0] < -.18) & (E[:, 2] > 1.1); x.front, x.cuff, x.torn = cKDTree(E[f]), cKDTree(E[cu]), cKDTree(E[to])
    elif q.get('rim') is not None: x.all = cKDTree(np.asarray(q['rim']))
    return x


def away(t, P, far=.06): return np.minimum(t.query(P, distance_upper_bound=far, workers=2)[0], far).astype(np.float32) * 1000 if t is not None else np.full(len(P), far * 1000, np.float32)


def seam(col, h, d, s, m, thread, light, dark, fell=8.0, puck=1.0, seed=1, rows=None, gap=3.8):
    """A felled seam: d mm across it, s mm along it, where m says. Changes col and h."""
    k = np.nonzero(m & (np.abs(d - fell / 2) < 30))[0]
    if not len(k): return
    d, s = d[k].astype(np.float32), s[k].astype(np.float32); Q = np.stack([s / 1000, d / 1000 * .22, np.full(len(k), seed * .37)], 1); pn = F(Q, 8, 3, seed) ; pw = bell(d - fell / 2, 12); hh = .34 * (ss(d, -.35, .35) - ss(d, fell - .5, fell + .7)) - .42 * bell(d + .2, .7) - .16 * bell(d - fell - .5, .8) + puck * .34 * pn * pw; c = col[k]; c = c * (1 + .22 * np.clip(pn, -1, 1) * pw * puck)[:, None]; c = mix(c, dark, .55 * bell(d + .3, .9) + .25 * bell(d - fell - .6, 1.0)); w = F(Q, 26, 3, seed + 5); c = mix(c, light, (.24 + .45 * w) * (bell(d - .7, 1.0) + .8 * bell(d - fell + .5, 1.0)))
    for r in (rows if rows is not None else (1.9, fell - 1.7)): q = np.abs(d - r); p = (s / gap + r * .3) % 1; on = ss(p, .08, .2) * (1 - ss(p, .78, .92)); t = bell(q, .44) * on; hh += .24 * t - .14 * bell(q, .7) * (1 - on); c = mix(c, thread, .62 * t); c = mix(c, dark, .35 * bell(q, .9) * (1 - on))
    h[k] += hh; col[k] = c


def cloth(c, base, light, dark, fold=1.0, blot=.12, fibre=.055, bleach=.35, low=(.80, .22), mud=.45, dust=.30, rough=.92):
    """Woven stuff that has been outdoors for years: sun from above, dirt in the folds, sand from below."""
    P, N = c.P, c.N; a, b, g = F(P, 230, 4, 11), F(P, 60, 5, 12), F(P, 9, 4, 13); col = full(c, base) * (1 + blot * 2.0 * a + blot * 1.3 * b + .05 * g)[:, None]; k = np.clip(c.curv / 90, -1, 1); up = np.clip(N[:, 2], 0, 1)
    col = mix(col, S(light), fold * (.55 * np.clip(k, 0, 1) ** .8 * (.75 + .6 * b)) + bleach * up * (.75 + .5 * a)); col = mix(col, S(dark), fold * (.75 * np.clip(-k, 0, 1) ** .8)); col = mix(col, S(dark), .40 * (1 - ss(c.nook, .20, .95)) + .26 * (1 - ss(c.ao, .10, .62)))
    st = F(P, 120, 5, 21) + .35 * F(P, 22, 3, 22); m = ss(st, .22, .30); ring = bell(st - .25, .022); col = col * (1 - .13 * m - .16 * ring)[:, None]
    z = P[:, 2]; lo = ss(z + .06 * a, low[0], low[1]); col = mix(col, MUD, mud * lo * (.55 + .5 * b)); col = mix(col, SAND, dust * (.55 * lo * (.7 + .28 * g + .55 * b) + .55 * up * (.35 + .8 * a + .2 * g)))
    f = nz.white(c.px, 5) - .5; col = col * (1 + fibre * 2 * f)[:, None]; r = np.clip(rough + .05 * b - .10 * m * .5, .5, 1); return col, r, np.zeros(c.n, np.float32), (.05 * g + .035 * f).astype(np.float32)


def fray(c, col, h, e, light, reach=7.0, seed=3):
    """A torn edge: pale, thinned, loose threads running out of it."""
    k = np.nonzero(e < reach * 3)[0]; d = e[k]; q = F(c.P[k], (1.4, 1.4, 6), 2, seed); r = F(c.P[k], 18, 3, seed + 1); w = (1 - ss(d, reach * .15, reach * (1.1 + .7 * r))); col[k] = mix(col[k], S(light), w * (.34 + .55 * q)); col[k] *= (1 - .34 * w * np.clip(-q * 2, 0, 1))[:, None]; h[k] += w * q * .38 - .25 * (1 - ss(d, 0, 2.2)); return col, h


def coat(c):
    P = c.P; x, y, z = P.T; xm, ym, zm = x * 1000, y * 1000, z * 1000; col, r, me, h = cloth(c, '7F6B4D', 'B5A282', '392B1B', bleach=.34, low=(.84, .56), mud=.42, dust=.30, blot=.16); L, D, T = S('B09A77'), S('3A2B1A'), S('AE9B75'); arm = np.abs(x) > .205
    A = FIT; ef, et, ec = away(c.aux.front, P), away(c.aux.torn, P), away(c.aux.cuff, P)
    col = mix(col, GRIME, .30 * (1 - ss(ef, 6, 46)) * (.6 + .9 * F(P, 40, 4, 31)) + .34 * bell(zm - 1045, 34) * (~arm) + .22 * bell(ec - 20, 30))                                   # hands on the front, sweat under the belt
    seam(col, h, 26 - ef, zm, (ef < 58), T, L, D, 7.5, 1.0, 41, rows=(1.6,)); seam(col, h, ef - 3.4, zm, ef < 14, T, L, D, 60, .5, 42, rows=(0,))
    for s_, sx in (('l', 1), ('r', -1)):                                       # armholes
        a, e = A['upperarm_' + s_], A['lowerarm_' + s_]; u = nrm(e - a); p0 = a + u * .006; w = P - p0; ax = nrm(np.cross(u, [0, 0, 1.])); ay = np.cross(u, ax); seam(col, h, (w @ u) * 1000, np.arctan2(w @ ay, w @ ax) * 95, (np.linalg.norm(P - a, axis=1) < .17) & (x * sx > .07), T, L, D, 8, 1.25, 43)
    seam(col, h, 1414 + 10 * np.cos(x * 14) - zm, xm, (y > .055) & (np.abs(x) < .19) & (z > 1.36), T, L, D, 8, 1.0, 45); seam(col, h, xm, zm, (y > .06) & (z < 1.418) & (z > .925), T, L, D, 7, 1.0, 46)
    for sx in (1, -1): seam(col, h, (ym - 18) * sx, zm, (x * sx > .10) & ~arm & (z < 1.36), T, L, D, 7, 1.0, 47)
    a, e, q = A['lowerarm_l'], A['hand_l'], A['upperarm_l']
    for p0, p1, lim in ((q, a, -.02), (a, e, 0)): u = nrm(p1 - p0); w = P - p0; t = w @ u; dn = nrm(np.array([0, .75, -.65]) - u * (u @ np.array([0, .75, -.65]))); sd = np.cross(u, dn); Lk = np.linalg.norm(p1 - p0); seam(col, h, (w @ sd) * 1000, t * 1000, (x > .20) & (w @ dn > .01) & (t > lim) & (t <= Lk + (.03 if lim else 1)), T, L, D, 7, .9, 48)
    seam(col, h, ec - 15, np.arctan2(z - 1.16, y - .03) * 50, ec < 40, T, L, D, 6, 1.2, 49, rows=(1.5,)); col, h = fray(c, col, h, et, 'C2B08B', 6.0)
    wear = ss(F(P, 300, 3, 51) + .5 * F(P, 40, 4, 52), .25, .6); col = mix(col, L, .22 * wear); oil = ss(F(P, 85, 5, 53) + .30 * F(P, 12, 4, 54), .20, .40); col = col * (1 - .26 * oil)[:, None]; r = r - .16 * oil          # grease and old spills
    sh = ss(z, 1.33, 1.50) * ss(c.N[:, 2], .1, .7); col = mix(col, S('BDAF92'), .30 * sh * (.7 + F(P, 70, 4, 55)))                                                  # shoulders bleached by the sun
    dk = np.clip((1 - ss(ec, 0, 75)) * (.55 + F(P, 28, 4, 56)) + .8 * (1 - ss(ef, 0, 30)) * (z > 1.0) * (.35 + F(P, 35, 4, 57)), 0, 1); col = mix(col, S('4A3A27'), .50 * dk); return col, r, me, h


def panelbox(c, w, hh, col, h, T, L, D, dbl=True, seed=61):
    """Stitching round a pocket or flap lying on the coat: from its own middle."""
    m = (c.aux.lo + c.aux.hi) / 2; o = nrm(np.array([m[0], m[1] - .012, 0])); sd = np.array([-o[1], o[0], 0]); q = c.P - m; a, b = (q @ sd) * 1000, q[:, 2] * 1000; e = np.minimum(w / 2 - np.abs(a), hh / 2 - np.abs(b)); s = np.where(w / 2 - np.abs(a) < hh / 2 - np.abs(b), b, a); seam(col, h, e - 2.2, s, (e < 24), T, L, D, 60, .8, seed, rows=(0, 5.5) if dbl else (0,)); return e


def coat2(c):
    col, r, me, h = cloth(c, '776345', 'AF9B79', '35281A', low=(.84, .56), mud=.38, dust=.30, blot=.16); L, D, T = S('B09A77'), S('3A2B1A'), S('AE9B75')
    if c.name == 'pocket': panelbox(c, 128, 142, col, h, T, L, D); m = c.aux.hi[2]; col = mix(col, GRIME, .45 * ss(c.P[:, 2], m - .075, m - .02) * (.6 + F(c.P, 30, 4, 62)))
    else: e = away(c.aux.all, c.P); seam(col, h, e - 2.6, c.sy * 1000 + c.sx * 1000, e < 22, T, L, D, 60, .9, 63, rows=(0, 5)); col = mix(col, L, .55 * (1 - ss(e, 0, 2.4))); col = mix(col, GRIME, .26 * bell(c.sx * 1000 - 10, 14) * bell(c.sy * 1000, 30))
    return col, r, me, h


def patch(c, base, light, dark):
    col, r, me, h = cloth(c, base, light, dark, low=(.86, .50), mud=.30, dust=.40); s, t = c.sx * 1000, c.sy * 1000; g = .5 + .5 * np.sin(s * 2 * np.pi / 3.2) * np.sin(t * 2 * np.pi / 3.2); col = col * (.90 + .16 * g)[:, None]; return col, r, me, h + .10 * g + .5


def thread(c, base='CBB98F'): col = full(c, base) * (.85 + .35 * F(c.P, 2.5, 2, 71))[:, None]; col = mix(col, GRIME, .30 * (1 - ss(c.nook, .3, .9))); return col, np.full(c.n, .85, np.float32), np.zeros(c.n, np.float32), np.full(c.n, .5, np.float32)


def shirt(c):
    P = c.P; x, y, z = P.T; col, r, me, h = cloth(c, '83785F', 'AA9E84', '40372A', bleach=.16, low=(.95, .80), mud=.1, dust=.16, blot=.10); T, L, D = S('8A7E66'), S('C9BFA6'), S('463C2C')
    if c.name == 'shirt':
        col = mix(col, S('6E5B40'), .55 * ss(z, 1.38, 1.52) * (np.abs(x) < .16) + .30 * ss(np.abs(x), .30, .40) * (.7 + F(P, 50, 4, 81))); f = (y < .02) & (z > .98) & (np.abs(x) < .1)
        for sx in (-1, 1): seam(col, h, sx * x * 1000 - 13, z * 1000, f, T, L, D, 60, .7, 82, rows=(0, 3))
        for zb in (1.335, 1.262, 1.186, 1.110): d = np.hypot(x, z - zb) * 1000; k = f & (d < 9); q = 1 - ss(d, 5.2, 5.9); hole = ss(np.minimum(np.hypot(x * 1000 - 1.4, (z - zb) * 1000), np.hypot(x * 1000 + 1.4, (z - zb) * 1000)), .95, .55); b_ = np.repeat(S('4A3A28')[None], k.sum(), 0) * (1 + .25 * F(P[k], 6, 2, 83))[:, None]; col[k] = col[k] + (mix(b_, GRIME, hole[k]) - col[k]) * q[k][:, None]; r[k] = r[k] + (.45 - r[k]) * q[k]; h[k] += q[k] * (.9 + .3 * bell(d[k] - 4.6, .7) - .6 * hole[k]) - .3 * bell(d[k] - 6.4, 1.0)
        g = away(c.aux.all, P); col, h = fray(c, col, h, np.where(x > .3, g, 99.0), 'D8CEB6', 4.0)
    return col, r, me, h


def pants(c):
    P = c.P; x, y, z = P.T; col, r, me, h = cloth(c, '463D34', '7C6F5D', '1C1712', bleach=.10, low=(.52, .20), mud=.20, dust=.30, blot=.17); T, L, D = S('8F8168'), S('93846D'), S('1D1711'); A = FIT
    for s_, sx in (('l', 1), ('r', -1)):
        hp, kn, an = A['thigh_' + s_], A['calf_' + s_], A['foot_' + s_]; cy = np.interp(z, [an[2], kn[2], hp[2]], [an[1], kn[1], hp[1]]); cx = np.interp(z, [an[2], kn[2], hp[2]], [an[0], kn[0], hp[0]]); m = x * sx > 0; seam(col, h, (y - cy) * 1000 * sx, z * 1000, m & ((x - cx) * sx > 0), T, L, D, 8, 1.2, 91); seam(col, h, (y - cy - .01) * -1000 * sx, z * 1000, m & ((x - cx) * sx < 0) & (z < .86), T, L, D, 7, 1.0, 92); kz = bell(z - kn[2], .075) * bell(x - kn[0], .06) * (y < cy); col = mix(col, L, .42 * kz * (.7 + F(P, 18, 4, 93)))
    seam(col, h, x * 1000, z * 1000, (np.abs(x) < .03) & (z > .82), T, L, D, 7, 1.0, 94); return col, r, me, h


def scarf(c):
    P = c.P; sm, tm = (np.arctan2(c.sy, c.sx) / (2 * np.pi) % 1 * 900).astype(np.float32), c.lx * 1000; e = np.minimum(tm, 420 - tm)              # along and across the cloth itself
    col, r, me, h = cloth(c, '673C2B', '997058', '2C150E', bleach=.15, low=(.2, .1), mud=0, dust=.22, blot=.16, fold=1.15, fibre=.07)
    ch = np.maximum(ss(np.abs((sm / 15) % 1 - .5), .40, .46), ss(np.abs((tm / 15) % 1 - .5), .40, .46)); di = ss(np.abs((sm / 7.5) % 1 - .5) + np.abs((tm / 7.5) % 1 - .5), .30, .18); wv = F(P, 25, 3, 101); col = mix(col, S('4A1F14'), .22 * ch * (.8 + .5 * wv)); col = mix(col, S('B98D69'), .10 * di * (.6 + .8 * wv))
    for a, b, k_, q in ((16, 24, 'C9A57E', .55), (28, 31, '2F1A14', .62), (35, 38, 'C9A57E', .42)): col = mix(col, S(k_), q * ss(e, a - .5, a + .5) * (1 - ss(e, b - .5, b + .5)) * (.75 + .6 * wv))
    seam(col, h, e - 3.2, sm + tm, e < 12, S('C79A78'), S('C79A78'), S('3E1B10'), 60, .8, 102, rows=(0,), gap=5.0); col, h = fray(c, col, h, e, 'CFA98A', 3.0, 103); return col, r, me, h + .10 * ch


def band(c, base, light, dark, dust=.32, weave=1.5):
    """Rag, tape, gauze: wound strips with st along and across."""
    col, r, me, h = cloth(c, base, light, dark, low=(.44, .24), mud=.45, dust=dust, blot=.18, bleach=.12); s, a = c.sx * 1000, c.sy * 1000; hw = np.maximum(c.wid * 500, 1); e = hw - np.abs(a); g = np.sin(s * 2 * np.pi / weave) * np.sin(a * 2 * np.pi / weave); col = col * (1 + .07 * g)[:, None]; w = 1 - ss(e, .3, 3.2 + 1.5 * F(c.P, 12, 3, 111)); q = F(np.stack([s / 1000, a / 1000 * .2, 0 * s], 1), 1.3, 2, 112); col = mix(col, S(light) * 1.05, w * (.5 + .7 * q)); col = mix(col, S(dark), .5 * bell(e + .2, .8)); wr = F(np.stack([s / 1000 * .25, a / 1000, 0 * s], 1), 7, 3, 113); col = col * (1 + .16 * wr)[:, None]; st = F(c.P, 42, 4, 114); col = mix(col, S('6B4C30'), .55 * ss(st, .22, .55)); return col, r, me, h + .10 * g + .30 * wr + .2 * w * q


def leather(c, base, light, dark, rough=.56, wear=1.0, dust=.22, grain=1.5, low=(.40, .12)):
    P, N = c.P, c.N; a, b, g = F(P, 90, 4, 121), F(P, 26, 5, 122), F(P, 5, 3, 123); f1, f2, idc = cells(P, grain, 124); gr = ss(f2 - f1, .02, .30); col = full(c, base) * (1 + .22 * a + .20 * b + .06 * g)[:, None]; col = col * (.84 + .18 * gr)[:, None]; k = c.curv
    ed = ss(k, 40, 380) * wear; nick = ss(F(P, 7, 4, 125) + .5 * b, -.10, .35); col = mix(col, S(light), ed * nick * .85 + .16 * wear * ss(b + .5 * a, .15, .5)); col = mix(col, S(dark), .80 * (1 - ss(c.nook, .25, .92)) + .40 * ss(-k, 30, 300)); scr = F(P, (26, 2.2, 26), 3, 126, ridge=True); sc = ss(scr, .66, .92) * ss(a + b, .0, .5); col = mix(col, S(light), .45 * sc * wear); cr = ss(F(P, 11, 4, 127, ridge=True), .62, .90) * ss(b, .0, .5); col = mix(col, S(dark), .5 * cr)
    up = np.clip(N[:, 2], 0, 1); lo = ss(P[:, 2] + .03 * a, low[0], low[1]); du = np.clip(dust * (.75 * lo * (.7 + .5 * b + .25 * g) + .55 * up * (.35 + .9 * a + .2 * g) + .30 * (1 - ss(c.nook, .5, .95))), 0, .85); col = mix(col, SAND, du); r = np.clip(rough + .12 * b + .16 * ed * nick + .28 * du - .10 * ss(a, .2, .6), .28, 1); return col, r, np.zeros(c.n, np.float32), (.055 * gr - .20 * cr - .10 * sc + .10 * b * .5).astype(np.float32)


def strapleather(c, base='4A2E1B', light='9A7048', dark='1A0F08', stitch=None):
    col, r, me, h = leather(c, base, light, dark); s, a = c.sx * 1000, c.sy * 1000; hw = c.wid * 500
    if hw.max() < 1: return col, r, me, h
    e = hw - np.abs(a); stitch = hw > 15 if stitch is None else np.full(c.n, stitch); col = mix(col, S(dark), .45 * bell(e, 1.4)); col = mix(col, S(light), .30 * bell(e - 2.4, 1.0) * ss(F(c.P, 14, 3, 131), -.2, .4)); k = e - 3.8; p = (s / 4.2) % 1; on = ss(p, .08, .2) * (1 - ss(p, .72, .88)); t = bell(k, .55) * on * stitch; col = mix(col, S('B89C6C'), .85 * t); h = h - .25 * bell(k, 1.0) * stitch + .34 * t; w = F(np.stack([s / 1000, a / 1000 * .12, 0 * s], 1), 9, 3, 132); bend = ss(w, .22, .5); h = h - .16 * bend; col = mix(col, S(light), .16 * bend); return col, r, me, h


def webbing(c, base='56503D', light='928A6D', dark='1F1C14'):
    col, r, me, h = cloth(c, base, light, dark, low=(.35, .1), mud=.3, dust=.34, bleach=.25, blot=.12); s, a = c.sx * 1000, c.sy * 1000; hw = c.wid * 500; e = hw - np.abs(a); rib = np.cos(a * 2 * np.pi / 2.4); x = np.sin(s * 2 * np.pi / 1.7 + np.pi * (np.floor(a / 2.4) % 2)); g = .5 * rib + .35 * x; m = hw > 1; col = col * (1 + .11 * g * m)[:, None]; col = mix(col, S(light), .42 * bell(e, 1.3) * m * ss(F(c.P, 9, 3, 141), -.3, .3)); return col, r, me, h + .17 * g * m


def canvas(c, base='675F45', light='A0967A', dark='28241A', fade=None):
    P = c.P; z = P[:, 2]; col, r, me, h = cloth(c, base, light, dark, low=(1.22, 1.00) if c.name in ('bag', 'pocket', 'flask_pocket') else (.6, .3), mud=.34, dust=.36, bleach=.42, blot=.15); T, L, D = S('A79C78'), S(light), S(dark)
    if c.name in ('lid', 'mag1_flap', 'mag2_flap', 'hip_flap', 'pocket_flap'): e = away(c.aux.all, P); seam(col, h, e - 3.5, (c.sx + c.sy) * 1000, e < 18, T, L, D, 60, 1.0, 151, rows=(0,)); col = mix(col, L, .5 * (1 - ss(e, 0, 2.0)))
    if c.name.startswith('pad_'):
        s, a = c.sx * 1000, c.sy * 1000; hw = c.wid * 500; e = hw - np.abs(a); seam(col, h, e - 5.5, s, e < 22, T, L, D, 60, 1.3, 152, rows=(0,)); q = (s / 34) % 1; col = mix(col, D, .30 * bell((q - .5) * 34, 1.6) * (e > 6)); h = h - .8 * bell((q - .5) * 34, 1.8) * ss(e, 5, 9)
    if c.name == 'bag': seam(col, h, (c.ly + .108) * 1000, c.lx * 1000, c.N[:, 1] > .1, T, L, D, 8, 1.1, 153)
    return col, r, me, h


def metal(c, base='85827B', rough=.40, rust=.35, scratch=1.0, dust=.18, dark='2A2723'):
    P, N = c.P, c.N; a, b, g = F(P, 60, 4, 161), F(P, 14, 5, 162), F(P, 3, 3, 163); col = full(c, base) * (1 + .10 * a + .10 * b)[:, None]; sc = ss(F(P, (40, 1.3, 40), 3, 164, ridge=True), .74, .95) * ss(b, -.1, .4) + .8 * ss(F(P, (1.2, 30, 30), 3, 165, ridge=True), .78, .96) * ss(a, -.1, .4); nook = 1 - ss(c.nook, .35, .95); ru = np.clip(rust * (1.15 * ss(b + .6 * a + .25 * g, .12, .50) + .9 * nook), 0, 1); rc = mix(np.repeat(S('6B3617')[None], c.n, 0), S('A05A25'), .5 + 1.2 * g + .6 * b); rc = mix(rc, S('2E1A10'), ss(-b, .1, .5)); col = mix(col, S(dark), .55 * nook + .25 * ss(-c.curv, 60, 500)); col = mix(col, rc, ru); col = mix(col, S('B9B6AE'), scratch * .55 * np.clip(sc, 0, 1) * (1 - ru) + .5 * ss(c.curv, 150, 700) * (1 - ru * .6)); du = np.clip(dust * (np.clip(N[:, 2], 0, 1) * (.4 + a + .5 * b) + .7 * nook), 0, .8); col = mix(col, SAND, du); r = np.clip(rough + .10 * b + .42 * ru + .30 * du - .08 * ss(c.curv, 150, 700), .18, 1); m = np.clip(1 - ru * 1.05 - du * .9, 0, 1); return col, r, m, (-.05 * np.clip(sc, 0, 1) + .14 * ru * (g + b) + .03 * b).astype(np.float32)


def painted(c, paint_, primer='7A3A22', chip=.5, rough=.48, stripes=False, sign=None, dust=.24, sun=.25, bare=.45, lot=0.0):
    """Paint over primer over steel: chipped at every edge, scratched, rust creeping out of the chips."""
    P = c.P; a, b, g, w = F(P, 80, 4, 171), F(P, 17, 5, 172), F(P, 4, 4, 173), F(P, 34, 5, 174); e = away(c.aux.all, P) if c.aux.all is not None else np.full(c.n, 60.0, np.float32); ed = np.maximum(1.15 - ss(e, 0, 11 + 10 * b), ss(c.curv, 60, 500)); ch = chip * 1.5 * ed + .85 * w + .38 * g - .46 + lot + .55 * chip * ss(c.curv, 40, 260); lost = ss(ch, .185, .265); prim = ss(ch, .085, .165) * (1 - lost); rim_ = bell(ch - .10, .02)
    col = full(c, paint_) * (1 + .13 * a + .08 * b)[:, None]; col = mix(col, S('D9B85E') if stripes else S('A9AB95'), sun * np.clip(c.N[:, 2], 0, 1) * (.6 + a)); s, t = c.sx * 1000, c.sy * 1000
    if stripes: q = ((s * .75 + t * .75) / 34) % 1; bl = ss(np.abs(q - .5), .235, .255) * ss(s, 22, 24); wr = ss(F(P, 22, 5, 175) + .3 * g, .05, .32); col = mix(col, S('1E1B17'), bl * (1 - .85 * wr))
    if sign is not None: k = sign(s, t) * (1 - .8 * ss(F(P, 16, 5, 176) + .3 * g, .06, .34)); col = mix(col, S('1C1916'), .92 * k)
    st, sr, sm, sh = metal(c, '7B7872', .46, 1.0 - bare, 1.0, 0.0); sc = ss(F(P, (60, 1.5, 60), 3, 177, ridge=True), .80, .95) * ss(b + a, .05, .5); lost = np.clip(np.maximum(lost, .8 * sc), 0, 1); col = mix(col, S(primer), prim); col = col + (st - col) * lost[:, None]; run = ss(F(P, (12, 12, 90), 4, 178) + .8 * (ch - .1), .10, .5); col = mix(col, S('6A3818'), .50 * run * (1 - lost)); col = mix(col, GRIME, .55 * (1 - ss(c.nook, .3, .93)) + .22 * ss(-b, .1, .6)); up = np.clip(c.N[:, 2], 0, 1); du = np.clip(dust * (up * (.35 + .9 * a + .6 * b) + .5 * (1 - ss(c.nook, .5, .95))), 0, .7); col = mix(col, SAND, du)
    r = np.clip((rough + .12 * b + .10 * a) * (1 - lost) + sr * lost + .25 * du + .15 * run, .2, 1); return col, r, np.clip(sm * lost - du, 0, 1), (.0 + .13 * (1 - np.maximum(lost, .6 * prim)) + sh * lost + .05 * rim_ + .03 * b).astype(np.float32)


_sign = {}
def stencil(text, size, x0, y0, rot=0):
    """Letters cut from a sign or a truck, on the plate's own millimetres."""
    def f(s, t):
        if text not in _sign:
            from PIL import Image, ImageDraw, ImageFont; k = 6; im = Image.new('L', (900, 420), 0); d = ImageDraw.Draw(im); ft = ImageFont.truetype('/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf', int(size * k)); d.text((450, 210), text, fill=255, font=ft, anchor='mm'); bx = im.getbbox(); a = np.asarray(im).astype(np.float32) / 255
            for x in np.linspace(bx[0], bx[2], len(text) * 2 + 1)[1::2]: a[:, int(x) - 5:int(x) + 5] = 0                                                  # the stencil's bridges
            _sign[text] = a
        a = _sign[text]; ct, st = np.cos(rot), np.sin(rot); u, v = t - x0, s - y0; X = np.clip((u * ct + v * st) * 6 + 450, 0, 899).astype(int); Y = np.clip((-u * st + v * ct) * 6 + 210, 0, 419).astype(int); return a[Y, X]
    return f


def scrap(c):
    f1, f2, idc = cells(c.P, 11, 181); col, r, m, h = metal(c, '8E8C86', .42, .42, 1.3, .26); col = col * (.86 + .28 * idc)[:, None]; r = np.clip(r + .12 * (idc - .5), .2, 1)
    if c.name == 'knee_plate': return painted(c, '8F6A16', chip=.72, rough=.52, sun=.35, bare=.55, dust=.34, lot=.16)          # cut from the same machine as his shoulder
    return col, r, m, h


def rust(c):
    P = c.P; a, b, g = F(P, 70, 4, 191), F(P, 15, 5, 192), F(P, 3.2, 4, 193); f1, f2, _ = cells(P, 3.4, 194); pit = ss(f1, .34, .12) * ss(b, -.1, .3); col = mix(np.repeat(S('6E3516')[None], c.n, 0), S('9A5523'), .5 + 1.1 * b + .6 * g); col = mix(col, S('3A1E10'), .85 * ss(-a - .5 * b, .05, .5) + .6 * pit); col = mix(col, S('B9713A'), .5 * ss(g + b, .3, .7)); st, sr, sm, sh = metal(c, '74716B', .45, .2, 1.0, 0); e = away(c.aux.all, P); k = np.clip(ss(F(P, (50, 1.6, 50), 3, 195, ridge=True), .80, .95) * ss(b, -.1, .4) + .75 * ss(c.curv, 160, 650) + .5 * (1 - ss(e, 0, 3)) * ss(b, -.2, .3), 0, 1) * .85; col = col + (st - col) * k[:, None]; col = mix(col, GRIME, .5 * (1 - ss(c.nook, .3, .93))); up = np.clip(c.N[:, 2], 0, 1); du = np.clip(.22 * up * (.4 + a + .5 * b), 0, .6); col = mix(col, SAND, du); return col, np.clip(.86 + .08 * g - .36 * k, .3, 1), np.clip(k * .9 - du, 0, 1), (.10 * b + .13 * g - .30 * pit).astype(np.float32)


def tyre(c):
    """A strip of old tyre: blocks and zigzag grooves."""
    s, t = c.sx * 1000, c.sy * 1000; P = c.P; z_ = 3.2 * (2 * np.abs((t / 17) % 1 - .5) * 2 - 1); g1 = np.minimum(np.abs(s - 13 - z_), np.abs(s + 13 + z_)); u = (t / 13.5 + np.where(np.abs(s) < 13, .5, 0)) % 1; g2 = np.abs(u - .5) * 13.5 + np.where(np.abs(s) < 11, 0, 0); q = np.minimum(g1 - 1.5, np.abs(g2) - 1.1); top = ss(q, -.2, .8); b, g = F(P, 14, 4, 201), F(P, 3, 3, 202); inner = c.L @ np.array([0, 0, 0]) if False else None; col = full(c, '2A2826') * (1 + .25 * b + .15 * g)[:, None]; col = mix(col, S('55504A'), .45 * top * ss(b, -.1, .5) + .3 * ss(c.curv, 100, 500)); col = mix(col, S('8A7350'), .62 * (1 - top) * (.6 + .8 * b) + .20 * np.clip(c.N[:, 2], 0, 1)); return col, np.clip(.86 + .08 * b, .5, 1), np.zeros(c.n, np.float32), (1.5 * top + .06 * g).astype(np.float32)


def sole(c):
    """A lug sole after a long walk: dust worked into all of it, packed in the grooves, rubbed dark where it meets the ground."""
    P = c.P; a, b, g = F(P, 45, 3, 213), F(P, 9, 4, 211), F(P, 2.5, 3, 212); col = full(c, '3B332A') * (1 + .12 * a + .10 * b + .10 * g)[:, None]; col = mix(col, S('6A5F4F'), .35 * ss(c.curv, 60, 420)); down = ss(-c.N[:, 2], .55, .9); col = mix(col, SAND, np.clip(.42 * (1 - ss(c.nook, .35, .95)) + (.34 + .10 * a + .08 * b) * (1 - .45 * down * ss(c.nook, .5, .9)), 0, .75)); return col, np.clip(.86 + .06 * b - .10 * down, .5, 1), np.zeros(c.n, np.float32), (.06 * g + .03 * b).astype(np.float32)


def rubber(c):
    if c.name.startswith('sole'): return sole(c)
    P = c.P; b, g = F(P, 16, 4, 211), F(P, 3, 3, 212); col = full(c, '24221F') * (1 + .25 * b + .12 * g)[:, None]; col = mix(col, S('5A544A'), .50 * ss(c.curv, 60, 420) * ss(b, -.3, .3)); lo = ss(P[:, 2], .10, .0); col = mix(col, SAND, np.clip(.50 * (1 - ss(c.nook, .35, .95)) + .5 * lo * (.6 + b) + .20 * np.clip(c.N[:, 2], 0, 1), 0, .8)); return col, np.clip(.80 + .1 * b, .4, 1), np.zeros(c.n, np.float32), (.05 * g).astype(np.float32)


def boot(c):
    col, r, me, h = leather(c, '4A2F1C', '8E6A48', '170E08', .52, 1.1, .20, 1.3, (.16, .02)); P = c.P; z = P[:, 2]; a, b = F(P, 50, 4, 221), F(P, 12, 4, 222); toe = ss(P[:, 1], -.06, -.13) * ss(z, .12, .05); col = mix(col, S('8D7357'), .42 * toe * ss(b + a, -.1, .5)); col = mix(col, SAND, .34 * ss(z + .025 * a, .085, .025) * (.7 + .5 * b)); r = np.clip(r + .15 * toe + .12 * ss(z, .13, .03), .3, 1)
    if c.name.startswith('facing') or c.name.startswith('collar'): col = col * .85
    return col, r, me, h


def rope(c, base='8F7850', light='C0A878', dark='4A3A22', pitch=7.0):
    P = c.P; a, b, g = F(P, 60, 4, 231), F(P, 12, 4, 232), F(P, 1.3, 2, 233); col = full(c, base) * (1 + .15 * a + .20 * b + .35 * g)[:, None]; tw = np.sin((P @ np.array([.7, .5, 1.0]) * 1000 / pitch) * 2 * np.pi + 5 * np.sin(np.arctan2(c.N[:, 1], c.N[:, 0]))); col = col * (1 + .18 * tw)[:, None]; col = mix(col, S(dark), .75 * (1 - ss(c.nook, .3, .95)) + .3 * ss(-tw, .3, 1)); col = mix(col, S(light), .3 * np.clip(c.N[:, 2], 0, 1)); return col, np.full(c.n, .92, np.float32), np.zeros(c.n, np.float32), (.28 * tw + .15 * g).astype(np.float32)


def blanket(c):
    """A striped wool blanket: bands along its length, as they weave them here."""
    x = c.lx * 1000; w = 1.2 * F(c.P, 20, 3, 241); q = np.abs(x + w); col, r, me, h = cloth(c, '8C4A30', 'B47A58', '3A1C12', low=(1.0, .9), mud=.2, dust=.25, blot=.12, fibre=.10)
    for a, b, k in ((0, 9, 'CDBB95'), (9, 13, '2B1D17'), (28, 34, '2B1D17'), (36, 40, 'CDBB95'), (42, 48, '2B1D17'), (66, 86, 'CDBB95'), (70, 73, '7A2E1C'), (79, 82, '7A2E1C'), (120, 126, '2B1D17'), (129, 133, 'CDBB95'), (136, 142, '2B1D17'), (160, 180, 'B08B4E'), (166, 174, '2B1D17')): col = mix(col, S(k) * 1.0, .88 * ss(q, a - .6, a + .6) * (1 - ss(q, b - .6, b + .6)))
    g = np.sin(x * 2 * np.pi / 3.0); f = F(c.P, 2.4, 3, 242); col = col * (1 + .08 * g + .16 * f)[:, None]; col = mix(col, GRIME, .45 * (1 - ss(c.nook, .3, .95))); return col, r, me, h + .16 * g + .22 * f


def felt(c): col, r, me, h = cloth(c, '5B5646', '8D876F', '23211A', blot=.18, dust=.4, fibre=.12); f = F(c.P, 2.0, 3, 251); return col * (1 + .16 * f)[:, None], r, me, h + .15 * f


def lens(c):
    P = c.P; b, g = F(P, 9, 4, 261), F(P, 40, 3, 262); col = full(c, '7A3E08') * (1 + .2 * g)[:, None]; r_ = np.zeros(c.n, np.float32); sc = ss(F(P, (12, .5, 12), 2, 263, ridge=True), .86, .97); du = np.clip(.30 * (1 - ss(c.nook, .4, .98)) + .16 * ss(b, -.1, .6) + .4 * sc, 0, .8); col = mix(col, SAND, du * .7); return col, np.clip(.07 + .55 * du, .05, .8), np.full(c.n, .55, np.float32) * (1 - du), (-.02 * sc).astype(np.float32)


def solar(c):
    x, y = c.lx * 1000, c.ly * 1000; u, v = (x + 97) / 32.3, (y + 57) / 28.5; e = np.minimum(np.minimum(u % 1, 1 - u % 1) * 32.3, np.minimum(v % 1, 1 - v % 1) * 28.5); iu = np.floor(u) + 7 * np.floor(v); col = full(c, '101A33') * (.8 + .5 * ((iu * .618) % 1))[:, None]; f1, f2, idc = cells(c.P, 5, 271); col = col * (.8 + .45 * idc)[:, None]; bus = np.minimum(np.abs((u % 1) * 32.3 - 10.7), np.abs((u % 1) * 32.3 - 21.5)); fin = ss(np.abs(((v % 1) * 28.5 / 2.0) % 1 - .5), .40, .47); col = mix(col, S('8C929A'), .22 * fin + .85 * (1 - ss(bus, .5, .9))); col = mix(col, S('B9BCBE'), .8 * (1 - ss(e, .5, 1.0))); f1, f2, _ = cells(c.P + .004 * F(c.P, 30, 3, 272)[:, None], 70, 273); ck = (1 - ss(f2 - f1, .004, .016)) * ss(x + .6 * y, 8, 24); col = mix(col, S('C9CCCB'), .7 * ck); b = F(c.P, 45, 5, 274); du = np.clip(.18 + .55 * ss(b, -.05, .6) + .5 * (1 - ss(np.minimum(97 - np.abs(x), 57 - np.abs(y)), 2, 16)), 0, .85); col = mix(col, SAND, du * .75); return col, np.clip(.12 + .6 * du, .08, 1), np.zeros(c.n, np.float32), (-.05 * ck).astype(np.float32)


def flask(c):
    """A steel bottle, painted army green up to its neck."""
    col, r, m, h = metal(c, '9A9893', .36, .10, 1.6, .20); pc, pr, pm, ph = painted(c, '4E523A', chip=.62, rough=.55, sun=.15, bare=.85, dust=.30, lot=.10); q = 1 - ss(c.ly * 1000 + 1.5 * F(c.P, 9, 3, 281), 50, 53); return col + (pc - col) * q[:, None], r + (pr - r) * q, m + (pm - m) * q, h + (ph - h) * q


RECIPE = dict(Coat=coat, Coat2=coat2, Patch=lambda c: patch(c, '6E4A34', '9C7558', '2A1A12'), Patch2=lambda c: patch(c, '585643', '8C8A70', '232218'), Patch3=lambda c: patch(c, '716346', 'A59773', '30291B'), Thread=thread, Shirt=shirt, Pants=pants, Scarf=scarf, Rag=lambda c: band(c, '7A6C53', 'A59676', '332B1E', .38), Rag2=lambda c: band(c, '857A63', 'AFA389', '3A3226', .28), Tape=lambda c: band(c, '877D6B', 'B0A692', '332C22', .26, 1.2), Glove=lambda c: leather(c, '3E2C1F', '86664A', '140D08', .60, 1.1, .22, 1.2), Leather=strapleather, Leather2=lambda c: strapleather(c, '3A2316', '86603C', '120A06'), Webbing=webbing, Canvas=canvas, Canvas2=lambda c: canvas(c, '5A5340', '938A6E', '211E17'), Steel=metal, Brass=lambda c: metal(c, '8A6A38', .42, .12, .8, .2, '2A1D0E'), Metal=lambda c: metal(c, '8A6A38', .45, .15, .8, .3, '2A1D0E'), Cord=lambda c: rope(c, '85704C', 'B79F72', '3E311E', 4.0), Rope=rope, Felt=felt, Rust=rust, Scrap=scrap, Tyre=tyre, Rubber=rubber, Frame=lambda c: painted(c, '53563C', chip=.42, rough=.5, sun=.2), Yellow=lambda c: painted(c, 'B9850F', chip=.62, rough=.46, stripes=c.name == 'arm0', sign=stencil('RIM 22', 26, 4, -14, .06) if c.name == 'arm0' else None, sun=.4), Lens=lens, Solar=solar, Cable=lambda c: rubber(c), Blanket=blanket, Flask=flask, Horn=lambda c: leather(c, '2C1E14', '6E5236', '0E0805', .38, .8, .15, 6.0), Boot=boot, Lace=lambda c: webbing(c, '2E261D', '6B5E48', '100C08'))

# how much of the fine weave the game lays over it up close
WEAVE = dict(Coat=1, Coat2=1, Patch=1, Patch2=1, Patch3=1, Shirt=.75, Pants=.85, Scarf=.95, Rag=1, Rag2=1, Tape=.8, Canvas=1, Canvas2=1, Webbing=.35, Blanket=.9, Felt=.45, Lace=.3)


def paint(c):
    out = (np.zeros((c.n, 3), np.float32), np.zeros(c.n, np.float32), np.zeros(c.n, np.float32), np.zeros(c.n, np.float32))
    for k, nm in enumerate(c.names):
        m = np.nonzero(c.mat == k)[0]
        if not len(m): continue
        q = NS(**{a: (b[m] if isinstance(b, np.ndarray) and len(b) == c.n and a not in ('dim',) else b) for a, b in c.__dict__.items()}); q.n = len(m)
        for o, r in zip(out, RECIPE[nm](q)): o[m] = r
    return out

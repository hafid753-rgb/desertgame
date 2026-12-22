"""Hair, beard, brows as cards for the game, lashes as threads, on the fitted head. python3 hair.py -> work/hair.npy, work/hair_a.png"""
import sys, time
from lib import *
import groom as Gm
from groom import nrm, ss, grow, surface
from PIL import Image, ImageDraw
from scipy.ndimage import gaussian_filter as G
from scipy.spatial import cKDTree
t0 = time.time(); f = np.load('work/fit.npy', allow_pickle=True).item(); V = f['V']; J = joints(V); R = reom(); clear(); S = surface(V, R['F'], R['uv'], R['mi']); e = J['eye.L_head']; rng = np.random.default_rng(11)
# ------------------------------------------------------------------ the strands on the cards: 8 of hair, 8 of beard, 8 of brow
N_ = 1024; SS = 4; lum = Image.new('F', (N_ * SS, N_ * SS), 0.0); al = Image.new('L', (N_ * SS, N_ * SS), 0); dl, da = ImageDraw.Draw(lum), ImageDraw.Draw(al); TILE = {}
def strands(box, n, w0, clump, wave, ln, seed, spread=(.10, .90)):
    r = np.random.default_rng(seed); x0, y0, x1, y1 = [v * SS for v in box]; W, H = x1 - x0, y1 - y0; cen = r.uniform(.42, .58); order = r.permutation(n)
    for k in order:
        a = spread[0] + (spread[1] - spread[0]) * (k + r.uniform(.1, .9)) / n; L = r.uniform(*ln); t = np.linspace(0, 1, 26); ph = r.uniform(0, 6.28); x = a + (cen + r.normal(0, .09) - a) * clump * t ** 1.4 + wave * np.sin(ph + t * r.uniform(2.5, 5.5)) * t; y = t * L; sh = r.uniform(.62, 1.30); w = w0 * SS * r.uniform(.75, 1.25)
        for i in range(25): q = (x0 + x[i] * W, y1 - 1 - y[i] * H, x0 + x[i + 1] * W, y1 - 1 - y[i + 1] * H); ww = max(1, int(round(w * (1 - .75 * t[i] ** 2)))); dl.line(q, fill=float(sh * (.55 + .75 * t[i])), width=ww); da.line(q, fill=255, width=ww)
for k in range(8): b = (k * 128, 0, k * 128 + 128, 512); strands(b, 15, 3.6, .62, .075, (.72, .985), k); TILE['hair', k] = b
for k in range(8): b = (k * 64, 512, k * 64 + 64, 768); strands(b, 8, 3.0, .45, .10, (.60, .97), 50 + k); TILE['beard', k] = b
for k in range(8): b = (512 + k * 64, 512, 512 + k * 64 + 64, 768); strands(b, 6, 3.4, .55, .05, (.70, .97), 80 + k); TILE['brow', k] = b
lu = np.asarray(lum.resize((N_, N_), Image.BOX)); a_ = np.asarray(al.resize((N_, N_), Image.BOX)).astype(float) / 255; bl, ba = G(lu, 9), G(a_, 9); colr = np.where(a_ > .02, lu / np.maximum(a_, .02), bl / np.maximum(ba, 1e-3)); colr = np.where(ba > 1e-3, colr, .9); colr = np.clip(colr / 1.7, 0, 1); im = np.stack([colr] * 3 + [a_], -1); Image.fromarray((im * 255).astype(np.uint8), 'RGBA').save('work/hair_a.png')


def cards(P, Nn, D, L, up, width, tile, rng, seg=4, sag=0.0, bend=1.6, stray=.2, tone=(.05, .036, .028), vary=.3, roll=.5, curl=0.0, lift=0.0, sink=.0010, grey=0.0, press=None, cone=0.0):
    """Cards from roots: D along the skin, up how far they stand off."""
    n = len(P); t = np.linspace(0, 1, seg + 1)[None, :, None]; D = nrm(D + rng.normal(0, stray, D.shape)); D = nrm(D - Nn * (D * Nn).sum(1)[:, None]); L3_ = np.asarray(L)[:, None, None]; upv = np.broadcast_to(up, n)[:, None, None]
    Q = P[:, None] + D[:, None] * L3_ * t + Nn[:, None] * L3_ * upv * (t - .42 * t ** bend) + np.array([0, 0, -1.]) * L3_ * sag * t ** 2 + Nn[:, None] * (lift - sink * (1 - t) ** 2)
    if np.any(curl): ph = rng.uniform(0, 6.283, n)[:, None, None]; B = np.cross(D, Nn)[:, None]; c = np.broadcast_to(curl, n)[:, None, None] * ss(t, 0, .4); f_ = 6.283 * rng.uniform(.5, 1.0, n)[:, None, None] * t; Q = Q + (np.sin(f_ + ph) - np.sin(ph)) * B * c + (np.cos(f_ + ph) - np.cos(ph)) * Nn[:, None] * c * .6
    if press is not None: Q = press(Q)
    T = nrm(np.gradient(Q, axis=1)); r_ = rng.normal(0, roll, n)[:, None, None]; side0 = nrm(np.cross(T, np.broadcast_to(Nn[:, None], T.shape))); up0 = np.cross(side0, T); W = side0 * np.cos(r_) + up0 * np.sin(r_); w = (width * rng.uniform(.8, 1.2, n))[:, None, None] * (1 - cone * t); a, b = Q - W * w / 2, Q + W * w / 2
    Vv = np.stack([a, b], 2).reshape(-1, 3); m = 2 * (seg + 1); base = np.array([[2 * s, 2 * s + 1, 2 * s + 3, 2 * s + 2] for s in range(seg)]); F = (base[None] + (np.arange(n) * m)[:, None, None]).reshape(-1, 4)
    k = rng.integers(0, 8, n); bx = np.array([TILE[tile, i] for i in range(8)], float)[k]; fl = rng.random(n) < .5; u0, u1 = np.where(fl, bx[:, 2] - .5, bx[:, 0] + .5), np.where(fl, bx[:, 0] + .5, bx[:, 2] - .5); tt = np.linspace(0, 1, seg + 1); v = 1 - (bx[:, 3:4] - .5 - tt[None] * (bx[:, 3:4] - bx[:, 1:2] - 1)) / N_; uv = np.stack([np.stack([np.repeat(u0[:, None], seg + 1, 1), np.repeat(u1[:, None], seg + 1, 1)], 2) / N_, np.repeat(v[:, :, None], 2, 2)], -1).reshape(-1, 2)
    c = np.array(tone) * rng.uniform(1 - vary, 1 + vary, n)[:, None]; g = rng.random(n) < grey; c[g] = np.array([.105, .096, .088]) * rng.uniform(.6, 1.1, g.sum())[:, None]; Nq = nrm(np.repeat(Nn[:, None], seg + 1, 1) + T * .35 * t); return dict(V=Vv, F=F, uv=uv, C=np.repeat(c, m, 0), N=np.repeat(Nq.reshape(-1, 3), 2, 0))


# ------------------------------------------------------------------ the goggles' strap and cups press the hair down
g1 = np.load('work/gear1.npy', allow_pickle=True); strap_ = [q for q in g1 if q['part'] == 'gog_strap'][0]['path']; from scipy.ndimage import gaussian_filter1d; sp, sn = strap_[0], strap_[1]; tr = cKDTree(sp); cups = [q['V'] for q in g1 if q['part'] in ('gog_cup', 'gog_pad')]; ct = cKDTree(np.concatenate(cups)); skin_t = cKDTree(S['P'].reshape(-1, 3)); SP, SN = S['P'].reshape(-1, 3), S['N'].reshape(-1, 3)
def press(Q):
    sh = Q.shape; q = Q.reshape(-1, 3); d, i = tr.query(q); z = np.abs(((q - sp[i]) * nrm(np.cross(np.gradient(sp, axis=0)[i], sn[i]))).sum(1)); w = (1 - ss(z, .012, .026)) * (d < .05); ds, j = skin_t.query(q); h = ((q - SP[j]) * SN[j]).sum(1); lim = .0032 + .012 * ss(z, .012, .026); h2 = np.where(h > lim, lim + (h - lim) * .15, h); return (q + SN[j] * ((h2 - h) * w)[:, None]).reshape(sh)


H = {}; M = np.asarray(Image.open(REOM + 'textures/Head_ScalpBeardShadowMask.png').convert('RGB').resize((700, 700))).astype(float) / 255; at = lambda m: (lambda x, y: m[np.clip(np.asarray(y).astype(int), 0, 699), np.clip(np.asarray(x).astype(int), 0, 699)])
# brows
bx, by, bw = [34, 58, 90, 118, 142, 158], [231, 221, 212, 209, 217, 229], [6, 11, 11, 9, 6, 2.0]
def brow(x, y): q = abs(np.asarray(x) - 350); c = np.interp(q, bx, by); w = np.interp(q, bx, bw, 0, 0); m = ss(w - abs(y - c), -1.0, 4.0) * (q > 30) * (q < 158); return m * (1 - .96 * np.exp(-((np.asarray(x) - 234 + (y - 214) * .08) / 3.4) ** 2))
P, N, U, X, Y = grow(S, brow, 62, rng); q = abs(U[:, 0] - 350); sx = np.sign(U[:, 0] - 350); a = np.radians(np.interp(q, [34, 60, 100, 140, 160], [72, 42, 14, -22, -38]) + (U[:, 1] - np.interp(q, bx, by)) * 1.76); D = X * (sx * np.cos(a))[:, None] + Y * np.sin(a)[:, None]
H['brows'] = cards(P, N, D, np.interp(q, [34, 80, 158], [.0068, .0100, .0078]) * rng.uniform(.75, 1.1, len(P)), .14, .0017, 'brow', rng, 2, stray=.14, tone=(.030, .021, .017), vary=.25, roll=.25, sink=.0004, lift=.0002)
H['lashes'] = Gm.groom.__globals__ and None
L = []
from scipy.interpolate import CubicSpline
for s, sx in (('L', 1), ('R', -1)):
    for k, (n, ln, z) in dict(T=(80, .0088, 1), B=(44, .0050, -1)).items():
        pts = np.array([J['lid.%s.%s_head' % (k, s)]] + [J['lid.%s.%s%s_tail' % (k, s, x_)] for x_ in ('', '.001', '.002', '.003')]); pts = pts if abs(pts[0, 0]) > abs(pts[-1, 0]) else pts[::-1]; cs = CubicSpline(np.linspace(0, 1, 5), pts); u = np.sort(rng.uniform(.03, .90, n)); p = cs(u); ey = J['eye.%s_head' % s]; o = nrm(p - ey); d = nrm(o * [1, 1, .25] + np.array([sx * (.75 - 1.1 * u), 0 * u, 0 * u]).T * .55 + [0, 0, .10 * z]); l = ln * (.62 + .45 * np.sin(np.pi * np.clip(1.05 - u, 0, 1))) * rng.uniform(.8, 1.1, n); t = np.linspace(0, 1, 4)[None, :, None]; Q = p[:, None] + d[:, None] * l[:, None, None] * t + np.array([0, 0, z]) * l[:, None, None] * t ** 2 * (.62 if z > 0 else .35); W = nrm(np.cross(np.gradient(Q, axis=1), [0, 0, 1.])); w = .00022 * (1 - .9 * t); Vv = np.stack([Q - W * w / 2, Q + W * w / 2], 2).reshape(-1, 3); F = np.concatenate([np.array([[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2] for i in range(3)]) + 8 * j for j in range(n)]); L.append(dict(V=Vv, F=F, C=np.full((len(Vv), 3), .022), N=np.repeat(d, 8, 0), uv=np.full((len(Vv), 2), .5)))
def join(ps):
    k = 0; o = {x: [] for x in ('V', 'F', 'C', 'N', 'uv')}
    for p in ps: [o[x].append(p[x] + (k if x == 'F' else 0)) for x in o]; k += len(p['V'])
    return {x: np.concatenate(v) for x, v in o.items()}
H['lashes'] = join(L)
# beard: short, boxed
be = G(M[..., 2], 4.0); yy, xx = np.mgrid[0:700, 0:700]; qx = abs(xx - 350.); be = be * ss(yy, 300 + np.interp(qx, [60, 110, 190], [118, 92, 0]), 330 + np.interp(qx, [60, 110, 190], [128, 98, 0])); mo = np.exp(-((yy - (408 + (qx / 80) ** 2 * 20)) / 12.) ** 2) * (qx < 88) * ss(qx, 3, 9); soul = np.exp(-((xx - 350) / 9.) ** 2) * ss(yy, 478, 486); be = np.maximum(np.maximum(G(be * (yy > 470) + be * (qx > 88) * (yy <= 470), 3), mo), soul * .9); be = np.clip(be, 0, 1) * (1 - ss(yy, 548, 566)); beard = at(be)
P, N, U, X, Y = grow(S, beard, 24, rng); q = abs(U[:, 0] - 350); sx = np.sign(U[:, 0] - 350); y = U[:, 1]; mus = ss(y, 432, 418) * ss(q, 95, 80); chin = ss(q, 95, 30) * ss(y, 480, 505); D = -Y + X * (sx * (.95 * mus - .15 * (1 - mus) + .10))[:, None]; ed = beard(U[:, 0], y); L_ = ((.0062 + .0048 * ss(y, 430, 520) + .0050 * chin) * (1 - mus) + .0074 * mus) * (.45 + .55 * ed) * rng.uniform(.65, 1.15, len(P))
H['beard'] = cards(P, N, D, L_, .40 - .16 * mus, .0021, 'beard', rng, 2, sag=.12, stray=.24, tone=(.034, .025, .020), vary=.35, roll=.45, curl=.0004, grey=.06); H['beard_mask'] = be
# hair: a grown-out crop, loose on top, running into short sides
sc_ = G(M[..., 1], 3.5); line_ = 92 - 26 * np.exp(-((qx - 122) / 30.) ** 2) + 14 * (qx / 130) ** 2; sc_ = sc_ * ss(line_ - yy + (qx > 150) * 999, -10, 14); hair = at(sc_); parts = []
for kind, dens, seg in (('under', 9.5, 2), ('top', 7.2, 4)):
    P, N, U, X, Y = grow(S, hair, dens, rng); z = P[:, 2] - e[2]; sd = ss(abs(P[:, 0]), .046, .078); bk = ss(P[:, 1], .085, .165); ht = ss(z, .035, .112); top = np.clip(ht * (1 - .55 * sd) * (1 - .35 * bk) * 1.15, 0, 1) ** 1.1
    if kind == 'top': k = rng.random(len(P)) < ss(top, .06, .45); P, N, U, X, Y, top, z = (q[k] for q in (P, N, U, X, Y, top, z))
    ed = ss(hair(U[:, 0], U[:, 1]), .1, .9); away = nrm(P - np.array([.010, .060, e[2] + .115])); D = away * [.9, .7, .35] * top[:, None] + np.array([.20, .30, .0]) * top[:, None] + np.array([0, .45, -.9]) * (1 - top)[:, None]
    if kind == 'under': L_ = (.0090 + .0060 * top) * (.45 + .55 * ed) * rng.uniform(.7, 1.15, len(P)); parts.append(cards(P, N, D, L_, .22 + .14 * top, .0040, 'hair', rng, seg, stray=.20, tone=(.022, .016, .0135), vary=.25, roll=.22, press=press, grey=.03, sink=.0006))
    else: L_ = (.012 + .0190 * top) * (.45 + .55 * ed) * rng.uniform(.65, 1.15, len(P)); parts.append(cards(P, N, D, L_, .34 + .42 * top, .0050, 'hair', rng, seg, sag=.10, stray=.34, tone=(.026, .019, .016), vary=.35, roll=.55, curl=.0010 + .0030 * top, press=press, grey=.02))
h = join(parts); bad = ct.query(h['V'])[0] < .0035; fb = bad[h['F']].any(1)                                        # nothing through the goggles
card = np.concatenate([np.repeat(np.arange(len(p['V']) // (2 * (s + 1))), s) + o for p, s, o in ((parts[0], 2, 0), (parts[1], 4, 10 ** 6))]); rm = np.isin(card, np.unique(card[fb])); h['F'] = h['F'][~rm]; H['hair'] = h; H['hair_mask'] = sc_
print('DONE hair', {k: len(v['F']) * 2 for k, v in H.items() if isinstance(v, dict)}, 'triangles', round(time.time() - t0), 's'); np.save('work/hair.npy', H, allow_pickle=True)

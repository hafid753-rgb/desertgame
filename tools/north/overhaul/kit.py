"""What North carries and what is sewn on him: field-jacket details, belt,
pouches, shoulder straps, rucksack and bedroll.
python3 kit.py <jacket.npy> <pants.npy> <rig.npy> <out.npy>"""
import os, sys
import numpy as np, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cloth as C
from shapes import *

jf, pf, rigf, out = sys.argv[1:5]
rig = np.load(rigf, allow_pickle=True).item()
JT = lambda n, sx: np.array(rig[n + ('_l' if sx > 0 else '_r')][0])
J, T = np.load(jf, allow_pickle=True).item(), np.load(pf, allow_pickle=True).item()
bpy.ops.wm.read_factory_settings(use_empty=True)
A = lambda *a: np.array(a, float)
SAND, OLIVE, UMBER = (.265, .205, .122), (.150, .146, .082), (.064, .049, .036)
LEATHER, STRAP, BRASS, STEEL, THREAD = (.155, .072, .033), (.095, .050, .027), (.42, .30, .13), (.28, .27, .25), (.21, .165, .10)
parts = []
put = lambda p: (parts.extend(p) if isinstance(p, list) else parts.append(p))


def low_noise(P, scale, seed):
    r = np.random.default_rng(seed); o = 0
    for k in range(6):
        d = nrm(r.normal(size=3)); o = o + np.sin(P @ d * 6.283 / scale * (.6 + .3 * k) + r.uniform(0, 6.28)) / (1 + .3 * k)
    return o / 3.4


def crumple(V, F):
    o = C.obj('tmp', V, F); N = C.norms(o); bpy.data.objects.remove(o); d = np.zeros(len(V))
    for sx in (1, -1):
        a, e, h = JT('upperarm', sx), JT('lowerarm', sx), JT('hand', sx); u, v = nrm(e - a), nrm(h - e); m = V[:, 0] * sx > .20
        t = np.where((V - e) @ (u + v) < 0, (V - e) @ u, (V - e) @ v); c = nrm(np.cross(u, v)); q = (V - e) @ c; b = (V - e) @ nrm(np.cross(u, c))
        for k, (f, p, tilt) in enumerate(((.034, .0, .5), (.047, 2.0, -.7), (.027, 4.0, .25))):
            ph = (t + tilt * q + .25 * b + .010 * low_noise(V, .11, 20 + k)) / f * 6.283 + p; r = 1 - np.abs(np.sin(ph / 2)); w = np.exp(-((t - (-.055, .02, -.13)[k]) / (.05, .045, .06)[k]) ** 2)
            d += m * w * (r ** 1.5 - .35) * (.0082, .0080, .0066)[k] * (.6 + .5 * low_noise(V, .16, 30 + k))
    return V + N * d[:, None]


def creases(V, F, spots, seed):
    """(centre, reach, the way the ridges follow each other, spacing, height)"""
    o = C.obj('tmp', V, F); N = C.norms(o); bpy.data.objects.remove(o); d = np.zeros(len(V))
    for k, (c, reach, way, gap, high) in enumerate(spots):
        for sx in (1, -1):
            q = V * A(sx, 1, 1) - A(*c); ph = (q @ nrm(A(*way)) + .014 * low_noise(V, .13, seed + 2 * k + sx)) / gap * 6.283 + k * 1.7 + sx; r = 1 - np.abs(np.sin(ph / 2))
            d += np.exp(-((q / A(*reach)) ** 2).sum(1)) * (r ** 1.6 - .32) * high * (.65 + .55 * low_noise(V, .12, seed + 50 + k + sx)) * ((V[:, 0] * sx) > -.03 if c[0] > .05 else .5)
    return V + N * d[:, None]


J['V'] = crumple(J['V'], J['F'])
J['V'] = creases(J['V'], J['F'], [((.10, -.08, 1.125), (.10, .10, .045), (.35, 0, 1), .034, .0070), ((.10, .12, 1.13), (.11, .10, .05), (-.3, 0, 1), .036, .0060), ((.165, -.02, 1.36), (.05, .08, .07), (.75, 0, -.6), .030, .0060),
                                 ((.17, .10, 1.36), (.05, .06, .08), (.8, 0, -.5), .032, .0060), ((.09, -.10, 1.005), (.09, .08, .03), (1, 0, .25), .040, .0040)], 60)
T['V'] = creases(T['V'], T['F'], [((.145, .09, .53), (.07, .06, .075), (.12, 0, 1), .034, .0085), ((.148, -.04, .455), (.07, .07, .05), (-.25, 0, 1), .036, .0060), ((.158, .06, .375), (.09, .09, .045), (.15, 0, 1), .030, .0080),
                                 ((.075, -.09, .905), (.06, .07, .05), (.62, 0, .78), .030, .0065), ((.09, .10, .84), (.07, .06, .04), (.2, 0, 1), .034, .0060), ((.13, -.05, .62), (.06, .06, .05), (.3, 0, 1), .038, .0050)], 90)
js = Surf(J)
h = [js.height(v) if v[2] > .88 else (-1, None) for v in T['V']]             # the trousers stay inside the jacket
T['V'] = T['V'] - np.array([n * max(0, q + .007) if n is not None and abs(q) < .05 else A(0, 0, 0) for q, n in h])
# ---------------------------------------------------------------- the belt
Z = 1.055
ringp = []
for a in np.radians(np.arange(0, 360, 15)):
    d = A(np.sin(a), -np.cos(a), 0); p, _ = js.ray(A(0, .015, Z) + d * .4, -d, .5); ringp.append(p + d * .004)
bp, bn, bs = lay(js, ringp, .042, .0025, .010, closed=True, tight=40)
bp[:, 2] = Z + (bp[:, 2] - Z) * .3; bn[:, 2] *= .3; bn = nrm(bn); bt = nrm(np.roll(bp, -1, 0) - np.roll(bp, 1, 0)); bs = nrm(np.cross(bt, bn))
put(strip(bp, bn, bs, .044, .0042, True, 'Leather', LEATHER, 'belt', crown=.0008))
J['V'] = press(J['V'], bp, bn, bs, .044, .002, .014); T['V'] = press(T['V'], bp, bn, bs, .05, .006, .014)
for e in (-.0175, .0175): put(stitches(np.r_[bp, bp[:1]] + np.r_[bs, bs[:1]] * e + np.r_[bn, bn[:1]] * .0044, np.r_[bn, bn[:1]], mat='Thread', col=THREAD, bone='belt'))
f = int(np.argmin(bp[:, 1])); put(buckle(bp[f] + bn[f] * .0075, bt[f], bn[f], .056, .046, .0032, mat='Metal', col=BRASS, bone='belt'))
i2 = (f + (5 if bt[f][0] > 0 else -5)) % len(bp)
for q in (i2,):                                    # keeper
    k = np.array([bp[q] + bs[q] * a + bn[q] * b for a, b in ((-.025, 0), (-.025, .006), (0, .0075), (.025, .006), (.025, 0))]); kn = np.repeat(bn[q][None], 5, 0); kn[0], kn[-1] = -bs[q], bs[q]
    put(strip(spline(k, .006), nrm(np.array([np.interp(np.linspace(0, 4, len(spline(k, .006))), range(5), kn[:, c]) for c in range(3)]).T), np.repeat(bt[q][None], len(spline(k, .006)), 0), .011, .002, mat='Leather', col=STRAP, bone='belt'))

js = Surf(J, parts[0])
# ---------------------------------------------------------------- sewn on the jacket
def front(x, z, y=-.4):
    p, n = js.ray(A(x, y, z), (0, 1, 0), .8); return p, n


def seam(P, w=.009, t=.0012, mat='Canvas', col=OLIVE, both=True, bone='body', surf=None, closed=False):
    p, n, s = lay(surf or js, P, w, .0004, .009, closed, 16); put(strip(p, n, s, w, t, closed, mat, tuple(c * .92 for c in col), bone))
    pc, nc, sc = (np.r_[a, a[:1]] for a in (p, n, s)) if closed else (p, n, s)
    for e in ((-.32, .32) if both else (0,)): put(stitches(pc + sc * w * e + nc * (t + .0002), nc, mat='Thread', col=THREAD, bone=bone))


# button front, a little off the middle as cloth hangs
zs = np.linspace(1.478, .915, 14); line = np.array([front(.006 + .003 * np.sin(z * 17), z)[0] for z in zs])
p, n, s = lay(js, line, .034, .0010, .009, tight=14); put(strip(p, n, s, .034, .0022, mat='Canvas', col=OLIVE, bone='body', crown=.0006))
for e in (-.0145, .0145): put(stitches(p + s * e + n * .0024, n, mat='Thread', col=THREAD, bone='body'))
for z in (1.46, 1.375, 1.29, 1.205, 1.12, .985):
    i = int(np.argmin(abs(p[:, 2] - z))); put(button(p[i] + n[i] * .0026, n[i], mat='Horn', col=(.10, .065, .04), bone='body'))
for sx in (1, -1):
    c, nn = front(sx * .098, 1.315); o = nrm(nn * A(1, 1, .3) + A(0, -.4, 0))
    put(panel(js, c, (0, 0, 1), o, .118, .130, .006, .0018, mat='Canvas', col=OLIVE, bone='body', corner=.22))
    q = parts[-1]; e = np.r_[q['edge'], q['edge'][:1]]; cc = e.mean(0); put(stitches(cc + (e - cc) * .94 + o * .0022, np.repeat(o[None], len(e), 0), mat='Thread', col=THREAD, bone='body'))
    put(panel(js, c, (0, 0, 1), o, .020, .118, .003, .0035, n=(3, 14), mat='Canvas', col=tuple(k * .95 for k in OLIVE), bone='body', lift=.004))
    ps = Surf(J, q); fl = lambda u, v: (u, np.where(v < 0, v * (1 + .30 * (1 - np.abs(u))), v))
    put(panel(ps, c + A(0, 0, .058), (0, 0, 1), o, .124, .048, .002, .0024, n=(14, 8), shape=fl, mat='Canvas', col=tuple(k * 1.05 for k in OLIVE), bone='body', lift=.0025))
    g = parts[-1]['grid']; put(button(g[1, 7] + o * .0012, o, mat='Horn', col=(.10, .065, .04), bone='body'))
    e = parts[-2]['edge']; e = np.r_[e, e[:1]]; cc = e.mean(0); put(stitches(cc + (e - cc) * .90 + o * .0016, np.repeat(o[None], len(e), 0), mat='Thread', col=THREAD, bone='body'))
    # front yoke
    pts = [front(sx * x, z)[0] for x, z in ((.022, 1.428), (.07, 1.424), (.12, 1.420), (.158, 1.418))]; seam(pts)
# back yoke, dipping in the middle, and the armhole and side seams
back = lambda x, z: js.ray(A(x, .6, z), (0, -1, 0), .9)[0]
seam([back(x, 1.405 - .022 * (1 - abs(x) / .17)) for x in np.linspace(-.165, .165, 9)])
seam([back(0, z) for z in (1.37, 1.28, 1.19, 1.09)])
for sx in (1, -1):
    pts = []
    for a in np.radians(np.arange(-150, 151, 30)):      # round the shoulder's end
        c0 = A(sx * .172, .055, 1.452); ax = nrm(A(sx, .12, -.32)); u = nrm(np.cross(ax, (0, 1, 0))); v = np.cross(ax, u); d = u * np.cos(a) + v * np.sin(a)
        u = u if u[2] > 0 else -u; d = u * np.cos(a) + v * np.sin(a); h, _ = js.ray(c0 + d * .25, -d, .30)
        if h is not None and np.linalg.norm(h - c0) < .15: pts.append(h)
    if len(pts) > 4: seam(pts)
    pts = [js.ray(A(sx * .5, y, z), (-sx, 0, 0), .5)[0] for y, z in ((.045, 1.28), (.035, 1.20), (.028, 1.11), (.025, 1.0))]; seam([q for q in pts if abs(q[0]) < .25])
# hem and collar: turned cloth
def rim(V, F):
    from collections import Counter, defaultdict
    c = Counter(tuple(sorted((f[i], f[(i + 1) % len(f)]))) for f in F for i in range(len(f))); g = defaultdict(list)
    for (a, b), k in c.items():
        if k == 1: g[a].append(b); g[b].append(a)
    loops, seen = [], set()
    for a in g:
        if a in seen: continue
        l = [a]; seen.add(a)
        while True:
            nx = [b for b in g[l[-1]] if b not in seen]
            if not nx: break
            l.append(nx[0]); seen.add(nx[0])
        if len(l) > 20: loops.append(np.array(l))
    return loops


def hem(P, col, r=.0032, bone='body', mat='Canvas'):
    P = resample(np.r_[P, P[:1]], .009)[:-1]
    for _ in range(3): P = .5 * P + .25 * (np.roll(P, 1, 0) + np.roll(P, -1, 0))
    put(tube(P, r, 7, True, mat=mat, col=col, bone=bone))


cuffs = []
for l in rim(J['V'], J['F']):
    P = J['V'][l]; c = P.mean(0)
    if c[2] < 1.0: hem(P, OLIVE)
    elif abs(c[0]) > .3: cuffs.append(P)
# rolled sleeves: three turns of cloth
for P in cuffs:
    P = resample(np.r_[P, P[:1]], .010)[:-1]; c = P.mean(0); sx = np.sign(c[0]); ax = nrm(JT('hand', sx) - JT('lowerarm', sx)); r = np.linalg.norm((P - c) - ((P - c) @ ax)[:, None] * ax, axis=1)
    if np.cross(P[0] - c, P[len(P) // 4] - c) @ ax < 0: P = P[::-1]; r = r[::-1]
    d = nrm((P - c) - ((P - c) @ ax)[:, None] * ax); r = .55 * r.mean() + .45 * r; n = len(P); th = np.arange(n) / n * 2 * np.pi
    prof = [(.004, -.004), (.006, .003), (.0105, .004), (.012, -.004), (.0125, -.022), (.012, -.040), (.009, -.047), (.004, -.046), (.0, -.040)]
    V = []
    for k, (o, t) in enumerate(prof):
        w = .0022 * np.sin(3 * th + 1 + k * .25) + .0013 * np.sin(7 * th + k * .4); V.append(c + d * (r + o + w * (.3 + .1 * k))[:, None] + ax * (t + .004 * np.sin(th + 2) + .002 * np.sin(4 * th))[:, None])
    m = len(prof); V = np.concatenate(V); F = [[k * n + j, k * n + (j + 1) % n, (k + 1) * n + (j + 1) % n, (k + 1) * n + j] for k in range(m - 1) for j in range(n)]
    q = V[F[4 * n]]; F = F if np.cross(q[1] - q[0], q[2] - q[0]) @ (q[0] - c) > 0 else [x[::-1] for x in F]
    put(dict(V=V, F=F, mat='Canvas', col=tuple(k * 1.12 for k in OLIVE), bone='body'))
# ---------------------------------------------------------------- trousers
ts = Surf(T)
for sx in (1, -1):
    kn, _ = ts.ray(A(sx * .142, -.5, .525), (0, 1, 0), .8); put(panel(ts, kn, (0, 0, 1), (sx * .08, -1, .05), .125, .165, .003, .0022, corner=.35, mat='Canvas', col=tuple(k * 1.25 for k in UMBER), bone='body'))
    e = parts[-1]['edge']; e = np.r_[e, e[:1]]; cc = e.mean(0); o = parts[-1]['out']; put(stitches(cc + (e - cc) * .94 + o * .0024, np.repeat(o[None], len(e), 0), mat='Thread', col=THREAD, bone='body'))
    th, _ = ts.ray(A(sx * .5, .01, .74), (-sx, 0, 0), .6); o = nrm(A(sx, -.12, .02))
    put(panel(ts, th, (0, 0, 1), o, .135, .165, .012, .003, corner=.2, mat='Canvas', col=UMBER, bone='body')); q = parts[-1]; ps = Surf(T, q)
    put(panel(ps, th + A(0, 0, .072), (0, 0, 1), o, .142, .052, .002, .0026, n=(14, 8), mat='Canvas', col=tuple(k * 1.12 for k in UMBER), bone='body', lift=.002))
    g = parts[-1]['grid']; put(button(g[2, 5] + o * .001, o, mat='Horn', col=(.07, .05, .035), bone='body')); put(button(g[2, 9] + o * .001, o, mat='Horn', col=(.07, .05, .035), bone='body'))
    pts = [ts.ray(A(sx * .5, y, z), (-sx, 0, 0), .5)[0] for y, z in ((.02, .98), (.02, .86), (.025, .64), (.035, .52), (.05, .38))]; seam(pts, col=UMBER, surf=ts)

# ---------------------------------------------------------------- the rucksack
back_y = lambda x, z: (lambda h: h[1] if h is not None else np.nan)(js.ray(A(x, .6, z), (0, -1, 0), .9)[0])
half = A(.148, .064, .200); V, F = block(half, 26, 5.5); cen = A(0, .232, 1.305)
z = V[:, 2] / half[2]; V[:, 0] *= 1 - .10 * z - .03 * z * z; V[:, 1] *= 1 - .16 * z; V[:, 1] += .0
V[:, 1] += np.where(V[:, 1] > 0, .012 * (1 - z ** 2), 0); P = V + cen
B = np.array([back_y(np.clip(x, -.13, .13), np.clip(q, 1.10, 1.47)) for x, q in P[:, [0, 2]]]); t = V[:, 1] / half[1]; backside = ss(t, .1, -.75)
P[:, 1] = P[:, 1] * (1 - backside) + (B + .012) * backside
o = C.obj('sack', P, F); w = ss(t, -.55, -.85); top = ss(z, .80, .97)
C.collider(C.obj('back', J['V'], J['F']))
wr = np.clip(.045 + .02 * low_noise(P, .18, 4), .01, .08)
C.drape(o, np.clip(w, 0, 1), wr.max(), 45, stiff=40, bend=15, grow_group=wr / wr.max(), pressure=float(os.environ.get('PRES', 9)), gravity=.35, self_dist=0, quality=6)
S = dict(V=C.verts(o), F=[list(p.vertices) for p in o.data.polygons], mat='Canvas', col=SAND, bone='pack'); put(S); pack = Surf(S)
SV, SN = S['V'], C.norms(o); print('sack', SV.min(0).round(3), SV.max(0).round(3))
ztop = SV[:, 2].max(); yb = SV[:, 1].max()
# lid: a second skin over the top, hanging down the outside
lo = C.obj('lid', SV, S['F']); nn = nrm(A(0, -.115, -(yb - .17))); C.trim(lo, (0, yb, ztop - .150), nn); C.trim(lo, (0, .150, 0), (0, -1, 0)); C.subdiv(lo, 1)
LV, LN = C.verts(lo), C.norms(lo); LV = LV + LN * (.0085 + .0020 * low_noise(LV, .09, 7) + .004 * ss(LV[:, 2], ztop - .06, ztop - .15))[:, None]
L = dict(V=LV, F=[list(p.vertices) for p in lo.data.polygons], mat='Canvas', col=tuple(k * .90 for k in SAND), bone='pack_top'); put(L)
for l in rim(LV, L['F']): hem(LV[l], tuple(k * .62 for k in SAND), .0040, 'pack_top', 'Leather')
allp = Surf(S, L)
ext = lambda x, z, sf=None: (sf or allp).ray(A(x, .8, z), (0, -1, 0), .9)
# front pocket
c, _ = ext(0, 1.205, pack); put(panel(pack, c, (0, 0, 1), (0, 1, -.05), .185, .150, .020, .010, n=(18, 16), corner=.25, mat='Canvas', col=tuple(k * .96 for k in SAND), bone='pack')); FP = parts[-1]; fs = Surf(S, L, FP)
put(panel(fs, c + A(0, 0, .058), (0, 0, 1), (0, 1, 0), .196, .060, .003, .003, n=(18, 8), mat='Canvas', col=tuple(k * .88 for k in SAND), bone='pack', lift=.003)); fs = Surf(S, L, FP, parts[-1])
e = parts[-1]['edge']; e = np.r_[e, e[:1]]; cc = e.mean(0); put(stitches(cc + (e - cc) * .94 + A(0, .0022, 0), np.repeat(A(0, 1, 0)[None], len(e), 0), mat='Thread', col=THREAD, bone='pack'))
for sx in (1, -1):                                   # side pockets
    h, _ = pack.ray(A(sx * .6, .24, 1.19), (-sx, 0, 0), .7); put(panel(pack, h, (0, 0, 1), (sx, .1, 0), .100, .150, .018, .008, n=(12, 14), corner=.25, mat='Canvas', col=tuple(k * .93 for k in SAND), bone='pack')); q = Surf(S, parts[-1])
    pts = [q.ray(A(sx * .6, y, 1.245), (-sx, 0, 0), .7)[0] for y in np.linspace(.200, .272, 5)]; p, n, s = lay(q, pts, .014, .001, .008, tight=15); put(strip(p, n, s, .014, .0022, mat='Leather', col=STRAP, bone='pack'))
    # two leather straps: lid to the bottom, with buckles
    x = sx * .062; pts = [allp.ray(A(x, y, 1.9), (0, 0, -1), .8)[0] for y in (.20, .245, .29)] + [ext(x, z, fs)[0] for z in (ztop - .035, ztop - .10, 1.33, 1.27, 1.21, 1.15)] + [pack.ray(A(x, .27, .8), (0, 0, 1), .6)[0]]
    p, n, s = lay(fs, pts, .024, .0022, .009, tight=40); put(strip(p, n, s, .024, .0030, mat='Leather', col=LEATHER, bone='pack', crown=.0006))
    for e in (-.0092, .0092): put(stitches(p + s * e + n * .0032, n, mat='Thread', col=THREAD, bone='pack'))
    i = int(np.argmin(abs(p[:, 2] - 1.318) + (p[:, 1] < .28))); tt = p[i + 1] - p[i - 1]; put(buckle(p[i] + n[i] * .0055, tt, n[i], .034, .028, .0024, mat='Metal', col=BRASS, bone='pack'))
    i -= 4; tt = p[i + 1] - p[i - 1]; k = np.array([p[i] + s[i] * a + n[i] * b for a, b in ((-.0135, 0), (-.0135, .0055), (.0135, .0055), (.0135, 0))]); put(tube(resample(k, .004), .0016, 6, mat='Leather', col=STRAP, bone='pack'))
h1, h2 = (allp.ray(A(x, .195, 1.9), (0, 0, -1), .8)[0] - A(0, 0, .006) for x in (-.035, .035)); zt = max(h1[2], h2[2]) + .040
put(tube(spline([h1, A(-.030, .190, zt - .010), A(0, .187, zt), A(.030, .190, zt - .010), h2], .008), .0055, 8, mat='Leather', col=STRAP, bone='pack'))

# ---------------------------------------------------------------- the bedroll
R, Lh = .066, .235; n, k = 64, 73; zb = SV[:, 2].min(); bc = A(0, .245, zb - R + .010); xs = np.linspace(-Lh, Lh, k); ph = np.arange(n) / n * 2 * np.pi; straps = (-.105, .105)
V = []
for x in xs:
    sq = sum(np.exp(-((x - q) / .017) ** 2) for q in straps); end = ss(abs(x), Lh - .012, Lh); r = R * (1 - .11 * sq) * (1 - .10 * end)
    r = r + .0035 * np.sin(5 * ph + x * 9) * (1 - sq * .6) + .003 * low_noise(np.c_[np.full(n, x * 1.0), np.cos(ph) * R, np.sin(ph) * R], .11, 9) + .0025 * np.cos(9 * ph + 3) * np.minimum(1, sq * 2)
    step = .006 * (1 - ss((ph - 1.9) % 6.283, 0, .35)) * 1.0; r = r + step * .7        # the blanket's loose edge
    V.append(np.c_[np.full(n, x), np.cos(ph) * r * 1.04, np.sin(ph) * r * .96] + bc)
V = np.concatenate(V); F = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(k - 1) for j in range(n)]
BR = dict(V=V, F=fix(V, F + [list(range(n))[::-1], [(k - 1) * n + j for j in range(n)]])[:len(F)], mat='Wool', col=(.40, .32, .215), bone='bedroll'); put(BR); bed = Surf(BR)
for sx in (1, -1):                                   # rolled ends: a spiral
    rr, sp = np.linspace(.056, .006, 90), []; tt = np.linspace(0, 2 * np.pi * 4.2, 90); sp = np.c_[np.full(90, sx * (Lh - .002)) + sx * .0035 * np.cos(tt * .5), np.cos(tt) * rr, np.sin(tt) * rr] + bc
    put(tube(sp, .0072, 7, mat='Wool', col=(.36, .28, .185), bone='bedroll'))
    disc = np.r_[[bc + A(sx * (Lh - .006), 0, 0)], [bc + A(sx * (Lh - .006), .060 * np.cos(a), .058 * np.sin(a)) for a in np.arange(24) / 24 * 6.283]]; f = [[0, 1 + i, 1 + (i + 1) % 24] for i in range(24)]; f = f if np.cross(disc[1] - disc[0], disc[2] - disc[0])[0] > 0 else [q[::-1] for q in f]
    put(dict(V=disc, F=f if sx > 0 else [q[::-1] for q in f], mat='Wool', col=(.22, .18, .13), bone='bedroll'))
for q in straps:
    pts = [bed.ray(bc + A(q, np.cos(a) * .3, np.sin(a) * .3), (0, -np.cos(a), -np.sin(a)), .4)[0] for a in np.radians(np.arange(0, 360, 24))]; p, nn, s = lay(bed, pts, .022, .0012, .009, True, 14)
    put(strip(p, nn, s, .022, .0030, True, 'Leather', LEATHER, 'bedroll', crown=.0005)); i = int(np.argmax(p[:, 1] * .8 + p[:, 2] * .2)); t = p[(i + 1) % len(p)] - p[i - 1]; put(buckle(p[i] + nn[i] * .005, t, nn[i], .032, .027, .0023, mat='Metal', col=BRASS, bone='bedroll'))
    u, _ = pack.ray(A(q, .285, zb - .2), (0, 0, 1), .5); a = bc + A(q, R * .72, R * .62)      # up to the sack
    if u is not None:
        pp = spline([a, (a + u) / 2 + A(0, .004, 0), u + A(0, -.002, .03)], .008); nn = np.repeat(A(0, 1, .0)[None], len(pp), 0); t = nrm(np.gradient(pp, axis=0)); nn = nrm(nn - t * (nn * t).sum(1)[:, None]); put(strip(pp, nn, nrm(np.cross(t, nn)), .020, .003, mat='Leather', col=LEATHER, bone='pack'))

# ---------------------------------------------------------------- shoulder straps
js = Surf(J, *[q for q in parts if q['bone'] == 'body' and q['mat'] == 'Canvas' and abs(q['V'][:, 0].mean()) < .16 and q['V'][:, 1].mean() < -.02 and 1.2 < q['V'][:, 2].mean() < 1.42])
harness = []
for sx in (1, -1):
    over = lambda x, y: js.ray(A(x, y, 2.0), (0, 0, -1), .9)[0]
    pts = [A(sx * .070, .195, 1.475), over(sx * .082, .125) + A(0, .01, .004), over(sx * .092, .085), over(sx * .098, .045), over(sx * .101, .010)] + [front(sx * x, z)[0] for x, z in ((.103, 1.455), (.107, 1.40), (.113, 1.33), (.124, 1.26))]
    h, _ = js.ray(A(sx * .26, -.01, 1.215), (-sx, 0, 0), .26); pts += [h]; h, _ = js.ray(A(sx * .24, .075, 1.180), (-sx, .1, 0), .24); pts += [h, A(sx * .120, .185, 1.150)]
    p, n, s = lay(js, pts, .050, .0025, .010, tight=70); d = np.linspace(0, 1, len(p)); wide = 1 - .48 * ss(d, .50, .58)
    J['V'] = press(J['V'], p, n, s, .046, .0015, .016)
    put(strip(p, n, s, .050, .0065, mat='Canvas', col=tuple(k * .72 for k in SAND), bone='strap', crown=.0015, wmul=wide)); harness.append(parts[-1])
    a0 = int(np.argmax((p[:, 1] < .0) & (p[:, 2] < 1.45)))          # not under the scarf
    for e in (-.42, .42): put(stitches((p + s * (e * .050 * wide)[:, None] + n * .0068)[a0:], n[a0:], mat='Thread', col=THREAD, bone='strap'))
    put(strip(p + n * .0072, n, s, .020, .0024, mat='Leather', col=LEATHER, bone='strap')); lt = parts[-1]
    i = int(np.argmin(abs(d - .54))); put(buckle(p[i] + n[i] * .013, p[i + 1] - p[i - 1], n[i], .040, .032, .0028, mat='Metal', col=BRASS, bone='strap'))
    if sx > 0: left = (p, n, s)
    else: right = (p, n, s)
a, b = (q[0][int(np.argmin(abs(q[0][:, 2] - 1.372) + 9 * (q[0][:, 1] > .02)))] for q in (left, right))
hs = Surf(J, *harness, *[q for q in parts if q['bone'] == 'body' and q['mat'] == 'Canvas' and abs(q['V'][:, 0].mean()) < .16 and q['V'][:, 1].mean() < -.02 and 1.2 < q['V'][:, 2].mean() < 1.42]); pts = [a, *[hs.ray(A(x, -.4, 1.368), (0, 1, 0), .6)[0] for x in np.linspace(a[0] * .7, b[0] * .7, 5)], b]; p, n, s = lay(hs, pts, .020, .0055, .008, tight=60)
put(strip(p, n, s, .020, .0028, mat='Leather', col=LEATHER, bone='body')); i = len(p) // 2 + 3; put(buckle(p[i] + n[i] * .005, p[i + 1] - p[i - 1], n[i], .028, .024, .0021, mat='Metal', col=BRASS, bone='body'))

# ---------------------------------------------------------------- pouches on the belt
def pouch(ang, w, h, d, z, bone, col=LEATHER):
    dr = A(np.sin(ang), -np.cos(ang), 0); pt, _ = Surf(parts[0]).ray(A(0, .015, Z) + dr * .5, -dr, .6)
    V, F = block((w / 2, d / 2, h / 2), 12, 5); zz = V[:, 2] / (h / 2); V[:, 1] *= 1 - .18 * zz; V[:, 0] *= 1 - .05 * zz; x = np.cross((0, 0, 1), dr) * -1; base = pt + dr * (d / 2 + .001) + A(0, 0, z)
    W = V[:, :1] * x + V[:, 1:2] * dr + V[:, 2:] * A(0, 0, 1) + base; W += dr * (.0015 * low_noise(W, .05, 3))[:, None]; ff = F if np.linalg.det(np.stack([x, dr, A(0, 0, 1)])) > 0 else [f[::-1] for f in F]
    bag = dict(V=W, F=ff, mat='Leather', col=col, bone=bone); put(bag); q = Surf(bag); c = base + A(0, 0, h * .22) + dr * d * .5
    put(panel(q, c, (0, 0, 1), dr, w * 1.05, h * .56, .001, .0022, n=(12, 10), corner=.35, shape=lambda u, v: (u, np.where(v < 0, v * (1 + .22 * (1 - u * u)), v)), mat='Leather', col=tuple(k * .85 for k in col), bone=bone)); g = parts[-1]
    e = np.r_[g['edge'], g['edge'][:1]]; cc = e.mean(0); put(stitches(cc + (e - cc) * .91 + dr * .0016, np.repeat(dr[None], len(e), 0), mat='Thread', col=THREAD, bone=bone))
    q = Surf(bag, g); pts = [q.ray(base + A(0, 0, zq) + dr * .2, -dr, .4)[0] for zq in np.linspace(h * .40, -h * .40, 6)]; p, n, s = lay(q, pts, .014, .001, .007, tight=10); put(strip(p, n, s, .014, .0022, mat='Leather', col=STRAP, bone=bone)); i = len(p) // 2 + 1; put(buckle(p[i] + n[i] * .004, p[i + 1] - p[i - 1], n[i], .021, .018, .0017, mat='Metal', col=BRASS, bone=bone))


pouch(np.radians(-68), .098, .118, .046, -.030, 'hip_pouch_r')
pouch(np.radians(-112), .080, .100, .040, -.024, 'hip_pouch_r')
pouch(np.radians(52), .070, .092, .036, -.022, 'hip_pouch_l')

parts[:0] = [dict(V=J['V'], F=J['F'], mat='Canvas', col=OLIVE, bone='body', name='jacket'), dict(V=T['V'], F=T['F'], mat='Canvas', col=UMBER, bone='body', name='pants')]
for p in parts:
    for k in ('edge', 'grid', 'out'): p.pop(k, None)
np.save(out, parts, allow_pickle=True); print('DONE kit', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts')

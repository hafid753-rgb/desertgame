"""Mauritanian clothes for the people round the scavenger, cut and draped on his body (they all have it):
the daraa (short and belted, or long and loose), the seroual, a field jacket and field trousers.
python3 wardrobe.py <scavenger pipeline dir> <daraa|robe|jacket|seroual|treillis> [out=] [pa=what he wears on his legs] [rig=1|cross=1: pressed under a chest rig or cartridge belts]
  [seed=] [hem=] [sec=] [bend=] -> <dir>/work/w_<out>.npy  {V, F}"""
import os, sys, time
MAN = os.path.abspath(sys.argv[1]); HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); which = sys.argv[2]; opt = dict(a.split('=') for a in sys.argv[3:]); SEC, BENDS, SUB, GR = float(opt.get('sec', 1.2)), float(opt.get('bend', 2e-6)), int(opt.get('sub', 2400)), -float(opt.get('g', 5))
from lib import *
import cloth as C, vol, drape as D
from shapes import ss, nrm
from scipy.spatial import cKDTree
t0 = time.time(); f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; R = reom(); clear(); log = lambda *a: print('>>', *a, round(time.time() - t0), 's', flush=True)
I = lambda x, xs, ys: float(np.interp(x, xs, ys)); L3 = lambda *a: np.array(a, float); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True).item()


def wander(P, scale, seed):
    r = np.random.default_rng(seed); o = 0
    for k in range(6): d = nrm(r.normal(size=3)); o = o + np.sin(P @ d * (6.283 / scale) * (.6 + .28 * k) + r.uniform(0, 6.28)) / (1 + .2 * k)
    return o / 3.6


legF = [q for q, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)]; body = C.obj('body', V, legF); C.subdiv(body, 2); BV = C.verts(body); near = cKDTree(V).query(BV, k=3)[1]; wt = lambda *p: sum(B[k] for k in B if k.startswith(p))[near].mean(1)
arm, leg, head = wt('upperarm', 'lowerarm', 'hand', 'thumb', 'index', 'middle', 'ring', 'pinky'), wt('thigh', 'calf', 'foot', 'ball'), wt('head', 'neck'); sd = {'l': BV[:, 0] > 0, 'r': BV[:, 0] < 0}; BELT = 1.045


SEEDS, OUT, LEGS = int(opt.get('seed', 0)), opt.get('out', which), opt.get('pa', 'pants2')
def pressed(FD):
    """Where a chest rig or crossed cartridge belts hold the cloth against him."""
    if 'rig' in opt:
        FD.ring(1.192, .015, .0105); FD.where(lambda x, y, z: (y < .05) & (z > 1.30) & (z < 1.53) & (np.abs(np.abs(x) - np.interp(z, [1.33, 1.385, 1.48, 1.53], [.074, .082, .099, .108])) < .019), .011); FD.where(lambda x, y, z: (y > .05) & (z > 1.19) & (z < 1.53) & ((np.abs(x - np.interp(z, [1.19, 1.352, 1.53], [.115, .0, -.100])) < .021) | (np.abs(x + np.interp(z, [1.19, 1.352, 1.53], [.115, .0, -.100])) < .021)), .011); FD.where(lambda x, y, z: (y < .0) & (np.abs(z - 1.235) < .10) & (np.abs(x) < .15), .013)
    if 'cross' in opt:
        for k in (1, -1): FD.where(lambda x, y, z: (y < .03) & (z > 1.08) & (z < 1.53) & (np.abs(k * x - np.interp(z, [1.09, 1.15, 1.245, 1.335, 1.44, 1.53], [-.19, -.125, -.040, .030, .075, .105])) < .034), .011); FD.where(lambda x, y, z: (y >= .05) & (z > 1.08) & (z < 1.53) & (np.abs(k * x - np.interp(z, [1.09, 1.13, 1.245, 1.365, 1.46, 1.53], [-.19, -.13, -.045, .025, .07, .10])) < .034), .011)
    return FD


def under(*parts):
    """What the cloth lies on: his body and what he already wears."""
    q = C.verts(body); bf = np.array([[p.vertices[0], p.vertices[i], p.vertices[i + 1]] for p in body.data.polygons for i in range(1, len(p.vertices) - 1)]); FD = D.Field([(q, bf)] + [(np.asarray(g['V']), np.asarray(g['F'])) for g in parts]); log('field'); return FD.inside(None)


def finish(o, name, col, views, z, h):
    P = C.verts(o); F = np.array([[q[0], q[i], q[i + 1]] for q in (list(p.vertices) for p in o.data.polygons) for i in range(1, len(q) - 1)]); np.save('work/w_%s.npy' % name, dict(V=P, F=F), allow_pickle=True); body.color = (.55, .38, .28, 1); o.color = col
    for q in bpy.data.objects:
        if q.name in ('sh', 'pa'): q.color = (.42, .40, .36, 1)
    import view; view.shots('/tmp/w_' + name, [(a, z, h) for a in views], (560, 800)); sheet(['/tmp/w_%s_%d.jpg' % (name, i) for i in range(len(views))], '/tmp/w_%s.jpg' % name, len(views)); log('DONE', name, len(P), 'points')


if which in ('daraa', 'robe'):
    LONG = which == 'robe'; HEM = float(opt.get('hem', .235 if LONG else .520)); BOT = HEM - .085; SH, PA = ld('shirt2'), ld(LEGS)
    PT = np.concatenate([BV[(arm < .5) & (head < .8) & (BV[:, 2] > BOT)], SH['V'][abs(SH['V'][:, 0]) < .19], PA['V'][PA['V'][:, 2] > max(BOT, .5)]])
    ax = [(0, .012, BOT), (0, .012, .80), (0, .010, 1.10), (0, .022, 1.30), (0, .050, 1.50), (0, .054, 1.60)]
    tr = vol.Tube(PT, ax, lambda t: I(t, [0, .25, .50, .60, .72, .86, .95, 1], [.080, .052, .026, .018, .024, .018, .010, .008]) + (.016 if LONG else 0) * I(t, [0, .5, .8, 1], [2.0, 1.4, .6, 0]), 230, (1, 0, 0), (6, 6), rmax=.40, rmin=(lambda t: I(t, [0, .35, .52, .62], [.205, .180, .150, .0])) if LONG else None)
    AR = np.concatenate([BV[arm > .5], SH['V'][abs(SH['V'][:, 0]) > .22]]); sl = {}; END = .60 if not LONG else 1.0
    for s in 'lr':                                                           # wide sleeves: they open like a bell, and hang low under the arm
        a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; q = AR[(AR[:, 0] > 0) if s == 'l' else (AR[:, 0] < 0)]; top = a + nrm(a - e) * .040; stop = a + (e - a) * (END + .10); dn = L3(0, 0, -1) - nrm(e - a) * (nrm(e - a) @ L3(0, 0, -1)); dn = nrm(dn)
        sl[s] = vol.Tube(q, [top, a + dn * .004, a + (e - a) * .35 + dn * .016, stop + dn * .030], lambda t: I(t, [0, .3, .6, 1], [.010, .016, .022, .030]), 110, (0, 1, 0), (3, 4), rmax=.13, rmin=lambda t: I(t, [0, .4, 1], [0, .066, .092]), ends=(0, .04))
    K = .075 if not LONG else .10; fn = lambda Q: vol.smin(vol.smin(tr.dist(Q)[0], sl['l'].dist(Q)[0], K), sl['r'].dist(Q)[0], K)
    EDGE = float(opt.get('edge', .0062 if not LONG else .0072)); WIDE = [float(q) for q in opt.get('wide', '1.45,1.5,1.55,1.5,1.25,1.03' if not LONG else '1.25,1.28,1.3,1.28,1.15,1.03').split(',')]
    P, F = vol.surface(fn, (-.46, -.36, BOT + .005), (.46, .40, 1.63), .0055, 1.2, EDGE); P, F = vol.biggest(P, F); log('volume', len(P))
    # ---- cuts: the neck, open far down the chest; the hem; open sides; sleeves
    x, y, z = P.T; am = ss(abs(x), .20, .28) * (z > .93); th = np.degrees(np.arctan2(x, -(y - .012))); fr = y < .035
    s = np.where(z > 1.36, (np.hypot(x / .100, (y - .046) / .096) - 1) * .09, 1.0); lo = 1.318; hw = np.interp(z, [lo, lo + .015, lo + .06, 1.44, 1.52, 1.60], [.0, .014, .030, .058, .090, .104]); s = np.minimum(s, np.where(fr & (z > lo - .02), np.where(z > lo, abs(x) - hw, np.hypot(x, z - lo)), 1.0))
    hem = HEM + .010 * np.sin(np.radians(th) * 2 + 2) + .007 * np.sin(np.radians(th) * 5 + 1) + .003 * np.sin(np.radians(th) * 19)
    for a0, w, d in ((((-140 + 47 * SEEDS) , 4.0, .070), (-48 + 31 * SEEDS, 3.4, .050), (31 + 53 * SEEDS, 4.6, .085), (74 - 29 * SEEDS, 3.0, .045), (158 + 17 * SEEDS, 3.6, .060)) if not LONG else ((-120, 3.0, .05), (52, 3.0, .06))): q = abs((th - a0 + 180) % 360 - 180); hem = np.maximum(hem, HEM - .010 + d * np.clip(1 - q / w, 0, 1) ** .8 * (1 + .12 * np.sin(z * 160)))
    s = np.minimum(s, np.where(am < .5, z - hem, 1.0)); vent = lambda c, zt: np.where((z < zt) & (am < .5), np.radians(abs((th - c + 180) % 360 - 180)) * np.hypot(x, y - .012) - .004 * np.clip((zt - z) / .06, 0, 1), 1.0); s = np.minimum(s, vent(94, .900)); s = np.minimum(s, vent(-94, .900))
    for sd_ in 'lr':
        a, e = A['upperarm_' + sd_], A['lowerarm_' + sd_]; u = nrm(e - a); p0 = a + (e - a) * END; t_ = (P - p0) @ (nrm(u + L3(0, 0, -.35) * (1 if LONG else .25))); m = ((x > 0) if sd_ == 'l' else (x < 0)) & (am > .2) & (z > 1.05); s = np.where(m, np.minimum(s, -t_ + .004 * np.sin(z * 60 + y * 40)), s)
    P, F = vol.clip(P, F, s); P, F = vol.biggest(P, F); P, F = vol.remesh(P, F, EDGE, 4); P, F = vol.biggest(P, F); o = C.obj('daraa', P, F.tolist()); log('cut', len(P))
    for n_, g in (('sh', SH), ('pa', PA)): C.obj(n_, g['V'], g['F'].tolist())
    x, y, z = P.T; c0 = L3(0, .012, 0); FD = under(SH) if LONG else under(SH, PA); tl = {}
    for sd_ in 'lr': a, e = A['upperarm_' + sd_], A['lowerarm_' + sd_]; u = nrm(e - a); q = P - a; t_ = q @ u; tl[sd_] = t_ / np.linalg.norm(e - a), np.linalg.norm(q - t_[:, None] * u, axis=1), ((x > 0) if sd_ == 'l' else (x < 0)), u
    am = sum(m * ss(t, -.12, .16) * (1 - ss(d, .15, .21)) for t, d, m, _ in tl.values())
    # ---- the cloth's own shape: much wider than what the belt leaves it, sleeves long, pushed up on the shoulders
    wide = np.interp(z, [BOT, .80, 1.0, 1.15, 1.32, 1.45], WIDE); X0 = .19; pat = P.copy(); pat[:, 0] = np.sign(x) * (np.minimum(abs(x), X0) * wide + np.maximum(abs(x) - X0, 0) * (wide * (1 - am) + am)); pat[:, 1] = c0[1] + (y - c0[1]) * (1 + (wide - 1) * (1 - am)); pat[:, 2] -= (.040 if not LONG else .010) * ss(z, 1.40, 1.07) * (1 - am)
    hold = np.where((z > 1.40) & (np.hypot(x / .100, (y - .046) / .096) < 1.10) & (y > .0), .02, 0.0)
    for t, d, m, u in tl.values(): pat += u * ((.130 if not LONG else .045) * ss(t, -.10, END) * m * am)[:, None]; hold = np.maximum(hold, m * (t > END - .05) * (d < .17) * (.004 if not LONG else .0))
    if not LONG: FD.ring(BELT, .016, .013)
    pressed(FD)
    th = np.arctan2(x, -(y - .012)); wav = np.sin(th * 23 + 2.2 * np.sin(th * 3 + 1 + 1.7 * SEEDS) + 1.1 * np.sin(z * 9 + th * 4) + SEEDS) * np.interp(z, [BOT, 1.0, 1.25, 1.42], [1, 1, .7, 0]) * (1 - am); X = P + D.vnorm(P, F) * (.0055 * wav + .003 * wander(P, .11, 4 + 10 * SEEDS))[:, None]; kw = dict(hold=hold, target=P, sub=SUB, g=GR, bend=BENDS, thick=.004, note=OUT); X = D.run(X, F, FD, pat, seconds=SEC, **kw); X = D.run(X, F, FD, pat, seconds=.25, damp=60, press=0, **kw); X = D.smooth(X, F, 2, FD, .0035); C.put(o, X); finish(o, OUT, (.62, .68, .74, 1), (0, 40, 90, 180), 1.02 if not LONG else .90, 1.25 if not LONG else 1.5)
elif which == 'jacket':
    HEM, BOT = .872, .80; PA = ld(LEGS); PT = np.concatenate([BV[(arm < .5) & (head < .8) & (BV[:, 2] > BOT)], PA['V'][PA['V'][:, 2] > BOT]]); END = .30
    tr = vol.Tube(PT, [(0, .012, BOT), (0, .010, 1.10), (0, .022, 1.30), (0, .050, 1.50), (0, .054, 1.60)], lambda t: I(t, [0, .3, .5, .72, .9, 1], [.034, .016, .020, .016, .010, .007]), 200, (1, 0, 0), (4, 4), rmax=.34); AR = BV[arm > .5]; sl = {}
    for s in 'lr':
        a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; q = AR[(AR[:, 0] > 0) if s == 'l' else (AR[:, 0] < 0)]; sl[s] = vol.Tube(q, [a + nrm(a - e) * .040, a, e, e + (h - e) * (END + .12)], lambda t: I(t, [0, .3, .6, 1], [.010, .015, .016, .015]), 130, (0, 1, 0), (3, 3), rmax=.12, rmin=lambda t: I(t, [0, .5, .8, 1], [0, .062, .058, .056]), ends=(0, .04))
    fn = lambda Q: vol.smin(vol.smin(tr.dist(Q)[0], sl['l'].dist(Q)[0], .034), sl['r'].dist(Q)[0], .034); P, F = vol.surface(fn, (-.56, -.30, BOT + .005), (.56, .32, 1.63), .0050, 1.2, .0060); P, F = vol.biggest(P, F); log('volume', len(P)); x, y, z = P.T; th = np.degrees(np.arctan2(x, -(y - .012))); far = abs(x) > .24; s = np.where(z > 1.36, (np.hypot(x / .086, (y - .046) / .088) - 1) * .09, 1.0); lo = 1.455; hw = np.interp(z, [lo, lo + .05, 1.56], [.0, .036, .085]); s = np.minimum(s, np.where((y < .03) & (z > lo - .02), np.where(z > lo, abs(x) - hw, np.hypot(x, z - lo)), 1.0)); s = np.minimum(s, np.where(~far | (z < 1.0), z - HEM - .004 * np.sin(np.radians(th) * 3), 1.0))
    for sd_ in 'lr': e, h = A['lowerarm_' + sd_], A['hand_' + sd_]; ax = nrm(h - e); m = ((x > 0) if sd_ == 'l' else (x < 0)) & far; s = np.where(m, np.minimum(s, -((P - e) @ ax - np.linalg.norm(h - e) * END)), s)
    P, F = vol.clip(P, F, s); P, F = vol.biggest(P, F); P, F = vol.remesh(P, F, .0060, 4); P, F = vol.biggest(P, F); o = C.obj('jacket', P, F.tolist()); log('cut', len(P)); C.obj('pa', PA['V'], PA['F'].tolist()); x, y, z = P.T; far = abs(x) > .24; c0 = L3(0, .012, 0); FD = under(PA); FD.ring(BELT, .017, .010); pressed(FD); tl = {}
    for sd_ in 'lr': a, e = A['upperarm_' + sd_], A['lowerarm_' + sd_]; u = nrm(e - a); q = P - a; t_ = q @ u; tl[sd_] = t_ / np.linalg.norm(e - a), np.linalg.norm(q - t_[:, None] * u, axis=1), ((x > 0) if sd_ == 'l' else (x < 0)), u
    am = sum(m * ss(t, -.05, .16) * (1 - ss(d, .11, .16)) for t, d, m, _ in tl.values()); wide = np.interp(z, [.86, 1.0, 1.10, 1.32, 1.45], [1.10, 1.17, 1.17, 1.08, 1.01]); X0 = .19; pat = P.copy(); pat[:, 0] = np.sign(x) * (np.minimum(abs(x), X0) * wide + np.maximum(abs(x) - X0, 0) * (wide * (1 - am) + am)); pat[:, 1] = c0[1] + (y - c0[1]) * (1 + (wide - 1) * (1 - am)); pat[:, 2] -= .036 * ss(z, 1.40, 1.07) * (1 - am); hold = np.where((z > 1.40) & (np.hypot(x / .086, (y - .046) / .088) < 1.12), .02, 0.0)
    for (t, d, m, u), sd_ in zip(tl.values(), 'lr'):
        e, h = A['lowerarm_' + sd_], A['hand_' + sd_]; v = nrm(h - e); tb = (P - e) @ v / np.linalg.norm(h - e); pat += u * (.040 * ss(t, 0, 1) * m * am)[:, None] + v * (.040 * ss(tb, 0, END) * m * am)[:, None]; hold = np.maximum(hold, m * far * (tb > END - .05) * .02)
    X = P + D.vnorm(P, F) * (.003 * wander(P, .10, 4 + 10 * SEEDS) + .002 * wander(P, .045, 9 + 10 * SEEDS))[:, None]; kw = dict(hold=hold, target=P, sub=SUB, g=GR, bend=BENDS * .5, thick=.004, note=OUT); X = D.run(X, F, FD, pat, seconds=SEC, **kw); X = D.run(X, F, FD, pat, seconds=.25, damp=60, press=0, **kw); X = D.smooth(X, F, 2, FD, .0035); C.put(o, X); finish(o, OUT, (.42, .40, .30, 1), (0, 40, 90, 180), 1.22, .95)
elif which in ('seroual', 'treillis'):
    TOP, END = 1.075, .285; T = {}; FIELD = which == 'treillis'
    for s in 'lr':
        sx = 1 if s == 'l' else -1; h, k, a = A['thigh_' + s], A['calf_' + s], A['foot_' + s]; ax = [h + L3(sx * .004, .006, .10), h + L3(sx * .006, .006, 0), k + L3(sx * .006, .004, 0), k + (a - k) * .66]
        T[s] = vol.Tube(BV[(leg > .5) & sd[s] & (BV[:, 2] < .90)], ax, lambda t: I(t, [0, .18, .5, .72, .88, 1], [.012, .026, .040, .042, .030, .010] if not FIELD else [.010, .016, .022, .024, .022, .010]), 150, (1, 0, 0), (3, 4), rmax=.17, rmin=lambda t: I(t, [0, .3, .5, .66, .84, 1], [.0, .10, .108, .104, .088, .060] if not FIELD else [.0, .0, .078, .084, .080, .060]), ends=(0, .12))
    hip = vol.Tube(BV[(arm < .3) & (BV[:, 2] > .80)], [(0, .010, .760 if not FIELD else .835), (0, .010, .95), (0, .006, 1.10)], lambda t: I(t, [0, .4, .75, 1], [.030, .028, .012, .005] if not FIELD else [.018, .018, .010, .005]), 90, (1, 0, 0), (3, 3), rmax=.32)
    fn = lambda Q: vol.smin(vol.smin(T['l'].dist(Q)[0], T['r'].dist(Q)[0], .035 if not FIELD else .018), hip.dist(Q)[0], .050 if not FIELD else .035)
    P, F = vol.surface(fn, (-.36, -.24, .245), (.36, .30, 1.12), .0050, 1.2, .0056); P, F = vol.biggest(P, F); o = C.obj('seroual', P, F.tolist()); C.trim(o, (0, 0, TOP), (0, 0, 1)); C.trim(o, (0, 0, END), (0, 0, -1)); log('volume', len(o.data.vertices))
    P = C.verts(o); F = np.array([[q[0], q[i], q[i + 1]] for q in (list(p.vertices) for p in o.data.polygons) for i in range(1, len(q) - 1)]); P, F = vol.remesh(P, F, .0062, 4); bpy.data.objects.remove(o); o = C.obj(which, P, F.tolist()); FD = under(); x, y, z = P.T; pat = P.copy(); pat[:, 2] -= .040 * ss(z, 1.0, .80) + .050 * ss(z, .74, .56) + .110 * ss(z, .54, .34)
    for s in 'lr':                                                           # wider round each leg than the cuff and the waist leave it
        sx = 1 if s == 'l' else -1; h, k, a = A['thigh_' + s], A['calf_' + s], A['foot_' + s]; m = (x * sx > 0); cx = np.stack([np.interp(z, [a[2], k[2], h[2]], [q0[j], q1[j], q2[j]]) for j, (q0, q1, q2) in enumerate(((a, k, h), (a, k, h)))], 1); g = 1 + (np.interp(z, [.29, .36, .55, .80, .92, 1.0], [1.50, 1.45, 1.32, 1.22, 1.12, 1.0] if not FIELD else [1.25, 1.24, 1.16, 1.12, 1.08, 1.0]) - 1) * ss(abs(x), .0, .06); FD.cuff(cx[np.abs(z - .325) < .006].mean(0), .325, .018, .012); pat[m, :2] = cx[m] + (P[m, :2] - cx[m]) * g[m, None]
        th = np.arctan2(x - cx[:, 0], -(y - cx[:, 1])); wv = np.sin(th * 9 + 1.7 * np.sin(z * 11) + sx) * np.interp(z, [.30, .42, .80, .95], [1, 1, .6, 0]); P2 = D.vnorm(P, F) * (.005 * wv)[:, None]; P = np.where(m[:, None], P + P2, P)
    hold = (z > 1.045) * .05; X = P + D.vnorm(P, F) * (.003 * wander(P, .12, 4))[:, None]; kw = dict(hold=hold, target=P, sub=SUB, g=GR, bend=BENDS, thick=.004, note=which); X = D.run(X, F, FD, pat, seconds=SEC, **kw); X = D.run(X, F, FD, pat, seconds=.25, damp=60, **kw); X = D.smooth(X, F, 2, FD, .0035); C.put(o, X); finish(o, OUT, (.40, .42, .46, 1), (0, 45, 110, 180), .66, 1.0)

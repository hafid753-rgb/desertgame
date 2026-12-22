"""Trousers, shirt, coat: loose volumes round the man, cut open and draped. python3 wear.py <pants|shirt|coat> [frames]"""
import sys, time
from lib import *
import cloth as C, vol
from shapes import ss, nrm, Surf
which = sys.argv[1]; FR = int(sys.argv[2]) if len(sys.argv) > 2 else 0; BEND = float(sys.argv[3]) if len(sys.argv) > 3 else 60; t0 = time.time(); f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; R = reom(); clear()
bump = lambda a, c, w: np.exp(-((a - c) / w) ** 2); I = lambda x, xs, ys: float(np.interp(x, xs, ys)); L3 = lambda *a: np.array(a, float)


def wander(P, scale, seed):
    r = np.random.default_rng(seed); o = 0
    for k in range(6): d = nrm(r.normal(size=3)); o = o + np.sin(P @ d * (6.283 / scale) * (.6 + .28 * k) + r.uniform(0, 6.28)) / (1 + .2 * k)
    return o / 3.6


legF = [q for q, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)]; body = C.obj('body', V, legF); C.subdiv(body, 2); BV = C.verts(body)
from scipy.spatial import cKDTree
near = cKDTree(V).query(BV, k=3)[1]; wt = lambda *p: sum(B[k] for k in B if k.startswith(p))[near].mean(1)
arm, leg, head = wt('upperarm', 'lowerarm', 'hand', 'thumb', 'index', 'middle', 'ring', 'pinky'), wt('thigh', 'calf', 'foot', 'ball'), wt('head', 'neck')
sd = {'l': BV[:, 0] > 0, 'r': BV[:, 0] < 0}


def sleeve(s, ease, end, rmin=None):
    a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; top = a + nrm(a - e) * .035; ax = [top, a, e, e + (h - e) * end]; return vol.Tube(BV[(arm > .5) & sd[s]], ax, ease, 150, (0, 1, 0), (2.5, 2.5), rmax=.12, rmin=rmin, ends=(.0, .06))


def finish(o, name, col, views, z, h):
    P = C.verts(o); F = np.array([[q[0], q[i], q[i + 1]] for q in (list(p.vertices) for p in o.data.polygons) for i in range(1, len(q) - 1)]); np.save('work/%s.npy' % name, dict(V=P, F=F), allow_pickle=True); print('DONE', name, len(P), 'verts', round(time.time() - t0), 's'); body.color = (.55, .38, .28, 1); o.color = col; sys.path.insert(0, '.'); import view
    view.shots('out/w_' + name, [(a, z, h) for a in views], (640, 800)); sheet(['out/w_%s_%d.jpg' % (name, i) for i in range(len(views))], 'out/w_%s.jpg' % name, len(views))


if which == 'pants':
    TOP, END = 1.075, .305; T = {}
    for s in 'lr':
        sx = 1 if s == 'l' else -1; h, k, a = A['thigh_' + s], A['calf_' + s], A['foot_' + s]; ax = [h + L3(sx * .004, .006, .10), h + L3(sx * .004, .006, 0), k + L3(0, .004, 0), k + (a - k) * .62]
        T[s] = vol.Tube(BV[(leg > .5) & sd[s] & (BV[:, 2] < .90)], ax, lambda t: I(t, [0, .18, .5, .72, .86, 1], [.010, .012, .017, .019, .017, .009]), 150, (1, 0, 0), (3, 3), rmax=.16, rmin=lambda t: I(t, [0, .5, .66, .84, 1], [.0, .070, .080, .080, .066]), ends=(0, .12))
    hip = vol.Tube(BV[(arm < .3) & (BV[:, 2] > .80)], [(0, .010, .835), (0, .010, .95), (0, .006, 1.10)], lambda t: I(t, [0, .3, .7, 1], [.016, .017, .010, .005]), 70, (1, 0, 0), (3, 3), rmax=.30)
    fn = lambda Q: vol.smin(vol.smin(T['l'].dist(Q)[0], T['r'].dist(Q)[0], .018), hip.dist(Q)[0], .035)
    P, F = vol.surface(fn, (-.31, -.20, .27), (.31, .25, 1.12), .0045, 1.2, .0052); P, F = vol.biggest(P, F); o = C.obj('pants', P, F.tolist()); C.trim(o, (0, 0, TOP), (0, 0, 1)); C.trim(o, (0, 0, END), (0, 0, -1)); print('volume', len(o.data.vertices), round(time.time() - t0))
    C.collider(body, .003); P = C.verts(o); z = P[:, 2]; pin = np.maximum((z > 1.055) * 1.0, (z < .335) * 1.0); pat = P.copy(); pat[:, 2] -= .018 * ss(z, 1.0, .84) + .022 * ss(z, .74, .56) + .075 * ss(z, .54, .36); pat[:, :2] += (.0045 * np.stack([wander(P, .16, 1), wander(P, .16, 2)], 1)) * ss(z, 1.04, .98)[:, None]
    grow = np.clip(.004 + .006 * wander(P, .30, 5), 0, None); C.drape(o, pin, max(grow.max(), 1e-3), FR or 80, stiff=40, bend=9, mass=.5, grow_group=grow / max(grow.max(), 1e-3), pattern=pat, quality=6, self_dist=0); finish(o, 'pants', (.40, .36, .30, 1), (0, 45, 110, 180), .68, 1.0)
elif which == 'shirt':
    tr = vol.Tube(BV[(arm < .5) & (head < .8) & (BV[:, 2] > .88)], [(0, .008, .93), (0, .010, 1.10), (0, .022, 1.30), (0, .050, 1.50), (0, .052, 1.60)], lambda t: I(t, [0, .25, .5, .75, .88, 1], [.012, .020, .015, .009, .006, .005]), 170, (1, 0, 0), (2.5, 2.5), rmax=.30)
    sl = {s: sleeve(s, lambda t: I(t, [0, .3, .6, 1], [.008, .011, .013, .010]), .90, lambda t: I(t, [0, .5, .8, 1], [0, .050, .046, .040])) for s in 'lr'}
    fn = lambda Q: vol.smin(vol.smin(tr.dist(Q)[0], sl['l'].dist(Q)[0], .030), sl['r'].dist(Q)[0], .030)
    P, F = vol.surface(fn, (-.62, -.20, .92), (.62, .25, 1.62), .0045, 1.1, .0050); P, F = vol.biggest(P, F); o = C.obj('shirt', P, F.tolist()); C.trim(o, (0, 0, .955), (0, 0, -1)); C.trim(o, (0, .055, 1.565), (0, -.55, 1))
    for s in 'lr': e, h = A['lowerarm_' + s], A['hand_' + s]; C.trim(o, e + (h - e) * .84, h - e)
    print('volume', len(o.data.vertices), round(time.time() - t0)); C.collider(body, .003); P = C.verts(o); x = abs(P[:, 0]); am = ss(x, .175, .29); pat = P.copy(); pin = ((P[:, 2] > 1.535) & (x < .10)) * 1.0; pin = np.maximum(pin, (P[:, 2] < .985) * (x < .3)); pat[:, 2] -= .030 * ss(P[:, 2], 1.42, 1.02) * (1 - am)
    for s in 'lr':
        m = (P[:, 0] > 0) if s == 'l' else (P[:, 0] < 0); a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; u, v = nrm(e - a), nrm(h - e); ta, tb = (P - a) @ u / np.linalg.norm(e - a), (P - e) @ v / np.linalg.norm(h - e); m &= am > 0; pat[m] += u * (.026 * ss(ta[m], .1, 1))[:, None] + v * (.050 * ss(tb[m], 0, .82))[:, None]; pin = np.maximum(pin, (m & (tb > .80)) * 1.0)
    grow = np.clip(.004 + .006 * wander(P, .25, 6), 0, None); C.drape(o, pin, grow.max(), FR or 60, stiff=18, bend=1.6, mass=.22, grow_group=grow / grow.max(), pattern=pat, quality=5, self_dist=0); finish(o, 'shirt', (.30, .30, .30, 1), (0, 45, 110, 180), 1.28, 1.0)
elif which == 'coat':
    SH, PA = np.load('work/shirt.npy', allow_pickle=True).item(), np.load('work/pants.npy', allow_pickle=True).item(); BELT = 1.045
    # what it goes over: shirt and trousers and the body, as points
    PT = np.concatenate([BV[(arm < .5) & (head < .8) & (BV[:, 2] > .40)], SH['V'][abs(SH['V'][:, 0]) < .19], PA['V'][PA['V'][:, 2] > .45]])
    tr = vol.Tube(PT, [(0, .012, .50), (0, .012, .80), (0, .010, 1.10), (0, .022, 1.30), (0, .050, 1.50), (0, .054, 1.60)], lambda t: I(t, [0, .18, .36, .50, .60, .75, .90, 1], [.052, .036, .021, .014, .015, .013, .009, .007]), 230, (1, 0, 0), (5, 5), rmax=.36)
    AR = np.concatenate([BV[arm > .5], SH['V'][abs(SH['V'][:, 0]) > .22]]); sl = {}
    for s in 'lr':
        a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; q = AR[(AR[:, 0] > 0) if s == 'l' else (AR[:, 0] < 0)]; top = a + nrm(a - e) * .040
        sl[s] = vol.Tube(q, [top, a, e, e + (h - e) * .92], lambda t: I(t, [0, .3, .6, 1], [.009, .011, .011, .009]), 150, (0, 1, 0), (3, 3), rmax=.13, rmin=lambda t: I(t, [0, .5, .8, 1], [0, .058, .052, .047]), ends=(0, .06))
    fn = lambda Q: vol.smin(vol.smin(tr.dist(Q)[0], sl['l'].dist(Q)[0], .036), sl['r'].dist(Q)[0], .036)
    P, F = vol.surface(fn, (-.62, -.32, .49), (.62, .36, 1.63), .0050, 1.2, .0056); P, F = vol.biggest(P, F); print('volume', len(P), round(time.time() - t0))
    # ---- cuts: neck, front, hem with tears, vents, sleeves
    x, y, z = P.T; am = ss(abs(x), .19, .27) * (z > .93); th = np.degrees(np.arctan2(x, -(y - .012)))        # 0 front, 90 his left, 180 back
    s = np.where(z > 1.36, (np.hypot(x / .092, (y - .046) / .092) - 1) * .09, 1.0)                              # the neck: an oval hole
    gap = np.interp(z, [.50, .75, .95, 1.045, 1.12, 1.25, 1.38, 1.50], [.080, .052, .018, .008, .012, .028, .056, .084]); wob = .0014 * np.sin(z * 41) + .0010 * np.sin(z * 90 + 1); fr = np.where(y < .02, abs(x - .012 - wob) - gap, 1.0); s = np.minimum(s, fr)
    hem = .610 + .018 * np.sin(np.radians(th) * 2 + 1) + .014 * np.sin(np.radians(th) * 5) + .006 * np.sin(np.radians(th) * 17 + 2) + .0035 * np.sin(np.radians(th) * 43) - .030 * ss(abs(th), 110, 170)
    for a0, w, d in ((-152, 5.5, .115), (-118, 3.6, .060), (-72, 4.8, .135), (-34, 3.0, .055), (28, 4.0, .080), (63, 3.2, .050), (104, 5.2, .125), (141, 3.4, .070), (168, 4.2, .055)): q = abs((th - a0 + 180) % 360 - 180); hem = np.maximum(hem, .600 + d * np.clip(1 - q / w, 0, 1) ** .8 * (1 + .12 * np.sin(z * 160)))
    s = np.minimum(s, np.where(am < .5, z - hem, 1.0)); vent = lambda c, zt: np.where((z < zt) & (am < .5), np.radians(abs((th - c + 180) % 360 - 180)) * np.hypot(x, y - .012) - .0035 * np.clip((zt - z) / .06, 0, 1), 1.0); s = np.minimum(s, vent(180, .925)); s = np.minimum(s, vent(97, .800)); s = np.minimum(s, vent(-93, .845))
    for sd_, cutt, amp in (('l', .80, .0), ('r', -.60, 1.0)):
        a, e, h = A['upperarm_' + sd_], A['lowerarm_' + sd_], A['hand_' + sd_]; ax = nrm(h - e) if cutt > 0 else nrm(e - a); p0 = e + (h - e) * cutt if cutt > 0 else e + (e - a) * cutt; q = P - p0; t_ = q @ ax; u_ = nrm(np.cross(ax, [0, 0, 1.])); w_ = np.cross(ax, u_); ph = np.arctan2(q @ u_, q @ w_); rag = amp * (.016 * np.sin(3 * ph + 1) + .010 * np.sin(7 * ph + 2) + .006 * np.sin(15 * ph)) - amp * .038 * np.clip(1 - abs(np.angle(np.exp(1j * (ph - 1.2)))) / .30, 0, 1)
        m = ((x > 0) if sd_ == 'l' else (x < 0)) & (am > .5); s = np.where(m, np.minimum(s, -t_ + rag), s)
    P, F = vol.clip(P, F, s); P, F = vol.biggest(P, F); o = C.obj('coat', P, F.tolist()); print('cut', len(P))
    # ---- drape: over shirt and trousers, held by neck, shoulders and belt
    for n_, g in (('sh', SH), ('pa', PA)): q = C.obj(n_, g['V'], g['F'].tolist()); C.collider(q, .0035)
    C.collider(body, .004); P = C.verts(o); x, y, z = P.T; am = ss(abs(x), .19, .27) * (z > .93); pat = P.copy(); pat[:, 2] -= .016 * ss(z, 1.40, 1.07) * (1 - am); pat[z < BELT, 2] -= (.016 * (1 - am))[z < BELT]
    for sd_, mx in (('l', .036), ('r', .0)):
        m = ((x > 0) if sd_ == 'l' else (x < 0)) & (am > 0); a, e, h = A['upperarm_' + sd_], A['lowerarm_' + sd_], A['hand_' + sd_]; u, v = nrm(e - a), nrm(h - e); ta, tb = (P - a) @ u / np.linalg.norm(e - a), (P - e) @ v / np.linalg.norm(h - e); pat[m] += u * (.016 * ss(ta[m], .1, 1))[:, None] + v * (mx * ss(tb[m], 0, .78))[:, None]
        if sd_ == 'l': cuff = m & (tb > .755)
    ring = np.abs(z - BELT) < .013; cs_ = cKDTree(SH['V'][abs(SH['V'][:, 0]) < .2]); Q = P.copy(); wB = np.exp(-((z - BELT) / .030) ** 2) * (1 - am); c0 = L3(0, .012, 0); d2 = nrm((P - c0) * [1, 1, 0]); ang = np.arctan2(d2[:, 1], d2[:, 0]); bz = np.concatenate([SH['V'], PA['V'], BV[arm < .3]]); bz = bz[(abs(bz[:, 2] - BELT) < .02) & (abs(bz[:, 0]) < .22)]; br = np.hypot(bz[:, 0], bz[:, 1] - .012); ba = np.arctan2(bz[:, 1] - .012, bz[:, 0]); lut = np.array([br[abs(np.angle(np.exp(1j * (ba - a_)))) < .12].max() for a_ in np.linspace(-np.pi, np.pi, 90)]); rr = np.interp(ang, np.linspace(-np.pi, np.pi, 90), lut) + .0085; r0 = np.hypot(P[:, 0], P[:, 1] - .012); Q[:, :2] = c0[:2] + (P[:, :2] - c0[:2]) * (1 - wB + wB * rr / np.maximum(r0, 1e-6))[:, None]
    C.put(o, Q); neck = (z > 1.40) & (np.hypot(x / .092, (y - .046) / .092) < 1.16); pin = np.maximum(ring * (1 - am), neck * 1.0); pin = np.maximum(pin, cuff * 1.0); edge_ = (z > 1.09) & (z < 1.52) & (y < .0) & (abs(x - .012) - np.interp(z, [.50, .75, .95, 1.045, 1.12, 1.25, 1.38, 1.50], [.080, .052, .018, .008, .012, .028, .056, .084]) < .012) & (am < .5); pin = np.maximum(pin, edge_ * .35)
    grow = np.clip(.001 + .004 * wander(P, .34, 6), 0, None); C.drape(o, pin, grow.max(), FR or 80, stiff=60, bend=BEND, mass=.6, grow_group=grow / grow.max(), pattern=pat, quality=7, self_dist=0); finish(o, 'coat', (.42, .36, .28, 1), (0, 40, 90, 180), 1.05, 1.18)

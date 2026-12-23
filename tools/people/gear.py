"""What they carry, laid on what they wear: a chest rig of three magazine pouches, cartridge belts, tyre-soled sandals.
python3 gear.py <scavenger pipeline dir> <rig|cross|sandals> <garment ...> [out=name] -> <dir>/work/w_<name>.npy  [parts: part, V, F, mat, st]
Garments are work/<g>.npy; `body` is his skin."""
import os, sys
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); what = sys.argv[2]; opt = dict(a.split('=') for a in sys.argv[3:] if '=' in a); on = [a for a in sys.argv[3:] if '=' not in a and a != 'look']
from lib import *
import cloth as C, stuffed
from kitlib import *
f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; R = np.load('work/reom.npy', allow_pickle=True).item(); clear(); parts = []; L3 = A3; C0 = L3(0, .012, 0); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True).item(); tris = lambda F: [list(map(int, q)) for q in F]
def put(p, **kw):
    for q in (p if isinstance(p, list) else [p]): parts.append(tag(q, **kw))
def cut_(g, k): F = [q for q in tris(g['F']) if k(np.asarray(g['V'])[q].mean(0))]; return dict(V=np.asarray(g['V'], float), F=F)
skin = dict(V=V, F=[q for q, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)]); wear = [skin if n == 'body' else ld(n) for n in on]


def at(surf, a, z, r0=.40, c=C0): t = np.radians(a); d = L3(np.sin(t), -np.cos(t), 0); h, n = surf.ray(c + L3(0, 0, z) + d * r0, -d, r0); return h, d
def ring(surf, zf, n=80): P = [at(surf, a, zf(a))[0] for a in np.linspace(0, 360, n, endpoint=False)]; return np.array([p for p in P if p is not None])
def frame(up, out): out = nrm(np.asarray(out, float)); up = nrm(np.asarray(up, float) - out * np.dot(up, out)); return np.stack([np.cross(up, out), up, out], 1)


def pouch(c, up, out, w, h, d, name, flap=.40, toggle=True, mat='Canvas'):
    """A soft box, a flap over the front, a wooden toggle in a loop: the chest rig every fighter here has worn."""
    M = frame(up, out); c = np.asarray(c, float) + M[:, 2] * d / 2; sd = len(parts); P, F = stuffed.fill(w * .96, h * .97, d * .92, 18, grow=.045, seed=sd); P[:, 0] *= 1 - .05 * P[:, 1] / h; put(dict(V=P @ M.T + c, F=F), mat=mat, part=name + '_box'); r = np.random.default_rng(sd)
    nu, nv = 11, 15; u = np.linspace(-1, 1, nu); prof = resample(np.array([(-d / 2 + .004, h / 2 + .0032, 0), (0, h / 2 + .0040, 0), (d / 2 - .004, h / 2 + .0030, 0), (d / 2 + d * .05 + .0036, h / 2 - .008, 0), (d / 2 + d * .10 + .0042, h / 2 - h * flap * .5, 0), (d / 2 + d * .11 + .0048, h / 2 - h * flap, 0)]), .001); s = np.linspace(0, len(prof) - 1, nv).astype(int); G = np.zeros((nv, nu, 3))
    for i, k in enumerate(s): t = i / (nv - 1); ww = (w / 2 + .0025) * (1 + .02 * t); drop = .012 * (1 - np.abs(u) ** 2.2) * ss(t, .7, 1); bend = (abs(u) ** 4) * .003 * ss(t, .35, .6); G[i] = np.stack([u * ww * (1 - .05 * ss(t, .85, 1) * abs(u) ** 6), prof[k, 1] - drop, prof[k, 0] - bend + .0012 * np.sin(u * 5 + r.uniform(0, 6)) * t], 1)
    g = shell(G, .0024); put(dict(V=g['V'] @ M.T + c, F=fix(g['V'], g['F']), st=g['st']), mat=mat, part=name + '_flap'); zf = d / 2 + d * .11 + .0058; y = h / 2 - h * flap * .80
    if toggle:
        q = np.array([[0, h / 2 - h * flap * .25, zf - .003], [0, y + .012, zf], [0, y - .010, zf + .0015], [0, y - .030, d / 2 + d * .06]]) @ M.T + c; q = spline(q, .005); put(strap(q, np.repeat(M[:, 2][None], len(q), 0), np.repeat(M[:, 0][None], len(q), 0), .011, .0018), mat='Webbing', part=name + '_strap')
        T = np.array([[x, y - .012, zf + .0060] for x in np.linspace(-.016, .016, 7)]) @ M.T + c; put(tube(T, [.0025, .0045, .0050, .0044, .0050, .0045, .0025], 8), mat='Wood', part=name + '_toggle')


if what == 'rig':
    up_ = lambda p: 1.0 < p[2] < 1.62 and abs(p[0]) < .25; trunk = Surf(*[cut_(g, up_) for g in wear]); ZP = float(opt.get('z', 1.232)); H, W, Dp = .176, .080, .040
    zr = lambda a: ZP - .040 + .012 * np.cos(np.radians(a)); p, n, s = lay(trunk, ring(trunk, zr), .034, .0022, .010, True, 50); put(strap(p, n, s, .034, .0032, True), mat='Webbing', part='rig_belt')
    # the panel the pouches are sewn to
    G = np.array([[(lambda h: h[0] + h[1] * .0045)(at(trunk, a, z)) for z in np.linspace(ZP - .100, ZP + .105, 9)] for a in np.linspace(-62, 62, 27)]); from scipy.ndimage import gaussian_filter as GF; G = np.stack([GF(G[..., k], (1.6, 1.6), mode='nearest') for k in range(3)], -1); g = shell(G[:, ::-1] if True else G, .0030); put(dict(V=g['V'], F=fix(g['V'], g['F']), st=g['st']), mat='Canvas', part='rig_panel'); front = Surf(dict(V=g['V'], F=g['F']), *[cut_(q, up_) for q in wear])
    for a, w, h, d, z, nm in ((-27, W, H, Dp, ZP, 'mag_r'), (0, W, H, Dp, ZP, 'mag_m'), (27, W, H, Dp, ZP, 'mag_l'), (-55, .058, .092, .032, ZP - .036, 'small_r'), (55, .058, .092, .032, ZP - .036, 'small_l')): c, o = at(front, a, z); c2, _ = at(front, a, z + h * .35); c1, _ = at(front, a, z - h * .35); up = nrm(c2 - c1); out = nrm(o - up * (o @ up)); mid = max(((c, o), (c1, o), (c2, o)), key=lambda q: (q[0] - (c1 + c2) / 2) @ out)[0]; pouch((c1 + c2) / 2 + out * max((mid - (c1 + c2) / 2) @ out, 0) + out * .001, up, out, w, h, d, 'rig_' + nm, .40 if h > .1 else .5)
    for sx in (1, -1):                                                        # the straps cross on his back
        P = [q for q in (front.ray(L3(sx * x, -.5, z), (0, 1, 0), .9)[0] for x, z in ((.074, ZP + .096), (.082, 1.385), (.091, 1.435), (.099, 1.480))) if q is not None]; h, _ = trunk.ray(L3(sx * .108, .055, 1.75), (0, 0, -1), .5); P.append(h); h, _ = trunk.ray(L3(sx * .100, .110, 1.75), (0, 0, -1), .5); P += [h, at(trunk, 180 - sx * 24, 1.44)[0], at(trunk, 180, 1.352)[0], at(trunk, 180 + sx * 24, 1.27)[0], at(trunk, 180 + sx * 33, zr(180))[0]]
        p, n, s = lay(trunk, P, .034, .0028 + .003 * (sx < 0), .010, False, 40); put(strap(p, n, s, .034, .0030), mat='Webbing', part='rig_strap_' + ('l' if sx > 0 else 'r'))
elif what == 'cross':
    up_ = lambda p: .90 < p[2] < 1.62 and abs(p[0]) < .27; trunk = Surf(*[cut_(g, up_) for g in wear]); lift0 = .003
    for k, sx in enumerate((1, -1)):
        top, _ = trunk.ray(L3(sx * .105, .060, 1.75), (0, 0, -1), .5); P = [top, at(trunk, sx * 27, 1.44)[0], at(trunk, sx * 10, 1.335)[0], at(trunk, -sx * 14, 1.245)[0], at(trunk, -sx * 48, 1.150)[0], at(trunk, -sx * 88, 1.095)[0], at(trunk, -sx * 128, 1.130)[0], at(trunk, 180 + sx * 16, 1.245)[0], at(trunk, 180 - sx * 10, 1.365)[0], at(trunk, 180 - sx * 27, 1.46)[0]]
        p, n, s = lay(trunk, P, .052, lift0 + .010 * k, .009, True, 50); put(strap(p, n, s, .052, .0040, True), mat='Leather', part='cross_%d' % k); d = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.r_[p, p[:1]], axis=0), axis=1))]; step = .0152
        for j in range(int(d[-1] / step)):                                   # rounds in their loops, brass up, all along the front
            t = j * step; i = int(np.searchsorted(d, t) - 1) % len(p); c, nn, ss_ = p[i], n[i], s[i]; ang = np.degrees(np.arctan2(c[0], -(c[1] - .012)))
            if c[2] > 1.475 or abs(ang) > 112: continue
            ax = nrm(ss_ * (1 if ss_[2] > 0 else -1)); o = c + nn * (.0040 + .0060); P2 = [(0, -.030), (.0052, -.030), (.0052, -.028), (.0048, -.0275), (.0056, -.026), (.0053, .006), (.0037, .012), (.0037, .020), (.0024, .027), (.0004, .031)]; q = lathe(P2, o, ax, nn, 9); put(dict(V=q['V'], F=fix(q['V'], q['F'])), mat='Brass', part='round'); w = L3(*nrm(np.cross(ax, nn)))
            q0 = [c + w * x + nn * y for x, y in ((-.0085, .0042), (-.0066, .0100), (0, .0160), (.0066, .0100), (.0085, .0042))]; q0 = spline(q0, .0035); tt = nrm(np.gradient(q0, axis=0)); N_ = nrm(np.cross(np.repeat(ax[None], len(q0), 0), tt)); N_ = N_ * np.sign((N_ * nn).sum(1).mean()); put(strap(q0, N_, np.repeat(ax[None], len(q0), 0), .020, .0014), mat='Leather', part='round_loop')
elif what == 'sandals':
    for s in 'lr':
        sx = 1 if s == 'l' else -1; m = (V[:, 0] * sx > 0) & (V[:, 2] < .16); q = V[m]; low = q[:, 2].min(); fo = q[q[:, 2] < low + .030]; from scipy.spatial import ConvexHull
        h = fo[:, :2][ConvexHull(fo[:, :2]).vertices]; c = h.mean(0); h = c + (h - c) * (1 + .007 / np.linalg.norm(h - c, axis=1, keepdims=True)); hp = resample(spline(np.c_[np.r_[h, h[:1]], np.zeros(len(h) + 1)], .004), .006)[:-1]; n = len(hp); top = low + .0015
        rows = [(0, .97), (.003, 1.0), (.010, 1.0), (.0112, .985), (.0125, .985), (.0137, 1.0), (top - .003, 1.0), (top, .985)]; VV = np.concatenate([np.c_[c + (hp[:, :2] - c) * k, np.full(n, z)] for z, k in rows]); F = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(len(rows) - 1) for j in range(n)]; k0 = len(VV); VV = np.r_[VV, [[*c, 0]], [[*c, top]]]; F += [[(j + 1) % n, j, k0] for j in range(n)] + [[(len(rows) - 1) * n + j, (len(rows) - 1) * n + (j + 1) % n, k0 + 1] for j in range(n)]; put(dict(V=VV, F=fix(VV, F)), mat='Tyre', part='sandal_sole_' + s, side=s)
        foot = Surf(dict(V=V, F=[f_ for f_, mm in zip(R['F'], R['mi']) if mm == 6 and V[f_].mean(0)[0] * sx > 0 and V[f_].mean(0)[2] < .24])); ank, bal = A['foot_' + s], A['ball_' + s]; ax = nrm(np.r_[(bal - ank)[:2], 0]); side = np.array([-ax[1], ax[0], 0])
        def arch(c, tilt, w, nm, zlow=top - .004):
            P = []
            for a in np.linspace(-1, 1, 17):
                t = a * np.pi / 2; d = side * np.sin(t) + L3(0, 0, 1) * np.cos(t) * .9 + ax * tilt * np.cos(t); o = c + d * .16; r_, _ = foot.ray(o, -nrm(d), .2)
                if r_ is not None and r_[2] > zlow: P.append(r_)
            if len(P) < 4: return
            P = np.array(P); e0, e1 = P[0], P[-1]; P = np.r_[[[*(e0[:2] - nrm(side)[:2] * .002), zlow]], P, [[*(e1[:2] + nrm(side)[:2] * .002), zlow]]]; p, nn, ss_ = lay(foot, P, w, .0016, .007, False, 24); put(strap(p, nn, ss_, w, .0026), mat='Leather', part='sandal_%s_%s' % (nm, s), side=s)
        gr = low + .012; arch(np.r_[(bal + ax * .012)[:2], gr], -.1, .030, 'toe'); arch(np.r_[(bal - ax * .045)[:2], gr], .1, .026, 'mid'); arch(np.r_[(ank + ax * .030)[:2], gr + .012], .55, .022, 'ankle')
        P = []                                                                # round the heel
        for a in np.linspace(-1.25, 1.25, 15): d = -ax * np.cos(a) + side * np.sin(a); r_, _ = foot.ray(np.r_[(ank)[:2], .062] + d * .14, -d, .14); P.append(r_) if r_ is not None else 0
        p, nn, ss_ = lay(foot, np.array(P), .018, .0016, .007, False, 24); put(strap(p, nn, ss_, .018, .0026), mat='Leather', part='sandal_heel_' + s, side=s)
name = opt.get('out', what); np.save('work/w_%s.npy' % name, parts, allow_pickle=True); print('>>', name, len(parts), 'parts', sum(len(q[1]) - 2 if isinstance(q, tuple) else sum(len(f) - 2 for f in q['F']) for q in parts), 'triangles')
if 'look' in sys.argv:
    import view; cols = dict(Canvas=(.42, .38, .26, 1), Webbing=(.30, .27, .18, 1), Leather=(.24, .13, .07, 1), Brass=(.75, .55, .22, 1), Wood=(.45, .28, .14, 1), Tyre=(.07, .07, .07, 1)); view.mesh('skin', V, skin['F'], (.5, .35, .26, 1))
    for g in wear:
        if g is not skin: view.mesh('g', g['V'], tris(g['F']), (.62, .68, .74, 1))
    for q in parts: view.mesh(q['part'], q['V'], tris(q['F']), cols[q['mat']], smooth=q['mat'] != 'Tyre')
    vw = [(0, 1.28, .62), (50, 1.28, .62), (180, 1.28, .62)] if what != 'sandals' else [(20, .09, .30), (80, .09, .30), (200, .09, .30)]; view.shots('/tmp/gr_' + name, vw, (640, 640)); sheet(['/tmp/gr_%s_%d.jpg' % (name, i) for i in range(3)], '/tmp/gr_%s.jpg' % name, 3)

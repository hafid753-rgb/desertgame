"""North's jacket and trousers. python3 garments.py <jacket|pants> <rig.npy> <body.npy> <out.npy>"""
import sys, os
import numpy as np, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cloth as C

which, rigf, bodyf, out = sys.argv[1:5]
rig, b = np.load(rigf, allow_pickle=True).item(), np.load(bodyf, allow_pickle=True).item()
bpy.ops.wm.read_factory_settings(use_empty=True)
H = lambda n: rig[n][0]
body = C.obj('body', b['V'], [f for f, g in zip(b['F'], b['G']) if g == 'body'])
C.collider(body)


def ss(a, x, y):
    t = np.clip((a - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)


BOOT = (.166, .075, .054)       # middle and inner radius of his boot's top


def bump(a, c, w):
    return np.exp(-((a - c) / w) ** 2)


BEND = float(os.environ.get('BEND', 12))


def wander(P, scale, seed):
    """Smooth noise, -1..1: no two sides fold alike."""
    r = np.random.default_rng(seed); out = 0
    for k in range(5):
        d = r.normal(size=3); d /= np.linalg.norm(d); out = out + np.sin(P @ d * (6.283 / scale) * (0.7 + 0.25 * k) + r.uniform(0, 6.28))
    return out / 5


if which == 'jacket':
    def keep(c):
        s = 'l' if c[0] > 0 else 'r'; e, h = H('lowerarm_' + s), H('hand_' + s); t = (c - e) @ (h - e) / ((h - e) @ (h - e))
        return c[2] > 0.85 and not (abs(c[0]) > .3 and t > 0.62)
    G, F, _ = C.cut(b, keep); o = C.obj('jacket', G, F); C.subdiv(o, 2)
    CUFF, HEM, BELT = 0.40, 0.905, 1.055
    C.trim(o, (0, 0, HEM), (0, 0, -1)); C.trim(o, (0, 0.02, 1.575), (0, -0.25, 1))
    for s in 'lr':
        e, h = H('lowerarm_' + s), H('hand_' + s); C.trim(o, e + (h - e) * CUFF, h - e)
    P, N = C.verts(o), C.norms(o); x = np.abs(P[:, 0])
    arm = ss(x, .175, .30); torso = 1 - arm
    chest = ss(P[:, 2], 1.30, 1.44)
    ease = .011 * torso + .013 * arm + .009 * bump(P[:, 2], 1.14, .07) * torso + .006 * ss(P[:, 2], 1.03, .97)
    ease *= 1 - .72 * ss(P[:, 2], 1.50, 1.56)
    q = P + N * ease[:, None]
    belt = bump(q[:, 2], BELT, .016) * torso
    q[:, :2] = q[:, :2] * (1 - .055 * belt)[:, None]
    C.put(o, q); P = C.verts(o)
    pin = ((P[:, 2] > 1.545) & (x < .13)) * 1.0
    pin = np.maximum(pin, (np.abs(P[:, 2] - BELT) < .011) * (torso > .5))
    pat = P.copy()
    # the pattern: longer in the sleeve below the shoulder and in the body, so
    # it has to crumple between what holds it
    long_body = .085 * ss(P[:, 2], 1.40, 1.07) * torso
    pat[:, 2] -= long_body * (P[:, 2] > BELT)
    pat[P[:, 2] <= BELT, 2] -= .050
    for s in 'lr':
        side = (P[:, 0] > 0) if s == 'l' else (P[:, 0] < 0)
        a, e, h = H('upperarm_' + s), H('lowerarm_' + s), H('hand_' + s)
        t0, r0, d0 = C.ring(o, a, e); t1, r1, d1 = C.ring(o, e, h)
        up, lo = (e - a) / np.linalg.norm(e - a), (h - e) / np.linalg.norm(h - e)
        m = side & (arm > 0)
        pat[m] += up * (.075 * ss(t0[m], .15, 1.0))[:, None] + lo * (.050 * ss(t1[m], 0, CUFF))[:, None]
        pin = np.maximum(pin, (side & (x > .3) & (t1 > CUFF - .06)) * 1.0)
    grow = .006 + .012 * ss(x, .24, .36) + .016 * bump(P[:, 2], 1.13, .06) * torso + .010 * wander(P, .5, 3)
    grow = np.clip(grow, 0, None)
    C.drape(o, pin, grow.max(), 90, stiff=30, bend=BEND, grow_group=grow / grow.max(), pattern=pat, quality=5, self_dist=0)
else:
    def keep(c):
        return .16 < c[2] < 1.12 and abs(c[0]) < .30
    G, F, _ = C.cut(b, keep); o = C.obj('pants', G, F); C.subdiv(o, 2)
    C.trim(o, (0, 0, 1.075), (0, 0, 1)); C.trim(o, (0, 0, .272), (0, 0, -1))
    P, N = C.verts(o), C.norms(o); low = ss(P[:, 2], .62, .36)
    ease = .005 + .013 * ss(P[:, 2], 1.0, .84) + .013 * low
    q = P + N * ease[:, None]; C.put(o, q)
    pin = (P[:, 2] > 1.045) * 1.0
    for s in 'lr':
        k, a = H('calf_' + s), H('foot_' + s); t, r, d = C.ring(o, k, a); q = C.verts(o)
        # tucked into the boot: a tight ring inside the shaft, the rest hangs over it
        m = ((P[:, 0] > 0) if s == 'l' else (P[:, 0] < 0)) & (P[:, 2] < .39); c = np.array([(1 if s == 'l' else -1) * BOOT[0], BOOT[1]])
        w = ss(P[m][:, 2], .385, .322); xy = q[m][:, :2] - c; dd = np.linalg.norm(xy, axis=1)
        q[m, :2] = c + xy * (1 - w * np.maximum(0, 1 - BOOT[2] / dd))[:, None]; C.put(o, q); pin = np.maximum(pin, m & (P[:, 2] < .318))
    P = C.verts(o); pat = P.copy()
    knee = ss(P[:, 2], .86, .60); shin = ss(P[:, 2], .58, .38)
    pat[:, 2] -= .060 * knee + .105 * shin + .012 * ss(P[:, 2], 1.02, .90)
    grow = .004 + .010 * bump(P[:, 2], .53, .08) + .016 * ss(P[:, 2], .46, .36) + .008 * bump(P[:, 2], .90, .05) + .010 * wander(P, .45, 5)
    grow = np.clip(grow, 0, None)
    C.drape(o, pin * 1.0, grow.max(), 90, stiff=30, bend=BEND, grow_group=grow / grow.max(), pattern=pat, quality=5, self_dist=0)
np.save(out, dict(V=C.verts(o), F=[list(p.vertices) for p in o.data.polygons]), allow_pickle=True)
print('DONE', which, len(o.data.vertices), 'verts')
if len(sys.argv) > 5:
    sys.path.insert(0, '/tmp/nw'); import view
    o.color = (.32, .36, .24, 1) if which == 'jacket' else (.36, .33, .29, 1); body.color = (.6, .5, .4, 1)
    view.shots(sys.argv[5], [(a, 1.25, 1.0) if which == 'jacket' else (a, .62, 1.05) for a in (0, 40, 100, 180)], (700, 700))

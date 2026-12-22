"""The desert scarf: bands of light cloth wound round the neck and left to
fall on the jacket and the pack straps. python3 scarf.py <kit.npy> <his neck.npy> <out.npy>"""
import os, sys
import numpy as np, bpy
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import cloth as C
from shapes import *
kitf, bodyf, out = sys.argv[1:4]
K = np.load(kitf, allow_pickle=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
J = next(p for p in K if p.get('name') == 'jacket'); st = Surf(*[p for p in K if p['bone'] == 'strap' and len(p['V']) > 300])
o = C.obj('on', J['V'], J['F']); JV, JN = C.verts(o), C.norms(o); up = np.zeros(len(JV))
for i, v in enumerate(JV):                 # the pack straps as bumps in the jacket: cloth slides over them
    if v[2] > 1.30:
        h, _ = st.ray(v + JN[i] * .045, -JN[i], .045)
        if h is not None: up[i] = (h - v) @ JN[i] + .0015
nb_ = [[] for _ in JV]
for f in J['F']:
    for q in f: nb_[q] += f
for _ in range(3): up = np.array([max(up[i], np.mean(up[x]) * .97) for i, x in enumerate(nb_)])
C.put(o, JV + JN * up[:, None]); C.collider(o, .003)
nk = np.load(bodyf, allow_pickle=True).item(); C.collider(C.obj('neck', nk['V'], nk['F']), .004)
n = 150; th = np.arange(n) / n * 2 * np.pi; front = np.cos(th) * .5 + .5          # 0 at the front
fx, fy = np.sin(th), -np.cos(th); cy, cz = .030, 1.560
# the cloth across its width: up the neck, over, down, and again
prof = [(.074, -.020), (.074, .010), (.076, .040), (.084, .054), (.096, .050), (.104, .030), (.106, .008), (.108, -.010), (.114, -.012), (.120, .006), (.126, .026), (.136, .030), (.146, .016), (.152, -.006), (.156, -.026), (.163, -.028), (.168, -.010), (.176, .004), (.187, .000), (.196, -.020), (.203, -.045), (.209, -.072)]
prof = resample(np.c_[np.array(prof), np.zeros(len(prof))], .0085)[:, :2]; m = len(prof); r0 = np.random.default_rng(5); G = []
for i, (r, z) in enumerate(prof):
    t = i / (m - 1); fr = 1 - front
    r = r * (1 - .13 * ss(t, .45, 1)); rad = r * (1 + .03 * np.sin(2 * th + 1.2 + t * 5) + .03 * np.sin(3 * th + t * 9) * t) ; ell = 1 + .05 * np.abs(fx) * t
    zz = z * (1 + .15 * np.sin(2 * th + 6 * t)) + .012 * np.sin(th + 1 + 3 * t) * (t > .2) + .008 * np.sin(5 * th + 11 * t) - .034 * fr ** 2 * (1 - t) - .060 * fr ** 3 * ss(t, .55, 1.0)
    # the shoulders fall away, the chest and back do not
    G.append(np.c_[fx * rad * ell, cy + fy * rad * (1 + .10 * fr * t), cz + zz + .012 - .030 * np.abs(fx) ** 3 * t])
V = np.concatenate(G); F = [[i * n + j, i * n + (j + 1) % n, (i + 1) * n + (j + 1) % n, (i + 1) * n + j] for i in range(m - 1) for j in range(n)]
q = V[F[2 * n]]; F = [f[::-1] for f in F]
o = C.obj('scarf', V, F); t = np.repeat(np.arange(m) / (m - 1), n); pin = (t < .001) * 1.0
nz = sum(np.sin(V @ (nrm(r0.normal(size=3)) * 6.283 / .07) + r0.uniform(0, 6)) for _ in range(5)) / 5
grow = np.clip(.05 + .06 * nz + .03 * t, .0, .12)
C.drape(o, pin, grow.max(), int(os.environ.get('FR', 45)), stiff=8, bend=.6, mass=.18, grow_group=grow / grow.max(), self_dist=.0035, quality=6)
V = C.verts(o)                              # SMOOTH: where a fold went through itself, ease it out
from mathutils.bvhtree import BVHTree
Fq = [list(p.vertices) for p in o.data.polygons]; t_ = BVHTree.FromPolygons([Vector(v) for v in V], Fq); bad = np.zeros(len(V), bool)
for a_, b_ in t_.overlap(t_):
    if not set(Fq[a_]) & set(Fq[b_]): bad[Fq[a_]] = bad[Fq[b_]] = True
print('fold crossings', int(bad.sum())); nb2 = [set() for _ in V]
for f in Fq:
    for i in f: nb2[i] |= set(f) - {i}
w_ = bad * 1.0
for _ in range(3): w_ = np.array([max(w_[i], .7 * max(w_[j] for j in x)) for i, x in enumerate(nb2)])
for _ in range(14): V = V + (np.array([V[list(x)].mean(0) for x in nb2]) - V) * (w_ * .6)[:, None]
C.put(o, V); C.subdiv(o, 1); d = o.modifiers.new('d', 'DECIMATE'); d.ratio = .42; C.apply(o, d); N = C.norms(o); V = C.verts(o); F = [list(p.vertices) for p in o.data.polygons]
np.save(out, [dict(V=V, F=F, mat='Scarf', col=(.095, .165, .245), bone='scarf', name='scarf')], allow_pickle=True); print('DONE scarf', len(V), V.min(0).round(3), V.max(0).round(3))

"""The scarf: a wide loop of cloth let fall round his neck, a point down the chest, two loose ends. python3 scarf.py [frames] -> work/scarf.npy"""
import sys, time
from lib import *
import cloth as C, vol
from kitlib import *
def coords():
    """How far along (x) and across (y) the cloth every point of the finer mesh is, in metres."""
    g = np.load('work/scarf_raw.npy', allow_pickle=True).item(); n1, n2 = g['nt'], g['nz']; t = np.tile(np.arange(n1) / n1 * 2 * np.pi, n2); v = np.repeat(np.arange(n2) / (n2 - 1), n1); o = C.obj('st', np.stack([np.cos(t), np.sin(t), v * 4], 1), g['F']); m = o.modifiers.new('s', 'SUBSURF'); m.subdivision_type = 'SIMPLE'; m.levels = m.render_levels = 1; C.apply(o, m); p = C.verts(o); bpy.data.objects.remove(o); s = np.load('work/scarf.npy', allow_pickle=True).item(); assert len(p) == len(s['V']); s['st'] = np.stack([np.arctan2(p[:, 1], p[:, 0]) / (2 * np.pi) % 1 * .90, p[:, 2] / 4 * .42], 1); s['cs'] = p[:, :2]; np.save('work/scarf.npy', s, allow_pickle=True); print('>> cloth coordinates', len(p))


if len(sys.argv) > 1 and sys.argv[1] == 'coords': coords(); sys.exit()
FR = int(sys.argv[1]) if len(sys.argv) > 1 else 70; BST, BEN = (float(sys.argv[2]), float(sys.argv[3])) if len(sys.argv) > 3 else (15, 5); t0 = time.time(); f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; R = reom(); clear(); L3 = A3
COAT, SH = [np.load('work/%s.npy' % n, allow_pickle=True).item() for n in ('coat', 'shirt')]; PK = np.load('work/pack.npy', allow_pickle=True).item()['parts']; G2 = np.load('work/gear2.npy', allow_pickle=True)
def cut_(g, k): F = [list(map(int, q)) for q in g['F'] if k(g['V'][q].mean(0))]; ids = sorted({i for q in F for i in q}); m = {i: n for n, i in enumerate(ids)}; return dict(V=np.asarray(g['V'])[ids], F=[[m[i] for i in q] for q in F])
up_ = lambda p: p[2] > 1.18 and abs(p[0]) < .30
under = [cut_(COAT, up_), cut_(SH, up_), cut_(dict(V=V, F=[q for q, m in zip(R['F'], R['mi']) if m in (3, 4, 5)]), lambda p: p[2] > 1.30 and abs(p[0]) < .30)] + [cut_(p, up_) for p in PK if p['part'].startswith(('pad_', 'sternum'))] + [cut_(p, up_) for p in G2 if p['part'].startswith(('arm0', 'arm_strap'))]; under = [q for q in under if len(q['F'])]
srf = Surf(*under)
for i, q in enumerate(under): o = C.obj('c%d' % i, q['V'], q['F']); (C.subdiv(o, 1) if i == 2 else 0); C.collider(o, .004); o.collision.cloth_friction = .5 if i == 2 else 8
nt, nz = 112, 56; th = np.arange(nt) / nt * 2 * np.pi; cy = .042; G = np.zeros((nz, nt, 3)); rng = np.random.default_rng(3)
for j, t in enumerate(th):                                                   # 0 in front, his left at 90
    dx, dy = np.sin(t), -np.cos(t); a, b = .116, .150 if dy < 0 else .126; x, y = a * dx, cy + b * dy; fr = np.clip(np.cos(t), 0, 1); hit, _ = srf.ray(L3(x, y, 1.62), (0, 0, -1), .5); zs = (hit[2] if hit is not None else 1.42) + .016
    P = [];
    if fr > .55:                                                              # the point on the chest
        low = 1.415 - .150 * ss(fr, .60, 1.0) + .010 * np.sin(5 * t)
        for z in np.linspace(low, zs - .01, 10):
            h2, _ = srf.ray(L3(x * (1.0 + .12 * (zs - z) / .15), -.5, z), (0, 1, 0), .8)
            if h2 is not None: P.append(h2 + L3(0, -.014, 0))
        P = [p for p in P if p[1] > y - .06]
    else:                                                                     # over shoulder and back: reaches outwards
        for k in np.linspace(1.30, 1.05, 5): h2, _ = srf.ray(L3(x * k, cy + (y - cy) * k, 1.75), (0, 0, -1), .6); P.append((h2 if h2 is not None else L3(x * k, cy + (y - cy) * k, zs - .02)) + L3(0, 0, .014))
    top = zs + .262 + .035 * np.sin(2 * t + .7) + .025 * np.sin(3 * t + 2) + .05 * fr; n_ = 18
    for k, z in enumerate(np.linspace(zs + .006, top, n_)): g_ = 1 + .10 * k / n_; P.append(L3(x * g_, cy + (y - cy) * g_, z))
    G[:, j] = resample(np.array(P), .004)[np.linspace(0, len(resample(np.array(P), .004)) - 1, nz).round().astype(int)]
from scipy.ndimage import gaussian_filter as GF
G = np.stack([GF(G[..., k], (.8, 2.2), mode=('nearest', 'wrap')) for k in range(3)], -1); G += rng.normal(size=G.shape) * .0003; P0 = G.reshape(-1, 3); F0 = [[k * nt + j, k * nt + (j + 1) % nt, (k + 1) * nt + (j + 1) % nt, (k + 1) * nt + j] for k in range(nz - 1) for j in range(nt)]
o = C.obj('scarf', P0, F0); K = np.repeat(np.arange(nz), nt) / (nz - 1); TH = np.tile(th, nz); pat = P0.copy(); c_ = L3(0, cy, 0); pat[:, :2] = c_[:2] + (P0[:, :2] - c_[:2]) * (1.06 + .03 * np.sin(3 * TH + 6 * K))[:, None]
C.drape(o, np.zeros(len(P0)), .001, FR, stiff=BST, bend=BEN, mass=.28, pattern=pat, quality=6, self_dist=.0040); Q = C.verts(o); np.save('work/scarf_raw.npy', dict(V=Q, F=F0, nt=nt, nz=nz), allow_pickle=True); C.subdiv(o, 1); Q = C.verts(o); np.save('work/scarf.npy', dict(V=Q, F=[list(p.vertices) for p in o.data.polygons]), allow_pickle=True); coords(); print('>> loop', round(time.time() - t0), 's', Q.min(0).round(3), Q.max(0).round(3))
clear_ = [q for q in bpy.data.objects if q.name.startswith('zz')]
sys.path.insert(0, '.'); import view
o.color = (.46, .33, .20, 1); [setattr(q, 'color', (.42, .36, .28, 1)) for q in bpy.data.objects if q.name.startswith('c')]; bpy.data.objects['c2'].color = (.5, .35, .26, 1); bpy.data.objects['c1'].color = (.46, .45, .42, 1); hd = view.mesh('head', V, [q for q in R['F'] if V[q].mean(0)[2] > 1.5], (.5, .35, .26, 1)); bpy.context.scene.display.shading.show_specular_highlight = False
view.shots('out/sc', [(0, 1.45, .56), (50, 1.45, .56), (110, 1.45, .56), (180, 1.45, .56)], (560, 560)); sheet(['out/sc_%d.jpg' % i for i in range(4)], 'out/sc.jpg', 4); print('DONE scarf', round(time.time() - t0), 's')

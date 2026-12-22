"""What finishes the clothes: pockets, buttons, patches, the rolled right sleeve, arm wraps, an amulet. python3 gear3.py -> work/gear3.npy, work/shirt2.npy"""
import sys
from lib import *
import cloth as C, vol, stuffed
from kitlib import *
f = np.load('work/fit.npy', allow_pickle=True).item(); V, B, A = f['V'], f['B'], f['A']; R = reom(); clear(); parts = []; L3 = A3; ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True).item(); COAT, SH, PA = ld('coat'), ld('shirt'), ld('pants2'); PK = np.load('work/pack.npy', allow_pickle=True).item()['parts']
def put(p, **kw):
    for q in (p if isinstance(p, list) else [p]): parts.append(tag(q, **kw))
tr_ = lambda g, k: dict(V=g['V'], F=[list(map(int, q)) for q in g['F'] if k(g['V'][q].mean(0))])
coat = Surf(dict(V=COAT['V'], F=[list(map(int, q)) for q in COAT['F']])); C0 = L3(0, .012, 0)
def at(surf, a, z, r0=.36, c=C0): t = np.radians(a); d = L3(np.sin(t), -np.cos(t), 0); h, n = surf.ray(c + L3(0, 0, z) + d * r0, -d, r0); return h, d
def smooth_n(surf, p, r=.03):
    from scipy.spatial import cKDTree
    if not hasattr(surf, 'tree'): surf.tree = cKDTree(surf.V); o = C.obj('n_', surf.V, surf.F); surf.N = C.norms(o); bpy.data.objects.remove(o)
    return nrm(surf.N[surf.tree.query_ball_point(p, r)].mean(0))


def patch(surf, c, up, w, h, tilt, part, mat, thick=.0014, sew=True, seed=0, bone='skin', n=(15, 17), out=None, lift=.0014, corner=.10, thread='Thread'):
    """Cloth sewn on: follows the folds a little less than the cloth under it, crooked edges, big stitches."""
    r = np.random.default_rng(seed); out = smooth_n(surf, c, max(w, h) * .4) if out is None else nrm(out); up = nrm(up - out * np.dot(up, out)); x = nrm(np.cross(up, out)); ct, st = np.cos(tilt), np.sin(tilt); a_, b_ = np.linspace(-1, 1, n[0]), np.linspace(-1, 1, n[1]); G = np.zeros((*n, 3)); H = np.full(n, np.nan); wob = [(r.uniform(3, 9), r.uniform(0, 6), r.uniform(.3, 1)) for _ in range(4)]; e = lambda q, k: sum(m * np.sin(q * f_ + p + k) for f_, p, m in wob) / 2.4
    for i, a in enumerate(a_):
        for j, b in enumerate(b_):
            u = b * (1 - corner * abs(a) ** 6) * w / 2 + e(a, 1) * .0016 * np.sign(b) * abs(b) ** 3; v = a * (1 - corner * abs(b) ** 6) * h / 2 + e(b, 2) * .0016 * np.sign(a) * abs(a) ** 3; q = c + x * (ct * u - st * v) + up * (st * u + ct * v); hit, _ = surf.ray(q + out * .05, -out, .12); G[i, j] = q; H[i, j] = (hit - q) @ out if hit is not None else np.nan
    H = np.where(np.isfinite(H), H, np.nanmin(H)); from scipy.ndimage import gaussian_filter as GF; H2 = np.maximum(GF(H, 1.0, mode='nearest'), H) + lift; G = G + out * H2[..., None]; g = shell(G, thick)
    if (g['nrm'].reshape(-1, 3) @ out).mean() < 0: G = G[:, ::-1]; g = shell(G, thick)
    put(dict(V=g['V'], F=fix(g['V'], g['F']), st=g['st']), mat=mat, part=part, bone=bone, dim=(w, h))
    if sew:
        inner = np.concatenate([G[1, 1:-1], G[2:-1, -2], G[-2, -3:0:-1], G[-3:1:-1, 1]]); nn = np.concatenate([g['nrm'][1, 1:-1], g['nrm'][2:-1, -2], g['nrm'][-2, -3:0:-1], g['nrm'][-3:1:-1, 1]]); e_ = resample(np.r_[inner, inner[:1]], .003); from scipy.spatial import cKDTree; ne = nn[cKDTree(inner).query(e_)[1]]; put(stitches(e_ + ne * .0005, ne, .0095, .0060, .0010), mat=thread, part=part + '_thread', bone=bone)
    return G, g['nrm']


Z = L3(0, 0, 1.)
# ------------------------------------------------------------------ two big pockets on the skirt, one flap half torn off
for sx, z in ((1, .800), (-1, .805)):
    c, d = at(coat, sx * 36, z); out = nrm(smooth_n(coat, c, .06) * [1, 1, .2]); p = panel(coat, c, Z, out, .128, .142, puff=.0065, thick=.0022, n=(16, 18), corner=.18, lift=.0012, soft=5); e = p.pop('edge'); g_ = p.pop('grid'); p.pop('out'); put(p, mat='Coat2', part='pocket', bone='skin'); ps = Surf(dict(V=p['V'], F=p['F']), dict(V=COAT['V'], F=coat.F)); fc = c + Z * .066; patch(ps, fc - Z * .020, Z, .138, .056, 0, 'pocket_flap', 'Coat2', .0024, False, 4 + sx, out=out, lift=.0030, corner=.16, n=(9, 21)); h_, _ = ps.ray(fc - Z * .034 + out * .08, -out, .16); fs = Surf(dict(V=parts[-1]['V'], F=parts[-1]['F'])); h_, _ = fs.ray(fc - Z * .036 + out * .08, -out, .16)
    if h_ is not None: put(button(h_ + out * .0004, out, .0095, .0040), mat='Horn', part='button', bone='skin')
# ------------------------------------------------------------------ buttons down his left front edge (odd ones; one missing)
ed = COAT['V'][(COAT['V'][:, 1] < 0)]
for k, z in enumerate((1.215, 1.175, 1.135, .955, .895)):
    row = ed[(abs(ed[:, 2] - z) < .004) & (ed[:, 0] > 0) & (ed[:, 0] < .16)]
    if not len(row) or k == 1: continue
    x = row[:, 0].min() + .021; h_, n_ = coat.ray(L3(x, -.5, z), (0, 1, 0), .5)
    if h_ is None or h_[1] > -.02: continue
    n_ = smooth_n(coat, h_, .02); put(button(h_ + n_ * .0006, n_, (.0112, 0, .0098, .0118, .0112)[k], .0042), mat=('Horn', '', 'Brass', 'Horn', 'Horn')[k], part='button', bone='skin')
# ------------------------------------------------------------------ patches
for i, (a, z, w, h, t, m) in enumerate(((112, .730, .078, .092, .12, 'Patch'), (-152, .760, .095, .070, -.10, 'Patch2'), (-28, .690, .050, .062, .20, 'Patch2'), (-62, 1.150, .060, .048, -.15, 'Patch'))):
    c, d = at(coat, a, z)
    if c is not None: patch(coat, c, Z, w, h, t, 'patch%d' % i, m, seed=20 + i)
e_, a_, h_ = A['lowerarm_l'], A['upperarm_l'], A['hand_l']; u = nrm(h_ - a_); back = nrm(L3(0, 1, .25)); back = nrm(back - u * (back @ u)); hit, _ = coat.ray(e_ + back * .2, -back, .3); patch(coat, hit, u, .082, .118, .06, 'elbow', 'Leather2', .0018, seed=31, corner=.30, n=(19, 15))
kn = A['calf_r']; pas = Surf(dict(V=PA['V'], F=[list(map(int, q)) for q in PA['F']])); hit, _ = pas.ray(kn + L3(0, -.3, .012), (0, 1, 0), .5); patch(pas, hit, Z, .100, .125, -.05, 'knee_patch', 'Patch3', .0014, seed=33, corner=.12)
# ------------------------------------------------------------------ right sleeve of the shirt rolled up under the elbow
e_, h_ = A['lowerarm_r'], A['hand_r']; ax = nrm(h_ - e_); Lf = np.linalg.norm(h_ - e_); P = SH['V']; t = (P - e_) @ ax / Lf; s = np.where((P[:, 0] < -.2), .235 - t, 1.0); v2, f2 = vol.clip(P, SH['F'], s); v2, f2 = vol.biggest(v2, f2); np.save('work/shirt2.npy', dict(V=v2, F=f2), allow_pickle=True); shs = Surf(tr_(dict(V=v2, F=f2), lambda p: p[0] < -.2)); skin_ = Surf(tr_(dict(V=V, F=R['F']), lambda p: p[0] < -.2)); both = Surf(tr_(dict(V=v2, F=f2), lambda p: p[0] < -.2), tr_(dict(V=V, F=R['F']), lambda p: p[0] < -.2))
nrg = np.random.default_rng(12); q = wind(both, [e_ + ax * Lf * .155, e_ + ax * Lf * .185, e_ + ax * Lf * .205], 2.35, .036, .0042, (0, -1, 0), .4, lift=.0010, step=.008, far=.12, wob=.0015, seed=2, over=2.2, tight=26); pth = q['path']; ss_ = q['st'][:, 0]; q['V'] = q['V'] + np.repeat(pth[1], 11, 0) * (.0016 * np.sin(ss_ * 95 + 1) * np.sin(ss_ * 37))[:, None]; put(q, mat='Shirt', part='sleeve_roll', bone='skin')
# ------------------------------------------------------------------ wraps on the bare right forearm
put(rag(wind(skin_, [e_ + ax * Lf * .44, e_ + ax * Lf * .66, e_ + ax * Lf * .87], 5.6, .034, .0011, (0, -1, 0), 1.0, lift=.0006, step=.0065, far=.10, wob=.004, seed=6, over=1.3, tight=9), .0011, 3), mat='Rag2', part='arm_wrap', bone='skin'); w_ = Surf(tr_(dict(V=V, F=R['F']), lambda p: p[0] < -.2), parts[-1]); put(wind(w_, [e_ + ax * Lf * .50, e_ + ax * Lf * .78], 2.6, .0052, .0026, (0, -1, 0), 2.0, lift=.0034, step=.007, far=.10, wob=.002, seed=7, over=.6, tight=8), mat='Cord', part='arm_cord', bone='skin')
# ------------------------------------------------------------------ left forearm: the coat's sleeve strapped down
e_, h_ = A['lowerarm_l'], A['hand_l']; ax = nrm(h_ - e_); Lf = np.linalg.norm(h_ - e_); ls = Surf(tr_(COAT, lambda p: p[0] > .2))
for t_, w, m in ((.40, .024, 'Leather'), (.66, .024, 'Leather')):
    c = e_ + ax * Lf * t_; x = nrm(np.cross(ax, [0, 1, 0])); y = np.cross(ax, x); q = []
    for g in np.arange(36) / 36 * 2 * np.pi: d = np.cos(g) * x + np.sin(g) * y; hit, _ = ls.ray(c + d * .14, -d, .135); q.append(hit)
    p, n, s_ = lay(ls, [k for k in q if k is not None], w, .0012, .008, True, 30); put(strap(p, n, s_, w, .0026, True), mat=m, part='sleeve_strap', bone='skin', path=(p, n, s_)); k = int(np.argmin(p[:, 1] - p[:, 2] * .6)); put(buckle(p[k] + n[k] * .003, p[(k + 1) % len(p)] - p[k - 1], n[k], w + .010, .020, .0017), mat='Brass', part='sleeve_buckle', bone='skin')
# ------------------------------------------------------------------ an amulet on the left pack strap: a stitched leather envelope on a ring
pd = [p for p in PK if p['part'] == 'pad_l'][0]; p_, n_, s_ = pd['path']; k = int(np.argmin(abs(p_[:, 2] - 1.330) + (p_[:, 1] > 0) * 9)); c = p_[k] + n_[k] * .0125; put(tube(c + .0085 * (np.cos(np.arange(20) / 20 * 6.2832)[:, None] * L3(1, 0, 0) + np.sin(np.arange(20) / 20 * 6.2832)[:, None] * Z) - Z * .006, .0014, 7, True), mat='Brass', part='amulet_ring', bone='amulet'); Pq, Fq = stuffed.fill(.030, .034, .009, 12, grow=.05, back=False, seed=4); o_ = nrm(n_[k] * [1, 1, .15]); M = np.stack([np.cross(Z, o_), Z, o_], 1); put(dict(V=Pq @ M.T + c - Z * .033 + o_ * .002, F=Fq), mat='Leather2', part='amulet', bone='amulet')
for j in (-1, 0, 1): q = spline(np.array([c + M[:, 0] * j * .006 - Z * .050, c + M[:, 0] * j * .008 - Z * .066 + o_ * .001, c + M[:, 0] * j * .009 - Z * .080]), .005); put(tube(q, np.linspace(.0013, .0020, len(q)), 6), mat='Leather2', part='amulet_tail', bone='amulet')
np.save('work/gear3.npy', parts, allow_pickle=True); print('DONE gear3', len(parts), 'parts', sum(len(p['V']) for p in parts), 'verts')
if len(sys.argv) < 2:
    clear(); sys.path.insert(0, '.'); import view; COL = dict(Leather=(.26, .15, .08, 1), Leather2=(.20, .11, .06, 1), Coat2=(.40, .34, .26, 1), Horn=(.12, .08, .05, 1), Brass=(.55, .42, .2, 1), Patch=(.42, .22, .12, 1), Patch2=(.25, .26, .24, 1), Patch3=(.32, .28, .20, 1), Thread=(.7, .65, .5, 1), Shirt=(.46, .45, .42, 1), Rag2=(.52, .46, .36, 1), Cord=(.45, .38, .26, 1))
    view.mesh('body', V, R['F'], (.5, .35, .26, 1)); view.mesh('coat', COAT['V'], COAT['F'].tolist(), (.42, .36, .28, 1)); view.mesh('sh', v2, f2.tolist(), (.46, .45, .42, 1)); view.mesh('pa', PA['V'], PA['F'].tolist(), (.25, .23, .21, 1))
    for i, q in enumerate(parts): view.mesh('p%d' % i, q['V'], q['F'], COL[q['mat']])
    bpy.context.scene.display.shading.show_specular_highlight = False; view.shots('out/g3', [(0, .98, 1.05), (45, .98, 1.05), (-45, .98, 1.05), (180, .98, 1.05), (120, .98, 1.05), (-120, .98, 1.05)], (800, 700)); sheet(['out/g3_%d.jpg' % i for i in range(6)], 'out/g3.jpg', 3)

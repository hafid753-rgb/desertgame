"""Everyone dressed: the haouli's loose part laid round the neck, all of it thinned for the game, what nobody can see
dropped, opened flat on one sheet each. python3 dress.py <scavenger pipeline dir> <who>
-> <dir>/work/lo_<who>.npy, hi_<who>.npy (for the scavenger's bake.py), pd_<who>.npy {scav, dup, skin, cover}"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); WHO = sys.argv[2]
import numpy as np, bpy, pymeshlab as ml, xatlas, normals
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
from trimesh import Trimesh; from trimesh.ray.ray_pyembree import RayMeshIntersector
import drape as D
from lib import clear
from cast import PEOPLE
import pattern as PT
from pattern import tris, vnorm
t0 = time.time(); log = lambda *a: print('>>', WHO, *a, round(time.time() - t0), 's', flush=True); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
P_ = PEOPLE[WHO]; R = ld('reom').item(); mi = np.asarray(R['mi']); V = ld('p_' + WHO).item()['V']; bF = tris([f for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6)]); LOW = ld('low'); BELT = 1.045; rng = np.random.default_rng(P_['seed'])


def thin(V, F, n):
    if n >= len(F): return np.asarray(V, float), np.asarray(F, int)
    ms = ml.MeshSet(); ms.add_mesh(ml.Mesh(V, F)); ms.meshing_merge_close_vertices(threshold=ml.PureValue(1e-6)); ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(n), qualitythr=.35, preserveboundary=True, boundaryweight=3.0, preservenormal=True, preservetopology=True, optimalplacement=True, planarquadric=True, planarweight=.002); m = ms.current_mesh(); return m.vertex_matrix(), m.face_matrix()


def outward(V, F, c=None):
    c = np.asarray(V).mean(0) if c is None else c; a, b, d = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; return F if (np.cross(b - a, d - a) * ((a + b + d) / 3 - c)).sum() > 0 else F[:, ::-1]


Q = []                                                                       # name, V, F, mat, triangles for the game, share of the sheet
def add(name, V, F, mat, n, share=1.0, **kw): F = tris(F); Q.append(dict(name=name, V=np.asarray(V, float), F=np.asarray(F, int), mat=mat, set=WHO, n=n, share=share, bone=kw.pop('bone', 'skin'), **kw))
G = {k: ld(f).item() for k, f in P_['wear'].items()}
if P_['feet'] == 'boots': g = G['pants']; from vol import clip; g['V'], g['F'] = clip(g['V'], g['F'], g['V'][:, 2] - .286)
over = 'daraa' if 'daraa' in G else 'shirt'; N_ = dict(daraa=11500, shirt=8000 if over == 'shirt' else 5200, pants=7000)
for k in ('pants', 'shirt', 'daraa'):
    if k in G: add(k, G[k]['V'], outward(G[k]['V'], tris(G[k]['F']), np.array([0, .02, 1.2])), dict(daraa='Daraa', shirt='Shirt', pants='Pants')[k], N_[k], dict(daraa=1.0, shirt=.95, pants=.85)[k])
gear = [q for n in P_['gear'] for q in ld(n)]; sand = list(ld('w_sandals')) if P_['feet'] == 'sandals' else []
# ------------------------------------------------------------------ the scavenger's own things on this man's belt: moved out or in with the cloth under it
trunk = np.concatenate([np.asarray(G[k]['V']) for k in G]); cv = LOW[0]['lv']; TH = np.linspace(-np.pi, np.pi, 73)[:-1]
def girth(P, z, half=.020): m = (np.abs(P[:, 2] - z) < half) & (np.abs(P[:, 0]) < .27); q = P[m]; r = np.hypot(q[:, 0], q[:, 1] - .012); a = np.arctan2(q[:, 0], -(q[:, 1] - .012)); return np.array([np.percentile(r[np.abs(np.angle(np.exp(1j * (a - t)))) < .11], 92) for t in TH])
new, old = girth(trunk, BELT), girth(np.asarray(cv), BELT); dr = new - old; from scipy.ndimage import gaussian_filter1d as G1; dr = G1(dr, 1.5, mode='wrap')
def out_(P, rigid):
    a = np.arctan2(P[:, 0], -(P[:, 1] - .012)); k = np.interp(a, TH, dr, period=2 * np.pi) + .0015; u = nrm(np.c_[P[:, 0], P[:, 1] - .012, 0 * a]); return P + (u * k[:, None] if not rigid else (nrm(np.r_[P[:, :2].mean(0) - [0, .012], 0]) * (np.interp(np.arctan2(P[:, 0].mean(), -(P[:, 1].mean() - .012)), TH, dr, period=2 * np.pi) + .0015))[None])


want = tuple(P_['scav']); boots = ('upper', 'welt', 'sole', 'tongue', 'facing', 'loop_l', 'loop_r', 'collar', 'lace') if P_['feet'] == 'boots' else (); SC = []
for i, q in enumerate(LOW):
    n = q['name']
    if n.startswith('belt2') and 'belt2' not in want: continue
    if n.startswith('sleeve') or not (n.startswith(want) or (boots and n.startswith(boots) and q['bone'] == 'boot')): continue
    if n.startswith('mag') and any(g.startswith('w_rig') for g in P_['gear']) and WHO != 'gunner': continue
    p = {k: (v.copy() if isinstance(v, np.ndarray) else v) for k, v in q.items()}
    if q['bone'] in ('hips', 'hip_r', 'hip_back'):
        grp = 'belt' if n.startswith('belt') else n.split('_')[0]; mates = np.concatenate([o['lv'] for o in LOW if o['bone'] in ('hips', 'hip_r', 'hip_back') and o['name'].split('_')[0].startswith({'sheath': ('sheath', 'knife'), 'knife': ('sheath', 'knife')}.get(grp, (grp,)))]) if grp != 'belt' else None
        p['lv'] = out_(q['lv'], False) if grp == 'belt' else q['lv'] + (out_(mates, True) - mates)[0]
    SC.append(p)
if 'gog' in want and P_['wrap']:                                              # goggles pushed up on the turban: tilted back and laid on it above the brow
    w = ld('w_wrap_' + WHO).item(); up_ = [p for p in SC if p['name'].startswith('gog') and not p['name'].startswith(('gog_strap', 'gog_slide'))]; ids = {id(p) for p in up_}; SC = [p for p in SC if not p['name'].startswith('gog') or id(p) in ids]; A_ = np.concatenate([p['lv'] for p in up_]); c0 = np.array([0, .010, 1.796]); tl = np.radians(-24); Rx = np.array([[1, 0, 0], [0, np.cos(tl), -np.sin(tl)], [0, np.sin(tl), np.cos(tl)]]); fw = w['V'][(np.abs(w['V'][:, 0]) < .095) & (w['V'][:, 1] < .05)]; zc = 1.812; y0 = fw[np.abs(fw[:, 2] - zc) < .02][:, 1].min(); rel = (A_ - c0) @ Rx.T; tr = cKDTree(fw); dy = .06
    for q in np.linspace(-.05, .06, 111):                                    # pushed back until the pads touch the cloth
        if (tr.query((rel + [0, y0 + q, zc])[::5])[0] < .0040).sum() > 8: dy = q; break
    mv = np.array([0, y0 + dy + .003, zc])
    for p in up_: p['lv'] = (p['lv'] - c0) @ Rx.T + mv; p['vn'] = p['vn'] @ Rx.T
    log('goggles', len(up_), 'parts, pushed back', round(float(dy * 1000)), 'mm')
log('his things', len(SC), 'belt moved', (dr.min() * 1000).round(1), 'to', (dr.max() * 1000).round(1), 'mm')
# ------------------------------------------------------------------ the haouli: veil, turban, and the loose rest settling round the neck over all that
veil = ld('w_veil_' + WHO).item() if P_['wrap'] else None; sc = ld('scarf').item(); X, F = np.asarray(sc['V'], float).copy(), tris(sc['F']); rest = X.copy()
if P_['seed'] % 2: X = X * [-1, 1, 1]; rest = X.copy(); F = F[:, ::-1]
a = np.radians({'loose': 8, 'veiled': -10, 'open': 24, None: 0}[P_['wrap']] + rng.uniform(-6, 6)); c = np.array([0, .045, 0]); M = np.array([[np.cos(a), -np.sin(a), 0], [np.sin(a), np.cos(a), 0], [0, 0, 1]]); X = (X - c) @ M.T + c; rest = X.copy(); near = lambda V, F: (V, F[(V[F][:, :, 2].mean(1) > 1.18) & (np.abs(V[F][:, :, 0].mean(1)) < .32)])
FD = D.Field([near(V, bF)] + [near(np.asarray(G[k]['V'], float), next(q['F'] for q in Q if q['name'] == k)) for k in G if k != 'pants'] + [near(np.asarray(q['V'], float), np.asarray(tris(q['F']))) for q in gear if 'strap' in q['part'] or q['part'].startswith('cross')] + ([near(veil['V'], veil['F'][::3])] if False else []), lo=(-.36, -.30, 1.15), hi=(.36, .34, 1.78), h=.005); FD.inside(None); u = nrm((X - [0, .045, 1.40]) * [1, 1, .35]); d = FD.at(X); X = X + u * np.clip(.012 - d, 0, .05)[:, None]
X = D.run(X, F, FD, rest, seconds=.7, sub=1500, g=-5, bend=2e-6, thick=.0045, damp=6, note='the loose part'); X = D.run(X, F, FD, rest, seconds=.2, sub=1500, g=-5, bend=2e-6, thick=.0045, damp=60, note='settled'); X = D.smooth(X, F, 3, FD, .004); add('scarf', X, F, 'Wrap', 9500, 1.05, bone='scarf', st=np.asarray(sc['cs']), loc=np.c_[np.asarray(sc['st'])[:, 1], np.zeros((len(X), 2))])
if P_['wrap']:
    w = ld('w_wrap_' + WHO).item(); v_, f_ = thin(veil['V'], veil['F'], 130000); add('veil', v_, outward(v_, f_, np.array([0, .05, 1.62])), 'Wrap', 3600, 1.25, bone='head'); v_, f_ = thin(w['V'], w['F'], 170000); add('wrap', v_, outward(v_, f_, np.array([0, .066, 1.74])), 'Wrap', 6800, 1.25, bone='head')
log('haouli')
# ------------------------------------------------------------------ chest rig, belts of cartridges, sandals
dup = []; first = {}
for q in gear + sand:
    F_ = np.asarray(tris(q['F'])); n = q['part']; k = len(F_); red = {'rig_belt': .5, 'rig_panel': .30}.get(n, .10 if n.endswith('_box') else .45 if n.endswith('_flap') else .55 if 'strap' in n or n.startswith('cross') else .5 if n.startswith('sandal_sole') else .7 if n.startswith('sandal') else 1.0)
    if n in ('round', 'round_loop'):
        if n in first: dup.append((n, np.asarray(q['V'], float))); continue
        first[n] = 1; red = 1.0
    add(n, q['V'], F_, q['mat'], max(int(k * red), min(k, 60)), 1.5 if n.startswith('round') else 1.15 if n.startswith('rig') else 1.0, bone='chest' if not n.startswith('sandal') else 'foot', st=q.get('st'), wid=q.get('wid'), side=q.get('side'))
for q in Q: q['lv'], q['lf'] = thin(q['V'], q['F'], q['n'])
log(len(Q), 'parts', sum(len(q['F']) for q in Q), 'to', sum(len(q['lf']) for q in Q))
# ------------------------------------------------------------------ never seen: dropped, with a wide margin on cloth that moves
def merge(L): o = np.cumsum([0] + [len(v) for v, _ in L]); return np.concatenate([v for v, _ in L]), np.concatenate([f + k for (_, f), k in zip(L, o)])
allp = [(q['lv'], q['lf']) for q in Q] + [(p['lv'], p['lf']) for p in SC] + [(V, bF)]; AV, AF = merge(allp); RI = RayMeshIntersector(Trimesh(AV, AF, process=False)); rg = np.random.default_rng(1)
def seen(V, F, rays=60, both=True):
    a, b, c_ = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; n = nrm(np.cross(b - a, c_ - a)); vis = np.zeros(len(F)); d = nrm(rg.normal(size=(rays, 3)))
    for w in ((1 / 3, 1 / 3, 1 / 3), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7)):
        o = a * w[0] + b * w[1] + c_ * w[2]
        for sg in ((1, -1) if both else (1,)):
            for k in range(0, rays, 10): dd = d[k:k + 10]; Dd = np.repeat(dd[None], len(F), 0); s_ = np.sign((Dd * n[:, None]).sum(-1, keepdims=True)); Dd = Dd * s_ * sg + n[:, None] * .15 * sg; O = np.repeat((o + n * .0009 * sg)[:, None], len(dd), 1); vis += (~RI.intersects_any(O.reshape(-1, 3), Dd.reshape(-1, 3))).reshape(len(F), -1).sum(1)
    return vis
gone = 0
for q in Q:
    if q['name'] in ('daraa', 'scarf', 'wrap') or (q['name'] == 'shirt' and over == 'shirt'): continue
    if q['name'].startswith(('round', 'sandal')): continue
    v = seen(q['lv'], q['lf'], 100, q['name'] in ('shirt', 'pants', 'veil')); c_ = q['lv'][q['lf']].mean(1); keep = v > 0
    if q['name'] in ('shirt', 'pants', 'veil'): keep |= cKDTree(c_[v > 1]).query(c_)[0] < {'shirt': .055, 'pants': .10, 'veil': .035}[q['name']]
    if q['name'] == 'pants': keep |= c_[:, 2] < .95
    if q['name'].startswith('rig'): vs = np.zeros(len(q['lv']), bool); vs[q['lf'][keep]] = True; keep |= vs[q['lf']].sum(1) >= 1
    gone += (~keep).sum(); q['lf'] = q['lf'][keep]; u = np.unique(q['lf']); m = -np.ones(len(q['lv']), int); m[u] = np.arange(len(u)); q['lv'], q['lf'] = q['lv'][u], m[q['lf']]
log('hidden faces dropped', int(gone), 'left', sum(len(q['lf']) for q in Q), sorted(((len(q['lf']), q['name']) for q in Q), reverse=True)[:9])
# what lies under a looser garment goes a little further under it: thinned cloth cuts corners
import under
def tuck(q, covers, gap, reach): q['lv'], n = under.tuck(q['lv'], q['lf'], vnorm(q['lv'], q['lf']), [(c['lv'], c['lf']) for c in covers], gap, reach); return n
by = {q['name']: q for q in Q}
if over == 'daraa': log('shirt under the daraa', tuck(by['shirt'], [by['daraa']], .0065, .02), 'trousers', tuck(by['pants'], [by['daraa']], .0070, .02))
else: log('trousers under the jacket', tuck(by['pants'], [by['shirt']], .0060, .02))
sf = [by['scarf']]; log('under the loose part', [(n, tuck(by[n], sf, .0055, .014)) for n in (over, 'veil') if n in by])
# ------------------------------------------------------------------ his skin: only what can show; under cloth it is drawn in
AV, AF = merge([(q['lv'], q['lf']) for q in Q] + [(p['lv'], p['lf']) for p in SC] + [(V, bF)]); RI = RayMeshIntersector(Trimesh(AV, AF, process=False)); own = [(i, [f[0], f[k], f[k + 1]]) for i, (f, m) in enumerate(zip(R['F'], mi)) if m in (3, 4, 5, 6) for k in range(1, len(f) - 1)]; pi = np.array([o[0] for o in own]); T_ = np.array([o[1] for o in own]); v = seen(V, T_, 100, False); c_ = V[T_].mean(1); hand = np.abs(c_[:, 0]) > .36; near_ = cKDTree(c_[v > 2]).query(c_)[0] < np.where(hand, .012, .022); skin = np.zeros(len(R['F']), bool); skin[pi[near_]] = True; skin |= np.isin(mi, (0, 1, 2)); cen = np.array([V[f].mean(0) for f in R['F']]); skin &= ~((mi == 6) & (P_['feet'] == 'boots')); skin &= ~((mi == 4) & (cen[:, 2] < 1.30))
gl = [(q['lv'], q['lf']) for q in Q if q['name'] in ('shirt', 'pants', 'daraa', 'veil', 'wrap')] + [(p['lv'], p['lf']) for p in SC if p['name'].startswith(('glove', 'tape_', 'arm_wrap'))]; GV, GF_ = merge(gl); hide = RayMeshIntersector(Trimesh(GV, GF_, process=False)); BN = vnorm(V, bF); BN = BN * np.sign((BN * (V - [0, .03, 1.2])).sum(1)[np.abs(V[:, 0]) < .1].sum()); u = np.unique(bF); O = V[u] - BN[u] * .006; loc, ri, _ = hide.intersects_location(O, BN[u], multiple_hits=True); dd = ((loc - O[ri]) * BN[u][ri]).sum(1); nr = np.full(len(u), 9.0); ok = dd < .030; np.minimum.at(nr, ri[ok], dd[ok]); has = nr < 1; push = np.zeros(len(V)); push[u[has]] = np.clip(.0040 - (nr[has] - .006), 0, .008); push[V[:, 2] > 1.66] *= .55
e = np.unique(np.sort(np.concatenate([bF[:, [0, 1]], bF[:, [1, 2]], bF[:, [2, 0]]]), 1), axis=0); a_ = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(V),) * 2); a_ = (a_ + a_.T).tocsr(); g_ = np.maximum(np.asarray(a_.sum(1)).ravel(), 1)
for _ in range(2): push = np.maximum(push * .9, .55 * (a_ @ push) / g_ * (push > 1e-5))
SKIN = V - BN * push[:, None]; log('skin kept', int(skin.sum()), 'of', len(skin), 'drawn in', int((push > 5e-4).sum()))
# ------------------------------------------------------------------ flat, on one sheet
clear(); keep = {}; big = [q for q in Q if q['name'] in ('daraa', 'shirt', 'pants')]; rest_ = [q for q in Q if q not in big]
for q in big: nm = q['name']; q['name'] = 'pants' if nm == 'pants' else 'shirt'; vm, f, uv = PT.unwrap(q); U2, nc = PT.flat(q, vm, f, uv); q['name'] = nm; keep[id(q)] = (vm, f, U2); log(nm, 'panels', nc)
at = xatlas.Atlas(); [at.add_mesh((q['lv'] * q['share']).astype(np.float32), q['lf'].astype(np.uint32), vnorm(q['lv'], q['lf']).astype(np.float32)) for q in rest_]; co = xatlas.ChartOptions(); co.max_cost = 4.0; co.normal_deviation_weight = 1.2; co.roundness_weight = .01; co.straightness_weight = 4.0; po = xatlas.PackOptions(); po.create_image = False; po.resolution = 1024; at.generate(co, po)
for i, q in enumerate(rest_): vm, f, uv = at.get_mesh(i); vm, f = vm.astype(int), f.astype(int); U2, nc = PT.flat(q, vm, f, uv.astype(float) * [at.width, at.height]); keep[id(q)] = (vm, f, U2)
area = sum(np.linalg.norm(np.cross(q['lv'][q['lf'][:, 1]] - q['lv'][q['lf'][:, 0]], q['lv'][q['lf'][:, 2]] - q['lv'][q['lf'][:, 0]]), axis=1).sum() / 2 * q['share'] ** 2 for q in Q); guess = np.sqrt(4096 ** 2 * .80 / area)
for tpu in guess * np.arange(1.04, .4, -.025):
    a2 = xatlas.Atlas(); [a2.add_uv_mesh(keep[id(q)][2].astype(np.float32), keep[id(q)][1].astype(np.uint32)) for q in Q]; po = xatlas.PackOptions(); po.create_image = False; po.resolution = 4096; po.padding = 6; po.rotate_charts = True; po.rotate_charts_to_axis = False; po.bilinear = True; po.bruteForce = False; po.max_chart_size = 4090; po.texels_per_unit = float(tpu); a2.generate(xatlas.ChartOptions(), po)
    if a2.atlas_count == 1 and max(a2.width, a2.height) <= 4096: break
log('sheet', a2.width, a2.height, 'charts', a2.chart_count, 'px per mm', round(a2.texels_per_unit / 1000, 2)); lost = 0
for i, q in enumerate(Q):
    vm0, f0, U2 = keep[id(q)]; vm, f, uv = a2.get_mesh(i); vm = vm.astype(int); ok = np.asarray(a2.get_mesh_vertex_assignment(i)[0]).astype(np.int64) < 1000; px = uv.astype(float) * [a2.width, a2.height]; e = np.concatenate([f0[:, [0, 1]], f0[:, [1, 2]]]); nc, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(vm0),) * 2), directed=False); out = np.zeros((len(vm0), 2)); l_ = lab[vm]; split = False
    for k in range(nc):
        m = ok & (l_ == k); me = lab == k; X_, Y_ = U2[vm[m]], px[m]
        if m.sum() < 3: lost += int(me.sum()); out[me] = Y_.mean(0) if m.any() else 0; continue
        sol, *_ = np.linalg.lstsq(np.c_[X_, np.ones(len(X_))], Y_, rcond=None); split |= np.abs(np.c_[X_, np.ones(len(X_))] @ sol - Y_).max() > 1.0; out[me] = np.c_[U2[me], np.ones(me.sum())] @ sol
    if split:
        f = f.astype(int); bad = ~ok
        for _ in range(4):
            fb = bad[f]; m = fb.any(1) & ~fb.all(1)
            if not m.any(): break
            g = f[np.nonzero(m)[0]]; gb = bad[g]; src = g[np.arange(len(g)), np.argmin(gb, 1)]
            for k in range(3): w = gb[:, k]; px[g[w, k]] = px[src[w]]; bad[g[w, k]] = False
        vm0, f0, out = vm0[vm], f, px
    q['vm'], q['uf'], q['uv'] = vm0, f0, out / 4096; q['ppm'] = a2.texels_per_unit / 1000 * q['share']; q['vm'], q['uf'], q['uv'], q['vn'] = normals.split(q['lv'], q['vm'], q['uf'], q['uv'], .10 if q['mat'] in ('Daraa', 'Shirt', 'Pants', 'Wrap') else .55)
KEEP = ('name', 'mat', 'set', 'share', 'bone', 'lv', 'lf', 'vm', 'uf', 'uv', 'ppm', 'vn', 'side'); np.save('work/lo_%s.npy' % WHO, [{k: q.get(k) for k in KEEP} for q in Q], allow_pickle=True); np.save('work/hi_%s.npy' % WHO, dict(parts=[{k: q.get(k) for k in ('name', 'V', 'F', 'mat', 'set', 'st', 'wid', 'loc')} for q in Q], decals=[]), allow_pickle=True); np.save('work/pd_%s.npy' % WHO, dict(scav=SC, dup=dup, skin=skin, SKIN=SKIN, V=V), allow_pickle=True); log('DONE', 'without a place', lost, 'triangles', sum(len(q['lf']) for q in Q) + sum(len(p['lf']) for p in SC), 'of them his things', sum(len(p['lf']) for p in SC))

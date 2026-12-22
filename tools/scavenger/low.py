"""The game mesh. Every part thinned out, what can never be seen dropped, laid out for three 4K texture sets.
python3 low.py -> work/low.npy, work/high.npy"""
import sys, time, json
import numpy as np, pymeshlab as ml, xatlas
from scipy.spatial import cKDTree
t0 = time.time(); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); log = lambda *a: print('>>', *a, round(time.time() - t0), 's', flush=True)
def tris(F): return np.array([[q[0], q[i], q[i + 1]] for q in F for i in range(1, len(q) - 1)], int) if not isinstance(F, np.ndarray) else F
def vnorm(V, F): n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, k], n) for k in range(3)]; return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


# ------------------------------------------------------------------ the list: name, geometry, material, texture set, triangles, texture share
P = []
def add(name, V, F, mat, st_, n, share=1.0, bone='skin', **kw): P.append(dict(name=name, V=np.asarray(V, float), F=tris(F), mat=mat, set=st_, n=n, share=share, bone=bone, **kw))
c, s, p, sc = ld('coat').item(), ld('shirt2').item(), ld('pants2').item(), ld('scarf').item(); add('coat', c['V'], c['F'], 'Coat', 'coat', 15500, 1.0); m = p['V'][p['F']][:, :, 2].max(1) < 1.02; add('pants', p['V'], p['F'][m], 'Pants', 'cloth', 8200, .92); add('shirt', s['V'], s['F'], 'Shirt', 'cloth', 7000, .85); add('scarf', sc['V'], sc['F'], 'Scarf', 'cloth', 9000, 1.25, 'scarf')
RED = {'pocket': .55, 'pocket_flap': .5}; SETC = {'Coat2': 'coat', 'Patch': 'coat', 'Patch2': 'coat', 'Patch3': 'coat', 'Shirt': 'cloth', 'Rag': 'cloth', 'Rag2': 'cloth', 'Tape': 'cloth', 'Glove': 'cloth', 'Boot': 'cloth'}
DECAL = ('_thread', 'lid_hole', 'belt_eye'); FLAT = ('patch0', 'patch1', 'patch2', 'patch3', 'elbow', 'knee_patch')      # painted onto what they lie on
G = [(q, 'gear1') for q in ld('gear1')] + [(q, 'gear2') for q in ld('gear2')] + [(q, 'gear3') for q in ld('gear3')] + [(q, 'pack') for q in ld('pack').item()['parts']] + [(q, 'boots') for q in ld('boots')]; dec = []
for i, (q, src) in enumerate(G):
    if not len(q['F']): continue
    nm = q['part'] + ('_' + q['side'] if q.get('side') else '')
    if q['part'].endswith(DECAL) or (src == 'gear3' and q['part'] in FLAT): dec.append((q, src)); continue
    F = tris(q['F']); k = len(F); big = {'leg_wrap': .42, 'arm_wrap': .42, 'tape_palm': .40, 'tape_wrist': .40, 'tape_finger': .45, 'glove': .16, 'upper': .085, 'sole': .60, 'welt': .5, 'rope': .55, 'bag': .32, 'lid': .42, 'bedroll': .45, 'box': .30}; r = big.get(q['part'], .30 if q['part'].endswith('_box') else .52)
    n = max(int(k * r), min(k, 40)) if k > 60 else k; add(nm, q['V'], F, q['mat'], SETC.get(q['mat'], 'gear'), n, {'glove': 1.15, 'tape_palm': 1.15, 'pad_l': 1.1, 'pad_r': 1.1, 'gog_cup': 1.5, 'gog_lens': 1.6, 'gog_pad': 1.4, 'gog_strap': 1.3, 'arm0': 1.45, 'arm1': 1.3, 'arm2': 1.3, 'back_band': .5, 'sole': .7}.get(q['part'], 1.0), q.get('bone', 'skin'), st=q.get('st'), wid=q.get('wid'), loc=q.get('loc'), dim=q.get('dim'), side=q.get('side'), rim=q.get('rim'))
log(len(P), 'parts', sum(len(q['F']) for q in P), 'triangles high', len(dec), 'decals')


def thin(V, F, n):
    if n >= len(F): return V, F
    ms = ml.MeshSet(); ms.add_mesh(ml.Mesh(V, F)); ms.meshing_merge_close_vertices(threshold=ml.PureValue(1e-6)); ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(n), qualitythr=.35, preserveboundary=True, boundaryweight=3.0, preservenormal=True, preservetopology=True, optimalplacement=True, planarquadric=True, planarweight=.002); m = ms.current_mesh(); return m.vertex_matrix(), m.face_matrix()


for q in P: q['lv'], q['lf'] = thin(q['V'], q['F'], q['n'])
log('thinned to', sum(len(q['lf']) for q in P))
# ------------------------------------------------------------------ never seen: nothing but cloth or metal right in front of it
from trimesh import Trimesh; from trimesh.ray.ray_pyembree import RayMeshIntersector
fit = ld('fit').item(); R = ld('reom').item(); bF = tris([f for f, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)])
def merge(L): o = np.cumsum([0] + [len(v) for v, _ in L]); return np.concatenate([v for v, _ in L]), np.concatenate([f + k for (_, f), k in zip(L, o)])
AV, AF = merge([(q['lv'], q['lf']) for q in P] + [(fit['V'], bF)]); RI = RayMeshIntersector(Trimesh(AV, AF, process=False)); rng = np.random.default_rng(1)
def seen(V, F, rays=40, both=False):
    a, b, c_ = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; n = np.cross(b - a, c_ - a); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12); vis = np.zeros(len(F)); d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    for w in ((1 / 3, 1 / 3, 1 / 3), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7)):
        o = a * w[0] + b * w[1] + c_ * w[2]
        for sg in ((1, -1) if both else (1,)):
            for k in range(0, rays, 10):
                dd = d[k:k + 10]; D = np.repeat(dd[None], len(F), 0); s_ = np.sign((D * n[:, None]).sum(-1, keepdims=True)); D = D * s_ * sg + n[:, None] * .15 * sg; O_ = np.repeat((o + n * .0009 * sg)[:, None], len(dd), 1); vis += (~RI.intersects_any(O_.reshape(-1, 3), D.reshape(-1, 3))).reshape(len(F), -1).sum(1)
    return vis
drop = 0
for q in P:
    if q['name'] in ('coat', 'scarf'): continue
    two = q['name'] in ('shirt', 'pants'); v = seen(q['lv'], q['lf'], 40, two); keep = v > 0
    if two:                                                                  # cloth moves: keep a wide margin round what shows
        c_ = q['lv'][q['lf']].mean(1); near = cKDTree(c_[v > 1]).query(c_)[0] < (.055 if q['name'] == 'shirt' else .09); keep |= near
        if q['name'] == 'pants': keep |= c_[:, 2] < .93
    elif q['name'] in ('glove_l', 'glove_r', 'leg_wrap', 'upper_l', 'upper_r'): keep |= cKDTree(q['lv'][q['lf']].mean(1)[v > 0]).query(q['lv'][q['lf']].mean(1))[0] < .012
    drop += (~keep).sum(); q['lf'] = q['lf'][keep]
    if len(q['lf']): u = np.unique(q['lf']); m = -np.ones(len(q['lv']), int); m[u] = np.arange(len(u)); q['lv'], q['lf'] = q['lv'][u], m[q['lf']]
print('>> heaviest', sorted(((len(q['lf']), q['name']) for q in P), reverse=True)[:44]); gone = [q['name'] for q in P if not len(q['lf'])]; P = [q for q in P if len(q['lf'])]; log('hidden', int(drop), 'faces dropped; left', sum(len(q['lf']) for q in P), 'gone', gone)
# ------------------------------------------------------------------ charts, turned so the cloth's grain runs up the texture, packed
S = {}
for st_ in ('coat', 'cloth', 'gear'):
    L = [q for q in P if q['set'] == st_]; at = xatlas.Atlas()
    for q in L: at.add_mesh((q['lv'] * q['share']).astype(np.float32), q['lf'].astype(np.uint32), vnorm(q['lv'], q['lf']).astype(np.float32))
    co = xatlas.ChartOptions(); co.max_cost = 3.2 if st_ != 'gear' else 2.4; co.normal_deviation_weight = 1.4; co.roundness_weight = .02; co.straightness_weight = 5.0; po = xatlas.PackOptions(); po.create_image = False; po.resolution = 1024; at.generate(co, po); log(st_, 'charts', at.chart_count)
    keep = []
    for i, q in enumerate(L):
        vm, f, uv = at.get_mesh(i); vm, f, uv = vm.astype(int), f.astype(int), uv.astype(float) * [at.width, at.height] / at.texels_per_unit; V3 = q['lv'][vm] * q['share']
        # connected charts
        from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
        e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]]]); nc, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(vm),) * 2), directed=False)
        fl = lab[f[:, 0]]; a_, b_, c_ = (V3[f[:, k]] for k in range(3)); ua, ub, uc = (uv[f[:, k]] for k in range(3)); du1, du2 = ub - ua, uc - ua; det = du1[:, 0] * du2[:, 1] - du1[:, 1] * du2[:, 0]; ar3 = np.linalg.norm(np.cross(b_ - a_, c_ - a_), axis=1)
        grain = np.array([0, 0, 1.0]) if q['name'] not in () else None
        # direction of world up inside the texture: gradient of height over uv
        h = V3 @ grain; ha, hb, hc = h[f[:, 0]], h[f[:, 1]], h[f[:, 2]]; dd = np.where(abs(det) < 1e-12, 1, det); gu = ((hb - ha) * du2[:, 1] - (hc - ha) * du1[:, 1]) / dd; gv = (-(hb - ha) * du2[:, 0] + (hc - ha) * du1[:, 0]) / dd; U2 = uv.copy(); sg = np.sign(det)
        x0 = 0.0
        for k in range(nc):
            m = fl == k; w = ar3[m]; ang = np.arctan2((gu[m] * w).sum(), (gv[m] * w).sum()); vs = lab == k; ce = uv[vs].mean(0); cs, sn = np.cos(ang), np.sin(ang); r = uv[vs] - ce; u_ = np.stack([r[:, 0] * cs - r[:, 1] * sn, r[:, 0] * sn + r[:, 1] * cs], 1)
            u_ *= np.sqrt(w.sum() / max(abs(det[m]).sum(), 1e-12)); u_ -= u_.min(0); u_[:, 0] += x0; x0 = u_[:, 0].max() + .004; U2[vs] = u_          # same size on the texture as in the world
        keep.append((vm, f, U2))
    area = sum(np.linalg.norm(np.cross(q['lv'][q['lf'][:, 1]] - q['lv'][q['lf'][:, 0]], q['lv'][q['lf'][:, 2]] - q['lv'][q['lf'][:, 0]]), axis=1).sum() / 2 * q['share'] ** 2 for q in L); guess = np.sqrt(4096 ** 2 * .80 / area)
    for tpu in guess * np.arange(1.04, .5, -.03):                            # the densest layout that still fits one sheet
        a2 = xatlas.Atlas()
        for vm, f, U2 in keep: a2.add_uv_mesh(U2.astype(np.float32), f.astype(np.uint32))
        po = xatlas.PackOptions(); po.create_image = False; po.resolution = 4096; po.padding = 5; po.rotate_charts = False; po.rotate_charts_to_axis = False; po.bilinear = True; po.bruteForce = False; po.max_chart_size = 4090; po.texels_per_unit = float(tpu); a2.generate(xatlas.ChartOptions(), po)
        if a2.atlas_count == 1 and max(a2.width, a2.height) <= 4096: break
    log(st_, 'sheet', a2.width, a2.height, 'sheets', a2.atlas_count, 'charts', a2.chart_count, 'px per mm', round(a2.texels_per_unit / 1000, 2), 'used', round(float(np.mean(a2.utilization)), 2), 'area', round(area, 2))
    for i, q in enumerate(L): vm0, f0, _ = keep[i]; vm, f, uv = a2.get_mesh(i); q['vm'] = vm0[vm.astype(int)]; q['uf'] = f.astype(int); q['uv'] = uv.astype(float) * [a2.width / 4096, a2.height / 4096]; q['ppm'] = a2.texels_per_unit / 1000 * q['share']
np.save('work/low.npy', [{k: v for k, v in q.items() if k not in ('V', 'F', 'st', 'wid', 'loc', 'rim')} for q in P], allow_pickle=True); np.save('work/high.npy', dict(parts=[{k: q.get(k) for k in ('name', 'V', 'F', 'mat', 'set', 'st', 'wid', 'loc', 'rim', 'dim')} for q in P], decals=[dict(part=q['part'], V=np.asarray(q['V'], float), F=tris(q['F']), mat=q['mat'], st=q.get('st'), src=s) for q, s in dec]), allow_pickle=True)
log('DONE', {k: sum(len(q['lf']) for q in P if q['set'] == k) for k in ('coat', 'cloth', 'gear')}, 'triangles')

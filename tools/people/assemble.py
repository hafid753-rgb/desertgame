"""One person on AGLS's skeleton: python3 assemble.py <scavenger pipeline dir> <blend with the AGLS skeleton> <armature> <who>
-> <dir>/work/Person_<who>.glb (private: AGLS joints). Bone names of what swings are the scavenger's, so ScavCoat and ScavSwing move it."""
import importlib.util, os, re, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); SRC, ARM, WHO = sys.argv[2:5]; SRC = os.path.abspath(SRC); sys.path[:0] = [MAN, HERE]; os.chdir(MAN); sys.argv = [sys.argv[0], MAN, 'none']
import numpy as np, bpy
from mathutils import Vector
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from lib import REOM
from cast import PEOPLE
import skirt as SKIRT, under
from pattern import vnorm
sp = importlib.util.spec_from_file_location('zdress', os.path.join(HERE, '../zombie/dress.py')); Z = importlib.util.module_from_spec(sp); sys.path.insert(0, os.path.join(HERE, '../zombie')); sp.loader.exec_module(Z)
full, base, names, R, mi, OLD, ld, nrm = Z.full, Z.base, Z.names, Z.R, Z.mi, Z.OLD, Z.ld, Z.nrm; t0 = time.time(); log = lambda *a: print('>>', WHO, *a, round(time.time() - t0, 1), 's', flush=True)
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
P_ = PEOPLE[WHO]; D = ld('pd_' + WHO).item(); LO = list(ld('lo_' + WHO)); SC = D['scav']; V, SKIN, keep = D['V'], D['SKIN'], D['skin']; A = OLD['A']; Vs = OLD['V']; H = ld('hair').item(); st = np.cumsum([0] + [len(q) for q in R['F']]); L3 = lambda *a: np.array(a, float); one = lambda n, **k: {b: np.full(n, float(v)) for b, v in k.items()}; by = {q['name']: q for q in LO}; HEAD = 1.045
L_AX = lambda P: np.c_[P[:, 0] * .35, np.full(len(P), .035), np.minimum(P[:, 2], 1.43)]                # the trunk's middle under a point
mixw = lambda a, b, t: {k: a.get(k, 0) * (1 - t) + b.get(k, 0) * t for k in set(a) | set(b)}
def graph(F, n): e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); a = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)); a = (a + a.T).tocsr(); return a, np.maximum(np.asarray(a.sum(1)).ravel(), 1)[:, None]
def rigid(W, n): return {k: np.full(n, float(np.mean(v))) for k, v in W.items()}
over = by['daraa'] if 'daraa' in by else by['shirt']; STRAP = lambda n: 'strap' in n and n.startswith('rig_strap') or n.startswith('cross')
if P_['feet'] == 'boots' and 'leg' not in P_['scav']: by['pants']['lv'] = under.blouse(by['pants']['lv'], np.concatenate([np.asarray(q['V']) * [sx, 1, 1] for q in ld('boots') if q.get('part') in ('upper', 'collar', 'tongue', 'facing') for sx in (1, -1)]))
belts = [q for q in LO if STRAP(q['name'])]
if belts:                                                                     # belts over the shoulders lie on the cloth, not in it
    N_ = lambda q: vnorm(q['lv'], q['lf'])
    for q in belts: q['lv'] = q['lv'] + N_(q) * 0 + nrm(q['lv'] - L_AX(q['lv'])) * .0022
    over['lv'], n_ = under.tuck(over['lv'], over['lf'], N_(over), [(q['lv'], q['lf']) for q in belts], .0060, .022, .016); log('cloth under the belts drawn in', n_)
OV = over['lv']
# ------------------------------------------------------------------ skeleton
bpy.ops.wm.open_mainfile(filepath=SRC); rig = bpy.data.objects[ARM]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o is not rig]; [bpy.data.materials.remove(m) for m in list(bpy.data.materials)]
rig.name = rig.data.name = 'Person_rig'; bpy.context.view_layer.objects.active = rig; rig.select_set(True); rig.animation_data_clear()
for p in rig.pose.bones: p.custom_shape = None; [p.constraints.remove(x) for x in list(p.constraints)]
bpy.ops.object.mode_set(mode='EDIT'); E = rig.data.edit_bones; out_ = re.compile(r'^(CTRL_|jaw|tongue|lip_|eye_|lid_|brow_|cheek_|squint_|nostril_|nose|scarf_|hem_|hip_pouch|cuff_|pack_strap|bedroll_end|pec_|lat_|scapula_|breath_|glute_|coat_|pouch_|canteen|knife|amulet)'); [E.remove(b) for b in [b for b in E if out_.match(b.name)]]
def bone(n, head, tail, parent): b = E.new(n); b.head, b.tail, b.parent, b.use_deform = Vector(head), Vector(tail), E[parent], True; b.align_roll(Vector((0, -1, 0)) if abs(nrm(np.asarray(tail) - head)[1]) < .9 else Vector((0, 0, 1))); return b
for s in 'lr': v = V[sorted({i for f, m in zip(R['F'], mi) if m == 0 for i in f if (V[i][0] > 0) == (s == 'l')})]; q = (v.min(0) + v.max(0)) / 2; q[1] = v[:, 1].max() - (v[:, 2].max() - v[:, 2].min()) / 2; bone('eye_' + s, q, q + L3(0, -.03, 0), 'head')
ZJ, HEM, CHAIN = SKIRT.chains(OV); [bone(*c) for c in CHAIN]
sc = by['scarf']['lv']; fr = sc[(np.abs(sc[:, 0]) < .13) & (sc[:, 1] < -.02) & (sc[:, 2] < 1.47)]; tip = fr[fr[:, 2].argmin()]; q = fr[np.abs(fr[:, 2] - 1.455) < .02]; top = L3(tip[0] * .6, q[np.abs(q[:, 0] - tip[0] * .6).argmin()][1] + .01, 1.475); mid = (top + tip) / 2 + L3(0, -.006, 0); bone('scarf_1', top, mid, 'spine_03'); bone('scarf_2', mid, tip, 'scarf_1')
part = lambda *n: [q['lv'] for q in SC if q['name'].startswith(n)]
SW = {}
for n, keys, par in (('pouch_fl', ('mag1_box', 'mag2_box'), 'pelvis'), ('pouch_fr', ('tool_box',), 'pelvis'), ('pouch_b', ('hip_box',), 'pelvis'), ('canteen', ('canteen',), 'pelvis'), ('knife', ('sheath', 'knife'), 'pelvis')):
    if not part(*keys): continue
    p = np.concatenate(part(*keys)); c = p.mean(0); o_ = nrm(L3(c[0], c[1] - .012, 0)); bone(n, L3(c[0], c[1], 1.040) - o_ * .012, L3(c[0], c[1], p[:, 2].min()), par); SW[n] = 1
bpy.ops.object.mode_set(mode='OBJECT'); bones = {b.name for b in rig.data.bones}; log(len(bones), 'bones', 'hem', round(HEM, 3))
# ------------------------------------------------------------------ weights
def garment(q):
    P, F, n = q['lv'], q['lf'], q['name']
    if n == 'pants': return full(P, base(P, G=graph(F, len(P)), it=6))
    M = base(P, G=graph(F, len(P)), it=16 if n == 'daraa' else 8); W = full(P, M, legs=False)
    if q is over: arm = sum(M[:, names.index(k)] for k in names if k.startswith(('upperarm', 'lowerarm', 'hand'))); s = (1 - ss(P[:, 2], .985, 1.045)) * (1 - ss(arm, .15, .5)) * (np.abs(P[:, 0]) < .36); W = mixw(W, SKIRT.weights(P, F, ZJ), s)
    return W


CO = {}
for q in LO:
    if q['name'] in ('daraa', 'shirt', 'pants'): CO[q['name']] = (q['lv'], garment(q))
trees = {k: cKDTree(v[0]) for k, v in CO.items()}; ON = over['name']
def like(P, g, k=6, eps=.006): d, i = trees[g].query(P, k=k); w = 1 / (d + eps) ** 2; w /= w.sum(1, keepdims=True); return {b: (np.broadcast_to(v, len(CO[g][0]))[i] * w).sum(1) for b, v in CO[g][1].items()}
def arms_off(W):
    """No arm moves what hangs on the trunk; a shoulder a little."""
    W = dict(W)
    for s in 'lr':
        for k in [k for k in W if (k.endswith('_' + s) and not k.startswith(('clavicle', 'coat_')))]: W['clavicle_' + s] = W.get('clavicle_' + s, 0) + W.pop(k)
        W['spine_03'] = W.get('spine_03', 0) + W.get('clavicle_' + s, 0) * .6; W['clavicle_' + s] = W.get('clavicle_' + s, 0) * .4
    return W
if ON == 'daraa':                                                             # the shirt goes with the daraa where they touch
    Pq, Wq = CO['shirt']; near = 1 - ss(trees['daraa'].query(Pq)[0], .010, .030); CO['shirt'] = (Pq, mixw(Wq, like(Pq, 'daraa'), near))
def scarfw(q):
    P, F = q['lv'], q['lf']; W = arms_off(full(P, base(P, G=graph(F, len(P)), it=14), legs=False)); hd = W.pop('head', 0); W['neck_01'] = W.get('neck_01', 0) + hd; up = ss(P[:, 2], 1.53, 1.64); W = {k: v * (1 - .55 * up) for k, v in W.items()}; W['neck_01'] = W['neck_01'] + .40 * up; W['head'] = .15 * up; f = ss(-P[:, 1], .050, .100) * ss(1.50 - P[:, 2], .01, .09) * (1 - ss(np.abs(P[:, 0] - tip[0]), .05, .12)); u = np.clip((top[2] - P[:, 2]) / max(top[2] - tip[2], 1e-3), 0, 1); return mixw(W, {'scarf_1': 1 - ss(u, .3, .8), 'scarf_2': ss(u, .3, .8)}, f * .85)


def weigh(q):
    n, P = q['name'], q['lv']; m = len(P); I = lambda *k: n.startswith(k); b = q.get('bone')
    if q.get('set') == WHO and n in CO: return CO[n][1]
    if n == 'scarf': return scarfw(q)
    if n == 'wrap' or I('gog_'): return one(m, head=1)
    if n == 'veil': u = ss(P[:, 2], 1.535, 1.625); lo_ = 1 - ss(P[:, 2], 1.49, 1.54); return {'head': u, 'neck_01': (1 - u) * (1 - .5 * lo_), 'spine_03': (1 - u) * .5 * lo_}
    if STRAP(n): return like(P, ON)                                          # over the shoulder with the cloth
    if I('rig', 'cross'): W = arms_off(like(P, ON)); return W if 'strap' in n or n.startswith('cross') or n in ('rig_belt', 'rig_panel') else rigid(W, m)
    if I('round'): return rigid(like(P, ON), m)
    if I('sandal'): W = full(P, base(P, 8, .008)); return W
    if I('arm0'): return one(m, shoulder_half_l=1)
    if I('arm1'): return one(m, shoulder_half_l=.5, upperarm_twist_01_l=.5)
    if I('arm2'): return one(m, shoulder_half_l=.2, upperarm_twist_01_l=.8)
    if I('arm3'): return one(m, upperarm_twist_01_l=1)
    if I('knee_strap'): return mixw(like(P, 'pants', 8, .01), one(m, knee_half_l=1), np.full(m, .6))
    if I('knee_'): return one(m, knee_half_l=1)
    if n.endswith('_loop') and I('mag', 'tool', 'hip'): return rigid(full(P, base(P), False), m)
    for k, bn in (('mag', 'pouch_fl'), ('tool', 'pouch_fr'), ('hip_', 'pouch_b'), ('canteen', 'canteen'), ('sheath', 'knife'), ('knife', 'knife')):
        if I(k) and bn in SW: return {bn: np.ones(m)}
    if I('belt'): W = full(np.c_[P[:, :2], np.clip(P[:, 2], 1.0, 1.2)], base(np.c_[P[:, :2], np.full(m, 1.045)]), False); return rigid(W, m) if 'buckle' in n else W
    if I('arm_strap'): W = arms_off(like(P, ON, 8, .01)); e = np.exp(-(np.linalg.norm(P - A['upperarm_l'], axis=1) / .085) ** 4); W = mixw(W, one(m, shoulder_half_l=1), e); return rigid(W, m) if 'buckle' in n else W
    if I('arm_wrap', 'arm_cord', 'arm_band', 'glove', 'tape'): return full(P, base(P, 5, .0025))
    if b in ('boot', 'calf_l', 'calf_r'): W = full(P, base(P, 8, .008)); return rigid(W, m) if I('eyelet') else W
    W = arms_off(like(P, ON)); return rigid(W, m)
for q in LO + SC: q['W'] = weigh(q)
extra = []
for n, Pq in D['dup']: s = by[n]; q = dict(s, lv=Pq); q['W'] = weigh(q); extra.append(q)
# normals of the copies: turned with them
for q in extra:
    a, b = by[q['name']]['lv'], q['lv']; ca, cb = a.mean(0), b.mean(0); u, _, vt = np.linalg.svd((a - ca).T @ (b - cb)); d = np.sign(np.linalg.det(vt.T @ u.T)); M = vt.T @ np.diag([1, 1, d]) @ u.T; q['vn'] = q['vn'] @ M.T
log('weights', len(extra), 'copies')
# ------------------------------------------------------------------ meshes
def mat(n): return bpy.data.materials.get(n) or bpy.data.materials.new(n)
def build(name, V_, F, uv, N=None, W=None, mats=(), mid=None, col=None):
    me = bpy.data.meshes.new(name); F = [list(map(int, f)) for f in F] if not isinstance(F, np.ndarray) else F; ln = np.array([len(f) for f in F]); fl = (np.concatenate([np.asarray(f) for f in F]) if not isinstance(F, np.ndarray) else F.ravel()).astype(np.int32); me.vertices.add(len(V_)); me.vertices.foreach_set('co', np.asarray(V_, np.float32).ravel()); me.loops.add(len(fl)); me.loops.foreach_set('vertex_index', fl); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.r_[0, np.cumsum(ln)[:-1]].astype(np.int32)); me.polygons.foreach_set('loop_total', ln.astype(np.int32)); me.polygons.foreach_set('use_smooth', np.ones(len(F), bool)); [me.materials.append(mat(m)) for m in mats]
    if mid is not None: me.polygons.foreach_set('material_index', np.asarray(mid, np.int32))
    u = me.uv_layers.new(name='UVMap'); u.data.foreach_set('uv', (np.asarray(uv, np.float32)[fl] if len(uv) == len(V_) else np.asarray(uv, np.float32)).ravel()); me.update()
    if N is not None: me.normals_split_custom_set_from_vertices([tuple(map(float, x)) for x in N])
    if col is not None: c = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.c_[col, np.ones(len(col))].astype(np.float32).ravel()); me.color_attributes.active_color = c
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.parent = rig; a = o.modifiers.new('rig', 'ARMATURE'); a.object = rig; n = len(V_); k = [b for b in W if b in bones]; miss = [b for b in W if b not in bones and np.max(W[b]) > 0]; assert not miss, (name, miss); Dw = np.stack([np.broadcast_to(np.asarray(W[b], float), n) for b in k], 1); Dw = np.where(Dw < .004, 0, Dw); i8 = np.argsort(-Dw, 1)[:, :8 if name != 'Scav_eyes' else 4]; m = np.zeros(Dw.shape, bool); np.put_along_axis(m, i8, True, 1); Dw = np.where(m, Dw, 0); s = Dw.sum(1); assert s.min() > .2, (name, s.min()); Dw /= s[:, None]
    for j, b in enumerate(k):
        ids = np.nonzero(Dw[:, j] > 0)[0]
        if len(ids):
            g = o.vertex_groups.new(name=b); val = np.round(Dw[ids, j], 4)
            for v in np.unique(val): g.add(ids[val == v].tolist(), float(v), 'REPLACE')
    return o


def group(L, name, mt):
    Vv, Fv, Uv, Nv, k0 = [], [], [], [], 0; keys = sorted({b for q in L for b in q['W']}); WW = {b: [] for b in keys}
    for q in L:
        vm = q['vm']; Vv.append(q['lv'][vm]); Fv.append(q['uf'] + k0); Uv.append(q['uv']); Nv.append(q['vn']); k0 += len(vm); n = len(q['lv'])
        for b in keys: WW[b].append(np.broadcast_to(np.asarray(q['W'].get(b, 0.0), float), n)[vm])
    return build(name, np.concatenate(Vv), np.concatenate(Fv), np.concatenate(Uv), np.concatenate(Nv), {b: np.concatenate(v) for b, v in WW.items()}, [mt])


T_ = 'P %s ' % WHO; obs = [group(LO + extra, 'Person_cloth', T_ + 'Cloth')]
for s_, n_, m_ in (('coat', 'Scav_coat', 'Scav Coat'), ('cloth', 'Scav_cloth', 'Scav Cloth'), ('gear', 'Scav_gear', 'Scav Gear')):
    L = [q for q in SC if q['set'] == s_]
    if L: obs.append(group(L, n_, m_))
def rounded(sel, lv, Vsets):
    ids = sorted({i for f in sel for i in R['F'][f]}); mp = {i: k for k, i in enumerate(ids)}; F = [[mp[i] for i in R['F'][f]] for f in sel]; uv = np.concatenate([R['uv'][st[f]:st[f + 1]] for f in sel]); ms = sorted({int(mi[f]) for f in sel}); out = []
    for X in Vsets:
        me = bpy.data.meshes.new('r'); me.from_pydata([tuple(v) for v in X[ids]], [], F); me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.astype(np.float32).ravel()); [me.materials.append(mat('tmp%d' % k)) for k in ms]; me.polygons.foreach_set('material_index', [ms.index(int(mi[f])) for f in sel]); o = bpy.data.objects.new('r', me); bpy.context.collection.objects.link(o)
        if lv: m = o.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = lv
        bpy.context.view_layer.update(); ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); v = np.empty(len(ev.vertices) * 3); ev.vertices.foreach_get('co', v); u = np.empty(len(ev.loops) * 2); ev.uv_layers[0].data.foreach_get('uv', u); mm = np.empty(len(ev.polygons), int); ev.polygons.foreach_get('material_index', mm); out.append((v.reshape(-1, 3), [list(p.vertices) for p in ev.polygons], u.reshape(-1, 2), np.array(ms)[mm])); bpy.data.objects.remove(o)
    return out


# ------------------------------------------------------------------ the head (lids that close), the skin that shows, eyes, brows, beard
dl = np.zeros_like(V)
for n in ('eyeBlinkLeft', 'eyeBlinkRight'): z = np.load(REOM + 'morphs/L3/%s.npz' % n); dl[z['idx']] += z['delta'] * HEAD
hdV = np.array(sorted({i for f, m in zip(R['F'], mi) if m == 3 for i in f})); tr = cKDTree(Vs[hdV]); dv = (SKIN - Vs)[hdV]
def delta(P): d, i = tr.query(P, k=5); w = 1 / (d + .003) ** 2; w /= w.sum(1, keepdims=True); return (dv[i] * w[..., None]).sum(1)
full_face = P_['wrap'] != 'veiled'; face = [i for i in range(len(mi)) if (mi[i] == 3 and keep[i]) or (mi[i] == 7 and full_face)]; (v0, f0, u0, k0), (vb, *_), (v1, *_) = rounded(face, 1, [SKIN, V, SKIN + dl]); W = full(vb, base(vb, 4, .0015)); hv = len(v0); L = H['lashes']; LV = L['V'] + np.repeat(delta(L['V'].reshape(-1, 8, 3)[:, :2].mean(1)), 8, 0); root = LV.reshape(-1, 8, 3)[:, :2].mean(1); d_, i_ = cKDTree(v0).query(root); mv = np.repeat((v1 - v0)[i_], 8, 0); ez = V[[i for f, m in zip(R['F'], mi) if m == 0 for i in f]][:, 2].mean(); mv[np.repeat(root[:, 2] < ez, 8)] *= .6
VV, F2, UU = np.r_[v0, LV], f0 + (L['F'] + hv).tolist(), np.r_[u0, L['uv'][L['F'].ravel()]]; WW = {k: np.r_[np.broadcast_to(x, hv), np.zeros(len(LV))] for k, x in W.items()}; WW['head'] = np.r_[np.broadcast_to(W['head'], hv), np.ones(len(LV))]; hd = build('Scav_head', VV, F2, UU, None, WW, [T_ + 'Face', 'Scav Mouth', 'Scav Lash'], np.r_[(np.array(k0) == 7).astype(int), np.full(len(L['F']), 2)]); hd.shape_key_add(name='Basis', from_mix=False); sk = hd.shape_key_add(name='Blink', from_mix=False); sk.data.foreach_set('co', np.r_[v1, LV + mv].astype(np.float32).ravel()); sk.value = 0; obs.append(hd)
for m_, part_, lv in ((5, 'Arms', 1), (6, 'Legs', 1), (4, 'Torso', 0)):
    sel = [i for i in range(len(mi)) if mi[i] == m_ and keep[i]]
    if sel: (a0, af, au, ak), (a1, *_) = rounded(sel, lv, [V, SKIN]); obs.append(build('Scav_' + part_.lower(), a1, af, au, None, full(a0, base(a0, 4, .0015)), [T_ + part_]))
ey = [i for i in range(len(mi)) if mi[i] in (0, 1, 2)]; ids = sorted({i for f in ey for i in R['F'][f]}); mp = {i: k for k, i in enumerate(ids)}; obs.append(build('Scav_eyes', V[ids], [[mp[i] for i in R['F'][f]] for f in ey], np.concatenate([R['uv'][st[f]:st[f + 1]] for f in ey]), None, {'eye_l': (V[ids][:, 0] > 0) * 1.0, 'eye_r': (V[ids][:, 0] <= 0) * 1.0}, ['Scav Eye', 'Scav Iris', 'Scav Pupil'], [int(mi[f]) for f in ey]))
def strips(Q, ok_):
    from scipy.sparse.csgraph import connected_components
    v, F = Q['V'], Q['F']; n = len(v); e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 3]]]); k, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False); d = tr.query(v)[0]; order = np.lexsort((d, lab)); first = np.unique(lab[order], return_index=True)[1]; root = v[order][first]; m = ok_(root)[lab]; fk = m[F[:, 0]]; used = np.unique(F[fk]); mp = -np.ones(n, int); mp[used] = np.arange(len(used)); return v[used] + delta(root)[lab[used]], mp[F[fk]], Q['uv'][used], Q['N'][used], Q['C'][used], lab[used]


rng = np.random.default_rng(P_['seed']); bd = P_['beard']; J = ld('p_' + WHO).item()['J']; mz = Vs[hdV][np.argmin(np.linalg.norm(Vs[hdV] - (OLD['J0'].get('x', L3(0, -.045, 1.650)) if False else L3(0, -.045, 1.650)), axis=1))][2]; parts = [strips(H['brows'], lambda r: rng.random(len(r)) < .97)]
if full_face and bd['keep'] != 'none': parts.append(strips(H['beard'], (lambda r: np.ones(len(r), bool)) if bd['keep'] == 'full' else (lambda r: (r[:, 2] > mz + .001) & (np.abs(r[:, 0]) < .034) & (r[:, 1] < -.015))))
o_ = np.cumsum([0] + [len(p[0]) for p in parts]); C = np.concatenate([p[4] for p in parts]).copy(); lb = np.concatenate([p[5] + 100000 * k for k, p in enumerate(parts)]); gy = np.random.default_rng(P_['seed'] + 1).random(lb.max() + 1)[lb] < bd['grey']; C[gy] = np.array([.150, .140, .128]) * (.7 + .5 * (lb[gy] % 7)[:, None] / 7); obs.append(build('Scav_hair', np.concatenate([p[0] for p in parts]), np.concatenate([p[1] + k for p, k in zip(parts, o_)]), np.concatenate([p[2] for p in parts]), np.concatenate([p[3] for p in parts]), one(o_[-1], head=1), ['Scav Hair'], None, C))
tri = {o.name: sum(p.loop_total - 2 for p in o.data.polygons) for o in obs}; log('triangles', tri, sum(tri.values())); [bpy.data.materials.remove(m) for m in list(bpy.data.materials) if m.users == 0]
bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs + [rig]]; bpy.context.view_layer.objects.active = rig; out = 'work/Person_%s.glb' % WHO
bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True, export_animations=False, export_def_bones=False, export_all_influences=True, export_yup=True, export_morph=True, export_morph_normal=True, export_apply=False, export_tangents=True, export_vertex_color='ACTIVE', export_image_format='NONE'); log('wrote', out, os.path.getsize(out) // 1024, 'KB')

"""The zombies on AGLS's skeleton: python3 assemble.py <scavenger pipeline dir> <blend with the AGLS skeleton> <armature> [worker|guard]
-> <dir>/work/Zombie_<name>.glb (private: AGLS joints)"""
import os, re, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); SRC, ARM = sys.argv[2:4]; WANT = [a for a in sys.argv[4:]]; sys.path[:0] = [MAN, HERE]; os.chdir(MAN); sys.argv = [sys.argv[0], MAN, 'none']
import numpy as np, bpy
from mathutils import Vector
from scipy.spatial import cKDTree
import noise3 as nz
import dress as DR
from dress import full, base, names, R, mi, OLD, low, ld, ss, nrm, log
st = np.cumsum([0] + [len(q) for q in R['F']]); Vs, A = OLD['V'], OLD['A']; H = ld('hair').item(); L3 = lambda *a: np.array(a, float); one = lambda n, **k: {b: np.full(n, float(v)) for b, v in k.items()}
def mat(n): return bpy.data.materials.get(n) or bpy.data.materials.new(n)


def build(rig, bones, name, V_, F, uv, N=None, W=None, mats=(), mid=None, col=None):
    """A mesh with map coordinates per vertex or per corner, normals and weights."""
    me = bpy.data.meshes.new(name); ln = np.array([len(f) for f in F]); fl = np.concatenate([np.asarray(f) for f in F]).astype(np.int32); me.vertices.add(len(V_)); me.vertices.foreach_set('co', np.asarray(V_, np.float32).ravel()); me.loops.add(len(fl)); me.loops.foreach_set('vertex_index', fl); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.r_[0, np.cumsum(ln)[:-1]].astype(np.int32)); me.polygons.foreach_set('loop_total', ln.astype(np.int32)); me.polygons.foreach_set('use_smooth', np.ones(len(F), bool))
    [me.materials.append(mat(m)) for m in mats]
    if mid is not None: me.polygons.foreach_set('material_index', np.asarray(mid, np.int32))
    u = me.uv_layers.new(name='UVMap'); u.data.foreach_set('uv', (np.asarray(uv, np.float32)[fl] if len(uv) == len(V_) else np.asarray(uv, np.float32)).ravel()); me.update()
    if N is not None: me.normals_split_custom_set_from_vertices([tuple(map(float, x)) for x in N])
    if col is not None: c = me.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT'); c.data.foreach_set('color', np.c_[col, np.ones(len(col))].astype(np.float32).ravel()); me.color_attributes.active_color = c
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.parent = rig; a = o.modifiers.new('rig', 'ARMATURE'); a.object = rig
    n = len(V_); k = [b for b in W if b in bones]; miss = [b for b in W if b not in bones and np.max(W[b]) > 0]; assert not miss, miss; D = np.stack([np.broadcast_to(np.asarray(W[b], float), n) for b in k], 1); D = np.where(D < .004, 0, D); i8 = np.argsort(-D, 1)[:, :4]; m = np.zeros(D.shape, bool); np.put_along_axis(m, i8, True, 1); D = np.where(m, D, 0); s = D.sum(1); assert s.min() > .2, (name, s.min()); D /= s[:, None]          # four bones a vertex: he is one of several
    for j, b in enumerate(k):
        ids = np.nonzero(D[:, j] > 0)[0]
        if len(ids):
            g = o.vertex_groups.new(name=b); val = np.round(D[ids, j], 4)
            for v in np.unique(val): g.add(ids[val == v].tolist(), float(v), 'REPLACE')
    return o


def rounded(sel, lv, Vsets):
    """Faces rounded off by subdivision, the same way for each set of points. -> [(V, F, uv per corner, material slot)]"""
    ids = sorted({i for f in sel for i in R['F'][f]}); mp = {i: k for k, i in enumerate(ids)}; F = [[mp[i] for i in R['F'][f]] for f in sel]; uv = np.concatenate([R['uv'][st[f]:st[f + 1]] for f in sel]); ms = sorted({int(mi[f]) for f in sel}); out = []
    for X in Vsets:
        me = bpy.data.meshes.new('r'); me.from_pydata([tuple(v) for v in X[ids]], [], F); me.uv_layers.new(name='UVMap').data.foreach_set('uv', uv.astype(np.float32).ravel()); [me.materials.append(mat('tmp%d' % k)) for k in ms]; me.polygons.foreach_set('material_index', [ms.index(int(mi[f])) for f in sel]); o = bpy.data.objects.new('r', me); bpy.context.collection.objects.link(o)
        if lv: m = o.modifiers.new('s', 'SUBSURF'); m.levels = m.render_levels = lv
        bpy.context.view_layer.update(); ev = o.evaluated_get(bpy.context.evaluated_depsgraph_get()).to_mesh(); v = np.empty(len(ev.vertices) * 3); ev.vertices.foreach_get('co', v); u = np.empty(len(ev.loops) * 2); ev.uv_layers[0].data.foreach_get('uv', u); mm = np.empty(len(ev.polygons), int); ev.polygons.foreach_get('material_index', mm); out.append((v.reshape(-1, 3), [list(p.vertices) for p in ev.polygons], u.reshape(-1, 2), np.array(ms)[mm])); bpy.data.objects.remove(o)
    return out


def strips(P, keep, move):
    """Hair cards of which `keep` (by root) remain, moved with the head."""
    V, F = P['V'], P['F']; n = len(V); from_ = np.arange(n)
    from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
    e = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 3]]]); k, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)), directed=False); head = move['old']; d = move['tree'].query(V)[0]; order = np.lexsort((d, lab)); first = np.unique(lab[order], return_index=True)[1]; root = V[order][first]; ok = keep(root); m = ok[lab]; fk = m[F[:, 0]]; used = np.unique(F[fk]); mp = -np.ones(n, int); mp[used] = np.arange(len(used)); dl = move['delta'](root)[lab[used]]; return V[used] + dl, mp[F[fk]], P['uv'][used], P['N'][used], P['C'][used]


MEN = {'worker': dict(sub=(3, 4, 6), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=.42, beard=.0, seed=5, tint=(.75, .72, .68)), 'guard': dict(sub=(3, 4), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=.30, beard=.62, seed=8, tint=(1.5, 1.5, 1.5))}
for name in WANT or list(MEN):
    c, D = MEN[name], ld('zd_' + name).item(); posed = D['skin'] + D['X']; T_ = name.capitalize()
    bpy.ops.wm.open_mainfile(filepath=SRC); rig = bpy.data.objects[ARM]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o is not rig]; [bpy.data.materials.remove(m) for m in list(bpy.data.materials)]
    rig.name = rig.data.name = 'Zombie_rig'; bpy.context.view_layer.objects.active = rig; rig.select_set(True); rig.animation_data_clear()
    for p in rig.pose.bones: p.custom_shape = None; [p.constraints.remove(x) for x in list(p.constraints)]
    bpy.ops.object.mode_set(mode='EDIT'); E = rig.data.edit_bones; out_ = re.compile(r'^(CTRL_|jaw|tongue|lip_|eye_|lid_|brow_|cheek_|squint_|nostril_|nose|scarf_|hem_|hip_pouch|cuff_|pack_strap|bedroll_end|pec_|lat_|scapula_|breath_|glute_|coat_|pouch_|canteen|knife|amulet)'); [E.remove(b) for b in [b for b in E if out_.match(b.name)]]
    for s in 'lr':
        v = posed[sorted({i for f, m in zip(R['F'], mi) if m == 0 for i in f if (posed[i][0] > 0) == (s == 'l')})]; q = (v.min(0) + v.max(0)) / 2; q[1] = v[:, 1].max() - (v[:, 2].max() - v[:, 2].min()) / 2; b = E.new('eye_' + s); b.head, b.tail, b.parent, b.use_deform = Vector(q), Vector(q + L3(0, -.03, 0)), E['head'], True; b.align_roll(Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode='OBJECT'); bones = {b.name for b in rig.data.bones}; mk = lambda *a, **k: build(rig, bones, *a, **k); obs = []
    # skin: rounded where it shows close by, arms and hands as they are
    fine = [i for i in range(len(mi)) if mi[i] in c['sub']]; (vr, *_), (v1, f1, u1, k1) = rounded(fine, 1, [D['body'], posed]); sl = sorted(set(k1)); obs.append(mk('Zombie_skin', v1, f1, u1, None, full(vr, base(vr, 4, .0015)), ['Z %s %s' % (T_, c['sheets'][k]) for k in sl], [sl.index(k) for k in k1]))
    rough = [i for i in range(len(mi)) if mi[i] in (3, 4, 5, 6) and mi[i] not in c['sub'] and not (name == 'guard' and mi[i] == 6 and max(D['body'][j][2] for j in R['F'][i]) < .30)]; (v0, *_), (v1, f1, u1, k1) = rounded(rough, 0, [D['body'], posed]); sl = sorted(set(k1)); obs.append(mk('Zombie_limbs', v1, f1, u1, None, full(v0, base(v0, 4, .0015)), ['Z %s %s' % (T_, c['sheets'][k]) for k in sl], [sl.index(k) for k in k1]))
    # mouth, teeth, eyes
    ins = [i for i in range(len(mi)) if mi[i] in (7, 8, 9, 10)]; (v1, f1, u1, k1), = rounded(ins, 0, [posed]); obs.append(mk('Zombie_mouth', v1, f1, u1, None, one(len(v1), head=1), ['Z Mouth', 'Z Teeth'], (np.array(k1) == 10).astype(int)))
    ey = [i for i in range(len(mi)) if mi[i] in (0, 1, 2)]; (v1, f1, u1, k1), = rounded(ey, 0, [posed]); obs.append(mk('Zombie_eyes', v1, f1, u1, None, {'eye_l': (v1[:, 0] > 0) * 1.0, 'eye_r': (v1[:, 0] <= 0) * 1.0}, ['Z Eye', 'Z Iris', 'Z Pupil'], k1))
    # clothes
    vo = np.cumsum([0] + [len(q['vm']) for q in D['parts']]); W = {}; keys = sorted({b for q in D['parts'] for b in q['W']})
    for b in keys: W[b] = np.concatenate([np.broadcast_to(np.asarray(q['W'].get(b, 0.), float), len(q['V']))[q['vm']] for q in D['parts']])
    obs.append(mk('Zombie_cloth', np.concatenate([q['V'][q['vm']] for q in D['parts']]), np.concatenate([q['uf'] + k for q, k in zip(D['parts'], vo)]), np.concatenate([q['uv'] for q in D['parts']]), np.concatenate([q['vn'] for q in D['parts']]), W, ['Z %s Cloth' % T_]))
    if name == 'guard':                                              # the scavenger's boots, on his sheets
        for st_, m_ in (('cloth', 'Scav Cloth'), ('gear', 'Scav Gear')):
            L = [q for q in low if q['set'] == st_ and q['bone'] == 'boot' and q['name'].split('_')[0] in ('upper', 'welt', 'sole', 'tongue', 'facing', 'eyelet', 'lace', 'loop', 'collar')]; o_ = np.cumsum([0] + [len(q['vm']) for q in L]); P = np.concatenate([q['lv'][q['vm']] for q in L]); obs.append(mk('Zombie_boots_' + st_, P, np.concatenate([q['uf'] + k for q, k in zip(L, o_)]), np.concatenate([q['uv'] for q in L]), np.concatenate([q['vn'] for q in L]), full(P, base(P, 8, .008)), [m_]))
    # what is left of his hair: patches gone
    hd = np.array(sorted({i for f, m in zip(R['F'], mi) if m == 3 for i in f})); tr = cKDTree(Vs[hd]); dv = (posed - Vs)[hd]
    def delta(P): d, i = tr.query(P, k=5); w = 1 / (d + .003) ** 2; w /= w.sum(1, keepdims=True); return (dv[i] * w[..., None]).sum(1)
    mv = dict(old=Vs[hd], tree=tr, delta=delta); rng = np.random.default_rng(c['seed']); patch = lambda much, mm, s: (lambda P: (nz.fbm(P, mm, 3, s) + .55 * (rng.random(len(P)) - .5) < (much - .5) * 1.5))
    parts = [strips(H['hair'], patch(c['hair'], 60, c['seed']), mv), strips(H['brows'], lambda P: rng.random(len(P)) < .75, mv)] + ([strips(H['beard'], patch(c['beard'], 26, c['seed'] + 1), mv)] if c['beard'] else [])
    o_ = np.cumsum([0] + [len(p[0]) for p in parts]); obs.append(mk('Zombie_hair', np.concatenate([p[0] for p in parts]), np.concatenate([p[1] + k for p, k in zip(parts, o_)]), np.concatenate([p[2] for p in parts]), np.concatenate([p[3] for p in parts]), one(o_[-1], head=1), ['Z Hair'], None, np.concatenate([p[4] for p in parts]) * c['tint']))
    log(name, {o.name: sum(p.loop_total - 2 for p in o.data.polygons) for o in obs}, sum(sum(p.loop_total - 2 for p in o.data.polygons) for o in obs)); [bpy.data.materials.remove(m) for m in list(bpy.data.materials) if m.users == 0]
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs + [rig]]; bpy.context.view_layer.objects.active = rig; out = 'work/Zombie_%s.glb' % name
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True, export_animations=False, export_def_bones=False, export_all_influences=False, export_yup=True, export_morph=False, export_apply=False, export_tangents=True, export_vertex_color='ACTIVE', export_image_format='NONE'); log('wrote', out, os.path.getsize(out) // 1024, 'KB')

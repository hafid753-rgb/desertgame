"""The zombies on AGLS's skeleton: python3 assemble.py <scavenger pipeline dir> <blend with the AGLS skeleton> <armature> [worker|guard|elder|merchant|herder]
-> <dir>/work/Zombie_<name>.glb (private: AGLS joints)
A second map says where a body can come apart (AGLS breaks its zombies' limbs off): which limb a point is on and how many metres down it;
the shaders leave out what is past a cut, and the flesh in the cuts ('Zombie_flesh') shows only where there is one."""
import os, re, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); SRC, ARM = sys.argv[2:4]; WANT = [a for a in sys.argv[4:]]; sys.path[:0] = [MAN, HERE]; os.chdir(MAN); sys.argv = [sys.argv[0], MAN, 'none']
import numpy as np, bpy
from mathutils import Vector
from scipy.spatial import cKDTree
import noise3 as nz
import dress as DR
SKIRT = DR.SKIRT
from dress import full, base, names, R, mi, OLD, low, ld, ss, nrm, log
st = np.cumsum([0] + [len(q) for q in R['F']]); Vs, A = OLD['V'], OLD['A']; H = ld('hair').item(); L3 = lambda *a: np.array(a, float); one = lambda n, **k: {b: np.full(n, float(v)) for b, v in k.items()}
def mat(n): return bpy.data.materials.get(n) or bpy.data.materials.new(n)


# ------------------------------------------------------------------ limbs: 1, 2 the arms, 3, 4 the legs, 5 the head; metres from the shoulder, the hip, the foot of the neck
CUTS = {1: (.125, .365), 2: (.125, .365), 3: (.200, .505), 4: (.200, .505), 5: (.046,)}
ARMS = ('upperarm', 'lowerarm', 'hand', 'thumb', 'index', 'middle', 'ring', 'pinky', 'elbow_half', 'wrist_half', 'shoulder_half'); LEGS = ('thigh', 'calf', 'foot', 'ball', 'knee_half', 'ankle_half', 'hip_half')
def along(P, a, b, c):
    """Metres down a limb of two segments."""
    u, v = nrm(b - a), nrm(c - b); L = np.linalg.norm(b - a); t, w = (P - a) @ u, (P - b) @ v; return np.where((w > 0) & (t > .8 * L), L + w, np.minimum(t, L))
def limb(P, W):
    P = np.asarray(P, float); n = len(P); reg, m_, best = np.zeros(n), np.full(n, -.3), np.full(n, .34); sm = lambda keys, side: sum((np.broadcast_to(np.asarray(W[k], float), n) for k in W if k.startswith(keys) and k.endswith(side)), np.zeros(n)); nk = A['neck_01']
    for r, w, s_ in ((1, sm(ARMS, '_l'), along(P, A['upperarm_l'], A['lowerarm_l'], A['hand_l'])), (2, sm(ARMS, '_r'), along(P, A['upperarm_r'], A['lowerarm_r'], A['hand_r'])), (3, sm(LEGS, '_l'), along(P, A['thigh_l'], A['calf_l'], A['foot_l'])), (4, sm(LEGS, '_r'), along(P, A['thigh_r'], A['calf_r'], A['foot_r'])),
                     (5, sum((np.broadcast_to(np.asarray(W[k], float), n) for k in W if k in ('head', 'neck_01', 'eye_l', 'eye_r')), np.zeros(n)), (P - nk) @ nrm(A['head'] - nk))): k = w > best; reg[k], m_[k], best[k] = r, np.asarray(s_)[k], w[k]
    return np.c_[reg / 8, 1 - m_]          # (the export turns the second one over)


def build(rig, bones, name, V_, F, uv, N=None, W=None, mats=(), mid=None, col=None, cut=None, rest=None):
    """A mesh with map coordinates per vertex or per corner, normals and weights."""
    me = bpy.data.meshes.new(name); ln = np.array([len(f) for f in F]); fl = np.concatenate([np.asarray(f) for f in F]).astype(np.int32); me.vertices.add(len(V_)); me.vertices.foreach_set('co', np.asarray(V_, np.float32).ravel()); me.loops.add(len(fl)); me.loops.foreach_set('vertex_index', fl); me.polygons.add(len(F)); me.polygons.foreach_set('loop_start', np.r_[0, np.cumsum(ln)[:-1]].astype(np.int32)); me.polygons.foreach_set('loop_total', ln.astype(np.int32)); me.polygons.foreach_set('use_smooth', np.ones(len(F), bool))
    [me.materials.append(mat(m)) for m in mats]
    if mid is not None: me.polygons.foreach_set('material_index', np.asarray(mid, np.int32))
    u = me.uv_layers.new(name='UVMap'); u.data.foreach_set('uv', (np.asarray(uv, np.float32)[fl] if len(uv) == len(V_) else np.asarray(uv, np.float32)).ravel()); me.update()
    c2 = limb(V_ if rest is None else rest, W) if cut is None else np.asarray(cut, float); me.uv_layers.new(name='Cut').data.foreach_set('uv', c2[fl].astype(np.float32).ravel()); me.update()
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


MEN = {'worker': dict(sub=(3, 4, 6), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=.42, beard=.0, seed=5, tint=(.75, .72, .68)), 'guard': dict(sub=(3, 4), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=.30, beard=.62, seed=8, tint=(1.5, 1.5, 1.5)),
       'elder': dict(sub=(3, 4), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=0, beard=.80, seed=12, tint=(5.2, 5.4, 5.6), thin=.45), 'merchant': dict(sub=(3, 4), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=0, beard=.70, seed=13, tint=(1.2, 1.15, 1.1), belt=True, thin=.5),
       'herder': dict(sub=(3, 4), sheets={3: 'Face', 4: 'Torso', 5: 'Arms', 6: 'Legs'}, hair=0, beard=.25, seed=14, tint=(1.0, 1.0, 1.0), belt=True, thin=.5)}
for name in WANT or list(MEN):
    c, D = MEN[name], ld('zd_' + name).item(); posed = D['skin'] + D['X']; T_ = name.capitalize()
    bpy.ops.wm.open_mainfile(filepath=SRC); rig = bpy.data.objects[ARM]; [bpy.data.objects.remove(o) for o in list(bpy.data.objects) if o is not rig]; [bpy.data.materials.remove(m) for m in list(bpy.data.materials)]
    rig.name = rig.data.name = 'Zombie_rig'; bpy.context.view_layer.objects.active = rig; rig.select_set(True); rig.animation_data_clear()
    for p in rig.pose.bones: p.custom_shape = None; [p.constraints.remove(x) for x in list(p.constraints)]
    bpy.ops.object.mode_set(mode='EDIT'); E = rig.data.edit_bones; out_ = re.compile(r'^(CTRL_|jaw|tongue|lip_|eye_|lid_|brow_|cheek_|squint_|nostril_|nose|scarf_|hem_|hip_pouch|cuff_|pack_strap|bedroll_end|pec_|lat_|scapula_|breath_|glute_|coat_|pouch_|canteen|knife|amulet)'); [E.remove(b) for b in [b for b in E if out_.match(b.name)]]
    for s in 'lr':
        v = posed[sorted({i for f, m in zip(R['F'], mi) if m == 0 for i in f if (posed[i][0] > 0) == (s == 'l')})]; q = (v.min(0) + v.max(0)) / 2; q[1] = v[:, 1].max() - (v[:, 2].max() - v[:, 2].min()) / 2; b = E.new('eye_' + s); b.head, b.tail, b.parent, b.use_deform = Vector(q), Vector(q + L3(0, -.03, 0)), E['head'], True; b.align_roll(Vector((0, 0, 1)))
    for n_, h_, t_, p_ in (D.get('chain') or ()): b = E.new(n_); b.head, b.tail, b.parent, b.use_deform = Vector(h_), Vector(t_), E[p_], True; b.align_roll(Vector((0, -1, 0)) if abs(nrm(np.asarray(t_) - h_)[1]) < .9 else Vector((0, 0, 1)))
    bpy.ops.object.mode_set(mode='OBJECT'); bones = {b.name for b in rig.data.bones}; REC = []; mk = lambda *a, **k: (REC.append((a, k)), build(rig, bones, *a, **k))[1]; obs = []
    # skin: rounded where it shows close by, arms and hands as they are
    fine = [i for i in range(len(mi)) if mi[i] in c['sub']]; (vr, *_), (v1, f1, u1, k1) = rounded(fine, 1, [D['body'], posed]); sl = sorted(set(k1)); obs.append(mk('Zombie_skin', v1, f1, u1, None, full(vr, base(vr, 4, .0015)), rest=vr, mats= ['Z %s %s' % (T_, c['sheets'][k]) for k in sl], mid=[sl.index(k) for k in k1]))
    rough = [i for i in range(len(mi)) if mi[i] in (3, 4, 5, 6) and mi[i] not in c['sub'] and not (name == 'guard' and mi[i] == 6 and max(D['body'][j][2] for j in R['F'][i]) < .30)]; (v0, *_), (v1, f1, u1, k1) = rounded(rough, 0, [D['body'], posed]); sl = sorted(set(k1)); obs.append(mk('Zombie_limbs', v1, f1, u1, None, full(v0, base(v0, 4, .0015)), rest=v0, mats= ['Z %s %s' % (T_, c['sheets'][k]) for k in sl], mid=[sl.index(k) for k in k1]))
    # mouth, teeth, eyes
    ins = [i for i in range(len(mi)) if mi[i] in (7, 8, 9, 10)]; (v1, f1, u1, k1), = rounded(ins, 0, [posed]); obs.append(mk('Zombie_mouth', v1, f1, u1, None, one(len(v1), head=1), ['Z Mouth', 'Z Teeth'], (np.array(k1) == 10).astype(int), cut=np.tile([5 / 8, 1 - .3], (len(v1), 1))))
    ey = [i for i in range(len(mi)) if mi[i] in (0, 1, 2)]; (v1, f1, u1, k1), = rounded(ey, 0, [posed]); obs.append(mk('Zombie_eyes', v1, f1, u1, None, {'eye_l': (v1[:, 0] > 0) * 1.0, 'eye_r': (v1[:, 0] <= 0) * 1.0}, ['Z Eye', 'Z Iris', 'Z Pupil'], k1, cut=np.tile([5 / 8, 1 - .3], (len(v1), 1))))
    # clothes
    vo = np.cumsum([0] + [len(q['vm']) for q in D['parts']]); W = {}; keys = sorted({b for q in D['parts'] for b in q['W']})
    for b in keys: W[b] = np.concatenate([np.broadcast_to(np.asarray(q['W'].get(b, 0.), float), len(q['V']))[q['vm']] for q in D['parts']])
    obs.append(mk('Zombie_cloth', np.concatenate([q['V'][q['vm']] for q in D['parts']]), np.concatenate([q['uf'] + k for q, k in zip(D['parts'], vo)]), np.concatenate([q['uv'] for q in D['parts']]), np.concatenate([q['vn'] for q in D['parts']]), W, ['Z %s Cloth' % T_]))
    if name == 'guard':                                              # the scavenger's boots, on his sheets
        for st_, m_ in (('cloth', 'Scav Cloth'), ('gear', 'Scav Gear')):
            L = [q for q in low if q['set'] == st_ and q['bone'] == 'boot' and q['name'].split('_')[0] in ('upper', 'welt', 'sole', 'tongue', 'facing', 'eyelet', 'lace', 'loop', 'collar')]; o_ = np.cumsum([0] + [len(q['vm']) for q in L]); P = np.concatenate([q['lv'][q['vm']] for q in L]); obs.append(mk('Zombie_boots_' + st_, P, np.concatenate([q['uf'] + k for q, k in zip(L, o_)]), np.concatenate([q['uv'] for q in L]), np.concatenate([q['vn'] for q in L]), full(P, base(P, 8, .008)), [m_]))
    if c.get('belt'):                                                 # the scavenger's belt round another waist
        L = [dict(q) for q in low if q['name'].startswith('belt') and not q['name'].startswith('belt2')]; cv = low[0]['lv']; TH_ = np.linspace(-np.pi, np.pi, 73)[:-1]; tp = next(q['V'] for q in D['parts'] if q['name'] in DR.TOP)
        def girth(P): m = (np.abs(P[:, 2] - 1.045) < .020) & (np.abs(P[:, 0]) < .30); q = P[m]; r = np.hypot(q[:, 0], q[:, 1] - .012); a = np.arctan2(q[:, 0], -(q[:, 1] - .012)); return np.array([np.percentile(r[np.abs(np.angle(np.exp(1j * (a - t)))) < .13], 90) for t in TH_])
        dr = girth(np.asarray(tp)) - girth(np.asarray(cv))
        for q in L: P = q['lv']; a = np.arctan2(P[:, 0], -(P[:, 1] - .012)); q['lv'] = P + nrm(np.c_[P[:, 0], P[:, 1] - .012, 0 * a]) * (np.interp(a, TH_, dr, period=2 * np.pi) + .002)[:, None]
        o_ = np.cumsum([0] + [len(q['vm']) for q in L]); P = np.concatenate([q['lv'][q['vm']] for q in L]); obs.append(mk('Zombie_belt', P, np.concatenate([q['uf'] + k for q, k in zip(L, o_)]), np.concatenate([q['uv'] for q in L]), np.concatenate([q['vn'] for q in L]), full(np.c_[P[:, :2], np.full(len(P), 1.045)], base(np.c_[P[:, :2], np.full(len(P), 1.045)]), False), ['Scav Gear']))
    # ------------------------------------------------------------------ the flesh in the cuts: the body's end faces out, the piece's end faces back
    T3 = np.array([[f[0], f[k], f[k + 1]] for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6) for k in range(1, len(f) - 1)]); wb = full(D['body'], base(D['body'], 4, .0015)); lm = limb(D['body'], wb); rg_, sg = np.round(lm[:, 0] * 8).astype(int), 1 - lm[:, 1]; Pv, Pf, Pu, Pn, Pc, k0 = [], [], [], [], [], 0; Wk = [b for b in wb if b in bones]; Ww = {b: [] for b in Wk}; rc = np.random.default_rng(c['seed'])
    for r_, cuts in CUTS.items():
        ok_ = (rg_[T3] == r_).all(1)
        for j_, c_ in enumerate(cuts):
            t_ = T3[ok_]; d_ = sg[t_] - c_; x_ = t_[(d_.min(1) < 0) & (d_.max(1) >= 0)]; pts, ws = [], []
            for f in x_:
                for a_, b_ in ((0, 1), (1, 2), (2, 0)):
                    da, db = sg[f[a_]] - c_, sg[f[b_]] - c_
                    if (da < 0) != (db < 0): u_ = da / (da - db); pts.append(posed[f[a_]] * (1 - u_) + posed[f[b_]] * u_); ws.append([wb[k][f[a_]] * (1 - u_) + wb[k][f[b_]] * u_ for k in Wk])
            pts, ws = np.array(pts), np.array(ws); cen = pts.mean(0); ax = nrm({1: A['lowerarm_l'] - A['upperarm_l'], 2: A['lowerarm_r'] - A['upperarm_r'], 3: A['calf_l'] - A['thigh_l'], 4: A['calf_r'] - A['thigh_r'], 5: A['head'] - A['neck_01']}[r_] if j_ == 0 else {1: A['hand_l'] - A['lowerarm_l'], 2: A['hand_r'] - A['lowerarm_r'], 3: A['foot_l'] - A['calf_l'], 4: A['foot_r'] - A['calf_r']}[r_]); ux = nrm(np.cross(ax, L3(.1, 1, .2))); uy = np.cross(ax, ux); an = np.arctan2((pts - cen) @ uy, (pts - cen) @ ux); rr = np.linalg.norm((pts - cen) - ((pts - cen) @ ax)[:, None] * ax, axis=1); N_ = 28; th_ = np.arange(N_) / N_ * 2 * np.pi; o_ = np.argsort(an); rad = np.interp(th_, an[o_], rr[o_], period=2 * np.pi); wm = ws.mean(0)
            for sd_, sign in ((10 + j_, 1.0), (20 + j_, -1.0)):
                rings = [(1.0, .0), (.86, .0065), (.66, .0080), (.40, .0120), (.22, .0150), (.14, .0125)]; vs = []; us = []
                for q_, h_ in rings: jt = rc.normal(0, .0016 if q_ < 1 else 0, N_); w_ = rad * q_ if q_ > .3 else np.full(N_, rad.mean() * q_); vs.append(cen + (np.cos(th_)[:, None] * ux + np.sin(th_)[:, None] * uy) * w_[:, None] + ax * sign * (h_ + jt)[:, None]); us.append(np.c_[.5 + .5 * q_ * np.cos(th_), .5 + .5 * q_ * np.sin(th_)])
                vs = np.r_[np.concatenate(vs), [cen + ax * sign * .009]]; us = np.r_[np.concatenate(us), [[.5, .5]]]; nr = len(rings); F_ = [[i * N_ + k, i * N_ + (k + 1) % N_, (i + 1) * N_ + (k + 1) % N_, (i + 1) * N_ + k] for i in range(nr - 1) for k in range(N_)]; F_ = [t for q4 in F_ for t in ([q4[0], q4[1], q4[2]], [q4[0], q4[2], q4[3]])] + [[(nr - 1) * N_ + k, (nr - 1) * N_ + (k + 1) % N_, nr * N_] for k in range(N_)]; F_ = np.array(F_); F_ = F_ if sign > 0 else F_[:, ::-1]; Pv.append(vs); Pf.append(F_ + k0); Pu.append(us); Pc.append(np.c_[np.full(len(vs), r_ / 8), np.full(len(vs), 1. - sd_)]); k0 += len(vs)
                for b, w_ in zip(Wk, wm): Ww[b].append(np.full(len(vs), w_))
    obs.append(mk('Zombie_flesh', np.concatenate(Pv), np.concatenate(Pf), np.concatenate(Pu), None, {b: np.concatenate(v) for b, v in Ww.items()}, ['Z Flesh'], cut=np.concatenate(Pc)))
    # what is left of his hair: patches gone
    hd = np.array(sorted({i for f, m in zip(R['F'], mi) if m == 3 for i in f})); tr = cKDTree(Vs[hd]); dv = (posed - Vs)[hd]
    def delta(P): d, i = tr.query(P, k=5); w = 1 / (d + .003) ** 2; w /= w.sum(1, keepdims=True); return (dv[i] * w[..., None]).sum(1)
    mv = dict(old=Vs[hd], tree=tr, delta=delta); rng = np.random.default_rng(c['seed']); patch = lambda much, mm, s: (lambda P: (nz.fbm(P, mm, 3, s) + .55 * (rng.random(len(P)) - .5) < (much - .5) * 1.5) & (rng.random(len(P)) < c.get('thin', 1.0)))
    parts = [strips(H['hair'], patch(c['hair'], 60, c['seed']), mv), strips(H['brows'], lambda P: rng.random(len(P)) < .75, mv)] + ([strips(H['beard'], patch(c['beard'], 26, c['seed'] + 1), mv)] if c['beard'] else [])
    o_ = np.cumsum([0] + [len(p[0]) for p in parts]); obs.append(mk('Zombie_hair', np.concatenate([p[0] for p in parts]), np.concatenate([p[1] + k for p, k in zip(parts, o_)]), np.concatenate([p[2] for p in parts]), np.concatenate([p[3] for p in parts]), one(o_[-1], head=1), ['Z Hair'], None, np.concatenate([p[4] for p in parts]) * c['tint']))
    # ------------------------------------------------------------------ every limb once more by itself, for when it lies on the ground
    for r_ in CUTS:
        got = []
        for a_, k_ in list(REC):
            nm, V_, F_, uv_, N_, W_, mt_, mid_, col_ = (list(a_) + [None] * 9)[:9]; mt_, mid_ = k_.get('mats', mt_), k_.get('mid', mid_); V_ = np.asarray(V_, float); c2 = np.asarray(k_['cut'], float) if k_.get('cut') is not None else limb(V_ if k_.get('rest') is None else k_['rest'], W_); in_ = (np.round(c2[:, 0] * 8) == r_) & ((1 - c2[:, 1] > CUTS[r_][0] - .035) | (nm == 'Zombie_flesh')); ok = np.array([bool(in_[list(f)].all()) for f in F_])
            if nm == 'Zombie_belt' or not ok.any(): continue
            Fk = [list(map(int, f)) for f, o in zip(F_, ok) if o]; used = np.unique(np.concatenate(Fk)); mp = -np.ones(len(V_), int); mp[used] = np.arange(len(used)); ln = np.array([len(f) for f in F_]); at = lambda q: None if q is None else np.asarray(q)[used]; uv2 = np.asarray(uv_)[used] if len(uv_) == len(V_) else np.asarray(uv_)[np.repeat(ok, ln)]
            got.append(build(rig, bones, 'part', V_[used], [[int(mp[i]) for i in f] for f in Fk], uv2, at(N_), {b: np.broadcast_to(np.asarray(w, float), len(V_))[used] for b, w in W_.items()}, mt_, None if mid_ is None else np.asarray(mid_)[ok], at(col_), cut=c2[used]))
        bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in got]; bpy.context.view_layer.objects.active = got[0]
        if len(got) > 1: bpy.ops.object.join()
        o = bpy.context.view_layer.objects.active; o.name = o.data.name = 'Zombie_piece_%d' % r_; obs.append(o)
    log(name, {o.name: sum(p.loop_total - 2 for p in o.data.polygons) for o in obs}, sum(sum(p.loop_total - 2 for p in o.data.polygons) for o in obs)); [bpy.data.materials.remove(m) for m in list(bpy.data.materials) if m.users == 0]
    bpy.ops.object.select_all(action='DESELECT'); [o.select_set(True) for o in obs + [rig]]; bpy.context.view_layer.objects.active = rig; out = 'work/Zombie_%s.glb' % name
    bpy.ops.export_scene.gltf(filepath=os.path.abspath(out), export_format='GLB', use_selection=True, export_animations=False, export_def_bones=False, export_all_influences=False, export_yup=True, export_morph=False, export_apply=False, export_tangents=True, export_vertex_color='ACTIVE', export_image_format='NONE'); log('wrote', out, os.path.getsize(out) // 1024, 'KB')

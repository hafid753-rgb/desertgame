"""Puts the new outfit on North's rig.
python3 build.py <rig.blend> <kit.npy> <scarf.npy> <body.npy> <texdir> <out.blend>
Kept from the old mesh, with its weights: face, eyes, brows, forearms, watch
and wrap, gloves, boots, the flag. Everything else is replaced."""
import os, sys
import numpy as np, bpy, bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from collections import defaultdict
import scipy.sparse as sp, scipy.sparse.csgraph as cg
from scipy.spatial import cKDTree
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from shapes import nrm, ss, Surf
rigf, kitf, scf, bodyf, texd, out = sys.argv[1:7]
A = lambda *a: np.array(a, float)
kit = list(np.load(kitf, allow_pickle=True)) + list(np.load(scf, allow_pickle=True)); body = np.load(bodyf, allow_pickle=True).item()
bpy.ops.wm.open_mainfile(filepath=rigf)
rig, old = bpy.data.objects['North_rig'], bpy.data.objects['North_stand_in']; me = old.data
bones = {b.name: (np.array(b.head_local), np.array(b.tail_local)) for b in rig.data.bones}
to_s = lambda c: np.where(np.asarray(c) <= .0031308, np.asarray(c) * 12.92, 1.055 * np.maximum(c, 1e-9) ** (1 / 2.4) - .055)


def low(P, scale, seed):
    r = np.random.default_rng(seed); o = 0
    for k in range(7): o = o + np.sin(P @ nrm(r.normal(size=3)) * 6.283 / scale * (.55 + .28 * k) + r.uniform(0, 6.28)) / (1 + .25 * k)
    return o / 3.6


# ------------------------------------------------------------- the old mesh: keep, and read the hair
n = len(me.vertices); V = np.empty(n * 3); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3); names = [m.name for m in me.materials]
E = np.empty(len(me.edges) * 2, int); me.edges.foreach_get('vertices', E); E = E.reshape(-1, 2); nc, lab = cg.connected_components(sp.coo_matrix((np.ones(len(E)), (E[:, 0], E[:, 1])), (n, n)), directed=False)
mi = np.empty(len(me.polygons), int); me.polygons.foreach_get('material_index', mi); F = [list(p.vertices) for p in me.polygons]; c = np.array([V[f].mean(0) for f in F]); L = lab[[f[0] for f in F]]
lo, hi = np.full((nc, 3), 9.), np.full((nc, 3), -9.); np.minimum.at(lo, lab, V); np.maximum.at(hi, lab, V); M = lambda *k: np.isin(mi, [names.index(x) for x in k])
flag = M('Webbing') & (lo[L][:, 0] > .24) & (hi[L][:, 0] < .34) & (lo[L][:, 2] > 1.35)
wrist = ~M('Skin', 'Groom', 'Iris', 'Twill', 'Canvas') & (np.abs(lo[L][:, 0]) > .40) & (lo[L][:, 0] * hi[L][:, 0] > 0) & (hi[L][:, 2] < np.where(M('Webbing'), 1.26, 1.19))
hairy = M('Groom') & ((lo[L][:, 2] < 1.722) | (hi[L][:, 2] > 1.785) | (np.maximum(np.abs(lo[L][:, 0]), np.abs(hi[L][:, 0])) > .058))
keep = (M('Groom') & ~hairy) | M('Iris', 'Hide gloves', 'Forearms') | wrist | flag | (M('Skin') & ~((c[:, 2] < 1.585) & (np.hypot(c[:, 0], c[:, 1] - .03) > .078))) | ((hi[L][:, 2] < .31) & ~M('Canvas', 'Twill', 'Groom', 'Skin', 'Iris'))
# the wrist wrap ends where the rolled cuff begins
for sx in (1, -1):
    a_, b_ = (bones[k + ('_l' if sx > 0 else '_r')][0] for k in ('lowerarm', 'hand')); keep &= ~(wrist & M('Webbing') & (c[:, 0] * sx > 0) & ((c - a_) @ (b_ - a_) / ((b_ - a_) @ (b_ - a_)) < .37))
# his canteen, on the new belt
can = M('Rubber', 'Webbing', 'Hardware', 'Waxed leather') & (lo[L][:, 0] > .145) & (hi[L][:, 0] < .26) & (lo[L][:, 2] > .87) & (hi[L][:, 2] < 1.13); keep |= can; print('canteen', int(can.sum()), 'faces')
# hair roots, lengths and lie, from his own cards
skinF = [F[i] for i in np.nonzero(M('Skin'))[0]]; st = BVHTree.FromPolygons([Vector(v) for v in V], skinF); g = defaultdict(set)
for i in np.nonzero(hairy)[0]: g[L[i]].update(F[i])
R = []
for vs in g.values():
    q = V[list(vs)]; h = [st.find_nearest(Vector(p)) for p in q]; d = np.array([x[3] for x in h]); a, b = d.argmin(), d.argmax(); R.append([*h[a][0], d[b], *(q[b] - q[a]), *h[a][1]])
R = np.array(R); print('hair cards read', len(R))
# his hair again as fine strands lying down, over the hair in the skin's photo
CV, CF, CC, CN = [], [], [], []; rc = np.random.default_rng(2)
for x in R:
    r0, hh, ax, nn = x[:3], x[3], x[4:7], nrm(x[7:]); bd = float(ss(r0[2], 1.725, 1.690)); side_ = float(ss(r0[2], 1.80, 1.73)) * (1 - bd); L0 = min(np.linalg.norm(ax), .014)
    comb = A(np.sign(r0[0]) * .10 * bd, .30 * (1 - bd), -.35 * (1 - bd) * (r0[1] > -.03) - .85 * bd); base = nrm(nrm(ax - nn * (ax @ nn) + 1e-7) * .5 + comb)
    for k in range(3 if bd < .5 else 2):
        o = rc.normal(0, .0016 if k else 0.0003, 3); o -= nn * (o @ nn); p0, n0, _, _ = st.find_nearest(Vector(r0 + o)); p0, n0 = np.array(p0), np.array(n0); n0 = n0 if n0 @ nn > 0 else nn
        d_ = nrm(base + rc.normal(0, .28, 3)); d_ = nrm(d_ - n0 * (d_ @ n0)); LL = max(L0, .003) * rc.uniform(.5, 1.0) * (1 - .45 * side_) * (.85 if bd < .5 else 1.0); up_ = .62 * (1 - bd) * (1 - .4 * side_) + .30 * bd
        w = nrm(np.cross(d_, n0)) * .00034 * rc.uniform(.7, 1.2); mid = p0 + d_ * LL * .5 + n0 * LL * up_ * .62; tip = p0 + d_ * LL * .98 + n0 * LL * up_; i = len(CV); p0 = p0 - n0 * .0004
        CV += [p0 - w, p0 + w, mid + w * .7, mid - w * .7, tip]; CF += [[i, i + 1, i + 2, i + 3], [i + 3, i + 2, i + 4]]; sh = rc.uniform(.65, 1.5); cl = np.array([.120, .092, .074]) * sh; CC += [cl * .5, cl * .5, cl * 1.0, cl * 1.0, cl * 1.35]; CN += [n0] * 5
cards = dict(V=np.array(CV), F=CF, mat='Groom', col=(1, 1, 1), bone='head', rgba=np.c_[np.array(CC), np.ones(len(CC))], uvV=np.array(CV), uvN=np.array(CV), nrm=np.array(CN)); print('strands', len(CF) // 2)

# his bright boot buckles, dulled
ca0 = me.color_attributes['Color'].data
for i in np.nonzero(M('Hardware') & keep)[0]:
    for l in me.polygons[i].loop_indices: ca0[l].color = [x * .42 for x in ca0[l].color[:3]] + [1]
for i in np.nonzero(M('Groom') & keep)[0]:
    sh = .75 + .6 * ((L[i] * 7919) % 97) / 97
    for l in me.polygons[i].loop_indices: ca0[l].color = [.095 * sh, .072 * sh, .058 * sh, 1]
# the flag onto the new sleeve
js = Surf(kit[0]); fv = sorted({i for i in np.nonzero(flag)[0] for i in F[i]}); size = lambda l: float(np.linalg.norm(hi[l] - lo[l]))
fl = sorted({lab[i] for i in fv}, key=size, reverse=True); big = fl[:3]                # cloth, red, green; then the crescent and the star
sh = {}
for i in fv:
    d, m_ = js.height(V[i]); sh[i] = V[i] - m_ * (d - (.0020 + .0013 * (big.index(lab[i]) if lab[i] in big else 3 if lab[i] == fl[3] else 4)))
for i, p in sh.items():
    me.vertices[i].co = p
    if me.shape_keys:
        for kb in me.shape_keys.key_blocks: kb.data[i].co = p
bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[bm.faces[i] for i in np.nonzero(~keep)[0]], context='FACES'); bm.to_mesh(me); bm.free(); print('kept', len(me.polygons), 'faces')

# ------------------------------------------------------------- weights: MakeHuman's, on AGLS's spine, spread like build_rig.py
bv = body['V']; bn = list(body['W']); BW = np.zeros((len(bv), len(bn)))
for j, k in enumerate(bn): BW[body['W'][k][0], j] = body['W'][k][1]
use = np.array(sorted({i for f, gg in zip(body['F'], body['G']) if gg == 'helper-tights' for i in f} | {i for f, gg in zip(body['F'], body['G']) if gg == 'body' for i in f if bv[i][2] > .2}))
use = use[BW[use].sum(1) > .5]; bt = cKDTree(bv[use]); JP = {k: bones[k][0] for k in ('pelvis', 'spine_01', 'spine_02', 'spine_03', 'neck_01')}


PACK = (.45, .40, .15)


def weigh(P, rule):
    P = np.asarray(P); d, i = bt.query(P, k=10); w = 1 / (d + .012) ** 2; w /= w.sum(1, keepdims=True); B = (BW[use][i] * w[..., None]).sum(1); W = {k: B[:, j].copy() for j, k in enumerate(bn)}; N_ = len(P); z0 = lambda: np.zeros(N_)
    if rule == 'head': return {'head': np.ones(N_)}
    if rule in ('pack', 'pack_top', 'bedroll'): return {rule: np.full(N_, PACK[0]), 'spine_02': np.full(N_, PACK[1]), 'spine_01': np.full(N_, PACK[2])}      # leans with his whole back: AglsRifleLayer.on_back has the same shares
    if rule.startswith('hip_pouch'): return {rule: np.full(N_, .8), 'spine_01': np.full(N_, .2)}
    if rule in ('belt', 'strap', 'scarf'):                     # these do not go with an arm or a leg
        for s in 'lr':
            W['clavicle_' + s] = W.get('clavicle_' + s, z0()) + W.pop('upperarm_' + s, z0()) + W.pop('lowerarm_' + s, z0()); W['pelvis'] = W.get('pelvis', z0()) + W.pop('thigh_' + s, z0())
    tors = sum(W.pop(k, z0()) for k in ('pelvis', 'spine_01', 'spine_02', 'spine_03')); cs = [1.00, 1.17, 1.33, 1.46]
    for j, k in enumerate(('pelvis', 'spine_01', 'spine_02', 'spine_03')): W[k] = tors * np.interp(P[:, 2], cs, [1. if q == j else 0. for q in range(4)])
    if rule == 'strap':
        q = ss(P[:, 1], .10, .175); W = {k: v * (1 - q) for k, v in W.items()}; W['pack'] = q * PACK[0]; W['spine_02'] = W['spine_02'] + q * PACK[1]; W['spine_01'] = W['spine_01'] + q * PACK[2]
    if rule == 'scarf':
        up = ss(P[:, 2], 1.565, 1.625); hd = W.pop('head', z0()); W['neck_01'] = W.get('neck_01', z0()) + hd; W = {k: v * (1 - .6 * up) for k, v in W.items()}; W['neck_01'] += .6 * up

    def spread(bone, stops):
        if bone not in W: return
        a, b = bones[bone]; ax = b - a; t = (P - a) @ ax / (ax @ ax); src = W[bone]; W[bone] = z0(); ts = [q[0] for q in stops]
        for j, (_, k) in enumerate(stops): W[k] = W.get(k, z0()) + src * np.interp(t, ts, [1. if q == j else 0. for q in range(len(ts))])
    for s in 'lr':
        spread('upperarm_' + s, [(.12, 'upperarm_twist_01_' + s), (.5, 'upperarm_twist_02_' + s), (.88, 'upperarm_' + s)]); spread('lowerarm_' + s, [(.15, 'lowerarm_' + s), (.52, 'lowerarm_twist_01_' + s), (.88, 'lowerarm_twist_02_' + s)])
        spread('thigh_' + s, [(.12, 'thigh_twist_02_' + s), (.5, 'thigh_twist_01_' + s), (.88, 'thigh_' + s)]); spread('calf_' + s, [(.15, 'calf_' + s), (.5, 'calf_twist_01_' + s), (.88, 'calf_twist_02_' + s)])
    G = lambda k: W.get(k, z0())
    for s in 'lr':
        for j, X, Y in (('shoulder', ['clavicle_' + s, 'spine_03'], ['upperarm_twist_01_' + s, 'upperarm_twist_02_' + s]), ('elbow', ['upperarm_' + s, 'upperarm_twist_02_' + s], ['lowerarm_' + s, 'lowerarm_twist_01_' + s]),
                        ('hip', ['pelvis', 'spine_01'], ['thigh_twist_02_' + s, 'thigh_twist_01_' + s]), ('knee', ['thigh_' + s, 'thigh_twist_01_' + s], ['calf_' + s, 'calf_twist_01_' + s]), ('ankle', ['calf_twist_02_' + s, 'calf_twist_01_' + s], ['foot_' + s])):
            a, b = sum(G(x) for x in X), sum(G(x) for x in Y); m = np.minimum(a, b) * .8
            for grp, tot in ((X, a), (Y, b)):
                for x in grp:
                    if x in W: W[x] = W[x] * (1 - m / np.maximum(tot, 1e-9))
            W['%s_half_%s' % (j, s)] = 2 * m
    return W


# ------------------------------------------------------------- materials
def image(f, data=False):
    im = bpy.data.images.load(os.path.join(texd, f)); im.colorspace_settings.name = 'Non-Color' if data else 'sRGB'; im.pack(); return im


def material(name, tex=None, rough=.9, metal=0.0, strength=1.0):
    m = bpy.data.materials.new(name); m.use_nodes = True; nt = m.node_tree; b = nt.nodes['Principled BSDF']; b.inputs['Roughness'].default_value = rough; b.inputs['Metallic'].default_value = metal
    at = nt.nodes.new('ShaderNodeVertexColor'); at.layer_name = 'Color'
    if not tex: nt.links.new(at.outputs['Color'], b.inputs['Base Color']); return m
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = image(tex + '_c.png'); mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1
    nt.links.new(t.outputs['Color'], mx.inputs[6]); nt.links.new(at.outputs['Color'], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
    r = nt.nodes.new('ShaderNodeTexImage'); r.image = image(tex + '_r.png', True); sep = nt.nodes.new('ShaderNodeSeparateColor'); nt.links.new(r.outputs['Color'], sep.inputs[0]); nt.links.new(sep.outputs[1], b.inputs['Roughness'])
    q = nt.nodes.new('ShaderNodeTexImage'); q.image = image(tex + '_n.png', True); nm = nt.nodes.new('ShaderNodeNormalMap'); nm.inputs['Strength'].default_value = strength; nt.links.new(q.outputs['Color'], nm.inputs['Color']); nt.links.new(nm.outputs['Normal'], b.inputs['Normal']); return m


mats = {'Canvas': material('Field canvas', 'canvas', strength=.8), 'Scarf': material('Scarf cloth', 'scarf', strength=.9), 'Leather': material('Tack leather', 'leather', strength=.9), 'Wool': material('Blanket wool', 'wool'),
        'Metal': material('Brass', rough=.42, metal=.85), 'Plain': material('Thread and horn', rough=.7)}
mats['Groom'] = bpy.data.materials['Groom']; mats['Horn'] = mats['Thread'] = mats['Plain']; TILE = {'Canvas': .125, 'Scarf': .115, 'Leather': .14, 'Wool': .16, 'Metal': .1, 'Plain': .1, 'Horn': .1, 'Thread': .1}
order = list(dict.fromkeys(m.name for m in mats.values())); slot = {k: order.index(m.name) for k, m in mats.items()}

# nothing pokes through the scarf: the jacket goes under it, what is sewn or strapped on is cut away there
sf = Surf(kit[-1]); eg = defaultdict(int); moved = cutn = 0
for f in kit[-1]['F']:
    for q in range(len(f)): eg[tuple(sorted((f[q], f[(q + 1) % len(f)])))] += 1
rimt = cKDTree(np.asarray(kit[-1]['V'])[sorted({i for e, k in eg.items() if k == 1 for i in e})])
for p in kit[:-1]:
    PV = p['V']
    if not len(PV) or PV[:, 2].max() < 1.42 or p['bone'] in ('pack', 'pack_top'): continue
    hid_ = np.zeros(len(PV), bool)
    for i in np.nonzero(PV[:, 2] > 1.42)[0]:
        c_, n_ = sf.near(PV[i]); r_ = PV[i] - c_; h_ = r_ @ n_
        if not (-.030 < h_ < .016 and np.linalg.norm(r_) - abs(h_) < .0006 and rimt.query(PV[i])[0] > .012): continue
        hid_[i] = True
        if p.get('name') == 'jacket' and h_ > -.0025: PV[i] = PV[i] - n_ * (h_ + .0035); moved += 1
    if p.get('name') != 'jacket' and hid_.any():
        n0 = len(p['F']); p['F'] = [f for f in p['F'] if not hid_[f].all()]; cutn += n0 - len(p['F'])
print('under the scarf: moved', moved, 'cut', cutn)
# ------------------------------------------------------------- one mesh of all new parts
AV, AF, AM, AC, AUV, WT, sm = [], [], [], [], [], defaultdict(list), []; k0 = 0
for p in [q for q in kit if len(q['V'])] + [cards]:
    PV, PF = np.asarray(p['V']), p['F']; AV.append(PV); AF += [[i + k0 for i in f] for f in PF]; AM += [slot[p['mat']]] * len(PF)
    if 'rgba' in p:
        AC.append(p['rgba']); 
        for f in PF:
            nn = np.abs(p['uvN'][f].mean(0)); ax = [i for i in range(3) if i != nn.argmax()]; AUV += [tuple(p['uvV'][i][ax]) for i in f]
    else:
        col = np.repeat(np.asarray(p['col'], float)[None], len(PV), 0); AC.append(np.c_[col, np.ones(len(PV))]); t = TILE[p['mat']]; off = np.random.default_rng(k0).random(2)
        for f in PF:
            q = PV[f]; nn = np.abs(np.cross(q[1] - q[0], q[2] - q[0])); a = nn.argmax(); ax = [(1, 2), (0, 2), (0, 1)][a]; AUV += [(v[ax[0]] / t + off[0], v[ax[1]] / t + off[1]) for v in q]
    for k, w in weigh(PV, p['bone']).items(): WT[k].append((k0, w))
    k0 += len(PV)
AV = np.concatenate(AV); AC = np.concatenate(AC); nm = bpy.data.meshes.new('kit'); nm.from_pydata([tuple(v) for v in AV], [], AF); nm.polygons.foreach_set('material_index', AM); nm.polygons.foreach_set('use_smooth', [True] * len(AF))
for k in order: nm.materials.append(bpy.data.materials[k])
uv = nm.uv_layers.new(name=me.uv_layers[0].name); uv.data.foreach_set('uv', np.array(AUV, float).ravel()); nm.update()
new = bpy.data.objects.new('kit', nm); bpy.context.collection.objects.link(new); NN = np.empty(len(AV) * 3); nm.vertices.foreach_get('normal', NN); NN = NN.reshape(-1, 3)
D = np.zeros((len(AV), len(WT))); wn = list(WT)
for j, k in enumerate(wn):
    for a, w in WT[k]: D[a:a + len(w), j] = w
nh = len(cards['V']); order8 = np.argsort(-D, 1)[:, :8]; mk = np.zeros(D.shape, bool); np.put_along_axis(mk, order8, True, 1); D = np.where(mk, D, 0); print('unweighted', int((D.sum(1) < .5).sum())); D /= np.maximum(D.sum(1, keepdims=True), 1e-9)
for j, k in enumerate(wn):
    ids = np.nonzero(D[:, j] > 1e-3)[0]
    if len(ids):
        vg = new.vertex_groups.new(name=k)
        for i in ids: vg.add([int(i)], float(D[i, j]), 'REPLACE')

# ------------------------------------------------------------- wear: open sky, folds, sun and dust, in the vertex colour
sc = bpy.context.scene; sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 48; w_ = sc.world or bpy.data.worlds.new('w'); sc.world = w_; w_.light_settings.distance = .16; sc.render.bake.margin = 0
occ = nm.color_attributes.new('AO', 'FLOAT_COLOR', 'POINT'); nm.color_attributes.active_color = occ
hv = np.zeros(len(AV), bool); hv[-nh:] = True; hb2 = bpy.data.meshes.new('noh'); hid = new.copy(); hid.data = nm.copy(); bpy.context.collection.objects.link(hid)
bm = bmesh.new(); bm.from_mesh(hid.data); bm.verts.ensure_lookup_table(); bmesh.ops.delete(bm, geom=[bm.verts[i] for i in np.nonzero(hv)[0]], context='VERTS'); bm.to_mesh(hid.data); bm.free()
bpy.context.collection.objects.unlink(new)
print('normals out', [(float((np.array([v.normal[:] for v in hid.data.vertices]) * AV[:-nh] * A(1, 1, 0)).sum(1)[a:b].mean().round(3))) for a, b in ((0, 20000),)])
bpy.ops.object.select_all(action='DESELECT'); hid.select_set(True); bpy.context.view_layer.objects.active = hid; hid.data.color_attributes.active_color = hid.data.color_attributes['AO']; sc.render.bake.target = 'VERTEX_COLORS'
bpy.ops.object.bake(type='AO', target='VERTEX_COLORS'); q = np.empty((len(AV) - nh) * 4); hid.data.color_attributes['AO'].data.foreach_get('color', q); ao = np.ones(len(AV)); ao[:-nh] = q.reshape(-1, 4)[:, 0]; bpy.data.objects.remove(hid); bpy.context.collection.objects.link(new); print('open sky', np.percentile(ao[:-nh], [5, 50, 95]).round(2))
nm.color_attributes.remove(nm.color_attributes['AO'])
ed = np.empty(len(nm.edges) * 2, int); nm.edges.foreach_get('vertices', ed); ed = ed.reshape(-1, 2); curv = np.zeros(len(AV)); cnt = np.zeros(len(AV)); dv = AV[ed[:, 1]] - AV[ed[:, 0]]; ln = np.linalg.norm(dv, axis=1) + 1e-6; cc = ((NN[ed[:, 1]] - NN[ed[:, 0]]) * dv).sum(1) / ln ** 2
for a in (0, 1): np.add.at(curv, ed[:, a], cc); np.add.at(cnt, ed[:, a], 1)
curv /= np.maximum(cnt, 1)
adj = sp.coo_matrix((np.ones(len(ed)), (ed[:, 0], ed[:, 1])), (len(AV),) * 2); adj = (adj + adj.T).tocsr(); dg = np.maximum(np.asarray(adj.sum(1)).ravel(), 1); curv = .5 * curv + .5 * (adj @ curv) / dg; ridge = np.clip(curv / 60, -1, 1)
C = AC[:, :3].copy(); H_ = ~hv; cloth = np.zeros(len(AV)); lea = np.zeros(len(AV))
for f, m in zip(AF, AM):
    if order[m] in ('Field canvas', 'Scarf cloth', 'Blanket wool'): cloth[f] = 1
    elif order[m] == 'Tack leather': lea[f] = 1
DUST = A(.34, .245, .145); up = np.clip(NN[:, 2], 0, 1)
C *= (.42 + .58 * ao ** 1.1)[:, None]; C *= (1 + cloth * (.055 * low(AV, .30, 1) + .025 * low(AV, .05, 2)) + .06 * lea * low(AV, .06, 8))[:, None]
C *= (1 + .30 * np.clip(ridge, 0, 1) * (cloth + 1.3 * lea) + .28 * np.clip(ridge, -1, 0) * (cloth + lea))[:, None]                          # rubbed edges, dirt in the folds
sun = cloth * up * .30 * (.7 + .3 * low(AV, .15, 4)); C = C * (1 - sun[:, None]) + (C * 1.55 + .02) * sun[:, None]
dust = np.clip(ss(AV[:, 2], .62, .22) * (.30 + .20 * low(AV, .10, 5)) + .13 * up * (.6 + .6 * low(AV, .12, 6)) + .05, 0, .6) * (cloth + .55 * lea); C = C * (1 - dust[:, None]) + DUST * dust[:, None]
C[H_] = to_s(np.clip(C[H_], 0, 1)); C[hv] = AC[hv, :3]
ca = nm.color_attributes.new('Color', 'FLOAT_COLOR', 'POINT'); ca.data.foreach_set('color', np.c_[C, AC[:, 3]].ravel())
nm.color_attributes.active_color = ca
nr = nm.vertices; nm.normals_split_custom_set_from_vertices([tuple(q) for q in np.concatenate([NN[:-nh], cards['nrm']])])
# ------------------------------------------------------------- the same shade on what was kept: nostrils, eyes, ears, under the cuffs
w_.light_settings.distance = .035; sc.cycles.samples = 64; keep_ = old.copy(); keep_.data = old.data.copy(); bpy.context.collection.objects.link(keep_)
if keep_.data.shape_keys: keep_.shape_key_clear()
gi = {i for i, m in enumerate(keep_.data.materials) if m.name == 'Groom'}; bm = bmesh.new(); bm.from_mesh(keep_.data); il = bm.verts.layers.int.new('src')
for v in bm.verts: v[il] = v.index
bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in gi], context='FACES'); bm.to_mesh(keep_.data); bm.free(); bpy.context.collection.objects.unlink(old)
k_ao = keep_.data.color_attributes.new('AO', 'FLOAT_COLOR', 'POINT'); keep_.data.color_attributes.active_color = k_ao; bpy.ops.object.select_all(action='DESELECT'); keep_.select_set(True); bpy.context.view_layer.objects.active = keep_
bpy.ops.object.bake(type='AO', target='VERTEX_COLORS'); kn = len(keep_.data.vertices); q = np.empty(kn * 4); keep_.data.color_attributes['AO'].data.foreach_get('color', q); src = np.empty(kn, int); keep_.data.attributes['src'].data.foreach_get('value', src)
ka = np.ones(len(me.vertices)); ka[src] = q.reshape(-1, 4)[:, 0]; mv = np.array([v.co[:] for v in me.vertices]); ka[(mv[:, 0] > .24) & (mv[:, 0] < .35) & (mv[:, 2] > 1.35)] = 1; wv = sorted({i for p in me.polygons if me.materials[p.material_index].name == 'Webbing' for i in p.vertices}); ka[wv] = np.maximum(ka[wv], .85); bpy.data.objects.remove(keep_); bpy.context.collection.objects.link(old); print('kept sky', np.percentile(ka, [5, 25, 50]).round(2))
lv = np.empty(len(me.loops), int); me.loops.foreach_get('vertex_index', lv); lc = np.empty(len(lv) * 4); me.color_attributes['Color'].data.foreach_get('color', lc); lc = lc.reshape(-1, 4); lc[:, :3] *= (.30 + .70 * np.clip(ka[lv] * 1.05, 0, 1) ** .9)[:, None]; me.color_attributes['Color'].data.foreach_set('color', lc.ravel())
# ------------------------------------------------------------- one object
if me.color_attributes['Color'].domain == 'CORNER':
    bpy.ops.object.select_all(action='DESELECT'); new.select_set(True); bpy.context.view_layer.objects.active = new; bpy.ops.geometry.color_attribute_convert(domain='CORNER', data_type=me.color_attributes['Color'].data_type)
bpy.ops.object.select_all(action='DESELECT'); new.select_set(True); old.select_set(True); bpy.context.view_layer.objects.active = old; bpy.ops.object.join()
for l in list(old.data.uv_layers)[1:]: old.data.uv_layers.remove(l)
print('joined', len(old.data.vertices), 'verts', len(old.data.polygons), 'faces', [m.name for m in old.data.materials], [a.name for a in old.data.color_attributes])
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(out), compress=True); print('DONE')

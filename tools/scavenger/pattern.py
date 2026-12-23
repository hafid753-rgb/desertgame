"""Garments opened along their seams like a tailor's pattern: used by uvs.py and by tools/zombie."""
import numpy as np, bpy, bmesh
from lib import clear
A = np.load('work/fit.npy', allow_pickle=True).item()['A']; nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
def tris(F): return np.array([[q[0], q[i], q[i + 1]] for q in F for i in range(1, len(q) - 1)], int) if not isinstance(F, np.ndarray) else F
def vnorm(V, F): n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, k], n) for k in range(3)]; return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


def panels(name, C):
    """Which panel of the garment each triangle belongs to, and a second label whose jumps are cuts inside a panel."""
    x, y, z = C.T; lab = np.zeros(len(C), int); cutl = np.zeros(len(C), int)
    if name in ('coat', 'shirt'):
        yt = np.interp(z, [1.30, 1.45], [.018, .055]); lab = np.where(y < yt, np.where(x > 0, 1, 2) if name == 'coat' else 1, 3)
        for s, sx, k in (('l', 1, 4), ('r', -1, 5)):
            a, e, h = A['upperarm_' + s], A['lowerarm_' + s], A['hand_' + s]; u = nrm(e - a); slv = ((C - a - u * .006) @ u > 0) & (x * sx > .12) & (z > 1.02); lab[slv] = k; t = np.clip((C - a) @ u / np.linalg.norm(e - a), 0, None); v = nrm(h - e); low_ = (C - e) @ v > 0; ax = np.where(low_[:, None], v, u); o = np.where(low_[:, None], e, a); dn = np.array([0, .75, -.65]); dn = nrm(dn - ax * (ax @ dn)[:, None]); sd = np.cross(ax, dn); w = C - o; m = slv & ((w * dn).sum(1) > 0); cutl[m] = np.where((w[m] * sd[m]).sum(1) > 0, 1, 2)
        if name == 'coat': lab = lab + 10 * ((z < 1.045) & (lab < 4))           # and across, under the belt
    elif name == 'pants':
        for s, sx in (('l', 1), ('r', -1)): hp, kn, an = A['thigh_' + s], A['calf_' + s], A['foot_' + s]; cy = np.interp(z, [an[2], kn[2], hp[2]], [an[1], kn[1], hp[1]]); m = x * sx > 0; lab[m] = (1 if sx > 0 else 3) + (y[m] < cy[m])
    elif name == 'scarf': m = y > .045; cutl[m] = np.where(x[m] > .012, 1, 2)
    return lab, cutl


def unwrap(q):
    """Opened with Blender along those lines -> vertex map, triangles, flat coordinates in metres."""
    V, F = q['lv'], q['lf']; clear(); me = bpy.data.meshes.new('g'); me.from_pydata([tuple(v) for v in V], [], [tuple(map(int, f)) for f in F]); o = bpy.data.objects.new('g', me); bpy.context.collection.objects.link(o); bpy.context.view_layer.objects.active = o; o.select_set(True); lab, cutl = panels(q['name'], V[F].mean(1)); bm = bmesh.new(); bm.from_mesh(me); bm.faces.ensure_lookup_table()
    for _ in range(4):                                                       # smooth the lines: a triangle goes with most of its neighbours
        L2 = lab.copy()
        for f in bm.faces:
            nb = [lab[g.index] for e in f.edges for g in e.link_faces if g is not f]
            if len(nb) == 3 and sum(k != lab[f.index] for k in nb) >= 2: L2[f.index] = max(set(nb), key=nb.count)
        lab = L2
    for e in bm.edges:
        fs = e.link_faces
        if len(fs) == 2: a, b = fs[0].index, fs[1].index; e.seam = bool(lab[a] != lab[b] or (cutl[a] and cutl[b] and cutl[a] != cutl[b]))
    bm.to_mesh(me); bm.free(); me.uv_layers.new(name='UVMap'); bpy.ops.object.mode_set(mode='EDIT'); bpy.ops.mesh.select_all(action='SELECT'); bpy.ops.uv.unwrap(method='MINIMUM_STRETCH', margin=.001, iterations=60) if METHOD else bpy.ops.uv.unwrap(method='ANGLE_BASED', margin=.001); bpy.ops.object.mode_set(mode='OBJECT')
    uv = np.empty(len(me.loops) * 2); me.uv_layers[0].data.foreach_get('uv', uv); uv = uv.reshape(-1, 2); key = np.c_[F.ravel(), np.round(uv * 2e5).astype(int)]; _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); return F.ravel()[first], inv.reshape(-1, 3), uv[first]


METHOD = 0; from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
def flat(q, vm, f, uv):
    """Every chart: upright, the size it has in the world, laid out in a row."""
    V3 = q['lv'][vm] * q['share']; e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]]]); nc, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(vm),) * 2), directed=False); fl = lab[f[:, 0]]; a_, b_, c_ = (V3[f[:, k]] for k in range(3)); ua, ub, uc = (uv[f[:, k]] for k in range(3)); d1, d2 = ub - ua, uc - ua; det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; ar3 = np.linalg.norm(np.cross(b_ - a_, c_ - a_), axis=1); h = V3[:, 2]; ha, hb, hc = h[f[:, 0]], h[f[:, 1]], h[f[:, 2]]; dd = np.where(abs(det) < 1e-14, 1, det); gu = ((hb - ha) * d2[:, 1] - (hc - ha) * d1[:, 1]) / dd; gv = (-(hb - ha) * d2[:, 0] + (hc - ha) * d1[:, 0]) / dd; U2 = uv.copy(); x0 = 0.0; st = []
    for k in range(nc):
        m = fl == k; w = ar3[m]; ang = np.arctan2((gu[m] * w).sum(), (gv[m] * w).sum()); vs = lab == k; ce = uv[vs].mean(0); cs, sn = np.cos(ang), np.sin(ang); r = uv[vs] - ce; u_ = np.stack([r[:, 0] * cs - r[:, 1] * sn, r[:, 0] * sn + r[:, 1] * cs], 1); u_ *= np.sqrt(w.sum() / max(abs(det[m]).sum(), 1e-16)); u_ -= u_.min(0); u_[:, 0] += x0; x0 = u_[:, 0].max() + .004; U2[vs] = u_
    return U2, nc

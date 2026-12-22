"""His own parts at human proportions: python3 proportions.py <rig.blend> <out.blend> <neck.npy>
He measured 9.2 heads tall (a 20 cm head on 1.85 m; men are about 7.5) with
7 cm forearms, and read as a slender man. AGLS's joints do not move: the head
is larger and sits lower on its joint, neck, forearms and fingers are thicker.
The face's own bones (leaves on `head`) go with the face."""
import sys
import numpy as np, bpy
rigf, out, neckf = sys.argv[1:4]
HEAD, DROP, NECK = 1.20, .031, 1.18           # -> 7.5 heads
bpy.ops.wm.open_mainfile(filepath=rigf)
rig, o = bpy.data.objects['North_rig'], bpy.data.objects['North_stand_in']; me = o.data
B = {b.name: (np.array(b.head_local), np.array(b.tail_local)) for b in rig.data.bones}
names = [m.name for m in me.materials]
ss = lambda a, x, y: (lambda t: t * t * (3 - 2 * t))(np.clip((np.asarray(a, float) - x) / (y - x), 0, 1))
nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-9)


def head(P):
    c = B['head'][0]; w = ss(P[:, 2], 1.560, 1.640); wide = NECK + (HEAD - NECK) * w; wide = 1 + (wide - 1) * ss(P[:, 2], 1.545, 1.590)
    Q = P.copy(); cy = .030 * (1 - w) + c[1] * w
    Q[:, 0] = P[:, 0] * wide; Q[:, 1] = cy + (P[:, 1] - cy) * wide
    Q[:, 2] = P[:, 2] * (1 - w) + (c[2] + (P[:, 2] - c[2]) * HEAD - DROP) * w; return Q


part = {}
for p in me.polygons:
    for i in p.vertices: part[i] = names[p.material_index]
part = np.array([part.get(i, '') for i in range(len(me.vertices))])
gname = {g.index: g.name for g in o.vertex_groups}; main = [max(((g.weight, gname[g.group]) for g in v.groups), default=(0, ''))[1] for v in me.vertices]


def arms(P0, P, V0):
    """Forearms with what is on them, and the gloves' fingers, thicker round their bones."""
    Q = P.copy()
    for s, sx in (('l', 1), ('r', -1)):
        e, h = B['lowerarm_' + s][0], B['hand_' + s][0]; d = h - e; L = np.linalg.norm(d); d = d / L; t = (V0 - e) @ d / L; r = V0 - e - (t * L)[:, None] * d
        m = np.isin(part, ('Forearms', 'Webbing', 'Hardware', 'Rubber', 'Waxed leather')) & (V0[:, 0] * sx > .36) & (V0[:, 2] < 1.29)
        k = 1.24 - .10 * ss(t, .55, 1.0); Q[m] = P[m] + r[m] * (k - 1)[m, None]
        gl = (part == 'Hide gloves') & (V0[:, 0] * sx > 0); cuff = gl & (t < 1.12); Q[cuff] = P[cuff] + r[cuff] * (.13 * (1 - ss(t, 1.0, 1.12)))[cuff, None]
        for i in np.nonzero(gl)[0]:
            b = main[i]
            if b[:-5] in ('thumb', 'index', 'middle', 'ring', 'pinky') and b in B:
                a, z = B[b]; u = nrm(z - a); q = V0[i] - a; q = q - u * (q @ u); Q[i] = P[i] + q * .17
    return Q


n = len(me.vertices); V0 = np.empty(n * 3); me.vertices.foreach_get('co', V0); V0 = V0.reshape(-1, 3)
face = np.isin(part, ('Skin', 'Iris', 'Groom'))


def move(P):
    Q = P.copy(); Q[face] = head(P[face]); return arms(P, Q, V0)


me.vertices.foreach_set('co', move(V0).ravel())
if me.shape_keys:
    for kb in me.shape_keys.key_blocks:
        c = np.empty(n * 3); kb.data.foreach_get('co', c); kb.data.foreach_set('co', move(c.reshape(-1, 3)).ravel())
me.update()
bpy.context.view_layer.objects.active = rig; bpy.ops.object.mode_set(mode='EDIT')
kids = [b for b in rig.data.edit_bones if b.name != 'head' and any(a.name == 'head' for a in b.parent_recursive)]
rig.data.edit_bones['CTRL_look'].use_connect = False
for b in kids:
    b.use_connect = False
moved = {b.name: head(np.array([b.head[:], b.tail[:]])) for b in kids}
for b in kids:
    roll = b.roll; b.head, b.tail = moved[b.name]; b.roll = roll
bpy.ops.object.mode_set(mode='OBJECT')
V = np.empty(n * 3); me.vertices.foreach_get('co', V); V = V.reshape(-1, 3)
F = [list(p.vertices) for p in me.polygons if names[p.material_index] == 'Skin' and 1.5 < V[list(p.vertices)][:, 2].mean() < 1.67]
ids = sorted({i for f in F for i in f}); m = {i: k for k, i in enumerate(ids)}; np.save(neckf, dict(V=V[ids], F=[[m[i] for i in f] for f in F]), allow_pickle=True)
sk = V[part == 'Skin']; chin = V0[(part == 'Skin') & (abs(V0[:, 0]) < .012) & (V0[:, 1] < -.055)][:, 2].min(); chin = head(np.array([[0, -.08, chin]]))[0, 2]
print('head', round(sk[:, 2].max() - chin, 3), 'height', round(sk[:, 2].max(), 3), 'heads', round(sk[:, 2].max() / (sk[:, 2].max() - chin), 2), 'face bones moved', len(kids))
bpy.ops.wm.save_as_mainfile(filepath=out, compress=True)

"""North's skeleton, built in Blender on AGLS's own (bpy 5.x):

    python3 tools/north/build_rig.py <AGLS Content dir> <North.glb> <out.blend>

- AGLS: the 70 bones of ALS_Mannequin_Skeleton, same names, parents and joint
  places, so its clips play with no retarget. Read from the local checkout; no
  AGLS data in this file. Do not commit the .blend (AGLS data, his likeness).
- Everything added is a leaf or a chain hung on them: no AGLS bone ever gets a
  new parent, so no clip can break.
- North's mesh is moved from its old bind pose onto it, as a stand-in to test
  the skeleton with; his weights are carried over and spread to the new bones.
Blender axes: Z up, he faces -Y, his left is +X. Bones: Y along the bone, +X
rotation bends the joint the way it bends."""
import os, sys, math, json
import numpy as np
import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '../agls'))
sys.path.insert(0, HERE)
from upkg import read_skeleton

AGLS, GLB, OUT = sys.argv[1:4]
SK = os.path.join(AGLS, 'AdvancedLocomotionV4/CharacterAssets/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset')
V = lambda *a: np.array(a, float)
nrm = lambda v: v / max(np.linalg.norm(v), 1e-9)
SIDES = (('l', 1.0), ('r', -1.0))


def quat(q):
    x, y, z, w = np.array(q) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


# --- AGLS's skeleton: UE cm, +Y forward, left-handed -> Blender m, -Y forward
F = np.diag([1.0, -1.0, 1.0, 1.0])
ue, glob_ue = read_skeleton(SK), []
for b in ue:
    m = np.eye(4)
    m[:3, :3], m[:3, 3] = quat(b['rot']), np.array(b['pos']) * 0.01
    glob_ue.append(m if b['parent'] < 0 else glob_ue[b['parent']] @ m)
G = {b['name']: F @ m @ F for b, m in zip(ue, glob_ue)}
par = {b['name']: (ue[b['parent']]['name'] if b['parent'] >= 0 else None) for b in ue}
P = {n: m[:3, 3].copy() for n, m in G.items()}

# --- where every bone points and which way it bends (Z = the way +X bends it)
bones = {}            # name -> dict(head, tail, z, parent, coll)


def add(name, head, tail, z, parent, coll):
    bones[name] = dict(head=np.array(head, float), tail=np.array(tail, float), z=nrm(np.array(z, float)), parent=parent, coll=coll)
    P[name] = np.array(head, float)


FWD, UP, BACK = V(0, -1, 0), V(0, 0, 1), V(0, 1, 0)


def ortho(v, axis):
    a = nrm(axis)
    return v - a * np.dot(v, a)


def agls(name, tail, z, coll='AGLS body'):
    add(name, G[name][:3, 3], tail, z, par[name], coll)


agls('root', P['root'] + BACK * 0.25, UP, 'AGLS root and IK')
for a, b in (('pelvis', 'spine_01'), ('spine_01', 'spine_02'), ('spine_02', 'spine_03'), ('spine_03', 'neck_01'), ('neck_01', 'head')):
    agls(a, P[b], FWD)
agls('head', P['head'] + UP * 0.19, FWD)
for s, sx in SIDES:
    c, a, e, h = (P['%s_%s' % (n, s)] for n in ('clavicle', 'upperarm', 'lowerarm', 'hand'))
    bend = ortho(h - e, e - a)
    agls('clavicle_' + s, a, FWD)
    agls('upperarm_' + s, e, bend)
    agls('lowerarm_' + s, h, ortho(bend, h - e))
    knuckle = P['middle_01_' + s]
    palm = nrm(np.cross(P['index_01_' + s] - h, P['pinky_01_' + s] - h)) * sx
    if np.dot(palm, V(-sx, 0, -0.3)) < 0:
        palm = -palm
    agls('hand_' + s, h + nrm(knuckle - h) * 0.09, palm)
    for f in ('thumb', 'index', 'middle', 'ring', 'pinky'):
        j = [P['%s_0%d_%s' % (f, i, s)] for i in (1, 2, 3)]
        curl = ortho(j[2] - j[1], j[1] - j[0])
        curl = curl if np.linalg.norm(curl) > 2e-3 else palm
        tip = j[2] + nrm(j[2] - j[1]) * 0.024
        for i in range(3):
            agls('%s_0%d_%s' % (f, i + 1, s), (j + [tip])[i + 1], curl, 'AGLS fingers')
    t, k, an, bl = (P['%s_%s' % (n, s)] for n in ('thigh', 'calf', 'foot', 'ball'))
    back = ortho(an - k, k - t)
    agls('thigh_' + s, k, -back)
    agls('calf_' + s, an, ortho(back, an - k))
    agls('foot_' + s, bl, UP)
    agls('ball_' + s, bl + FWD * 0.075, UP)
    for tw, end, z in (('upperarm_twist_01_', e, bend), ('lowerarm_twist_01_', h, bend), ('thigh_twist_01_', k, -back), ('calf_twist_01_', an, back)):
        p0 = P[tw + s]
        agls(tw + s, p0 + nrm(end - p0) * 0.07, z, 'AGLS twist')
for n in G:
    if n not in bones:                      # ik_*, attach, BackpackAttach
        agls(n, P[n] + (BACK * 0.12 if n != 'BackpackAttach' else BACK * 0.10), UP, 'AGLS root and IK')

# --- added: twist and half-way joints (they hold the volume of a bent limb)
half = []             # bone, copies, share, twist only, inverted
for s, sx in SIDES:
    a, e, h, t, k, an = (P['%s_%s' % (n, s)] for n in ('upperarm', 'lowerarm', 'hand', 'thigh', 'calf', 'foot'))
    zb = lambda n: bones['%s_%s' % (n, s)]['z']
    along = lambda p, q, f: p + (q - p) * f
    add('upperarm_twist_02_' + s, along(a, e, 0.5), along(a, e, 0.75), zb('upperarm'), 'upperarm_' + s, 'Added twist')
    add('lowerarm_twist_02_' + s, along(e, h, 0.78), along(e, h, 0.98), zb('lowerarm'), 'lowerarm_' + s, 'Added twist')
    add('thigh_twist_02_' + s, along(t, k, 0.06), along(t, k, 0.3), zb('thigh'), 'thigh_' + s, 'Added twist')
    add('calf_twist_02_' + s, along(k, an, 0.78), along(k, an, 0.98), zb('calf'), 'calf_' + s, 'Added twist')
    half += [('upperarm_twist_01_' + s, 'upperarm_' + s, 0.9, True, True), ('upperarm_twist_02_' + s, 'upperarm_' + s, 0.45, True, True),
             ('lowerarm_twist_01_' + s, 'hand_' + s, 0.5, True, False), ('lowerarm_twist_02_' + s, 'hand_' + s, 0.85, True, False),
             ('thigh_twist_02_' + s, 'thigh_' + s, 0.9, True, True), ('thigh_twist_01_' + s, 'thigh_' + s, 0.45, True, True),
             ('calf_twist_01_' + s, 'foot_' + s, 0.35, True, False), ('calf_twist_02_' + s, 'foot_' + s, 0.7, True, False)]
    for n, over, child in (('shoulder', 'clavicle', 'upperarm'), ('elbow', 'upperarm', 'lowerarm'), ('wrist', 'lowerarm', 'hand'),
                           ('hip', 'pelvis', 'thigh'), ('knee', 'thigh', 'calf'), ('ankle', 'calf', 'foot')):
        c = bones['%s_%s' % (child, s)]
        add('%s_half_%s' % (n, s), c['head'], c['head'] + nrm(c['tail'] - c['head']) * 0.06, c['z'],
            over if over == 'pelvis' else over + '_' + s, 'Added joints')
        half.append(('%s_half_%s' % (n, s), '%s_%s' % (child, s), 0.5, False, False))
    # muscles and flesh that slide: driven later, posable now
    add('scapula_' + s, V(sx * 0.085, 0.115, 1.42), V(sx * 0.075, 0.12, 1.33), BACK, 'clavicle_' + s, 'Added muscles')
    add('pec_' + s, V(sx * 0.09, -0.055, 1.385), V(sx * 0.09, -0.105, 1.375), UP, 'spine_03', 'Added muscles')
    add('lat_' + s, V(sx * 0.135, 0.06, 1.33), V(sx * 0.16, 0.07, 1.26), BACK, 'spine_03', 'Added muscles')
    add('glute_' + s, V(sx * 0.085, 0.075, 0.955), V(sx * 0.085, 0.135, 0.94), UP, 'pelvis', 'Added muscles')
    m = P['middle_01_' + s] - h
    for f in ('index', 'middle', 'ring', 'pinky'):     # the palm cups
        q = P['%s_01_%s' % (f, s)]
        add('%s_metacarpal_%s' % (f, s), h + (q - h) * 0.22, h + (q - h) * 0.95, bones['hand_' + s]['z'], 'hand_' + s, 'Added hands')
add('breath_chest', V(0, -0.075, 1.36), V(0, -0.125, 1.36), UP, 'spine_03', 'Added muscles')
add('breath_belly', V(0, -0.07, 1.13), V(0, -0.12, 1.13), UP, 'spine_01', 'Added muscles')

# --- North's mesh onto it -----------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=GLB)
old = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
mesh = max((o for o in bpy.data.objects if o.type == 'MESH'), key=lambda o: len(o.data.vertices))
oh = {b.name.split(':')[-1]: np.array(old.matrix_world @ b.head_local) for b in old.data.bones}
MAP = {'Hips': 'pelvis', 'Spine': 'spine_01', 'Spine1': 'spine_02', 'Spine2': 'spine_03', 'Neck': 'neck_01', 'Head': 'head'}
for S, s in (('Left', 'l'), ('Right', 'r')):
    MAP.update({S + 'Shoulder': 'clavicle_' + s, S + 'Arm': 'upperarm_' + s, S + 'ForeArm': 'lowerarm_' + s, S + 'Hand': 'hand_' + s,
                S + 'UpLeg': 'thigh_' + s, S + 'Leg': 'calf_' + s, S + 'Foot': 'foot_' + s, S + 'ToeBase': 'ball_' + s})
    for f in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
        for i in (1, 2, 3):
            MAP['%sHand%s%d' % (S, f, i)] = '%s_0%d_%s' % (f.lower(), i, s)
NEXT = {'Hips': 'Spine', 'Spine': 'Spine1', 'Spine1': 'Spine2', 'Spine2': 'Neck', 'Neck': 'Head'}
for S in ('Left', 'Right'):
    NEXT.update({S + 'Shoulder': S + 'Arm', S + 'Arm': S + 'ForeArm', S + 'ForeArm': S + 'Hand', S + 'Hand': S + 'HandMiddle1',
                 S + 'UpLeg': S + 'Leg', S + 'Leg': S + 'Foot', S + 'Foot': S + 'ToeBase'})
    for f in ('Thumb', 'Index', 'Middle', 'Ring', 'Pinky'):
        for i in (1, 2):
            NEXT['%sHand%s%d' % (S, f, i)] = '%sHand%s%d' % (S, f, i + 1)


def frame(o, y, zh):
    y = nrm(y)
    z = nrm(ortho(zh, y))
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = np.cross(y, z), y, z, o
    return m


move, chain = {}, {}
for on, nn in MAP.items():
    a = oh[on]
    if on in NEXT:
        da, db = oh[NEXT[on]] - a, P[MAP[NEXT[on]]] - P[nn]
    elif on == 'Head':
        da = db = UP
    elif 'Toe' in on:
        da = db = FWD
    else:                                   # a finger's last bone follows the one before
        prev = on[:-1] + '2'
        da, db = a - oh[prev], P[nn] - P[MAP[prev]]
    k = np.linalg.norm(db) / np.linalg.norm(da) if on in NEXT else 1.0
    if 'Toe' in on or on.endswith('3'):
        k = 1.0
    hint = FWD if not any(t in on for t in ('Foot', 'Toe')) else UP
    if 'Hand' in on:
        side = on[:4] if on.startswith('Left') else on[:5]
        s = side[0].lower()
        ho = np.cross(oh[side + 'HandIndex1'] - oh[side + 'Hand'], oh[side + 'HandPinky1'] - oh[side + 'Hand'])
        hn = np.cross(P['index_01_' + s] - P['hand_' + s], P['pinky_01_' + s] - P['hand_' + s])
    else:
        ho = hn = hint
    sc = np.diag([1.0, k, 1.0, 1.0])
    move[on] = frame(P[nn], db, hn) @ sc @ np.linalg.inv(frame(a, da, ho))

n = len(mesh.data.vertices)
co = np.empty(n * 3)
mesh.data.vertices.foreach_get('co', co)
mw = np.array(mesh.matrix_world)
co = (np.c_[co.reshape(-1, 3), np.ones(n)] @ mw.T)
names = [g.name.split(':')[-1] for g in mesh.vertex_groups]
W = np.zeros((n, len(names)))
for v in mesh.data.vertices:
    for g in v.groups:
        W[v.index, g.group] = g.weight
W /= np.maximum(W.sum(1, keepdims=True), 1e-9)


def carry(pts):
    out = np.zeros((n, 3))
    for i, nm in enumerate(names):
        if W[:, i].any():
            out += W[:, i:i + 1] * (pts @ move[nm].T)[:, :3]
    return out


new = carry(co)
keys = mesh.data.shape_keys
if keys:
    for kb in keys.key_blocks:
        c = np.empty(n * 3)
        kb.data.foreach_get('co', c)
        kb.data.foreach_set('co', carry(np.c_[c.reshape(-1, 3), np.ones(n)] @ mw.T).ravel())
mesh.data.vertices.foreach_set('co', new.ravel())
mesh.parent = None
mesh.matrix_world = Matrix.Identity(4)
mesh.modifiers.clear()
bpy.data.objects.remove(old)
for o in [o for o in bpy.data.objects if o is not mesh]:
    bpy.data.objects.remove(o)
for a in list(bpy.data.actions):
    bpy.data.actions.remove(a)
mesh.name = 'North_stand_in'

# --- face, from his own head ---------------------------------------------------
mats = [m.name for m in mesh.data.materials]
idx = {m: sorted({v for p in mesh.data.polygons if p.material_index == i for v in p.vertices}) for i, m in enumerate(mats)}
iris = new[idx['Iris']]
eye = {s: (iris[iris[:, 0] * sx > 0].max(0) + iris[iris[:, 0] * sx > 0].min(0)) / 2 for s, sx in SIDES}
ez, ey = (eye['l'][2] + eye['r'][2]) / 2, min(eye['l'][1], eye['r'][1])
skin = [tuple(p.vertices) for p in mesh.data.polygons if mats[p.material_index] == 'Skin']
bvh = BVHTree.FromPolygons([Vector(v) for v in new], skin)


def face(x, dz):
    hit = bvh.ray_cast(Vector((x, -0.6, ez + dz)), Vector((0, 1, 0)))
    return np.array(hit[0]) if hit[0] else V(x, ey - 0.02, ez + dz)


def fbone(name, x, dz, parent='head', inside=0.012):
    p = face(x, dz)
    add(name, p + BACK * inside, p + FWD * 0.012, UP, parent, 'Added face')


jaw_y = P['head'][1] - 0.012
add('jaw', V(0, jaw_y, ez - 0.045), face(0, -0.092) + UP * -0.004, UP, 'head', 'Added face')
for i in range(3):                       # tongue
    base = V(0, ey + 0.045 - i * 0.017, ez - 0.066)
    add('tongue_0%d' % (i + 1), base, base + FWD * 0.017, UP, 'jaw' if i == 0 else 'tongue_0%d' % i, 'Added face')
for s, sx in SIDES:
    e = eye[s]
    add('eye_' + s, e, e + FWD * 0.03, UP, 'head', 'Added face')
    for l, dz in (('upper', 0.011), ('lower', -0.011)):
        add('lid_%s_%s' % (l, s), e, e + FWD * 0.016 + UP * dz, UP, 'head', 'Added face')
    for nm, x, dz in (('brow_in', 0.013, 0.021), ('brow_mid', 0.031, 0.026), ('brow_out', 0.048, 0.020), ('cheek', 0.040, -0.030),
                      ('squint', 0.036, -0.014), ('nostril', 0.014, -0.040), ('lip_corner', 0.025, -0.066), ('lip_upper', 0.011, -0.061)):
        fbone('%s_%s' % (nm, s), sx * x, dz)
    fbone('lip_lower_' + s, sx * 0.011, -0.072, 'jaw')
fbone('lip_upper', 0, -0.061)
fbone('lip_lower', 0, -0.072, 'jaw')
fbone('nose', 0, -0.034)

# --- kit: what swings or gets used ----------------------------------------------
sp3, sp1 = P['spine_03'], P['spine_01']
add('scarf_root', P['neck_01'] + V(0, 0.01, -0.02), P['neck_01'] + V(0, -0.05, -0.02), UP, 'spine_03', 'Added kit')
for nm, x, y0, step in (('scarf_front', 0.0, -0.115, V(0, -0.006, -0.06)), ('scarf_back', 0.05, 0.13, V(0.004, 0.02, -0.085))):
    p, pr = V(x, y0, P['neck_01'][2] - 0.03), 'scarf_root'
    for i in range(3 if 'front' in nm else 5):
        q = p + step
        add('%s_0%d' % (nm, i + 1), p, q, FWD if 'front' in nm else BACK, pr, 'Added kit')
        p, pr = q, '%s_0%d' % (nm, i + 1)
back = V(0, 0.15, 1.40)
add('pack', back, back + V(0, 0.0, -0.33), BACK, 'BackpackAttach', 'Added kit')
add('pack_top', back + V(0, 0.07, 0.05), back + V(0, 0.16, 0.03), UP, 'pack', 'Added kit')
add('bedroll', back + V(0, 0.09, -0.36), back + V(0, 0.17, -0.36), UP, 'pack', 'Added kit')
for s, sx in SIDES:
    add('bedroll_end_' + s, back + V(sx * 0.10, 0.09, -0.36), back + V(sx * 0.21, 0.09, -0.36), UP, 'bedroll', 'Added kit')
    st = V(sx * 0.105, -0.075, 1.50)
    add('pack_strap_01_' + s, st, st + V(sx * 0.005, -0.03, -0.11), FWD, 'clavicle_' + s, 'Added kit')
    add('pack_strap_02_' + s, st + V(sx * 0.005, -0.03, -0.11), st + V(sx * 0.03, 0.03, -0.24), FWD, 'spine_03', 'Added kit')
    add('hem_front_' + s, V(sx * 0.09, -0.115, 0.99), V(sx * 0.095, -0.125, 0.87), FWD, 'pelvis', 'Added kit')
    add('hem_back_' + s, V(sx * 0.09, 0.115, 0.99), V(sx * 0.095, 0.125, 0.87), BACK, 'pelvis', 'Added kit')
    add('hip_pouch_' + s, V(sx * 0.185, 0.0, 0.99), V(sx * 0.20, 0.0, 0.86), V(sx, 0, 0), 'pelvis', 'Added kit')
    add('cuff_' + s, P['lowerarm_' + s] + (P['hand_' + s] - P['lowerarm_' + s]) * 0.15,
        P['lowerarm_' + s] + (P['hand_' + s] - P['lowerarm_' + s]) * 0.35, bones['lowerarm_' + s]['z'], 'lowerarm_' + s, 'Added kit')
add('rifle_back', V(0, 0.33, 1.42), V(0, 0.33, 1.20), BACK, 'pack', 'Added kit')

# --- controls (never exported) ----------------------------------------------------
for s, sx in SIDES:
    k, e = P['calf_' + s], P['lowerarm_' + s]
    kz, eb = bones['thigh_' + s]['z'], bones['upperarm_' + s]['z']
    add('CTRL_knee_' + s, k + kz * 0.45, k + kz * 0.55, UP, 'ik_foot_root', 'Controls')
    add('CTRL_elbow_' + s, e - eb * 0.40, e - eb * 0.50, UP, 'ik_hand_root', 'Controls')
    pk = bones['hand_' + s]
    for f in ('thumb', 'index', 'middle', 'ring', 'pinky'):
        b = bones['%s_01_%s' % (f, s)]
        add('CTRL_%s_%s' % (f, s), b['head'], b['head'] + (b['tail'] - b['head']) * 1.6, b['z'], 'hand_' + s, 'Controls')
add('CTRL_look', V(0, ey - 0.6, ez), V(0, ey - 0.66, ez), UP, 'head', 'Controls')

# --- into Blender --------------------------------------------------------------------
arm = bpy.data.armatures.new('North_rig')
rig = bpy.data.objects.new('North_rig', arm)
bpy.context.scene.collection.objects.link(rig)
bpy.context.view_layer.objects.active = rig
bpy.ops.object.mode_set(mode='EDIT')
for nm, b in bones.items():
    e = arm.edit_bones.new(nm)
    e.head, e.tail = Vector(b['head']), Vector(b['tail'])
    e.align_roll(Vector(b['z']))
for nm, b in bones.items():
    if b['parent']:
        arm.edit_bones[nm].parent = arm.edit_bones[b['parent']]
bpy.ops.object.mode_set(mode='OBJECT')
PALETTE = {'AGLS body': (.95, .62, .20), 'AGLS fingers': (.95, .78, .35), 'AGLS twist': (.80, .45, .15), 'AGLS root and IK': (.90, .25, .20),
           'Added twist': (.30, .75, .85), 'Added joints': (.20, .55, .95), 'Added muscles': (.75, .40, .85), 'Added hands': (.45, .85, .65),
           'Added face': (.95, .55, .70), 'Added kit': (.45, .80, .35), 'Controls': (1, 1, .3)}
colls = {c: arm.collections.new(c) for c in PALETTE}
for nm, b in bones.items():
    d = arm.bones[nm]
    colls[b['coll']].assign(d)
    d['agls'] = b['coll'].startswith('AGLS')
    d.use_deform = not (b['coll'] in ('AGLS root and IK', 'Controls') or nm == 'rifle_back')
    d.color.palette = 'CUSTOM'
    c = PALETTE[b['coll']]
    d.color.custom.normal, d.color.custom.select, d.color.custom.active = c, [min(1, x + .25) for x in c], (1, 1, 1)
arm.display_type = 'OCTAHEDRAL'
rig.show_in_front = True

# --- constraints: half-way joints, twists, IK on AGLS's own IK bones --------------------
pb = rig.pose.bones
for nm, src, share, twist, inv in half:
    c = pb[nm].constraints.new('COPY_ROTATION')
    c.name, c.target, c.subtarget = 'half', rig, src
    c.owner_space = c.target_space = 'LOCAL'
    c.influence, c.euler_order = share, 'YXZ'
    if twist:
        c.use_x = c.use_z = False
        c.invert_y = inv
for p, d in (('ik_legs', 'Legs: 0 = the clip or FK, 1 = follow ik_foot'), ('ik_arms', 'Arms: 0 = the clip or FK, 1 = follow ik_hand'), ('look', 'Eyes follow CTRL_look')):
    rig[p] = 0.0
    rig.id_properties_ui(p).update(min=0.0, max=1.0, description=d)


def driven(con, prop):
    d = con.driver_add('influence').driver
    d.type = 'AVERAGE'
    v = d.variables.new()
    v.targets[0].id, v.targets[0].data_path = rig, '["%s"]' % prop


for s, _ in SIDES:
    for low, up_, tgt, pole, prop in (('calf_', 'thigh_', 'ik_foot_', 'CTRL_knee_', 'ik_legs'), ('lowerarm_', 'upperarm_', 'ik_hand_', 'CTRL_elbow_', 'ik_arms')):
        c = pb[low + s].constraints.new('IK')
        c.target = c.pole_target = rig
        c.subtarget, c.pole_subtarget, c.chain_count = tgt + s, pole + s, 2
        driven(c, prop)
        end = {'calf_': 'foot_', 'lowerarm_': 'hand_'}[low] + s
        # the ik bone's turn, kept at the rest pose's offset
        k = pb[end].constraints.new('CHILD_OF')
        k.target, k.subtarget = rig, tgt + s
        k.use_location_x = k.use_location_y = k.use_location_z = False
        k.use_scale_x = k.use_scale_y = k.use_scale_z = False
        k.inverse_matrix = arm.bones[tgt + s].matrix_local.inverted()
        driven(k, prop)
    for f in ('thumb', 'index', 'middle', 'ring', 'pinky'):
        for i in (1, 2, 3):
            c = pb['%s_0%d_%s' % (f, i, s)].constraints.new('COPY_ROTATION')
            c.target, c.subtarget, c.mix_mode = rig, 'CTRL_%s_%s' % (f, s), 'AFTER'
            c.owner_space = c.target_space = 'LOCAL'
            c.use_y = c.use_z = i == 1
    c = pb['eye_' + s].constraints.new('DAMPED_TRACK')
    c.target, c.subtarget, c.track_axis = rig, 'CTRL_look', 'TRACK_Y'
    driven(c, 'look')
for p in pb:
    p.rotation_mode = 'QUATERNION'
# the pole angle at which IK leaves the rest pose alone, found by trying
rig['ik_legs'] = rig['ik_arms'] = 1.0
for s, _ in SIDES:
    for low, up_ in (('calf_', 'thigh_'), ('lowerarm_', 'upperarm_')):
        c = next(x for x in pb[low + s].constraints if x.type == 'IK')

        def miss(ang):
            c.pole_angle = ang
            rig.update_tag()
            bpy.context.view_layer.update()
            return pb[up_ + s].matrix.to_quaternion().rotation_difference(arm.bones[up_ + s].matrix_local.to_quaternion()).angle
        best, step = min(np.linspace(-math.pi, math.pi, 25)[:-1], key=miss), math.pi / 12
        while step > 1e-5:
            best = min((best - step, best, best + step), key=miss)
            step /= 2
        miss(best)
rig['ik_legs'] = rig['ik_arms'] = 0.0
rig.update_tag()

# --- handles you can grab ------------------------------------------------------------------
shapes = bpy.data.collections.new('handle shapes')
bpy.context.scene.collection.children.link(shapes)


def shape(name, verts, edges):
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts, edges, [])
    ob = bpy.data.objects.new(name, me)
    shapes.objects.link(ob)
    return ob


ring = [(math.cos(i * math.pi / 16), 0, math.sin(i * math.pi / 16)) for i in range(32)]
circle = shape('h_ring', ring, [(i, (i + 1) % 32) for i in range(32)])
box = shape('h_box', [(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)],
            [(0, 1), (2, 3), (4, 5), (6, 7), (0, 2), (1, 3), (4, 6), (5, 7), (0, 4), (1, 5), (2, 6), (3, 7)])
star = shape('h_star', [(1, 0, 0), (-1, 0, 0), (0, 1, 0), (0, -1, 0), (0, 0, 1), (0, 0, -1)], [(0, 1), (2, 3), (4, 5)])
handle = {'root': (circle, .45), 'pelvis': (circle, .24), 'spine_01': (circle, .20), 'spine_02': (circle, .20), 'spine_03': (circle, .21), 'neck_01': (circle, .10),
          'head': (circle, .14), 'ik_hand_gun': (star, .10), 'CTRL_look': (circle, .04), 'jaw': (circle, .05)}
for s, _ in SIDES:
    handle.update({'ik_foot_' + s: (box, .075), 'ik_hand_' + s: (box, .055), 'CTRL_knee_' + s: (star, .04), 'CTRL_elbow_' + s: (star, .04), 'clavicle_' + s: (circle, .07),
                   'upperarm_' + s: (circle, .08), 'lowerarm_' + s: (circle, .06), 'thigh_' + s: (circle, .12), 'calf_' + s: (circle, .09)})
for nm, (ob, size) in handle.items():
    pb[nm].custom_shape, pb[nm].use_custom_shape_bone_size = ob, False
    pb[nm].custom_shape_scale_xyz = (size,) * 3
    arm.bones[nm].show_wire = True
shapes.hide_viewport = shapes.hide_render = True

# --- weights: his own, spread to the bones that were added -------------------------------
col, w = {}, {}
for i, nm in enumerate(names):
    w[MAP[nm]] = W[:, i].copy()
zero = lambda: np.zeros(n)


def spread(bone, stops):
    """along `bone`: stops = [(where 0..1, bone)], linear between"""
    b = bones[bone]
    ax = b['tail'] - b['head']
    t = (new - b['head']) @ ax / (ax @ ax)
    src, w[bone] = w[bone], zero()
    ts = [s[0] for s in stops]
    for j, (_, nm) in enumerate(stops):
        hat = np.interp(t, ts, [1.0 if q == j else 0.0 for q in range(len(ts))])
        w[nm] = w.get(nm, zero()) + src * hat


for s, _ in SIDES:
    spread('upperarm_' + s, [(0.12, 'upperarm_twist_01_' + s), (0.5, 'upperarm_twist_02_' + s), (0.88, 'upperarm_' + s)])
    spread('lowerarm_' + s, [(0.15, 'lowerarm_' + s), (0.52, 'lowerarm_twist_01_' + s), (0.88, 'lowerarm_twist_02_' + s)])
    spread('thigh_' + s, [(0.12, 'thigh_twist_02_' + s), (0.5, 'thigh_twist_01_' + s), (0.88, 'thigh_' + s)])
    spread('calf_' + s, [(0.15, 'calf_' + s), (0.5, 'calf_twist_01_' + s), (0.88, 'calf_twist_02_' + s)])
fam = lambda *k: [x for x in w if any(x.startswith(y) for y in k)]
for s, _ in SIDES:                       # where two limbs share a vertex, the half-way joint takes it
    for j, A, B in (('shoulder', ['clavicle_' + s, 'spine_03'], ['upperarm_twist_01_' + s, 'upperarm_twist_02_' + s]),
                    ('elbow', ['upperarm_' + s, 'upperarm_twist_02_' + s], ['lowerarm_' + s, 'lowerarm_twist_01_' + s]),
                    ('wrist', ['lowerarm_twist_02_' + s, 'lowerarm_twist_01_' + s], ['hand_' + s]),
                    ('hip', ['pelvis', 'spine_01'], ['thigh_twist_02_' + s, 'thigh_twist_01_' + s]),
                    ('knee', ['thigh_' + s, 'thigh_twist_01_' + s], ['calf_' + s, 'calf_twist_01_' + s]),
                    ('ankle', ['calf_twist_02_' + s, 'calf_twist_01_' + s], ['foot_' + s])):
        a, b = sum(w[x] for x in A), sum(w[x] for x in B)
        m = np.minimum(a, b) * 0.8
        for grp, tot in ((A, a), (B, b)):
            for x in grp:
                w[x] = w[x] * (1 - m / np.maximum(tot, 1e-9))
        w['%s_half_%s' % (j, s)] = 2 * m
mesh.vertex_groups.clear()
tot = np.maximum(sum(w.values()), 1e-9)
allw = np.stack([w[x] / tot for x in w], 1)
keep = np.argsort(-allw, 1)[:, :8]       # Godot reads 8 influences a vertex
mask = np.zeros_like(allw, bool)
np.put_along_axis(mask, keep, True, 1)
allw = np.where(mask, allw, 0)
allw /= np.maximum(allw.sum(1, keepdims=True), 1e-9)
for j, nm in enumerate(w):
    g = mesh.vertex_groups.new(name=nm)
    for i in np.nonzero(allw[:, j] > 1e-3)[0]:
        g.add([int(i)], float(allw[i, j]), 'REPLACE')
mod = mesh.modifiers.new('rig', 'ARMATURE')
mod.object = rig
mesh.parent = rig

# UE's rest frames, for the clip player (agls_clip.py)
rest = {nm: (np.linalg.inv(G[nm]) @ np.array(arm.bones[nm].matrix_local)).ravel().tolist() for nm in G}
rig['ue_offsets'] = json.dumps(rest)
# clips to press play on (kept in the file; pick them in the Action editor)
import agls_clip
files = {f[:-7]: os.path.join(d, f) for d, _, fs in os.walk(AGLS) for f in fs if f.endswith('.uasset')}
for nm, clip in (('Walk', 'ALS_N_Walk_F'), ('Crouch walk', 'ALS_CLF_Walk_F'), ('Prone crawl', 'MM_Crawling_MoveLoop_FL_01'), ('Roll', 'ALS_N_LandRoll_F'),
                 ('Climb over 2 m', 'MM_Neutral_Traversal_Climb_Mid_2_0_run_F_Rfoot'), ('Hang', 'CMC_Climb_Hanging_Idle_Loop'), ('Rifle aim sweep', 'ALS_Props_Rifle_Aim_Sweep')):
    if clip in files:
        agls_clip.put(rig, files[clip], SK, nm)[0].use_fake_user = True
bpy.ops.object.select_all(action='DESELECT')
rig.animation_data.action = None
for p in pb:
    p.location, p.rotation_quaternion = (0, 0, 0), (1, 0, 0, 0)
bpy.context.scene.render.fps = 30
bpy.context.scene.frame_end = 120
rig.select_set(True)
bpy.context.view_layer.objects.active = rig
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(OUT), compress=True)
cnt = {c: len(colls[c].bones) for c in colls}
print('BONES', len(arm.bones), cnt, 'deform', sum(b.use_deform for b in arm.bones), 'height', round(float(new[:, 2].max()), 3))
off = max(np.linalg.norm(np.array(arm.bones[x].head_local) - G[x][:3, 3]) for x in G)
print('AGLS joints off by at most %.4f mm' % (off * 1000), '| parents kept', all((arm.bones[x].parent.name if arm.bones[x].parent else None) == par[x] for x in G))

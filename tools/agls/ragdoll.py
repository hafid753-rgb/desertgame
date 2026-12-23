"""AGLS's zombie ragdoll: the bodies, joints and limits of its physics asset.

    python3 tools/agls/ragdoll.py /path/to/AGLS

Reads PS_Mannequin_Separated (the physics asset of the zombie's mesh) and the
skeleton's reference pose, and writes game/art/third_party/agls/mm_zombie/
ragdoll.json (gitignored) for game/shooter/zombie_ragdoll.gd:

  bodies  bone, mass (kg), damp (1/s), shapes: capsules (c, axis, r, h) and
          boxes (c, axes, size), in the reference pose, from the bone's origin
  joints  child, parent, a / b: the joint's three axes on the parent's and on
          the child's side, in the reference pose; limits in degrees about
          x (twist), y (swing 2), z (swing 1); -1 = free, 0 = locked
          (the profile "RagdollConstraints", which RagdollStart switches to)
  free    the pairs of bodies that may touch each other

Vectors are in Godot body space (metres, facing -Z), as mm_runtime.py's.
"""
import json, math, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.path.insert(0, os.path.join(HERE, 'study'))
import chooser as C                                                   # noqa: E402
from upkg import Package, Reader, read_skeleton, read_tags            # noqa: E402
from mm_runtime import qmat                                           # noqa: E402

ROOT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/agls'
CA = ROOT + '/Content/AdvancedLocomotionV4/CharacterAssets'
ASSET = CA + '/Zombie_Character/PS_Mannequin_Separated.uasset'
OUT = os.path.join(HERE, '../../game/art/third_party/agls/mm_zombie/ragdoll.json')
NAME = {'pelvis': 'Hips', 'spine_01': 'Spine', 'spine_02': 'Chest', 'spine_03': 'UpperChest', 'neck_01': 'Neck', 'head': 'Head'}
for s, S in (('l', 'Left'), ('r', 'Right')):
    for a, b in (('clavicle', 'Shoulder'), ('upperarm', 'UpperArm'), ('lowerarm', 'LowerArm'), ('hand', 'Hand'),
                 ('thigh', 'UpperLeg'), ('calf', 'LowerLeg'), ('foot', 'Foot')):
        NAME['%s_%s' % (a, s)] = S + b


def body(v):
    return [round(float(x), 6) for x in (-v[0], v[2], -v[1])]


def rotator(r):
    """FRotationMatrix (pitch, yaw, roll in degrees): columns = its X, Y, Z axes."""
    p, y, o = (math.radians(a) for a in r)
    sp, cp, sy, cy, sr, cr = math.sin(p), math.cos(p), math.sin(y), math.cos(y), math.sin(o), math.cos(o)
    return np.array([[cp * cy, cp * sy, sp],
                     [sr * sp * cy - cr * sy, sr * sp * sy + cr * cy, -sr * cp],
                     [-(cr * sp * cy + sr * sy), cy * sr - cr * sp * sy, cr * cp]]).T


def frame(pri, sec):
    x, y = np.array(pri, float), np.array(sec, float)
    x /= np.linalg.norm(x)
    y -= x * (x @ y)
    y /= np.linalg.norm(y)
    return np.array([x, y, np.cross(x, y)]).T


def main():
    p = Package(ASSET)

    def props(e):
        out = {}
        for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
            out[t['name']] = C.V(p, t)
        return out
    rest = {}
    bones = read_skeleton(CA + '/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset')
    R = []
    for b in bones:
        r = qmat(b['rot'])
        R.append(R[b['parent']] @ r if b['parent'] >= 0 else r)
        rest[b['name'].lower()] = R[-1]
    ex = {e['name']: e for e in p.exports}
    asset = next(e for e in p.exports if e['name'].startswith('PS_'))
    order = [x if isinstance(x, str) else x[0] for x in props(asset)['SkeletalBodySetups']]
    names, bodies = [], []
    for n in order:
        d = props(ex[n.replace('obj:', '')])
        ue = d['BoneName']
        names.append(NAME.get(ue))
        if ue not in NAME:
            continue
        inst, g, B = d.get('DefaultInstance') or {}, d['AggGeom'], rest[ue]
        shapes, vol = [], 0.0
        for s in g.get('SphylElems', []):
            r, l = s['Radius'], s['Length']
            vol += math.pi * r * r * l + 4 / 3 * math.pi * r ** 3
            shapes.append({'c': body(B @ np.array(s['Center']) / 100), 'axis': body(B @ rotator(s['Rotation'])[:, 2]), 'r': round(r / 100, 5), 'h': round((l + 2 * r) / 100, 5)})
        for s in g.get('BoxElems', []):
            vol += s['X'] * s['Y'] * s['Z']
            Q = B @ rotator(s['Rotation'])
            shapes.append({'c': body(B @ np.array(s['Center']) / 100), 'axes': [body(Q[:, k]) for k in range(3)], 'size': [round(s[k] / 100, 5) for k in 'XYZ']})
        # a body without its own mass: volume x density, to the physical
        # material's RaiseMassToPower (UE defaults: 1 g/cm3, 0.75)
        mass = inst['MassInKgOverride'] if inst.get('bOverrideMass') else (vol / 1000.0) ** 0.75
        bodies.append({'bone': NAME[ue], 'mass': round(mass, 3), 'damp': inst.get('AngularDamping', 0.0), 'shapes': shapes})
    joints = []
    for e in p.exports:
        if not e['name'].startswith('PhysicsConstraintTemplate'):
            continue
        d = props(e)
        inst = d['DefaultInstance']
        c, a = inst['ConstraintBone1'], inst['ConstraintBone2']
        if c not in NAME or a not in NAME:
            continue
        # bDefaultIfNotFound is off: a joint without the profile keeps its own
        prof = next((h['ProfileProperties'] for h in d.get('ProfileHandles', []) if h['ProfileName'] == 'RagdollConstraints'), inst.get('ProfileInstance', {}))
        cone = {'Swing1Motion': 'ACM_Free', 'Swing2Motion': 'ACM_Free', 'Swing1LimitDegrees': 45.0, 'Swing2LimitDegrees': 45.0, **prof.get('ConeLimit', {})}
        tw = {'TwistMotion': 'ACM_Free', 'TwistLimitDegrees': 45.0, **prof.get('TwistLimit', {})}

        def lim(motion, deg):
            return {'ACM_Locked': 0.0, 'ACM_Free': -1.0}.get(motion, deg)
        fa = rest[a] @ frame(inst.get('PriAxis2', (1, 0, 0)), inst.get('SecAxis2', (0, 1, 0)))
        fb = rest[c] @ frame(inst.get('PriAxis1', (1, 0, 0)), inst.get('SecAxis1', (0, 1, 0)))
        joints.append({'child': NAME[c], 'parent': NAME[a], 'a': [body(fa[:, k]) for k in range(3)], 'b': [body(fb[:, k]) for k in range(3)],
                       'limits': [lim(tw['TwistMotion'], tw['TwistLimitDegrees']), lim(cone['Swing2Motion'], cone['Swing2LimitDegrees']), lim(cone['Swing1Motion'], cone['Swing1LimitDegrees'])]})
    # UPhysicsAsset::Serialize: the CollisionDisableTable after the properties
    r = Reader(p.d, asset['offset'])
    read_tags(p, r, asset['offset'] + asset['size'])
    n = struct.unpack_from('<i', p.d, r.p + 4)[0]
    off = {tuple(sorted(struct.unpack_from('<ii', p.d, r.p + 8 + 12 * i))) for i in range(n)}
    free = [[names[i], names[j]] for i in range(len(names)) for j in range(i + 1, len(names)) if (i, j) not in off and names[i] and names[j]]
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    json.dump({'bodies': bodies, 'joints': joints, 'free': free}, open(OUT, 'w'), separators=(',', ':'))
    print(len(bodies), 'bodies', round(sum(b['mass'] for b in bodies), 1), 'kg;', len(joints), 'joints;', len(free), 'pairs touch')
    for j in joints:
        print('  %-14s < %-13s twist %5.0f  swing2 %5.0f  swing1 %5.0f' % (j['child'], j['parent'], *j['limits']))


if __name__ == '__main__':
    main()

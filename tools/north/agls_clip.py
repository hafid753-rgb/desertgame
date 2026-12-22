"""Puts an AGLS clip on North's rig in Blender, bone for bone (no retarget).

    import agls_clip; agls_clip.put(rig, '/path/clip.uasset') -> action, frames
"""
import os, sys, json
import numpy as np
import bpy
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../agls'))
from upkg import read_clip, read_skeleton, bake
F = np.diag([1.0, -1.0, 1.0, 1.0])
_sk = {}


def quat(q):
    x, y, z, w = np.array(q) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def world(skeleton, path):
    """every AGLS bone's model-space matrix per frame, in Blender's axes"""
    if skeleton not in _sk:
        _sk[skeleton] = read_skeleton(skeleton)
    sk = _sk[skeleton]
    n, keys = bake(read_clip(path))
    keys = {k.lower(): v for k, v in keys.items()}
    out = {b['name']: np.zeros((n, 4, 4)) for b in sk}
    for f in range(n):
        g = []
        for b in sk:
            k = keys.get(b['name'].lower())
            m = np.eye(4)
            m[:3, :3], m[:3, 3] = quat(k['r'][f] if k else b['rot']), np.array(k['t'][f] if k else b['pos']) * 0.01
            g.append(m if b['parent'] < 0 else g[b['parent']] @ m)
            out[b['name']][f] = F @ g[-1] @ F
    return n, out


def put(rig, path, skeleton, name=None, start=1):
    from mathutils import Matrix
    n, w = world(skeleton, path)
    off = {k: np.array(v).reshape(4, 4) for k, v in json.loads(rig['ue_offsets']).items()}
    arm = rig.data.bones
    pose = {k: m @ off[k] for k, m in w.items()}
    rig.animation_data_create()
    act = bpy.data.actions.new(name or os.path.basename(path)[:-7])
    rig.animation_data.action = act
    for k in pose:
        b = arm[k]
        rl = np.array(b.matrix_local)
        rp = np.array(b.parent.matrix_local) if b.parent else np.eye(4)
        rest = np.linalg.inv(np.linalg.inv(rp) @ rl)
        pinv = np.linalg.inv(pose[b.parent.name]) if b.parent else np.tile(np.eye(4), (n, 1, 1))
        loc = rest @ (pinv @ pose[k])
        q = np.array([Matrix(m.tolist()).to_quaternion() for m in loc])
        for i in range(1, n):
            if q[i] @ q[i - 1] < 0:
                q[i] = -q[i]
        for path_, vals, cnt in (('location', loc[:, :3, 3], 3), ('rotation_quaternion', q, 4)):
            dp = 'pose.bones["%s"].%s' % (k, path_)
            for c in range(cnt):
                fc = act.fcurve_ensure_for_datablock(rig, dp, index=c) if hasattr(act, 'fcurve_ensure_for_datablock') else act.fcurves.new(dp, index=c)
                fc.keyframe_points.add(n)
                fc.keyframe_points.foreach_set('co', np.stack([np.arange(n) + start, vals[:, c]], 1).ravel())
                fc.update()
    return act, n, w

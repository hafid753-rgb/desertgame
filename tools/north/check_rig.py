"""Tests the built rig: python3 tools/north/check_rig.py <AGLS Content> <rig.blend>"""
import os, sys, subprocess
import numpy as np
import bpy
from mathutils import Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import agls_clip
AG, BL = sys.argv[1:3]
SK = os.path.join(AG, 'AdvancedLocomotionV4/CharacterAssets/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset')
files = {f[:-7]: os.path.join(d, f) for d, _, fs in os.walk(AG) for f in fs if f.endswith('.uasset')}
bpy.ops.wm.open_mainfile(filepath=BL)
rig = bpy.data.objects['North_rig']
sc = bpy.context.scene
upd = lambda: bpy.context.view_layer.update()
at = lambda n: rig.pose.bones[n].matrix.copy()
fails = 0


def check(what, ok, how=''):
    global fails
    fails += not ok
    print('PASS' if ok else 'FAIL', what, how)


rest = {b.name: b.matrix_local.copy() for b in rig.data.bones}
drift = lambda: max(((at(n).translation - rest[n].translation).length * 1000, n) for n in rest)
deg = lambda n: np.degrees(at(n).to_quaternion().rotation_difference(rest[n].to_quaternion()).angle)
turn = lambda: max((min(deg(n), 360 - deg(n)), n) for n in rest)
upd()
check('at rest nothing moves', drift()[0] < 0.1 and turn()[0] < 0.1, '%.3f mm %s, %.2f deg %s' % (*drift(), *turn()))
rig['ik_legs'] = rig['ik_arms'] = 1.0
rig.update_tag(); upd()
check('IK on leaves the rest pose alone', drift()[0] < 2 and turn()[0] < 1.0, '%.3f mm %s, %.2f deg %s' % (*drift(), *turn()))
for ik, end, by in (('ik_foot_l', 'foot_l', (0, -0.25, 0.3)), ('ik_foot_r', 'foot_r', (-0.1, 0.1, 0.25)), ('ik_hand_l', 'hand_l', (-0.2, -0.25, 0.2)), ('ik_hand_r', 'hand_r', (0.1, -0.2, 0.35))):
    p = rig.pose.bones[ik]
    want = rest[end].translation + Vector(by)
    p.location = p.bone.matrix_local.to_3x3().inverted() @ Vector(by)
    upd()
    check('%s follows %s' % (end, ik), (at(end).translation - want).length < 0.003, '%.1f mm off' % ((at(end).translation - want).length * 1000))
    p.location = (0, 0, 0)
rig['ik_legs'] = rig['ik_arms'] = 0.0
rig.update_tag(); upd()
for c in ['ALS_N_Walk_F', 'MM_Neutral_Stand_Idle_Loop', 'ALS_Props_Rifle_Aim_Sweep', 'ALS_CLF_Walk_F', 'MM_Neutral_Traversal_Climb_Mid_2_0_run_F_Rfoot', 'MM_Neutral_Mantle_2m', 'CMC_Climb_Hanging_Idle_Loop'] + sorted(k for k in files if 'Roll' in k and k.startswith(('MM_', 'ALS_')) and 'Montage' not in k)[:2] + sorted(k for k in files if k.startswith('MM_') and 'Crawl' in k and 'Loop' in k)[:2]:
    if c not in files:
        print('  (no', c + ')'); continue
    act, n, w = agls_clip.put(rig, files[c], SK)
    worst, scale = (0, ''), 0
    for f in np.linspace(0, n - 1, min(n, 9)).astype(int):
        sc.frame_set(int(f) + 1)
        for k in w:
            if 'twist' in k:
                continue
            worst = max(worst, (float(np.linalg.norm(np.array(at(k).translation) - w[k][f][:3, 3]) * 1000), k))
    check('AGLS clip %s, %d frames' % (c, n), worst[0] < 0.5, '%.3f mm off at most (%s)' % worst)
print(fails, 'failed')

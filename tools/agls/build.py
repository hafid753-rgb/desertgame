"""Rebuild game/art/third_party/agls/ from a checkout of AGLS (Jakub W's
Adventure Game Locomotion System, UE 5.7/5.8) with its Git LFS files pulled.

    python3 tools/agls/build.py /path/to/AGLS [set ...]

Reads the Unreal editor assets directly (no Unreal needed): animations from
their FK Control Rig channels, the AK-47 from its editor LOD model and its
AGLS material's colour masks, the skeleton's sockets. Writes agls_cover.glb,
agls_rifle.glb, agls_react.glb, ak47.glb and sockets.json, and each set's
.glb.import with the BoneMap to the humanoid profile (godot_import.py).
"""
import glob, json, os, struct, sys
import numpy as np
from to_gltf import export, pos, quat, scl, mat
from mesh_to_gltf import export as export_mesh
from upkg import Package, Reader, read_tags, read_skeleton, euler_to_quat
from godot_import import write_import

ROOT = sys.argv[1]
A = ROOT + '/Content/AdvancedLocomotionV4/CharacterAssets'
OUT = os.path.join(os.path.dirname(__file__), '../../game/art/third_party/agls')
SK = A + '/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset'


def pick(pattern, names=None, exclude=('_Montage', '_M.uasset')):
    out = []
    for p in sorted(glob.glob(A + '/' + pattern, recursive=True)):
        b = os.path.basename(p)
        if any(e in b for e in exclude):
            continue
        if names and not any(n in b for n in names):
            continue
        out.append(p)
    return out


SETS = {
    'agls_cover': pick('AnimsMM/Cover/*.uasset', ['Crouch_Idle_L_Loop', 'Crouch_Idle_R_Loop', 'Crouch_Walk_L_Loop', 'Crouch_Walk_R_Loop',
        'Crouch_Walk_Start', 'Crouch_Walk_Stop_L_Lfoot', 'Crouch_Walk_Stop_R_Rfoot', 'Stand_Idle_L_Loop', 'Stand_Idle_R_Loop',
        'Stand_Walk_Loop', 'Aiming_Stand_L_Rifle', 'Aiming_Stand_R_Rifle', 'Cover_AimingPoses_Rifle', 'To_Aim_Transition',
        'Peek_Left_Add', 'Peek_Right_Add', 'Crouch_to_Stand_Idle', 'Stand_to_Crouch_Idle', 'LeaveCover_L_01', 'LeaveCover_R_01']),
    'agls_rifle': pick('MannequinSkeleton/AnimationExamples/Overlay/Rifles/*.uasset', ['ALS_Props_Rifle_Poses', 'ALS_Props_Rifle_Aim_Sweep',
        'ALS_Props_Rifle_Run_F_Arms', 'ALS_Props_Rifle_Sprint_F_Arms', 'ALS_Props_Rifle_Cover_Idle_Additive', 'ALS_Props_Rifle_AK-47_Poses',
        'ALS_Props_Rifle_ForwardHandsOffset', 'ALS_Crawl_Props_Rifle_AK-47_Poses', 'ALS_Crawl_Props_Rifle_Aim_Sweep'])
        # the crawl layering base pose (AGLS_PlayerAnimBP BasePosesData); it
        # lives with the crawl MM set, not with the overlays
        + pick('AnimsMM/Crawling/MM_Crawling_BasePoses.uasset')
        + pick('Animations/Guns/Rifles/AK-47/*.uasset') + pick('Animations/Guns/Rifles/*.uasset')
        + pick('Animations/Guns/Overlay/*.uasset', ['Equip_Rifle_Stand', 'Equip_Rifle_Crouch', 'UnEquipRifle_Stand'])
        + pick('Animations/Guns/EquipUnequip/*.uasset', ['Equip_Rifle_HandR_Stand', 'UnEquipRifle_HandR_Stand', 'UnEquipRifle_HandR_Crouch'])
        + pick('MannequinSkeleton/AnimationExamples/AimOffsets/*.uasset')
        # AGLS's rifle overlay also plays ALS_N_SecondaryMotion (breathing,
        # shoulder sway: a local-space additive)
        + pick('MannequinSkeleton/AnimationExamples/Overlay/Shared/ALS_N_SecondaryMotion.uasset'),
    # The pistols: their pose sheets (one hand, two hands), aim sweeps, drawing
    # and holstering, reload and recoil; and the rifle overlay's sprint swing
    # under acceleration, which the rifle set above had missed
    'agls_pistol': pick('MannequinSkeleton/AnimationExamples/Overlay/Pistol/*.uasset', ['Default_1H_Poses.', 'Default_2H_Poses.', 'DesertEagle_1H_Poses', 'DesertEagle_2H_Poses',
            'Crawl_Pistol_1H_Poses', 'Crawl_Pistol_2H_Poses', 'Aim_Sweep', '2H_Idle_Add'])
        + pick('Animations/Guns/Overlay/*Pistol*.uasset', exclude=('_Montage', '_M.uasset', 'Bow', '_Overlay.uasset'))
        + pick('Animations/Guns/Pistols/**/*.uasset', ['ShotRecoild_Normal', 'ShotRecoild_Heavy', 'Reloading_Pistol_2H_Default', 'Reloading_Pistol_2H_DesertEagle', 'Reloading_Pistol_2H_Crawl', 'Pistol_2H_Recoil_Offset_01'])
        + pick('MannequinSkeleton/AnimationExamples/Overlay/Rifles/ALS_Props_Rifle_Sprint_F_Impulse_Arms.uasset'),
    # Getting into and out of the pickup, and the driving sway
    'agls_vehicle': pick('Animations/InVehicle/*.uasset', ['Entering_PickupVehicle_OtherRoot', 'Exiting_PickupVehicle.', 'DivingAdditive']),
    # Work at a bench (AGLS's rifle upgrading), a valve, a chest's lid, a gate
    # lifted, boxes carried: what a man repairing a car does
    'agls_work': pick('AnimsMM/RifleUpgrading/MM_*.uasset') + pick('Animations/Interaction/Wheel_Turn/ALSv2_WheelValve_*.uasset', exclude=('_Montage', 'Additive', 'Idle.uasset'))
        + pick('Animations/Interaction/Chest/ALS_TreasureChest_Open*.uasset', exclude=('_Def', '_LH', '_RH')) + pick('Animations/Interaction/Lever/*.uasset')
        + pick('Animations/Interaction/Traversal_Pack/Traversal_*_LiftUp.uasset') + pick('Animations/Interaction/Pickup_BoxOrBarrel/ALS_Prop_Box_P*.uasset'),
    # Close fighting: blows with the rifle, kicks, fists, what they do to whom
    # they hit, the paired blows, the zombie's grab (his side), getting up
    'agls_melee': pick('Animations/Attack_and_Fight/MeleeCombat/Rifle/*.uasset') + pick('Animations/Attack_and_Fight/MeleeCombat/Legs/*.uasset')
        + pick('Animations/Attack_and_Fight/MeleeCombat/Hands/AGLS_*Attack*.uasset') + pick('Animations/Attack_and_Fight/MeleeCombat/HitReactions/*.uasset')
        + pick('Animations/Attack_and_Fight/BFHAK/H2H/*.uasset') + pick('Animations/Attack_and_Fight/ZombiePairedSeq/FrontNoProp/*.uasset')
        + pick('MannequinSkeleton/AnimationExamples/Actions/ALS_CLF_GetUp_*.uasset'),
    # Taking things: a hand to what lies on the ground, on a table, on a shelf
    # (AGLS's ALS_Ability_PickupLootItem mixes three heights), and opening
    # wardrobes, lockers, drawers, cabinets, chests and doors
    'agls_loot': pick('Animations/Interaction/Picking_Item/AGLS_LootPicking_Hand*.uasset', exclude=('_Set0',))
        + pick('Animations/Interaction/OpenProp/*.uasset', exclude=('_Montage', '_Def', '_LH.uasset', '_RH.uasset', '_Rifle', '_BS', 'BlendSpace')),
    'agls_react': pick('Animations/Hit_Reaction/**/*.uasset') + pick('Animations/Death/**/*.uasset')
        + pick('AnimsMM/Rolls/*.uasset') + pick('AnimsMM/NormalIdle/*.uasset'),
    # Dynamic ledge climbing (DLC_V3_Climbing's sequences; its blendspaces are
    # rebuilt in GDScript from these) and the ground/jump/fall-to-ledge entries
    'agls_climb': [p for p in pick('Animations/Climbing_System/Climbing_V3/**/*.uasset',
            exclude=('_Montage', '_M.uasset', 'Blend', 'Zipline', 'NarrowFloor', 'Velocity_Offset', 'Pistol1H'))]
        + pick('AnimsMM/Traversal/LedgeHold/MM_Climb_*.uasset'),
    # Traversal actions (Cpp_TraversalActionComponent): hurdle, vault, mantle, climb
    # Base locomotion: ALS V4's directional walk/run/sprint set and in-air
    # clips, and AGLS's motion-matching loops (idle, walk, run, 8 directions)
    'agls_loco': pick('MannequinSkeleton/AnimationExamples/Base/Locomotion/ALS_N_*.uasset')
        + pick('MannequinSkeleton/AnimationExamples/Base/InAir/ALS_N_*.uasset')
        + pick('MannequinSkeleton/AnimationExamples/Base/BasePoses/ALS_*_Pose.uasset')
        + pick('AnimsMM/NormalIdle/MM_Neutral_Stand_Idle_Loop.uasset')
        + pick('AnimsMM/NormalWalk/MM_Neutral_Walk_Loop_*.uasset')
        + pick('AnimsMM/NormalRun/MM_Neutral_Run_Loop_*.uasset'),
    'agls_traversal': pick('AnimsMM/Traversal/MM_*.uasset') + pick('AnimsMM/Traversal/Climb/MM_*.uasset')
        + pick('Animations/Climbing_System/Vault/ALSv2_*.uasset')
        + pick('MannequinSkeleton/AnimationExamples/Actions/*Mantle*.uasset'),
}


def sockets():
    bones = read_skeleton(SK)
    byname = {b['name'].lower(): i for i, b in enumerate(bones)}
    glob_m = []
    for b in bones:
        m = mat(pos(b['pos']), quat(b['rot']), scl(b['scale']))
        glob_m.append(m if b['parent'] < 0 else glob_m[b['parent']] @ m)
    p = Package(SK)
    out = {}
    for e in p.exports:
        if p.class_name(e) != 'SkeletalMeshSocket':
            continue
        r = Reader(p.d, e['offset'])
        v = {'RelativeLocation': (0, 0, 0), 'RelativeRotation': (0, 0, 0)}
        for t in read_tags(p, r, e['offset'] + e['size']):
            if t['name'] in ('SocketName', 'BoneName'):
                v[t['name']] = p.fname(Reader(p.d, t['start']))
            elif t['name'] in ('RelativeLocation', 'RelativeRotation'):
                v[t['name']] = struct.unpack_from('<3d', p.d, t['start'])
        pitch, yaw, roll = v['RelativeRotation']   # FRotator: Pitch, Yaw, Roll
        local = mat(pos(v['RelativeLocation']), quat(euler_to_quat(roll, pitch, yaw)), [1, 1, 1])
        bi = byname[v['BoneName'].lower()]
        out[v['SocketName']] = {'bone': bones[bi]['name'], 'global': (glob_m[bi] @ local).reshape(16).tolist(),
                                'bone_global': glob_m[bi].reshape(16).tolist()}
    return out


if __name__ == '__main__':
    only = sys.argv[2:]          # optional: just these sets
    for name, lst in SETS.items():
        if only and name not in only:
            continue
        rep = export(os.path.join(OUT, name + '.glb'), SK, lst)
        write_import(os.path.join(OUT, name + '.glb'))
        print(name, sum(1 for r in rep if 'frames' in r[1]), 'clips')
    if only:
        sys.exit(0)
    P = ROOT + '/Content/AdvancedLocomotionV4/Props'
    print('ak47', export_mesh(os.path.join(OUT, 'ak47.glb'), P + '/Meshes/Rifle/AK-47.uasset', P + '/Materials/Rifles/M_Rifle_VertexColor_AK47.uasset'))
    json.dump(sockets(), open(os.path.join(OUT, 'sockets.json'), 'w'), indent=1)

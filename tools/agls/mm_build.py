"""AGLS motion matching for Godot: the player's standing walk/run/idle pose
search databases, read out of AGLS's own assets, plus a feature index.

    python3 tools/agls/mm_build.py /path/to/AGLS

Which clips: the databases the AGLS player uses (PSAMC_PlayerLocomotion ->
PSDC_Player_Standing_NormalWalk / _NormalRun, and NoMovement/), read from
each PoseSearchDatabase's imports. They are grouped the way AGLS's chooser
picks them (idle, turn in place, starts, loops, stops, pivots, gait
transitions), per gait.

What is matched: AGLS's schemas (Data/PoseSearch/ALS_PSS_Default, _Stop,
_Idle, _TurnInPlace):
  trajectory   samples at -0.05, 0, 0.35, 0.7, 1.0 s (Stop/Idle: up to 0.7):
               root position (XZ) and facing (XZ)
  foot_l       position relative to foot_r
  foot_l/r     velocity                           weight 0.3 each
  pelvis       heading (its Y axis, Z stripped)   weight 0.1 (Stop: 0.3)
Normalized per channel over all databases (NormalizeWithCommonSchema).

Writes game/art/third_party/agls/agls_mm.glb (+ _curves.json) and
agls_mm_index.json. Coordinates in the index are body-local Godot space
(metres, -Z forward, +X right), relative to the clip's root at that frame.
"""
import glob, json, math, os, sys
import numpy as np
from upkg import Package, read_skeleton, read_clip, bake
from to_gltf import export
from godot_import import write_import

ROOT = sys.argv[1]
A = ROOT + '/Content/AdvancedLocomotionV4/CharacterAssets'
MD = A + '/MannequinSkeleton/MatchingData/'
SK = A + '/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset'
OUT = os.path.join(os.path.dirname(__file__), '../../game/art/third_party/agls')
FPS = 30.0

# group -> databases (paths under MatchingData), per AGLS's player collectors
GROUPS = {
    'idle': ['NoMovement/PSD_Dense_Stand_Idles'],
    'turn': ['NoMovement/PSD_Dense_Stand_TurnInPlace'],
    'walk_start': ['Walk/Starts/PSD_Dense_Stand_Walk_Starts_F_B', 'Walk/Starts/PSD_Dense_Stand_Walk_Starts_L_R'],
    'walk_loop': ['Walk/Loops/PSD_Dense_Stand_Walk_Loops'],
    'walk_stop': ['Walk/Other/PSD_Dense_Stand_Walk_Stops'],
    'walk_pivot': ['Walk/Pivots/PSD_Dense_Stand_Walk_Pivots_' + s for s in ('F', 'B', 'LL', 'RL', 'FL_FR', 'BL_BR', 'F_Prisms')]
                  + ['Walk/Pivots/PSD_Dense_Stand_Walk_Turns_F'],
    'walk_gait': ['Walk/Other/PSD_Dense_Stand_Walk_GaitTransitions'],
    'run_start': ['Run/Starts/PSD_Dense_Stand_Run_Starts_All'],
    'run_loop': ['Run/Loops/PSD_Dense_Stand_Run_Loops_All'],
    'run_stop': ['Run/Other/PSD_Dense_Stand_Run_Stops'],
    'run_pivot': ['Run/Pivots/PSD_Dense_Stand_Run_Pivots_' + s for s in ('F', 'B', 'LL', 'RL', 'FL_FR', 'BL_BR', 'F_Prisms')]
                 + ['Run/Pivots/PSD_Dense_Stand_Run_Turns_F'],
    'run_gait': ['Run/Other/PSD_Dense_Stand_Run_GaitTransition'],
}
# schema per group (trajectory sample times and weights, pose weights)
SCHEMA = {
    'default': {'times': [-0.05, 0.0, 0.35, 0.7, 1.0], 'tw': [0.5, 1.0, 1.0, 1.0, 1.0], 'traj': 1.0, 'heading': 0.1},
    'stop': {'times': [-0.05, 0.0, 0.35, 0.7], 'tw': [0.3, 2.0, 1.0, 1.0], 'traj': 5.0, 'heading': 0.3},
    'idle': {'times': [-0.05, 0.0, 0.35, 0.7], 'tw': [0.3, 1.0, 1.0, 1.0], 'traj': 1.0, 'heading': 0.0},
}
GROUP_SCHEMA = {'idle': 'idle', 'walk_stop': 'stop', 'run_stop': 'stop'}
# The index always stores the default (5-sample) trajectory; Stop/Idle
# simply weight the 1.0 s sample 0. Feature layout (body space, metres):
#   [0:20)  trajectory: per sample px, pz, fx, fz
#   [20:23) foot_l - foot_r       [23:26) foot_l velocity
#   [26:29) foot_r velocity       [29:31) pelvis heading x, z
TIMES = SCHEMA['default']['times']
NF = 31


def clip_files():
    by_name = {}
    for p in glob.glob(A + '/AnimsMM/**/*.uasset', recursive=True):
        with open(p, 'rb') as f:          # LFS pointers (not pulled) are skipped
            if f.read(4) != b'\xc1\x83\x2a\x9e':
                continue
        by_name.setdefault(os.path.basename(p)[:-7], p)
    return by_name


def db_clips(db):
    p = Package(MD + db + '.uasset')
    return sorted({im['name'] for im in p.imports if im['class'] == 'AnimSequence'})


def qmat(q):
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def fk(bones, n, baked, want):
    """Per-frame component-space transforms (UE, cm) of the bones in `want`
    and their ancestors: {name: (R[n,3,3], t[n,3])}."""
    idx = {b['name'].lower(): i for i, b in enumerate(bones)}
    keyed = {k.lower(): v for k, v in baked.items()}
    cache = {}

    def get(i):
        if i in cache:
            return cache[i]
        b = bones[i]
        k = keyed.get(b['name'].lower())
        R = np.empty((n, 3, 3)); t = np.empty((n, 3))
        for f in range(n):
            if k:
                R[f] = qmat(k['r'][f]); t[f] = k['t'][f]
            else:
                R[f] = qmat(b['rot']); t[f] = b['pos']
        if b['parent'] >= 0:
            PR, Pt = get(b['parent'])
            t = np.einsum('fij,fj->fi', PR, t) + Pt
            R = np.einsum('fij,fjk->fik', PR, R)
        cache[i] = (R, t)
        return cache[i]
    return {w: get(idx[w]) for w in want}


def to_body(v):
    """UE root-local (cm; +Y forward, +X right, Z up) -> Godot body-local (m;
    -Z forward, +X right, Y up): glTF swaps Y/Z, the rig is turned 180 deg."""
    v = np.asarray(v) * 0.01
    return np.stack([-v[..., 0], v[..., 2], -v[..., 1]], -1)


def features(name, bones, clip, loop):
    n, baked = bake(clip, FPS)
    T = fk(bones, n, baked, ['root', 'pelvis', 'foot_l', 'foot_r'])
    RR, Rt = T['root']
    # root yaw only (the ground frame), and its heading
    fwd = RR[:, :, 1]                       # root +Y
    yaw = np.arctan2(fwd[:, 0], fwd[:, 1])  # 0 = +Y, + toward +X
    yaw = np.unwrap(yaw)
    pos = Rt[:, :2].copy()
    L = clip['length']

    def at(arr, t):                         # sample with loop / linear extrapolation
        ft = t * FPS
        if loop and n > 1:
            per = n - 1
            k = math.floor(ft / per)
            ft2 = ft - k * per
            i = min(int(ft2), per - 1); a = ft2 - i
            base = arr[i] * (1 - a) + arr[i + 1] * a
            delta = arr[-1] - arr[0]
            return base + delta * k
        if ft <= 0:
            v = (arr[1] - arr[0]) if n > 1 else arr[0] * 0
            return arr[0] + v * ft
        if ft >= n - 1:
            v = (arr[-1] - arr[-2]) if n > 1 else arr[0] * 0
            return arr[-1] + v * (ft - (n - 1))
        i = int(ft); a = ft - i
        return arr[i] * (1 - a) + arr[i + 1] * a

    out = np.zeros((n, NF), np.float32)
    for f in range(n):
        y0 = yaw[f]; p0 = pos[f]
        c, s = math.cos(y0), math.sin(y0)
        # world (UE component XY) -> root-local XY: rotate by -yaw about Z
        def loc(v2):
            d = v2 - p0
            # +Y forward basis: right = (c, -s), fwd = (s, c)
            return np.array([d[0] * c - d[1] * s, d[0] * s + d[1] * c])
        for k, tt in enumerate(TIMES):
            t = f / FPS + tt
            p = loc(at(pos, t))
            ya = at(yaw, t) - y0
            fv = np.array([math.sin(ya), math.cos(ya)])
            b = to_body(np.array([p[0], p[1], 0.0])); fb = to_body(np.array([fv[0] * 100, fv[1] * 100, 0.0]))
            out[f, k * 4:k * 4 + 4] = [b[0], b[2], fb[0], fb[2]]
        Rinv = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])
        def lp(w, ff):
            return Rinv @ (T[w][1][ff] - np.array([p0[0], p0[1], Rt[f][2]]))
        fl = lp('foot_l', f); fr = lp('foot_r', f)
        f2 = min(f + 1, n - 1); f1 = max(f - 1, 0)
        dt = max(f2 - f1, 1) / FPS
        vl = Rinv @ (T['foot_l'][1][f2] - T['foot_l'][1][f1]) / dt
        vr = Rinv @ (T['foot_r'][1][f2] - T['foot_r'][1][f1]) / dt
        out[f, 20:23] = to_body(fl - fr)
        out[f, 23:26] = to_body(vl)
        out[f, 26:29] = to_body(vr)
        ph = Rinv @ T['pelvis'][0][f][:, 1]
        hb = to_body(np.array([ph[0], ph[1], 0.0]) * 100)
        nrm = math.hypot(hb[0], hb[2]) or 1.0
        out[f, 29:31] = [hb[0] / nrm, hb[2] / nrm]
    # root motion in the clip's own start frame: per-frame deltas expressed in
    # the frame's root space (so the game can integrate them)
    deltas = np.zeros((n, 3), np.float32)
    for f in range(1, n):
        y0 = yaw[f - 1]; c, s = math.cos(y0), math.sin(y0)
        d = pos[f] - pos[f - 1]
        lx, ly = d[0] * c - d[1] * s, d[0] * s + d[1] * c
        b = to_body(np.array([lx, ly, 0.0]))
        # UE +X is body-left after the 180 deg turn, so a UE yaw increase
        # (toward +X) is a left turn: + rotation.y in Godot
        deltas[f] = [b[0], b[2], yaw[f] - yaw[f - 1]]
    return n, L, out, deltas


def main():
    files = clip_files()
    groups = {}
    allc = {}
    for g, dbs in GROUPS.items():
        names = []
        for db in dbs:
            for c in db_clips(db):
                if c in files and c not in names:
                    names.append(c)
                elif c not in files:
                    print('missing clip', c, 'in', db)
        groups[g] = names
        for c in names:
            allc[c] = files[c]
    print({g: len(v) for g, v in groups.items()}, len(allc), 'clips')
    paths = sorted(allc.values())
    rep = export(os.path.join(OUT, 'agls_mm.glb'), SK, paths, FPS)
    write_import(os.path.join(OUT, 'agls_mm.glb'))
    bad = [r for r in rep if 'frames' not in r[1]]
    if bad:
        print('not exported:', bad)
    bones = read_skeleton(SK)
    clips = {}
    feats = []
    for name, p in sorted(allc.items()):
        clip = read_clip(p)
        loop = '_Loop' in name or 'Circle_Strafe' in name or 'Arc_F' in name
        n, L, F, D = features(name, bones, clip, loop)
        clips[name] = {'frames': n, 'length': L, 'loop': loop,
                       'feat': [round(float(x), 4) for x in F.reshape(-1)],
                       'root': [round(float(x), 5) for x in D.reshape(-1)]}
        feats.append(F)
    allf = np.concatenate(feats)
    # NormalizeWithCommonSchema: one scale per channel (std over all frames)
    chans = [('traj_p', [k * 4 + 0 for k in range(5)] + [k * 4 + 1 for k in range(5)]),
             ('traj_f', [k * 4 + 2 for k in range(5)] + [k * 4 + 3 for k in range(5)]),
             ('foot_pos', list(range(20, 23))), ('foot_vel', list(range(23, 29))), ('heading', [29, 30])]
    std = {}
    for nme, ids in chans:
        std[nme] = float(np.sqrt(np.mean(np.var(allf[:, ids], axis=0))) + 1e-6)
    idx = {'fps': FPS, 'times': TIMES, 'nf': NF, 'std': std, 'channels': {k: v for k, v in chans},
           'schemas': SCHEMA, 'group_schema': GROUP_SCHEMA, 'groups': groups, 'clips': clips}
    with open(os.path.join(OUT, 'agls_mm_index.json'), 'w') as f:
        json.dump(idx, f, separators=(',', ':'))
    print('std', std)


if __name__ == '__main__':
    main()

"""Exports where the AGLS mannequin has its wrists in every traversal clip that
carries Retarget_Hand_L / _R_BlendToSource (AGLS's IK retargeter then puts the
character's hands where the source's are, whatever its arms). Metres, 30 fps,
from the `attach` bone (the ledge), in the game's axes (-Z forward, +X right):
game/art/third_party/agls/source_hands.json (AGLS data: gitignored).
Run after build.py. Usage: python3 source_hands.py <AGLS Content dir>"""
import os, sys, json
import numpy as np
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
from upkg import read_skeleton, read_clip, bake

root = sys.argv[1]
art = os.path.join(here, '../../game/art/third_party/agls')
skel = read_skeleton(os.path.join(root, 'AdvancedLocomotionV4/CharacterAssets/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset'))
low = [b['name'].lower() for b in skel]


def rot(q):
    x, y, z, w = np.array(q) / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def chain(bone, root_too):
    c, i = [], low.index(bone)
    while i > 0:
        c.append(i)
        i = skel[i]['parent']
    return ([0] if root_too else []) + c[::-1]


def path(keys, n, bone, root_too=False):
    out = []
    for f in range(n):
        m = np.eye(4)
        for i in chain(bone, root_too):
            k = keys.get(low[i])
            t, r = (k['t'][f], k['r'][f]) if k else (skel[i]['pos'], skel[i]['rot'])
            s = np.eye(4)
            s[:3, :3], s[:3, 3] = rot(r), t
            m = m @ s
        x, y, z = m[:3, 3]
        out.append([round(-x * 0.01, 4), round(z * 0.01, 4), round(-y * 0.01, 4)])
    return out


files = {f[:-7]: os.path.join(d, f) for d, _, fs in os.walk(root) for f in fs if f.endswith('.uasset')}
out = {}
want = [c for c, cv in json.load(open(os.path.join(art, 'agls_traversal_curves.json'))).items()
        if any(k.lower().startswith('retarget_hand') for k in cv)]
# the grabs of a ledge from the ground carry no such curve (the mannequin needs
# none) and their `attach` is not on the ledge: the hand's way to where it holds
# on (`hold`: where it stays stillest), and the game weights it by what is left of that
grabs = [c for c in json.load(open(os.path.join(art, 'montage_warps.json')))
         if c.startswith('MM_Climb_FromGroundToLedge_Mid')]
for clip in want + grabs:
    if clip not in files:
        continue
    n, keys = bake(read_clip(files[clip]))
    keys = {k.lower(): v for k, v in keys.items()}
    if clip in grabs:
        out[clip] = {'hold': True}
        for s, b_ in (('L', 'hand_l'), ('R', 'hand_r')):
            h = np.array(path(keys, n, b_, True))
            moved = [np.ptp(h[f - 3:f + 4], axis=0).sum() for f in range(n // 2, n - 3)]
            out[clip][s] = np.round(h - h[n // 2 + int(np.argmin(moved))], 4).tolist()
        continue
    at = path(keys, n, 'attach')
    out[clip] = {s: [[round(a - b, 4) for a, b in zip(h, l)] for h, l in zip(path(keys, n, b_), at)]
                 for s, b_ in (('L', 'hand_l'), ('R', 'hand_r'))}
json.dump(out, open(os.path.join(art, 'source_hands.json'), 'w'), separators=(',', ':'))
print(len(out), 'clips')

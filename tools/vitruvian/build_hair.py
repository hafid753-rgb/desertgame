"""Short cropped hair and eyebrows for the shooter's man, as hair cards.

    python3 tools/vitruvian/build_hair.py <VitruvianGodot> <CharMorph-Vitruvian>

Uses VitruvianGodot's blender_prep/build_vitruvian_hair.py (MIT) functions
(card building, child strands, crown volume, dark scalp dome) on a CharMorph
hairstyle's guide strands (CC0), cut to a short crop. The strands get the
same CharMorph morph as the head (build_man.MORPHS) so they sit on his scalp.
Needs the bpy module (pip install bpy). Writes
game/art/third_party/vitruvian/man_hair.glb.
"""
import os, sys, math
import numpy as np
import bpy, bmesh
from mathutils import Vector
from scipy.spatial import cKDTree

VG, CM = sys.argv[1], sys.argv[2]
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '../../game/art/third_party/vitruvian')
src = open(os.path.join(VG, 'blender_prep/build_vitruvian_hair.py')).read()
ns = {'__name__': 'vit_hair'}
exec(src.split("_hair_strands = clip_over_face(")[0].replace("bpy.ops.wm.read_factory_settings(use_empty=True)", "").replace('STYLE = sys.argv[-1] if "--" in sys.argv else "Eve"', 'STYLE = "SlickedBack"'), ns)
ns['HAIRDIR'] = os.path.join(CM, 'hairstyles')

sys.path.insert(0, HERE)
src_man = open(os.path.join(HERE, 'build_man.py')).read()
MORPHS = eval(src_man.split('MORPHS = ')[1].split('\n}')[0] + '\n}')
base = np.load(os.path.join(CM, 'morphs/L1/Default.npy'))
delta = np.zeros_like(base)
for name, w in MORPHS.items():
    z = np.load(os.path.join(CM, 'morphs/L2', name + '.npz'))
    delta[z['idx'].astype(np.int64)] += z['delta'] * w
tree = cKDTree(base)


def morph(strands):
    out = []
    for st in strands:
        d, i = tree.query(st, k=6)
        w = 1.0 / np.maximum(d, 1e-4) ** 2
        w /= w.sum(1, keepdims=True)
        out.append(st + (delta[i] * w[..., None]).sum(1))
    return out


def crop(strands, length):
    """Each strand cut at `length` of arc from its root (a short crop)."""
    out = []
    for st in strands:
        keep, run = [st[0]], 0.0
        for a, b in zip(st[:-1], st[1:]):
            seg = float(np.linalg.norm(b - a))
            if run + seg >= length:
                keep.append(a + (b - a) * ((length - run) / max(seg, 1e-6)))
                break
            keep.append(b)
            run += seg
        if len(keep) >= 2:
            out.append(np.array(keep))
    return out


bpy.ops.wm.read_factory_settings(use_empty=True)
strands = ns['load_strands']('SlickedBack.npz', 1)
strands = crop(strands, 0.026)
strands = strands + ns['crown_fill'](strands, n_extra=1400)
strands = ns['make_children'](strands, k=14, root_spread=0.006, tip_spread=0.004)
strands = ns['add_crown_volume'](strands, amount=0.003)
strands = morph(strands)
hair = ns['build_cards'](strands, stride=1, w_root=0.0042, w_tip=0.0022, roll_max=0.7, name='ManHair')
dome = ns['build_scalp_dome'](strands, hair.data.materials[0])
dome.data.materials.clear()
dome.data.materials.append(hair.data.materials[0])
bpy.ops.object.select_all(action='DESELECT')
for o in (hair, dome):
    o.select_set(True)
bpy.context.view_layer.objects.active = hair
bpy.ops.object.join()
brows = ns['build_cards'](morph(ns['load_strands']('mind_eyebrows_11_Default.npz', 1)), stride=3,
                          w_root=0.0016, w_tip=0.0006, roll_max=0.30, name='ManBrowCards')
bpy.ops.object.select_all(action='DESELECT')
for o in (hair, brows):
    o.select_set(True)
bpy.context.view_layer.objects.active = hair
glb = os.path.join(OUT, 'man_hair.glb')
bpy.ops.export_scene.gltf(filepath=glb, export_format='GLB', use_selection=True,
                          export_apply=True, export_yup=True, export_normals=True, export_materials='EXPORT')
print('[hair] wrote', glb)

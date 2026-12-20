"""Build the shooter's man from VitruvianGodot (CC0 body/head, MIT code) and
CharMorph-Vitruvian's CC0 morph data: a Mauritanian man in a T-shirt.

    python3 tools/vitruvian/build_man.py <VitruvianGodot> <CharMorph-Vitruvian>

No Blender: the CharMorph morphs (morphs/L2/*.npz, idx + delta on the base
mesh) are summed with the weights below and carried onto VitruvianGodot's
exported meshes by nearest base vertices (inverse-distance weighted; the
T-shirt, trousers and shoes follow the body under them the same way, as
CharMorph's own asset fitting does). The skeleton's joints move with the
morph (CharMorph's joints/Mixamo.npz: each joint a weighted sum of vertices),
so the rig fits the new body. The Mixamo clips VitruvianGodot ships in the
body file are dropped: the shooter plays AGLS animation only.

Skin: CharMorph's 4K light/dark skin colour maps blended toward dark (a
Mauritanian brown), baked to the same face map and 2x2 body atlas as
VitruvianGodot's bake_skin_textures.py (whose method this follows).
Writes game/art/third_party/vitruvian/.
"""
import os, sys, json, shutil
import numpy as np
from scipy.spatial import cKDTree
from scipy.spatial.transform import Rotation as R
sys.path.insert(0, os.path.dirname(__file__))
from glbio import GLB

VG, CM = sys.argv[1], sys.argv[2]
SRC = os.path.join(VG, 'godot_project')
OUT = os.path.join(os.path.dirname(__file__), '../../game/art/third_party/vitruvian')
os.makedirs(OUT, exist_ok=True)

# A Mauritanian man: male, a Moorish/West-African build, lean and fit
MORPHS = {
    'Gender_Male': 1.0,
    'Race_MiddleEastern': 0.5,
    'Race_African': 0.5,
    'BodyType_MesoMorph': 0.45,
    'BodyType_Lean': 0.35,
    'Jaw_Width': 0.45,
    'Jaw_Mandible': 0.35,
    'Chin_Portrusion': 0.2,
    'Neck_AdamsApple': 0.7,
    'Neck_Girth': 0.3,
    'Shoulders_ShoulderWidth': 0.35,
    'Arms_BicepSize': 0.4,
    'Arms_Forearm_Girth': 0.3,
    'Face_FrontalBone_BrowRidge': 0.4,
}
SKIN_TONE = 0.82      # light/dark skin map blend (VitruvianGodot's default is 0.45)

base = np.load(os.path.join(CM, 'morphs/L1/Default.npy'))
delta = np.zeros_like(base)
for name, w in MORPHS.items():
    z = np.load(os.path.join(CM, 'morphs/L2', name + '.npz'))
    delta[z['idx'].astype(np.int64)] += z['delta'] * w
morphed = base + delta


def to_gltf(p):        # Blender Z-up -> glTF Y-up
    return np.stack([p[:, 0], p[:, 2], -p[:, 1]], 1)


B = to_gltf(base)
D = to_gltf(delta)
tree = cKDTree(B)


def carried(P, k):
    d, i = tree.query(P, k=k)
    w = 1.0 / np.maximum(d, 1e-4) ** 2
    w /= w.sum(1, keepdims=True)
    return (D[i] * w[..., None]).sum(1)


def morph_meshes(g, k_of):
    for m in g.j['meshes']:
        for p in m['primitives']:
            a = p['attributes']['POSITION']
            P = g.acc(a)
            mat = g.j['materials'][p['material']]['name'] if 'material' in p else ''
            g.put(a, P + carried(P, k_of(mat)))


# ---- body: morph, refit the joints, drop the Mixamo clips --------------------
body = GLB(os.path.join(SRC, 'vitruvian_body.glb'))
morph_meshes(body, lambda mat: 4 if mat == 'VitBody' else 10)
j = body.j
nodes = j['nodes']
parent = {c: i for i, n in enumerate(nodes) for c in n.get('children', [])}


def local(i):
    n = nodes[i]
    M = np.eye(4)
    if 'rotation' in n:
        M[:3, :3] = R.from_quat(n['rotation']).as_matrix()
    if 'scale' in n:
        M[:3, :3] = M[:3, :3] * np.array(n['scale'])
    if 'translation' in n:
        M[:3, 3] = n['translation']
    return M


def glob(i):
    M = local(i)
    while i in parent:
        i = parent[i]
        M = local(i) @ M
    return M


z = np.load(os.path.join(CM, 'joints/Mixamo.npz'))
jnames = z['names'].tobytes().decode().rstrip('\0').split('\0')
jd, o = {}, 0
for nm, c in zip(jnames, z['cnt'].astype(int)):
    ii, ww = z['idx'][o:o + c].astype(np.int64), z['weights'][o:o + c]
    jd[nm] = to_gltf((delta[ii] * ww[:, None]).sum(0)[None])[0]
    o += c
skin = j['skins'][0]
G = {ji: glob(ji) for ji in skin['joints']}
moved = {}
for ji in skin['joints']:
    nm = nodes[ji]['name']
    key = 'joint_%s_head' % nm
    if key not in jd and ji in parent:
        key = 'joint_%s_tail' % nodes[parent[ji]]['name']
    moved[ji] = jd[key] if key in jd else carried(G[ji][:3, 3][None], 8)[0]
Gn = {}
for ji in skin['joints']:
    M = G[ji].copy()
    M[:3, 3] += moved[ji]
    Gn[ji] = M
for ji in skin['joints']:
    pm = Gn[parent[ji]] if parent.get(ji) in Gn else glob(parent[ji]) if ji in parent else np.eye(4)
    loc = np.linalg.inv(pm) @ Gn[ji]
    nodes[ji]['translation'] = loc[:3, 3].tolist()
ibm = np.stack([np.linalg.inv(Gn[ji]).T.reshape(16) for ji in skin['joints']])
body.put(skin['inverseBindMatrices'], ibm)
j.pop('animations', None)
body.compact()
body.save(os.path.join(OUT, 'man_body.glb'))
# VitruvianGodot's one mis-skinned vertex (a needle off the right ring finger)
from fix_weights import fix
print('weights mended:', fix(os.path.join(OUT, 'man_body.glb')))

# ---- head: same morph; the eyeballs ride the sockets -------------------------
head = GLB(os.path.join(SRC, 'vitruvian_head.glb'))
morph_meshes(head, lambda mat: 4)
for n in head.j['nodes']:
    if n.get('name', '').startswith('Eye_') and 'translation' in n:
        t = np.array(n['translation'])
        n['translation'] = (t + carried(t[None], 24)[0]).tolist()
# the FACS morph targets stay deltas on the same vertices: still valid
head.save(os.path.join(OUT, 'man_head.glb'))
print('morphed: body joints', len(skin['joints']), 'max joint move %.3f m' % max(np.linalg.norm(v) for v in moved.values()))

# ---- skin textures ------------------------------------------------------------
os.environ['OPENCV_IO_ENABLE_OPENEXR'] = '1'
import cv2
TEX = os.path.join(CM, 'textures/4K')


def exr(name):
    # OpenEXR (pip OpenEXR): this OpenCV build reads no EXR. RGB -> BGR for cv2.
    import OpenEXR
    ch = OpenEXR.File(os.path.join(TEX, name)).parts[0].channels
    if 'RGB' in ch:
        im = ch['RGB'].pixels.astype(np.float32)[..., ::-1]
    else:
        im = np.dstack([next(iter(ch.values())).pixels.astype(np.float32)] * 3)
    return np.ascontiguousarray(im)


def srgb8(lin):
    a = 0.055
    c = np.clip(lin, 0, 1)
    s = np.where(c <= 0.0031308, c * 12.92, (1 + a) * np.power(c, 1 / 2.4) - a)
    return (s * 255 + 0.5).astype(np.uint8)


def raw8(x):
    return (np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)


def tile(t):
    alb = exr('Light_Skin_Color.%d.exr' % t) * (1 - SKIN_TONE) + exr('Dark_Skin_Color.%d.exr' % t) * SKIN_TONE
    rough = exr('Skin_Roughness.%d.exr' % t)[..., 1]
    h = exr('Skin_Height.%d.exr' % t)[..., 1]
    gy, gx = np.gradient(h)
    nx, ny, nz = -gx * 6.0, gy * 6.0, np.ones_like(h)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    nrm = np.dstack([nz / ln * 0.5 + 0.5, ny / ln * 0.5 + 0.5, nx / ln * 0.5 + 0.5])
    return alb, np.clip(0.5 + (rough - 0.5) * 1.25, 0, 1), nrm


def down(im, s):
    return cv2.resize(im, (s, s), interpolation=cv2.INTER_AREA)


alb, rg, nrm = tile(1001)
cv2.imwrite(os.path.join(OUT, 'man_face_bc.png'), down(srgb8(alb), 2048))
cv2.imwrite(os.path.join(OUT, 'man_face_rough.png'), down(raw8(np.dstack([rg] * 3)), 2048))
cv2.imwrite(os.path.join(OUT, 'man_face_n.png'), down(raw8(nrm), 2048))
T = 1024
at = {k: np.zeros((2 * T, 2 * T, 3), np.uint8) for k in ('bc', 'rough', 'n')}
for t, (col, row) in {1001: (0, 0), 1002: (1, 0), 1003: (0, 1), 1004: (1, 1)}.items():
    alb, rg, nrm = tile(t)
    y0, x0 = (1 - row) * T, col * T
    at['bc'][y0:y0 + T, x0:x0 + T] = down(srgb8(alb), T)
    at['rough'][y0:y0 + T, x0:x0 + T] = down(raw8(np.dstack([rg] * 3)), T)
    at['n'][y0:y0 + T, x0:x0 + T] = down(raw8(nrm), T)
for k, im in at.items():
    cv2.imwrite(os.path.join(OUT, 'man_body_%s.png' % k), im)
for f in ('vit_fabric_n.png', 'vit_iris.png', 'vit_sclera.png', 'vit_mouth.png'):
    shutil.copy(os.path.join(SRC, f), os.path.join(OUT, f))
print('skin baked, tone %.2f' % SKIN_TONE)

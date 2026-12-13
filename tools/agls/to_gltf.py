"""AGLS (UE 5.7 .uasset) animations -> one .glb on the mannequin skeleton.

Unreal is left-handed, Z up, centimetres; glTF is right-handed, Y up,
metres. Every local transform goes through the same reflection (swap Y and
Z), so the hierarchy composes exactly as in Unreal.
Usage: python3 to_gltf.py out.glb skeleton.uasset clip1.uasset [...]
"""
import json, struct, sys
import numpy as np
from upkg import read_skeleton, read_clip, bake


def pos(v):
    return [v[0] * 0.01, v[2] * 0.01, v[1] * 0.01]


def quat(q):
    x, y, z, w = q
    return [-x, -z, -y, w]


def scl(s):
    return [s[0], s[2], s[1]]


def mat(t, q, s):
    x, y, z, w = q
    n = (x * x + y * y + z * z + w * w) ** 0.5 or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4)
    m[:3, :3] = r * np.array(s)
    m[:3, 3] = t
    return m


class Glb:
    def __init__(self):
        self.bin = bytearray()
        self.views, self.accs = [], []

    def add(self, arr, typ, comp=5126, target=None, minmax=False):
        a = np.ascontiguousarray(arr, dtype=np.float32 if comp == 5126 else (np.uint16 if comp == 5123 else np.uint32))
        while len(self.bin) % 4:
            self.bin.append(0)
        off = len(self.bin)
        self.bin += a.tobytes()
        v = {'buffer': 0, 'byteOffset': off, 'byteLength': a.nbytes}
        if target:
            v['target'] = target
        self.views.append(v)
        count = a.shape[0]
        acc = {'bufferView': len(self.views) - 1, 'componentType': comp, 'count': count, 'type': typ}
        if minmax:
            acc['min'] = a.min(axis=0).tolist() if a.ndim > 1 else [float(a.min())]
            acc['max'] = a.max(axis=0).tolist() if a.ndim > 1 else [float(a.max())]
        self.accs.append(acc)
        return len(self.accs) - 1


def export(out, skel_path, clip_paths, fps=30.0):
    bones = read_skeleton(skel_path)
    g = Glb()
    nodes = [{'name': 'Armature', 'children': []}]
    base = 1
    for i, b in enumerate(bones):
        nodes.append({'name': b['name'], 'translation': pos(b['pos']), 'rotation': quat(b['rot']), 'scale': scl(b['scale'])})
    for i, b in enumerate(bones):
        if b['parent'] < 0:
            nodes[0]['children'].append(base + i)
        else:
            nodes[base + b['parent']].setdefault('children', []).append(base + i)
    # global rests -> inverse bind matrices
    glob = []
    for i, b in enumerate(bones):
        m = mat(pos(b['pos']), quat(b['rot']), scl(b['scale']))
        glob.append(m if b['parent'] < 0 else glob[b['parent']] @ m)
    ibm = np.array([np.linalg.inv(m).T.reshape(16) for m in glob], dtype=np.float32)
    ibm_acc = g.add(ibm, 'MAT4')
    # a stand-in triangle skinned to the pelvis (the importer needs a skin)
    pelvis = next(i for i, b in enumerate(bones) if b['name'] == 'pelvis')
    hp = glob[pelvis][:3, 3]
    tri = np.array([hp, hp + [0.01, 0, 0], hp + [0, 0.01, 0]], dtype=np.float32)
    p_acc = g.add(tri, 'VEC3', minmax=True, target=34962)
    j_acc = g.add(np.array([[pelvis, 0, 0, 0]] * 3), 'VEC4', comp=5123, target=34962)
    w_acc = g.add(np.array([[1, 0, 0, 0]] * 3, dtype=np.float32), 'VEC4', target=34962)
    i_acc = g.add(np.array([0, 1, 2]), 'SCALAR', comp=5123, target=34963)
    meshes = [{'name': 'Proxy', 'primitives': [{'attributes': {'POSITION': p_acc, 'JOINTS_0': j_acc, 'WEIGHTS_0': w_acc}, 'indices': i_acc}]}]
    nodes.append({'name': 'Proxy', 'mesh': 0, 'skin': 0})
    nodes[0]['children'].append(len(nodes) - 1)
    skins = [{'joints': list(range(base, base + len(bones))), 'inverseBindMatrices': ibm_acc, 'skeleton': base}]
    index = {b['name']: base + i for i, b in enumerate(bones)}
    anims = []
    report = []
    curves = {}
    for cp in clip_paths:
        try:
            clip = read_clip(cp)
        except Exception as ex:   # montages, blend spaces, aim offsets: not sequences
            report.append((cp.split('/')[-1], 'skipped: ' + type(ex).__name__))
            continue
        n, baked = bake(clip, fps)
        times = np.arange(n, dtype=np.float32) / fps
        t_acc = g.add(times, 'SCALAR', minmax=True)
        samplers, channels = [], []
        # control names match bones case-insensitively, as FNames do in UE
        # (some AGLS/ALS clips key "UpperArm_L", "Thigh_R", "Pelvis", "Head")
        lower = {k.lower(): v for k, v in index.items()}
        for name, tr in baked.items():
            node = index.get(name, lower.get(name.lower()))
            if node is None:
                continue
            for path, data, typ in (('translation', [pos(v) for v in tr['t']], 'VEC3'),
                                    ('rotation', [quat(v) for v in tr['r']], 'VEC4'),
                                    ('scale', [scl(v) for v in tr['s']], 'VEC3')):
                arr = np.array(data, dtype=np.float32)
                if path == 'scale' and np.allclose(arr, 1.0, atol=1e-4):
                    continue
                samplers.append({'input': t_acc, 'output': g.add(arr, typ), 'interpolation': 'LINEAR'})
                channels.append({'sampler': len(samplers) - 1, 'target': {'node': node, 'path': path}})
        anims.append({'name': clip['name'], 'samplers': samplers, 'channels': channels})
        # anim curves (ALS layering etc.), per frame at `fps`, for the sidecar
        if clip.get('curves'):
            from upkg import sample as _sample
            tick = clip['tick'] or (fps, 1)
            tps = tick[0] / tick[1]
            # each curve channel keys in its own tick rate (some 240000/s
            # where the bones use 30/s), so sample it in its own ticks
            def _tps(ch):
                tk = ch.get('tick') or tick
                return tk[0] / tk[1]
            curves[clip['name']] = {k: [round(_sample(ch, f / fps * _tps(ch), 0.0), 4) for f in range(n)] for k, ch in clip['curves'].items()}
        report.append((clip['name'], '%d frames' % n))
    doc = {'asset': {'version': '2.0', 'generator': 'agls uasset reader'}, 'scene': 0,
           'scenes': [{'nodes': [0]}], 'nodes': nodes, 'meshes': meshes, 'skins': skins,
           'animations': anims, 'accessors': g.accs, 'bufferViews': g.views,
           'buffers': [{'byteLength': len(g.bin)}]}
    js = json.dumps(doc, separators=(',', ':')).encode()
    while len(js) % 4:
        js += b' '
    while len(g.bin) % 4:
        g.bin.append(0)
    with open(out, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(g.bin)))
        f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack('<II', len(g.bin), 0x004E4942)); f.write(g.bin)
    # the clips' anim curves (ALS layering, BasePose_*, Enable_*) beside the glb
    with open(out[:-4] + '_curves.json', 'w') as f:
        json.dump(curves, f, separators=(',', ':'))
    return report


if __name__ == '__main__':
    rep = export(sys.argv[1], sys.argv[2], sys.argv[3:])
    for r in rep:
        print(*r)

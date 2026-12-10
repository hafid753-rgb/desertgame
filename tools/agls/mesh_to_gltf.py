"""An AGLS weapon (SkeletalMesh, LOD 0) -> .glb, one material per colour mask
of its M_Rifle_VertexColor material (the masks are the vertex colours).
Usage: python3 mesh_to_gltf.py out.glb mesh.uasset material.uasset"""
import json, struct, sys
import numpy as np
from upkg import Package, Reader, read_tags, read_skeletal_mesh
from to_gltf import Glb


def material_params(path):
    p = Package(path)
    e = [e for e in p.exports if p.class_name(e) == 'MaterialInstanceConstant'][0]
    r = Reader(p.d, e['offset'])
    tags = read_tags(p, r, e['offset'] + e['size'])
    out = {}
    for tagname, fmt in (('VectorParameterValues', '<4f'), ('ScalarParameterValues', '<f')):
        t = [t for t in tags if t['name'] == tagname]
        if not t:
            continue
        r = Reader(p.d, t[0]['start'])
        for _ in range(r.i32()):
            name, val = None, None
            for x in read_tags(p, r, None, top=False):
                if x['name'] == 'ParameterInfo':
                    for s in read_tags(p, Reader(p.d, x['start']), None, top=False):
                        if s['name'] == 'Name':
                            name = p.fname(Reader(p.d, s['start']))
                if x['name'] == 'ParameterValue':
                    val = struct.unpack_from(fmt, p.d, x['start'])
            out[name] = val if len(val) > 1 else val[0]
    return out


MASKS = {(0, 0, 0): 'C', (255, 0, 0): 'R', (0, 255, 0): 'G', (0, 0, 255): 'B', (255, 255, 255): 'W'}


def export(out, mesh_path, mat_path):
    verts, idx = read_skeletal_mesh(mesh_path)
    prm = material_params(mat_path)
    metal_rgb = prm.get('Metalic_R_G_B', (0, 0.5, 0.7, 1))
    g = Glb()
    groups = {}
    for t in range(0, len(idx), 3):
        tri = idx[t:t + 3]
        key = MASKS.get(tuple(verts[tri[0]]['color'][:3]), 'C')
        groups.setdefault(key, []).append(tri)
    pos = np.array([[v['pos'][0] * 0.01, v['pos'][2] * 0.01, v['pos'][1] * 0.01] for v in verts], dtype=np.float32)
    nrm = np.array([[v['normal'][0], v['normal'][2], v['normal'][1]] for v in verts], dtype=np.float32)
    pa = g.add(pos, 'VEC3', minmax=True, target=34962)
    na = g.add(nrm, 'VEC3', target=34962)
    mats, prims = [], []
    for key, tris in sorted(groups.items()):
        col = prm.get(key + '_Channel', (0.2, 0.2, 0.2, 1.0))
        metal = {'R': metal_rgb[0], 'G': metal_rgb[1], 'B': metal_rgb[2]}.get(key, prm.get('Metalic_' + key, 0.5))
        rough = prm.get('Roughness_' + key, 0.5)
        mats.append({'name': 'AK47_' + key, 'pbrMetallicRoughness': {'baseColorFactor': list(col[:3]) + [1.0],
                     'metallicFactor': float(metal), 'roughnessFactor': float(rough)}})
        # the axis swap mirrors: reverse each triangle's winding
        ia = g.add(np.array([[a, c, b] for a, b, c in tris], dtype=np.uint32).reshape(-1), 'SCALAR', comp=5125, target=34963)
        prims.append({'attributes': {'POSITION': pa, 'NORMAL': na}, 'indices': ia, 'material': len(mats) - 1})
    doc = {'asset': {'version': '2.0', 'generator': 'agls uasset reader'}, 'scene': 0, 'scenes': [{'nodes': [0]}],
           'nodes': [{'name': 'AK47', 'mesh': 0}], 'meshes': [{'name': 'AK47', 'primitives': prims}], 'materials': mats,
           'accessors': g.accs, 'bufferViews': g.views, 'buffers': [{'byteLength': len(g.bin)}]}
    js = json.dumps(doc, separators=(',', ':')).encode()
    while len(js) % 4:
        js += b' '
    while len(g.bin) % 4:
        g.bin.append(0)
    with open(out, 'wb') as f:
        f.write(struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(g.bin)))
        f.write(struct.pack('<II', len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack('<II', len(g.bin), 0x004E4942)); f.write(g.bin)
    return len(verts), len(idx) // 3, {k: len(v) for k, v in groups.items()}


if __name__ == '__main__':
    print(export(sys.argv[1], sys.argv[2], sys.argv[3]))

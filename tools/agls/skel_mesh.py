"""Every section of an editor SkeletalMesh's LOD 0 (the legacy LODModel, stored
uncompressed): positions, normals, uvs, mask colours, bone ids and weights, the
triangles and each section's material slot. Two vertex layouts exist: 136 bytes
(UE 5.1+, 16-bit weights) and 124 (UE 5.0, 8-bit weights).
Usage: python3 skel_mesh.py mesh.uasset   (prints what is in it)"""
import math, os, struct, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from upkg import Package


def _dtype(size):
    w = '<u2' if size == 136 else 'u1'
    return np.dtype([('pos', '<f4', 3), ('tx', '<f4', 3), ('ty', '<f4', 3), ('tz', '<f4', 4), ('uv', '<f4', (4, 2)),
                     ('color', 'u1', 4), ('bones', '<u2', 12), ('weights', w, 12)])


def _arrays(d, o, end, size):
    """(offset of the count, count) of each soft vertex array in the export."""
    def ok(q):
        if q + size > end:
            return False
        x = struct.unpack_from('<3f', d, q)
        z = struct.unpack_from('<4f', d, q + 36)
        return all(abs(v) < 5000 for v in x) and abs(math.sqrt(z[0] ** 2 + z[1] ** 2 + z[2] ** 2) - 1) < 0.02 and abs(abs(z[3]) - 1) < 0.02
    out, pos = [], o
    while pos < end - 8:
        n = struct.unpack_from('<i', d, pos)[0]
        if 3 <= n < 3000000 and pos + 4 + n * size <= end and ok(pos + 4) and ok(pos + 4 + (n - 1) * size) and ok(pos + 4 + (n // 2) * size):
            out.append((pos, n))
            pos += 4 + n * size
            continue
        pos += 1
    return out


def read(path, lod=0):
    """[{verts (structured array, bones already mapped to the mesh's bone ids), tris (k, 3), material}]"""
    p = Package(path)
    e = [e for e in p.exports if p.class_name(e) == 'SkeletalMesh'][0]
    d, o, end = p.d, e['offset'], e['offset'] + e['size']
    for size in (136, 124):
        arr = _arrays(d, o, end, size)
        if arr:
            break
    assert arr, 'no vertex array'
    secs = []
    for pos, n in arr:
        v = np.frombuffer(d, _dtype(size), n, pos + 4)
        q = pos + 4 + n * size
        # after the vertices: bUse16BitBoneIndex, BoneMap (uint16 array), NumVertices
        bone_map = None
        for skip in (4, 0, 1, 2, 3, 5, 8):
            c = struct.unpack_from('<i', d, q + skip)[0]
            if 0 < c < 2000 and struct.unpack_from('<i', d, q + skip + 4 + 2 * c)[0] == n:
                bone_map = np.frombuffer(d, '<u2', c, q + skip + 4)
                break
        secs.append({'pos': pos, 'n': n, 'v': v, 'map': bone_map})
    # the header before the vertices holds BaseIndex, NumTriangles and
    # BaseVertexIndex at fixed distances: sections of one LOD count up
    base_v, lods, cur, total = 0, [], [], 0
    for s in secs:
        bv = struct.unpack_from('<I', d, s['pos'] - 4)[0]
        if bv == 0 and cur:
            lods.append(cur)
            cur = []
        s['base'] = bv
        cur.append(s)
    lods.append(cur)
    L = lods[lod]
    # MaterialIndex u16, BaseIndex u32, NumTriangles u32: find the distance that makes them consistent
    best = None
    for back in range(14, 60):
        acc, good, rows = 0, True, []
        for s in L:
            m, bi, nt = struct.unpack_from('<HII', d, s['pos'] - back)
            if bi != acc or not s['n'] * 0.3 < nt < 4000000 or m > 64:
                good = False
                break
            rows.append((m, bi, nt))
            acc += 3 * nt
        if good:
            best = rows
            break
    if not best and len(L) == 1:       # (one section: the largest index array that uses its vertices)
        from upkg import read_skeletal_mesh
        best = [(0, 0, len(read_skeletal_mesh(path)[1]) // 3)]
    assert best, 'no section headers'
    nv, ni = sum(s['n'] for s in L), sum(3 * r[2] for r in best)
    # the LOD's index buffer: a uint32 array of ni after its last section
    q = L[-1]['pos'] + 4 + L[-1]['n'] * size
    idx = None
    while q < end - 4 - 4 * ni:
        if struct.unpack_from('<i', d, q)[0] == ni:
            a = np.frombuffer(d, '<u4', ni, q + 4)
            if nv * 0.9 < a.max() < nv:
                idx = a
                break
        q += 1
    if idx is None and len(L) == 1:
        from upkg import read_skeletal_mesh
        idx = np.array(read_skeletal_mesh(path)[1], np.uint32); best = [(0, 0, len(idx) // 3)]
    assert idx is not None, 'no index buffer'
    out = []
    for s, (m, bi, nt) in zip(L, best):
        v = s['v'].copy()
        if s['map'] is not None:
            v['bones'] = s['map'][np.minimum(v['bones'], len(s['map']) - 1)]
        out.append({'verts': v, 'tris': (idx[bi:bi + 3 * nt] - s['base']).reshape(-1, 3), 'material': m})
    return out, p


if __name__ == '__main__':
    for f in sys.argv[1:]:
        S, p = read(f)
        print(os.path.basename(f))
        for s in S:
            v = s['verts']
            print('  slot %d: %d verts, %d tris, min %s max %s, bones %d, colours %s' % (
                s['material'], len(v), len(s['tris']), v['pos'].min(0).round(1), v['pos'].max(0).round(1), len(np.unique(v['bones'])),
                np.unique(v['color'].reshape(-1, 4), axis=0)[:6].tolist()))

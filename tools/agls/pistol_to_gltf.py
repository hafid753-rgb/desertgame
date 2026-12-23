"""AGLS's pistols -> pistol_<name>.glb: one node per moving part (Body, Slide,
Hammer, Trigger, Magazine), one material per colour mask, and the gun's own
shot and reload clips as pistol_clips.json (part -> 30 fps offsets in metres and
quaternions, relative to the part's rest). The barrel runs along +Z, +Y is up.
Usage: python3 pistol_to_gltf.py <AGLS root>"""
import json, os, struct, sys
import numpy as np
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import skel_mesh
from mesh_to_gltf import material_params, MASKS
from to_gltf import Glb, pos, quat
from upkg import Package, Reader, read_clip, bake
ROOT = sys.argv[1] + '/Content/AdvancedLocomotionV4/Props/'
OUT = os.path.join(here, '../../game/art/third_party/agls/')
PART = {'slideA': 'Slide', 'slideB': 'Slide', 'SightEnd': 'Slide', 'SightStart': 'Slide', 'SaferTop': 'Slide', 'hammer': 'Hammer', 'trigger': 'Trigger', 'magazine': 'Magazine', 'MagBullet': 'Magazine'}
MASKS = dict(MASKS); MASKS.update({(255, 255, 0): 'Y', (255, 0, 255): 'M', (0, 255, 255): 'BR'})
GUNS = {'m9': ('Meshes/Pistol/Pistol_M9', 'Materials/Rifles/M_Pistol_VertexColor_M9'), 'deagle': ('Meshes/Pistol/Pistol_Desert_Eagle', 'Materials/Rifles/M_Pistol_VertexColor_DesertEagle')}


def refskel(p):
    e = [e for e in p.exports if p.class_name(e) == 'SkeletalMesh'][0]; d = p.d; o, end = e['offset'], e['offset'] + e['size']
    for q in range(o, end - 64):
        n = struct.unpack_from('<i', d, q)[0]
        if not 1 < n < 200:
            continue
        r = Reader(d, q + 4); names = []
        try:
            for k in range(n):
                a, num = struct.unpack_from('<ii', d, r.p)
                if not 0 <= a < len(p.names) or not 0 <= num < 200:
                    raise ValueError
                nm = p.fname(r); par = r.i32()
                if par >= k or par < -1:
                    raise ValueError
                r.fstring(); names.append((nm, par))
            if r.i32() != n:
                raise ValueError
            T = []
            for k in range(n):
                T.append(struct.unpack_from('<10d', d, r.p)); r.p += 80
            if all(abs(sum(x * x for x in v[:4]) - 1) < 1e-2 for v in T):
                return names, T
        except Exception:
            continue
    raise ValueError('no reference skeleton')


swap = lambda v: np.stack([v[:, 0] * 0.01, v[:, 2] * 0.01, v[:, 1] * 0.01], 1)
for name, (mesh, mat) in GUNS.items():
    S, p = skel_mesh.read(ROOT + mesh + '.uasset'); bones, rest = refskel(p); prm = material_params(ROOT + mat + '.uasset')
    print(name, {k: (np.round(v, 3).tolist() if not np.isscalar(v) else round(v, 3)) for k, v in prm.items()})
    glob_t = []
    for k, (b, par) in enumerate(bones):            # rest positions (no rotations to speak of on these skeletons)
        t = np.array(rest[k][4:7]); glob_t.append(t if par < 0 else glob_t[par] + t)
    piv = {}
    for k, (b, par) in enumerate(bones):
        if b in ('slideA', 'hammer', 'trigger', 'magazine'):
            piv[PART[b]] = np.array([glob_t[k][0], glob_t[k][2], glob_t[k][1]]) * 0.01
    g = Glb(); parts = {}
    for s in S:
        v, T = s['verts'], s['tris']; dom = v['bones'][np.arange(len(v)), v['weights'].argmax(1)]
        for t in T:
            b = bones[dom[t[0]]][0]; c = v['color'][t[0]]; key = MASKS.get((int(c[2]), int(c[1]), int(c[0])), 'C')
            parts.setdefault(PART.get(b, 'Body'), {}).setdefault(key, []).append((id(s), t))
        s['P'], s['N'] = swap(v['pos']), np.stack([v['tz'][:, 0], v['tz'][:, 2], v['tz'][:, 1]], 1)
    by = {id(s): s for s in S}; mats, meshes, nodes = [], [], [{'name': name, 'children': []}]
    metal = prm.get('Metalic_R_G_B', (0, 0.5, 0.7, 1))
    for part, groups in parts.items():
        c0 = piv.get(part, np.zeros(3)); prims = []
        for key, tris in groups.items():
            Q = np.vstack([by[i]['P'][t] for i, t in tris]) - c0; N = np.vstack([by[i]['N'][t] for i, t in tris]); idx = np.arange(len(Q)).reshape(-1, 3)[:, [0, 2, 1]]
            u, inv = np.unique(np.hstack([np.round(Q, 6), np.round(N, 3)]).astype(np.float32), axis=0, return_inverse=True); idx = inv.reshape(-1)[idx]
            nm = '%s_%s' % (name, key)
            if nm not in mats:
                mats.append(nm)
            prims.append({'attributes': {'POSITION': g.add(u[:, :3], 'VEC3', minmax=True, target=34962), 'NORMAL': g.add(u[:, 3:] / np.maximum(np.linalg.norm(u[:, 3:], axis=1, keepdims=True), 1e-6), 'VEC3', target=34962)}, 'indices': g.add(idx.astype(np.uint32).reshape(-1), 'SCALAR', comp=5125, target=34963), 'material': mats.index(nm)})
        meshes.append({'name': part, 'primitives': prims}); nodes[0]['children'].append(len(nodes)); nodes.append({'name': part, 'mesh': len(meshes) - 1, 'translation': [float(x) for x in c0]})
    # the muzzle: the end of the barrel, on its axis
    m = [k for k, (b, _) in enumerate(bones) if b == 'muzzle'][0]; allv = np.vstack([s['P'][s['verts']['bones'][np.arange(len(s['verts'])), s['verts']['weights'].argmax(1)] == m] for s in S]); tip = [0.0, float((allv[:, 1].min() + allv[:, 1].max()) / 2), float(allv[:, 2].max())]
    nodes[0]['children'].append(len(nodes)); nodes.append({'name': 'Muzzle', 'translation': tip})
    M = []
    for nm in mats:
        k = nm.split('_')[1]; two = {'Y': ('RG', 0), 'BR': ('GB', 1), 'M': ('RB', 2)}.get(k); col = prm.get((two[0] if two else k) + '_Channel', prm.get('C_Channel', (0.05, 0.05, 0.05, 1)))
        mt = prm.get('Metalic_RG_GB_RB', (0.7,) * 4)[two[1]] if two else {'R': metal[0], 'G': metal[1], 'B': metal[2]}.get(k, prm.get('Metalic_' + k, 0.6)); r3 = prm.get('Roughness_R_G_B'); ro = prm.get('Roughness_RG_GB_RB', (0.4,) * 4)[two[1]] if two else (r3['RGB'.index(k)] if r3 and k in 'RGB' else prm.get('Roughness_' + k, 0.42))
        M.append({'name': nm, 'pbrMetallicRoughness': {'baseColorFactor': [float(x) for x in col[:3]] + [1.0], 'metallicFactor': float(mt), 'roughnessFactor': float(ro)}})
    doc = {'asset': {'version': '2.0'}, 'scene': 0, 'scenes': [{'nodes': [0]}], 'nodes': nodes, 'meshes': meshes, 'materials': M, 'accessors': g.accs, 'bufferViews': g.views, 'buffers': [{'byteLength': len(g.bin)}]}
    js = json.dumps(doc, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4); b = bytes(g.bin) + b'\0' * (-len(g.bin) % 4)
    open(OUT + 'pistol_%s.glb' % name, 'wb').write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(b)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(b), 0x004E4942) + b)
    print(name, {k: sum(len(t) for t in v.values()) for k, v in parts.items()}, 'pivots', {k: v.round(3).tolist() for k, v in piv.items()}, 'muzzle', np.round(tip, 3).tolist())

clips = {}
want = {'m9_shot': 'Pistol_Anim_Shot_M9', 'deagle_shot': 'Pistol_Anim_Shot_Desert_Eagle', 'm9_reload': 'Pistol_Anim_Reloading_2H_M9_NoDropMag', 'm9_reload_empty': 'Pistol_Anim_Reloading_2H_M9', 'deagle_reload': 'Pistol_Anim_Reloading_2H_DesertDeagle_NoDropMag'}
import glob


def qm(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return np.array([aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx, aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz])


def rot(q, v):
    u = np.array(q[:3]); return v + 2 * np.cross(u, np.cross(u, v) + q[3] * v)


inv = lambda q: np.array([-q[0], -q[1], -q[2], q[3]])
for k, f in want.items():
    q = glob.glob(ROOT + '**/' + f + '.uasset', recursive=True)
    if not q:
        print('no', f); continue
    S, p = skel_mesh.read(ROOT + GUNS[k.split('_')[0]][0] + '.uasset'); bones, rest = refskel(p); ids = {b: i for i, (b, _) in enumerate(bones)}
    n, B = bake(read_clip(q[0])); B = {{x.lower(): x for x in ids}.get(b.lower(), b): c for b, c in B.items()}; clips[k] = {'frames': n, 'parts': {}}

    def glob_at(b, fr):                              # component space (rest where the clip has no track)
        i = ids[b]; loc = (np.array(B[b]['t'][min(fr, len(B[b]['t']) - 1)]), np.array(B[b]['r'][min(fr, len(B[b]['r']) - 1)])) if b in B and fr >= 0 else (np.array(rest[i][4:7]), np.array(rest[i][:4]))
        if bones[i][1] < 0:
            return loc
        pt, pq = glob_at(bones[bones[i][1]][0], fr); return pt + rot(pq, loc[0]), qm(pq, loc[1])
    def in_gun(b, fr):                               # against the gun's body (the reload clips carry the whole gun in the hands)
        (t, r), (t1, r1) = glob_at(b, fr), glob_at('Body', fr); (tb, rb), i1 = glob_at('Body', -1), inv(r1)
        return tb + rot(rb, rot(i1, t - t1)), qm(rb, qm(i1, r))
    for b in ('slideA', 'hammer', 'trigger', 'magazine'):
        t0, r0 = glob_at(b, -1); T, R = [], []
        for fr in range(n):
            t, r = in_gun(b, fr); r = qm(r, inv(r0)); T.append((t - t0)[[0, 2, 1]] * 0.01); r = r / np.linalg.norm(r); R.append([-r[0], -r[2], -r[1], r[3]])
        T, R = np.array(T), np.array(R); mv = np.linalg.norm(T, axis=1).max() * 100; ang = np.degrees(2 * np.arccos(np.clip(np.abs(R[:, 3]), 0, 1))).max()
        if mv > 0.05 or ang > 1:
            clips[k]['parts'][PART[b]] = {'t': np.round(T, 5).tolist(), 'r': np.round(R, 5).tolist()}
            far = np.where(np.linalg.norm(T, axis=1) > 0.004)[0]; print(k, PART[b], 'moves %.1f cm, turns %.0f deg' % (mv, ang), 'away in frames', (int(far[0]), int(far[-1])) if len(far) else '-')
    print(k, n, 'frames')
json.dump(clips, open(OUT + 'pistol_clips.json', 'w'), separators=(',', ':'))

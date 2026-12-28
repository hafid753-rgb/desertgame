"""The whole Sheraton as ONE file that needs nothing else: building, conference
centre, land, pool garden, plants and furniture, with ordinary materials and
all pictures inside (glTF 2.0 binary, .glb). It opens in Blender, in a
browser and in Godot (tried in all three) without the game; Unity and Unreal
read the same format.

It is made from what the game itself loads (game/shooter/town/landmarks/
sheraton/near_*.ruin and both_ground.ruin, the garden's models), so the two
are the same building. What the game's shaders paint while it runs (weathered
plaster, paving, rooms behind the panes, sand) is painted into pictures here:
standalone_textures.py.

Metres, +Y up. The front looks along +Z; the origin is the front's west end of
wing A at the ground floor's level (U = V = h = 0 of sheraton_plan.py, X = U,
Z = -V).

Usage: python3 standalone.py [out.glb]     (needs numpy opencv-python shapely scipy zstandard embreex)
Writes standalone/sheraton/Sheraton_Nouakchott.glb and, beside it, contents.json."""
import glob
import json
import os
import struct
import sys

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.normpath(os.path.join(here, '../..'))
sys.path.insert(0, here)
sys.path.insert(0, os.path.join(here, '../ruins'))
import standalone_textures as tx  # noqa: E402
from lods import KINDS, read  # noqa: E402
from sheraton_plan import SITE  # noqa: E402

HOTEL = os.path.join(root, 'game/shooter/town/landmarks/sheraton')
MODELS = os.path.join(root, 'game/art/third_party/polyhaven')
PARTS = [('near_a', 'Building', 'Wing A, main front, three towers'), ('near_b', 'Building', 'Wing B, street side and stair tower'),
         ('near_f', 'Building', 'Low front: portico, terraces, gate'), ('near_g', 'Building', 'Garden side: arcades and terraces'),
         ('near_c', 'Building', 'Conference centre'), ('near_d', 'Grounds', 'Forecourt: railings, signs, shade sails'),
         ('near_e', 'Grounds', 'Pool garden: glass balustrades, bar'), ('both_ground', 'Grounds', 'Land: drives, paving, beds, pool')]
GROUND = {0: 'Stamped stone', 1: 'Large slabs', 2: 'Asphalt', 3: 'Dry lawn', 4: 'Bed earth', 5: 'Pale kerb stone', 6: 'Pool mosaic', 7: 'Road paint', 8: 'Cement', 9: 'Sand', 10: 'Terrace tiles'}
# the paints of mouldings, wood and metal, by their linear colour: the nearest name is taken
PAINT = [('White render', (0.67, 0.60, 0.48)), ('Dark wood slats', (0.11, 0.073, 0.045)), ('Wood', (0.09, 0.053, 0.028)), ('Taupe metal, front', (0.147, 0.10, 0.066)),
         ('Pale taupe metal, garden', (0.27, 0.20, 0.13)), ('Cornice ochre', (0.47, 0.33, 0.16)), ('Cream stone', (0.60, 0.52, 0.38)), ('Sandstone', (0.48, 0.39, 0.25)),
         ('Bronze', (0.107, 0.057, 0.027)), ('Black metal', (0.012, 0.01, 0.009)), ('Dark letters', (0.02, 0.018, 0.016)), ('Shade sail blue', (0.017, 0.055, 0.17)),
         ('Grey metal', (0.20, 0.19, 0.165)), ('Light wood', (0.19, 0.12, 0.06)), ('Barrier red', (0.40, 0.03, 0.02)), ('Lamp glass', (0.62, 0.62, 0.55))]
STREET = [('Kerb red', (0.233, 0.017, 0.010)), ('Kerb white', (0.538, 0.492, 0.406)), ('White posts', (0.604, 0.562, 0.448)), ('Fence green', (0.012, 0.043, 0.015)), ('Steel wire', (0.073, 0.068, 0.059)), ('Lamp post black', (0.004, 0.004, 0.004))]      # the street wall's own
THINGS = [('Palms and trees', ('fanpalm', 'banana', 'sapling')), ('Shrubs and grasses', ('shrubcard', 'tuftgrass', 'agave')), ('Bougainvillea', ('bougain',)),
          ('Pool furniture', ('lounger', 'parasol', 'table', 'rope', 'stool', 'towel', 'bench')), ('Lamps and signs', ('bollard', 'garden', 'mast', 'spot', 'totem')), ('Pots and rubble', ('pot', 'heap'))]


def plan(P):
    """World places in the file's own axes: X = U, Y = height over the ground floor, Z = -V."""
    d = np.asarray(P, float).reshape(-1, 3) - SITE.o
    return np.stack([d[:, 0] * SITE.c - d[:, 2] * SITE.s, d[:, 1], d[:, 0] * SITE.s + d[:, 2] * SITE.c], 1)


TURN = np.array([[SITE.c, 0, -SITE.s], [0, 1, 0], [SITE.s, 0, SITE.c]])


EVEN = 0.97                                                    # the corners' colour where nothing is told there; the paint makes up for it


class Glb:
    """Writes one binary glTF: accessors, pictures, materials, nodes."""

    def __init__(self):
        self.bin, self.j = bytearray(), dict(asset={}, scene=0, scenes=[], nodes=[], meshes=[], materials=[], textures=[], images=[], samplers=[dict(magFilter=9729, minFilter=9987, wrapS=10497, wrapT=10497), dict(magFilter=9729, minFilter=9987, wrapS=33071, wrapT=33071)], accessors=[], bufferViews=[])
        self.mat, self.tex = {}, {}

    def view(self, b, target=None):
        self.bin += b'\0' * (-len(self.bin) % 4)
        v = dict(buffer=0, byteOffset=len(self.bin), byteLength=len(b))
        if target:
            v['target'] = target
        self.bin += b
        self.j['bufferViews'].append(v)
        return len(self.j['bufferViews']) - 1

    def acc(self, a, typ, comp=5126, target=34962, norm=False, box=False):
        a = np.ascontiguousarray(a, {5126: '<f4', 5125: '<u4', 5123: '<u2', 5121: 'u1'}[comp])
        d = dict(bufferView=self.view(a.tobytes(), target), componentType=comp, count=len(a), type=typ)
        if norm:
            d['normalized'] = True
        if box:
            d['min'], d['max'] = [float(x) for x in a.min(0)], [float(x) for x in a.max(0)]
        self.j['accessors'].append(d)
        return len(self.j['accessors']) - 1

    def picture(self, name, data, clamp=False):
        """`data`: a finished JPEG or PNG."""
        key = (name, clamp)
        if key not in self.tex:
            self.j['images'].append(dict(name=name, mimeType='image/png' if data[:4] == b'\x89PNG' else 'image/jpeg', bufferView=self.view(data)))
            self.j['textures'].append(dict(name=name, sampler=int(clamp), source=len(self.j['images']) - 1))
            self.tex[key] = len(self.j['textures']) - 1
        return self.tex[key]

    def material(self, name, base=(1, 1, 1, 1), rough=0.9, metal=0.0, look=None, clamp=False, both=False, mode=None, cut=None, glow=None):
        """`look`: pictures by name from standalone_textures (diff, nor, orm)."""
        if name in self.mat:
            return self.mat[name]
        p = dict(baseColorFactor=[round(float(min(max(x, 0.0), 1.0)), 5) for x in (*base, 1.0)[:4]], metallicFactor=metal, roughnessFactor=round(float(rough), 3))
        m = dict(name=name, pbrMetallicRoughness=p)
        for k, v in (look or {}).items():
            if k == 'scale' or v is None:
                continue
            t = dict(index=self.picture(*v, clamp))
            if k == 'diff':
                p['baseColorTexture'] = t
            elif k == 'nor':
                m['normalTexture'] = dict(t, scale=(look or {}).get('scale', 1.0))
            elif k == 'orm':
                p['metallicRoughnessTexture'] = t
                p['roughnessFactor'] = 1.0
        if both:
            m['doubleSided'] = True
        if mode:
            m['alphaMode'] = mode
            if mode == 'MASK':
                m['alphaCutoff'] = cut or 0.5
        if glow:
            m['emissiveFactor'] = list(glow)
        self.j['materials'].append(m)
        self.mat[name] = len(self.j['materials']) - 1
        return self.mat[name]

    def piece(self, mat, P, N, T, UV=None, C=None):
        """One primitive; triangles counter-clockwise. C: linear colour (n x 3 or 4), left out if it is white."""
        T, P = np.asarray(T), np.asarray(P, float)
        T = T[np.linalg.norm(np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), axis=1) > 1e-9]                # (none without an area)
        used, inv = np.unique(T.reshape(-1), return_inverse=True)
        P, N = P[used], np.asarray(N, float)[used]
        l = np.linalg.norm(N, axis=1, keepdims=True)
        N = np.where(l > 1e-6, N / np.maximum(l, 1e-9), [[0.0, 1.0, 0.0]])
        # corners that are the same in all that is told here become one (the game's differ in their place in the lamps' light)
        row = np.concatenate([np.round(P, 4), np.round(N, 3)] + [np.round(np.asarray(x, float)[used], 4) for x in (UV, C) if x is not None], 1)
        _, one, same = np.unique(row, axis=0, return_index=True, return_inverse=True)
        used, P, N, inv = used[one], P[one], N[one], same.reshape(-1)[inv.reshape(-1)]
        a = dict(POSITION=self.acc(P, 'VEC3', box=True), NORMAL=self.acc(N, 'VEC3'))
        if UV is not None:
            UV = np.asarray(UV, float)[used]
            a['TEXCOORD_0'] = self.acc(UV, 'VEC2')
            if 'normalTexture' in self.j['materials'][mat]:
                a['TANGENT'] = self.acc(tangents(P, N, UV, inv.reshape(-1, 3)), 'VEC4')
        if 'TEXCOORD_0' in a and (C is None or np.abs(np.asarray(C)[used] - 1).max() <= 0.004):         # (Godot's mobile renderer loses the sun on textured surfaces that have none)
            C = np.full((used.max() + 1, 3), EVEN)
        if C is not None and np.abs(np.asarray(C) - 1).max() > 0.004:
            c = np.asarray(C, float)[used]
            if c.shape[1] == 3:
                c = np.concatenate([c, np.ones((len(c), 1))], 1)
            a['COLOR_0'] = self.acc(np.clip(np.round(c * 65535), 0, 65535), 'VEC4', 5123, norm=True)
        big = len(used) > 65535
        return dict(attributes=a, indices=self.acc(inv.reshape(-1, 1), 'SCALAR', 5125 if big else 5123, 34963), material=mat)

    def mesh(self, name, pieces):
        self.j['meshes'].append(dict(name=name, primitives=pieces))
        return len(self.j['meshes']) - 1

    def node(self, name, parent=None, **k):
        self.j['nodes'].append(dict(name=name, **k))
        i = len(self.j['nodes']) - 1
        if parent is not None:
            self.j['nodes'][parent].setdefault('children', []).append(i)
        return i

    def for_godot(self):
        """Godot (4.7) lets a material use its corners' colours only if somewhere an earlier part of the same mesh
        has colours too: where that is never so, the last triangle becomes a second part of the same material."""
        often = {}
        for n in self.j['nodes']:
            often[n.get('mesh')] = often.get(n.get('mesh'), 0) + 1
        for m in range(len(self.j['materials'])):
            at, seen = [], False
            for i, q in enumerate(self.j['meshes']):
                before = False
                for k, p in enumerate(q['primitives']):
                    if p['material'] == m and 'COLOR_0' in p['attributes']:
                        at.append((often.get(i, 0), i, k))
                        seen |= before
                    before |= 'COLOR_0' in p['attributes']
            if at and not seen:
                _, i, k = min(at)
                p = self.j['meshes'][i]['primitives'][k]
                a = self.j['accessors'][p['indices']]
                a['count'] -= 3
                self.j['accessors'].append(dict(a, count=3, byteOffset=a['count'] * (4 if a['componentType'] == 5125 else 2)))
                self.j['meshes'][i]['primitives'].append(dict(p, indices=len(self.j['accessors']) - 1))

    def save(self, path):
        self.bin += b'\0' * (-len(self.bin) % 4)
        self.j['buffers'] = [dict(byteLength=len(self.bin))]
        j = json.dumps(self.j, separators=(',', ':'), ensure_ascii=False).encode()
        j += b' ' * (-len(j) % 4)
        with open(path, 'wb') as f:
            f.write(b'glTF' + struct.pack('<II', 2, 28 + len(j) + len(self.bin)))
            f.write(struct.pack('<I', len(j)) + b'JSON' + j + struct.pack('<I', len(self.bin)) + b'BIN\0' + self.bin)
        return os.path.getsize(path)


def tangents(P, N, UV, T):
    """Which way each picture's right-hand side runs on the surface; w tells whether it is laid on mirrored."""
    e1, e2, d1, d2 = P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]], UV[T[:, 1]] - UV[T[:, 0]], UV[T[:, 2]] - UV[T[:, 0]]
    det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]
    s = np.where(det < 0, -1.0, 1.0)[:, None]                                          # (the area stays in as the weight)
    right, down = (e1 * d2[:, 1:] - e2 * d1[:, 1:]) * s, (e2 * d1[:, :1] - e1 * d2[:, :1]) * s
    t, b = np.zeros_like(P), np.zeros_like(P)
    for k in range(3):
        np.add.at(t, T[:, k], right)
        np.add.at(b, T[:, k], down)
    t = t - N * (t * N).sum(1, keepdims=True)
    l = np.linalg.norm(t, axis=1, keepdims=True)
    spare = np.cross(N, np.where(np.abs(N[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]))
    t = np.where(l > 1e-9, t / np.maximum(l, 1e-12), spare / np.maximum(np.linalg.norm(spare, axis=1, keepdims=True), 1e-9))
    return np.concatenate([t, np.where((np.cross(N, t) * -b).sum(1, keepdims=True) < 0, -1.0, 1.0)], 1)


# -- the building's surfaces ----------------------------------------------------------------------------
def surfaces(path):
    head, raw = read(path)
    out = {}
    for s in head['surfaces']:
        a = {k: np.frombuffer(raw, t, count=s[k][1] // np.dtype(t).itemsize, offset=s[k][0]).reshape(-1, w)[:s['nv']] for k, t, w in KINDS}
        a['T'] = np.frombuffer(raw, '<i4', count=s['T'][1] // 4, offset=s['T'][0]).reshape(-1, 3)[:, [0, 2, 1]]        # (Godot's front runs clockwise)
        a['P'], a['N'] = plan(a['P']), a['N'].astype(float) @ TURN.T
        a['UV'], a['C'], a['M'] = a['UV'].astype(float), a['C'].astype(float), a['M'].astype(int)
        out[s['name']] = a
    return head, out


def cut(a, field, at):
    """Splits triangles where a number given per corner passes `at`."""
    keys = [k for k in a if k != 'T']
    v = {k: [a[k]] for k in keys}
    T, f = a['T'], field - at
    s = f[T] > 0
    n = s.sum(1)
    keep = [T[(n == 0) | (n == 3)]]
    m = (n == 1) | (n == 2)
    t = T[m]
    if len(t):
        lone = np.where(n[m] == 1, s[m].argmax(1), (~s[m]).argmax(1))                  # the corner alone on its side
        i = np.arange(len(t))
        A, B, C = t[i, lone], t[i, (lone + 1) % 3], t[i, (lone + 2) % 3]
        new = []
        base = len(field)
        for q in (B, C):
            w = (f[A] / (f[A] - f[q]))[:, None]
            for k in keys:
                x = a[k][A] * (1 - w) + a[k][q] * w
                v[k].append(x if k != 'M' else a[k][A])
            new.append(np.arange(base, base + len(t)))
            base += len(t)
        AB, AC = new
        keep += [np.stack([A, AB, AC], 1), np.stack([AB, B, C], 1), np.stack([AB, C, AC], 1)]
    r = {k: np.concatenate(v[k]) for k in keys}
    r['T'] = np.concatenate(keep)
    return r


def name_of(c, rough, paints):
    if rough > 0.985:
        return 'Shade sail blue'
    c = np.asarray(c[:3], float)
    d = [np.abs(np.sqrt(c) - np.sqrt(np.array(q))).max() for _, q in paints]
    return paints[int(np.argmin(d))][0]


def groups(a, key):
    """Triangles by a key of their first corner."""
    k = key[a['T'][:, 0]]
    u, inv = np.unique(k, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    for i in range(len(u)):
        yield u[i], a['T'][inv == i]


class Export:
    def __init__(self):
        self.g = Glb()
        self.used = {}
        self.windows = None
        self.paints = PAINT

    def named(self, n, col):
        """The material's name; the next paint of the same name gets a number."""
        for i in range(1, 99):
            q = n if i == 1 else '%s %d' % (n, i)
            if q not in self.used or np.abs(self.used[q] - col).max() <= 0.02:
                self.used.setdefault(q, col)
                return q

    def wall(self, a):
        g, out = self.g, []
        # the rain's dark streaks below the parapets and the dirt at the foot: told at the corners, so the walls are cut there
        up, tall = a['UV'][:, 1], a['C'][:, 3] * 40.0
        a = dict(a, up=up[:, None], down=(tall - up)[:, None])
        for k, at in (('up', 0.5), ('up', 2.4), ('down', 2.0), ('down', 5.0)) if self.paints is PAINT else (('up', 0.5),):      # (the street wall is low, and all in flutes)
            a = cut(a, a[k][:, 0], at)
        s = lambda x, lo, hi: (lambda t: t * t * (3 - 2 * t))(np.clip((x - lo) / (hi - lo), 0, 1))
        outdoors = np.abs(a['N'][:, 1]) < 0.5
        top = 1 - np.outer(s(a['down'][:, 0], 5.0, 0.0) * outdoors, [0.105, 0.115, 0.125])
        foot = 1 - np.outer((0.6 * s(a['up'][:, 0], 0.5, 0.0) + 0.4 * s(a['up'][:, 0], 2.4, 0.2)) * outdoors, [0.17, 0.12, 0.02])
        under = 1 - np.clip(-a['N'][:, 1:2] - 0.5, 0, 0.5) * 2 * (1 - tx.UNDER)                    # ceilings: dust and soot
        for c, T in groups(a, np.round(a['C'][:, :3], 2)):
            n = 'Cream concrete, street wall' if c[0] > 0.5 and abs(c[2] - 0.387) < 0.012 else {0.59: 'Ochre plaster', 0.26: 'Brown plaster'}.get(round(float(c[0]), 2), 'White plaster, indoors' if c[2] > 0.35 else 'Sand plaster')
            col = np.median(a['C'][T.reshape(-1), :3], 0)
            m = tx.plaster(n, tuple(float(x) for x in col))
            out.append(g.piece(g.material(n, col * m['gain'], 1.0, look=m['look']), a['P'], a['N'], T, a['UV'] * [1, -1] / m['tile'], top * foot * (under if n.startswith('White') else 1)))
        return out

    def trim(self, a):
        g, out, by = self.g, [], {}
        for c, T in groups(a, np.round(np.concatenate([np.sqrt(a['C'][:, :3]) * 40, a['C'][:, 3:] * 20], 1))):
            col = np.median(a['C'][T.reshape(-1)], 0)
            n = name_of(col, col[3], self.paints)
            n = self.named(n, col)
            by.setdefault(n, []).append(T)
        up = np.clip((a['N'][:, 1:2] - 0.35) / 0.60, 0, 1)
        up = up * up * (3 - 2 * up)
        side = np.stack([a['N'][:, 2], np.zeros(len(up)), -a['N'][:, 0]], 1)                      # along the face, level
        side /= np.maximum(np.linalg.norm(side, axis=1, keepdims=True), 1e-6)
        flat = np.abs(a['N'][:, 1]) > 0.7
        uv = np.where(flat[:, None], a['P'][:, [0, 2]], np.stack([(a['P'] * side).sum(1), -a['P'][:, 1]], 1))
        for n, T in by.items():
            T, col = np.concatenate(T), self.used[n]
            cloth, pale = col[3] > 0.985, float(np.clip((col[:3].mean() + 0.05) / 0.30, 0, 1))
            m = tx.streaks() if col[:3].mean() > 0.25 and not cloth else dict(gain=0.96, look=None, tile=1.0)
            k = np.clip(up * (0.18 if cloth else 1.0) * 0.675 + 0.12 * pale, 0, 0.85)
            c = (1 - k) + k * np.array([0.52, 0.40, 0.27]) / np.maximum(col[:3] * m['gain'], 0.01)
            by_ = max(float(c[T.reshape(-1)].max()), 1.0)
            full = col[:3] * m['gain'] * by_
            over = max(float(full.max()), 1.0)
            metal = 0.35 if 'metal' in n.lower() or n.startswith('Bronze') else 0.0
            out.append(g.piece(g.material(n, full / over, 0.95 if cloth else col[3], metal, look=m['look'], both=cloth), a['P'], a['N'], T, uv / m['tile'] if m['look'] else None, np.minimum(c / by_ * over, 1.0)))
        return out

    def flat(self, a):
        g, out = self.g, []
        for c, T in groups(a, a['M'][:, :1]):
            m = tx.roof() if c[0] == 200 else tx.tiles_floor()
            out.append(g.piece(g.material('Flat roof' if c[0] == 200 else 'Beige floor tiles', (m['gain'] / EVEN,) * 3, 0.9 if c[0] == 200 else 0.6, look=m['look']), a['P'], a['N'], T, a['UV'] * [1, -1] / m['tile']))
        return out

    def lattice(self, a):
        g, out, m = self.g, [], tx.lattice()
        for c, T in groups(a, np.round(a['C'][:, :3], 2)):
            n = 'Lattice, ' + ('front, dark taupe' if 0.1 < c[0] < 0.2 else 'garden, pale taupe' if c[0] > 0.2 else 'dark')
            out.append(g.piece(g.material(n, np.median(a['C'][T.reshape(-1), :3], 0) * m['gain'] / EVEN, 0.6, look=m['look'], both=True, mode='BLEND'), a['P'], a['N'], T, a['UV'] * [1, -1] / m['tile']))
        return out

    def clay(self, a):
        m = tx.clay()
        return [self.g.piece(self.g.material('Clay roof tiles', np.median(a['C'][:, :3], 0) * m['gain'] / EVEN, 0.88, look=m['look']), a['P'], a['N'], a['T'], a['UV'] * [1, -1] / np.array(m['tile']))]

    def panes(self, a):
        """Every window has its own place in one picture: curtains, broken panes, the dark room behind."""
        w = self.windows
        k = [tuple(q) for q in np.concatenate([a['M'], np.round(a['C'] * 100).astype(int)], 1).tolist()]
        box = np.array([w['at'][q] for q in k])                                          # x, y, width, height in the picture (0..1), metres wide, high
        uv = np.stack([box[:, 0] + a['UV'][:, 0] / box[:, 4] * box[:, 2], box[:, 1] + (1 - a['UV'][:, 1] / box[:, 5]) * box[:, 3]], 1)
        return [self.g.piece(self.g.material('Windows', rough=1.0, look=w['look'], clamp=True), a['P'], a['N'], a['T'], uv)]

    def glass(self, a):
        return [self.g.piece(self.g.material('Clear glass', (0.42, 0.50, 0.48, 0.34), 0.08, both=True, mode='BLEND'), a['P'], a['N'], a['T'])]

    def water(self, a):
        c, m = np.ones((len(a['P']), 4)), tx.water()
        c[:, 3] = np.clip(0.62 + 0.36 * a['C'][:, 3], 0, 1) * np.clip(a['C'][:, 3] / 0.08, 0, 1)
        return [self.g.piece(self.g.material('Pool water, stagnant', (m['gain'],) * 3, 0.05, look=m['look'], mode='BLEND'), a['P'], a['N'], a['T'], a['UV'] * [1, -1] / m['tile'], c)]

    def ground(self, a):
        g, out = self.g, []
        kind = np.round(a['M'][:, 0] / 20).astype(int)
        for c, T in groups(a, np.concatenate([kind[:, None], np.round(np.sqrt(a['C'][:, :3]) * 25)], 1)):
            k = int(c[0])
            m = tx.ground(k)
            col = np.median(a['C'][T.reshape(-1), :3], 0) if m['painted'] else np.ones(3)
            n = self.named(GROUND[k], col)
            # the wind's thin film of sand, told at the corners; what lies thicker is a sheet of its own (sand)
            film = (0.03 + 0.26 * a['C'][:, 3:]) * 0.85 * np.clip((a['N'][:, 1:2] - 0.55) / 0.35, 0, 1) if k not in (6, 9) else np.zeros((len(kind), 1))
            c0 = 1 - film + film * tx.SAND / np.maximum(col * m['mean'], 0.02)
            if k == 6:                                                                  # what the pool's water left: a pale line, green under it
                low = 0.62 * 0.75 * np.clip((1 - a['C'][:, 3:] - 0.35) / 0.40, 0, 1)
                c0 = 1 - low + low * np.array([0.20, 0.23, 0.12]) / col
            by = max(float(np.percentile(c0[T.reshape(-1)], 99.8)), 1.0) / EVEN         # (a corner's colour cannot be more than 1; and where it is told nowhere, Godot's mobile renderer loses the sun)
            i = g.material(n, col * m['gain'], min(m['rough'] + 0.06, 1.0), look=m['look'])
            f = g.j['materials'][i]['pbrMetallicRoughness']
            f['baseColorFactor'] = [round(min(float(x) * by, 1.0), 5) for x in (*(col * m['gain']), 1 / by)]
            out.append(g.piece(i, a['P'], a['N'], T, a['UV'] * [1, -1] / m['tile'], c0 / by))
        return out

    def sand(self, a):
        """What the wind has laid over the land: a sheet a centimetre over it. The picture's noise and the amount told at
        the corners are multiplied, and where they pass one half there is sand: grounds.gdshader's rule."""
        m, amount = tx.sand(), a['C'][:, 3]
        T = a['T'][(a['N'][a['T']][:, :, 1] > 0.6).all(1) & (np.round(a['M'][a['T'][:, 0], 0] / 20) != 9) & (amount[a['T']].max(1) > 0.20)]
        c = np.repeat(0.86 + 0.14 * amount[:, None], 4, 1)                             # (thick sand a little brighter)
        c[:, 3] = 0.5 * np.exp(tx.STEEP * (0.62 * amount + 0.09))
        return [self.g.piece(self.g.material('Drifted sand', (m['gain'] * 1.03,) * 3, 1.0, look=m['look'], mode='MASK', cut=0.5), a['P'] + a['N'] * 0.010, a['N'], T, a['UV'] * [1, -1] / m['tile'], c)]

    # -- plants and furniture ---------------------------------------------------------------------------
    def models(self, need):
        """The garden's models with ordinary materials, one mesh each."""
        g, done = self.g, {}
        for f in ('garden.glb', 'inside.glb'):
            b = open(os.path.join(MODELS, f), 'rb').read()
            n = struct.unpack('<I', b[12:16])[0]
            j, raw = json.loads(b[20:20 + n]), b[28 + n:]

            def get(i):
                c = j['accessors'][i]
                v = j['bufferViews'][c['bufferView']]
                t = {5126: '<f4', 5125: '<u4', 5123: '<u2', 5121: 'u1'}[c['componentType']]
                w = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[c['type']]
                x = np.frombuffer(raw, t, c['count'] * w, v.get('byteOffset', 0) + c.get('byteOffset', 0)).reshape(-1, w)
                return x / float(np.iinfo(x.dtype).max) if c.get('normalized') else x
            for node in j['nodes']:
                if node.get('name') not in need or 'mesh' not in node:
                    continue
                pieces = []
                for p in j['meshes'][node['mesh']]['primitives']:
                    at = {k: get(i).astype(float) for k, i in p['attributes'].items()}
                    T = get(p['indices']).astype(int).reshape(-1, 3)
                    pieces.append(self.thing(j['materials'][p['material']]['name'], at['POSITION'], at['NORMAL'], T, at['TEXCOORD_0'], at['COLOR_0']))
                done[node['name']] = g.mesh(node['name'], pieces)
        return done

    def thing(self, name, P, N, T, UV, C):
        g = self.g
        m = tx.thing(name)
        if m.get('leaf'):                                                               # dust on the upper side; and a little brighter for the light that shines through leaves in the game
            k = m['dust'] * (0.35 + 0.65 * np.clip((N[:, 1:2] + 0.2) / 1.1, 0, 1)) * 0.95
            c = np.clip(C[:, :3] * (1 - k) + tx.DUST / m['mean'] * k, 0, 1)
            # Each leaf has a second face a millimetre behind the first, each with a normal on its own side: a viewer only
            # turns a two-sided face's normal round, and half of a bush would be black. The under side is a little brighter
            # and yellower, for the light that shines through leaves in the game.
            f, F = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]), np.zeros_like(P)
            for i in range(3):
                np.add.at(F, T[:, i], f)
            F /= np.maximum(np.linalg.norm(F, axis=1, keepdims=True), 1e-9)
            on = (N * F).sum(1, keepdims=True)
            N1, N2 = N - 2 * np.minimum(on, 0) * F, N - 2 * np.maximum(on, 0) * F
            down = np.clip((-N2[:, 1:2] + 0.2) / 0.8, 0, 1)
            c2 = np.clip(c * (1 + down * m['through'] * np.array([1.5, 1.6, 0.7])), 0, 1)
            return g.piece(g.material(m['name'], (1, 1, 1), 1.0, look=m.get('look'), **(dict(mode='MASK', cut=m['cut']) if 'cut' in m else {})), np.concatenate([P, P - F * 0.001]), np.concatenate([N1, N2]), np.concatenate([T, T[:, ::-1] + len(P)]), np.concatenate([UV, UV]) if 'look' in m else None, np.concatenate([c, c2]))
        if name == 'heap':                                                              # laid on from the side it looks to
            q = P[T].reshape(-1, 3)
            f = np.cross(q[1::3] - q[0::3], q[2::3] - q[0::3])
            ax = np.repeat(np.abs(f).argmax(1), 3)
            UV = np.where((ax == 1)[:, None], q[:, [0, 2]], np.where((ax == 0)[:, None], q[:, [2, 1]], q[:, [0, 1]])) / 2.1
            return g.piece(g.material(m['name'], (m['gain'] / EVEN,) * 3, 0.96, look=m['look']), q, N[T].reshape(-1, 3), np.arange(len(q)).reshape(-1, 3), UV)
        c = np.clip(C[:, :3], 0, 1) ** 2.2
        up = np.clip((N[:, 1:2] / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9) - 0.35) / 0.6, 0, 1)
        k = m['dust'] * (0.12 + 0.55 * up)                                              # the street's dust, more on what looks up
        c = np.clip(c * (1 - k) + tx.DUST / m['mean'] * k, 0, 1)
        return g.piece(g.material(m['name'], (m['gain'],) * 3, m['rough'], m['metal'], look=m.get('look')), P, N, T, UV if 'look' in m else None, c)

    # -- all of it ----------------------------------------------------------------------------------------
    def build(self, path):
        g = self.g
        files = {k: surfaces(os.path.join(HOTEL, k + '.ruin')) for k, _, _ in PARTS}
        self.windows = tx.windows([s['Vitre'] for _, s in files.values() if 'Vitre' in s])
        top = g.node('Sheraton Nouakchott', extras={
            'what': 'The Sheraton hotel of Nouakchott as it stands in the game: opened in November 2025, here left to the sand',
            'units': 'metres, +Y up, the main front looks along +Z', 'origin': 'west end of wing A\'s front, level of the ground floor',
            'place in the game': 'turned by %.1f degrees round +Y, moved to %s' % (np.degrees(SITE.turn), [round(float(x), 2) for x in SITE.o]),
            'made by': 'tools/town/standalone.py from game/shooter/town/landmarks/sheraton', 'documentation': 'docs/sheraton/README.md'})
        g.j['scenes'] = [dict(name='Sheraton Nouakchott', nodes=[top])]
        g.j['asset'] = dict(version='2.0', generator='tools/town/standalone.py', copyright='Model: the desertgame project. Textures: Poly Haven and ambientCG (CC0) and our own. "Sheraton" and its emblem are trade marks of their owner.')
        over = {k: g.node(k, top) for k in ('Building', 'Grounds', 'Garden')}
        do = dict(Wall=self.wall, Trim=self.trim, Floor=self.flat, Lattice=self.lattice, Tile=self.clay, Vitre=self.panes, Pane=self.glass, Basin=self.water, Grounds=self.ground)
        parts = []
        for k, where, name in PARTS:
            s = files[k][1]
            if k == 'both_ground':                                                     # the wall towards the street is a part of its own
                street = {}
                for n in ('Trim', 'Wall'):
                    q = s[n]['P'][s[n]['T']]
                    m = ((q[..., 0] < -53.9) & (q[..., 2] > 40)).all(1)
                    street[n], s[n] = dict(s[n], T=s[n]['T'][m]), dict(s[n], T=s[n]['T'][~m])
                self.paints = STREET
                g.node('Street wall in the west, kerb, lamps', over[where], mesh=g.mesh('Street wall in the west, kerb, lamps', [p for n in sorted(street) for p in do[n](street[n])]), extras={'game file': k + '.ruin'})
                self.paints = PAINT
                parts.append(('Street wall in the west, kerb, lamps', k, sum(len(x['T']) for x in street.values())))
            pieces = [p for n in sorted(s) for p in do[n](s[n])]
            blown = [p for p in pieces if g.j['materials'][p['material']]['name'] == 'Sand']
            pieces = [p for p in pieces if p not in blown]
            if blown:
                g.node('Drifted sand', over[where], mesh=g.mesh('Drifted sand', blown + self.sand(s['Grounds'])), extras={'what': 'hide it and the hotel is swept clean'})
            g.node(name, over[where], mesh=g.mesh(name, pieces), extras={'game file': k + '.ruin'})
            parts.append((name, k, sum(len(x['T']) for x in s.values())))
        props = files['both_ground'][0]['props']
        mesh = self.models({p[0] for p in props})
        count = {}
        kinds = {n: g.node(n, over['Garden']) for n, _ in THINGS}
        for name, at, yaw, size, tint, pitch, roll in props:
            to = next(n for n, w in THINGS if name.split('_')[0].startswith(w))
            b = TURN @ turned(yaw, pitch, roll)
            s = size if isinstance(size, list) else [size] * 3
            count[name] = count.get(name, 0) + 1
            g.node('%s %d' % (name, count[name]), kinds[to], mesh=mesh[name], translation=[round(float(x), 4) for x in plan([at])[0]], rotation=quat(b), scale=[round(float(x), 4) for x in s])
        g.for_godot()
        size = g.save(path)
        tri = lambda i: sum(g.j['accessors'][p['indices']]['count'] for p in g.j['meshes'][i]['primitives']) // 3
        c = dict(file=os.path.basename(path), bytes=size, triangles=sum(tri(n['mesh']) for n in g.j['nodes'] if 'mesh' in n), nodes=len(g.j['nodes']), meshes=len(g.j['meshes']),
                 materials=[m['name'] for m in g.j['materials']], pictures=[i['name'] for i in g.j['images']], things={k: [v, tri(mesh[k])] for k, v in sorted(count.items())},
                 parts=[dict(name=n, game_file=k + '.ruin', triangles=t) for n, k, t in parts])
        lo = np.min([a['min'] for a in g.j['accessors'] if 'min' in a], 0)
        if '-v' in sys.argv:
            for i in g.j['images']:
                print('%9d %s' % (g.j['bufferViews'][i['bufferView']]['byteLength'], i['name']))
        c['pictures_bytes'] = sum(g.j['bufferViews'][i['bufferView']]['byteLength'] for i in g.j['images'])
        json.dump(c, open(os.path.join(os.path.dirname(path), 'contents.json'), 'w'), indent=1, ensure_ascii=False)
        print('%s: %.1f MB (pictures %.1f), %d triangles, %d nodes, %d meshes, %d materials, %d pictures' % (c['file'], size / 1e6, c['pictures_bytes'] / 1e6, c['triangles'], c['nodes'], c['meshes'], len(c['materials']), len(c['pictures'])), lo.round(1))


def turned(yaw, pitch, roll):
    """Godot's order (RuinBlock._place): round Y, then X, then Z."""
    a, b, c = np.cos([yaw, pitch, roll]), np.sin([yaw, pitch, roll]), 0
    y = np.array([[a[0], 0, b[0]], [0, 1, 0], [-b[0], 0, a[0]]])
    x = np.array([[1, 0, 0], [0, a[1], -b[1]], [0, b[1], a[1]]])
    z = np.array([[a[2], -b[2], 0], [b[2], a[2], 0], [0, 0, 1]])
    return y @ x @ z


def quat(m):
    w = np.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = np.copysign(np.sqrt(max(0.0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2, m[2, 1] - m[1, 2])
    y = np.copysign(np.sqrt(max(0.0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2, m[0, 2] - m[2, 0])
    z = np.copysign(np.sqrt(max(0.0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2, m[1, 0] - m[0, 1])
    q = np.array([x, y, z, w])
    return [round(float(v), 6) for v in q / np.linalg.norm(q)]


if __name__ == '__main__':
    out = next((a for a in sys.argv[1:] if a != '-v'), os.path.join(root, 'standalone/sheraton/Sheraton_Nouakchott.glb'))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    Export().build(out)

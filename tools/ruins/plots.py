"""Makes room in the baked town (city.py) for a building that brings its own
land (tools/town/sheraton.py): inside its outline the relief goes just under
that land and meets it at the edge, dunes and marsh stay outside, and whatever
the bake had put there is taken out of the blocks. Only the files of the blocks
that are touched change.
Usage: python3 plots.py <folder of the baked town> <folder to write>
(city.py does it at its end. It cannot be undone: for another outline take the
town's files from before it, e.g. git show d264ece:game/shooter/ruins/city/...)"""
import json
import os
import struct
import sys

import cv2
import numpy as np
import shapely
import zstandard
from shapely.geometry import Polygon

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.path.insert(0, os.path.join(here, '../town'))
ARRAYS = {'P': ('<f4', 3), 'N': ('<f4', 3), 'G': ('<f4', 4), 'UV': ('<f4', 2), 'U2': ('<f4', 2), 'C': ('<f4', 4), 'M': ('u1', 4)}


def soft(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Room:
    """What a building with its own land tells the town."""

    def __init__(self, name, outline, high, floor=None, paved=None, wide=16.0):
        """outline: a polygon (x, z); high(x, z): the land's height there; floor(x, z): how deep things go below it; paved: polygons one drives on."""
        self.name, self.outline, self.high, self.floor, self.paved, self.wide = name, outline, high, floor, paved, wide


def strip(path, to, area):
    """A block's file without what lies in the area. Returns the block's numbers for city.json, None: nothing is left."""
    b = open(path, 'rb').read()
    nh, nr, nz = struct.unpack('<III', b[4:16])
    head = json.loads(b[16:16 + nh])
    raw = zstandard.ZstdDecompressor().decompress(b[16 + nh:16 + nh + nz], max_output_size=nr) if nr else b''
    get = lambda at, kind, k: np.frombuffer(raw, kind, count=at[1] // np.dtype(kind).itemsize, offset=at[0]).reshape(-1, k)
    blob, off, gone = [], 0, 0

    def put(x):
        nonlocal off
        d = np.ascontiguousarray(x).tobytes()
        d += b'\0' * (-len(d) % 4)
        blob.append(d)
        o = off
        off += len(d)
        return [o, len(d)]
    inside = lambda q: shapely.contains_xy(area, q[:, 0], q[:, 2])
    new, tris, lo, hi = [], 0, 1e9, -1e9
    for s in head['surfaces']:
        a = {k: get(s[k], *v)[:s['nv']] for k, v in ARRAYS.items()}
        T = get(s['T'], '<i4', 3)
        keep = ~inside(a['P'][T].mean(1))
        gone += int((~keep).sum())
        T = T[keep]
        if not len(T):
            continue
        used, inv = np.unique(T.reshape(-1), return_inverse=True)
        a = {k: v[used] for k, v in a.items()}
        lo, hi, tris = min(lo, float(a['P'][:, 1].min())), max(hi, float(a['P'][:, 1].max())), tris + len(T)
        new.append({'name': s['name'], 'nv': len(used), 'nt': len(T), **{k: put(a[k]) for k in ('P', 'N', 'G', 'UV', 'U2', 'C', 'M')}, 'T': put(inv.reshape(-1, 3).astype('<i4'))})
    out = {'surfaces': new}
    for k in ('solid', 'sand'):
        t = get(head[k], '<f4', 3).reshape(-1, 3, 3)
        t = t[~inside(t.mean(1))] if len(t) else t
        out[k] = put(t.reshape(-1, 3))
    if 'light' in head:
        w, h, at = head['light']
        out['light'] = [w, h, put(np.frombuffer(raw, 'u1', count=at[1], offset=at[0]))]
    away = lambda p: bool(inside(np.array([p], float))[0])
    assert not any(away(d['at']) for d in head.get('doors', [])), 'a house one can enter stands there: leave it out in city.py'
    out['props'] = [p for p in head.get('props', []) if not away(p[1])]
    out['loot'] = [p for p in head.get('loot', []) if not away(p['at'])]
    for k in head:
        if k not in out:
            out[k] = head[k]
    left = gone + len(head.get('props', [])) - len(out['props']) + len(head.get('loot', [])) - len(out['loot'])
    if not left:
        return True
    if not new and not out['props'] and not out['loot']:
        return None
    raw = b''.join(blob)
    h = json.dumps(out, separators=(',', ':')).encode()
    h += b' ' * (-len(h) % 4)
    z = zstandard.ZstdCompressor(level=19).compress(raw)
    with open(to, 'wb') as f:
        f.write(b'RUIN' + struct.pack('<III', len(h), len(raw), len(z)) + h + z)
    return [tris, round(lo, 1) if new else 0.0, round(hi, 1) if new else 1.0]


def make_room(src, out, rooms):
    os.makedirs(out, exist_ok=True)
    city = json.load(open(src + '/city.json'))
    assert 'plots' not in city, 'this town has its plots already: start from a fresh bake'
    span, cell, half, water = (float(city[k]) for k in ('span', 'cell', 'half', 'water'))
    n = int(2 * span / cell) + 1
    H = np.frombuffer(zstandard.ZstdDecompressor().decompress(open(src + '/relief.bin', 'rb').read(), max_output_size=n * n * 4), '<f4').reshape(n, n).copy()
    ground, marsh = cv2.imread(src + '/ground.png'), cv2.imread(src + '/marsh.png', cv2.IMREAD_GRAYSCALE)
    xs = np.linspace(-span, span, n)
    city['plots'] = []
    for m in rooms:
        area = m.outline
        x0, z0, x1, z1 = area.buffer(90).bounds
        s = np.s_[max(int((z0 + span) / cell), 0):int((z1 + span) / cell) + 2, max(int((x0 + span) / cell), 0):int((x1 + span) / cell) + 2]
        X, Z = np.meshgrid(xs[s[1]], xs[s[0]])
        P = shapely.points(X, Z)
        d = shapely.distance(area, P)                                      # outside: how far off
        e = shapely.distance(area.exterior, P) * (d == 0)                  # inside: how far in
        old, want = H[s], m.high(X, Z)
        # the marsh does not reach this land: a pool that lay mostly on it is filled up to what lies round it, another gets a shore
        wet = cv2.dilate((old < water + 0.35).astype(np.uint8), np.ones((3, 3), np.uint8))
        k, lab = cv2.connectedComponents(wet)
        fill = np.isin(lab, [i for i in range(1, k) if (d[lab == i] == 0).mean() > 0.4])
        dry = old.copy()
        if fill.any():
            w = (~fill).astype(np.float32)
            for q in (5, 11, 25, 61):
                a, b = cv2.blur(old * w, (q, q)), cv2.blur(w, (q, q))
                put = fill & (b > 0.02) & (dry == old)
                dry[put] = np.maximum(a[put] / b[put], water + 0.45)
            dry = np.where(fill, cv2.GaussianBlur(dry, (0, 0), 2.0), dry)
        # a dune at the wall may lie as high as this far from it
        lid = want + 0.35 + 0.30 * d
        out_ = want + (np.minimum(dry, np.where(d < 60, lid, 1e9)) - want) * soft(0.5, m.wide, d)
        under = want - 0.30 * soft(0.0, 2.6, e)
        if m.floor is not None:
            under = np.minimum(under, m.floor(X, Z))
        H[s] = np.where(d > 0, out_, under)
        # the marks: half a metre a pixel
        r = ground.shape[0]
        px = lambda v: int(np.clip((v + 512) * 2, 0, r))
        t = np.s_[px(z0):px(z1), px(x0):px(x1)]
        gx, gz = np.meshgrid(np.arange(px(x0), px(x1)) / 2 - 511.75, np.arange(px(z0), px(z1)) / 2 - 511.75)
        q = shapely.contains_xy(area, gx, gz)
        g = ground[t]
        g[q] = (0, 235, 0)
        for p, sand in m.paved or ():
            g[shapely.contains_xy(p, gx, gz) & q] = (0, sand, 255)
        ground[t] = g
        k = marsh.shape[0] / 1024.0
        mx, mz = np.meshgrid((np.arange(marsh.shape[1]) + 0.5) / k - 512, (np.arange(marsh.shape[0]) + 0.5) / k - 512)
        full = np.zeros((n, n), np.float32)
        full[s] = np.maximum(cv2.GaussianBlur(cv2.dilate(fill.astype(np.float32), np.ones((5, 5), np.uint8)), (0, 0), 2.0), 1 - soft(4.0, m.wide - 2.0, d))
        f = cv2.remap(full, ((mx + span) / cell).astype(np.float32), ((mz + span) / cell).astype(np.float32), cv2.INTER_LINEAR)
        marsh = np.round(marsh * (1 - np.clip(f * 1.3, 0, 1))).astype(np.uint8)
        # what stood there
        ring = area.buffer(1.0)
        keep = lambda x, z: not ring.contains(shapely.Point(x, z))
        city['posts'] = [p for p in city['posts'] if keep(p[0], p[2])]
        city['cars'] = [c for c in city['cars'] if keep(c[3], c[4])]
        city['trees'] = [c for c in city['trees'] if keep(c[1], c[2])]
        assert all(keep(h['at'][0], h['at'][2]) for h in city['houses'])
        blocks = []
        for b in city['blocks']:
            i, j = b[:2]
            f = 'block_%d_%d.ruin' % (i, j)
            c = shapely.box(i * 64 - 512, j * 64 - 512, i * 64 - 448, j * 64 - 448)
            r_ = strip(src + '/' + f, out + '/' + f, ring) if c.buffer(12).intersects(ring) else True
            if r_ is None:
                if os.path.exists(out + '/' + f):
                    os.remove(out + '/' + f)
                print(f, 'is empty now')
                continue
            if r_ is not True:
                print(f, b[2], '->', r_[0], 'triangles')
            blocks.append(b if r_ is True else [i, j, *r_])
        city['blocks'] = blocks
        c = np.round(np.asarray(area.simplify(0.05).exterior.coords)[:-1], 2)
        city['plots'].append(dict(name=m.name, ring=c.tolist()))
    # (cars and trees that stood in a filled pool or on a lowered dune: back on the ground)
    was = np.frombuffer(zstandard.ZstdDecompressor().decompress(open(src + '/relief.bin', 'rb').read(), max_output_size=n * n * 4), '<f4').reshape(n, n)

    def at(A, x, z):
        c, r = np.clip((x + span) / cell, 0, n - 1.001), np.clip((z + span) / cell, 0, n - 1.001)
        i, j, u, v = int(r), int(c), c - int(c), r - int(r)
        return A[i, j] * (1 - u - v) + A[i, j + 1] * u + A[i + 1, j] * v if u + v < 1 else A[i + 1, j + 1] * (u + v - 1) + A[i + 1, j] * (1 - u) + A[i, j + 1] * (1 - v)
    for c in city['cars']:
        c[5] = round(c[5] + float(at(H, c[3], c[4]) - at(was, c[3], c[4])), 3)
    for c in city['trees']:
        c[3] = round(c[3] + float(at(H, c[1], c[2]) - at(was, c[1], c[2])), 3)
    for p in city['posts']:
        if p[3] < 0:
            p[1] = round(p[1] + float(at(H, p[0], p[2]) - at(was, p[0], p[2])), 3)
    with open(out + '/relief.bin', 'wb') as f:
        f.write(zstandard.ZstdCompressor(level=19).compress((np.round(H * 256) / 256).astype('<f4').tobytes()))
    cv2.imwrite(out + '/ground.png', ground, [cv2.IMWRITE_PNG_COMPRESSION, 9])
    cv2.imwrite(out + '/marsh.png', marsh, [cv2.IMWRITE_PNG_COMPRESSION, 9])
    json.dump(city, open(out + '/city.json', 'w'), separators=(',', ':'))
    return H


def rooms():
    from sheraton_grounds import room
    return [room(Room)]


if __name__ == '__main__':
    make_room(sys.argv[1], sys.argv[2], rooms())

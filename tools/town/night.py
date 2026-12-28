"""A landmark's lamps at night, worked out beforehand: the game draws none of them.

The building's own scripts say where its lamps are (parts.py: led, lamp, burn).
Here every wall, moulding, floor and piece of land gets its place on one sheet,
a picture of how much light falls there (Embree: each lamp with its shadows,
then what the lit walls throw on). In the game the shaders only read that sheet
(game/shooter/town/lamps.gdshaderinc), so a hundred and fifty lamps and one and
a half kilometres of light strips cost no more than one more texture.

night.bin, beside the landmark's .ruin files (read by game/shooter/town/lamps.gd):
`NITE`, the length of a JSON header, the header, then zstd over all of:
  sheet  RGBA8, w x h: rgb = the light, as sqrt(light / MOST); a = how open the
         place is (0 .. OPEN: what reaches it of the light from all around); of a
         pane: how bright the room behind it is; 1 in letters lit from within
  air    RGBA8, a box of cells: the light in the open air, for what grows there,
         stands there or walks there; coded the same way
  glow   what one sees of the lamps themselves: ribbons and round spots that
         turn to the eye (glow.gdshader)
  light  the single lamps that shine on people: place, how far, colour, strength
The places on the sheet are the corners' UV2 in the .ruin files."""
import json
import math
import os
import struct
import sys
import time
from multiprocessing import get_context

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '../ruins'))
from blocks import linear  # noqa: E402

MOST = 10.0                                      # the brightest light the sheet can tell (1: what a lamp of energy 1 gives a wall it faces)
OPEN = 0.95                                      # an open place's alpha (lamps.gdshaderinc has both numbers, too)
WIDE = 1024
WARM, AMBER, COOL = (1.0, 0.95, 0.85), (1.0, 0.87, 0.64), (0.90, 0.96, 1.0)      # the strips, the floodlights and lanterns, the drives' tall lamps
UP = np.array([0.0, 1.0, 0.0])

# lines of lamps: colour, light a metre, how narrow (1: as a wall throws it back), half the strip's width as one sees it, how bright it looks
LINES = {'crest': (WARM, 1.25, 1.0, 0.095, 9.0), 'deck': (WARM, 1.45, 1.0, 0.10, 9.0), 'edge': (WARM, 1.15, 1.0, 0.085, 8.0), 'sill': (WARM, 0.75, 1.0, 0.07, 8.0),
         'hood': (WARM, 0.60, 1.0, 0.025, 3.0), 'eave': (WARM, 9.0, 1.0, 0.0, 0.0)}
# single lamps: colour, light, how narrow, the lamp's radius as one sees it, how bright it looks
SPOTS = {'up': (AMBER, 160.0, 60.0, 0.11, 14.0), 'tall': (AMBER, 200.0, 60.0, 0.11, 14.0), 'down': (AMBER, 12.0, 1.6, 0.09, 6.0), 'porch': ((1.0, 0.86, 0.62), 22.0, 1.4, 0.10, 8.0), 'lantern': (AMBER, 1.3, 0.0, 0.06, 5.0),
         'bollard': (WARM, 1.3, 0.0, 0.065, 8.0), 'garden_lamp': (WARM, 4.2, 0.0, 0.08, 10.0), 'spot_low': (AMBER, 5.5, 5.0, 0.06, 6.0), 'mast': (COOL, 34.0, 1.3, 0.12, 16.0), 'street': ((0.86, 1.0, 0.88), 60.0, 1.2, 0.13, 18.0), 'dome': (AMBER, 9.0, 1.2, 0.0, 0.0),
         'palm': (AMBER, 2.6, 2.5, 0.0, 0.0), 'red': ((1.0, 0.10, 0.06), 0.5, 0.0, 0.10, 9.0)}
PEOPLE = ('porch', 'down', 'lantern', 'bollard', 'garden_lamp', 'mast', 'street')      # these are real lights for whoever walks there (lamps.gd)
COLUMN = {'up': 900.0, 'tall': 2600.0}           # a floodlight's narrow middle, which reaches the wall's top: as bright as this
# metres from place to place on the sheet: near drawing, far drawing, land
FINE = {'Wall': (0.35, 0.60, 0.45), 'Trim': (0.32, 0.60, 0.40), 'Lattice': (0.45, 0.8, 0.5), 'Tile': (0.6, 1.0, 0.6), 'Floor': (0.5, 1.0, 0.5)}
ROOF = 1.0                                       # and on roofs, where hardly anybody looks
DOTS = ('Vitre', 'Facade', 'Pane')               # one place for each piece
GIVES = {'Grounds': 0.30, 'Floor': 0.32, 'Tile': 0.30, 'Vitre': 0.03, 'Facade': 0.05}      # how much of the light a surface throws on, where its paint does not say


class Sheet:
    """Rectangles of places, packed into one picture."""

    def __init__(self):
        self.w, self.h, self.n = [], [], 0

    def add(self, w, h):
        self.w.append(w)
        self.h.append(h)
        self.n += w * h
        return len(self.w) - 1

    def pack(self):
        w, h = np.array(self.w), np.array(self.h)
        at = np.zeros((len(w), 2), int)
        x = y = shelf = 0
        for i in np.lexsort((-w, -h)):
            if x + w[i] > WIDE:
                x, y, shelf = 0, y + shelf, 0
            at[i] = (x, y)
            x += w[i]
            shelf = max(shelf, h[i])
        self.at = at
        self.high = int(math.ceil((y + shelf) / 128.0) * 128)
        return at


class Places:
    """All places of the sheet whose light has to be found: where, which way they look, on which chart."""

    def __init__(self):
        self.P, self.N, self.C, self.I = [], [], [], []

    def add(self, P, N, chart, idx):
        P = np.asarray(P, float).reshape(-1, 3)
        self.P.append(P)
        self.N.append(np.broadcast_to(np.asarray(N, float), P.shape))
        self.C.append(np.full(len(P), chart))
        self.I.append(np.asarray(idx).reshape(-1))

    def done(self, sheet):
        self.P, self.N, self.C, self.I = (np.concatenate(q) for q in (self.P, self.N, self.C, self.I))
        at, w = sheet.at[self.C], np.array(sheet.w)[self.C]
        self.T = np.where(self.C >= 0, (at[:, 1] + self.I // w) * WIDE + at[:, 0] + self.I % w, -1)      # (-1: in the open air)
        return self


def flat(P, N):
    n = N[0]
    return np.abs(N - n).max() < 2e-3 and np.abs((P - P[0]) @ n).max() < 0.02


def spread(out, which, sheet, places, plan=None):
    """Gives every piece of a drawing its chart; the corners' places on it are noted, in texels, until all is packed."""
    todo = []
    for name, s in out.surf.items():
        n0 = 0
        for i, (P, N, G, M, C) in enumerate(zip(s['P'], s['N'], s['G'], s['M'], s['C'])):
            P, N = np.asarray(P, float), np.asarray(N, float)
            T = s['T'][i] - n0                                 # (its triangles count from the surface's first corner)
            n0 += len(P)
            if name in ('Grounds', 'Basin'):
                todo.append((name, i, plan[0], plan[1](P)))
                continue
            cloth = name == 'Trim' and C[0][3] > 0.985         # half of its light comes through from the other side
            if name in DOTS or not flat(P, N):
                if name not in DOTS and len(P) > 60 and np.ptp(P, 0).max() > 2.0:
                    todo.append((name, i, *bent(P, N, T, s['UV'][i], sheet, places, 0.35 if which == 0 else 0.7, cloth)))
                    continue
                c = sheet.add(1, 1)
                k = np.linspace(0, len(P) - 1, min(len(P), 6)).astype(int)
                q = P[k] * 0.7 + P.mean(0) * 0.3 if name in DOTS else P[k]
                places.add(q + N[k] * 0.04, N[k], c, np.zeros(len(k), int))
                if cloth:
                    places.add(q - N[k] * 0.06, -N[k], c, np.zeros(len(k), int))
                todo.append((name, i, c, np.zeros((len(P), 2))))
                continue
            n = N[0]
            t0 = np.asarray(G, float)[0]
            t0 = t0 - n * (t0 @ n)
            if np.linalg.norm(t0) < 1e-6:
                t0 = np.cross(n, [0.3, 0.5, 0.8])
            t0 /= np.linalg.norm(t0)
            t1 = np.cross(n, t0)
            a, b = P @ t0, P @ t1
            fine = FINE.get(name, (0.4, 0.8, 0.5))[which]
            if name == 'Floor' and M[0][0] > 190:
                fine = max(fine, ROOF)
            w, h = np.ptp(a), np.ptp(b)
            slow = 2.0 if name == 'Trim' and min(w, h) < 0.9 else 1.0      # along a moulding the light changes slowly
            nx, ny = (1 if q < fine * 0.8 else int(math.ceil(q / (fine * (slow if q > 1.2 else 1.0)))) + 1 for q in (w, h))
            c = sheet.add(nx, ny)
            x = np.linspace(a.min(), a.max(), nx) if nx > 1 else np.array([(a.min() + a.max()) / 2])
            y = np.linspace(b.min(), b.max(), ny) if ny > 1 else np.array([(b.min() + b.max()) / 2])
            # not quite at the edge, where a wall often meets another
            x, y = (np.clip(q, q[0] + 0.04, q[-1] - 0.04) if len(q) > 1 else q for q in (x, y))
            X, Y = np.meshgrid(x, y)
            o = P[0] - t0 * a[0] - t1 * b[0]
            Q = o + X.reshape(-1, 1) * t0 + Y.reshape(-1, 1) * t1 + n * 0.03
            places.add(Q, n, c, np.arange(nx * ny))
            if cloth:
                places.add(Q - n * 0.06, -n, c, np.arange(nx * ny))
            todo.append((name, i, c, np.stack([(a - a.min()) / max(w, 1e-6) * (nx - 1), (b - b.min()) / max(h, 1e-6) * (ny - 1)], 1)))
    return todo


def bent(P, N, T, UV, sheet, places, fine, cloth=False):
    """A round piece (a dome): its chart is the one its corners' UV make."""
    UV = np.asarray(UV, float)
    lo, size = UV.min(0), np.ptp(UV, 0)
    nx, ny = (int(math.ceil(q / fine)) + 1 for q in size)
    c = sheet.add(nx, ny)
    X, Y = np.meshgrid(np.linspace(0, size[0], nx), np.linspace(0, size[1], ny))
    q = np.stack([X.ravel(), Y.ravel()], 1) + lo
    A, B, C = UV[T[:, 0]], UV[T[:, 1]], UV[T[:, 2]]
    d = (B[:, 0] - A[:, 0]) * (C[:, 1] - A[:, 1]) - (C[:, 0] - A[:, 0]) * (B[:, 1] - A[:, 1])
    d = np.where(np.abs(d) < 1e-9, 1e-9, d)
    e = q[:, None] - A[None]
    u = (e[..., 0] * (C - A)[None, :, 1] - e[..., 1] * (C - A)[None, :, 0]) / d
    v = (e[..., 1] * (B - A)[None, :, 0] - e[..., 0] * (B - A)[None, :, 1]) / d
    k = np.argmax(np.minimum(np.minimum(u, v), 1 - u - v), 1)
    i = np.arange(len(q))
    u, v = np.clip(u[i, k], 0, 1)[:, None], np.clip(v[i, k], 0, 1)[:, None]
    mix = lambda Z: Z[T[k, 0]] * (1 - u - v) + Z[T[k, 1]] * u + Z[T[k, 2]] * v
    n = mix(N)
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    places.add(mix(P) + n * 0.05, n, c, i)
    if cloth:
        places.add(mix(P) - n * 0.06, -n, c, i)
    return c, (UV - lo) / size * [nx - 1, ny - 1]


class Lamps:
    """All sources: the strips whole, single lamps. A strip is cut up only for places close to it (_part)."""

    def __init__(self):
        self.p, self.half, self.way, self.k, self.rgb = [], [], [], [], []

    def line(self, kind, a, b, way, longest=6.0):
        col, much, k = LINES[kind][:3]
        L = np.linalg.norm(b - a)
        n = max(int(math.ceil(L / longest)), 1)
        for i in range(n):
            self.p.append(a + (b - a) * (i + 0.5) / n)
            self.half.append((b - a) / n / 2)
            self.way.append(way)
            self.k.append(k)
            self.rgb.append(linear(col) * much * L / n)

    def one(self, kind, p, way):
        col, much, k = SPOTS[kind][:3]
        self.p.append(np.asarray(p, float))
        self.half.append(np.zeros(3))
        self.way.append(way)
        self.k.append(k)
        self.rgb.append(linear(col) * much)
        if kind in COLUMN:
            w = UP * way[1] + (way - UP * way[1]) * 0.45
            self.p.append(self.p[-1])
            self.half.append(np.zeros(3))
            self.way.append(w / np.linalg.norm(w))
            self.k.append(520.0)
            self.rgb.append(linear(col) * COLUMN[kind])

    def done(self):
        for q in ('p', 'half', 'way', 'k', 'rgb'):
            setattr(self, q, np.array(getattr(self, q), float))
        return self


# --- the light itself: what the workers share --------------------------------------------------------------
_P = _N = _scene = _lamps = _order = _cells = None
CELL = 4.0


def _keys(P):
    q = np.floor(P / CELL).astype(np.int64) + 1000
    return (q[:, 0] * 4000 + q[:, 1]) * 4000 + q[:, 2]


def _sort(P):
    k = _keys(P)
    o = np.argsort(k, kind='stable')
    u, first = np.unique(k[o], return_index=True)
    return o, {int(a): (int(b), int(c)) for a, b, c in zip(u, first, np.append(first[1:], len(o)))}


def _close(p, R):
    """The places within R metres of p, and some more."""
    if R > 14.0:
        d = _P - p
        return np.nonzero((np.abs(d) < R).all(1))[0]
    lo, hi = np.floor((p - R) / CELL).astype(int) + 1000, np.floor((p + R) / CELL).astype(int) + 1000
    got = [_order[a:b] for x in range(lo[0], hi[0] + 1) for y in range(lo[1], hi[1] + 1) for z in range(lo[2], hi[2] + 1) for a, b in (_cells.get((x * 4000 + y) * 4000 + z, (0, 0)),) if b > a]
    return np.concatenate(got) if got else np.zeros(0, int)


LEAST = 0.0015                                   # less than this from one piece of a strip is not looked for
PARTS = 24                                       # the work is cut up the same way on every computer, so that the light comes out the same


def _part(E, i, p, half, way, k, rgb, own):
    """The light of a lamp, or of a piece of a strip, on the places i (`own`: they are in the open air, lit from all sides)."""
    d = p - _P[i]
    r2 = (d * d).sum(1)
    L = np.linalg.norm(half)
    if L > 0.1:                                                     # close by it is a line, not a point: in three pieces, each again so
        near = r2 < (5.5 * L) ** 2
        if near.any():
            for t in (-2 / 3, 0.0, 2 / 3):
                _part(E, i[near], p + half * t, half / 3, way, k, rgb / 3, own[near])
            i, d, r2, own = i[~near], d[~near], r2[~near], own[~near]
    if not len(i):
        return
    r = np.sqrt(r2)
    e = np.where(own, 0.5, np.maximum((d * _N[i]).sum(1) / r, 0))
    if k > 0:
        e = e * np.maximum(-(d @ way) / r, 0) ** k
    e = e / (r2 + 0.004)
    m = e * rgb.max() > LEAST * max(L / 3.0, 0.1) if L > 0 else e * rgb.max() > LEAST
    i, d, r, e = i[m], d[m], r[m], e[m]
    if len(i):
        free = _scene.run(_P[i].astype(np.float32), (d / r[:, None]).astype(np.float32), np.maximum(r - 0.10, 0.02).astype(np.float32), query='OCCLUDED') < 0
        E[i[free]] += (e[free, None] * rgb).astype(np.float32)


def _shine(js):
    """The light of some of the lamps on every place."""
    E = np.zeros((len(_P), 3), np.float32)
    for j in js:
        p, half, way, k, rgb = (getattr(_lamps, q)[j] for q in ('p', 'half', 'way', 'k', 'rgb'))
        L = np.linalg.norm(half)
        i = _close(p, min(math.sqrt(rgb.max() / LEAST) + L, 55.0))
        if not len(i):
            continue
        d = p - _P[i]
        own = np.abs(_N[i]).sum(1) < 0.1
        m = ((d * _N[i]).sum(1) > -L) | own                         # what looks away from it, and what lies behind it
        if k > 0:
            m &= (-(d @ way) > -L)
        _part(E, i[m], p, half, way, k, rgb, own[m])
    return E


_direct = _tri = _tex = _gives = None


def _throw(a):
    """What the lit surfaces throw on the places a, from `rays` sides each; how much of what they see has its back to them (they are inside something); how open they are."""
    lo, hi, rays, seed = a
    rng = np.random.default_rng(seed)
    P, N = _P[lo:hi], _N[lo:hi]
    out, back, free = np.zeros((len(P), 3), np.float32), np.zeros(len(P), np.float32), np.zeros(len(P), np.float32)
    for c in range(0, len(P), 8000):
        p, n = P[c:c + 8000], N[c:c + 8000]
        m = len(p)
        air = np.abs(n).sum(1) < 0.1
        i = np.arange(rays)
        z = (i + rng.random((m, 1))) / rays
        f = i * 2.399963 + rng.random((m, 1)) * 6.283
        s = np.sqrt(z)
        h = np.stack([s * np.cos(f), s * np.sin(f), np.sqrt(1 - z)], -1)
        k = np.where(np.abs(n[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
        t = np.cross(k, n)
        t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
        b = np.cross(n, t)
        d = h[..., :1] * t[:, None] + h[..., 1:2] * b[:, None] + h[..., 2:] * n[:, None]
        if air.any():
            y = 1 - 2 * z[air]
            s = np.sqrt(np.maximum(1 - y * y, 0))
            d[air] = np.stack([s * np.cos(f[air]), y, s * np.sin(f[air])], -1)
        d = d.reshape(-1, 3).astype(np.float32)
        hit = _scene.run(np.repeat(p, rays, 0).astype(np.float32), d, query='INTERSECT', output=1)
        prim = hit['primID']
        g = np.nonzero(prim >= 0)[0]
        q = prim[g]
        behind = (hit['Ng'][g] * d[g]).sum(1) < 0                   # (Godot's winding: Ng looks into the solid)
        u, v = hit['u'][g, None], hit['v'][g, None]
        x = _tex[q, 0] * (1 - u - v) + _tex[q, 1] * u + _tex[q, 2] * v
        x = np.round(x).astype(int)
        L = _direct[x[:, 1], x[:, 0]] * _gives[q] * ~behind[:, None]
        w = np.zeros((m * rays, 3), np.float32)
        w[g] = L
        out[c:c + 8000] = w.reshape(m, rays, 3).mean(1)
        w = np.zeros(m * rays, np.float32)
        w[g] = behind
        back[c:c + 8000] = w.reshape(m, rays).mean(1)
        free[c:c + 8000] = np.where(prim < 0, 1.0, 0.30).reshape(m, rays).mean(1)      # (what stands before it is lit from all around, too)
    return out, back, free


def _scene_of(T):
    from embreex import rtcore_scene as rtcs
    from embreex.mesh_construction import TriangleMesh
    s = rtcs.EmbreeScene()
    m = TriangleMesh(s, np.asarray(T, np.float32))
    s.run(np.zeros((1, 3), np.float32), np.array([[0, 1, 0]], np.float32))        # (sorted now, not in every worker)
    return s, m


def light(places, sheet, tris, tex, gives, lamps, rays=40, say=''):
    """For every place: the lamps' light, what is thrown on, how much of what it sees shows its back, how open it is; and the function that lays such values on the sheet.
    `tris`: what stands there (n x 3 x 3), `tex` its corners on the sheet in texels, `gives` how much light it throws on."""
    global _P, _N, _scene, _lamps, _order, _cells, _direct, _tex, _gives
    t0 = time.time()
    _P, _N, _lamps = places.P, places.N, lamps
    keep = _scene_of(tris)
    _scene = keep[0]
    _order, _cells = _sort(_P)
    js = np.random.default_rng(4).permutation(len(lamps.p))
    ctx = get_context('fork')
    n = os.cpu_count() or 1
    with ctx.Pool(n) as pool:
        E = np.sum(pool.map(_shine, np.array_split(js, PARTS), 1), 0)
    t1 = time.time()
    on = places.T >= 0
    W = np.bincount(places.T[on], minlength=sheet.high * WIDE)
    lay = lambda V: np.stack([np.bincount(places.T[on], V[on, c], sheet.high * WIDE) for c in range(V.shape[1])], 1) / np.maximum(W, 1)[:, None]
    direct = lay(E).astype(np.float32)
    _direct, _tex, _gives = direct.reshape(sheet.high, WIDE, 3), tex, gives.astype(np.float32)
    cut = np.linspace(0, len(_P), PARTS + 1).astype(int)
    with ctx.Pool(n) as pool:
        got = pool.map(_throw, [(a, b, rays, 100 + i) for i, (a, b) in enumerate(zip(cut[:-1], cut[1:]))], 1)
    B, back, free = (np.concatenate([g[i] for g in got]) for i in range(3))
    print('  %s%d places, %d lamps, %d triangles: lamps %.1f s, thrown on %.1f s' % (say, len(_P), len(lamps.p), len(tris), t1 - t0, time.time() - t1))
    return E, B, back, free, lay


def smooth(sheet, D, B, bad):
    """The charts: places inside something take their neighbours' light, and the few rays' grain is smoothed out of what is thrown on. D the lamps' light, B what is thrown on and how open it is."""
    import cv2
    D, B, bad = D.reshape(sheet.high, WIDE, 4), B.reshape(sheet.high, WIDE, 4), bad.reshape(sheet.high, WIDE)
    out = np.zeros_like(D)
    for i in range(len(sheet.w)):
        (x, y), w, h = sheet.at[i], sheet.w[i], sheet.h[i]
        s = np.s_[y:y + h, x:x + w]
        d, b = D[s], B[s]
        if w * h > 1:
            g = (~bad[s]).astype(np.float32)
            if 0 < g.sum() < g.size:
                d, b = d.copy(), b.copy()
                for _ in range(40):
                    gs = cv2.blur(g, (3, 3), borderType=cv2.BORDER_REPLICATE).reshape(h, w)
                    fill = (g == 0) & (gs > 0)
                    if not fill.any():
                        break
                    for v in (d, b):
                        vs = cv2.blur(v * g[..., None], (3, 3), borderType=cv2.BORDER_REPLICATE).reshape(h, w, 4)
                        v[fill] = vs[fill] / gs[fill][:, None]
                    g[fill] = 1
            b = cv2.GaussianBlur(b, (5, 5), 1.0, borderType=cv2.BORDER_REPLICATE).reshape(h, w, 4)
        out[s] = d + b * (1.25, 1.25, 1.25, 1.0)                                      # (and what is thrown on from there: a quarter more)
    return out


def coded(L):
    return np.clip(np.round(np.sqrt(np.clip(L / MOST, 0, 1)) * 255), 0, 255).astype(np.uint8)


def glow(lines, spots):
    """The lamps as one sees them: for each corner its place, a strip's way, which corner, a strip's length (0: a round spot), colour and half its width."""
    P, D, U, V, C = [], [], [], [], []
    for kind, a, b, way, out in lines:
        col, much, k, r, bright = LINES[kind]
        if r <= 0:
            continue
        c = (*(linear(col) * bright), r)
        L = float(np.linalg.norm(b - a))
        d = (b - a) / L
        for p, u in ((a, (-1, -1)), (a, (1, -1)), (b, (1, 1)), (b, (-1, 1))):
            P.append(p)
            D.append(d)
            U.append(u)
            V.append((L, 0))
            C.append(c)
    for kind, p, way in spots:
        col, much, k, r, bright = SPOTS[kind]
        if r <= 0:
            continue
        c = (*(linear(col) * bright), r)
        for u in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            P.append(p)
            D.append((0, 1, 0))
            U.append(u)
            V.append((0, 0))
            C.append(c)
    n = len(P) // 4
    i = np.arange(n)[:, None] * 4
    return np.array(P, '<f4'), np.array(D, '<f4'), np.array(U, '<f4'), np.array(V, '<f4'), np.array(C, '<f4'), np.concatenate([i, i + 1, i + 2, i, i + 2, i + 3], 1).astype('<i4').ravel()


def for_people(spots, least=0.12, most=16.0):
    """The lamps that shine on people: x, y, z, how far each, its colour, its strength."""
    out = []
    for kind, p, way in spots:
        if kind in PEOPLE:
            col, much = SPOTS[kind][:2]
            out.append((*p, min(math.sqrt(much / least), most), *col, much))
    return np.array(out, '<f4').reshape(-1, 8)


def write(path, head, parts):
    """`parts`: key -> array; the header tells where each lies."""
    import zstandard
    blob, off = [], 0
    for k, a in parts.items():
        b = np.ascontiguousarray(a).tobytes()
        b += b'\0' * (-len(b) % 4)
        head[k] = [off, len(b)]
        blob.append(b)
        off += len(b)
    raw = b''.join(blob)
    h = json.dumps(head, separators=(',', ':')).encode()
    h += b' ' * (-len(h) % 4)
    z = zstandard.ZstdCompressor(level=19).compress(raw)
    with open(path, 'wb') as f:
        f.write(b'NITE' + struct.pack('<III', len(h), len(raw), len(z)) + h + z)
    return len(z) + len(h)

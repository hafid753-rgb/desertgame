"""From drawings to solids: walls and slabs are flat outlines (shapely) with
their openings and breaks cut out, given a thickness here. Everything is
collected per surface, with what the shaders need on each corner:
  uv      metres along and up (walls) or along x and z (floors)
  colour  the paint; alpha = the wall's top above its foot / 20
  mark    4 bytes: what it is (0 plaster, 128 concrete, 255 blocks), a number
          per house, 255 indoors, how far up the sand or the damp has come
  uv2     the place in the baked light (metres in a chart; packed later)
Triangles are wound as Godot wants them (clockwise seen from the front)."""
import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import Polygon, MultiPolygon, box

UP = np.array([0.0, 1.0, 0.0])


def polys(g):
    """The polygons of any geometry, slivers dropped."""
    if g is None or g.is_empty:
        return []
    if g.geom_type == 'Polygon':
        return [g] if g.area > 0.004 else []
    if hasattr(g, 'geoms'):
        return [p for q in g.geoms for p in polys(q)]
    return []


def triangles(p):
    """A polygon with holes as (points, triangles)."""
    t = shapely.constrained_delaunay_triangles(p)
    c = shapely.get_coordinates(t)
    if not len(c):
        return np.zeros((0, 2)), np.zeros((0, 3), int)
    c = np.round(c.reshape(-1, 4, 2)[:, :3].reshape(-1, 2), 4)
    v, inv = np.unique(c, axis=0, return_inverse=True)
    return v, inv.reshape(-1, 3)


class Chart:
    """A flat piece of wall, floor or ceiling in the baked light."""
    __slots__ = ('o', 's', 't', 'n', 'w', 'h', 'at', 'k')

    def __init__(self, o, s, t, n, w, h):
        self.o, self.s, self.t, self.n, self.w, self.h, self.at, self.k = np.array(o, float), np.array(s, float), np.array(t, float), np.array(n, float), w, h, None, -1


class Out:
    """Surfaces by name, the solid triangles, and the charts of the baked light."""

    def __init__(self):
        self.surf, self.solid, self.sand, self.charts = {}, [], [], []

    def chart(self, o, s, t, n, w, h):
        c = Chart(o, s, t, n, w, h)
        c.k = len(self.charts)
        self.charts.append(c)
        return c

    def add(self, name, P, N, T, UV, col, mark, tan, chart=None, solid=False):
        P, T = np.asarray(P, float).reshape(-1, 3), np.asarray(T, int).reshape(-1, 3)
        if not len(T):
            return
        N = np.broadcast_to(np.asarray(N, float), P.shape).copy()
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]])
        flip = (fn * N[T].sum(1)).sum(1) > 0
        T = T.copy()
        T[flip] = T[flip][:, [0, 2, 1]]
        keep = np.linalg.norm(fn, axis=1) > 1e-7
        T = T[keep]
        if solid:
            self.solid.append(P[T].reshape(-1, 3))
        if name is None:
            return
        n = len(P)
        col = np.broadcast_to(np.asarray(col, float), (n, 4))
        mark = np.broadcast_to(np.asarray(mark, float), (n, 4))
        tan = np.broadcast_to(np.asarray(tan, float), (n, 3))
        if chart is None:
            u2, k = np.zeros((n, 2)), np.full(n, -1)
        else:
            d = P - chart.o
            u2, k = np.stack([d @ chart.s, d @ chart.t], 1), np.full(n, chart.k)
        d = self.surf.setdefault(name, {k_: [] for k_ in ('P', 'N', 'T', 'UV', 'C', 'M', 'G', 'U2', 'K')} | {'n': 0})
        for key, v in (('P', P), ('N', N), ('UV', np.asarray(UV, float).reshape(-1, 2)), ('C', col), ('M', mark), ('G', tan), ('U2', u2), ('K', k)):
            d[key].append(v)
        d['T'].append(T + d['n'])
        d['n'] += n

    def merge(self, other):
        """Takes another house's surfaces in (their charts renumbered)."""
        base = len(self.charts)
        for c in other.charts:
            c.k += base
            self.charts.append(c)
        for name, s in other.surf.items():
            d = self.surf.setdefault(name, {k_: [] for k_ in ('P', 'N', 'T', 'UV', 'C', 'M', 'G', 'U2', 'K')} | {'n': 0})
            for i in range(len(s['P'])):
                pass
            for key in ('P', 'N', 'UV', 'C', 'M', 'G', 'U2'):
                d[key] += s[key]
            d['K'] += [np.where(k >= 0, k + base, k) for k in s['K']]
            d['T'] += [t + d['n'] for t in s['T']]
            d['n'] += s['n']
        self.solid += other.solid
        self.sand += other.sand

    def arrays(self, name):
        s = self.surf[name]
        return {k: np.concatenate(s[k]) for k in ('P', 'N', 'T', 'UV', 'C', 'M', 'G', 'U2', 'K')}


class Frame:
    """A flat drawing's place in space: o + a*s + b*t, its face looking along n."""

    def __init__(self, o, s, t, n):
        self.o, self.s, self.t, self.n = np.array(o, float), np.array(s, float), np.array(t, float), np.array(n, float)

    def at(self, q, d=0.0):
        q = np.asarray(q, float).reshape(-1, 2)
        return self.o + q[:, :1] * self.s + q[:, 1:] * self.t + self.n * d


def face(out, p, fr, d, side, name, col, mark, uv0=(0.0, 0.0), chart=None, solid=False):
    """One face of a plate: the outline p, d along the normal, seen from `side` (+1 or -1)."""
    for q in polys(p):
        v, t = triangles(q)
        if len(t):
            out.add(name, fr.at(v, d), fr.n * side, t, v + np.asarray(uv0), col, mark, fr.s, chart, solid)


def rim(out, p, fr, d0, d1, name, style, solid=False, skip=None):
    """The plate's edges between d0 and d1. style(mid, out2d) -> (colour, mark)
    for each stretch; skip(mid, out2d) -> True leaves one out."""
    for q in polys(p):
        for ring, sg in [(q.exterior, 1.0)] + [(r, -1.0) for r in q.interiors]:
            c = np.asarray(ring.coords)[:-1]
            if shapely.is_ccw(ring) != (sg > 0):
                c = c[::-1]
            a, b = c, np.roll(c, -1, 0)
            e = b - a
            L = np.linalg.norm(e, axis=1)
            for i in np.nonzero(L > 1e-4)[0]:
                n2 = np.array([e[i][1], -e[i][0]]) / L[i]              # out of the solid (the ring runs with it on the left)
                mid = (a[i] + b[i]) * 0.5
                if skip and skip(mid, n2):
                    continue
                col, mark = style(mid, n2)
                P = np.vstack([fr.at([a[i], b[i]], d0), fr.at([b[i], a[i]], d1)])
                n = fr.s * n2[0] + fr.t * n2[1]
                run = a[i][0] + a[i][1]
                if abs(n2[0]) > abs(n2[1]):         # an upright edge: metres up stay metres up
                    uv = [[d0, a[i][1]], [d0, b[i][1]], [d1, b[i][1]], [d1, a[i][1]]]
                    uv = np.array(uv) + [a[i][0] + 0.37, 0.0]
                else:
                    uv = [[run, d0], [run + L[i], d0], [run + L[i], d1], [run, d1]]
                    uv = np.array(uv) + [0.0, a[i][1]]
                out.add(name, P, n, [[0, 1, 2], [0, 2, 3]], uv, col, mark, np.cross(UP, n) if abs(n[1]) < 0.9 else fr.s, None, solid)


def cuboid(out, name, c, s, col, mark, yaw=0.0, solid=False, R=None, uv_scale=1.0):
    """A plain box, centre and size; R turns it."""
    if R is None:
        cy, sy = np.cos(yaw), np.sin(yaw)
        R = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    h = np.asarray(s, float) / 2
    for a in range(3):
        u, w = (a + 1) % 3, (a + 2) % 3
        for sg in (-1, 1):
            q = np.zeros((4, 3))
            q[:, a] = sg * h[a]
            q[:, u] = [-h[u], h[u], h[u], -h[u]]
            q[:, w] = [-h[w], -h[w], h[w], h[w]]
            n = np.zeros(3)
            n[a] = sg
            uv = q[:, [2, 1]] if a == 0 else (q[:, [0, 2]] if a == 1 else q[:, [0, 1]])
            t = np.zeros(3)
            t[2 if a == 0 else 0] = 1.0
            out.add(name, q @ R.T + c, R @ n, [[0, 1, 2], [0, 2, 3]], uv * uv_scale, col, mark, R @ t, None, solid)


def bar(out, a, b, r, col=(0.30, 0.17, 0.10, 0.0), name='Iron', sides=4, solid=False):
    """A rod from a to b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    d = b - a
    L = np.linalg.norm(d)
    if L < 1e-4:
        return
    d /= L
    s = np.cross(d, UP if abs(d[1]) < 0.9 else [1.0, 0, 0])
    s /= np.linalg.norm(s)
    u = np.cross(s, d)
    P, N, T, U = [], [], [], []
    for i in range(sides):
        t0, t1 = 2 * np.pi * (i + 0.5) / sides, 2 * np.pi * (i + 1.5) / sides
        o0, o1 = s * np.cos(t0) + u * np.sin(t0), s * np.cos(t1) + u * np.sin(t1)
        k = len(P)
        P += [a + o0 * r, a + o1 * r, b + o1 * r, b + o0 * r]
        m = o0 + o1
        N += [m / np.linalg.norm(m)] * 4
        T += [[k, k + 1, k + 2], [k, k + 2, k + 3]]
        U += [[0, 0], [0.1, 0], [0.1, L], [0, L]]
    out.add(name, P, np.array(N), T, U, col, (0, 0, 0, 0), d, None, solid)


def field(out, name, X, Z, H, col, mark, chart=None, solid=None, floor=None):
    """A little ground of its own: a grid of points (rows of x, z, height).
    `floor`: squares lying wholly under it are left out."""
    P = np.stack([X, H, Z], -1)
    dx, dz = np.gradient(P, axis=1), np.gradient(P, axis=0)
    N = np.cross(dz, dx)
    N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
    N[N[..., 1] < 0] *= -1
    h, w = H.shape
    i = np.arange(h * w).reshape(h, w)
    q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    if floor is not None:
        q = q[(H.reshape(-1)[q] > floor).any(1)]
    if not len(q):
        return
    T = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
    use, inv = np.unique(T, return_inverse=True)
    T = inv.reshape(-1, 3)
    P, N = P.reshape(-1, 3)[use], N.reshape(-1, 3)[use]
    out.add(name, P, N, T, P[:, [0, 2]], col, mark, (1.0, 0, 0), chart, False)
    if solid is not None:
        solid.append(P[T].reshape(-1, 3))


def soot(out, p, fr, d, side, s, y, w, h, k=1.0):
    """What a fire leaves over a window or a door: a dark tongue on the wall p
    (its drawing), above the opening whose head is at y, w wide."""
    g = box(s - w * 0.95, y - 0.35, s + w * 0.95, y + h)
    for q in polys(p.intersection(g)):
        v, t = triangles(q)
        if len(t):
            uv = np.stack([(v[:, 0] - s) / (w * 0.95), (v[:, 1] - y) / h], 1)
            out.add('Soot', fr.at(v, d + side * 0.006), fr.n * side, t, uv, (k, k, k, 1.0), (0, (s * 37.1 + y * 11.3) % 1.0 * 255, 0, 0), fr.s, None, False)


# --- how things break -------------------------------------------------------------------------------

def _hash(ix, iy, seed):
    n = (np.asarray(ix, np.int64) * 374761393 + np.asarray(iy, np.int64) * 668265263 + int(seed) * 974711) & 0xFFFFFFFF
    n = ((n ^ (n >> 13)) * 1274126177) & 0xFFFFFFFF
    return ((n ^ (n >> 16)) & 0xFFFF) / 65535.0


def noise2(x, y, seed):
    """Smooth value noise, 0..1, one feature a unit."""
    x, y = np.asarray(x, float), np.asarray(y, float)
    ix, iy = np.floor(x).astype(np.int64), np.floor(y).astype(np.int64)
    fx, fy = x - ix, y - iy
    fx, fy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b, c, d = _hash(ix, iy, seed), _hash(ix + 1, iy, seed), _hash(ix, iy + 1, seed), _hash(ix + 1, iy + 1, seed)
    return (a * (1 - fx) + b * fx) * (1 - fy) + (c * (1 - fx) + d * fx) * fy


BLOCK = (0.40, 0.20)


def fallen_blocks(p, gone, y0=0.0):
    """The blocks of a wall (0.4 x 0.2 m, laid in bond) for which gone(s, y) says
    so: a wall of blocks breaks along its joints, in steps."""
    x0, lo, x1, hi = p.bounds
    bw, bh = BLOCK
    cells = []
    k0, k1 = int(np.floor((lo - y0) / bh)), int(np.ceil((hi - y0) / bh))
    for k in range(k0, k1):
        off = bw * 0.5 * (k % 2)
        i0, i1 = int(np.floor((x0 - off) / bw)), int(np.ceil((x1 - off) / bw))
        i = np.arange(i0, i1)
        cx, cy = off + (i + 0.5) * bw, np.full(len(i), y0 + (k + 0.5) * bh)
        g = np.asarray(gone(cx, cy), bool)
        # neighbours in a row as one piece
        j = 0
        while j < len(i):
            if g[j]:
                e = j
                while e + 1 < len(i) and g[e + 1]:
                    e += 1
                cells.append(box(off + i[j] * bw, y0 + k * bh, off + (i[e] + 1) * bw, y0 + (k + 1) * bh))
                j = e + 1
            else:
                j += 1
    return shapely.union_all(cells) if cells else Polygon()


def ragged(c, r, seed, n=22, rough=0.28):
    """A round hole as concrete breaks: an uneven outline."""
    a = np.arange(n) / n * 2 * np.pi
    k = 1.0 + rough * (noise2(np.cos(a) * 2.1 + 7, np.sin(a) * 2.1 + 7, seed) * 2 - 1) + 0.5 * rough * (_hash(np.arange(n), 3, seed) * 2 - 1)
    return Polygon(np.stack([c[0] + np.cos(a) * r * k, c[1] + np.sin(a) * r * k], 1)).buffer(0)


def held(p, holds, least=0.05):
    """Only the parts of p that still hang on something (`holds`, a geometry)."""
    keep = [q for q in polys(p) if q.area > least and q.buffer(0.02).intersects(holds)]
    return MultiPolygon(keep) if keep else Polygon()

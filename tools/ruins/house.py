"""One ruined house of Nouakchott that can be walked into, drawn from its
footprint: a flat-roofed villa of cement blocks, one to three storeys, with a
corridor or a front room, a salon, bedrooms, kitchen, washroom and a stair in
a hut on the roof. Then it is broken: shells have gone through its walls, part
of the top storey is down, sand has come in on the side of the wind.
Local axes: u along the front, v into the house, y up from the ground floor."""
import math

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box

from shape import BLOCK, Frame, Out, bar, cuboid, face, fallen_blocks, field, held, noise2, polys, ragged, rim, soot, triangles

STOREY, SLAB = 3.20, 0.20                          # sixteen courses of blocks a storey
CLEAR = STOREY - SLAB
TE, TI = 0.20, 0.14
WIND = np.array([0.80, 0.60])                       # it blows towards +x +z (tools/zeina/ground.py)
PAINTS = ['e4dcc8', 'efe9dc', 'd9c39c', 'd8b48c', 'e6d6bd', 'cfae86', 'dcc8b8', 'c9b7a0', 'e9e2d2', 'd2a884', 'bfc4bc', 'd8cfa8']
INSIDE = ['dfe3d6', 'e8e0cc', 'cfdcd8', 'e6d3b8', 'd9e0e4', 'e9dcd0', 'c9d6c0', 'e3e1da']


def rgb(h):
    c = np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0
    return c


class Wall:
    def __init__(self, ax, c, s0, s1, lev, ext=0, h=CLEAR, t=None, y=None):
        self.ax, self.c, self.s0, self.s1, self.lev, self.ext, self.h = ax, c, s0, s1, lev, ext, h
        self.t = t or (TE if ext else TI)
        self.y = lev * STOREY if y is None else y
        self.holes, self.cut, self.bare = [], [], {1: [], -1: []}

    def box(self):
        return box(self.s0, 0, self.s1, self.h)

    def uv(self, s, d=0.0):
        """A place on it in plan (u, v)."""
        return (s, self.c + d) if self.ax == 'u' else (self.c + d, s)

    def plan(self):
        h = self.t / 2
        return box(self.s0, self.c - h, self.s1, self.c + h) if self.ax == 'u' else box(self.c - h, self.s0, self.c + h, self.s1)


class Room:
    def __init__(self, r, kind, lev):
        self.r, self.kind, self.lev = r, kind, lev                # (u0, v0, u1, v1) between the walls' faces
        self.open = False                                          # no roof over it by design (a patio)

    w = property(lambda s: s.r[2] - s.r[0])
    d = property(lambda s: s.r[3] - s.r[1])
    area = property(lambda s: s.w * s.d)

    def box(self, m=0.0):
        return box(self.r[0] - m, self.r[1] - m, self.r[2] + m, self.r[3] + m)


class House:
    plain = False                                      # no patches in its coat (what is only seen from afar)
    shell = False                                      # only what is seen from outside (tools/town/villa.py)
    coat = room_coat = 0                               # the walls' finish, outside and in: 0 old plaster, 20 kept, 40 painted lattice

    def __init__(self, o, U, V, W, D, floors, seed, y0, dmg=0.6, sand=0.25, clear=None, damp=0.0):
        """o: the front left corner in plan (x, z); U, V: unit vectors in plan;
        y0: height of the ground floor; clear(x, z): nothing stands there."""
        self.o, self.U, self.V, self.W, self.D = np.array(o, float), np.array(U, float), np.array(V, float), W, D
        self.floors, self.seed, self.y0, self.dmg, self.sandy, self.damp = floors, seed, y0, dmg, sand, damp
        self.clear = clear or (lambda x, z: True)
        self.rng = np.random.default_rng(seed)
        self.id = (seed * 0.6180339) % 1.0
        r = self.rng
        self.paint = rgb(PAINTS[r.integers(len(PAINTS))])
        self.block = r.random() < 0.10                             # never plastered
        self.tile = int(r.integers(3))
        self.burnt = r.random() < 0.30
        self.walls, self.rooms, self.slabs, self.stair, self.blasts = [], [], {}, None, []
        self.props, self.loot, self.doors, self.lights = [], [], [], []
        self.out = Out()
        self._plan()
        self._openings()
        self._break()
        self._emit()

    # --- places -------------------------------------------------------------------------------------
    def at(self, u, y, v):
        p = self.o + self.U * u + self.V * v
        return np.array([p[0], self.y0 + y, p[1]])

    def dir(self, du, dv):
        p = self.U * du + self.V * dv
        return np.array([p[0], 0.0, p[1]])

    def frame(self, w):
        """A wall's drawing: s along, t up, n over its middle plane."""
        if w.ax == 'u':
            return Frame(self.at(0, w.y, w.c), self.dir(1, 0), (0, 1, 0), self.dir(0, 1))
        return Frame(self.at(w.c, w.y, 0), self.dir(0, 1), (0, 1, 0), self.dir(1, 0))

    def ground(self, y):
        """A floor's drawing: u and v."""
        return Frame(self.at(0, y, 0), self.dir(1, 0), self.dir(0, 1), (0, 1, 0))

    # --- the plan -------------------------------------------------------------------------------------
    def _plan(self):
        W, D, r = self.W, self.D, self.rng
        self.patio = False
        roof_stair = self.floors > 1 or (r.random() < 0.55 and W * D > 95)
        rows = []                       # interior walls (ax, c, s0, s1), rooms (rect, kind)
        rooms = []
        a0, a1, b0, b1 = TE, W - TE, TE, D - TE
        h = TI / 2
        if W >= 10.4 and D >= 8.4:
            cw = r.uniform(1.7, 2.3)
            if self.floors == 1 and W > 13.0 and r.random() < 0.45:
                self.patio, cw = True, r.uniform(3.2, 4.4)
            need = 4.45 if roof_stair else 3.4                      # the stair lies across its band
            most = W - 2 * TE - cw - 2 * TI
            lo = max(3.6, most - 6.3)
            lb = r.uniform(lo, max(lo + 0.05, min(most - need, 5.8)))
            c0 = a0 + lb + h
            c1 = c0 + h + cw + h
            if r.random() < 0.5 and not roof_stair:
                pass
            rows += [('v', c0, b0, b1), ('v', c1, b0, b1)]
            rooms.append(((c0 + h, b0, c1 - h, b1), 'patio' if self.patio else 'hall'))
            left = self._cut(b0, b1, [None] * max(2, round((b1 - b0) / 4.3)))
            for i, (p, q) in enumerate(left):
                rooms.append(((a0, p, c0 - h, q), 'salon' if i == 0 else 'bed'))
                if i:
                    rows.append(('u', p - h, a0, c0 - h))
            n = max(2, round((b1 - b0) / 3.9))
            sizes = [None] * n
            kinds = ['bed'] * n
            if roof_stair:
                k = int(r.integers(1, n)) if n > 1 else 0
                sizes[k], kinds[k] = 2.32, 'stair'
                if b1 - b0 > 2.32 + 2.6 * (n - 1) + 2.0:
                    sizes.append(None)
                    kinds.append('bed')
            free = [i for i, x in enumerate(kinds) if x == 'bed']
            kinds[free[-1]] = 'kitchen'
            if len(free) > 2 or (len(free) == 2 and r.random() < 0.5):
                kinds[free[-2]] = 'wash' if len(free) > 2 else kinds[free[-2]]
                if kinds[free[-2]] == 'wash':
                    sizes[free[-2]] = r.uniform(1.9, 2.3)
            right = self._cut(b0, b1, sizes)
            for i, (p, q) in enumerate(right):
                rooms.append(((c1 + h, p, a1, q), kinds[i]))
                if i:
                    rows.append(('u', p - h, c1 + h, a1))
                if kinds[i] == 'stair':
                    self.stair = ('u', c1 + h, a1, p, q)
        else:
            # a front room over the whole width, small rooms behind it
            back = 4.42 if roof_stair and D - 2 * TE > 4.42 + 3.0 + TI else max(2.8, (D - 2 * TE - TI) * 0.46)
            roof_stair = roof_stair and back == 4.42
            c = b1 - back - h
            rows.append(('u', c, a0, a1))
            rooms.append(((a0, b0, a1, c - h), 'salon'))
            n = max(2, round((a1 - a0) / 3.3))
            sizes, kinds = [None] * n, ['bed'] * n
            if roof_stair:
                k = 0 if r.random() < 0.5 else n - 1
                sizes[k], kinds[k] = 2.32, 'stair'
            free = [i for i, x in enumerate(kinds) if x == 'bed']
            if free:
                kinds[free[-1]] = 'kitchen'
            for i, (p, q) in enumerate(self._cut(a0, a1, sizes)):
                rooms.append(((p, c + h, q, b1), kinds[i]))
                if i:
                    rows.append(('v', p - h, c + h, b1))
                if kinds[i] == 'stair':
                    self.stair = ('v', c + h, b1, p, q)
        for lev in range(self.floors):
            self.walls += [Wall('u', TE / 2, 0, W, lev, -1), Wall('u', D - TE / 2, 0, W, lev, 1),
                           Wall('v', TE / 2, TE, D - TE, lev, -1), Wall('v', W - TE / 2, TE, D - TE, lev, 1)]
            self.walls += [Wall(ax, c, p, q, lev) for ax, c, p, q in rows]
            for rect, kind in rooms:
                if lev and kind in ('kitchen', 'salon'):
                    kind = 'bed' if kind == 'salon' else ('kitchen' if r.random() < 0.3 else 'store')
                m = Room(rect, kind, lev)
                m.open = kind == 'patio'
                self.rooms.append(m)
        y = self.floors * STOREY
        self.parapet = r.uniform(0.55, 0.95)
        P = 0.15
        self.rails = [Wall('u', P / 2, 0, W, self.floors, -1, self.parapet, P, y), Wall('u', D - P / 2, 0, W, self.floors, 1, self.parapet, P, y),
                      Wall('v', P / 2, P, D - P, self.floors, -1, self.parapet, P, y), Wall('v', W - P / 2, P, D - P, self.floors, 1, self.parapet, P, y)]
        self.hut = []
        if self.stair:
            ax, s0, s1, c0, c1 = self.stair
            L = self.floors
            hh = 2.45
            e0, e1 = c0 - h, c1 + h
            o = 'v' if ax == 'u' else 'u'
            # the hut's back stands on the outer wall, its door looks over the roof
            self.hut = [Wall(ax, e0, s0 - TI, s1 + TE, L, 2, hh, TI, y), Wall(ax, e1, s0 - TI, s1 + TE, L, 2, hh, TI, y),
                        Wall(o, s1 + TE / 2, c0, c1, L, 2, hh, TE, y), Wall(o, s0 - h, c0, c1, L, 2, hh, TI, y)]
            self.hut[3].holes.append(dict(kind='gap', s=(c0 + c1) / 2, w=0.98, y=0.0, h=2.08))

    def _cut(self, a, b, sizes):
        """A stretch cut into rooms with walls between: fixed sizes kept, the rest shared unevenly."""
        n = len(sizes)
        left = b - a - TI * (n - 1) - sum(x for x in sizes if x)
        k = self.rng.uniform(0.85, 1.15, n)
        tot = sum(k[i] for i in range(n) if not sizes[i])
        out, p = [], a
        for i in range(n):
            w = sizes[i] or left * k[i] / max(tot, 1e-6)
            out.append((p, p + w))
            p += w + TI
        out[-1] = (out[-1][0], b)
        return out

    def _beside(self, w, m):
        """The stretch of wall w that room m shares, and on which side of it."""
        if w.lev != m.lev:
            return None
        u0, v0, u1, v1 = m.r
        a, b, p, q = (u0, u1, v0, v1) if w.ax == 'u' else (v0, v1, u0, u1)
        side = -1 if abs(q - (w.c - w.t / 2)) < 0.03 else (1 if abs(p - (w.c + w.t / 2)) < 0.03 else 0)
        if not side:
            return None
        a, b = max(a, w.s0), min(b, w.s1)
        return (a, b, side) if b - a > 0.3 else None

    # --- doors and windows ------------------------------------------------------------------------------
    def _openings(self):
        r = self.rng
        # the inner doors
        for lev in range(self.floors):
            rooms = [m for m in self.rooms if m.lev == lev]
            hub = next(m for m in rooms if m.kind in ('hall', 'patio')) if any(m.kind in ('hall', 'patio') for m in rooms) else rooms[0]
            for w in [w for w in self.walls if w.lev == lev and not w.ext]:
                here = [(m, self._beside(w, m)) for m in rooms]
                here = [(m, b) for m, b in here if b]
                for m, (a, b, side) in here:
                    other = [(n, c) for n, c in here if c[2] == -side and min(b, c[1]) - max(a, c[0]) > 1.3]
                    if not other or side < 0:
                        continue
                    for n, c in other:
                        lo, hi = max(a, c[0]), min(b, c[1])
                        main = hub in (m, n)
                        if not main and r.random() > 0.22:
                            continue
                        k = m if n is hub else n
                        if main and k.kind == 'stair':
                            # onto the landing in front of the flights
                            s = (lo + hi) / 2
                            w.holes.append(dict(kind='door', s=s, w=1.06, y=0.0, h=2.12, rooms=(m, n)))
                            continue
                        if not main and 'stair' in (m.kind, n.kind):
                            continue
                        wide = main and k.kind == 'salon' and hi - lo > 3.4 and r.random() < 0.7
                        width = r.uniform(1.7, 2.2) if wide else (1.0 if k.kind == 'wash' else 1.08)
                        s = r.uniform(lo + width / 2 + 0.28, max(lo + width / 2 + 0.29, hi - width / 2 - 0.28))
                        w.holes.append(dict(kind='arch' if wide else 'door', s=s, w=width, y=0.0, h=2.45 if wide else 2.12, rooms=(m, n)))
        # the street door and the back door
        hub = [m for m in self.rooms if m.lev == 0 and m.kind in ('hall', 'patio')]
        hub = hub[0] if hub else self.rooms[0]
        front, back = self.walls[0], self.walls[1]
        a, b, _ = self._beside(front, hub)
        s = (a + b) / 2 if b - a < 5.0 else r.uniform(a + 1.4, b - 1.4)
        front.holes.append(dict(kind='entry', s=s, w=1.16, y=0.0, h=2.2, rooms=(hub, None)))
        x = self._beside(back, hub)
        if x and r.random() < 0.65:
            back.holes.append(dict(kind='entry', s=(x[0] + x[1]) / 2, w=1.1, y=0.0, h=2.15, rooms=(hub, None)))
        if not x:
            m = [m for m in self.rooms if m.lev == 0 and m.kind == 'kitchen']
            if m and r.random() < 0.6:
                x = self._beside(back, m[0])
                if x:
                    back.holes.append(dict(kind='entry', s=(x[0] + x[1]) / 2, w=1.06, y=0.0, h=2.12, rooms=(m[0], None)))
        # windows
        for w in [w for w in self.walls if w.ext]:
            fr = self.frame(w)
            for m in self.rooms:
                x = self._beside(w, m)
                if not x:
                    continue
                a, b, _ = x
                if m.kind == 'wash':
                    want = [((a + b) / 2, 0.55, 1.95, 0.55)]
                elif m.kind == 'stair':
                    want = [((a + b) / 2, 0.80, 1.25, 1.35)]
                else:
                    big = m.kind == 'salon' or (w is self.walls[0] and r.random() < 0.4)
                    ww, wh, sill = (1.55, 1.40, 0.88) if big else (1.20, 1.15, 0.95)
                    n = max(1, int((b - a) / (ww + 1.75)))
                    want = [(a + (b - a) * (i + 0.5) / n, ww, sill, wh) for i in range(n)] if b - a > ww + 0.5 else []
                for s, ww, sill, wh in want:
                    if r.random() < 0.10 or any(abs(s - q['s']) < (ww + q['w']) / 2 + 0.3 for q in w.holes):
                        continue
                    p = fr.at([[s, 1.5]], w.ext * (TE / 2 + 0.9))[0]
                    if not self.clear(p[0], p[2]):
                        continue
                    kind = 'window'
                    if r.random() < 0.09 and m.kind not in ('salon',):
                        kind = 'walled'                  # bricked up by whoever held the house
                    w.holes.append(dict(kind=kind, s=s, w=ww, y=sill, h=wh, rooms=(m, None)))

    # --- what has happened to it -----------------------------------------------------------------------------
    def _break(self):
        r, W, D = self.rng, self.W, self.D
        st = self._stair_box()
        n = int(r.integers(1, 3)) + (1 if self.dmg > 0.6 else 0) + (1 if self.dmg > 0.85 else 0)
        tries = 0
        while len(self.blasts) < n and tries < 60:
            tries += 1
            side = int(r.integers(4))
            w = self.walls[side]
            L = w.s1 - w.s0
            s = w.s0 + L * (r.uniform(0.05, 0.95) if r.random() < 0.5 else r.choice([0.06, 0.94]))
            lev = int(r.integers(self.floors))
            rad = r.uniform(1.15, 1.75) + 0.7 * self.dmg * r.random()
            y = lev * STOREY + r.choice([r.uniform(0.9, 1.6), r.uniform(2.3, 3.3)])
            u, v = w.uv(s)
            if st is not None and Point(u, v).distance(st) < rad + 0.25:
                continue
            if any(math.hypot(u - q[0], v - q[1]) < rad + q[3] + 0.6 for q in self.blasts):
                continue
            self.blasts.append((u, v, y, rad, int(r.integers(1 << 30))))
        # the top storey: gone beyond a line
        self.gone = None
        if r.random() < 0.35 + 0.55 * self.dmg:
            for _ in range(40):
                a = r.uniform(0, 2 * math.pi)
                nx, nz = math.cos(a), math.sin(a)
                c = np.array([W / 2, D / 2])
                off = r.uniform(-0.05, 0.28) * min(W, D)
                if st is None or min((x - c[0]) * nx + (z - c[1]) * nz for x, z in st.exterior.coords) < off - 1.2 and max((x - c[0]) * nx + (z - c[1]) * nz for x, z in st.exterior.coords) < off - 0.6:
                    self.gone = (nx, nz, c[0] * nx + c[1] * nz + off, int(r.integers(1 << 30)))
                    break

    def _stair_box(self):
        if not self.stair:
            return None
        ax, s0, s1, c0, c1 = self.stair
        return box(s0, c0, s1, c1) if ax == 'u' else box(c0, s0, c1, s1)

    def _limit(self, u, v):
        """How high the top storey still stands at a place (above its floor)."""
        if self.gone is None:
            return np.full(np.shape(u), 99.0)
        nx, nz, off, sd = self.gone
        d = np.asarray(u) * nx + np.asarray(v) * nz - off
        k = noise2(np.asarray(u) * 0.9, np.asarray(v) * 0.9, sd)
        low = 0.25 + 1.5 * noise2(np.asarray(u) * 0.55 + 9, np.asarray(v) * 0.55, sd + 1) ** 2
        return np.where(d < 0, 99.0, np.maximum(3.3 + 1.2 * k - d * (1.6 + 1.2 * k), low))

    def _blown(self, w, extra=0.0):
        """Which places of a wall's drawing are gone."""
        def f(s, y):
            u, v = w.uv(np.asarray(s, float))
            g = np.zeros(np.shape(s), bool)
            for bu, bv, by, rad, sd in self.blasts:
                q = np.sqrt((u - bu) ** 2 + (v - bv) ** 2 + ((w.y + y) - by) ** 2)
                g |= q < rad * (0.86 + 0.34 * noise2(np.asarray(s) * 1.7, np.asarray(y) * 2.3, sd)) + extra
            if self.gone is not None and w.lev >= self.floors - 1 and w not in self.hut:
                lim = self._limit(u, v) - (STOREY if w.lev == self.floors else 0.0)
                g |= np.asarray(y) > lim - extra
            return g
        return f

    def _slab_gone(self, y, lev):
        """What is missing of the slab at height y (its top)."""
        g = []
        for bu, bv, by, rad, sd in self.blasts:
            dy = abs(by - (y - SLAB / 2))
            if dy < rad * 0.95:
                g.append(ragged((bu, bv), math.sqrt(rad * rad - dy * dy) * 1.05, sd))
        if self.gone is not None and lev == self.floors:
            nx, nz, off, sd = self.gone
            t = np.arange(-24, 24.1, 0.55)
            k = off + 0.35 + 1.3 * (noise2(t * 0.7, t * 0 + 3, sd + 5) - 0.35) + 0.25 * (noise2(t * 2.9, t * 0, sd + 6) - 0.5)
            line = np.stack([nx * k - nz * t, nz * k + nx * t], 1)
            far = np.array([nx, nz]) * 60
            g.append(Polygon(np.vstack([line, line[::-1] + far])).buffer(0))
        return shapely.union_all(g) if g else Polygon()

    # --- drawing it ------------------------------------------------------------------------------------------
    def _emit(self):
        r = self.rng
        W, D = self.W, self.D
        whole = box(0, 0, W, D)
        st = self._stair_box()
        well = None
        if st is not None:
            ax, s0, s1, c0, c1 = self.stair
            well = box(s0 + 1.0, c0, s1, c1) if ax == 'u' else box(c0, s0 + 1.0, c1, s1)
        patio = [m.box() for m in self.rooms if m.open]
        # the walls that still stand, storey by storey, each on what is under it
        stand = {}
        slabs = {0: whole}
        for lev in range(self.floors + 1):
            if lev:
                y = lev * STOREY
                gone_ = self._slab_gone(y, lev)
                # (over a wall that still stands the slab stays)
                below = [self._top(w, stand[w]).buffer(0.03, join_style='mitre') for w in self.walls if w.lev == lev - 1 and w.ext]
                if below and not gone_.is_empty:
                    gone_ = gone_.difference(shapely.union_all(below))
                sl = whole.difference(gone_)
                if well is not None:
                    sl = sl.difference(well)
                for p in patio:
                    sl = sl.difference(p)
                tops = [w.plan().intersection(self._top(w, stand[w])) for w in self.walls if w.lev == lev - 1]
                slabs[lev] = held(sl, shapely.union_all([t for t in tops if not t.is_empty]) if tops else Polygon(), 0.5)
            here = [w for w in self.walls + self.rails + self.hut if w.lev == lev]
            for w in here:
                p = w.box()
                for q in w.holes:
                    p = p.difference(q['cut'] if 'cut' in q else box(q['s'] - q['w'] / 2, q['y'] - (0.001 if q['y'] == 0 else 0), q['s'] + q['w'] / 2, q['y'] + q['h']))
                gone = fallen_blocks(w.box(), self._blown(w))
                if lev:
                    gone = gone.union(self._unheld(w, slabs[lev], [x for x in self.walls if x.lev == lev - 1], stand))
                w.cutter = gone
                p = p.difference(gone)
                foot = LineString([(w.s0, 0.0), (w.s1, 0.0)])
                stand[w] = held(p, foot, 0.06)
        self.stand, self.slabs = stand, slabs
        for w in self.walls + self.rails + self.hut:
            self._wall(w, stand[w])
        self._slabs(slabs, well)
        if self.stair:
            self._stairs()
        self._sand()
        self._heaps()

    def _top(self, w, p):
        """Where a wall still reaches the slab above it, in plan."""
        g = p.intersection(LineString([(w.s0, w.h - 0.05), (w.s1, w.h - 0.05)]))
        segs = [q for q in (g.geoms if hasattr(g, 'geoms') else [g]) if q.length > 0.15]
        h = w.t / 2
        return shapely.union_all([box(q.bounds[0], w.c - h, q.bounds[2], w.c + h) if w.ax == 'u' else box(w.c - h, q.bounds[0], w.c + h, q.bounds[2]) for q in segs]) if segs else Polygon()

    def _unheld(self, w, slab, below, stand):
        """A wall with nothing under it falls, but for what corbels out."""
        base = shapely.union_all([slab] + [self._top(x, stand[x]) for x in below])
        a, b = w.uv(w.s0), w.uv(w.s1)
        line = LineString([a, b])
        g = line.difference(base.buffer(0.04))
        out = []
        for q in (g.geoms if hasattr(g, 'geoms') else [g]):
            if q.length < 0.5:
                continue
            i = 0 if w.ax == 'u' else 1
            xs = [c[i] for c in q.coords]
            lo, hi = min(xs), max(xs)
            sd = int(self.seed * 13 + w.c * 7)
            el, er = lo > w.s0 + 0.05, hi < w.s1 - 0.05

            def f(s, y, lo=lo, hi=hi, el=el, er=er):
                dl = (s - lo) if el else 99.0
                dr = (hi - s) if er else 99.0
                return (np.minimum(dl, dr) > 0.15 + 0.35 * noise2(s * 2, y * 2, sd)) & (s > lo - 0.1) & (s < hi + 0.1)
            out.append(fallen_blocks(w.box(), f))
        return shapely.union_all(out) if out else Polygon()

    def _paint_of(self, w, side):
        """The colour and marks of one face of a wall."""
        rail = w in self.rails or w in self.hut
        out = w.ext == side or rail
        if out:
            tall = (self.floors * STOREY + self.parapet) if not (w in self.hut) else self.floors * STOREY + 2.45
            c = self.paint
            return (*c, min(tall / 20.0, 1.0)), 0
        k = int(abs(hash((self.seed, w.lev, round(w.c, 2), w.ax, side))) % len(INSIDE))
        return (*rgb(INSIDE[k]), 0.15), 1

    def coat_of(self, w):
        return self.coat

    def _room_at(self, w, s, side):
        for m in self.rooms:
            x = self._beside(w, m)
            if x and x[2] == side and x[0] - 0.08 <= s <= x[1] + 0.08:
                return m
        return None

    def _wall(self, w, p):
        if p.is_empty:
            return
        fr = self.frame(w)
        h = w.t / 2
        gid = self.id
        near = w.cutter
        up0 = w.y + 0.2                                    # metres above the ground outside
        run = 0.8 * round(w.c * 3.1 / 0.8)                 # (whole pairs of blocks: the joints stay on the breaks)
        broken = near.buffer(0.03, join_style='mitre') if not near.is_empty else None
        dampk = self.damp
        for side in (1, -1):
            outside = w.ext == side or w in self.rails or w in self.hut
            if self.shell and not outside:
                continue
            # where the coat is off: round the breaks, and here and there
            off = []
            if not near.is_empty:
                off.append(near.buffer(0.10, join_style='mitre').union(fallen_blocks(w.box(), self._blown(w, 0.30 if side == 1 else 0.24))))
            for _ in range(0 if self.plain else int(self.rng.integers(0, 3 if outside else 2))):
                off.append(ragged((self.rng.uniform(w.s0, w.s1), self.rng.uniform(0, w.h)), self.rng.uniform(0.25, 0.8), int(self.rng.integers(1 << 30)), 18, 0.5))
            off = shapely.union_all(off) if off else Polygon()
            if self.block and outside:
                off = w.box()
            sheets = [(p.difference(off), 0), (p.intersection(off), 255)]
            if outside:
                col, inn = self._paint_of(w, side)
                for q, kind in sheets:
                    face(self.out, q, fr, side * h, side, 'Wall', col, (kind or self.coat_of(w), gid * 255, 0, dampk * 255), (run + 0.2, up0))
            else:
                # one sheet per room, so that each room has its own paint and light
                spans = []
                for m in self.rooms:
                    x = self._beside(w, m)
                    if x and x[2] == side:
                        spans.append((x[0], x[1], m))
                rest = p
                for a, b, m in spans:
                    cut = box(a - 0.001, -1, b + 0.001, 9)
                    k = rgb(INSIDE[int((self.seed * 7 + (self.rooms.index(m) * 5)) % len(INSIDE))])
                    if m.open:
                        k = self.paint
                    ch = self.out.chart(fr.at([[a, 0]], side * h)[0], fr.s, fr.t, fr.n * side, b - a, w.h)
                    for q, kind in sheets:
                        face(self.out, q.intersection(cut), fr, side * h, side, 'Wall', (*k, 0.15), (kind or self.room_coat, gid * 255, 255 if not m.open else 128, dampk * 255), (run, 0.0), ch)
                    rest = rest.difference(cut)
                if not rest.is_empty:
                    face(self.out, rest, fr, side * h, side, 'Wall', (*rgb(INSIDE[0]), 0.15), (255, gid * 255, 255, 0))
        # its edges: plaster in the doorways, blocks where it broke
        def style(mid, n2):
            if broken is not None and broken.contains(Point(mid[0], mid[1])):
                return (0.62, 0.58, 0.52, 0.5), (255, gid * 255, 0, 0)
            return self._edge(w, mid, n2)
        rim(self.out, p, fr, -h, h, 'Wall', style, False, lambda mid, n2: self._unseen(w, mid, n2))
        for q in w.holes:
            self._fill(w, fr, q, near)
        if self.burnt and w.ext and w not in self.rails and w not in self.hut:
            for q in w.holes:
                if q['kind'] != 'walled' and not near.intersects(box(q['s'] - 0.2, q['y'], q['s'] + 0.2, q['y'] + q['h'])) and self.rng.random() < 0.8:
                    soot(self.out, p, fr, w.ext * h, w.ext, q['s'], q['y'] + q['h'], q['w'], self.rng.uniform(1.1, 2.2))

    def _edge(self, w, mid, n2):
        """Paint and coat of a wall's edge where nothing broke it."""
        return (*self.paint, 0.5), (0, self.id * 255, 64 if w.ext else 255, 0)              # (64: half in, half out)

    def _unseen(self, w, mid, n2):
        """Edges of a wall that are not drawn: those it stands on."""
        return n2[1] < -0.9 and mid[1] < 0.02

    def _fill(self, w, fr, q, near):
        """What is in a doorway or a window: grilles, frames, blocks, leaves."""
        r = self.rng
        g = box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h'])
        hit = near.intersects(g.buffer(0.12))
        q['hit'] = hit
        out = w.ext or 1
        h = w.t / 2
        ex = fr.n * out
        if q['kind'] == 'walled':
            p = g
            if hit or r.random() < 0.35:
                p = g.difference(fallen_blocks(g, lambda s, y: noise2(s * 1.6, y * 1.9, self.seed + 5) + (y - g.bounds[1]) * 0.16 > 0.62, g.bounds[1]))
            for side in (1, -1):
                face(self.out, p, fr, side * 0.07, side, 'Wall', (0.62, 0.58, 0.52, 0.15), (255, self.id * 255, 255 if side != out else 0, 0), (q['s'], q['y']))
            rim(self.out, p, fr, -0.07, 0.07, 'Wall', lambda m, n: ((0.6, 0.56, 0.5, 0.15), (255, 0, 0, 0)))
            return
        if q['kind'] == 'window':
            if not hit:
                # the sill, and a grille of flat iron, sometimes torn off
                P = fr.at([[q['s'], q['y'] - 0.03]], out * (h + 0.02))[0]
                self._box(P, fr.s, ex, (q['w'] + 0.16, 0.06, 0.16), 'Wall', (*np.minimum(self.paint * 1.05, 1.0), 0.3), (128, self.id * 255, 0, 0))
                q['grille'] = r.random() < (0.62 if w.lev == 0 else 0.42)
                if q['grille']:
                    self._grille(fr, q, out * (h - 0.055))
                elif r.random() < 0.7:
                    self._frame(fr, q, out * (h - 0.09))
            return
        if q['kind'] in ('entry', 'door'):
            q['leaf'] = not hit
            c = fr.at([[q['s'], 0.0]], 0.0)[0]
            if q['kind'] == 'door':
                # it turns into the room, so that the passage stays free; the stairs have only their doorway
                over, under = (m.kind for m in q['rooms'])
                ex = fr.n * (-1 if under in ('hall', 'patio') and over not in ('hall', 'patio') else 1)
                hit = hit or 'stair' in (over, under)
            self.doors.append(dict(kind='street' if q['kind'] == 'entry' else 'room', at=c, along=fr.s.copy(), out=ex.copy(), w=q['w'], h=q['h'], hit=bool(hit), lev=w.lev))

    def _box(self, c, s, n, size, name, col, mark, solid=False):
        R = np.stack([s, np.array([0, 1.0, 0]), n], 1)
        cuboid(self.out, name, c, size, col, mark, R=R, solid=solid)

    def _grille(self, fr, q, d):
        r = self.rng
        a, b, y0, y1 = q['s'] - q['w'] / 2 + 0.02, q['s'] + q['w'] / 2 - 0.02, q['y'] + 0.02, q['y'] + q['h'] - 0.02
        col = (*rgb(['3d5a4a', '2f4a63', '6b3b2c', '4a4038', '8a8577'][int(self.seed) % 5]), 0.0)
        P = lambda s, y: fr.at([[s, y]], d)[0]
        for s in (a, b):
            bar(self.out, P(s, y0), P(s, y1), 0.013, col, sides=4)
        for y in (y0, y1, y0 + (y1 - y0) * 0.36, y0 + (y1 - y0) * 0.70):
            bar(self.out, P(a, y), P(b, y), 0.012, col, sides=4)
        n = max(3, int(round((b - a) / 0.135)))
        miss = r.random() < 0.3
        for i in range(1, n):
            if miss and 0.25 < i / n < 0.75 and r.random() < 0.6:
                continue
            s = a + (b - a) * i / n
            bar(self.out, P(s, y0), P(s, y1), 0.008, col, sides=4)
        q['bars'] = True
        A, B = P(a, y0), P(b, y0)
        up = np.array([0, y1 - y0, 0])
        self.out.solid.append(np.array([A, B, B + up, A, B + up, A + up]))

    def _frame(self, fr, q, d):
        """An aluminium frame with what is left of its panes."""
        r = self.rng
        a, b, y0, y1 = q['s'] - q['w'] / 2, q['s'] + q['w'] / 2, q['y'], q['y'] + q['h']
        col = (0.52, 0.53, 0.52, 0.0)
        P = lambda s, y: fr.at([[s, y]], d)[0]
        for s in (a + 0.02, (a + b) / 2, b - 0.02):
            bar(self.out, P(s, y0), P(s, y1), 0.022, col, sides=4)
        for y in (y0 + 0.02, y1 - 0.02):
            bar(self.out, P(a, y), P(b, y), 0.022, col, sides=4)
        for i in range(2):
            if r.random() < 0.45:
                continue
            x0, x1 = a + 0.03 + i * (b - a) / 2, a + (i + 1) * (b - a) / 2 - 0.02
            # shards left along the foot and one side
            n = 7
            t = np.linspace(x0, x1, n)
            top = y0 + 0.04 + (y1 - y0) * np.clip(r.uniform(0.02, 0.5) * r.random(n) + (0.5 if r.random() < 0.3 else 0.0) * np.abs(np.linspace(-1, 1, n)), 0.01, 0.95)
            p = Polygon(np.vstack([[x0, y0 + 0.02], np.stack([t, top], 1), [x1, y0 + 0.02]])).buffer(0)
            for side in (1, -1):
                face(self.out, p, fr, d, side, 'Pane', (0.5, 0.56, 0.55, 0.5), (0, 0, 0, 0))

    def _slabs(self, slabs, well):
        r = self.rng
        gid = self.id * 255
        for lev in range(self.floors + 1):
            y = lev * STOREY
            sl = slabs[lev]
            fr = self.ground(y)
            if sl.is_empty:
                continue
            thick = SLAB if lev else 0.45
            roof = lev == self.floors
            left = sl
            if not roof:
                for m in [m for m in self.rooms if m.lev == lev]:
                    p = sl.intersection(m.box(0.02))
                    ch = self.out.chart(fr.at([[m.r[0], m.r[1]]], 0)[0], fr.s, fr.t, (0, 1, 0), m.w, m.d)
                    kind = {'wash': 3, 'kitchen': (self.tile + 1) % 3, 'patio': 4, 'store': 4, 'stair': 4}.get(m.kind, self.tile)
                    face(self.out, p, fr, 0.0, 1, 'Floor', (1, 1, 1, self.sandy), (kind * 40, gid, 255 if not m.open else 128, self.damp * 255), (0, 0), ch, False)
                    left = left.difference(m.box(0.02))
                face(self.out, left, fr, 0.0, 1, 'Floor', (1, 1, 1, self.sandy), (160, gid, 255, 0))
            else:
                hut = self._stair_box()
                face(self.out, sl if hut is None else sl.difference(hut), fr, 0.0, 1, 'Floor', (1, 1, 1, min(1.0, self.sandy + 0.35)), (200, gid, 0, 0))
                if hut is not None:
                    face(self.out, sl.intersection(hut), fr, 0.0, 1, 'Floor', (1, 1, 1, self.sandy), (160, gid, 255, 0))
            if lev:
                under = [m for m in self.rooms if m.lev == lev - 1]
                left = sl
                for m in under:
                    p = sl.intersection(m.box(0.0))
                    ch = self.out.chart(fr.at([[m.r[0], m.r[1]]], -thick)[0], fr.s, fr.t, (0, -1, 0), m.w, m.d)
                    face(self.out, p, fr, -thick, -1, 'Wall', (0.80, 0.78, 0.73, 0.15), (self.room_coat if lev % 2 or self.room_coat else 128, gid, 255, self.damp * 160), (3.3, 1.7), ch)
                    left = left.difference(m.box(0.0))
                face(self.out, left, fr, -thick, -1, 'Wall', (0.6, 0.57, 0.52, 0.15), (128, gid, 0, 0))
            edge = box(0, 0, self.W, self.D).exterior

            def style(mid, n2, edge=edge, lev=lev):
                if lev and edge.distance(Point(mid)) < 0.02 and not self.block:
                    return (*self.paint, (self.floors * STOREY + self.parapet) / 20.0), (0, gid, 0, 0)
                return (0.62, 0.59, 0.54, 0.3), (128, gid, 0, 0)
            for q in polys(sl):
                rim(self.out, q, fr, -thick, 0.0, 'Wall', style)
            # the iron that hangs out of the broken edges
            if lev:
                hole = self._slab_gone(y, lev)
                self._iron(sl, hole, y - SLAB / 2)
        # the hut's own roof
        if self.stair:
            ax, s0, s1, c0, c1 = self.stair
            p = box(s0 - TI - 0.15, c0 - TI - 0.15, s1 + TE + 0.05, c1 + TI + 0.15) if ax == 'u' else box(c0 - TI - 0.15, s0 - TI - 0.15, c1 + TI + 0.15, s1 + TE + 0.05)
            fr = self.ground(self.floors * STOREY + 2.45 + 0.16)
            face(self.out, p, fr, 0.0, 1, 'Floor', (1, 1, 1, 0.8), (200, gid, 0, 0))
            face(self.out, p, fr, -0.16, -1, 'Wall', (0.78, 0.75, 0.70, 0.15), (0, gid, 255, 0))
            rim(self.out, p, fr, -0.16, 0.0, 'Wall', lambda m, n: ((*self.paint, 0.5), (0, gid, 0, 0)))

    def _iron(self, sl, hole, y):
        r = self.rng
        if hole.is_empty or sl.is_empty:
            return
        b = sl.boundary.intersection(hole.buffer(0.02))
        b = shapely.line_merge(b) if b.geom_type == 'MultiLineString' else b
        inner = box(0.05, 0.05, self.W - 0.05, self.D - 0.05)
        for ln in (b.geoms if hasattr(b, 'geoms') else [b]):
            if ln.geom_type != 'LineString' or ln.length < 0.4:
                continue
            n = int(ln.length / 0.24)
            for i in range(n):
                if r.random() < 0.35:
                    continue
                c = ln.interpolate((i + r.uniform(0.2, 0.8)) * 0.24)
                if not inner.contains(c):
                    continue
                q = ln.interpolate(min(ln.length, (i + 0.9) * 0.24))
                tx, tz = q.x - c.x, q.y - c.y
                L = math.hypot(tx, tz)
                if L < 1e-3:
                    continue
                nx, nz = tz / L, -tx / L
                if sl.contains(Point(c.x + nx * 0.08, c.y + nz * 0.08)):
                    nx, nz = -nx, -nz
                a = self.at(c.x, y + r.uniform(-0.05, 0.05), c.y)
                d = self.dir(nx + r.uniform(-0.3, 0.3), nz + r.uniform(-0.3, 0.3))
                l = r.uniform(0.12, 0.75)
                m = a + d * l * 0.55 - np.array([0, r.uniform(0.0, 0.10), 0])
                e = m + d * l * 0.45 * r.uniform(0.2, 1.0) - np.array([0, l * r.uniform(0.05, 0.55), 0])
                bar(self.out, a - d * 0.05, m, 0.007, sides=3)
                bar(self.out, m, e, 0.007, sides=3)

    # --- the stairs: two flights round a landing --------------------------------------------------------------------
    def _stairs(self):
        ax, s0, s1, c0, c1 = self.stair
        gid = self.id * 255
        half = (c1 - c0) / 2
        wide = half - 0.05
        tread, rise = 0.29, STOREY / 18
        x0 = s0 + 1.0
        x1 = x0 + 8 * tread
        along = self.dir(1, 0) if ax == 'u' else self.dir(0, 1)
        over = self.dir(0, 1) if ax == 'u' else self.dir(1, 0)
        P = lambda s, y, c: self.at(s, y, c) if ax == 'u' else self.at(c, y, s)
        col, mark = (0.70, 0.67, 0.61, 0.15), (128, gid, 255, 0)
        self.flights = []                                 # [foot, head] of each, in its middle: the ways of the dead go by them
        for lev in range(self.floors):
            y = lev * STOREY
            m = next(q for q in self.rooms if q.lev == lev and q.kind == 'stair')
            for k in range(2):
                pts = []
                if k == 0:
                    pts = [(x0, 0.0)]
                    for i in range(9):
                        pts += [(x0 + i * tread, (i + 1) * rise)] + ([(x0 + (i + 1) * tread, (i + 1) * rise)] if i < 8 else [])
                    pts += [(x1 + 0.02, 9 * rise), (x1 + 0.02, 9 * rise - 0.20), (x0 + 0.24, 0.0)]
                    a = c0
                else:
                    pts = [(x1, 9 * rise)]
                    for i in range(9):
                        pts += [(x1 - i * tread, (i + 10) * rise)] + ([(x1 - (i + 1) * tread, (i + 10) * rise)] if i < 8 else [])
                    pts += [(x0 - 0.02, 18 * rise), (x0 - 0.02, 18 * rise - 0.20), (x1 - 0.24, 9 * rise)]
                    pts += [(x1, 9 * rise - 0.02)]
                    a = c1 - wide
                p = Polygon(pts).buffer(0)
                fr = Frame(P(0, y, a) if ax == 'u' else P(0, y, a), along, (0, 1, 0), over)
                for d, side in ((0.0, -1), (wide, 1)):
                    face(self.out, p, fr, d, side, 'Wall', col, mark)
                rim(self.out, p, fr, 0.0, wide, 'Wall', lambda mid, n: (col, mark))
                # the feet run on a slope
                ya, yb = (0.0, 9 * rise) if k == 0 else (9 * rise, 18 * rise)
                xa, xb = (x0 - tread, x1) if k == 0 else (x1 + tread, x0)
                A, B, C, E = P(xa, y + ya, a), P(xb, y + yb, a), P(xb, y + yb, a + wide), P(xa, y + ya, a + wide)
                on = 1 if xb > xa else -1
                self.flights.append([np.round(P(q, y + h, a + wide / 2), 2).tolist() for q, h in ((xa - 0.20 * on, ya), (xb + 0.34 * on, yb))])
                self.out.solid.append(np.array([A, B, C, A, C, E]))
                dn = np.array([0, 0.22, 0])
                self.out.solid.append(np.array([A - dn, C - dn, B - dn, A - dn, E - dn, C - dn]))
                self.out.solid.append(np.array([A, B, B - dn, A, B - dn, A - dn, E, C, C - dn, E, C - dn, E - dn]))
            # the landing
            p = box(x1, c0, s1 + 0.02, c1) if ax == 'u' else box(c0, x1, c1, s1 + 0.02)
            fr = self.ground(y + 9 * rise)
            face(self.out, p, fr, 0.0, 1, 'Wall', col, mark)
            face(self.out, p, fr, -0.18, -1, 'Wall', col, mark)
            rim(self.out, p, fr, -0.18, 0.0, 'Wall', lambda mid, n: (col, mark))
            # a rail of iron on the inner side
            iron = (0.24, 0.21, 0.19, 0.0)
            c = (c0 + c1) / 2
            for (xa, ya), (xb, yb) in (((x0 + 0.1, rise), (x1, 9 * rise)), ((x1, 9 * rise), (x0 + 0.1, 18 * rise))):
                off = -0.05 if ya < yb and xa < xb else 0.05
                bar(self.out, P(xa, y + ya + 0.88, c + off), P(xb, y + yb + 0.88, c + off), 0.018, iron, sides=5)
                for i in range(0, 9, 2):
                    f = i / 8
                    s, z = xa + (xb - xa) * f, y + ya + (yb - ya) * f
                    bar(self.out, P(s, z - 0.02, c + off), P(s, z + 0.88, c + off), 0.010, iron, sides=4)

    # --- sand and rubble -------------------------------------------------------------------------------------------------
    def _sand(self):
        """Drifts in the rooms, behind the openings on the side of the wind."""
        lying = {}
        for m in self.rooms:
            if m.lev and self.sandy < 0.5 or m.kind == 'stair':
                continue
            u0, v0, u1, v1 = m.r
            nu, nv = max(4, int((u1 - u0) / 0.30)), max(4, int((v1 - v0) / 0.30))
            X, Z = np.meshgrid(np.linspace(u0 - 0.04, u1 + 0.04, nu + 1), np.linspace(v0 - 0.04, v1 + 0.04, nv + 1))
            H = np.zeros_like(X)
            for w in self.walls:
                x = self._beside(w, m)
                if not x:
                    continue
                n = self.dir(0, 1) if w.ax == 'u' else self.dir(1, 0)
                into = -(n[0] * w.ext * WIND[0] + n[2] * w.ext * WIND[1]) if w.ext else 0.12
                gaps = [(q['s'], q['w'], 0.35 if q['kind'] == 'window' else 1.0) for q in w.holes if q['kind'] != 'walled' and x[0] - 0.1 < q['s'] < x[1] + 0.1]
                for bu, bv, by, rad, sd in self.blasts:
                    s, d = (bu, abs(bv - w.c)) if w.ax == 'u' else (bv, abs(bu - w.c))
                    if d < rad * 0.6 and by - w.y < rad + 0.5 and x[0] - 0.5 < s < x[1] + 0.5 and by - w.y > -0.2:
                        gaps.append((s, rad * 1.5, 1.2))
                k = np.clip(0.25 + into, 0.05, 1.2)
                for s, gw, amt in gaps:
                    a, d = (X - s, np.abs(Z - w.c)) if w.ax == 'u' else (Z - s, np.abs(X - w.c))
                    reach = 0.9 + 2.6 * self.sandy
                    H += amt * k * (0.10 + 1.15 * self.sandy) * np.exp(-(a / (gw * 0.75 + d * 0.35)) ** 2) * np.exp(-np.clip(d - 0.15, 0, None) / reach) * (0.6 + 0.8 * noise2(X * 0.9, Z * 0.9, self.seed + 3))
            if m.open:
                H += self.sandy * 0.9 * noise2(X * 0.35 + 3, Z * 0.35, self.seed + 9)
            # along the walls a little lies everywhere
            e = np.minimum(np.minimum(X - u0, u1 - X), np.minimum(Z - v0, v1 - Z))
            H += self.sandy * 0.22 * np.exp(-np.clip(e, 0, None) / 0.35) * noise2(X * 1.3, Z * 1.3, self.seed + 4)
            H = H - 0.045 - 0.05 * noise2(X * 2.2, Z * 2.2, self.seed + 6)
            H = np.minimum(H, 1.9)
            # the doorways have been kept free: one gets in from the street, and from room to room
            for w in self.walls:
                x = self._beside(w, m)
                for q in w.holes if x else ():
                    if q['kind'] in ('door', 'arch', 'entry') and x[0] - 0.1 < q['s'] < x[1] + 0.1:
                        a, d = (X - q['s'], np.abs(Z - w.c)) if w.ax == 'u' else (Z - q['s'], np.abs(X - w.c))
                        far = np.hypot(np.maximum(np.abs(a) - q['w'] / 2, 0), np.maximum(d - w.t / 2, 0))
                        H = np.minimum(H, (0.07 if q['kind'] == 'entry' else 0.27) + 0.5 * np.maximum(far - 0.45, 0) * (0.7 + 0.6 * noise2(X * 1.7, Z * 1.7, self.seed + 12)))
            if (H > 0.0).sum() < 3:
                continue
            lying[m] = (X[0], Z[:, 0], H)
            H = np.maximum(H, -0.06)
            q = self.o[None, None] + X[..., None] * self.U + Z[..., None] * self.V
            fr = self.ground(m.lev * STOREY)
            ch = self.out.chart(fr.at([[u0, v0]], 0)[0], fr.s, fr.t, (0, 1, 0), m.w, m.d)
            field(self.out, 'Drift', q[..., 0], q[..., 1], H + self.y0 + m.lev * STOREY, (1, 1, 1, 1), (0, self.id * 255, 255 if not m.open else 128, 0), ch, self.out.sand, self.y0 + m.lev * STOREY)
        # and through the doorways, from what lies on one side to what lies on the other
        for w in self.walls:
            for q in w.holes:
                if q['kind'] not in ('door', 'arch', 'entry'):
                    continue
                s = np.linspace(q['s'] - q['w'] / 2 + 0.005, q['s'] + q['w'] / 2 - 0.005, 7)
                ends = []
                for sg in (-1, 1):
                    h = np.full(7, -0.06)
                    for m, (xs, zs, H) in lying.items():
                        x = self._beside(w, m)
                        if x and x[2] == sg and x[0] - 0.1 < q['s'] < x[1] + 0.1:
                            u, v = w.uv(s, sg * (w.t / 2 + 0.03))
                            i = np.clip((np.broadcast_to(v, 7) - zs[0]) / (zs[1] - zs[0]), 0, len(zs) - 1.001)
                            j = np.clip((np.broadcast_to(u, 7) - xs[0]) / (xs[1] - xs[0]), 0, len(xs) - 1.001)
                            a, b = i.astype(int), j.astype(int)
                            i, j = i - a, j - b
                            h = (H[a, b] * (1 - j) + H[a, b + 1] * j) * (1 - i) + (H[a + 1, b] * (1 - j) + H[a + 1, b + 1] * j) * i
                    ends.append(h)
                if max(h.max() for h in ends) < 0.015:
                    continue
                c = np.linspace(-w.t / 2, w.t / 2, 5)
                f = np.linspace(0, 1, 5)[:, None]
                f = f * f * (3 - 2 * f)
                S, C = np.meshgrid(s, c)
                u, v = (S, w.c + C) if w.ax == 'u' else (w.c + C, S)
                g = self.o[None, None] + u[..., None] * self.U + v[..., None] * self.V
                y = self.y0 + w.lev * STOREY
                fr = self.ground(w.lev * STOREY)
                ch = self.out.chart(fr.at([[u.min(), v.min()]], 0)[0], fr.s, fr.t, (0, 1, 0), u.max() - u.min(), v.max() - v.min())
                field(self.out, 'Drift', g[..., 0], g[..., 1], ends[0] * (1 - f) + ends[1] * f + y, (1, 1, 1, 1), (0, self.id * 255, 255, 0), ch, self.out.sand, y)

    def _heaps(self):
        """What the shells brought down lies under the holes, inside and out."""
        r = self.rng
        spots = [(bu, bv, by, rad) for bu, bv, by, rad, sd in self.blasts]
        if self.gone is not None:
            nx, nz, off, sd = self.gone
            for _ in range(3):
                u, v = r.uniform(1, self.W - 1), r.uniform(1, self.D - 1)
                if u * nx + v * nz - off > 0.8:
                    spots.append((u, v, self.floors * STOREY, r.uniform(1.2, 1.9)))
        st = self._stair_box()
        self.heaps = []
        for bu, bv, by, rad in spots:
            lev = max(0, min(self.floors - 1, int((by - 0.6) / STOREY)))
            for tier in ({lev, 0}):
                y = tier * STOREY
                if tier and not self.slabs[tier].buffer(-0.3).contains(Point(bu, bv)):
                    continue
                R = rad * r.uniform(1.15, 1.5)
                top = rad * r.uniform(0.34, 0.55) * (1.0 if tier == lev else 0.7)
                n = 15
                X, Z = np.meshgrid(np.linspace(bu - R, bu + R, n), np.linspace(bv - R, bv + R, n))
                q = np.sqrt((X - bu) ** 2 + (Z - bv) ** 2) / R
                sd = int(r.integers(1 << 30))
                H = top * np.clip(1 - q * (0.86 + 0.3 * noise2(X * 1.1, Z * 1.1, sd)), 0, 1) ** 1.15 * (0.65 + 0.7 * noise2(X * 2.6, Z * 2.6, sd + 1))
                H = np.where(H < 0.03, -0.35, H)
                pts = shapely.points(X.reshape(-1), Z.reshape(-1))
                # kept to the room it fell in and the open ground
                ok = np.zeros(X.size, bool)
                shell = box(0, 0, self.W, self.D)
                homes = [m for m in self.rooms if m.lev == tier and m.box().distance(Point(bu, bv)) < 0.35 and m.kind != 'stair']
                for m in homes:
                    ok |= shapely.contains(m.box(0.12), pts)
                if tier == 0:
                    ok |= ~shapely.contains(shell.buffer(-0.05), pts)
                if tier and True:
                    ok &= shapely.contains(self.slabs[tier].buffer(-0.12), pts)
                H = np.where(ok.reshape(X.shape), H, -0.35)
                if (H > 0.05).sum() < 6:
                    continue
                g = self.o[None, None] + X[..., None] * self.U + Z[..., None] * self.V
                Y = H + self.y0 + y
                inside = shapely.contains(shell, pts).reshape(X.shape)
                if tier == 0:
                    Y = np.where(~inside, Y - 0.16, Y)
                field(self.out, 'Rubble', g[..., 0], g[..., 1], Y, (1, 1, 1, 1), (0, self.id * 255, 0, 0), None, None, self.y0 + y - 0.2)
                self.heaps.append((bu, bv, y, R, top, sd))
                # broken blocks and lumps on and round it
                for _ in range(int(7 + 9 * rad)):
                    a, d = r.uniform(0, 2 * math.pi), R * math.sqrt(r.uniform(0.02, 1.25))
                    u, v = bu + math.cos(a) * d, bv + math.sin(a) * d
                    p = Point(u, v)
                    if shell.contains(p):
                        if not any(m.box(-0.12).contains(p) for m in homes) or (tier and not self.slabs[tier].buffer(-0.2).contains(p)):
                            continue
                    elif tier:
                        continue
                    i, j = min(n - 1, max(0, int(round((v - bv + R) / (2 * R) * (n - 1))))), min(n - 1, max(0, int(round((u - bu + R) / (2 * R) * (n - 1)))))
                    hy = max(H[i, j], 0.0) - (0.0 if shell.contains(p) else 0.14)
                    kind = r.choice(['chunk_a', 'chunk_b', 'chunk_g', 'chunk_h', 'chunk_c', 'chunk_d', 'chunk_e', 'chunk_f'], p=[.10, .12, .16, .16, .12, .12, .11, .11])
                    w = self.at(u, y + hy - 0.03, v)
                    s = r.uniform(0.35, 0.95) if kind in ('chunk_a', 'chunk_b') else r.uniform(0.7, 1.25)
                    t = r.uniform(0.80, 1.05)
                    self.props.append([str(kind), w.round(3).tolist(), round(r.uniform(0, 6.28), 2), round(s, 2), [round(t, 2), round(t * 0.97, 2), round(t * 0.92, 2)], round(r.normal(0, 0.35), 2), round(r.normal(0, 0.35), 2)])

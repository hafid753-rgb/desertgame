"""The parts a big Moorish front is put together from (tools/town/sheraton.py):
walls with their openings, windows behind lattice, hoods, box bays, balconies,
crests, cornices, pergolas, arches, letters. Everything is drawn on a wall's
own frame: metres along it, up, and out of it. Surfaces used beside those of
the ruined city (tools/ruins/shape.py):
  Trim     mouldings, wood, metal: COLOR the paint, a how rough
  Lattice  a wooden lattice one can look through: COLOR the paint
  Tile     clay roof tiles: UV metres across and down the slope
  Vitre    panes with a room (or a hall) behind that is not there: COLOR the
           curtain, a how broken; CUSTOM0 = panes across and up (16 x + y),
           a number, width / 16 m, height / 16 m
Each part goes into a near drawing and, much plainer, into a far one. For the
night it also tells where its lines of lamps run (led) and which panes and
letters are lit from within (burn): tools/town/night.py."""
import contextlib
import os
import sys

import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import LineString, Point, Polygon, box

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '../ruins'))
from shape import UP, Frame, Out, face, polys, rim  # noqa: E402

WHITE = (0.84, 0.80, 0.72, 0.85)
LATT = (0.42, 0.35, 0.285, 0.60)            # painted metal, taupe
WOOD = (0.33, 0.255, 0.185, 0.70)
SLAT = (0.37, 0.30, 0.235, 0.70)
BRONZE = (0.36, 0.265, 0.18, 0.45)
DARK = (0.105, 0.085, 0.07, 0.5)
TILE = (0.52, 0.225, 0.135, 0.8)
OUTER, INNER = 24, 0                   # the wall's first mark: looked after, its height told in 40 m / a room's


LIT = [0.0]                            # how bright it is behind the panes drawn now, at night; 0: as it comes
ROOMS = 0.07                           # so many of the rooms have a light on


@contextlib.contextmanager
def lamps(v=1.0):
    """Every pane drawn within has a lit room behind it at night."""
    LIT.append(v)
    try:
        yield
    finally:
        LIT.pop()


def burn(out, name, v=1.0, since=None):
    """What was drawn last (or all since batch `since`) is lit from within at night, v bright."""
    if out is not None and v > 0:
        n = len(out.surf[name]['P'])
        out.__dict__.setdefault('on', {}).update({(name, i): v for i in range(n - 1 if since is None else since, n)})


def drawn(out, name):
    return len(out.surf[name]['P']) if out is not None and name in out.surf else 0


def behind(no):
    """How bright the room behind a window with this number is: a few are lit, and from afar the same ones."""
    return LIT[-1] if LIT[-1] > 0 else (0.35 + 0.5 * ((no * 91.7) % 1.0) if (no * 43.7) % 1.0 < ROOMS else 0.0)


def led(out, kind, fr, s0, s1, y, d, way):
    """A line of small lamps on a wall's frame from s0 to s1, y high, d out; way: how far out of the wall and how far up they shine."""
    if out is not None and s1 - s0 > 0.05:
        n = fr.n * way[0] + UP * way[1]
        out.__dict__.setdefault('lines', []).append((kind, fr.at([[s0, y]], d)[0], fr.at([[s1, y]], d)[0], n / np.linalg.norm(n), fr.n))


def lamp(out, kind, p, way=(0.0, -1.0, 0.0)):
    """One lamp in the world: its place, which way it shines."""
    w = np.asarray(way, float)
    out.__dict__.setdefault('spots', []).append((kind, np.asarray(p, float), w / np.linalg.norm(w)))


def rect(a, b, c, d):
    return box(min(a, b), min(c, d), max(a, b), max(c, d))


def arch(s, w, y0, spring, top, kind='segment', n=10):
    """An opening w wide round s from y0 up: a flat arch, or a pointed one."""
    h, r = w / 2, top - spring
    if kind == 'segment':
        R = (h * h + r * r) / (2 * r)
        a = np.arcsin(min(h / R, 1.0))
        t = np.linspace(-a, a, n + 1)
        P = np.stack([s + R * np.sin(t), top - R + R * np.cos(t)], 1)
    else:                              # two arcs, each round a point on the springing line
        R = (r * r + h * h) / (2 * h)
        a = np.arcsin(min(r / R, 1.0))
        t = np.linspace(0, a, n // 2 + 1)
        lft = np.stack([s - h + R - R * np.cos(t), spring + R * np.sin(t)], 1)
        P = np.vstack([lft, np.stack([2 * s - lft[::-1][1:, 0], lft[::-1][1:, 1]], 1)])
    return Polygon(np.vstack([[s - h, y0], P, [s + h, y0]])).buffer(0)


def smooth(P, k=4):
    """A round line through the points (Catmull and Rom)."""
    P = np.asarray(P, float)
    Q = np.vstack([2 * P[0] - P[1], P, 2 * P[-1] - P[-2]])
    out = []
    for i in range(1, len(Q) - 2):
        a, b, c, d = Q[i - 1:i + 3]
        for t in np.arange(k) / k:
            out.append(0.5 * ((2 * b) + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t ** 2 + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out + [P[-1]])


# the great pointed horseshoe of the portico, half of it, metres from its axis and its foot (measured on the photo)
KEY_IN = ([(2.83, 0.0), (2.83, 1.98), (2.56, 2.06), (2.44, 2.22), (2.27, 2.29)], [(2.25, 2.56), (2.46, 3.00), (2.61, 3.50), (2.64, 4.09), (2.46, 4.78), (2.12, 5.37), (1.63, 5.91), (1.03, 6.35), (0.44, 6.63), (0.0, 6.79)])
KEY_OUT = ([(3.48, 0.0), (3.48, 2.86), (3.15, 2.86)], [(3.25, 3.40), (3.28, 3.99), (3.10, 4.78), (2.76, 5.47), (2.22, 6.16), (1.53, 6.75), (0.74, 7.24), (0.0, 7.50)])


def key(which, s=0.0, y=0.0, kx=1.0, ky=1.0, k=2):
    """The horseshoe as an outline."""
    a, b = which
    half = np.vstack([np.array(a, float), smooth(b, k)])
    P = np.vstack([half, (half * [-1, 1])[::-1][1:]])
    return Polygon(P * [kx, ky] + [s, y]).buffer(0)


class Site:
    """The building's own plan (U along the main front, V into the house) in the world."""

    def __init__(self, turn, x, z, y=0.0):
        self.c, self.s, self.o = np.cos(turn), np.sin(turn), np.array([x, y, z], float)
        self.turn = turn

    def way(self, d):
        return np.array([d[0] * self.c - d[1] * self.s, 0.0, -d[0] * self.s - d[1] * self.c])

    def at(self, p, h=0.0):
        return self.o + self.way(p) + [0, h, 0]

    def back(self, P):
        """World places on the plan again: (U, V) of each."""
        d = np.asarray(P, float).reshape(-1, 3) - self.o
        return np.stack([d[:, 0] * self.c - d[:, 2] * self.s, -d[:, 0] * self.s - d[:, 2] * self.c], 1)

    def yaw(self, d):
        """The turn that makes a thing's front (+z) look along the plan's direction d."""
        w = self.way(d)
        return float(np.arctan2(w[0], w[2]))

    def frame(self, a, b, h=0.0):
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        return Frame(self.at(a, h), self.way(d), UP, self.way((d[1], -d[0])))


def slab(out, fr, name, s0, s1, y0, y1, d0, d1, col, mark=(0, 0, 0, 0), leave='', solid=False, uv=None):
    """A box on a wall's frame; `leave`: sides that are not drawn (l r b t = left, right, below, top; w = to the wall, f = front)."""
    c = np.array([[s0, y0, d0], [s1, y1, d1]], float)
    for ch, ax, k in (('l', 0, 0), ('r', 0, 1), ('b', 1, 0), ('t', 1, 1), ('w', 2, 0), ('f', 2, 1)):
        if ch in leave:
            continue
        u, v = [(2, 1), (0, 2), (0, 1)][ax]
        q = np.zeros((4, 3))
        q[:, ax] = c[k, ax]
        q[:, u] = c[[0, 1, 1, 0], u]
        q[:, v] = c[[0, 0, 1, 1], v]
        n = np.zeros(3)
        n[ax] = 1.0 if k else -1.0
        B = np.stack([fr.s, fr.t, fr.n])
        t = B[u]
        out.add(name, fr.o + q @ B, n @ B, [[0, 1, 2], [0, 2, 3]], q[:, [u, v]] + (0 if uv is None else np.asarray(uv)), col, mark, t, None, solid)


def quad(out, fr, name, s0, s1, y0, y1, d, col, mark=(0, 0, 0, 0), side=1, uv=None, solid=False):
    P = fr.at([[s0, y0], [s1, y0], [s1, y1], [s0, y1]], d)
    U = [[0, 0], [s1 - s0, 0], [s1 - s0, y1 - y0], [0, y1 - y0]] if uv is None else np.array([[s0, y0], [s1, y0], [s1, y1], [s0, y1]]) + uv
    out.add(name, P, fr.n * side, [[0, 1, 2], [0, 2, 3]], U, col, mark, fr.s, None, solid)


def plate(out, p, fr, d0, d1, name, col, mark=(0, 0, 0, 0), back=False, solid=False, skip=None):
    """A flat shape with thickness, d0 (hidden, unless back) to d1 (its face)."""
    face(out, p, fr, d1, 1, name, col, mark, solid=solid)
    if back:
        face(out, p, fr, d0, -1, name, col, mark, solid=solid)
    rim(out, p, fr, d0, d1, name, lambda m, n: (col, mark), solid, skip)


def prism(out, fr, name, s0, s1, prof, col, mark=(0, 0, 0, 0), ends=True, uv=False, solid=False):
    """A profile (points out of the wall and up: d, y; walked with the outside on the left) drawn along the wall."""
    prof = np.asarray(prof, float)
    run = 0.0
    for a, b in zip(prof[:-1], prof[1:]):
        e = b - a
        L = np.linalg.norm(e)
        if L < 1e-5:
            continue
        n = np.array([-e[1], e[0]]) / L
        P = np.array([fr.o + fr.s * s + fr.n * q[0] + UP * q[1] for s, q in ((s0, a), (s1, a), (s1, b), (s0, b))])
        N = fr.n * n[0] + UP * n[1]
        U = [[s0, run], [s1, run], [s1, run + L], [s0, run + L]]
        out.add(name, P, N, [[0, 1, 2], [0, 2, 3]], U, col, mark, fr.s, None, solid)
        run += L
    if ends:
        p = Polygon(prof).buffer(0)
        for s, sg in ((s0, -1), (s1, 1)):
            f2 = Frame(fr.o + fr.s * s, fr.n, UP, fr.s * sg)
            face(out, p, f2, 0, 1, name, col, mark)


class Side:
    """One outer wall from the plan point a to b (the outside on the right hand
    going there), from h0 to h1: windows and arches are cut out of it, then draw()."""

    def __init__(self, site, a, b, h0, h1, no=0.3, paint=(0.775, 0.62, 0.375), thick=0.32, top=None, mark=OUTER):
        self.a, self.b = np.asarray(a, float), np.asarray(b, float)
        self.L = float(np.linalg.norm(self.b - self.a))
        self.fr = site.frame(a, b)
        self.site = site
        self.p = box(0, h0, self.L, h1)
        self.h0, self.h1, self.no, self.paint, self.thick = h0, h1, no, paint, thick
        self.top = h1 if top is None else top
        self.cut, self.k = [], mark
        self.through = Polygon()                               # what stays open from afar too
        self.white = []                                        # flat white bands: outlines, how far they stand out
        self.inner = None                                      # where one gets behind it: the stretch whose other side is drawn too
        self.near = None                                       # what it was drawn into

    def col(self, c=None):
        return (*(self.paint if c is None else c), min(self.top / 40.0, 1.0))

    def mk(self, d=0):
        return (self.k, self.no * 255, 0, d)

    def band(self, y0, y1, d=0.035, s0=None, s1=None):
        self.white.append((rect(0 if s0 is None else s0, self.L if s1 is None else s1, y0, y1), d))

    def draw(self, near, far, solid=True):
        self.near = near
        holes = shapely.union_all(self.cut) if self.cut else Polygon()
        p = self.p.difference(holes)
        face(near, p, self.fr, 0, 1, 'Wall', self.col(), self.mk(), solid=False)
        lo, hi = self.p.bounds[1], self.p.bounds[3]
        edge = lambda m, n: abs(m[0]) < 0.01 or abs(m[0] - self.L) < 0.01 or abs(m[1] - lo) < 0.01 or abs(m[1] - hi) < 0.01
        rim(near, p, self.fr, -self.thick, 0, 'Wall', lambda m, n: (self.col(), self.mk()), False, edge)
        if self.inner is not None:
            face(near, p.intersection(self.inner), self.fr, -self.thick, -1, 'Wall', self.col(), (self.k, 80, 40, 0))
        if solid:
            near.solid.append(np.concatenate([self._flat(p, 0.0)]))
        for q, d in self.white:
            plate(near, q.difference(holes), self.fr, 0, d, 'Trim', WHITE)
        if far is not None:
            face(far, self.p.difference(self.through), self.fr, 0, 1, 'Wall', self.col(), self.mk())
            for q, d in self.white:
                face(far, q.difference(self.through), self.fr, 0.03, 1, 'Trim', WHITE, (0, 0, 0, 0))

    def over(self, decks, thick=0.27):
        """Where the wall goes on over a roof or a terrace behind it: its side to there. decks: (outline, height)."""
        if self.near is None:
            return
        line = LineString([self.at(0.0, thick + 0.12), self.at(self.L, thick + 0.12)])
        left = [(0.0, self.L)]                                 # the stretches (metres along) not dealt with yet
        for p, y in sorted(decks, key=lambda q: -q[1]):
            if not left or y > self.p.bounds[3] + 2.5 or y < self.p.bounds[1] - 0.3:
                continue
            g = line.intersection(p)
            got = [tuple(sorted(line.project(Point(c)) for c in (q.coords[0], q.coords[-1]))) for q in getattr(g, 'geoms', [g]) if q.geom_type == 'LineString' and not q.is_empty]
            for a, b in got:
                rest = []
                for c, d in left:
                    lo, hi = max(a, c), min(b, d)
                    if hi - lo < 0.02:
                        rest.append((c, d))
                        continue
                    rest += [(u, v) for u, v in ((c, lo), (hi, d)) if v - u > 0.02]
                    lo, hi = (0.0 if lo < 0.6 else lo), (self.L if hi > self.L - 0.6 else hi)
                    q = self.p.intersection(rect(lo, hi, y - 0.05, 99))
                    if q.is_empty or q.area < 0.01 or q.bounds[3] - y < 0.04:
                        continue
                    q = q.intersection(rect(0.01, self.L - 0.01, y - 1, 99))
                    face(self.near, q, self.fr, -thick, -1, 'Wall', self.col(), (self.k, 80, 0, 0))
                    rim(self.near, q, self.fr, -thick, 0, 'Wall', lambda m, n: (self.col(), (self.k, 80, 0, 0)), False, lambda m, n: abs(n[0]) < 0.5 or 0.02 < m[0] < self.L - 0.02)
                left = rest

    def at(self, s, back):
        """The plan point s metres along the wall and `back` metres behind it."""
        t = (self.b - self.a) / self.L
        return tuple(self.a + t * s + np.array([-t[1], t[0]]) * back)

    def _flat(self, p, d):
        from shape import triangles
        P = []
        for q in polys(p):
            v, t = triangles(q)
            if len(t):
                P.append(self.fr.at(v, d)[t].reshape(-1, 3))
        return np.concatenate(P) if P else np.zeros((0, 3))


def reveal(out, holes, fr, d0, d1, name, style, skip=None):
    """The inside of openings between d0 and d1: rim() of the wall round them."""
    a, b, c, d = holes.bounds
    border = lambda m: m[0] < a - 0.5 or m[0] > c + 0.5 or m[1] < b - 0.5 or m[1] > d + 0.5
    rim(out, rect(a - 1, c + 1, b - 1, d + 1).difference(holes), fr, d0, d1, name, style, False, lambda m, n: border(m) or (skip is not None and skip(m, n)))


CURTAINS = [(0.62, 0.60, 0.55), (0.55, 0.50, 0.42), (0.40, 0.45, 0.50), (0.58, 0.55, 0.50)]


def pane(out, fr, s, w, y0, y1, d, no, nx=2, ny=1, broken=0.0, curtain=None, solid=True, lid=None):
    """Glass in a brown frame; `lid`: an Out for panes that only stand in while the rooms are not there."""
    c = CURTAINS[int(no * 997) % len(CURTAINS)] if curtain is None else curtain
    quad(out if lid is None else lid, fr, 'Vitre', s - w / 2, s + w / 2, y0, y1, d, (*c, broken), (nx * 16 + ny, no * 255, w / 16 * 255, (y1 - y0) / 16 * 255), solid=solid and lid is None)
    burn(out if lid is None else lid, 'Vitre', behind(no))


ARCHED, GLASS, GRID, BAY, RAILED, HALL = range(6)            # what facade.gdshader paints


def pic(far, fr, s0, s1, y0, y1, d, kind, no=0.3, many=2, col=None, side=1):
    """A window, a lattice, a bay as one sees it from afar: one flat piece."""
    if far is not None:
        quad(far, fr, 'Facade', s0, s1, y0, y1, d, LATT if col is None else col, (kind + 8 * many, no * 255, (s1 - s0) / 16 * 255, (y1 - y0) / 16 * 255), side=side)
        if kind != GRID:
            burn(far, 'Facade', behind(no))


def window(sd, near, far, s, fl, no, w=2.66, broken=0.0, open_=False, lid=None):
    """The hotel's window: a white border, a lattice with a flat arch in it, a
    lattice rail, two leaves of glass. s its middle, fl the storey's floor."""
    fr, k = sd.fr, w / 2.66
    hw, iw = w / 2, 0.995 * k
    y0, y1, a, b = fl - 0.15, fl + 3.03, fl + 0.13, fl + 2.73
    inner = rect(s - iw, s + iw, a, b)
    sd.cut.append(inner)
    ring = rect(s - hw, s + hw, y0, y1).difference(inner)
    plate(near, ring, fr, 0, 0.05, 'Trim', WHITE)
    hole = arch(s, 1.46 * k, fl + 1.02, fl + 1.93, fl + 2.38, n=8)
    if not open_:
        lat = rect(s - iw, s + iw, fl + 1.02, b).difference(hole)
        face(near, lat, fr, -0.11, 1, 'Lattice', LATT, (0, no * 255, 0, 0))
        band = hole.buffer(0.045, join_style='mitre').difference(hole).intersection(rect(s - iw, s + iw, fl + 1.02, b))
        face(near, band, fr, -0.10, 1, 'Trim', LATT, (0, no * 255, 0, 0))
    rail(near, fr, s - iw, s + iw, fl + 0.13, fl + 1.09, -0.05, posts=0)
    pane(near, fr, s, 2 * iw, a, b, -0.24, no, 2, 1, broken, lid=lid if open_ else None)
    if far is not None:
        quad(far, fr, 'Trim', s - hw, s + hw, y0, y1, 0.05, WHITE)
        pic(far, fr, s - iw, s + iw, a, b, 0.07, ARCHED, no)
    return dict(s=s, w=2 * iw, y0=a, y1=b, open=open_)


def joined(sd, near, far, s, l1, l2, no, broken=(0.0, 0.0), w=2.55):
    """The windows of the first two storeys in one white frame, a lattice panel between them."""
    fr, k = sd.fr, w / 2.55
    iw, hw = 0.995 * k, w / 2
    a = [(l1 + 0.19, l1 + 2.75), (l1 + 3.04, l1 + 3.89), (l2 + 0.18, l2 + 2.73)]
    holes = [rect(s - iw, s + iw, p, q) for p, q in a]
    ring = rect(s - hw, s + hw, l1 - 0.02, l2 + 3.02)
    for h in holes:
        ring = ring.difference(h)
    sd.cut += [holes[0], holes[2]]
    plate(near, ring, fr, 0, 0.05, 'Trim', WHITE)
    quad(near, fr, 'Trim', s - iw, s + iw, *a[1], 0.004, (0.16, 0.13, 0.11, 0.8))
    quad(near, fr, 'Lattice', s - iw, s + iw, *a[1], 0.03, LATT, (0, no * 255, 0, 0))
    hole = arch(s, 1.46 * k, l2 + 1.02, l2 + 1.93, l2 + 2.38, n=8)
    face(near, rect(s - iw, s + iw, l2 + 1.02, l2 + 2.73).difference(hole), fr, -0.11, 1, 'Lattice', LATT, (0, no * 255, 0, 0))
    face(near, hole.buffer(0.045, join_style='mitre').difference(hole).intersection(rect(s - iw, s + iw, l2 + 1.02, l2 + 2.73)), fr, -0.10, 1, 'Trim', LATT, (0, no * 255, 0, 0))
    rail(near, fr, s - iw, s + iw, l2 + 0.18, l2 + 1.09, -0.05, posts=0)
    rail(near, fr, s - iw, s + iw, l1 + 0.19, l1 + 1.18, -0.05, posts=0)
    pane(near, fr, s, 2 * iw, *a[0], -0.24, no, 2, 1, broken[0])
    pane(near, fr, s, 2 * iw, *a[2], -0.24, (no + 0.37) % 1.0, 2, 1, broken[1])
    if far is not None:
        quad(far, fr, 'Trim', s - hw, s + hw, l1 - 0.02, l2 + 3.02, 0.05, WHITE)
        for (p, q), kind in zip(a, (RAILED, GRID, ARCHED)):
            pic(far, fr, s - iw, s + iw, p, q, 0.07, kind, no if kind != ARCHED else (no + 0.37) % 1.0)


def door(sd, near, far, s, w, y0, y1, no, open_=False, lid=None, broken=0.0, nx=2, ny=1):
    """A glass door or a plain window without a border."""
    sd.cut.append(rect(s - w / 2, s + w / 2, y0, y1))
    pane(near, sd.fr, s, w, y0, y1, -0.20, no, nx, ny, broken, lid=lid if open_ else None)
    if far is not None:
        pic(far, sd.fr, s - w / 2, s + w / 2, y0, y1, 0.02, GLASS, no, nx)


def rail(out, fr, s0, s1, y0, y1, d, posts=None, both=True, col=LATT, solid=False):
    """A lattice between two bars; posts: how many small ones with a knob (None: one a metre)."""
    quad(out, fr, 'Lattice', s0, s1, y0 + 0.03, y1 - 0.03, d, col, uv=(0.0, -y0))
    slab(out, fr, 'Trim', s0, s1, y1 - 0.07, y1, d - 0.03, d + 0.035, col, leave='lrw' if not both else 'lr')
    slab(out, fr, 'Trim', s0, s1, y0, y0 + 0.06, d - 0.025, d + 0.03, col, leave='lrwb' if not both else 'lr')
    n = int(round((s1 - s0) / 1.05)) if posts is None else posts
    for s in np.linspace(s0, s1, n + 1) if n else ():
        slab(out, fr, 'Trim', s - 0.035, s + 0.035, y0, y1 + 0.03, d - 0.035, d + 0.045, col, leave='bw' if not both else 'b')
        knob(out, fr, s, y1 + 0.08, d + 0.005, 0.062, col)
    if solid:
        quad(out, fr, None, s0, s1, y0, y1, d, col, solid=True)


def knob(out, fr, s, y, d, r, col):
    """A small ball on a post: eight faces, their light rounded."""
    c = fr.o + fr.s * s + fr.t * y + fr.n * d
    ax = np.stack([fr.s, fr.n, -fr.s, -fr.n])
    P = np.concatenate([c + ax * r, [c + fr.t * r, c - fr.t * r]])
    N = np.concatenate([ax, [fr.t, -fr.t]])
    out.add('Trim', P, N, [[(i + 1) % 4, i, 4] for i in range(4)] + [[i, (i + 1) % 4, 5] for i in range(4)], np.zeros((6, 2)), col, (0, 0, 0, 0), fr.s)


def turned(fr, s, sg):
    """The frame of a side of something that stands out of the wall at s: along = out, sg +1 its right side, -1 its left."""
    if sg > 0:
        return Frame(fr.o + fr.s * s, -fr.n, UP, fr.s)
    return Frame(fr.o + fr.s * s, fr.n, UP, -fr.s)


def bracket(out, fr, s, y, d, h, w=0.13, col=WHITE):
    """A small console under a slab: d out, h high, under y."""
    p = Polygon([(0, 0), (d, 0), (d, -0.12), (d * 0.55, -h * 0.55), (0.10, -h), (0, -h)])
    for sg in (1, -1):
        f2 = Frame(fr.o + fr.s * (s + sg * w / 2), fr.n, UP, fr.s * sg)
        face(out, affinity.translate(p, 0, y), f2, 0, 1, 'Trim', col, (0, 0, 0, 0))
    prism(out, fr, 'Trim', s - w / 2, s + w / 2, [(0, y - h), (0.10, y - h), (d * 0.55, y - h * 0.55), (d, y - 0.12), (d, y)][::-1], col, ends=False)


def hood(near, far, fr, s, y, w=3.53, d=1.08):
    """The small wooden roof over a window: boards on a frame, a console at each end."""
    a, b = s - w / 2, s + w / 2
    prism(near, fr, 'Trim', a, b, [(0, y + 0.03), (d + 0.06, y - 0.04), (d + 0.06, y - 0.17), (d - 0.02, y - 0.17), (d - 0.02, y - 0.09), (0, y - 0.03)], WOOD, ends=True)
    for q in (a + 0.05, b - 0.11):
        slab(near, fr, 'Trim', q, q + 0.06, y - 0.17, y - 0.02, 0.0, d, WOOD, leave='wtf')
    for q in (-1, 1):
        c = s + q * (w / 2 - 0.58)
        bracket(near, fr, c, y - 0.09, d * 0.80, 0.40, 0.13, WOOD)
    slab(near, fr, 'Trim', a + 0.4, b - 0.4, y - 0.17, y - 0.07, d * 0.62, d * 0.72, WOOD, leave='lrt')
    led(near, 'hood', fr, s - 0.75, s + 0.75, y + 0.10, 0.42, (0.0, 1.0))
    if far is not None:
        slab(far, fr, 'Trim', a, b, y - 0.2, y, 0, d, WOOD, leave='w')


def deck(near, far, fr, s0, s1, y0, y1, d, n, solid=True):
    """A balcony's white slab, a moulding round its top, on n consoles."""
    ym = y1 - 0.18
    slab(near, fr, 'Trim', s0, s1, ym, y1, 0, d, WHITE, leave='w', solid=solid)
    slab(near, fr, 'Trim', s0 + 0.08, s1 - 0.08, y0, ym, 0, d - 0.08, WHITE, leave='wt')
    for s in np.linspace(s0 + 0.55, s1 - 0.55, n) if n else ():
        bracket(near, fr, s, y0, d * 0.62, 0.55, 0.18)
    led(near, 'deck', fr, s0 + 0.12, s1 - 0.12, y0 + 0.08, d + 0.03, (0.5, -1.0))
    if far is not None:
        slab(far, fr, 'Trim', s0, s1, y0, y1, 0, d, WHITE, leave='w')


def balcony(near, far, fr, s0, s1, fl, d=1.6, posts=True, n=4, screens=()):
    """An open balcony: slab, lattice rails, white end posts, lattice screens across it at `screens`."""
    deck(near, far, fr, s0, s1, fl - 0.54, fl, d, n)
    e = 0.62 if posts else 0.0
    if posts:
        for a in (s0, s1 - e):
            slab(near, fr, 'Trim', a, a + e, fl, fl + 1.12, d - e, d, WHITE, leave='b', solid=True)
            slab(near, fr, 'Trim', a - 0.05, a + e + 0.05, fl + 1.12, fl + 1.22, d - e - 0.05, d + 0.05, WHITE)
    rail(near, fr, s0 + e, s1 - e, fl + 0.04, fl + 1.12, d - 0.09, solid=True)
    for s, sg in ((s0, -1), (s1, 1)):
        f2 = turned(fr, s, sg)
        a, b = (0.02, d - e) if sg < 0 else (-(d - e), -0.02)
        rail(near, f2, a, b, fl + 0.04, fl + 1.12, -0.09, posts=1, solid=True)
    for s in screens:
        f2 = turned(fr, s, 1)
        quad(near, f2, 'Lattice', -(d - 0.1), -0.02, fl + 0.02, fl + 2.45, 0, LATT)
        slab(near, f2, 'Trim', -(d - 0.06), -(d - 0.13), fl, fl + 2.5, -0.035, 0.035, LATT, leave='b')
        slab(near, f2, 'Trim', -(d - 0.06), 0, fl + 2.45, fl + 2.52, -0.035, 0.035, LATT, leave='lr')
    if far is not None:
        pic(far, fr, s0 + e, s1 - e, fl, fl + 1.12, d - 0.05, GRID)
        for s, sg in ((s0, -1), (s1, 1)):
            f2 = turned(fr, s, sg)
            pic(far, f2, *((0.0, d - e) if sg < 0 else (-(d - e), 0.0)), fl, fl + 1.12, 0, GRID)
        if posts:
            for a in (s0, s1 - e):
                slab(far, fr, 'Trim', a, a + e, fl, fl + 1.2, d - e, d, WHITE, leave='wb')


def tiles(out, P, eave, up, col=TILE):
    """A piece of tiled roof: its corners, the way along the eave and up the slope."""
    P = np.asarray(P, float)
    n = np.cross(eave, up)
    n = n if n[1] > 0 else -n
    v = P - P[0]
    out.add('Tile', P, n, [[0, i, i + 1] for i in range(1, len(P) - 1)], np.stack([v @ eave, v @ up], 1), col, (0, 0, 0, 0), eave)


def boxbay(near, far, fr, s0, s1, fl, no, d=1.76, n=4):
    """The wooden box round the top floor's balconies: lattice rail, pointed
    arches, a lattice band, a white cornice and a tiled roof."""
    deck(near, far, fr, s0 - 0.06, s1 + 0.06, fl - 0.54, fl + 0.02, d + 0.06, 4)
    y1, y2, y3, y4 = fl + 1.02, fl + 2.92, fl + 3.42, fl + 3.75
    sides = [(fr, s0, s1, d, n)]
    for s, sg in ((s0, -1), (s1, 1)):
        f2 = turned(fr, s, sg)
        sides.append((f2, 0.0, d, 0.0, 1) if sg < 0 else (f2, -d, 0.0, 0.0, 1))
    for f, a, b, q, k in sides:
        w = (b - a) / k
        quad(near, f, 'Lattice', a, b, fl + 0.08, y1 - 0.08, q - 0.03, LATT)
        quad(near, f, 'Lattice', a, b, y2 + 0.06, y3 - 0.06, q - 0.03, LATT)
        pl = rect(a, b, y1, y2)
        for i in range(k):
            pl = pl.difference(arch(a + (i + 0.5) * w + (0.045 if i < 2 else -0.045) * (k == 4), w - 0.40, y1 - 0.1, y2 - 0.95, y2 - 0.10, 'point', 8))
        for sg in (1, -1):                                     # (a thin sheet: thicker, its edges would be missed)
            face(near, pl, f, q - 0.03 + sg * 0.002, sg, 'Trim', LATT, (0, no * 255, 0, 0))
        for y in (fl + 0.02, y1 - 0.06, y2 - 0.03, y3 - 0.05):
            slab(near, f, 'Trim', a, b, y, y + 0.10, q - 0.06, q + 0.025, LATT, leave='lr')
        for i in range(k + 1):
            s = a + i * w
            h = 0.19 if k == 4 and i == 2 else 0.10
            slab(near, f, 'Trim', max(a, s - h), min(b, s + h), fl + 0.02, y3, q - 0.07, q + 0.03, LATT, leave='bt')
        quad(near, f, None, a, b, fl, y1, q, LATT, solid=True)
    # the white beam, its small consoles, the eaves
    slab(near, fr, 'Trim', s0 - 0.05, s1 + 0.05, y3, y4, 0, d + 0.05, WHITE, leave='wt')
    e = 0.52
    a, b, D, ye = s0 - e, s1 + e, d + e, y4 + 0.30
    for s in np.linspace(s0 + 0.35, s1 - 0.35, 6):
        slab(near, fr, 'Trim', s - 0.07, s + 0.07, y4 - 0.02, ye - 0.10, d, D - 0.08, WHITE, leave='wt')
    for s, sg in ((s0, -1), (s1, 1)):
        for q in (0.45, 1.25):
            slab(near, fr, 'Trim', min(s, s + sg * (e - 0.08)), max(s, s + sg * (e - 0.08)), y4 - 0.02, ye - 0.10, q - 0.07, q + 0.07, WHITE, leave='t')
    for o in ([near] if far is None else [near, far]):
        slab(o, fr, 'Trim', a, b, ye - 0.12, ye + 0.04, 0, D, WOOD, leave='wt')
        g = lambda s, y, q: fr.o + fr.s * s + UP * y + fr.n * q
        top, h = ye + 0.98, 1.3
        tiles(o, [g(a, ye + 0.04, D), g(b, ye + 0.04, D), g(b - h, top, 0), g(a + h, top, 0)], fr.s, _unit(UP * 0.94 - fr.n * D))
        tiles(o, [g(a, ye + 0.04, 0), g(a, ye + 0.04, D), g(a + h, top, 0)], fr.n, _unit(UP * 0.94 + fr.s * h))
        tiles(o, [g(b, ye + 0.04, D), g(b, ye + 0.04, 0), g(b - h, top, 0)], -fr.n, _unit(UP * 0.94 - fr.s * h))
    if far is not None:
        for f, a, b, q, k in sides:
            pic(far, f, a, b, fl, y3, q, BAY, no, k)
        slab(far, fr, 'Trim', s0, s1, y3, y4 + 0.2, 0, d + 0.05, WHITE, leave='wt')


def _unit(v):
    return v / np.linalg.norm(v)


def tip(sg, h=0.95):
    """A crest's corner piece, from the corner inwards (sg +1: to the right)."""
    P = [(0, 0), (0, h), (0.36, h), (0.36, h * 0.84), (0.48, h * 0.84), (0.48, h * 0.66), (0.62, h * 0.63), (0.76, h * 0.52), (0.86, h * 0.36), (1.02, h * 0.36), (1.02, h * 0.24), (1.26, h * 0.24), (1.26, 0)]
    return Polygon([(sg * x, y) for x, y in P])


def dome(s, r=0.52, h=0.84):
    """The round piece in the middle of a crest."""
    a = np.linspace(0, np.pi, 9)
    P = [(-r - 0.17, 0), (-r - 0.17, h * 0.34), (-r, h * 0.34)] + [(-r * np.cos(t), h * 0.40 + (h * 0.60) * np.sin(t)) for t in a] + [(r, h * 0.34), (r + 0.17, h * 0.34), (r + 0.17, 0)]
    return Polygon([(s + x, y) for x, y in P])


def crest(near, far, fr, s0, s1, y, h=0.36, ends=(True, True), domes=None, thick=0.30, k=1.0, over=0.05):
    """The white band on a wall's top with its stepped corners and round middles. y: the band's foot."""
    p = rect(s0, s1, 0, h)
    if ends[0]:
        p = p.union(affinity.translate(affinity.scale(tip(1), k, k, origin=(0, 0)), s0, h - 0.01))
    if ends[1]:
        p = p.union(affinity.translate(affinity.scale(tip(-1), k, k, origin=(0, 0)), s1, h - 0.01))
    if domes is None:
        domes = [(s0 + s1) / 2] if s1 - s0 > 5.0 * k else []
    for s in domes:
        p = p.union(affinity.translate(affinity.scale(dome(0), k, k, origin=(0, 0)), s, h - 0.01))
    p = affinity.translate(p.buffer(0), 0, y)
    low = lambda m, n: n[1] < -0.9
    plate(near, p, fr, -thick, over, 'Trim', WHITE, back=True)
    led(near, 'crest', fr, s0, s1, y + 0.03, over + 0.07, (0.45, 1.0))
    if far is not None:
        plate(far, p.simplify(0.09), fr, -thick, over, 'Trim', WHITE, back=True, skip=low)
    return p


def cornice(near, far, site, ring, y, out_, steps, col, teeth=1.15, no=0.4):
    """A tower's wide stepped cornice: ring = its plan's corners (outside on the
    right hand going round), steps = (how far out / out_, height over y) from below to the top."""
    ring = [np.asarray(p, float) for p in ring]
    n = len(ring)
    way = [_unit(ring[(i + 1) % n] - ring[i]) for i in range(n)]
    nor = [np.array([d[1], -d[0]]) for d in way]
    # the corners move out along both walls at once
    mit = [(nor[i - 1] + nor[i]) / (1.0 + nor[i - 1] @ nor[i]) for i in range(n)]
    for o, st in [(near, steps)] + ([(far, [steps[0], steps[len(steps) // 2], steps[-2], steps[-1]])] if far is not None else []):
        for i in range(n):
            j = (i + 1) % n
            run = 0.0
            for (a, ya), (b, yb) in zip(st[:-1], st[1:]):
                P = [site.at(ring[i] + mit[i] * a * out_, y + ya), site.at(ring[j] + mit[j] * a * out_, y + ya),
                     site.at(ring[j] + mit[j] * b * out_, y + yb), site.at(ring[i] + mit[i] * b * out_, y + yb)]
                e = np.array([(b - a) * out_, yb - ya])
                L = np.linalg.norm(e)
                if L < 1e-6:
                    continue
                m = site.way(nor[i]) * (e[1] / L) - UP * (e[0] / L)
                W = np.linalg.norm(ring[j] - ring[i])
                o.add('Trim', P, m, [[0, 1, 2], [0, 2, 3]], [[0, run], [W, run], [W, run + L], [0, run + L]], col, (0, no * 255, 0, 0), site.way(way[i]))
                run += L
    for i in range(n):
        j = (i + 1) % n
        fr = site.frame(ring[i], ring[j])
        W = np.linalg.norm(ring[j] - ring[i])
        k = max(int(round(W / teeth)), 1)
        for s in np.linspace(0.12, W - 0.12, k + 1):
            bracket(near, fr, s, y + 0.02, out_ * 0.36, 0.36, 0.12, col)


def pergola(near, far, fr, s0, s1, y0, y1, d0, d1, posts, solid=True, pitch=0.42, slats=True, ends=(True, True), post=0.24, pedestal=0.62, over=0.35, free=False):
    """A roof of slats on white beams and posts: along s0..s1, from d0 (at the wall) to d1 out;
    `posts`: places along; y0 the terrace, y1 the slats' top; free: no wall behind it (all along)."""
    yb = y1 - 0.20
    for s in posts:
        a = d1 - pedestal
        slab(near, fr, 'Trim', s - pedestal / 2, s + pedestal / 2, y0, y0 + 1.16, a, d1, WHITE, leave='b', solid=solid)
        slab(near, fr, 'Trim', s - pedestal / 2 - 0.05, s + pedestal / 2 + 0.05, y0 + 1.16, y0 + 1.27, a - 0.05, d1 + 0.05, WHITE)
        c = d1 - pedestal / 2
        slab(near, fr, 'Trim', s - post / 2, s + post / 2, y0 + 1.27, yb - 0.55, c - post / 2, c + post / 2, WHITE, leave='bt', solid=solid)
        slab(near, fr, 'Trim', s - post / 2 - 0.07, s + post / 2 + 0.07, yb - 0.55, yb - 0.38, c - post / 2 - 0.07, c + post / 2 + 0.07, WHITE)
        if far is not None:
            slab(far, fr, 'Trim', s - 0.31, s + 0.31, y0, y0 + 1.2, a, d1, WHITE, leave='bw')
            slab(far, fr, 'Trim', s - 0.13, s + 0.13, y0 + 1.2, yb - 0.4, c - 0.13, c + 0.13, WHITE, leave='btw')
    c = d1 - pedestal / 2
    for q in ((c, True), (d0 + 0.08, False)):
        slab(near, fr, 'Trim', s0, s1, yb - 0.38, yb, q[0] - 0.11, q[0] + 0.11, WHITE)
        if far is not None and q[1]:
            slab(far, fr, 'Trim', s0, s1, yb - 0.38, yb, q[0] - 0.11, q[0] + 0.11, WHITE)
    if slats:
        k = max(int(round((s1 - s0) / pitch)), 1)
        for i in range(k + 1):
            s = s0 + 0.06 + i * (s1 - s0 - 0.12) / k
            slab(near, fr, 'Trim', s - 0.05, s + 0.05, yb, y1, d0, d1 + over, SLAT, leave='' if free else 'w')
    if far is not None:
        slab(far, fr, 'Trim', s0, s1, yb, y1, d0, d1 + over, SLAT, leave='w')


# --- letters and the emblem ---------------------------------------------------------------------------

_fonts = {}


def word(text, font, height, size=440):
    """The outline of a word, `height` metres from the foot of its letters to the top of a capital, centred on 0."""
    import cv2
    from PIL import Image, ImageDraw, ImageFont
    f = _fonts.setdefault((font, size), ImageFont.truetype(font, size))
    b = f.getbbox(text)
    W, H = b[2] - b[0] + 40, b[3] - b[1] + 40
    im = Image.new('L', (W, H), 0)
    ImageDraw.Draw(im).text((20 - b[0], 20 - b[1]), text, 255, font=f)
    a = (np.array(im) > 127).astype(np.uint8)
    cs, hi = cv2.findContours(a, cv2.RETR_CCOMP, cv2.CHAIN_APPROX_NONE)
    cap = f.getbbox('H')
    k = height / (cap[3] - cap[1])
    p = Polygon()
    for c, h in zip(cs, hi[0]):
        c = cv2.approxPolyDP(c, 1.6, True)[:, 0].astype(float)
        if len(c) < 3:
            continue
        q = Polygon(np.stack([(c[:, 0] - W / 2) * k, (H - 20 - (b[3] - cap[3]) - c[:, 1]) * k], 1)).buffer(0)
        p = p.union(q) if h[3] < 0 else p.difference(q)
    return p


# the wreath, measured on the straightened photo: the strokes of its upper right
# quarter (middle, length; the round's half width and height = 1), all pointing to the middle
STROKES = [(0.507, 0.700, 0.37), (0.640, 0.540, 0.33), (0.757, 0.370, 0.33), (0.830, 0.190, 0.31)]


def emblem(w, h, font):
    """The wreath of slanted strokes round an S, w and h its half width and height."""
    out = []
    t = 0.057
    for sx in (1, -1):
        for sy in (1, -1):
            for x, y, n in STROKES:
                q = [(x - n / 2, y - 0.055 - t), (x + n / 2, y + 0.045 - t), (x + n / 2, y + 0.045 + t), (x - n / 2, y - 0.055 + t)]
                out.append(Polygon([(a * sx * w, b * sy * h) for a, b in q]))
        out.append(Polygon([(sx * w * a, h * b) for a, b in ((0.74, 0.0), (0.985, 0.085), (0.93, 0.0), (0.985, -0.085))]))
    for sy in (1, -1):
        for arm, y0, y1, k in ((0.31, 0.865, 0.955, 0.075), (0.52, 0.745, 0.855, 0.11)):
            out.append(Polygon([(-arm * w, sy * y1 * h), (0, sy * y0 * h), (arm * w, sy * y1 * h), (arm * w, sy * (y1 - k) * h), (0, sy * (y0 - k) * h), (-arm * w, sy * (y1 - k) * h)][::sy]))
    s = word('S', font, 1.33 * h / 1.6)
    c = s.envelope.centroid
    return shapely.union_all([p.buffer(0) for p in out] + [affinity.translate(affinity.scale(s, 1.16 / 1.02, 1, origin=(c.x, c.y)), -c.x, -c.y)])


def lettered(text, boxes, y0, y1, font):
    """A word whose letters stand where the photo shows them: (left, right) of each, metres."""
    out = []
    for ch, (a, b) in zip(text.replace(' ', ''), boxes):
        p = word(ch, font, 1.0)
        l, d, r, u = p.bounds
        o = 0.015 if ch in 'SOCG' else 0.0                     # round letters reach a little over the line
        out.append(affinity.affine_transform(p, [(b - a) / (r - l), 0, 0, (y1 - y0 + 2 * o) / (u - d), a - l * (b - a) / (r - l), y0 - o - d * (y1 - y0 + 2 * o) / (u - d)]))
    return shapely.union_all(out)


# the Arabic name as strokes, read off the straightened photo (pixels of 1/120 m; y down)
SHIRATUN = [
    ([(110, 132), (112, 205), (102, 243), (72, 264), (40, 256), (24, 226), (28, 186)], 15), ([(70, 178), (70.1, 178)], 17),
    ([(228, 212), (229, 165), (214, 136), (190, 128), (168, 148), (163, 180), (180, 204), (228, 212), (222, 244), (200, 262), (172, 264)], 13),
    ([(228, 212), (412, 212), (424, 196), (426, 132)], 11), ([(424, 132), (426, 200)], 15), ([(391, 86), (391.1, 86)], 17), ([(419, 84), (419.1, 84)], 17),
    ([(502, 78), (502, 226)], 17),
    ([(598, 134), (598, 214), (586, 246), (542, 262)], 15), ([(598, 214), (786, 214)], 11), ([(788, 138), (788, 212)], 15), ([(768, 252), (768.1, 252)], 17), ([(796, 252), (796.1, 252)], 17),
    ([(786, 214), (1120, 214), (1140, 206), (1150, 180), (1152, 128)], 11), ([(1152, 128), (1150, 186)], 15), ([(966, 140), (966, 210)], 15), ([(1064, 134), (1064, 210)], 15),
    ([(1060, 36), (1060.1, 36)], 16), ([(1042, 62), (1042.1, 62)], 16), ([(1076, 62), (1076.1, 62)], 16)]


def shiratun(k=1.0):
    """The name in Arabic, its foot on 0, its left end at 0, k: metres a metre of the photo."""
    out = []
    for P, r in SHIRATUN:
        P = np.array(P, float)
        q = smooth(P, 3) if len(P) > 4 else P
        out.append(shapely.LineString(q).buffer(r, cap_style='flat' if len(P) > 2 or np.ptp(P) > 1 else 'square', join_style='round', quad_segs=2) if np.ptp(P[:, 0]) + np.ptp(P[:, 1]) > 1
                   else affinity.rotate(shapely.Point(P[0]).buffer(r, quad_segs=1), 0))
    p = shapely.union_all(out).simplify(1.2)
    return affinity.affine_transform(p, [k / 120, 0, 0, -k / 120, -8 * k / 120, 226 * k / 120])


def sign(near, far, fr, p, s, y, d=0.10, off=0.06, col=DARK, lit=1.0):
    """Letters of metal standing a little off the wall; lit: how bright they shine at night."""
    p = affinity.translate(p, s, y)
    n, m = drawn(near, 'Trim'), drawn(far, 'Trim')
    plate(near, p, fr, off, off + d, 'Trim', col, back=False)
    if far is not None:
        face(far, p.simplify(0.05), fr, 0.06, 1, 'Trim', col, (0, 0, 0, 0))
    if lit:
        burn(near, 'Trim', lit, n)
        burn(far, 'Trim', lit, m)


def horseshoe(near, far, fr, s, y, w, h, d0, d1, kx=1.0, ky=1.0, paint=None, mark=None, fill=True):
    """The great arch in a square opening w x h (its left foot at s - w/2, y): the
    band of plaster between two white lines, lattice in the corners. d1 its face."""
    a, b = key(KEY_IN, s, y, kx, ky), key(KEY_OUT, s, y, kx, ky)
    hole = rect(s - w / 2, s + w / 2, y, y + h)
    ring = b.difference(a).intersection(hole)
    col, mk = paint, mark
    for sg, d in ((1, d1), (-1, d0)):
        face(near, ring, fr, d, sg, 'Wall', col, mk)
    rim(near, ring, fr, d0, d1, 'Trim', lambda m, n: (WHITE, (0, 0, 0, 0)))
    for q in (a.buffer(0.07, join_style='mitre').difference(a), b.difference(b.buffer(-0.07, join_style='mitre')).difference(a)):
        q = q.intersection(hole)
        for sg, d in ((1, d1), (-1, d0)):
            plate(near, q, Frame(fr.o + fr.n * d, fr.s * sg if sg > 0 else fr.s, fr.t, fr.n * sg), 0, 0.045, 'Trim', WHITE)
    if fill:
        mid = (d0 + d1) / 2
        face(near, hole.difference(b), fr, mid, 1, 'Lattice', LATT, (0, 0, 0, 0))
    if far is not None:
        face(far, ring, fr, d1, 1, 'Wall', col, mk)
        face(far, ring, fr, d0, -1, 'Wall', col, mk)
        face(far, a.buffer(0.10).difference(a).intersection(hole).simplify(0.05), fr, d1 + 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        if fill:
            for sg in (1, -1):
                face(far, hole.difference(b).simplify(0.05), fr, mid + sg * 0.01, sg, 'Trim', (0.30, 0.25, 0.20, 0.7), (0, 0, 0, 0))
    return a

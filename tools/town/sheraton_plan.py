"""What all parts of the Sheraton share (tools/town/sheraton.py): its plan, its
heights and colours as measured on the photographs, and the pieces drawn again
and again. U runs along the main front from west to east, V into the house, metres."""
import os
import sys

import numpy as np
import shapely
from shapely.geometry import Polygon, box

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.path.insert(0, os.path.join(here, '../ruins'))
from parts import *  # noqa: E402,F403
from parts import ARCHED, BAY, GLASS, GRID, HALL, LIT, RAILED, pic  # noqa: E402,F401
from parts import BRONZE, CURTAINS, DARK, LATT, OUTER, SLAT, TILE, WHITE, WOOD, Side, Site  # noqa: E402,F401
from shape import UP, Frame, Out, bar, cuboid, face, polys, rim, triangles  # noqa: E402,F401

SITE = Site(np.radians(7.9), -456.4, -199.4, 3.0)              # (its floor lies 3 m over the game's zero: the street before it is then the town's)
L = [0.0, 8.76, 12.76, 16.76, 20.76, 24.75, 28.75]             # the floors
ROOF, BAND, LOW, BACK, TOP = 33.40, 34.75, 30.05, 35.10, 41.75  # the roof; the foot of the white crests: the high part, the low ends, the storey over the west one, the great tower
APEX, DEEP = np.array([32.30, 22.35]), 22.35                   # where the garden fronts would meet; how deep the wings are
EAST = float(APEX[0] + DEEP)                                   # wing B's street front
HIGH, END, OUT = 36.85, 46.20, 5.90                            # metres from APEX along a wing: its high part, all of it; how deep the garden's terraces are
WEST, NORTH = -18.69, 79.37                                    # where the terraces end
SLIM = (-18.69, -15.71, 9.69, 13.42)                           # the slim tower with the wreath: U, U, V, V
OCHRE = (0.79, 0.62, 0.33)
DARKLATT = (0.24, 0.185, 0.145, 0.6)
PALELATT = (0.56, 0.485, 0.39)                                 # the garden's side: painted paler than the front's
LEAFWOOD = (0.50, 0.375, 0.25, 0.5)
CORN = [(0.0, 0.0), (0.05, 0.0), (0.05, 0.10), (0.36, 0.14), (0.36, 0.26), (0.52, 0.28), (0.52, 0.42), (0.74, 0.52), (0.80, 0.62), (0.98, 0.70), (1.0, 0.82), (0.0, 0.90)]
SERIF, SANS = '/usr/share/fonts/truetype/freefont/FreeSerifBold.ttf', '/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
NAME = [(-5.23, -4.27), (-3.81, -2.76), (-2.22, -1.44), (-0.98, -0.05), (0.35, 1.49), (1.37, 2.52), (2.83, 4.10), (4.49, 5.62)]     # the letters of SHERATON, metres from the wreath's axis
NAME_LIT = 0.0                                                 # the great tower's letters and wreaths at night: dark as seen from the street (1.0: lit, as on the hotel's own pictures)
HALF = float(np.sqrt(0.5))
DB, NB = np.array([HALF, HALF]), np.array([-HALF, HALF])       # along the bay in the garden's inner corner, out of it


def G(w, d, t=0.0):
    """A place by wing: d metres from APEX along wing w ('a' to the west, 'b' to the north), t metres out of its garden front."""
    return (float(APEX[0] - d), float(APEX[1] + t)) if w == 'a' else (float(APEX[0] - t), float(APEX[1] + d))


def B(d, n):
    """Wing B: d metres from APEX along it, n behind its street front."""
    return (EAST - n, float(APEX[1] + d))


def K(v, d):
    """The garden's inner corner: v metres along the bay from its middle (towards wing B), d out from APEX."""
    return APEX + DB * v + NB * d


def patch(w, d0, d1, t0, t1):
    a, b = G(w, d0, t0), G(w, d1, t1)
    return box(min(a[0], b[0]), min(a[1], b[1]), max(a[0], b[0]), max(a[1], b[1]))


class Base:
    PARTS = 'abfgc'                                            # wing A, wing B, the front's low parts, the garden's, the conference centre

    def __init__(self):
        self.near = {k: Out() for k in self.PARTS}
        self.fars = {k: Out() for k in self.PARTS}
        self.rng = np.random.default_rng(1125)
        self.no = 0.0
        self.sides, self.decks = [], []                        # every wall; every roof and terrace: its outline, its height

    def use(self, k):
        """The drawings of one part of the building: from near, from far."""
        self.far = self.fars[k]
        return self.near[k], self.far

    # -- small helps
    def n(self):
        self.no = (self.no + 0.61803) % 1.0
        return round(self.no * 0.96 + 0.02, 4)

    def side(self, a, b, h0, h1, top=None, **k):
        self.sides.append(Side(SITE, a, b, h0, h1, no=0.31, paint=OCHRE, top=top, **k))
        return self.sides[-1]

    def broken(self):
        r = self.rng.random()
        return 0.0 if r < 0.72 else float(self.rng.uniform(0.25, 0.95))

    def window(self, sd, o, s, k, w=2.66, hood_=False, **q):
        window(sd, o, self.far, s, L[k], self.n(), w, self.broken(), **q)
        if hood_:
            hood(o, self.far, sd.fr, s, L[k] + 3.65)

    def low_window(self, sd, o, s, y0, y1, w=2.0, panels=(), border=0.33, nx=2, lattice=()):
        """A tall window of the ground floor: a white border, glass and lattice one over the other."""
        hole = rect(s - w / 2, s + w / 2, y0, y1)
        ring = rect(s - w / 2 - border, s + w / 2 + border, y0 - border, y1 + border).difference(hole)
        sd.cut.append(hole)
        plate(o, ring, sd.fr, 0, 0.05, 'Trim', WHITE)
        no = self.n()
        for a, b, kind in panels:
            if kind == 'g':
                pane(o, sd.fr, s, w, a, b, -0.20, no, nx, 1, self.broken())
            else:
                quad(o, sd.fr, 'Trim', s - w / 2, s + w / 2, a, b, -0.20, (0.16, 0.13, 0.11, 0.8), solid=True)
                quad(o, sd.fr, 'Lattice', s - w / 2, s + w / 2, a, b, -0.10, LATT)
                for y in (a, b):
                    slab(o, sd.fr, 'Trim', s - w / 2, s + w / 2, y - 0.04, y + 0.04, -0.15, -0.06, LATT, leave='lrw')
        for (_, a, _), (b, _, _) in zip(panels, panels[1:]):
            slab(o, sd.fr, 'Trim', s - w / 2, s + w / 2, a, b, -0.20, 0.05, WHITE, leave='lrw')
        quad(self.far, sd.fr, 'Trim', s - w / 2 - border, s + w / 2 + border, y0 - border, y1 + border, 0.04, WHITE)
        for a, b, kind in panels:
            pic(self.far, sd.fr, s - w / 2, s + w / 2, a, b, 0.06, GLASS if kind == 'g' else GRID, no, nx)

    def spot(self, o, fr, *at):
        """The little floodlights on the wall."""
        for s in at:
            slab(o, fr, 'Trim', s - 0.20, s + 0.20, 13.10, 13.30, 0.06, 0.40, DARK, leave='w')
            slab(o, fr, 'Trim', s - 0.04, s + 0.04, 13.16, 13.24, 0, 0.06, DARK, leave='wf')
            lamp(o, 'up', fr.at([[s, 13.36]], 0.42)[0], UP - fr.n * 0.05)

    def eaves(self, o, ring, y):
        """The lamps hidden under a tower's wide cornice, whose foot is y high."""
        for a, b in zip(ring, list(ring[1:]) + [ring[0]]):
            w = float(np.hypot(b[0] - a[0], b[1] - a[1]))
            n = max(int(round(w / 3.4)), 1)
            for i in range(n):
                led(o, 'eave', SITE.frame(a, b), w * i / n + 0.22, w * (i + 1) / n - 0.22, y - 0.20, 0.34, (0.25, 1.0))

    def down(self, o, h, *at, kind='down'):
        """Lamps in a ceiling h high, by plan."""
        for q in at:
            lamp(o, kind, SITE.at(q, h))

    def arched(self, sd, o, s, w, y0, spring, top, border=0.36, glass=True, bars=2, open_=False, band=None, dado=1.12):
        """A segmental arch with a white border; glass with a lattice band in it."""
        out_ = arch(s, w, y0, spring, top)
        r = (w - 2 * border)
        inn = arch(s, r, y0, spring, top - border * 1.15)
        sd.cut.append(inn)
        plate(o, out_.difference(inn), sd.fr, 0, 0.05, 'Trim', WHITE)
        face(self.far, out_, sd.fr, 0.04, 1, 'Trim', WHITE, (0, 0, 0, 0))
        if not glass:
            face(self.far, inn, sd.fr, 0.06, 1, 'Trim', (0.13, 0.115, 0.10, 0.5), (0, 0, 0, 0))
        else:
            a, b, c, d = s - r / 2, s + r / 2, y0, top - border * 1.15
            no = self.n()
            v = self.broken()
            fr = sd.fr
            q = CURTAINS[int(no * 997) % 4]
            for g in polys(inn):
                P, T = triangles(g)
                o.add('Vitre', fr.at(P, -0.22), fr.n, T, P - [a, c], (*q, v), (bars * 16 + 3, no * 255, r / 16 * 255, (d - c) / 16 * 255), fr.s, None, not open_)
                burn(o, 'Vitre', LIT[-1])
                self.far.add('Facade', fr.at(P, 0.06), fr.n, T, P - [a, c], LATT, (HALL + 8 * bars, no * 255, r / 16 * 255, (d - c) / 16 * 255), fr.s)
                burn(self.far, 'Facade', LIT[-1])
            y = y0 + (spring - y0) * 0.79
            for p, h in ((y, 0.70) if band is None else (band[0], band[1] - band[0]), (y0 + 0.05, dado)):
                quad(o, fr, 'Lattice', a, b, p, p + h, -0.14, LATT)
                for e in (p, p + h):
                    slab(o, fr, 'Trim', a, b, e - 0.04, e + 0.04, -0.19, -0.09, LATT, leave='lrw')

    def strip(self, o, a, b, y0, y1, first, last, dark=()):
        """The glass at a corridor's end, one lattice band a storey; dark: the storeys without light at night."""
        fr = SITE.frame(a, b)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        for k in range(first, last + 1):
            no = self.n()
            with lamps(0.0 if k in dark else 0.9):             # the corridors' lights burn
                pane(o, fr, W / 2, W, L[k] + 0.25, L[k] + 2.92, 0, no, 2, 2, self.broken())
                pic(self.far, fr, 0, W, L[k] + 0.25, L[k] + 2.92, 0.02, GLASS, no)
            y = L[k] + 4.24 if k < last else y1
            quad(o, fr, 'Trim', 0, W, L[k] + 2.92, y, -0.02, (0.17, 0.14, 0.12, 0.8), solid=True)
            quad(o, fr, 'Lattice', 0, W, L[k] + 2.92, y, 0.03, LATT)
            for e in (L[k] + 2.92, y):
                slab(o, fr, 'Trim', 0, W, e - 0.05, e + 0.05, -0.02, 0.07, LATT, leave='lrw')
            pic(self.far, fr, 0, W, L[k] + 2.92, y, 0.02, GRID)
        if y0 < L[first] + 0.25:
            quad(o, fr, 'Trim', 0, W, y0, L[first] + 0.25, 0, LATT, solid=True)

    def loggia(self, sd, o, s, k, w=3.1, notch=True):
        """An open arch before a small room at the corner, its lattice hanging lower in the middle."""
        f = L[k]
        p = arch(s, w, f + 0.70, f + 2.58, f + 3.11).union(rect(s - w * 0.28, s + w * 0.28, f + 0.05, f + 0.75))
        sd.cut.append(p)
        sd.inner = rect(s - 2.15, s + 2.15, f, f + 3.45).union(sd.inner or Polygon())
        fr = sd.fr
        slab(o, fr, 'Trim', s - w * 0.28 - 0.06, s + w * 0.28 + 0.06, f - 0.03, f + 0.05, -0.30, 0.10, WHITE)
        for sg in (-1, 1):
            a, b = sorted((s + sg * w * 0.28, s + sg * w / 2))
            slab(o, fr, 'Trim', a, b, f + 0.62, f + 0.70, -0.30, 0.06, WHITE, leave='')
            rail(o, fr, a, b, f + 0.70, f + 1.36, 0.02, posts=1)
        rail(o, fr, s - w * 0.28, s + w * 0.28, f + 0.05, f + 1.36, 0.05, posts=2, solid=True)
        face(self.far, p, fr, 0.03, 1, 'Trim', (0.13, 0.115, 0.10, 0.6), (0, 0, 0, 0))
        pic(self.far, fr, s - w / 2, s + w / 2, f + 0.36, f + 1.36, 0.05, GRID)

    def nook(self, o, p, k, doors=(), y=None, h=3.45, kind=0, skip=()):
        """An open room behind an arch: p its corners (counter-clockwise in the plan), doors: (side, middle, width)."""
        y = L[k] if y is None else y
        n = len(p)
        for i in range(n):
            if i in skip:
                continue
            a, b = p[(i + 1) % n], p[i]                         # seen from inside
            sd = Side(SITE, a, b, y, y + h, no=0.31, paint=OCHRE, thick=0.12, top=y + h + 6.0)
            for q in doors:
                if q[0] == i:
                    sd.cut.append(rect(sd.L - q[1] - q[2] / 2, sd.L - q[1] + q[2] / 2, y, y + 2.62))
                    pane(o, sd.fr, sd.L - q[1], q[2], y, y + 2.62, -0.10, self.n(), 2, 1, self.broken())
            holes = shapely.union_all(sd.cut) if sd.cut else Polygon()
            m = sd.p.difference(holes)
            face(o, m, sd.fr, 0, 1, 'Wall', sd.col(), (OUTER, 80, 60, 0))
            rim(o, m, sd.fr, -0.12, 0, 'Wall', lambda a_, b_: (sd.col(), (OUTER, 80, 60, 0)), False, lambda a_, b_: abs(a_[0]) < 0.01 or abs(a_[0] - sd.L) < 0.01 or a_[1] < y + 0.01 or a_[1] > y + h - 0.01)
        self.floor(o, Polygon(p), y + 0.01, kind=kind, far=False)
        self.ceiling(o, Polygon(p), y + h, in_=60)

    def crest(self, o, a, b, y=BAND, ends=(True, True), domes=None, k=1.0, h=0.36, thick=0.30, far=True):
        fr = SITE.frame(a, b)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        crest(o, self.far if far else None, fr, 0, W, y, h, ends, domes, thick, k)

    def floor(self, o, p, y, kind=200, no=0.3, sandy=0.35, far=True, under=False, name='Floor'):
        """A flat floor or roof with the plan's outline p."""
        fr = Frame(SITE.at((0, 0), y), SITE.way((1, 0)), SITE.way((0, 1)), UP * (-1 if under else 1))
        if far and not under:
            self.decks.append((p, y))
        for q in ([o] if not far else [o, self.far]):
            face(q, p, fr, 0, 1, name, (1, 1, 1, sandy), (kind, no * 255, 0, 0))

    def ceiling(self, o, p, y, c=(0.80, 0.76, 0.68), in_=40):
        fr = Frame(SITE.at((0, 0), y), SITE.way((1, 0)), SITE.way((0, 1)), -UP)
        face(o, p, fr, 0, 1, 'Wall', (*c, 1.0), (OUTER, 0.31 * 255, in_, 0))

    def yard(self, o, a, b, y0, y1, **k):
        """A plain stretch of wall without openings, near and far."""
        sd = self.side(a, b, y0, y1, **k)
        sd.draw(o, self.far)
        return sd

    def leaf(self, o, fr, a, b, d, turn, h=3.4, col=LEAFWOOD):
        """A glass door leaf in its frame, hung at a, reaching to b, turned open."""
        w = abs(b - a) - 0.12
        sg = 1 if b > a else -1
        c, s = np.cos(turn), np.sin(turn)
        ax = fr.s * sg * c - fr.n * abs(s)
        nn = np.cross(ax, UP) * sg
        f2 = Frame(fr.o + fr.s * (a + sg * 0.06) + fr.n * d, ax, UP, _unit3(nn))
        for q in ((0, 0.09, 0, h), (w - 0.09, w, 0, h), (0.09, w - 0.09, 0, 0.12), (0.09, w - 0.09, h - 0.10, h)):
            slab(o, f2, 'Trim', *q, -0.03, 0.03, col, leave='')
        for y in (0.98, 1.92):
            slab(o, f2, 'Trim', 0.09, w - 0.09, y, y + 0.07, -0.05, 0.05, WHITE, leave='lr')
        if abs(turn) < 0.01:
            pane(o, f2, w / 2, w - 0.18, 0.12, h - 0.1, 0, self.n(), 1, 1, 0.5, (0.2, 0.18, 0.15))
        quad(o, f2, None, 0, w, 0, h, 0, BRONZE, solid=True)

    def glassrail(self, o, fr, P, d, h=1.0):
        """A handrail on thin posts with glass between, along a line on a wall's frame (metres along, up)."""
        P = np.asarray(P, float)
        for a, b in zip(P[:-1], P[1:]):
            w = b[0] - a[0]
            k = max(int(round(w / 1.4)), 1)
            for i in range(k + 1):
                p = a + (b - a) * i / k
                slab(o, fr, 'Trim', p[0] - 0.02, p[0] + 0.02, p[1], p[1] + h, d - 0.02, d + 0.02, (0.30, 0.29, 0.27, 0.4), leave='bt')
            A, Z = fr.at([a + [0, h]], d)[0], fr.at([b + [0, h]], d)[0]
            bar(o, A, Z, 0.03, (0.30, 0.29, 0.27, 0.4), 'Trim')
            q = np.array([a + [0, 0.10], b + [0, 0.10], b + [0, h - 0.12], a + [0, h - 0.12]])
            for sg in (1, -1):
                o.add('Pane', fr.at(q, d + sg * 0.004), fr.n * sg, [[0, 1, 2], [0, 2, 3]], q, (1, 1, 1, 1), (0, 0, 0, 0), fr.s)
            r = np.array([a, b, b + [0, h], a + [0, h]])
            o.solid.append(fr.at(r, d)[[0, 1, 2, 0, 2, 3]])

    def shoe(self, o, f, hole, inn, out_, T, top, foot=-0.6):
        """The portico's great arch: plaster between white lines, lattice in the corners."""
        far = self.far
        fr = f.fr
        ring = out_.difference(inn).intersection(rect(0, 99, foot, top))
        d1, d0 = -0.10, -T + 0.10
        for sg, d in ((1, d1), (-1, d0)):
            face(o, ring, fr, d, sg, 'Wall', f.col(), f.mk())
            for e in (inn.buffer(0.08, join_style='mitre').difference(inn), out_.difference(out_.buffer(-0.08, join_style='mitre')).difference(inn)):
                e = e.intersection(rect(0, 99, foot + 0.3, top))
                fd = Frame(fr.o + fr.n * d, fr.s, fr.t, fr.n * sg)
                plate(o, e, fd, 0, 0.05, 'Trim', WHITE)
                if sg > 0:
                    face(far, e.simplify(0.04), fr, d + 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        rim(o, ring, fr, d0, d1, 'Wall', lambda a, b: (f.col(), f.mk()))
        lat = hole.difference(out_)
        face(o, lat, fr, (d0 + d1) / 2, 1, 'Lattice', LATT, (0, 0, 0, 0))
        for sg, d in ((1, d1), (-1, d0)):
            face(far, ring.simplify(0.04), fr, d, sg, 'Wall', f.col(), f.mk())
        face(far, lat, fr, d1 - 0.1, 1, 'Lattice', LATT, (0, 0, 0, 0))

    def sidearch(self, o, s, hole, oa, ia, d=(-0.62, -0.12)):
        """A porch's side: a flat arch, plaster between its two lines oa and ia, in an opening; lattice over it."""
        far = self.far
        s.cut.append(hole)
        s.through = hole
        s.draw(o, far)
        ring = oa.difference(ia).intersection(hole)
        for sg, e_ in ((1, d[1]), (-1, d[0])):
            face(o, ring, s.fr, e_, sg, 'Wall', s.col(), s.mk())
            for e in (ia.buffer(0.08, join_style='mitre').difference(ia), oa.difference(oa.buffer(-0.08, join_style='mitre')).difference(ia)):
                plate(o, e.intersection(hole), Frame(s.fr.o + s.fr.n * e_, s.fr.s, s.fr.t, s.fr.n * sg), 0, 0.04, 'Trim', WHITE)
            face(far, ring, s.fr, e_, sg, 'Wall', s.col(), s.mk())
        rim(o, ring, s.fr, *d, 'Wall', lambda a_, b_: (s.col(), s.mk()))
        face(o, hole.difference(oa), s.fr, sum(d) / 2, 1, 'Lattice', LATT, (0, 0, 0, 0))
        face(far, hole.difference(oa), s.fr, d[1] - 0.08, 1, 'Lattice', LATT, (0, 0, 0, 0))


def _unit3(v):
    return v / np.linalg.norm(v)

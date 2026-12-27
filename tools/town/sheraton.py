"""The Sheraton of Nouakchott (opened in November 2025), drawn from photographs.

Its plan is not published. Every place and height below was measured on three
of the hotel's own pictures (the entrance, the compound, the pool): cameras
solved together on 90 edges and corners, half a pixel off on average; the
scale set by the satellite picture (pool, both porticos, the conference roof),
the sun loungers and the parasols, which agree. What no picture shows (the
stairs, the corridors, the back of the house) is made up to fit.
U runs along the main front from west to east, V into the house, metres; wing B
has its own s (away from the front) and n (from its outer face to the garden).
    PYTHONPATH=... python3 tools/town/sheraton.py [out folder]
writes near_*.ruin (what one sees and walks into) and far_*.ruin (from afar), part by part."""
import os
import sys

import numpy as np
import shapely
from shapely import affinity
from shapely.geometry import Polygon, box

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
sys.path.insert(0, os.path.join(here, '../ruins'))
from parts import *  # noqa: E402,F403
from parts import ARCHED, BAY, GLASS, GRID, HALL, RAILED, pic  # noqa: E402
from parts import BRONZE, CURTAINS, DARK, LATT, OUTER, SLAT, TILE, WHITE, WOOD, Side, Site  # noqa: E402
from shape import UP, Frame, Out, cuboid, face, polys, rim  # noqa: E402

SITE = Site(np.radians(4.2), -455.2, -196.4)
L = [0.0, 8.76, 12.76, 16.76, 20.76, 24.75, 28.75]             # the floors
ROOF, BAND, LOW = 33.40, 34.75, 30.24                          # the roof, the foot of the white crests: the high part, the low ends
OCHRE = (0.79, 0.62, 0.33)
OB, BETA = np.array([56.148, 21.881]), np.radians(97.01)
SD, ND = np.array([np.cos(BETA), np.sin(BETA)]), np.array([-np.sin(BETA), np.cos(BETA)])
DARKLATT = (0.24, 0.185, 0.145, 0.6)
PALELATT = (0.56, 0.485, 0.39)                                 # the garden's side: painted paler than the front's
LEAFWOOD = (0.50, 0.375, 0.25, 0.5)
CORN = [(0.0, 0.0), (0.05, 0.0), (0.05, 0.10), (0.36, 0.14), (0.36, 0.26), (0.52, 0.28), (0.52, 0.42), (0.74, 0.52), (0.80, 0.62), (0.98, 0.70), (1.0, 0.82), (0.0, 0.90)]
SERIF, SANS = '/usr/share/fonts/truetype/freefont/FreeSerifBold.ttf', '/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
NAME = [(-5.35, -4.37), (-3.90, -2.83), (-2.27, -1.47), (-1.00, -0.05), (0.36, 1.53), (1.40, 2.58), (2.90, 4.20), (4.60, 5.75)]     # the letters of SHERATON, metres from the wreath's axis


def B(s, n):
    return tuple(OB + SD * s + ND * n)


class House:
    def __init__(self):
        self.near = {k: Out() for k in 'abfg'}                 # wing A, wing B, the front's low parts, the garden's
        self.fars = {k: Out() for k in 'abfg'}
        self.lid = {i: Out() for i in range(7)}
        self.rng = np.random.default_rng(1125)
        self.no = 0.0
        self.sides = []
        self.wins = []                                         # what the rooms behind need: (storey, plan place, way, width, foot, head, open)

    def use(self, k):
        """The drawings of one part of the building: from near, from far."""
        self.far = self.fars[k]
        return self.near[k], self.far

    # -- small helps
    def n(self):
        self.no = (self.no + 0.61803) % 1.0
        return round(self.no * 0.96 + 0.02, 4)

    def side(self, a, b, h0, h1, top=None, **k):
        return Side(SITE, a, b, h0, h1, no=0.31, paint=OCHRE, top=top, **k)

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

    def arched(self, sd, o, s, w, y0, spring, top, border=0.36, glass=True, bars=2, open_=False):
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
                from shape import triangles
                P, T = triangles(g)
                o.add('Vitre', fr.at(P, -0.22), fr.n, T, P - [a, c], (*q, v), (bars * 16 + 3, no * 255, r / 16 * 255, (d - c) / 16 * 255), fr.s, None, not open_)
                self.far.add('Facade', fr.at(P, 0.06), fr.n, T, P - [a, c], LATT, (HALL + 8 * bars, no * 255, r / 16 * 255, (d - c) / 16 * 255), fr.s)
            y = y0 + (spring - y0) * 0.79
            for p, h in ((y, 0.70), (y0 + 0.05, 1.12)):
                quad(o, fr, 'Lattice', a, b, p, p + h, -0.14, LATT)
                for e in (p, p + h):
                    slab(o, fr, 'Trim', a, b, e - 0.04, e + 0.04, -0.19, -0.09, LATT, leave='lrw')

    def strip(self, o, a, b, y0, y1, first, last, frame=True):
        """The glass at a corridor's end, one lattice band a storey."""
        fr = SITE.frame(a, b)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        for k in range(first, last + 1):
            no = self.n()
            pane(o, fr, W / 2, W, L[k] + 0.25, L[k] + 2.92, 0, no, 2, 2, self.broken())
            y = L[k] + 4.24 if k < last else y1
            quad(o, fr, 'Trim', 0, W, L[k] + 2.92, y, -0.02, (0.17, 0.14, 0.12, 0.8), solid=True)
            quad(o, fr, 'Lattice', 0, W, L[k] + 2.92, y, 0.03, LATT)
            for e in (L[k] + 2.92, y):
                slab(o, fr, 'Trim', 0, W, e - 0.05, e + 0.05, -0.02, 0.07, LATT, leave='lrw')
            pic(self.far, fr, 0, W, L[k] + 0.25, L[k] + 2.92, 0.02, GLASS, no)
            pic(self.far, fr, 0, W, L[k] + 2.92, y, 0.02, GRID)
        if y0 < L[first] + 0.25:
            quad(o, fr, 'Trim', 0, W, y0, L[first] + 0.25, 0, LATT, solid=True)

    def loggia(self, sd, o, s, k, w=3.1, notch=True):
        """An open arch before a small room at the corner, its lattice hanging lower in the middle."""
        f = L[k]
        p = arch(s, w, f + 0.70, f + 2.58, f + 3.11).union(rect(s - w * 0.28, s + w * 0.28, f + 0.05, f + 0.75))
        sd.cut.append(p)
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
            rim(o, m, sd.fr, -0.12, 0, 'Wall', lambda a_, b_: (sd.col(), (OUTER, 80, 60, 0)), False, lambda a_, b_: abs(a_[0]) < 0.01 or abs(a_[0] - sd.L) < 0.01 or b_[1] < -0.9 or a_[1] > y + h - 0.01)
        self.floor(o, Polygon(p), y + 0.01, kind=kind, far=False)
        self.ceiling(o, Polygon(p), y + h, in_=60)

    def crest(self, o, a, b, y=BAND, ends=(True, True), domes=None, k=1.0, h=0.36, thick=0.30, far=True):
        fr = SITE.frame(a, b)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        crest(o, self.far if far else None, fr, 0, W, y, h, ends, domes, thick, k)

    def floor(self, o, p, y, kind=200, no=0.3, sandy=0.35, far=True, under=False, name='Floor'):
        """A flat floor or roof with the plan's outline p."""
        fr = Frame(SITE.at((0, 0), y), SITE.way((1, 0)), SITE.way((0, 1)), UP * (-1 if under else 1))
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

    # -- wing A, the towers at its ends --------------------------------------------------------------
    PAIRS = [(8.27, 12.48), (18.02, 22.23), (27.77, 31.98), (37.51, 41.72)]

    def wing_a(self):
        o, far = self.use('a')
        f = self.side((0, 0), (44.20, 0), 0.0, BAND, top=BAND + 0.4)
        f.p = rect(0.35, 44.20, 8.60, BAND).union(rect(15.35, 44.20, -0.4, 8.7))
        cols = [2.46] + [c for p in self.PAIRS for c in p]
        for i, c in enumerate(cols):
            single = i == 0
            for k in (3, 4):
                self.window(f, o, c, k, hood_=single or k == 3)
            if c < 15:
                self.window(f, o, c, 2)
                door(f, o, far, c, 1.90, L[1] + 0.02, L[1] + 2.62, self.n(), broken=self.broken())
            else:
                joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()))
            if single:
                for k in (5, 6):
                    self.window(f, o, c, k, hood_=True)
        for a, b in self.PAIRS:
            m = (a + b) / 2
            for k in (5, 6):
                for c in (a - 0.18, b - 0.14):
                    door(f, o, far, c, 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, f.fr, m - 3.70, m + 3.70, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, f.fr, m - 3.65, m + 3.65, L[6], self.n())
            slab(o, f.fr, 'Wall', m - 0.19, m + 0.19, L[1] + (0.0 if a > 15 else 3.9), L[5] - 0.62, 0, 0.05, f.col(), f.mk(), leave='wbt')
        self.ground_front(f, o)
        f.draw(o, far)
        self.crest(o, (0.35, 0), (44.20, 0), domes=[22.45])
        # the narrow gap before the great tower
        self.yard(o, (44.20, 0), (44.20, 1.6), 0, BAND)
        self.yard(o, (44.20, 1.6), (45.82, 1.6), 0, BAND - 0.6)
        self.crest(o, (44.20, 0), (44.20, 8.0), ends=(True, False), domes=[])

        # the west stair tower
        t = [(-4.82, 0.94), (0.35, 0.94), (0.35, 5.76), (-4.82, 5.76)]
        s = self.side(t[0], t[1], 8.60, 37.30, top=37.5)
        s.draw(o, far)
        self.yard(o, t[1], (0.35, 0.0), 8.60, BAND)
        self.yard(o, t[1], t[2], BAND - 1.4, 37.30, top=37.5)
        self.yard(o, t[2], t[3], ROOF - 5.0, 37.30, top=37.5)
        self.yard(o, t[3], t[0], L[6], 37.30, top=37.5)
        self.yard(o, (-4.82, 0.0), t[0], 8.60, LOW)
        cornice(o, far, SITE, t, 37.28, 1.90, [(a, h * 1.55) for a, h in CORN], (0.70, 0.60, 0.44, 0.85))
        self.floor(o, Polygon([(-6.7, -0.95), (2.2, -0.95), (2.2, 7.6), (-6.7, 7.6)]), 38.62)
        x = [(-4.3, 1.4), (-0.1, 1.4), (-0.1, 5.3), (-4.3, 5.3)]
        for i in range(4):
            self.yard(o, x[i], x[(i + 1) % 4], 38.6, 39.70)
        self.floor(o, Polygon(x), 39.70)

        # the low block at the west end: five storeys, terraces cut out of its corners
        f = self.side((-14.80, 0), (-4.82, 0), 8.60, LOW, top=LOW + 0.5)
        f.p = rect(0, 9.98, 8.60, L[5] - 0.45).union(rect(4.70, 9.98, 8.6, LOW))
        c1, c2 = -7.72 + 14.8, -12.80 + 14.8
        for k in (2, 3, 4, 5):
            self.window(f, o, c1, k, hood_=k > 2)
        self.window(f, o, c2, 2)
        for k in (3, 4):
            self.loggia(f, o, c2, k)
        for c in (c1, c2):
            door(f, o, far, c, 1.90, L[1] + 0.02, L[1] + 2.62, self.n(), broken=self.broken())
        f.draw(o, far)
        self.crest(o, (-10.10, 0), (-4.82, 0), LOW, domes=[2.64], h=0.50, k=0.80)
        self.corner(o, SITE.frame((-14.80, 0), (-10.10, 0)), 4.70, 2.6, self.n(), True)
        self.yard(o, (-10.10, 2.6), (-10.10, 0), L[5] - 0.45, LOW)
        s = self.side((-14.80, 2.6), (-10.10, 2.6), L[5], LOW)
        door(s, o, far, 2.6, 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.crest(o, (-14.80, 2.6), (-10.10, 2.6), LOW, ends=(True, False), domes=[2.4], h=0.50, k=0.80)
        self.crest(o, (-10.10, 2.6), (-10.10, 0), LOW, ends=(False, True), domes=[], h=0.50, k=0.80)
        # its west end
        w = self.side((-14.80, 18.5), (-14.80, 0), 8.60, LOW)
        w.p = rect(0, 18.5, 8.6, L[5] - 0.45).union(rect(2.6, 15.9, 8.6, LOW)).difference(rect(8.9, 11.6, 8.6, LOW + 1))
        for k in (3, 4):
            self.loggia(w, o, 1.45, k, 2.5)
        w.draw(o, far)
        self.strip(o, (-14.78, 9.6), (-14.78, 6.9), 8.6, LOW + 0.0, 1, 5)
        for k in (3, 4):
            self.nook(o, [(-14.5, 0.32), (-10.9, 0.32), (-10.9, 2.5), (-14.5, 2.5)], k, [(2, 2.0, 1.9)], skip=(0,))
            self.nook(o, [(-14.48, 15.9), (-10.3, 15.9), (-10.3, 18.18), (-14.48, 18.18)], k, [(0, 2.4, 1.9)], skip=(2, 3))
        self.crest(o, (-14.80, 15.9), (-14.80, 9.6), LOW, ends=(True, True), domes=[], h=0.50, k=0.80)
        # the storey set back over it
        u = [(-14.80, 5.0), (-4.82, 5.0), (-4.82, 13.6), (-14.80, 13.6)]
        s = self.side(u[0], u[1], L[6], BAND)
        door(s, o, far, 6.6, 1.9, L[6] + 0.05, L[6] + 2.62, self.n())
        s.draw(o, far)
        s = self.side((-4.82, 13.6), u[3], L[6], BAND)
        door(s, o, far, 2.6, 1.9, L[6] + 0.05, L[6] + 2.62, self.n())
        door(s, o, far, 7.2, 1.9, L[6] + 0.05, L[6] + 2.62, self.n())
        s.draw(o, far)
        self.yard(o, u[3], (-14.80, 9.6), L[6], BAND)
        self.yard(o, (-14.80, 6.9), u[0], L[6], BAND)
        self.strip(o, (-14.78, 9.6), (-14.78, 6.9), L[6] - 0.4, BAND, 6, 6)
        self.crest(o, u[0], u[1], ends=(True, False), domes=[6.0])
        self.crest(o, (-4.82, 13.6), u[3], ends=(False, True), domes=[3.4])
        self.crest(o, u[3], u[0], domes=[])
        self.floor(o, Polygon(u), ROOF)
        self.floor(o, Polygon([(-14.8, 0), (-4.82, 0), (-4.82, 18.5), (-14.8, 18.5)]).difference(Polygon(u)).difference(rect(-14.9, -10.1, -1, 2.6)).difference(rect(-14.9, -10.1, 15.9, 19)), L[6])
        for v in ((0, 2.6), (15.9, 18.5)):
            self.floor(o, rect(-14.8, -10.1, *v), L[5], kind=0)

        # the thin tower with the wreath
        S = [(-17.86, 2.46), (-14.69, 2.46), (-14.69, 5.93), (-17.86, 5.93)]
        for i, (h0, dm) in enumerate(((-0.6, 1), (L[5], 0), (8.6, 1), (-0.6, 1))):
            s = self.side(S[i], S[(i + 1) % 4], h0, 36.28, top=36.8)
            s.draw(o, far)
            self.crest(o, S[i], S[(i + 1) % 4], 36.28, h=0.28, k=0.72, domes=[s.L / 2])
            if i != 1:
                self.wreath(o, s.fr, s.L / 2, 34.65, 1.36, 1.40)
        self.floor(o, Polygon(S), 36.3)

        # the garden side
        g = self.side((25.27, 18.5), (-14.80, 18.5), 8.60, BAND, top=BAND + 0.4)
        q = lambda U: 25.27 - U
        g.p = rect(0, q(-14.80), 8.60, L[5] - 0.45).union(rect(0, q(-10.1), 8.6, L[6])).union(rect(0, q(-10.1), 8.6, LOW)).difference(rect(-1, q(20.3), L[6], 99)).union(rect(q(20.3), q(-4.77), 8.6, BAND))
        for k in (1, 2, 3, 4, 5):
            self.window(g, o, q(22.43), k, hood_=k > 2)
        for k in (2, 3):
            self.window(g, o, q(17.98), k)
        self.window(g, o, q(17.98), 1)
        for k in (4, 5, 6):
            door(g, o, far, q(17.98), 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, g.fr, q(19.85), q(15.85), L[k], 1.55, False, 2)
        for a, b in ((12.22, 8.01), (2.47, -1.74)):
            m = q((a + b) / 2)
            for c in (a, b):
                for k in (2, 3):
                    self.window(g, o, q(c), k)
                for k in (4, 5, 6):
                    door(g, o, far, q(c), 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            for sg in (-1, 1):
                balcony(o, far, g.fr, m + (sg - 1) * 2.06 + 0.04, m + (sg + 1) * 2.06 - 0.04, L[4], 1.5, False, 2)
            balcony(o, far, g.fr, m - 4.08, m + 4.08, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, g.fr, m - 4.05, m + 4.05, L[6], self.n())
            slab(o, g.fr, 'Wall', m - 0.19, m + 0.19, L[2] - 0.2, L[4] - 0.62, 0, 0.05, g.col(), g.mk(), leave='wbt')
        for k in (2, 3, 4, 5):
            self.window(g, o, q(-6.48), k, hood_=k > 2)
        self.window(g, o, q(-11.88), 2)
        for k in (3, 4):
            self.loggia(g, o, q(-11.88), k, 2.75)
        for a, b in ((14.4, 10.45), (9.17, 5.2), (3.92, 0.55), (-1.19, -4.47), (-6.31, -9.23)):
            self.bar_front(g, o, q(a), q(b))
        door(g, o, far, q(-11.9), 1.9, L[1] + 0.02, L[1] + 2.62, self.n())
        g.draw(o, far)
        self.crest(o, (20.3, 18.5), (-4.77, 18.5), domes=[12.5])
        self.crest(o, (-4.77, 18.5), (-10.10, 18.5), LOW, ends=(True, True), domes=[2.6], h=0.50, k=0.80)
        self.corner(o, SITE.frame((-10.10, 18.5), (-14.80, 18.5)), 4.70, 2.6, self.n(), False)
        s = self.side((-10.10, 15.9), (-14.80, 15.9), L[5], LOW)
        door(s, o, far, 2.2, 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.yard(o, (-10.10, 18.5), (-10.10, 15.9), L[5] - 0.45, LOW)
        self.crest(o, (-10.10, 15.9), (-14.80, 15.9), LOW, ends=(False, True), domes=[2.3], h=0.50, k=0.80)
        self.crest(o, (-10.10, 18.5), (-10.10, 15.9), LOW, ends=(True, False), domes=[], h=0.50, k=0.80)
        # the high part's west end over the low block
        self.yard(o, (-4.77, 18.5), (-4.77, 13.6), L[6], BAND)
        self.crest(o, (-4.77, 18.5), (-4.77, 13.6), domes=[2.6])
        self.yard(o, (-4.77, 5.0), (-4.77, 0.94), L[6], BAND)
        self.floor(o, Polygon([(-4.77, 0), (44.2, 0), (45.82, 1.6), (45.82, 8.0), (35, 8), (35, 17), (20.3, 10.6), (20.3, 18.5), (-4.77, 18.5)]).difference(Polygon(t)), ROOF)

    def bar_front(self, g, o, a, b):
        """The wide openings of the first floor's lounge: glass behind lattice shutters."""
        y0, y1 = L[1] + 0.02, L[1] + 2.75
        g.cut.append(rect(a, b, y0, y1))
        no = self.n()
        pane(o, g.fr, (a + b) / 2, b - a, y0, y1, -0.24, no, 4, 1, self.broken())
        for q in (a + (b - a) * 0.14, b - (b - a) * 0.14):
            w = (b - a) * 0.14
            quad(o, g.fr, 'Lattice', q - w, q + w, y0, y1, -0.08, DARKLATT)
            for e in (q - w, q + w):
                slab(o, g.fr, 'Trim', e - 0.04, e + 0.04, y0, y1, -0.12, -0.04, DARKLATT, leave='bt')
        quad(o, g.fr, 'Lattice', a, b, y1 - 0.55, y1, -0.10, DARKLATT)
        pic(self.far, g.fr, a, b, y0, y1, 0.02, GLASS, 0.02, 8, DARKLATT)

    def corner(self, o, fr, W, D, no, west):
        """The fifth floor's corner terrace: a white slab, lattice rails, a pergola on posts. The frame's
        left end is the corner at the front, its right end at the garden's side."""
        f, far = L[5], self.far
        a, b = (-0.45, W) if west else (0.0, W + 0.45)
        d1 = 0.62
        slab(o, fr, 'Trim', a, b, f - 0.52, f + 0.02, -D, d1, WHITE, leave='', solid=True)
        slab(far, fr, 'Trim', a, b, f - 0.52, f + 1.1, -0.1, d1, WHITE)
        for s in (a, b - 0.56):
            slab(o, fr, 'Trim', s, s + 0.56, f, f + 1.25, d1 - 0.56, d1, WHITE, leave='b', solid=True)
        rail(o, fr, a + 0.56, b - 0.56, f + 0.04, f + 1.20, d1 - 0.12, solid=True)
        e, sg = (a, -1) if west else (b, 1)
        f2 = turned(fr, e, sg)
        p, q = sorted((-sg * (d1 - 0.56), sg * D))
        rail(o, f2, p, q, f + 0.04, f + 1.20, -0.12, solid=True)
        for s in (a + 0.28, b - 0.28):
            for q in (d1 - 0.28, -D + 0.3):
                slab(o, fr, 'Trim', s - 0.12, s + 0.12, f + 1.25 if q > 0 else f, f + 3.36, q - 0.12, q + 0.12, WHITE, leave='bt')
                slab(o, fr, 'Trim', s - 0.19, s + 0.19, f + 3.28, f + 3.42, q - 0.19, q + 0.19, WHITE)
        for q in (d1 - 0.28, -D + 0.3):
            slab(o, fr, 'Trim', a, b, f + 3.40, f + 3.74, q - 0.11, q + 0.11, WHITE)
        for s in (a + 0.28, b - 0.28):
            slab(o, fr, 'Trim', s - 0.11, s + 0.11, f + 3.40, f + 3.74, -D + 0.3, d1 - 0.28, WHITE, leave='wf')
        k = int(round((b - a) / 0.40))
        for i in range(k + 1):
            s = a + 0.05 + i * (b - a - 0.1) / k
            slab(o, fr, 'Trim', s - 0.05, s + 0.05, f + 3.74, f + 3.95, -D - 0.1, d1 + 0.35, SLAT)
        slab(far, fr, 'Trim', a, b, f + 3.4, f + 3.95, -D, d1 + 0.3, SLAT)
        for s in (a + 0.28, b - 0.28):
            slab(far, fr, 'Trim', s - 0.14, s + 0.14, f + 1.1, f + 3.4, d1 - 0.42, d1 - 0.14, WHITE, leave='bt')

    def wreath(self, o, fr, s, y, w=1.55, h=1.60):
        sign(o, self.far, fr, emblem(w, h, SERIF), s, y, 0.14)

    def ground_front(self, f, o):
        """Under the tiled skirt: arched windows, the way in behind the portico."""
        far = self.far
        for c in (18.10, 22.38, 37.27, 41.65):
            self.arched(f, o, c, 3.33, 0.25, 4.94, 6.14)
        for a, b in ((15.35, 16.42), (19.77, 20.70), (24.05, 26.6), (34.2, 35.6), (38.94, 39.98), (43.32, 44.2)):
            f.band(4.47, 4.68, 0.04, a, b)
            f.band(-0.4, 1.60, 0.05, a, b)
        # the entrance: a glass front on a box that reaches out under the portico, a door of it open
        a, b, h, V = 26.87, 33.07, 4.98, -4.40
        f.cut.append(rect(26.60, 33.34, -0.05, 5.4))
        fr = f.fr
        no = self.n()
        w = self.side((26.14, V), (33.80, V), -0.5, 7.0)
        x0 = 26.14
        w.cut.append(rect(a - x0, b - x0, -0.01, h))
        for p, q in (((33.80, V), (33.80, 0)), ((26.14, 0), (26.14, V))):
            sd = self.side(p, q, -0.5, 7.0)
            sd.band(4.47, 4.68, 0.04)
            sd.band(-0.5, 1.60, 0.05)
            sd.draw(o, far)
        self.floor(o, rect(26.14, 33.80, V, 0), 7.0)
        self.floor(o, rect(26.3, 33.64, V, 0.4), 0.0, kind=0, far=False)
        self.nook(o, [(26.44, V + 0.32), (33.50, V + 0.32), (33.50, 0.3), (26.44, 0.3)], 0, y=0.0, h=5.6, skip=(0, 2))
        w.draw(o, far)
        fr = w.fr
        a, b = a - x0, b - x0
        for x, wd, y0, y1, nx in ((a + 0.72, 1.44, 0, h, 1), (b - 0.72, 1.44, 0, h, 1), ((a + b) / 2, b - a - 2.88, 3.55, h, 3)):
            pane(o, fr, x, wd, y0, y1, -0.20, no, nx, 2, 0.35, (0.2, 0.18, 0.15))
        pic(far, fr, a, b, 0, h, 0.02, GLASS, 0.02, 6)
        c = np.linspace(a + 1.44, b - 1.44, 5)
        for x in c:
            slab(o, fr, 'Trim', x - 0.05, x + 0.05, 0, 3.55, -0.26, -0.14, LEAFWOOD, leave='bt')
        for y in (3.55, h):
            slab(o, fr, 'Trim', a, b, y - 0.06, y + 0.06, -0.26, -0.14, LEAFWOOD, leave='lr')
        for i in (0, 3):                                       # shut leaves on both sides, the middle pair stands open
            self.leaf(o, fr, c[i], c[i + 1], -0.20, 0.0)
        self.leaf(o, fr, c[1], c[2], -0.20, 1.35)
        self.leaf(o, fr, c[3], c[2], -0.20, -1.15)
        fr = f.fr
        # the skirt of red tiles
        g = lambda s, y, d: fr.o + fr.s * s + UP * y + fr.n * d
        for q in (o, far):
            tiles(q, [g(15.35, 7.36, 1.8), g(45.82, 7.36, 1.8), g(45.82, 8.41, 0), g(15.35, 8.41, 0)], fr.s, _unit3(UP * 1.05 - fr.n * 1.8))
            slab(q, fr, 'Trim', 15.35, 45.82, 7.10, 7.36, 0, 1.84, (0.47, 0.375, 0.275, 0.7), leave='wt')
        for s in np.arange(16.0, 45.5, 3.70):
            bracket(o, fr, s, 7.10, 1.35, 0.55, 0.14)
        face(o, Polygon([(0, 7.12), (1.8, 7.12), (1.8, 7.36), (0, 8.41)]), Frame(fr.o + fr.s * 15.35, fr.n, UP, -fr.s), 0, 1, 'Wall', f.col(), f.mk())

    def leaf(self, o, fr, a, b, d, turn):
        """A glass door leaf in its bronze frame, hung at a, reaching to b, turned open."""
        w = abs(b - a) - 0.12
        sg = 1 if b > a else -1
        c, s = np.cos(turn), np.sin(turn)
        ax = fr.s * sg * c - fr.n * abs(s)
        nn = np.cross(ax, UP) * sg
        f2 = Frame(fr.o + fr.s * (a + sg * 0.06) + fr.n * d, ax, UP, _unit3(nn))
        for q in ((0, 0.09, 0, 3.4), (w - 0.09, w, 0, 3.4), (0.09, w - 0.09, 0, 0.12), (0.09, w - 0.09, 3.30, 3.40)):
            slab(o, f2, 'Trim', *q, -0.03, 0.03, LEAFWOOD, leave='')
        for y in (0.98, 1.92):
            slab(o, f2, 'Trim', 0.09, w - 0.09, y, y + 0.07, -0.05, 0.05, WHITE, leave='lr')
        if abs(turn) < 0.01:
            pane(o, f2, w / 2, w - 0.18, 0.12, 3.3, 0, self.n(), 1, 1, 0.5, (0.2, 0.18, 0.15))
        quad(o, f2, None, 0, w, 0, 3.4, 0, BRONZE, solid=True)

    # -- the great tower ------------------------------------------------------------------------------
    def tower(self):
        o, far = self.use('a')
        T = [(45.82, -1.76), (59.08, -1.76), (59.08, 8.09), (45.82, 8.09)]
        f = self.side(T[0], T[1], -1.2, 41.55, top=39.3)
        for c in (48.96 - 45.82, 52.99 - 45.82):
            joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), 0.0))
            for k in (3, 4, 5):
                self.window(f, o, c, k)
            self.low_window(f, o, c, 1.50, 7.57, 1.90, ((1.50, 2.97, 'g'), (3.32, 4.09, 'l'), (4.48, 6.08, 'l'), (6.14, 7.57, 'g')), 0.31)
        self.triple(f, o)
        for c in (48.96 - 45.82, 52.99 - 45.82):
            slab(o, f.fr, 'Trim', c - 0.95, c + 0.95, L[5] - 0.50, L[5] - 0.44, 0.03, 0.10, SLAT, leave='lrw')
        prism(o, f.fr, 'Trim', 47.3 - 45.82, 55.0 - 45.82, [(0, 7.94), (0.07, 7.94), (0.07, 8.05), (0.15, 8.10), (0.15, 8.22), (0, 8.27)][::-1], WHITE)
        f.band(-0.4, 1.55, 0.05)
        f.band(4.47, 4.68, 0.04)
        f.draw(o, far)
        self.nook(o, [(46.2, -1.44), (56.5, -1.44), (56.5, 2.9), (46.2, 2.9)], 6, [(2, 3.6, 2.2), (2, 7.4, 2.2)], h=4.45, skip=(0,))
        c = 52.35 - 45.82
        self.wreath(o, f.fr, c, 37.07)
        sign(o, far, f.fr, lettered('SHERATON', NAME, 0.0, 1.36, SANS), c, 33.48, 0.24)
        r = self.side(T[1], T[2], -1.2, 41.55, top=39.3)
        r.band(-0.4, 1.55, 0.05)
        r.band(4.47, 4.68, 0.04)
        r.draw(o, far)
        self.wreath(o, r.fr, 5.16, 37.07, 1.33)
        self.spot(o, f.fr, 9.41, 11.52)
        self.spot(o, r.fr, 1.64, 5.20, 8.55)
        sign(o, far, r.fr, shiratun(0.96), 0.42, 33.62, 0.16)
        self.yard(o, T[3], (45.82, 1.6), ROOF - 0.5, 41.55, top=39.3)
        self.yard(o, (45.82, 1.6), T[0], -1.2, 41.55, top=39.3)
        self.yard(o, T[2], T[3], ROOF - 0.5, 41.55, top=39.3)
        cornice(o, far, SITE, T, 39.05, 2.08, [(a, h * 1.18) for a, h in CORN], (0.72, 0.61, 0.44, 0.85))
        for i in range(4):
            w = np.hypot(*(np.array(T[(i + 1) % 4]) - T[i]))
            fr = SITE.frame(T[i], T[(i + 1) % 4])
            slab(o, fr, 'Trim', 0, w, 38.70, 38.78, 0, 0.06, (0.70, 0.58, 0.40, 0.85), leave='lrw')
            self.crest(o, T[i], T[(i + 1) % 4], 41.55, h=0.28)
        self.floor(o, Polygon(T), 41.3)
        d = 2.2
        self.floor(o, box(45.82 - d, -1.76 - d, 59.08 + d, 8.09 + d).difference(box(45.82, -1.76, 59.08, 8.09)), 40.12)
        # the glass beside it, the lift tower with its spouts, the roof block over the lifts
        self.yard(o, (59.08, 8.09), (58.80, 8.09), 0, BAND)
        self.strip(o, (58.80, 8.09), (58.80, 9.78), 8.6, BAND + 0.2, 1, 6)
        s = self.side((58.80, 8.09), (58.80, 9.78), 0, 8.62)
        s.draw(o, far)
        q = [(59.08, 9.78), (59.08, 15.36), (54.5, 15.36), (54.5, 9.78)]
        self.yard(o, (58.80, 9.78), q[0], 0, 38.25)
        for a, b, h in ((q[0], q[1], 0), (q[1], q[2], 0), (q[3], q[0], BAND)):
            self.yard(o, a, b, h, 38.25)
        for a, b in ((q[0], q[1]), (q[1], q[2]), (q[3], q[0])):
            self.crest(o, a, b, 38.25, h=0.34)
        fr = SITE.frame(q[0], q[1])
        for s in np.linspace(0.35, 5.3, 6):
            slab(o, fr, 'Trim', s - 0.09, s + 0.09, 37.42, 37.60, 0, 0.42, WHITE, leave='w')
        x = [(38.0, 9.8), (54.5, 9.8), (54.5, 17.0), (38.0, 17.0)]
        for i in (0, 2, 3):
            self.yard(o, x[i], x[(i + 1) % 4], ROOF, 37.0)
        self.yard(o, (54.5, 15.36), (54.5, 17.0), ROOF, 37.0)
        self.floor(o, Polygon(x), 37.0)
        self.floor(o, Polygon(q), 37.4)
        # the stair block with the slits
        K = [(54.5, 15.36), (54.5, 19.5), (56.9, 19.5), (56.9, 25.0), (55.77, 25.0)]
        self.yard(o, K[0], K[1], 0, BAND)
        self.yard(o, K[1], K[2], 0, BAND)
        s = self.side(K[2], K[3], 0, BAND)
        for k in range(1, 7):
            a = 20.95 - 19.5
            s.cut.append(rect(a, a + 0.68, L[k] + 0.97, L[k] + 2.47))
            pane(o, s.fr, a + 0.34, 0.68, L[k] + 0.97, L[k] + 2.47, -0.22, self.n(), 1, 1, self.broken(), (0.1, 0.1, 0.1))
            pic(far, s.fr, a, a + 0.68, L[k] + 0.97, L[k] + 2.47, 0.02, GLASS, 0.6, 1)
        s.draw(o, far)
        self.yard(o, K[3], K[4], 0, BAND)
        self.crest(o, K[1], K[2], ends=(False, True), domes=[])
        self.crest(o, K[2], K[3], domes=[2.6])
        self.crest(o, K[3], (52.0, 25.0), ends=(True, False), domes=[])

    def triple(self, f, o):
        """The three white keyholes of the tower's top room."""
        y0, neck, mid = 28.77, 31.22, 31.64
        frame_ = rect(1.75, 8.70, 30.95, 33.17).union(rect(1.92, 8.50, 28.56, 31.0))
        holes, rings = [], []
        t = np.radians(np.linspace(-35, 215, 15))
        for c in (3.15, 5.22, 7.29):
            arc = np.stack([c + 0.735 * np.cos(t), mid + 0.735 * np.sin(t) + 0.185 * np.maximum(np.sin(t), 0) ** 7], 1)
            h = Polygon([(c - 0.89, 30.95), (c - 0.89, y0), (c + 0.89, y0), (c + 0.89, 30.95), (c + 0.61, neck)] + [tuple(q) for q in arc] + [(c - 0.61, neck)])
            holes.append(h.buffer(0))
            rings.append(h.buffer(0).buffer(0.255, quad_segs=3).intersection(rect(c - 1.0, c + 1.0, 31.3, 33.2)))
        hs = shapely.union_all(holes)
        lat = rect(2.09, 8.37, 31.3, 32.90).difference(shapely.union_all(rings + holes))
        white = frame_.difference(lat).difference(hs)
        f.cut.append(hs.union(lat))
        plate(o, white, f.fr, -0.05, 0.05, 'Trim', WHITE)
        rim(o, hs, f.fr, -0.30, 0.05, 'Trim', lambda m, n: (WHITE, (0, 0, 0, 0)))
        face(o, lat, f.fr, -0.03, 1, 'Lattice', LATT, (0, 0, 0, 0))
        for c in (3.15, 5.22, 7.29):
            rail(o, f.fr, c - 0.89, c + 0.89, y0, 29.86, -0.12, posts=0, solid=True)
        slab(o, f.fr, 'Trim', 2.2, 8.1, 28.30, 28.36, 0.05, 0.13, SLAT, leave='lrw')
        face(self.far, frame_, f.fr, 0.04, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(self.far, hs.simplify(0.05), f.fr, 0.06, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))

    # -- wing B ---------------------------------------------------------------------------------------
    def wing_b(self):
        o, far = self.use('b')
        E = 46.6
        f = self.side(B(0, 0), B(E, 0), 0, BAND, top=BAND + 0.4)
        f.p = rect(3.0, 36.75, 0, BAND).union(rect(36.7, E, 0, L[5] - 0.45)).union(rect(36.7, 42.0, 0, LOW))
        pairs = [(9.98, 14.19), (19.73, 23.94)]
        for c in (5.75, 29.47):
            joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()))
            for k in (3, 4, 5, 6):
                self.window(f, o, c, k, hood_=True)
        for a, b in pairs:
            m = (a + b) / 2
            for c in (a, b):
                joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()))
                for k in (3, 4):
                    self.window(f, o, c, k, hood_=k == 3)
                for k in (5, 6):
                    door(f, o, far, c, 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, f.fr, m - 3.70, m + 3.70, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, f.fr, m - 3.65, m + 3.65, L[6], self.n())
            slab(o, f.fr, 'Wall', m - 0.19, m + 0.19, L[1], L[5] - 0.62, 0, 0.05, f.col(), f.mk(), leave='wbt')
        for k in (2, 3, 4, 5):
            self.window(f, o, 38.75, k, hood_=k > 2)
        self.window(f, o, 44.1, 2)
        for k in (3, 4):
            self.loggia(f, o, 44.1, k, 2.9)
        for c in (38.75, 44.1):
            door(f, o, far, c, 1.9, L[1] + 0.02, L[1] + 2.62, self.n())
        f.draw(o, far)
        self.spot(o, f.fr, 33.4, 35.4)
        self.crest(o, B(3.0, 0), B(26.0, 0), ends=(False, True), domes=[11.24])
        # its stair tower, the front flush with the wall
        T = [B(26.0, 0), B(36.75, 0), B(36.75, 7.0), B(26.0, 7.0)]
        for i, h in ((0, BAND), (1, LOW - 1.0), (2, ROOF), (3, ROOF)):
            self.yard(o, T[i], T[(i + 1) % 4], h, 38.65, top=36.9)
            self.crest(o, T[i], T[(i + 1) % 4], 38.65, h=0.34)
        cornice(o, far, SITE, T, 36.65, 1.95, [(a, h * 1.55) for a, h in CORN], (0.72, 0.61, 0.44, 0.85))
        self.floor(o, Polygon(T), 38.5)
        self.floor(o, Polygon([B(24.05, -1.95), B(38.7, -1.95), B(38.7, 8.95), B(24.05, 8.95)]).difference(Polygon(T)), 38.02)
        # the low end
        self.crest(o, B(36.75, 0), B(42.0, 0), LOW, domes=[2.6], h=0.50, k=0.80, ends=(False, True))
        self.corner(o, SITE.frame(B(42.0, 0), B(E, 0)), 4.6, 2.6, self.n(), False)
        self.yard(o, B(42.0, 0), B(42.0, 2.6), L[5] - 0.45, LOW)
        s = self.side(B(42.0, 2.6), B(E, 2.6), L[5], LOW)
        door(s, o, far, 2.2, 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.crest(o, B(42.0, 0), B(42.0, 2.6), LOW, ends=(True, False), domes=[], h=0.50, k=0.80)
        self.crest(o, B(42.0, 2.6), B(E, 2.6), LOW, ends=(False, True), domes=[2.3], h=0.50, k=0.80)
        e = self.side(B(E, 0), B(E, 18.55), 8.6, LOW)
        e.p = rect(0, 18.55, 8.6, L[5] - 0.45).union(rect(2.6, 15.95, 8.6, LOW))
        for k in (2, 3, 4):
            window(e, o, far, 9.25, L[k], self.n(), 1.95, self.broken())
        for k in (3, 4):
            self.loggia(e, o, 1.55, k, 2.3)
            self.loggia(e, o, 17.0, k, 2.3)
        for c in (5.0, 13.6):
            door(e, o, far, c, 1.9, L[1] + 0.02, L[1] + 2.62, self.n())
        e.draw(o, far)
        for k in (3, 4):
            self.nook(o, [B(46.28, 0.32), B(46.28, 2.6), B(42.3, 2.6), B(42.3, 0.32)], k, [(1, 2.0, 1.9)], skip=(0, 3))
            self.nook(o, [B(46.28, 15.9), B(46.28, 18.23), B(42.2, 18.23), B(42.2, 15.9)], k, [(3, 2.0, 1.9)], skip=(0, 1))
        self.crest(o, B(E, 2.6), B(E, 15.95), LOW, domes=[6.7], h=0.50, k=0.80)
        # the garden side
        g = self.side(B(E, 18.55), B(7.13, 18.55), 8.60, BAND, top=BAND + 0.4)
        q = lambda s: E - s
        g.p = rect(0, q(7.13), 8.6, L[5] - 0.45).union(rect(q(42.0), q(7.13), 8.6, L[6])).union(rect(q(42.0), q(36.85), 8.6, LOW)).union(rect(q(36.85), q(12.85), 8.6, BAND))
        self.window(g, o, q(43.85), 2)
        for k in (3, 4):
            self.loggia(g, o, q(43.95), k, 2.9)
        door(g, o, far, q(43.9), 1.9, L[1] + 0.02, L[1] + 2.62, self.n())
        for k in (2, 3, 4, 5):
            self.window(g, o, q(38.54), k, hood_=k > 2)
        for a, b in ((33.85, 29.64), (24.10, 19.89)):
            m = q((a + b) / 2)
            for c in (a, b):
                for k in (2, 3):
                    self.window(g, o, q(c), k)
                for k in (4, 5, 6):
                    door(g, o, far, q(c), 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            for sg in (-1, 1):
                balcony(o, far, g.fr, m + (sg - 1) * 2.06 + 0.04, m + (sg + 1) * 2.06 - 0.04, L[4], 1.5, False, 2)
            balcony(o, far, g.fr, m - 4.08, m + 4.08, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, g.fr, m - 4.05, m + 4.05, L[6], self.n())
            slab(o, g.fr, 'Wall', m - 0.19, m + 0.19, L[2] - 0.2, L[4] - 0.62, 0, 0.05, g.col(), g.mk(), leave='wbt')
        for k in (1, 2, 3):
            self.window(g, o, q(14.30), k)
        for k in (4, 5, 6):
            door(g, o, far, q(14.75), 1.88, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, g.fr, q(16.65), q(12.80), L[k], 1.55, False, 2)
        for k in (1, 2, 3, 4, 5):
            self.window(g, o, q(9.60), k, hood_=k > 2)
        for a, b in ((40.6, 37.2), (35.6, 32.0), (30.6, 27.2), (25.8, 22.4), (21.2, 17.8)):
            self.bar_front(g, o, q(a), q(b))
        g.draw(o, far)
        self.crest(o, B(36.85, 18.55), B(12.85, 18.55), domes=[12.0])
        self.crest(o, B(42.0, 18.55), B(36.85, 18.55), LOW, domes=[2.6], h=0.50, k=0.80)
        self.corner(o, SITE.frame(B(E, 18.55), B(42.0, 18.55)), 4.6, 2.6, self.n(), True)
        self.yard(o, B(42.0, 15.95), B(42.0, 18.55), L[5] - 0.45, LOW)
        s = self.side(B(E, 15.95), B(42.0, 15.95), L[5], LOW)
        door(s, o, far, 2.4, 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.crest(o, B(E, 15.95), B(42.0, 15.95), LOW, ends=(True, False), domes=[2.3], h=0.50, k=0.80)
        self.crest(o, B(42.0, 15.95), B(42.0, 18.55), LOW, ends=(False, True), domes=[], h=0.50, k=0.80)
        # the high part's end, the roofs, the pergola on the low roof
        self.yard(o, B(36.85, 7.0), B(36.85, 18.55), L[6], BAND)
        self.crest(o, B(36.85, 7.0), B(36.85, 18.55), domes=[5.8])
        for v in ((0, 2.6), (15.95, 18.55)):
            self.floor(o, Polygon([B(42.0, v[0]), B(E, v[0]), B(E, v[1]), B(42.0, v[1])]), L[5], kind=0)
        low = Polygon([B(36.8, 0), B(42, 0), B(42, 2.6), B(E, 2.6), B(E, 15.95), B(42, 15.95), B(42, 18.55), B(36.8, 18.55)])
        self.floor(o, low, L[6])
        self.floor(o, Polygon([B(2, 0), B(36.8, 0), B(36.8, 18.55), B(12.85, 18.55), B(12.85, 8.25), B(0, 8.25)]).difference(Polygon(T)), ROOF)
        fr = SITE.frame(B(43.6, 10.7), B(43.6, 17.2))
        y = L[6] + 2.05
        for x in (0.2, 6.3):
            for d in (0.0, -4.4):
                slab(o, fr, 'Trim', x - 0.13, x + 0.13, L[6], y, d - 0.13, d + 0.13, WHITE, leave='bt', solid=True)
        for d in (0.0, -4.4):
            slab(o, fr, 'Trim', 0, 6.5, y - 0.05, y + 0.25, d - 0.1, d + 0.1, WHITE)
        for i in range(17):
            slab(o, fr, 'Trim', i * 0.4, i * 0.4 + 0.1, y + 0.25, y + 0.43, -4.7, 0.35, SLAT)
        slab(far, fr, 'Trim', 0, 6.5, y - 0.05, y + 0.43, -4.6, 0.3, SLAT)

    # -- the garden's inner corner: two slanting walls, the bay with the great arch -------------------
    R, NB, DB = np.array([27.83, 20.65]), np.array([-0.6626, 0.7490]), np.array([0.7490, 0.6626])

    def bay(self):
        o, far = self.use('b')
        R, NB, DB = self.R, self.NB, self.DB
        W = 7.17
        LB, CB, FB, FA, CA = R + DB * W, np.array(B(7.13, 18.55)), np.array([34.97, 23.40]), np.array([28.47, 19.93]), np.array([25.27, 18.5])
        for a, b, c in ((CB, FB, 2.2), (FA, CA, 1.44)):
            f = self.side(a, b, 8.60, L[6])
            for k in (3, 4, 5):
                self.window(f, o, c, k)
            joined(f, o, far, c, L[1], L[2], self.n(), (0.0, self.broken()))
            f.draw(o, far)
        self.yard(o, FB, LB, 8.60, BAND)
        self.yard(o, R, FA, 8.60, BAND)
        f = self.side(LB, R, 8.60, BAND, top=BAND + 0.4)
        q = lambda x: W - x                                    # x: metres from the bay's right end
        # the arch over the niche
        c, y = q(3.45), 29.46
        a = affinity.scale(key(KEY_IN), 0.80, 0.80, origin=(0, 0))
        up = lambda p: affinity.translate(p, c, y - 2.36 * 0.80)
        a = up(a).intersection(rect(0, W, y, 99))
        ring = a.buffer(0.42, join_style='mitre').difference(a).intersection(rect(0, W, y, 99))
        niche = rect(q(6.47), q(0.45), 8.0, y)
        f.cut.append(niche.union(a))
        f.draw(o, far)
        plate(o, ring, f.fr, -0.3, 0.08, 'Trim', WHITE, skip=lambda m, n: n[1] < -0.9)
        face(far, ring, f.fr, 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        for e, sg in ((q(6.47), 1), (q(0.45), -1)):            # the white imposts and their consoles
            w = 0.95
            s0, s1 = sorted((e, e + sg * w))
            slab(o, f.fr, 'Trim', s0, s1, 28.72, y, -0.32, 0.08, WHITE)
            p = Polygon([(0, 0), (w, 0), (w * 0.55, -0.45), (0.12, -0.80), (0, -0.80)])
            fl = Frame(f.fr.o + f.fr.s * e, f.fr.s * sg, UP, f.fr.n)
            plate(o, affinity.translate(p, 0, 28.72), fl, -0.32, 0.05, 'Trim', WHITE, back=True)
        # the niche's back wall and cheeks
        D = 1.6
        A, Z = LB - DB * q(6.47), LB - DB * q(0.45)
        ab, zb = A - NB * D, Z - NB * D
        self.yard(o, A, ab, 8.60, BAND - 1)
        self.yard(o, zb, Z, 8.60, BAND - 1)
        s = self.side(ab, zb, 8.60, BAND - 1)
        x = lambda v: 6.47 - v
        for v in (5.11, 2.00):
            for k in (2, 3, 4, 5):
                self.window(s, o, x(v), k, 2.40)
            door(s, o, far, x(v), 1.7, L[1] + 0.02, L[1] + 2.62, self.n())
        s.cut.append(rect(0.25, 5.77, 28.92, 31.70))
        pane(o, s.fr, 3.01, 5.52, 28.92, 31.70, -0.1, self.n(), 4, 2, 0.45, (0.45, 0.42, 0.36))
        pic(far, s.fr, 0.25, 5.77, 28.92, 31.7, 0.02, GLASS, 0.02, 4)
        s.draw(o, far)
        self.crest(o, LB, R, domes=[W / 2])
        self.crest(o, FB, LB, ends=(False, True), domes=[])
        self.crest(o, R, FA, ends=(True, False), domes=[])
        # the top floor set back behind terraces: one long slanting wall on both sides of the bay
        P = R - NB * 2.56
        at = lambda v: P + DB * v
        for a, b, w, ends in ((at(22.5), at(W), 22.5 - 11.0, (False, True)), (at(0), at(-12.3), 3.38, (True, False))):
            s = self.side(a, b, L[6], BAND)
            self.arched(s, o, w, 4.0, L[6] + 0.05, L[6] + 3.54, L[6] + 4.16, glass=False)
            t = (b - a) / np.linalg.norm(b - a)
            back = np.array([-t[1], t[0]])                      # into the house
            p0, p1 = a + t * (w - 2.3) + back * 0.32, a + t * (w + 2.3) + back * 0.32
            self.nook(o, [tuple(p0), tuple(p1), tuple(p1 + back * 3.0), tuple(p0 + back * 3.0)], 6, [(2, 2.3, 2.2)], h=4.30, skip=(0,))
            s.draw(o, far)
            self.crest(o, a, b, domes=[w + 1.2])
        s = self.side((20.3, 10.6), (20.3, 18.5), L[6], BAND)
        s.draw(o, far)
        self.crest(o, (20.3, 10.6), (20.3, 18.5), domes=[])
        s = self.side(B(12.85, 18.55), B(12.85, 8.25), L[6], BAND)
        s.draw(o, far)
        self.crest(o, B(12.85, 18.55), B(12.85, 8.25), domes=[])
        ta = Polygon([(20.3, 18.5), tuple(CA), tuple(FA), tuple(at(0)), tuple(at(-12.3))])
        tb = Polygon([B(12.85, 18.55), tuple(CB), tuple(FB), tuple(at(W)), tuple(at(22.5))])
        for t in (ta, tb):
            self.floor(o, t.buffer(0), L[6], kind=0)
        for a, b, p in (((20.3, 18.5), CA, (0, 1)), (CA, FA, (1,)), (CB, B(12.85, 18.55), (0, 1)), (FB, CB, (0,))):
            fr = SITE.frame(b, a)
            w = float(np.linalg.norm(np.asarray(a, float) - b))
            slab(o, fr, 'Trim', 0, w, L[6] - 0.36, L[6] + 0.06, -0.3, 0.12, WHITE)
            rail(o, fr, 0.15, w - 0.15, L[6] + 0.06, L[6] + 1.15, 0.0, solid=True)
            pic(far, fr, 0, w, L[6] - 0.10, L[6] + 1.1, 0.1, GRID)
            slab(far, fr, 'Trim', 0, w, L[6] - 0.36, L[6] - 0.10, -0.02, 0.1, WHITE, leave='w')
        for p in (CA, CB, FA - NB * 0.05, FB):
            fr = SITE.frame(p - DB * 0.1, p + DB * 0.1)
            slab(o, fr, 'Trim', -0.18, 0.38, L[6] - 0.36, L[6] + 1.22, -0.32, 0.24, WHITE, solid=True)
        roof = Polygon([tuple(at(-12.3)), tuple(at(22.5)), B(12.85, 8.25), (54.5, 19.5), (54.5, 17.0), (35, 17.0), (35, 8), (20.3, 8)])
        self.floor(o, roof.buffer(0).union(Polygon([tuple(LB), tuple(R), tuple(P), tuple(P + DB * W)])), ROOF)
        self.yard(o, at(0), R - NB * 0.0, ROOF, BAND)
        self.yard(o, LB, at(W), ROOF, BAND)

    # -- the front's low parts: the podium with its terrace, the portico ---------------------------
    def front(self):
        o, far = self.use('f')
        a, b = -15.40, 15.35
        f = self.side((a, -1.4), (b, -1.4), -2.4, 8.76)
        q = lambda U: U - a
        self.cafe(f, o, q)
        for u in (2.46, 8.22, 12.46):
            self.low_window(f, o, q(u), 1.45, 7.45, 2.02, ((1.45, 2.95, 'g'), (3.2, 4.1, 'l'), (4.45, 7.45, 'l')), 0.35)
        prism(o, f.fr, 'Trim', q(0.46), q(15.35), [(0, 7.88), (0.06, 7.88), (0.06, 7.97), (0.14, 8.02), (0.14, 8.12), (0, 8.16)][::-1], WHITE)
        f.band(4.05, 4.27, 0.04, q(-5.72), q(0.95))
        f.band(8.50, 8.76, 0.06)
        f.band(-0.6, 0.9, 0.05, q(-5.6), q(15.35))
        f.draw(o, far)
        s = self.side((b, -1.4), (b, 0), -1.4, 8.76)
        s.band(8.50, 8.76, 0.06)
        s.draw(o, far)
        s = self.side((-14.8, 2.46), (a, -1.4), -2.4, 8.76)
        s.draw(o, far)
        p = Polygon([(a, -1.4), (b, -1.4), (b, 0), (0.35, 0), (0.35, 0.94), (-4.82, 0.94), (-4.82, 0), (-14.8, 0), (-14.8, 2.4)])
        self.floor(o, p, 8.76, kind=0)
        fr = SITE.frame((a, 0), (b, 0))
        posts = [q(u) for u in (-15.09, -9.98, -4.87, 0.26, 5.38, 10.50, 15.04)]
        pergola(o, far, fr, 0, q(b), 8.76, 12.51, 0.0, 1.4, posts)
        for i in range(6):
            rail(o, fr, posts[i] + 0.31, posts[i + 1] - 0.31, 8.80, 9.92, 1.4 - 0.31, solid=True)
            pic(far, fr, posts[i] + 0.31, posts[i + 1] - 0.31, 8.8, 9.92, 1.12, GRID)
        for u in (-11.2, -6.0, 4.1, 9.95, 14.1):                 # lattice screens between the rooms' terraces
            f2 = SITE.frame((u, -1.1), (u, 0.0 if u > 0.4 or u < -4.9 else 0.9))
            quad(o, f2, 'Lattice', 0, 1.1, 8.78, 11.2, 0, LATT)
            slab(o, f2, 'Trim', 0, 0.07, 8.78, 11.25, -0.035, 0.035, LATT)
            slab(o, f2, 'Trim', 0, 1.1, 11.18, 11.25, -0.035, 0.035, LATT, leave='lr')
        self.portico(o)

    def cafe(self, f, o, q):
        """The way into the cafe: a wide arch between two narrow openings, steps up to it."""
        far = self.far
        mid = arch(q(-9.97), 4.66, -0.02, 3.80, 5.20, n=14)
        lft, rgt = rect(q(-13.95), q(-12.80), -0.02, 3.72), rect(q(-7.14), q(-6.10), -0.02, 3.72)
        holes = mid.union(lft).union(rgt)
        white = arch(q(-9.97), 5.50, -0.02, 3.80, 5.55, n=14).union(rect(q(-14.38), q(-5.68), -0.02, 4.27)).difference(holes)
        f.cut.append(holes)
        plate(o, white, f.fr, 0, 0.05, 'Trim', WHITE)
        rim(o, holes, f.fr, -0.45, 0.05, 'Trim', lambda m, n: (WHITE, (0, 0, 0, 0)), False, lambda m, n: n[1] > 0.9 and m[1] < 0.1)
        face(far, white, f.fr, 0.04, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(far, holes, f.fr, 0.05, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))
        # the lobby before its doors
        a, b, v = -14.35, -5.72, 3.0
        self.floor(o, rect(a, b, -1.45, v), 0.0, kind=0, far=False)
        self.ceiling(o, rect(a, b, -1.4, v), 5.6)
        for p, r in (((a, v), (b, v)),):
            s = self.side(p, r, 0, 5.6)
            c = -10.0 - a
            s.cut.append(rect(c - 2.4, c + 2.4, 0, 4.1))
            pane(o, s.fr, c - 1.75, 1.3, 0, 4.1, -0.1, self.n(), 1, 2, 0.4, (0.2, 0.18, 0.15))
            pane(o, s.fr, c + 1.75, 1.3, 0, 4.1, -0.1, self.n(), 1, 2, 0.0, (0.2, 0.18, 0.15))
            pane(o, s.fr, c, 2.2, 3.0, 4.1, -0.1, self.n(), 2, 1, 0.0, (0.2, 0.18, 0.15))
            s.draw(o, None)
        self.side((a, -1.4), (a, v), 0, 5.6).draw(o, None)
        self.side((b, v), (b, -1.4), 0, 5.6).draw(o, None)
        # nine dark steps between low walls
        fr = SITE.frame((-12.5, -1.4), (-7.5, -1.4))
        n, h, t = 9, 1.80 / 9, 0.36
        for i in range(n):
            slab(o, fr, 'Trim', 0, 5.0, -1.9, -i * h - 0.001, i * t, (i + 1) * t, (0.17, 0.155, 0.145, 0.6), leave='wblr')
        ramp = [fr.at([[0, 0]], 0)[0], fr.at([[5.0, 0]], 0)[0], fr.at([[5.0, -1.8]], n * t)[0], fr.at([[0, -1.8]], n * t)[0]]
        o.solid.append(np.array([ramp[0], ramp[1], ramp[2], ramp[0], ramp[2], ramp[3]]))
        for s in (-0.30, 5.0):
            f2 = Frame(fr.o + fr.s * (s + 0.30), fr.n, UP, fr.s)
            p = Polygon([(0, -2.2), (0, 0.12), (0.5, 0.12), (n * t + 0.2, -1.68), (n * t + 0.2, -2.2)])
            plate(o, p, f2, -0.30, 0, 'Trim', (0.70, 0.64, 0.54, 0.9), back=True, solid=True)
            self.glassrail(o, f2, [(0.1, 0.12), (0.5, 0.12), (n * t + 0.1, -1.66)], -0.15)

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
            from shape import bar
            bar(o, A, Z, 0.03, (0.30, 0.29, 0.27, 0.4), 'Trim')
            q = np.array([a + [0, 0.10], b + [0, 0.10], b + [0, h - 0.12], a + [0, h - 0.12]])
            for sg in (1, -1):
                o.add('Pane', fr.at(q, d + sg * 0.004), fr.n * sg, [[0, 1, 2], [0, 2, 3]], q, (1, 1, 1, 1), (0, 0, 0, 0), fr.s)
            r = np.array([a, b, b + [0, h], a + [0, h]])
            o.solid.append(fr.at(r, d)[[0, 1, 2, 0, 2, 3]])

    def portico(self, o):
        far = self.far
        u0, u1, v0, v1 = 25.02, 34.95, -15.95, -3.50
        P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        y0, y1 = -1.1, 8.50
        T = 1.05
        f = self.side(P[0], P[1], y0, y1, thick=T)
        c = 29.95 - u0
        inn = key(KEY_IN, c, -0.31)
        hole = rect(25.79 - u0, 34.09 - u0, 1.01, 7.39).union(key(KEY_OUT, c, -0.31)).intersection(rect(0, 99, -0.6, 7.39))
        f.cut.append(hole.union(rect(c - 2.83, c + 2.83, -1.2, 0)))
        f.through = f.cut[0]
        f.draw(o, far)
        self.shoe(o, f, c, hole, inn, T)
        sign(o, far, f.fr, lettered('SHERATON', [(a * 0.361, b * 0.361) for a, b in NAME], 0.0, 0.52, SANS), 29.97 - u0 - 0.07, 7.71, 0.12)
        for i, (a, b) in enumerate(((P[1], P[2]), (P[3], P[0]), (P[2], P[3]))):
            s = self.side(a, b, y0, y1, thick=0.75)
            if i < 2:
                w = v1 - v0
                p, q = (1.05, w - 1.06) if i == 0 else (1.06, w - 1.05)
                m = (p + q) / 2
                hole = rect(p, q, 1.05, 7.55).union(rect(p + 0.535, q - 0.535, -2, 2))
                oa, ia = arch(m, q - p - 1.07, -2, 5.45, 6.92, n=14), arch(m, q - p - 2.10, -2, 5.35, 6.42, n=14)
                s.cut.append(hole)
                s.through = hole
                s.draw(o, far)
                ring = oa.difference(ia).intersection(hole)
                for sg, d in ((1, -0.12), (-1, -0.62)):
                    face(o, ring, s.fr, d, sg, 'Wall', s.col(), s.mk())
                    for e in (ia.buffer(0.08, join_style='mitre').difference(ia), oa.difference(oa.buffer(-0.08, join_style='mitre')).difference(ia)):
                        face(o, e.intersection(hole), s.fr, d + sg * 0.04, sg, 'Trim', WHITE, (0, 0, 0, 0))
                rim(o, ring, s.fr, -0.62, -0.12, 'Wall', lambda a_, b_: (s.col(), s.mk()))
                face(o, hole.difference(oa), s.fr, -0.37, 1, 'Lattice', LATT, (0, 0, 0, 0))
                face(far, ring, s.fr, -0.12, 1, 'Wall', s.col(), s.mk())
                face(far, ring, s.fr, -0.62, -1, 'Wall', s.col(), s.mk())
                face(far, hole.difference(oa), s.fr, -0.2, 1, 'Lattice', LATT, (0, 0, 0, 0))
            else:
                s.cut.append(rect(1.0, s.L - 1.0, -2, 7.4))
                s.through = s.cut[0]
                s.draw(o, far)
        for i in range(4):
            self.crest(o, P[i], P[(i + 1) % 4], y1, h=0.36, k=0.90)
        self.floor(o, Polygon(P), 8.35)
        self.ceiling(o, Polygon(P).buffer(-0.7), 7.55)
        # inner faces of the walls, down to the arches
        for i in range(4):
            a, b = np.array(P[i]), np.array(P[(i + 1) % 4])
            s = self.side(b, a, y0, 7.6)
            fr = s.fr
            if i in (1, 3):
                continue

    def shoe(self, o, f, c, hole, inn, T):
        """The portico's great arch: plaster between white lines, lattice in the corners."""
        far = self.far
        fr = f.fr
        out_ = key(KEY_OUT, c, -0.31)
        ring = out_.difference(inn).intersection(rect(0, 99, -0.6, 7.39))
        d1, d0 = -0.10, -T + 0.10
        for sg, d in ((1, d1), (-1, d0)):
            face(o, ring, fr, d, sg, 'Wall', f.col(), f.mk())
            for e in (inn.buffer(0.08, join_style='mitre').difference(inn), out_.difference(out_.buffer(-0.08, join_style='mitre')).difference(inn)):
                e = e.intersection(rect(0, 99, -0.30, 7.39))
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

    # -- the garden's arcade --------------------------------------------------------------------------
    def garden(self):
        o, far = self.use('g')
        H = 8.76
        v = 21.8
        g = self.side((26.77, v), (-17.86, v), -2.8, H)
        q = lambda U: 26.77 - U
        big = [((18.07 + 26.70) / 2, 8.55)], [(14.76, 3.62), (9.68, 3.55)], [(2.06, 8.58)]
        for c, w in big[0]:
            self.arched(g, o, q(c), w, 0.0, 4.80, 6.26, glass=False)
        for c, w in big[1]:
            self.arched(g, o, q(c), w, 0.0, 5.00, 6.20, glass=True)
        for c, w in big[2]:
            self.arched(g, o, q(c), w, 0.0, 4.85, 6.47, glass=True, bars=5)
        for c in (-5.45, -10.30):
            self.slots(g, o, q(c), True)
        for a, b in ((18.05, 16.58), (12.94, 11.46), (7.90, 6.36), (-2.24, -17.86)):
            g.band(4.22, 4.44, 0.04, q(a), q(b))
            g.band(-0.3, 0.92, 0.05, q(a), q(b))
        g.draw(o, far)
        w = self.side((-17.86, v), (-17.86, 5.93), -2.8, H)
        for c in (14.76, 10.15):
            self.slots(w, o, v - c, False)
        w.band(4.22, 4.44, 0.04)
        w.band(-0.3, 0.92, 0.05)
        w.draw(o, far)
        self.floor(o, Polygon([(26.9, v), (-17.86, v), (-17.86, 5.93), (-14.7, 5.93), (-14.7, 18.5), (25.27, 18.5), (28.47, 19.93), (27.83, 20.65)]).buffer(0), H, kind=0)
        fr = SITE.frame((26.77, 18.5), (-17.86, 18.5))
        posts = [q(u) for u in (17.43, 12.25, 7.12, 2.04, -2.92, -7.87, -12.75, -17.55)]
        pergola(o, far, fr, posts[0] - 0.31, q(-17.86), H, 12.50, 0.0, 3.3, posts)
        self.rails(o, fr, posts, H, 3.3 - 0.31)
        fw = SITE.frame((-14.8, v), (-14.8, 5.93))
        pw = [0.31, 5.2, 9.9, 14.6]
        pergola(o, far, fw, 0, 11.4, H, 12.50, 0.0, 3.06, pw[1:3], slats=True)
        self.rails(o, fw, pw + [15.8], H, 3.06 - 0.31)
        slab(o, fw, 'Trim', pw[3] - 0.31, pw[3] + 0.31, H, H + 1.16, 3.06 - 0.62, 3.06, WHITE, leave='b')
        for s, e in ((g, None), (w, None)):
            slab(o, s.fr, 'Trim', 0, s.L, H - 0.26, H, 0, 0.06, WHITE, leave='wlr')
            slab(far, s.fr, 'Trim', 0, s.L, H - 0.26, H, 0, 0.06, WHITE, leave='wlrt')

        # wing B's half
        E = 55.4
        g = self.side(B(E, v), B(5.38, v), -2.8, H)
        q = lambda s: E - s
        for a, b in ((45.75, 53.66), (36.24, 44.37), (26.34, 34.76), (16.15, 24.89), (5.62, 14.59)):
            self.arched(g, o, q((a + b) / 2), b - a, 0.0, 4.80, 6.30, glass=False)
        for a, b in ((55.4, 53.66), (45.75, 44.37), (36.24, 34.76), (26.34, 24.89), (16.15, 14.59)):
            g.band(4.22, 4.44, 0.04, q(a), q(b))
            g.band(-0.3, 0.92, 0.05, q(a), q(b))
        slab(o, g.fr, 'Trim', q(35.0), q(26.0), 7.10, 7.22, 0, 1.1, WOOD, leave='w')
        for s in np.linspace(q(34.0), q(27.0), 5):
            bracket(o, g.fr, s, 7.10, 0.8, 0.36, 0.11, WOOD)
        g.draw(o, far)
        e = self.side(B(E, 10.7), B(E, v), -2.8, H)
        for c in (2.1, 8.5):
            self.arched(e, o, c, 3.65, 0.0, 4.90, 6.15, glass=False)
        e.band(4.22, 4.44, 0.04, 3.95, 6.65)
        e.band(-0.3, 0.92, 0.05, 3.95, 6.65)
        e.draw(o, far)
        i = self.side(B(46.6, 10.7), B(E, 10.7), -2.8, H)
        self.arched(i, o, 4.4, 5.0, 0.0, 4.8, 6.2, glass=False)
        i.draw(o, far)
        self.floor(o, Polygon([B(E, v), B(5.38, v), B(7.13, 18.55), B(46.6, 18.55), B(46.6, 10.7), B(E, 10.7)]), H, kind=0)
        fr = SITE.frame(B(E, 18.55), B(5.38, 18.55))
        posts = [q(s) for s in (55.09, 49.6, 44.9, 40.2, 35.2, 30.5, 25.3, 20.2, 14.9)]
        pergola(o, far, fr, 0, posts[-1] + 0.31, H, 12.50, 0.0, 3.25, posts)
        self.rails(o, fr, posts, H, 3.25 - 0.31)
        fe = SITE.frame(B(46.6, 10.7), B(46.6, v))
        pe = [0.31, 3.9, 7.4]
        pergola(o, far, fe, 0, 7.7, H, 12.50, 0.0, 8.8, pe, pitch=0.42)
        self.rails(o, fe, pe + [11.1 - 0.31], H, 8.8 - 0.31)
        fi = SITE.frame(B(46.6, 10.7), B(E, 10.7))
        self.rails(o, fi, [0.0, 4.2, 8.49], H, -0.31, box_=False)
        for s in (g, e, i):
            slab(o, s.fr, 'Trim', 0, s.L, H - 0.26, H, 0, 0.06, WHITE, leave='wlr')
            slab(far, s.fr, 'Trim', 0, s.L, H - 0.26, H, 0, 0.06, WHITE, leave='wlrt')
        self.inner_arcade(o)
        self.portal(o)
        self.outer_terrace(o)

    def rails(self, o, fr, posts, H, d, box_=True):
        for a, b in zip(posts[:-1], posts[1:]):
            rail(o, fr, a + 0.31, b - 0.31, H + 0.04, H + 1.16, d, solid=True)
            pic(self.far, fr, a + 0.31, b - 0.31, H, H + 1.12, d + 0.03, GRID)

    def slots(self, sd, o, s, hood_):
        """The narrow windows of the back rooms: glass and lattice, two rows."""
        w = 1.16
        for y0, y1, kind in ((5.45, 6.94, 'g'), (4.50, 5.40, 'l'), (3.05, 4.16, 'l'), (1.75, 3.0, 'g'), (0.35, 1.70, 'l')):
            sd.cut.append(rect(s - w / 2, s + w / 2, y0, y1)) if kind == 'g' else None
            if kind == 'g':
                pane(o, sd.fr, s, w, y0, y1, -0.18, self.n(), 1, 1, self.broken(), (0.3, 0.3, 0.28))
            else:
                quad(o, sd.fr, 'Trim', s - w / 2, s + w / 2, y0, y1, 0.012, (0.16, 0.13, 0.11, 0.8))
                quad(o, sd.fr, 'Lattice', s - w / 2, s + w / 2, y0, y1, 0.05, LATT)
                for y in (y0, y1):
                    slab(o, sd.fr, 'Trim', s - w / 2, s + w / 2, y - 0.04, y + 0.04, 0, 0.07, LATT, leave='lrw')
            pic(self.far, sd.fr, s - w / 2, s + w / 2, y0, y1, 0.02, GLASS if kind == 'g' else GRID)
        if hood_:
            hood(o, self.far, sd.fr, s, 7.42, 3.2, 1.0)

    def inner_arcade(self, o):
        """Behind the arches: the covered terraces, the glass front of the restaurant."""
        D = 5.4
        cl, wd = (0.55, 0.44, 0.33), (0.80, 0.70, 0.52)
        # wing A's part: one bay, wing B's: five
        E, v = 55.4, 21.8
        self.floor(o, Polygon([B(E, v), B(4.0, v), B(4.0, v - D), B(E, v - D)]), 0.0, kind=0, sandy=0.5, far=False)
        self.floor(o, Polygon([(26.77, v), (17.0, v), (17.0, v - D), (30.0, v - D)]), 0.0, kind=0, sandy=0.5, far=False)
        self.ceiling(o, Polygon([B(E, v), B(5.4, v), B(5.4, v - D), B(E, v - D)]), 7.6, cl)
        self.ceiling(o, Polygon([(26.9, v), (17.0, v), (17.0, v - D), (30.0, v - D)]), 7.6, cl)
        b = self.side(B(46.6, v - D), B(5.4, v - D), 0, 7.6)
        q = lambda s: 46.6 - s
        for a, c in ((36.24, 44.37), (26.34, 34.76), (16.15, 24.89), (5.62, 14.59)):
            m = q((a + c) / 2)
            if a > 25 and a < 30:                              # a door that stands open
                self.arched(b, o, m, 5.6, 0.0, 4.4, 5.7, glass=False)
                pane(o, b.fr, m - 1.75, 1.3, 0, 4.2, -0.2, self.n(), 1, 2, 0.6, (0.2, 0.18, 0.15))
                pane(o, b.fr, m + 1.75, 1.3, 0, 4.2, -0.2, self.n(), 1, 2, 0.2, (0.2, 0.18, 0.15))
            else:
                self.arched(b, o, m, 6.4, 0.0, 4.4, 5.8, glass=True, bars=5)
        b.draw(o, None)
        self.side(B(46.6, 10.7), B(46.6, v - D), 0, 7.6).draw(o, None)
        a = self.side((30.0, v - D), (17.0, v - D), 0, 7.6)
        self.arched(a, o, 6.6, 6.4, 0.0, 4.4, 5.8, glass=True, bars=5)
        a.draw(o, None)
        self.side((17.0, v - D), (17.0, v), 0, 7.6).draw(o, None)
        # arches across the terrace at every pier, with a lantern on both sides
        for s in (45.06, 35.5, 25.6, 15.4):
            for fr, sg in ((SITE.frame(B(s - 0.28, v - 0.3), B(s - 0.28, v - D)), 1), (SITE.frame(B(s + 0.28, v - D), B(s + 0.28, v - 0.3)), -1)):
                W = D - 0.3
                p = rect(0, W, 0, 7.6).difference(arch(W / 2, W - 1.5, -0.1, 4.6, 6.2))
                face(o, p, fr, 0, 1, 'Wall', (*OCHRE, 0.2), (OUTER, 80, 40, 0))
                rim(o, p, fr, -0.28, 0, 'Wall', lambda m, n: ((*OCHRE, 0.2), (OUTER, 80, 40, 0)), False, lambda m, n: abs(m[0]) < 0.01 or abs(m[0] - W) < 0.01 or m[1] > 7.5 or m[1] < 0.01)
                for x in (0.38, W - 0.38):
                    slab(o, fr, 'Trim', x - 0.09, x + 0.09, 2.35, 2.75, 0.04, 0.20, DARK, leave='')

    def portal(self, o):
        """The keyhole door at the bend of the arcade."""
        far = self.far
        a, b, c, d = np.array([30.45, 27.55]), np.array([26.0, 22.48]), (26.77, 21.8), B(5.38, 21.8)
        f = self.side(a, b, -2.8, 9.57)
        W = f.L
        m = W - (4.30 - 0.9)
        pn = rect(m - 2.80, m + 2.80, -0.1, 7.64)
        k = affinity.scale(key(KEY_IN), 0.92, 1.0, origin=(0, 0))
        k = affinity.translate(k, m, 0.0).union(rect(m - 2.3, m + 2.3, -0.1, 2.0))
        f.cut.append(k)
        f.draw(o, far)
        ring = pn.difference(k)
        plate(o, ring, f.fr, 0, 0.09, 'Trim', WHITE)
        rim(o, k, f.fr, -0.9, 0.09, 'Trim', lambda x, n: (WHITE, (0, 0, 0, 0)), False, lambda x, n: x[1] < 0)
        face(far, ring.simplify(0.05), f.fr, 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(far, k.simplify(0.05), f.fr, 0.05, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))
        self.crest(o, a, b, 9.57, h=0.36, domes=[m])
        self.yard(o, b, c, -2.8, 9.57)
        self.crest(o, b, c, 9.57, ends=(True, False), domes=[])
        self.yard(o, d, a, -2.8, 9.57)
        self.crest(o, d, a, 9.57, ends=(False, True), domes=[2.0])
        p = Polygon([tuple(a), tuple(b), c, (27.83, 20.65), tuple(self.R + self.DB * 7.17), d])
        self.floor(o, p.buffer(0), 8.76, kind=0)
        self.floor(o, Polygon([tuple(a), tuple(b), (29.5, 17.0), (36.0, 21.5)]), 0.0, kind=0, sandy=0.45, far=False)
        self.ceiling(o, Polygon([tuple(a), tuple(b), (29.5, 17.0), (36.0, 21.5)]), 7.6)
        # the low parapets on both sides of it
        for p, q in (((26.0, 21.8), (17.7, 21.8)), (B(14.6, 21.8), B(5.4, 21.8))):
            s = SITE.frame(p, q)
            w = float(np.hypot(q[0] - p[0], q[1] - p[1]))
            slab(o, s, 'Wall', 0, w, 8.76, 9.62, -0.22, 0.0, (*OCHRE, 0.25), (OUTER, 80, 0, 0), leave='b')
            slab(far, s, 'Wall', 0, w, 8.76, 9.62, -0.22, 0.0, (*OCHRE, 0.25), (OUTER, 80, 0, 0), leave='b')
            slab(o, s, 'Trim', 0, w, 9.55, 9.66, -0.26, 0.05, WHITE)

    def outer_terrace(self, o):
        """The first floor's terrace round wing B's outer corner."""
        far, H = self.far, 8.76
        s0, s1, n0 = 33.5, 50.2, -1.75
        f = self.side(B(s0, n0), B(s1, n0), -1.2, H)
        f.band(8.5, H, 0.06)
        f.draw(o, far)
        for a, b in (((s0, 0), (s0, n0)), ((s1, n0), (s1, 10.7))):
            s = self.side(B(*a), B(*b), -1.2, H)
            s.band(8.5, H, 0.06)
            s.draw(o, far)
        self.floor(o, Polygon([B(s0, n0), B(s1, n0), B(s1, 10.7), B(46.6, 10.7), B(46.6, 0), B(s0, 0)]), H, kind=0)
        fr = SITE.frame(B(s0, 0), B(s1, 0))
        posts = [0.31, 5.7, 11.05, 16.39]
        pergola(o, far, fr, 0, s1 - s0, H, 12.45, 0.0, -n0, posts[1:])
        slab(o, fr, 'Trim', 0, 0.62, H, H + 1.16, -n0 - 0.62, -n0, WHITE, leave='b', solid=True)
        self.rails(o, fr, posts, H, -n0 - 0.31)
        f2 = SITE.frame(B(s1, n0), B(s1, 10.7))
        self.rails(o, f2, [0.31, 4.4, 8.5, 12.1], H, -0.31)

    # -- all of it --------------------------------------------------------------------------------------
    def build(self):
        self.wing_a()
        self.tower()
        self.wing_b()
        self.bay()
        self.front()
        self.garden()
        for o in list(self.near.values()) + list(self.fars.values()):
            self.sunny(o)
        return self

    def sunny(self, o):
        """The lattices of the garden's side are the paler ones."""
        for s in o.surf.values():
            for i, P in enumerate(s['P']):
                C = np.array(s['C'][i])
                if np.abs(C[0, :3] - np.array(LATT[:3])).max() < 0.004:
                    q = SITE.back(P)
                    C[(q[:, 1] > 9.0) & ((q - OB) @ ND > 9.3), :3] = PALELATT
                    s['C'][i] = C


def _unit3(v):
    return v / np.linalg.norm(v)


def counts(o):
    return {k: sum(len(t) for t in s['T']) for k, s in sorted(o.surf.items())}


def main():
    import blocks
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '../../game/shooter/town/landmarks/sheraton')
    os.makedirs(out, exist_ok=True)
    h = House().build()
    tot = far = 0
    for k, o in h.near.items():
        c = counts(o)
        tot += sum(c.values())
        size = blocks.write(os.path.join(out, 'near_%s.ruin' % k), o, dict(props=[], doors=[], loot=[], rooms=[], flights=[]))
        f = counts(h.fars[k])
        far += sum(f.values())
        s2 = blocks.write(os.path.join(out, 'far_%s.ruin' % k), h.fars[k], dict(props=[], doors=[], loot=[], rooms=[], flights=[]))
        print(k, 'near', sum(c.values()), c, '%.2f MB' % (size / 1e6), '| far', sum(f.values()), '%.2f MB' % (s2 / 1e6))
    print('all: near', tot, 'far', far)


if __name__ == '__main__':
    main()

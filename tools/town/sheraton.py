"""The Sheraton of Nouakchott (opened in November 2025), drawn from photographs.

Its plan is not published. Every place and height below was measured on four of
the hotel's own pictures (the entrance, the compound, the pool, the garden):
cameras solved together on 400 corners and 60 long edges, a third of a pixel off
on average. The house stands at right angles; both wings are equally deep, and
the garden's side is the same on both sides of the diagonal through APEX, the
point where the two garden fronts would meet. The site's turn and its size come
from the mapped driveways and the satellite picture (both lawns, the pool, the roofs).
What no picture shows (the stairs, the corridors, the back of the house) is made
up to fit.
U runs along the main front from west to east, V into the house, metres.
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

SITE = Site(np.radians(7.9), -456.4, -199.4)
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


class House:
    def __init__(self):
        self.near = {k: Out() for k in 'abfg'}                 # wing A, wing B, the front's low parts, the garden's
        self.fars = {k: Out() for k in 'abfg'}
        self.rng = np.random.default_rng(1125)
        self.no = 0.0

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

    # -- both wings have the same ends and the same garden fronts, mirrored: p, q are (d, t) as in G, in wing A's order
    def pair(self, w, p, q):
        p, q = G(w, *p), G(w, *q)
        return (p, q) if w == 'a' else (q, p)

    def mside(self, w, p, q, h0, h1, **k):
        """A wall from p to q, and where on it something lies that is s metres from p."""
        sd = self.side(*self.pair(w, p, q), h0, h1, **k)
        return sd, (lambda s: s) if w == 'a' else (lambda s: sd.L - s)

    def myard(self, o, w, p, q, h0, h1, **k):
        return self.yard(o, *self.pair(w, p, q), h0, h1, **k)

    def mcrest(self, o, w, p, q, y=BAND, ends=(True, True), domes=None, **k):
        a, b = self.pair(w, p, q)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        if w != 'a':
            ends, domes = ends[::-1], domes and [W - s for s in domes]
        self.crest(o, a, b, y, ends=ends, domes=domes, **k)

    def mnook(self, o, w, d0, d1, t0, t1, k, door_, open_):
        """A small room behind the arches of a wing's corner; its sides: 'front', 'garden', 'in' (towards APEX), 'end'."""
        if w == 'a':
            p, names = [(d1, t0), (d0, t0), (d0, t1), (d1, t1)], ('front', 'in', 'garden', 'end')
        else:
            p, names = [(d0, t1), (d0, t0), (d1, t0), (d1, t1)], ('in', 'front', 'end', 'garden')
        i = names.index(door_)
        W = d1 - d0 if door_ in ('front', 'garden') else t1 - t0
        self.nook(o, [G(w, *q) for q in p], k, [(i, W / 2, 1.9)], skip=[names.index(n) for n in open_])

    PAIRED = [(20.83, 24.78), (30.0, 34.0)]                    # window axes that share a balcony, metres from APEX

    def garden_front(self, w):
        """A wing's garden side over the terrace."""
        o, far = self.use(w)
        d0, cut = 9.26, 42.0
        g, m = self.mside(w, (d0, 0), (END, 0), 8.60, BAND, top=BAND + 0.4)
        q = lambda d: m(d - d0)
        R = lambda a, b, y0, y1: rect(*sorted((q(a), q(b))), y0, y1)
        g.p = shapely.union_all([R(d0, END, 8.6, L[5] - 0.45), R(d0, cut, 8.6, LOW), R(d0, HIGH, 8.6, L[6]), R(13.24, HIGH, 8.6, BAND)])
        for k in (1, 2, 3, 4, 5):
            self.window(g, o, q(11.5), k, hood_=k > 2)
        for k in (1, 2, 3):
            self.window(g, o, q(15.6), k)
        for k in (4, 5, 6):
            door(g, o, far, q(15.6), 1.78, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, g.fr, *sorted((q(13.75), q(17.45))), L[k], 1.55, False, 2)
        for a, b in self.PAIRED:
            c = q((a + b) / 2)
            for e in (a, b):
                for k in (2, 3):
                    self.window(g, o, q(e), k)
                for k in (4, 5, 6):
                    door(g, o, far, q(e), 1.78, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            for sg in (-1, 1):
                balcony(o, far, g.fr, c + (sg - 1) * 1.92 + 0.04, c + (sg + 1) * 1.92 - 0.04, L[4], 1.5, False, 2)
            balcony(o, far, g.fr, c - 3.80, c + 3.80, L[5], 1.62, True, 4, (c,))
            boxbay(o, far, g.fr, c - 3.77, c + 3.77, L[6], self.n())
            slab(o, g.fr, 'Wall', c - 0.18, c + 0.18, L[2] - 0.2, L[4] - 0.62, 0, 0.05, g.col(), g.mk(), leave='wbt')
        for k in (2, 3, 4, 5):
            self.window(g, o, q(38.6), k, hood_=k > 2)
        self.window(g, o, q(43.9), 2)
        for k in (3, 4):
            self.loggia(g, o, q(43.9), k, 2.7)
        for a, b in ((18.8, 22.2), (23.5, 26.9), (28.1, 31.6), (32.8, 36.2), (37.6, 40.8)):
            self.bar_front(g, o, *sorted((q(a), q(b))))
        door(g, o, far, q(43.9), 1.8, L[1] + 0.02, L[1] + 2.62, self.n())
        g.draw(o, far)
        self.mcrest(o, w, (13.24, 0), (HIGH, 0))

    def low_end(self, w, c1, c2, inner):
        """A wing's end: five storeys, a terrace cut out of its corners at the front and at the garden.
        c1, c2: the axes of its front windows, inner: where that front begins (metres from APEX)."""
        o, far = self.use(w)
        E, T, D, cut, gut = END, DEEP, 3.70, 41.70, 42.0
        base, k_ = L[5] - 0.45, dict(h=0.36, k=0.84)
        # the front (wing B: the street)
        f, m = self.mside(w, (E, -T), (inner, -T), 8.60, LOW, top=LOW + 0.5)
        q = lambda d: m(E - d)
        f.p = rect(0, f.L, 8.60, base).union(rect(*sorted((q(cut), q(inner))), 8.6, LOW))
        for k in (2, 3, 4, 5):
            self.window(f, o, q(c1), k, hood_=k > 2)
        self.window(f, o, q(c2), 2)
        for k in (3, 4):
            self.loggia(f, o, q(c2), k, 2.9)
        for c in (c1, c2):
            door(f, o, far, q(c), 1.8, L[1] + 0.02, L[1] + 2.62, self.n(), broken=self.broken())
        f.draw(o, far)
        self.mcrest(o, w, (cut, -T), (HIGH, -T), LOW, **k_)
        # both corner terraces with the walls behind them
        self.corner(o, SITE.frame(*self.pair(w, (E, -T), (cut, -T))), E - cut, D, self.n(), w == 'a')
        s, m = self.mside(w, (E, D - T), (cut, D - T), L[5], LOW)
        door(s, o, far, m(2.3), 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.mcrest(o, w, (E, D - T), (cut, D - T), LOW, (True, False), [2.4], **k_)
        self.myard(o, w, (cut, D - T), (cut, -T), base, LOW)
        self.mcrest(o, w, (cut, D - T), (cut, -T), LOW, (False, True), [], **k_)
        self.corner(o, SITE.frame(*self.pair(w, (gut, 0), (E, 0))), E - gut, D, self.n(), w != 'a')
        s, m = self.mside(w, (gut, -D), (E, -D), L[5], LOW)
        door(s, o, far, m(2.1), 1.9, L[5] + 0.02, L[5] + 2.62, self.n())
        s.draw(o, far)
        self.mcrest(o, w, (gut, -D), (E, -D), LOW, (False, True), [2.0], **k_)
        self.myard(o, w, (gut, 0), (gut, -D), base, LOW)
        self.mcrest(o, w, (gut, 0), (gut, -D), LOW, (True, False), [], **k_)
        self.mcrest(o, w, (HIGH, 0), (gut, 0), LOW, **k_)
        # the end wall, from the garden to the front
        e, m = self.mside(w, (E, 0), (E, -T), 8.60, LOW)
        e.p = rect(0, T, 8.6, base).union(rect(D, T - D, 8.6, LOW))
        a, b = APEX[1] - SLIM[3], APEX[1] - SLIM[2]            # the glass link to the slim tower
        if w == 'a':
            e.p = e.p.difference(rect(a, b, 8.0, LOW + 1))
        else:
            for k in (2, 3, 4):
                self.window(e, o, T / 2, k, 2.5)
            for c in (T / 2 - 4.4, T / 2 + 4.4):
                door(e, o, far, c, 1.9, L[1] + 0.02, L[1] + 2.62, self.n())
        for k in (3, 4):
            self.loggia(e, o, m(2.35), k, 2.65)
            self.loggia(e, o, m(T - 2.35), k, 2.65)
            self.mnook(o, w, 42.2, E - 0.32, 0.32 - T, 2.9 - T, k, 'garden', ('front', 'end'))
            self.mnook(o, w, 42.2, E - 0.32, -2.9, -0.32, k, 'front', ('garden', 'end'))
        e.draw(o, far)
        if w == 'a':
            self.crest(o, G(w, E, -D), G(w, E, -a), LOW, domes=[2.6], **k_)
            self.crest(o, G(w, E, -b), G(w, E, D - T), LOW, domes=[(T - D - b) / 2], **k_)
        else:
            self.mcrest(o, w, (E, -D), (E, D - T), LOW, **k_)
        for t in ((-T, D - T), (-D, 0)):
            self.floor(o, patch(w, cut if t[1] < 0 else gut, E, *t), L[5], kind=0)
        roof = patch(w, HIGH, E, -T, 0).difference(patch(w, cut, E + 1, -T - 1, D - T)).difference(patch(w, gut, E + 1, -D, 1))
        if w == 'a':
            roof = roof.difference(box(-14, SLIM[2], -4.4, 14.0))
        self.floor(o, roof, L[6])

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

    # -- wing A, the towers at its ends --------------------------------------------------------------
    PAIRS = [(c - 2.0, c + 2.0) for c in (9.72, 18.87, 28.12, 37.49)]

    def wing_a(self):
        o, far = self.use('a')
        E = 42.30
        f = self.side((0, 0), (E, 0), 0.0, BAND, top=BAND + 0.4)
        f.p = rect(0.33, E, 8.60, BAND).union(rect(14.34, E, -0.4, 8.7))
        cols = [2.30] + [c for p in self.PAIRS for c in p]
        for i, c in enumerate(cols):
            single = i == 0
            for k in (3, 4):
                self.window(f, o, c, k, hood_=single or k == 3)
            if c < 14:
                self.window(f, o, c, 2)
                door(f, o, far, c, 1.80, L[1] + 0.02, L[1] + 2.62, self.n(), broken=self.broken())
            else:
                joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()), w=2.42)
            if single:
                for k in (5, 6):
                    self.window(f, o, c, k, hood_=True)
        for a, b in self.PAIRS:
            m = (a + b) / 2
            for k in (5, 6):
                for c in (a - 0.17, b - 0.13):
                    door(f, o, far, c, 1.78, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, f.fr, m - 3.50, m + 3.50, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, f.fr, m - 3.46, m + 3.46, L[6], self.n())
            slab(o, f.fr, 'Wall', m - 0.18, m + 0.18, L[1] + (0.0 if a > 14 else 3.9), L[5] - 0.62, 0, 0.05, f.col(), f.mk(), leave='wbt')
        self.ground_front(f, o)
        f.draw(o, far)
        self.crest(o, (0.33, 0), (E, 0))
        # the narrow gap before the great tower
        self.yard(o, (E, 0), (E, 1.9), 0, BAND)
        self.yard(o, (E, 1.9), (43.45, 1.9), 0, BAND - 0.6)
        self.crest(o, (E, 0), (E, 9.4), ends=(True, False), domes=[])

        # the west stair tower
        t = [(-4.53, 1.04), (0.33, 1.04), (0.33, 8.10), (-4.53, 8.10)]
        self.yard(o, t[0], t[1], 8.60, 37.30, top=37.5)
        self.yard(o, t[1], (0.33, 0.0), 8.60, BAND)
        self.yard(o, t[1], t[2], BAND - 1.4, 37.30, top=37.5)
        self.yard(o, t[2], t[3], ROOF - 5.0, 37.30, top=37.5)
        self.yard(o, t[3], t[0], L[6], 37.30, top=37.5)
        cornice(o, far, SITE, t, 37.28, 1.80, [(a, h * 1.55) for a, h in CORN], (0.70, 0.60, 0.44, 0.85))
        self.floor(o, Polygon(t).buffer(1.78, join_style='mitre'), 38.62)
        x = [(-4.10, 1.45), (-0.10, 1.45), (-0.10, 7.65), (-4.10, 7.65)]
        for i in range(4):
            self.yard(o, x[i], x[(i + 1) % 4], 38.6, 39.70)
        self.floor(o, Polygon(x), 39.70)

        # the low block at the west end, its front running on to a narrow pier before the stair tower
        self.low_end('a', 39.55, 44.20, HIGH - 0.50)
        p = [(-4.55, 0), (-4.05, 0), (-4.05, 1.04), (-4.55, 1.04)]
        for i, h in ((0, LOW), (1, 8.60), (3, LOW)):
            self.yard(o, p[i], p[(i + 1) % 4], h, 32.76)
        self.floor(o, Polygon(p), 32.76)
        self.link(o)

        # the garden side, the high part's end over the low block, the roof
        self.garden_front('a')
        a = float(APEX[0] - HIGH)
        self.yard(o, (a, DEEP), (a, 14.0), L[6], BAND)
        self.crest(o, (a, DEEP), (a, 14.0))
        self.yard(o, (a, SLIM[2]), (a, 8.0), L[6], BAND)
        self.floor(o, self.high.intersection(box(-9, -1, 36.3, 30)).difference(Polygon(t)).difference(box(-9, -1, 0.33, 1.04)), ROOF)

    # the high part's plan: two wings at right angles, a slanting wall across their inner corner
    high = box(APEX[0] - HIGH, 0, EAST, DEEP).union(box(APEX[0], 0, EAST, APEX[1] + HIGH)).union(box(EAST, 9.46, 56.2, 11.41)).difference(
        Polygon([(19.06, 14.23), (40.42, 35.59), (19.06, 35.59)])).difference(box(42.30, -1, 43.45, 1.9)).difference(box(43.45, -2, 60, 9.46))

    def link(self, o):
        """The west end: a slim tower with the wreath, held by a slot of glass on both sides, and over
        the low block a narrow storey as wide as the corridor behind that glass."""
        far = self.far
        u0, u1, v0, v1 = SLIM
        w = -13.90                                             # the low block's west face
        self.strip(o, (u1, v0), (w, v0), 8.6, 32.66, 1, 6)
        self.strip(o, (w, v1), (u1, v1), 8.6, 32.66, 1, 6)
        low = dict(h=0.31, thick=0.28)
        raised = lambda s, sg: affinity.translate(affinity.scale(tip(sg), 0.88, 0.88, origin=(0, 0)), s, 0.30)
        # its front: a pier with a dome in it, the parapet stepped up to the tower
        e = float(APEX[0] - HIGH)
        s = self.side((u1, v0), (e, v0), L[6], BACK)
        s.cut.append(rect(0, w - u1, L[6] - 1, 32.66))
        door(s, o, far, 9.4, 1.9, L[6] + 0.05, L[6] + 2.62, self.n())
        s.draw(o, far)
        p = rect(0, s.L, 0, 0.31).union(raised(2.04, 1)).union(rect(0, 2.10, 0.2, 0.30 + 0.95 * 0.88))
        for q in (o, far):
            plate(q, affinity.translate(p, 0, BACK), s.fr, -0.28, 0.05, 'Trim', WHITE, back=True)
        a, b = -10.0 - u1, -8.37 - u1
        for q in (o, far):
            slab(q, s.fr, 'Wall', a, b, L[6], BACK, 0, 0.35, s.col(), s.mk(), leave='wbt')
        fr = Frame(s.fr.o + s.fr.n * 0.35, s.fr.s, s.fr.t, s.fr.n)
        crest(o, far, fr, a, b, BACK, 0.31, (False, False), [(a + b) / 2], 0.6, 0.92)
        # its garden side: one part a little further out
        g = 14.0
        s = self.side((e, g), (-9.80, g), L[6], BACK)
        door(s, o, far, 1.9, 1.9, L[6] + 0.05, L[6] + 2.62, self.n())
        s.draw(o, far)
        self.crest(o, (e, g), (-9.80, g), BACK, ends=(True, False), domes=[4.35], k=0.92, **low)
        self.yard(o, (-9.80, g), (-9.80, v1), L[6], BACK)
        s = self.side((-9.80, v1), (u1, v1), L[6], BACK)
        s.cut.append(rect(s.L - (w - u1), s.L, L[6] - 1, 32.66))
        s.draw(o, far)
        p = rect(0, s.L, 0, 0.31).union(raised(s.L - 1.30, -1)).union(rect(s.L - 1.36, s.L, 0.2, 0.30 + 0.95 * 0.88))
        for q in (o, far):
            plate(q, affinity.translate(p, 0, BACK), s.fr, -0.28, 0.05, 'Trim', WHITE, back=True)
        self.floor(o, box(u1, v0, e, v1).union(box(-9.80, v0, e, g)), ROOF + 0.5)
        # the slim tower
        S = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        for i, h in enumerate((-2.4, ROOF, 8.6, -2.4)):
            s = self.side(S[i], S[(i + 1) % 4], h, 37.28, top=37.6)
            s.draw(o, far)
            self.crest(o, S[i], S[(i + 1) % 4], 37.28, h=0.50, k=0.77, domes=[s.L / 2] if i % 2 else [])
            if i != 1:
                self.wreath(o, s.fr, s.L / 2, 35.66, 1.36, 1.40)
        self.floor(o, Polygon(S), 37.3)

    def ground_front(self, f, o):
        """Under the tiled skirt: arched windows, the way in behind the portico."""
        far = self.far
        u0, u1 = 14.34, 43.45
        for c in (16.87, 20.87, 35.49, 39.49):
            self.arched(f, o, c, 3.15, 0.25, 4.94, 6.14)
        for a, b in ((u0, 15.29), (18.45, 19.29), (22.45, 24.70), (32.0, 33.91), (37.07, 37.91), (41.07, 42.3)):
            f.band(4.47, 4.68, 0.04, a, b)
            f.band(-0.4, 1.60, 0.05, a, b)
        # the entrance: a glass front on a box that reaches out under the portico, a door of it open
        x0, x1, a, b, h, V = 24.65, 32.00, 25.35, 31.20, 4.98, -4.70
        f.cut.append(rect(25.10, 31.50, -0.05, 5.4))
        no = self.n()
        w = self.side((x0, V), (x1, V), -0.5, 7.0)
        w.cut.append(rect(a - x0, b - x0, -0.01, h))
        for p, q in (((x1, V), (x1, 0)), ((x0, 0), (x0, V))):
            sd = self.side(p, q, -0.5, 7.0)
            sd.band(4.47, 4.68, 0.04)
            sd.band(-0.5, 1.60, 0.05)
            sd.draw(o, far)
        self.floor(o, rect(x0, x1, V, 0), 7.0)
        self.floor(o, rect(x0 + 0.16, x1 - 0.16, V, 0.4), 0.0, kind=0, far=False)
        self.nook(o, [(x0 + 0.3, V + 0.32), (x1 - 0.3, V + 0.32), (x1 - 0.3, 0.3), (x0 + 0.3, 0.3)], 0, y=0.0, h=5.6, skip=(0, 2))
        w.draw(o, far)
        fr = w.fr
        a, b = a - x0, b - x0
        g = 1.36
        for x, wd, y0, y1, nx in ((a + g / 2, g, 0, h, 1), (b - g / 2, g, 0, h, 1), ((a + b) / 2, b - a - 2 * g, 3.55, h, 3)):
            pane(o, fr, x, wd, y0, y1, -0.20, no, nx, 2, 0.35, (0.2, 0.18, 0.15))
        pic(far, fr, a, b, 0, h, 0.02, GLASS, 0.02, 6)
        c = np.linspace(a + g, b - g, 5)
        for x in c:
            slab(o, fr, 'Trim', x - 0.05, x + 0.05, 0, 3.55, -0.26, -0.14, LEAFWOOD, leave='bt')
        for y in (3.55, h):
            slab(o, fr, 'Trim', a, b, y - 0.06, y + 0.06, -0.26, -0.14, LEAFWOOD, leave='lr')
        for i in (0, 3):                                       # shut leaves on both sides, the middle pair stands open
            self.leaf(o, fr, c[i], c[i + 1], -0.20, 0.0)
        self.leaf(o, fr, c[1], c[2], -0.20, 1.35)
        self.leaf(o, fr, c[3], c[2], -0.20, -1.15)
        # the skirt of red tiles
        fr = f.fr
        P = lambda s, y, d: fr.o + fr.s * s + UP * y + fr.n * d
        for q in (o, far):
            tiles(q, [P(u0, 7.36, 1.8), P(u1, 7.36, 1.8), P(u1, 8.41, 0), P(u0, 8.41, 0)], fr.s, _unit3(UP * 1.05 - fr.n * 1.8))
            slab(q, fr, 'Trim', u0, u1, 7.10, 7.36, 0, 1.84, (0.47, 0.375, 0.275, 0.7), leave='wt')
        for s in np.arange(u0 + 0.6, u1 - 0.2, 3.55):
            bracket(o, fr, s, 7.10, 1.35, 0.55, 0.14)
        face(o, Polygon([(0, 7.12), (1.8, 7.12), (1.8, 7.36), (0, 8.41)]), Frame(fr.o + fr.s * u0, fr.n, UP, -fr.s), 0, 1, 'Wall', f.col(), f.mk())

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
        u0, u1, v0, v1, u2 = 43.45, 56.45, -1.75, 9.46, 52.2
        T = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        f = self.side(T[0], T[1], -1.2, TOP, top=39.3)
        axes = (3.05, 7.01)
        for c in axes:
            joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), 0.0), w=2.48)
            for k in (3, 4, 5):
                self.window(f, o, c, k, 2.58)
            self.low_window(f, o, c, 1.50, 7.57, 1.86, ((1.50, 2.97, 'g'), (3.32, 4.09, 'l'), (4.48, 6.08, 'l'), (6.14, 7.57, 'g')), 0.31)
            slab(o, f.fr, 'Trim', c - 0.93, c + 0.93, L[5] - 0.50, L[5] - 0.44, 0.03, 0.10, SLAT, leave='lrw')
        self.triple(f, o)
        prism(o, f.fr, 'Trim', 1.45, 8.97, [(0, 7.94), (0.07, 7.94), (0.07, 8.05), (0.15, 8.10), (0.15, 8.22), (0, 8.27)][::-1], WHITE)
        f.band(-0.4, 1.55, 0.05)
        f.band(4.47, 4.68, 0.04)
        f.draw(o, far)
        self.nook(o, [(u0 + 0.38, v0 + 0.32), (53.9, v0 + 0.32), (53.9, 3.4), (u0 + 0.38, 3.4)], 6, [(2, 3.5, 2.2), (2, 7.2, 2.2)], h=4.45, skip=(0,))
        c = 49.83 - u0
        self.wreath(o, f.fr, c, 37.30)
        sign(o, far, f.fr, lettered('SHERATON', NAME, 0.0, 1.36, SANS), c, 33.70, 0.24)
        r = self.side(T[1], T[2], -1.2, TOP, top=39.3)
        r.band(-0.4, 1.55, 0.05)
        r.band(4.47, 4.68, 0.04)
        r.draw(o, far)
        self.wreath(o, r.fr, 5.86, 37.30, 1.45)
        self.spot(o, f.fr, 9.20, 11.25)
        self.spot(o, r.fr, 1.87, 5.92, 9.73)
        sign(o, far, r.fr, affinity.scale(shiratun(0.96), 1.138, 1.0, origin=(0, 0)), 0.48, 33.84, 0.16)
        self.yard(o, T[3], (u0, 1.9), ROOF - 0.5, TOP, top=39.3)
        self.yard(o, (u0, 1.9), T[0], -1.2, TOP, top=39.3)
        self.yard(o, T[2], T[3], ROOF - 0.5, TOP, top=39.3)
        cornice(o, far, SITE, T, TOP - 2.50, 2.08, [(a, h * 1.18) for a, h in CORN], (0.72, 0.61, 0.44, 0.85))
        for i in range(4):
            w = np.hypot(*(np.array(T[(i + 1) % 4]) - T[i]))
            fr = SITE.frame(T[i], T[(i + 1) % 4])
            slab(o, fr, 'Trim', 0, w, TOP - 2.85, TOP - 2.77, 0, 0.06, (0.70, 0.58, 0.40, 0.85), leave='lrw')
            self.crest(o, T[i], T[(i + 1) % 4], TOP, h=0.28)
        self.floor(o, Polygon(T), TOP - 0.25)
        self.floor(o, Polygon(T).buffer(2.2, join_style='mitre').difference(Polygon(T)), TOP - 1.43)
        # the glass at the corridor's end beside it, the lift tower with its spouts, the roof block over the lifts
        self.yard(o, (u1, v1), (56.2, v1), 0, BAND)
        q = [(u1, 11.41), (u1, 17.87), (u2, 17.87), (u2, 11.41)]
        self.strip(o, (56.2, v1), (56.2, q[0][1]), 8.6, BAND + 0.2, 1, 6)
        self.yard(o, (56.2, v1), (56.2, q[0][1]), 0, 8.62)
        self.yard(o, (56.2, q[0][1]), q[0], 0, 38.75)
        for a, b, h in ((q[0], q[1], 0), (q[1], q[2], 0), (q[3], q[0], BAND)):
            self.yard(o, a, b, h, 38.75)
            self.crest(o, a, b, 38.75, h=0.34)
        fr = SITE.frame(q[0], q[1])
        for s in np.linspace(0.40, 6.05, 6):
            slab(o, fr, 'Trim', s - 0.09, s + 0.09, 37.92, 38.10, 0, 0.42, WHITE, leave='w')
        x = [(36.3, 11.45), (u2, 11.45), (u2, 18.9), (36.3, 18.9)]
        for i in (0, 2, 3):
            self.yard(o, x[i], x[(i + 1) % 4], ROOF, 37.0)
        self.yard(o, (u2, 17.87), x[2], ROOF, 37.0)
        self.floor(o, Polygon(x), 37.0)
        self.floor(o, Polygon(q), 37.9)
        # the stair block with the slits
        K_ = [(u2, 17.87), (u2, 21.20), (55.75, 21.20), (55.75, 27.05), (EAST, 27.05)]
        self.yard(o, K_[0], K_[1], 0, BAND)
        self.yard(o, K_[1], K_[2], 0, BAND)
        s = self.side(K_[2], K_[3], 0, BAND)
        a = 1.54
        for k in range(1, 7):
            s.cut.append(rect(a, a + 0.72, L[k] + 0.97, L[k] + 2.47))
            pane(o, s.fr, a + 0.36, 0.72, L[k] + 0.97, L[k] + 2.47, -0.22, self.n(), 1, 1, self.broken(), (0.1, 0.1, 0.1))
            pic(far, s.fr, a, a + 0.72, L[k] + 0.97, L[k] + 2.47, 0.02, GLASS, 0.6, 1)
        s.draw(o, far)
        self.yard(o, K_[3], K_[4], 0, BAND)
        self.crest(o, K_[1], K_[2], ends=(False, True), domes=[])
        self.crest(o, K_[2], K_[3], domes=[2.77])
        self.crest(o, K_[3], (50.5, 27.05), ends=(True, False), domes=[])
        self.floor(o, Polygon([(EAST - 0.1, 21.20), K_[2], K_[3], (EAST - 0.1, 27.05)]), ROOF)

    def triple(self, f, o):
        """The three white keyholes of the tower's top room."""
        y0, neck, mid, k = 28.77, 31.22, 31.64, 0.977
        x = lambda p: affinity.scale(p, k, 1.0, origin=(0, 0))
        frame_ = x(rect(1.75, 8.70, 30.95, 33.17).union(rect(1.92, 8.50, 28.56, 31.0)))
        holes, rings = [], []
        t = np.radians(np.linspace(-35, 215, 15))
        for c in (3.15, 5.22, 7.29):
            arc = np.stack([c + 0.735 * np.cos(t), mid + 0.735 * np.sin(t) + 0.185 * np.maximum(np.sin(t), 0) ** 7], 1)
            h = Polygon([(c - 0.89, 30.95), (c - 0.89, y0), (c + 0.89, y0), (c + 0.89, 30.95), (c + 0.61, neck)] + [tuple(q) for q in arc] + [(c - 0.61, neck)])
            holes.append(x(h.buffer(0)))
            rings.append(x(h.buffer(0).buffer(0.255, quad_segs=3).intersection(rect(c - 1.0, c + 1.0, 31.3, 33.2))))
        hs = shapely.union_all(holes)
        lat = x(rect(2.09, 8.37, 31.3, 32.90)).difference(shapely.union_all(rings + holes))
        white = frame_.difference(lat).difference(hs)
        f.cut.append(hs.union(lat))
        plate(o, white, f.fr, -0.05, 0.05, 'Trim', WHITE)
        rim(o, hs, f.fr, -0.30, 0.05, 'Trim', lambda m, n: (WHITE, (0, 0, 0, 0)))
        face(o, lat, f.fr, -0.03, 1, 'Lattice', LATT, (0, 0, 0, 0))
        for c in (3.15, 5.22, 7.29):
            rail(o, f.fr, (c - 0.89) * k, (c + 0.89) * k, y0, 29.86, -0.12, posts=0, solid=True)
        slab(o, f.fr, 'Trim', 2.15, 7.91, 28.30, 28.36, 0.05, 0.13, SLAT, leave='lrw')
        face(self.far, frame_, f.fr, 0.04, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(self.far, hs.simplify(0.05), f.fr, 0.06, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))

    # -- wing B ---------------------------------------------------------------------------------------
    def wing_b(self):
        o, far = self.use('b')
        s0, t0, t1, tn = 4.70, 26.80, HIGH, 7.30               # where it comes out behind the stair block; its stair tower
        f = self.side(B(0, 0), B(t1, 0), 0, BAND, top=BAND + 0.4)
        f.p = rect(s0, t1, 0, BAND)
        for c in (7.37, 30.06):
            joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()), w=2.45)
            for k in (3, 4, 5, 6):
                self.window(f, o, c, k, hood_=True)
        for a, b in ((11.47, 15.53), (20.84, 24.84)):
            m = (a + b) / 2
            for c in (a, b):
                joined(f, o, far, c, L[1], L[2], self.n(), (self.broken(), self.broken()), w=2.45)
                for k in (3, 4):
                    self.window(f, o, c, k, hood_=k == 3)
                for k in (5, 6):
                    door(f, o, far, c, 1.80, L[k] + 0.02, L[k] + 2.63, self.n(), broken=self.broken())
            balcony(o, far, f.fr, m - 3.55, m + 3.55, L[5], 1.62, True, 4, (m,))
            boxbay(o, far, f.fr, m - 3.50, m + 3.50, L[6], self.n())
            slab(o, f.fr, 'Wall', m - 0.18, m + 0.18, L[1], L[5] - 0.62, 0, 0.05, f.col(), f.mk(), leave='wbt')
        f.draw(o, far)
        self.spot(o, f.fr, 33.75, 35.65)
        self.yard(o, B(t1, 0), B(END, 0), 0, 8.62)             # under the low end: the ground floor's street wall
        self.crest(o, B(s0, 0), B(t0, 0), ends=(False, True))
        # its stair tower, the front flush with the wall
        T = [B(t0, 0), B(t1, 0), B(t1, tn), B(t0, tn)]
        for i, h in ((0, BAND), (1, LOW - 1.0), (2, ROOF), (3, ROOF)):
            self.yard(o, T[i], T[(i + 1) % 4], h, 38.65, top=36.9)
            self.crest(o, T[i], T[(i + 1) % 4], 38.65, h=0.34)
        cornice(o, far, SITE, T, 36.65, 1.70, [(a, h * 1.55) for a, h in CORN], (0.72, 0.61, 0.44, 0.85))
        self.floor(o, Polygon(T), 38.5)
        self.floor(o, Polygon(T).buffer(1.70, join_style='mitre').difference(Polygon(T)), 38.02)
        self.low_end('b', 38.73, 43.68, HIGH)
        self.garden_front('b')
        # the high part's end, the roof, the pergola on the low one
        self.yard(o, B(t1, tn), B(t1, DEEP), L[6], BAND)
        self.crest(o, B(t1, tn), B(t1, DEEP))
        self.floor(o, self.high.difference(box(-9, -1, 36.3, 30)).difference(Polygon(T)).difference(box(36.3, -1, 43.5, 1.9)), ROOF)
        fr = SITE.frame((41.1, 66.5), (34.6, 66.5))
        y = L[6] + 2.05
        for x in (0.2, 6.3):
            for d in (0.0, -4.2):
                slab(o, fr, 'Trim', x - 0.13, x + 0.13, L[6], y, d - 0.13, d + 0.13, WHITE, leave='bt', solid=True)
        for d in (0.0, -4.2):
            slab(o, fr, 'Trim', 0, 6.5, y - 0.05, y + 0.25, d - 0.1, d + 0.1, WHITE)
        for i in range(17):
            slab(o, fr, 'Trim', i * 0.4, i * 0.4 + 0.1, y + 0.25, y + 0.43, -4.5, 0.35, SLAT)
        slab(far, fr, 'Trim', 0, 6.5, y - 0.05, y + 0.43, -4.4, 0.3, SLAT)

    # -- the garden's inner corner: two slanting walls, the bay with the great arch -------------------
    def bay(self):
        o, far = self.use('b')
        W, D0 = 6.69, 6.22                                     # how wide the bay is, how far its front stands from APEX
        LB, R = K(W / 2, D0), K(-W / 2, D0)
        mirror = lambda p: APEX - (p - APEX)[::-1]
        CB, CA = np.array(G('b', 9.26)), np.array(G('a', 9.26))
        FB = CB + 3.52 * np.array([-0.3827, -0.9239])          # the slanting walls leave the wings at an eighth of a turn
        FA = mirror(FB)
        for a, b, c in ((CB, FB, 2.10), (FA, CA, 1.42)):
            f = self.side(a, b, 8.60, L[6])
            for k in (3, 4, 5):
                self.window(f, o, c, k, 2.5)
            joined(f, o, far, c, L[1], L[2], self.n(), (0.0, self.broken()), w=2.45)
            f.draw(o, far)
        self.yard(o, FB, LB, 8.60, BAND)
        self.yard(o, R, FA, 8.60, BAND)
        f = self.side(LB, R, 8.60, BAND, top=BAND + 0.4)
        # the arch over the niche
        c, y, e = W / 2, 29.46, 0.40
        a = affinity.translate(affinity.scale(key(KEY_IN), 0.71, 0.80, origin=(0, 0)), c, y - 2.36 * 0.80).intersection(rect(0, W, y, 99))
        ring = a.buffer(0.42, join_style='mitre').difference(a).intersection(rect(0, W, y, 99))
        f.cut.append(rect(e, W - e, 8.0, y).union(a))
        f.draw(o, far)
        plate(o, ring, f.fr, -0.3, 0.08, 'Trim', WHITE, skip=lambda m, n: n[1] < -0.9)
        face(far, ring, f.fr, 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        for x, sg in ((e, 1), (W - e, -1)):                    # the white imposts and their consoles
            w = 0.96
            slab(o, f.fr, 'Trim', *sorted((x, x + sg * w)), 28.72, y, -0.32, 0.08, WHITE)
            p = Polygon([(0, 0), (w, 0), (w * 0.55, -0.45), (0.12, -0.80), (0, -0.80)])
            fl = Frame(f.fr.o + f.fr.s * x, f.fr.s * sg, UP, f.fr.n)
            plate(o, affinity.translate(p, 0, 28.72), fl, -0.32, 0.05, 'Trim', WHITE, back=True)
        # the niche's back wall and cheeks
        v, D1 = W / 2 - e, D0 - 1.70
        self.yard(o, K(v, D0), K(v, D1), 8.60, BAND - 1)
        self.yard(o, K(-v, D1), K(-v, D0), 8.60, BAND - 1)
        s = self.side(K(v, D1), K(-v, D1), 8.60, BAND - 1)
        for x in (v - 1.45, v + 1.45):
            for k in (2, 3, 4, 5):
                self.window(s, o, x, k, 2.28)
            door(s, o, far, x, 1.6, L[1] + 0.02, L[1] + 2.62, self.n())
        s.cut.append(rect(v - 2.65, v + 2.65, 28.92, 31.70))
        pane(o, s.fr, v, 5.30, 28.92, 31.70, -0.1, self.n(), 4, 2, 0.45, (0.45, 0.42, 0.36))
        pic(far, s.fr, v - 2.65, v + 2.65, 28.92, 31.7, 0.02, GLASS, 0.02, 4)
        s.draw(o, far)
        self.crest(o, LB, R, domes=[W / 2])
        self.crest(o, FB, LB, ends=(False, True), domes=[])
        self.crest(o, R, FA, ends=(True, False), domes=[])
        # the top floor set back behind terraces: one long slanting wall on both sides of the bay
        P, X = 3.62, 15.10                                     # how far out it stands, where it meets the ends of the garden fronts' top storeys
        for a, b, w, ends in ((K(X, P), K(W / 2, P), X - 6.78, (False, True)), (K(-W / 2, P), K(-X, P), 6.78 - W / 2, (True, False))):
            s = self.side(a, b, L[6], BAND)
            self.arched(s, o, w, 3.87, L[6] + 0.05, L[6] + 3.54, L[6] + 4.16, glass=False)
            t = (b - a) / np.linalg.norm(b - a)
            back = np.array([-t[1], t[0]])                      # into the house
            p0, p1 = a + t * (w - 2.2) + back * 0.32, a + t * (w + 2.2) + back * 0.32
            self.nook(o, [tuple(p0), tuple(p1), tuple(p1 + back * 3.0), tuple(p0 + back * 3.0)], 6, [(2, 2.2, 2.2)], h=4.30, skip=(0,))
            s.draw(o, far)
            self.crest(o, a, b, domes=[w + 1.2])
        ea, eb = np.array(G('a', 13.24)), np.array(G('b', 13.24))   # the ends of the top storeys
        for a, b in ((K(-X, P), ea), (eb, K(X, P))):
            self.yard(o, a, b, L[6], BAND)
            self.crest(o, a, b, domes=[])
        for p in ([ea, CA, FA, K(-W / 2, P), K(-X, P)], [eb, CB, FB, K(W / 2, P), K(X, P)]):
            self.floor(o, Polygon(p).buffer(0), L[6], kind=0)
        for a, b in ((ea, CA), (CA, FA), (CB, eb), (FB, CB)):
            fr = SITE.frame(b, a)
            w = float(np.linalg.norm(a - b))
            slab(o, fr, 'Trim', 0, w, L[6] - 0.36, L[6] + 0.06, -0.3, 0.12, WHITE)
            rail(o, fr, 0.15, w - 0.15, L[6] + 0.06, L[6] + 1.15, 0.0, solid=True)
            pic(far, fr, 0, w, L[6] - 0.10, L[6] + 1.1, 0.1, GRID)
            slab(far, fr, 'Trim', 0, w, L[6] - 0.36, L[6] - 0.10, -0.02, 0.1, WHITE, leave='w')
        for p in (CA, CB, FA, FB):
            fr = SITE.frame(p + DB * 0.1, p - DB * 0.1)
            slab(o, fr, 'Trim', -0.18, 0.38, L[6] - 0.36, L[6] + 1.22, -0.28, 0.28, WHITE, solid=True)
        self.floor(o, Polygon([LB, R, K(-W / 2, P - 0.1), K(W / 2, P - 0.1)]), ROOF)
        self.yard(o, K(-W / 2, P), R, ROOF, BAND)
        self.yard(o, LB, K(W / 2, P), ROOF, BAND)

    # -- the front's low parts: the podium with its terrace, the portico ---------------------------
    def front(self):
        o, far = self.use('f')
        a, b, v, H = -14.29, 14.34, -1.55, L[1]
        f = self.side((a, v), (b, v), -2.4, H)
        q = lambda U: U - a
        self.cafe(f, o, q, v)
        for u in (2.28, 7.68, 11.68):
            self.low_window(f, o, q(u), 1.45, 7.45, 1.92, ((1.45, 2.95, 'g'), (3.2, 4.1, 'l'), (4.45, 7.45, 'l')), 0.34)
        prism(o, f.fr, 'Trim', q(0.42), q(b), [(0, 7.88), (0.06, 7.88), (0.06, 7.97), (0.14, 8.02), (0.14, 8.12), (0, 8.16)][::-1], WHITE)
        f.band(4.05, 4.27, 0.04, q(-5.34), q(0.86))
        f.band(8.50, H, 0.06)
        f.band(-0.6, 0.9, 0.05, q(-5.24), q(b))
        f.draw(o, far)
        s = self.side((b, v), (b, 0), -1.4, H)
        s.band(8.50, H, 0.06)
        s.draw(o, far)
        self.yard(o, (a, SLIM[2]), (a, v), -2.4, H)
        self.yard(o, (SLIM[1], SLIM[2]), (a, SLIM[2]), -2.4, H)
        self.floor(o, Polygon([(a, v), (b, v), (b, 0), (0.33, 0), (0.33, 1.04), (-4.05, 1.04), (-4.05, 0), (-13.9, 0), (-13.9, SLIM[2]), (a, SLIM[2])]), H, kind=0)
        fr = SITE.frame((a, 0), (b, 0))
        posts = [q(u) for u in (-13.98, -9.24, -4.50, 0.24, 4.98, 9.72, 14.03)]
        pergola(o, far, fr, 0, q(b), H, 12.51, 0.0, -v, posts)
        for i in range(6):
            rail(o, fr, posts[i] + 0.31, posts[i + 1] - 0.31, H + 0.04, 9.92, -v - 0.31, solid=True)
            pic(far, fr, posts[i] + 0.31, posts[i + 1] - 0.31, 8.8, 9.92, -v - 0.28, GRID)
        for u in (-10.45, -5.55, 3.86, 9.30, 13.18):           # lattice screens between the rooms' terraces
            f2 = SITE.frame((u, v + 0.30), (u, 0.0))
            quad(o, f2, 'Lattice', 0, -v - 0.3, H + 0.02, 11.2, 0, LATT)
            slab(o, f2, 'Trim', 0, 0.07, H + 0.02, 11.25, -0.035, 0.035, LATT)
            slab(o, f2, 'Trim', 0, -v - 0.3, 11.18, 11.25, -0.035, 0.035, LATT, leave='lr')
        self.portico(o)

    def cafe(self, f, o, q, v0):
        """The way into the cafe: a wide arch between two narrow openings, steps up to it."""
        far = self.far
        c = -9.28
        mid = arch(q(c), 4.42, -0.02, 3.80, 5.20, n=14)
        lft, rgt = rect(q(-12.98), q(-11.90), -0.02, 3.72), rect(q(-6.66), q(-5.68), -0.02, 3.72)
        holes = mid.union(lft).union(rgt)
        white = arch(q(c), 5.22, -0.02, 3.80, 5.55, n=14).union(rect(q(-13.38), q(-5.29), -0.02, 4.27)).difference(holes)
        f.cut.append(holes)
        plate(o, white, f.fr, 0, 0.05, 'Trim', WHITE)
        rim(o, holes, f.fr, -0.45, 0.05, 'Trim', lambda m, n: (WHITE, (0, 0, 0, 0)), False, lambda m, n: n[1] > 0.9 and m[1] < 0.1)
        face(far, white, f.fr, 0.04, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(far, holes, f.fr, 0.05, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))
        # the lobby before its doors
        a, b, v = -13.36, -5.33, 3.0
        self.floor(o, rect(a, b, v0 - 0.05, v), 0.0, kind=0, far=False)
        self.ceiling(o, rect(a, b, v0, v), 5.6)
        s = self.side((a, v), (b, v), 0, 5.6)
        m = c - a
        s.cut.append(rect(m - 2.4, m + 2.4, 0, 4.1))
        pane(o, s.fr, m - 1.75, 1.3, 0, 4.1, -0.1, self.n(), 1, 2, 0.4, (0.2, 0.18, 0.15))
        pane(o, s.fr, m + 1.75, 1.3, 0, 4.1, -0.1, self.n(), 1, 2, 0.0, (0.2, 0.18, 0.15))
        pane(o, s.fr, m, 2.2, 3.0, 4.1, -0.1, self.n(), 2, 1, 0.0, (0.2, 0.18, 0.15))
        s.draw(o, None)
        self.side((a, v0), (a, v), 0, 5.6).draw(o, None)
        self.side((b, v), (b, v0), 0, 5.6).draw(o, None)
        # nine dark steps between low walls
        w = 4.70
        fr = SITE.frame((c - w / 2, v0), (c + w / 2, v0))
        n, h, t = 9, 1.80 / 9, 0.36
        for i in range(n):
            slab(o, fr, 'Trim', 0, w, -1.9, -i * h - 0.001, i * t, (i + 1) * t, (0.17, 0.155, 0.145, 0.6), leave='wblr')
        ramp = [fr.at([[0, 0]], 0)[0], fr.at([[w, 0]], 0)[0], fr.at([[w, -1.8]], n * t)[0], fr.at([[0, -1.8]], n * t)[0]]
        o.solid.append(np.array([ramp[0], ramp[1], ramp[2], ramp[0], ramp[2], ramp[3]]))
        for s in (-0.30, w):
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
        u0, u1, v0, v1 = 23.60, 33.00, -17.05, -3.90
        P = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
        y0, y1, top, T = -1.1, 8.75, 7.60, 1.05
        kx, ky = 0.947, 1.03                                   # the great arch in the metres of the kit's key
        f = self.side(P[0], P[1], y0, y1, thick=T)
        c = 4.67
        big = lambda p: affinity.translate(affinity.scale(p, kx, ky, origin=(0, 0)), c, -0.31)
        inn, out_ = big(key(KEY_IN)), big(key(KEY_OUT))
        hole = rect(0.73, 8.59, 1.01, top).union(out_).intersection(rect(0, 99, -0.6, top))
        f.cut.append(hole.union(rect(c - 2.68, c + 2.68, -1.2, 0)))
        f.through = f.cut[0]
        f.draw(o, far)
        self.shoe(o, f, hole, inn, out_, T, top)
        sign(o, far, f.fr, lettered('SHERATON', [(a * 0.35, b * 0.35) for a, b in NAME], 0.0, 0.52, SANS), c - 0.05, 7.93, 0.12)
        for i, (a, b) in enumerate(((P[1], P[2]), (P[3], P[0]), (P[2], P[3]))):
            s = self.side(a, b, y0, y1, thick=0.75)
            if i < 2:
                w = v1 - v0
                p, q = (1.09, w - 1.10) if i == 0 else (1.10, w - 1.09)
                m = (p + q) / 2
                hole = rect(p, q, 1.05, top + 0.1).union(rect(p + 0.55, q - 0.55, -2, 2))
                oa, ia = arch(m, q - p - 1.10, -2, 5.60, 7.05, n=14), arch(m, q - p - 2.16, -2, 5.50, 6.55, n=14)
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
        self.floor(o, Polygon(P), y1 - 0.15)
        self.ceiling(o, Polygon(P).buffer(-0.7), top + 0.12)

    def shoe(self, o, f, hole, inn, out_, T, top):
        """The portico's great arch: plaster between white lines, lattice in the corners."""
        far = self.far
        fr = f.fr
        ring = out_.difference(inn).intersection(rect(0, 99, -0.6, top))
        d1, d0 = -0.10, -T + 0.10
        for sg, d in ((1, d1), (-1, d0)):
            face(o, ring, fr, d, sg, 'Wall', f.col(), f.mk())
            for e in (inn.buffer(0.08, join_style='mitre').difference(inn), out_.difference(out_.buffer(-0.08, join_style='mitre')).difference(inn)):
                e = e.intersection(rect(0, 99, -0.30, top))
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

    # -- the garden's arcade ----------------------------------------------------------------------------
    U0, V0 = float(APEX[0] - OUT), float(APEX[1] + OUT)        # the faces of its two halves
    DOOR = [(25.69, 33.34), (21.31, 28.96), (22.02, V0), (U0, 32.63)]     # the block with the keyhole door at the bend
    PIERS_A = (13.80, 9.22, 4.68, 0.02, -4.57, -9.20, -13.75, -18.38)
    PIERS_B = (79.06, 73.35, 68.76, 64.12, 59.49, 54.94, 50.33, 45.72, 41.18)

    def garden(self):
        o, far = self.use('g')
        H, U0, V0 = L[1], self.U0, self.V0
        # wing A's half
        x = self.DOOR[2][0]
        g = self.side((x, V0), (WEST, V0), -2.8, H)
        q = lambda U: x - U
        self.arched(g, o, q(18.13), 7.67, 0.0, 4.80, 6.26, glass=False)
        for c, w in ((11.63, 3.32), (7.08, 3.26)):
            self.arched(g, o, q(c), w, 0.0, 5.00, 6.20, glass=True)
        self.arched(g, o, q(0.11), 7.92, 0.0, 4.85, 6.47, glass=True, bars=5)
        for c in (-6.84, -11.42):
            self.slots(g, o, q(c), True)
        for a, b in ((14.28, 13.30), (9.96, 8.72), (5.44, 4.08), (-3.86, WEST)):
            g.band(4.18, 4.40, 0.04, q(a), q(b))
            g.band(-0.3, 0.92, 0.05, q(a), q(b))
        g.draw(o, far)
        w = self.side((WEST, V0), (WEST, SLIM[3]), -2.8, H)
        for c in (21.54, 17.16):
            self.slots(w, o, V0 - c, False)
        w.band(4.18, 4.40, 0.04)
        w.band(-0.3, 0.92, 0.05)
        w.draw(o, far)
        fr = SITE.frame((x, APEX[1]), (WEST, APEX[1]))
        posts = [q(u) for u in self.PIERS_A]
        pergola(o, far, fr, posts[0] - 0.31, q(WEST), H, 12.50, 0.0, OUT, posts)
        self.rails(o, fr, posts, H, OUT - 0.31)
        u = float(APEX[0] - END)                               # round the west end; its last bay has no roof
        fw = SITE.frame((u, V0), (u, SLIM[3]))
        pw, d = [0.31, 5.38, 10.08], u - WEST
        pergola(o, far, fw, OUT - 0.1, pw[2] + 0.31, H, 12.50, 0.0, d, pw[1:])
        slab(o, fw, 'Trim', 0.2, OUT, 11.92, 12.30, d - 0.42, d - 0.20, WHITE)
        self.rails(o, fw, pw + [V0 - SLIM[3]], H, d - 0.31)
        # wing B's half and the terrace beyond its end
        y = self.DOOR[3][1]
        h = self.side((U0, NORTH), (U0, y), -2.8, H)
        q = lambda V: NORTH - V
        for a, b in ((69.50, 77.43), (60.29, 68.14), (51.06, 58.88), (41.92, 49.74), (32.68, 40.35)):
            self.arched(h, o, q((a + b) / 2), b - a, 0.0, 4.80, 6.30, glass=False)
        for a, b in ((NORTH, 77.43), (69.50, 68.14), (60.29, 58.88), (51.06, 49.74), (41.92, 40.35)):
            h.band(4.18, 4.40, 0.04, q(a), q(b))
            h.band(-0.3, 0.92, 0.05, q(a), q(b))
        slab(o, h.fr, 'Trim', q(59.1), q(50.8), 7.10, 7.22, 0, 1.1, WOOD, leave='w')
        for s in np.linspace(q(58.2), q(51.7), 5):
            bracket(o, h.fr, s, 7.10, 0.8, 0.36, 0.11, WOOD)
        h.draw(o, far)
        E, X = float(APEX[1] + END), 38.0                      # wing B's end, the terrace's far side
        e = self.side((X, NORTH), (U0, NORTH), -2.8, H)
        for c in (2.2, 8.9):
            self.arched(e, o, c, 3.80, 0.0, 4.90, 6.15, glass=False)
        e.band(4.18, 4.40, 0.04, 4.12, 6.98)
        e.band(-0.3, 0.92, 0.05, 4.12, 6.98)
        e.draw(o, far)
        i = self.side((X, E), (X, NORTH), -2.8, H)
        self.arched(i, o, 5.4, 5.2, 0.0, 4.8, 6.2, glass=False)
        i.draw(o, far)
        fr = SITE.frame((APEX[0], NORTH), (APEX[0], y))
        posts = [q(v) for v in self.PIERS_B]
        pergola(o, far, fr, 0, posts[-1] + 0.31, H, 12.50, 0.0, OUT, posts)
        self.rails(o, fr, posts, H, OUT - 0.31)
        fe = SITE.frame((X, E), (U0, E))
        pe, d = [0.31, 4.0, 7.7], NORTH - E
        pergola(o, far, fe, 0, X - APEX[0], H, 12.50, 0.0, d, pe[:2], pitch=0.42)
        self.rails(o, fe, pe + [X - U0 - 0.31], H, d - 0.31)
        self.rails(o, SITE.frame((X, E), (X, NORTH)), [0.0, d / 2, d - 0.31], H, -0.31)
        for s in (g, w, h, e, i):
            for k, leave in ((o, 'wlr'), (far, 'wlrt')):
                slab(k, s.fr, 'Trim', 0, s.L, H - 0.26, H, 0, 0.06, WHITE, leave=leave)
        # the terrace floor over all of it, into the bay's niche
        W, D0 = 6.69, 6.22
        a, c = np.array(G('a', 9.26)), np.array(G('b', 9.26))
        mirror = lambda p: APEX - (p - APEX)[::-1]
        r = c + 3.52 * np.array([-0.3827, -0.9239])
        house = Polygon([APEX, a, mirror(r), K(-W / 2, D0), K(W / 2, D0), r, c]).difference(Polygon([K(-2.95, 9), K(-2.95, 4.52), K(2.95, 4.52), K(2.95, 9)]))
        deck_ = shapely.union_all([box(WEST, SLIM[3], u, V0), box(WEST, APEX[1], APEX[0], V0), box(U0, APEX[1], APEX[0], NORTH), box(U0, E, X, NORTH), Polygon(self.DOOR + [(APEX[0], V0)]).convex_hull.intersection(box(0, V0 - 0.01, U0 + 0.01, 99)).union(Polygon(self.DOOR))])
        for p in polys(deck_.buffer(0.001).difference(house)):
            self.floor(o, p, H, kind=0)
        self.inner_arcade(o)
        self.portal(o)
        self.outer_terrace(o)

    def rails(self, o, fr, posts, H, d):
        for a, b in zip(posts[:-1], posts[1:]):
            rail(o, fr, a + 0.31, b - 0.31, H + 0.04, H + 1.16, d, solid=True)
            pic(self.far, fr, a + 0.31, b - 0.31, H, H + 1.12, d + 0.03, GRID)

    def slots(self, sd, o, s, hood_):
        """The narrow windows of the back rooms: glass and lattice, two rows."""
        w = 1.16
        for y0, y1, kind in ((5.45, 6.94, 'g'), (4.50, 5.40, 'l'), (3.05, 4.16, 'l'), (1.75, 3.0, 'g'), (0.35, 1.70, 'l')):
            if kind == 'g':
                sd.cut.append(rect(s - w / 2, s + w / 2, y0, y1))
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
        """Behind the arches: the covered terraces, the glass fronts of the restaurants, which meet at APEX."""
        U0, V0, H = self.U0, self.V0, 7.6
        x, y, E, W = float(APEX[0]), float(APEX[1]), float(APEX[1] + END), 14.0
        for p in (shapely.union_all([box(W, y, x, V0), box(U0, y, x, NORTH), box(U0, E, 38.0, NORTH), Polygon(self.DOOR)]).buffer(0.001),):
            p = p.simplify(0.01)
            self.floor(o, p, 0.0, kind=0, sandy=0.5, far=False)
            self.ceiling(o, p, H, (0.55, 0.44, 0.33))
        b = self.side((x, E), (x, y), 0, H)
        a = self.side((x, y), (W, y), 0, H)
        for sd, s, open_ in ((b, END - 41.85, False), (b, END - 32.6, True), (b, END - 23.45, False), (b, END - 14.15, False), (b, END - 5.0, False), (a, 5.0, False), (a, 14.15, False)):
            if open_:                                          # its middle door stands open
                self.arched(sd, o, s, 5.6, 0.0, 4.4, 5.7, glass=False)
                for k, q in ((-1.75, 0.6), (1.75, 0.2)):
                    pane(o, sd.fr, s + k, 1.3, 0, 4.2, -0.2, self.n(), 1, 2, q, (0.2, 0.18, 0.15))
            else:
                self.arched(sd, o, s, 6.4, 0.0, 4.4, 5.8, glass=True, bars=5)
        for sd in (b, a, self.side((W, y), (W, V0), 0, H), self.side((38.0, E), (x, E), 0, H)):
            sd.draw(o, None)
        # arches across the terrace at every pier, with a lantern on both sides
        w = OUT - 0.3
        p = rect(0, w, 0, H).difference(arch(w / 2, w - 1.5, -0.1, 4.6, 6.2))
        col = (*OCHRE, 0.2), (OUTER, 80, 40, 0)
        for v in (41.13, 50.40, 59.58, 68.82):
            for fr in (SITE.frame((U0 + 0.3, v - 0.28), (x, v - 0.28)), SITE.frame((x, v + 0.28), (U0 + 0.3, v + 0.28))):
                face(o, p, fr, 0, 1, 'Wall', *col)
                rim(o, p, fr, -0.28, 0, 'Wall', lambda m, n: col, False, lambda m, n: abs(m[0]) < 0.01 or abs(m[0] - w) < 0.01 or m[1] > H - 0.1 or m[1] < 0.01)
                for s in (0.38, w - 0.38):
                    slab(o, fr, 'Trim', s - 0.09, s + 0.09, 2.35, 2.75, 0.04, 0.20, DARK, leave='')

    def portal(self, o):
        """The keyhole door at the bend of the arcade."""
        far = self.far
        a, b, c, d = self.DOOR
        T = 9.62
        f = self.side(a, b, -2.8, T)
        m = f.L / 2
        pn = rect(m - 2.57, m + 2.57, -0.1, 7.70)
        k = affinity.translate(affinity.scale(key(KEY_IN), 0.85, 1.01, origin=(0, 0)), m, 0.0).union(rect(m - 2.13, m + 2.13, -0.1, 2.0))
        f.cut.append(k)
        f.draw(o, far)
        ring = pn.difference(k)
        plate(o, ring, f.fr, 0, 0.09, 'Trim', WHITE)
        rim(o, k, f.fr, -0.9, 0.09, 'Trim', lambda x, n: (WHITE, (0, 0, 0, 0)), False, lambda x, n: x[1] < 0)
        face(far, ring.simplify(0.05), f.fr, 0.05, 1, 'Trim', WHITE, (0, 0, 0, 0))
        face(far, k.simplify(0.05), f.fr, 0.05, 1, 'Trim', (0.12, 0.10, 0.09, 0.6), (0, 0, 0, 0))
        self.crest(o, a, b, T, h=0.36, domes=[m])
        self.yard(o, b, c, -2.8, T)
        self.crest(o, b, c, T, ends=(True, False), domes=[], k=0.6)
        self.yard(o, d, a, -2.8, T)
        self.crest(o, d, a, T, ends=(False, True), domes=[], k=0.6)
        # the low parapets on both sides of it, up to the first piers
        for p, q in ((c, (self.PIERS_A[0] + 0.31, self.V0)), ((self.U0, self.PIERS_B[-1] - 0.31), d)):
            s = SITE.frame(p, q)
            w = float(np.hypot(q[0] - p[0], q[1] - p[1]))
            for k in (o, far):
                slab(k, s, 'Wall', 0, w, 8.76, T, -0.22, 0.0, (*OCHRE, 0.25), (OUTER, 80, 0, 0), leave='b')
            slab(o, s, 'Trim', 0, w, T - 0.07, T + 0.04, -0.26, 0.05, WHITE)

    def outer_terrace(self, o):
        """The first floor's terrace round wing B's outer corner."""
        far, H = self.far, L[1]
        s0, s1, n0, n1 = 34.30, 51.15, -1.60, EAST - 38.0
        f = self.side(B(s0, n0), B(s1, n0), -1.2, H)
        f.band(8.5, H, 0.06)
        f.draw(o, far)
        for a, b in (((s0, 0), (s0, n0)), ((s1, n0), (s1, n1))):
            s = self.side(B(*a), B(*b), -1.2, H)
            s.band(8.5, H, 0.06)
            s.draw(o, far)
        self.floor(o, Polygon([B(s0, n0), B(s1, n0), B(s1, n1), B(END, n1), B(END, 0), B(s0, 0)]), H, kind=0)
        fr = SITE.frame(B(s0, 0), B(s1, 0))
        posts = [0.31, 5.75, 11.15, 16.54]
        pergola(o, far, fr, 0, s1 - s0, H, 12.45, 0.0, -n0, posts[1:])
        slab(o, fr, 'Trim', 0, 0.62, H, H + 1.16, -n0 - 0.62, -n0, WHITE, leave='b', solid=True)
        self.rails(o, fr, posts, H, -n0 - 0.31)
        self.rails(o, SITE.frame(B(s1, n0), B(s1, n1)), [0.31, 6.2, 12.1, 17.94], H, -0.31)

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
                    C[(q[:, 1] > 13.3) & (q[:, 0] < 43.0), :3] = PALELATT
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

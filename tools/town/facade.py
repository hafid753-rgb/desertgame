"""How a house of the larger town is dressed. tools/ruins/house.py puts up its
walls, tools/town/study.py says what it wears; here that is drawn: paint,
mouldings, frames, doors, gates, pierced blocks, the roof's edge, a porch or
an arcade, shops, the wall round the yard. With as few triangles as that
takes: what has relief only to the fingertips (panels, bars, louvres, tiles)
lies on one sheet shared by all houses (tools/town/fronts.py).

Surfaces beside those of the ruins (tools/ruins/shape.py): UV = metres in the
thing on the sheet, CUSTOM0.r = its number there
  Front    doors, gates, shutters, tiles: COLOR the paint; CUSTOM0 = thing, house, open to the sky
  Grille   what one can look through: frames with panes, grilles, pierced blocks, rails; COLOR.a how much of the glass is left
  Glass    a window with a room behind it that is not there: COLOR the grille's paint, a the frame's; CUSTOM0 = frame, number, width / 4 m, grille (255 none)
  Tile     clay roof tiles (tools/town/parts.py)
On a wall's face F: s along it, y up from the house's floor, d out of it."""
import json
import math
import os

import numpy as np
from shapely import affinity
from shapely.geometry import Polygon, box

from house import CLEAR, SLAB, STOREY, TE, House, Wall, rgb
from shape import UP, Frame, bar, cuboid, face, fallen_blocks, field, noise2, rim
from tone import tone

here = os.path.dirname(os.path.abspath(__file__))
SHEET = json.load(open(os.path.join(here, '../../game/shooter/town/fronts/fronts.json')))
NO = {q[0]: i for i, q in enumerate(SHEET)}
SIZE = {q[0]: (q[5], q[6]) for q in SHEET}
THROUGH = ('window', 'grille', 'vent', 'spears', 'rail', 'meter')
CONCRETE = tuple(float(c) for c in tone('a8a296'))
PLAIN = 'dcd5c6'                                           # what a house with a pattern wears below and round its yard
GROUND = -0.20                                             # the plot below the ground floor
WRECK = 0.55                                               # a ruin with so much damage has lost its porch and its gate too
FRAMES = dict(white=(rgb('e4e1d8'), 0.0), bronze=(rgb('54402f'), 0.33), alu=(rgb('a9aba6'), 0.66), iron=(None, 1.0))
SIGNS = ['a8503c', '3f7a5a', '3d6a94', 'c9a040', 'd8d2c2', '5a4a86', 'b8743a']


def steel(h):
    """A colour for what is drawn with the props' own iron: its shader takes the tint for one not yet made linear, the writer has made it so."""
    return rgb(h) ** (1 / 2.2)


def round_top(s, w, y0, spring, top, n=8):
    """An opening with a round head: w wide round s, upright to `spring`, its crown at `top`."""
    h, r = w / 2, top - spring
    R = (h * h + r * r) / (2 * r)
    a = math.asin(min(h / R, 1.0)) if r <= h else math.pi / 2
    t = np.linspace(-a, a, n + 1)
    P = np.stack([s + R * np.sin(t), top - R + R * np.cos(t)], 1)
    P[0], P[-1] = (s - h, spring), (s + h, spring)
    return Polygon(np.vstack([[s - h, y0], P, [s + h, y0]])).buffer(0)


def show(out, name, F, s0, s1, y0, y1, d, col, side=1, part=None, flip=False, gid=0.0, sky=1.0, left=1.0, solid=False):
    """A thing of the sheet flat on F, seen from outside (side 1) or from behind (-1). Its own left edge lies at s0
    (flip: at s1). part: how much of it shows, in its own metres (x0, x1, y0, y1); left: of its glass."""
    w, h = SIZE[name]
    x0, x1, v0, v1 = part or (0.0, w, 0.0, h)
    if flip:
        x0, x1 = x1, x0
    out.add('Grille' if name.split('_')[0] in THROUGH else 'Front', F.at([[s0, y0], [s1, y0], [s1, y1], [s0, y1]], d), F.n * side, [[0, 1, 2], [0, 2, 3]],
            [[x0, v0], [x1, v0], [x1, v1], [x0, v1]], (*col, left), (NO[name], gid * 255, sky * 255, 0), F.s * (1 if x1 > x0 else -1), None, solid)


def leaf(out, name, o, s, n, w, h, col, t=0.04, gid=0.0, sky=(1.0, 0.8), part=None, solid=True, edges=True):
    """A leaf hinged at o (its foot there), w wide along s, its front looking along n: both faces and the edges."""
    F = Frame(o, s, UP, n)
    show(out, name, F, 0, w, 0, h, t / 2, col, 1, part, False, gid, sky[0], solid=solid)
    show(out, name, F, 0, w, 0, h, -t / 2, col, -1, part, False, gid, sky[1])
    if edges:
        tw, th = SIZE[name]
        for a, x, sg in ((0.0, 0.01, -1), (w, tw - 0.05, 1)):
            P = np.vstack([F.at([[a, 0]], -t / 2), F.at([[a, 0]], t / 2), F.at([[a, h]], t / 2), F.at([[a, h]], -t / 2)])
            out.add('Front', P, F.s * sg, [[0, 1, 2], [0, 2, 3]], [[x, 0], [x + t, 0], [x + t, th], [x, th]], (*col, 1), (NO[name], gid * 255, sky[0] * 255, 0), F.n)
        P = np.vstack([F.at([[0, h], [w, h]], -t / 2), F.at([[w, h], [0, h]], t / 2)])
        out.add('Front', P, UP, [[0, 1, 2], [0, 2, 3]], [[0, th - 0.05], [tw, th - 0.05], [tw, th - 0.05 + t], [0, th - 0.05 + t]], (*col, 1), (NO[name], gid * 255, sky[0] * 255, 0), F.s)


class Facade(House):
    state, shell, bare = 'open', False, False                # shell: cannot be entered; bare: only its shape, for the distance
    wreck, kept = None, None                                  # a ruin through and through (None: every ruin is); its coat is still whole (None: but for a ruin's)
    walled, shops = False, False
    front = 'step'
    trees = True                                              # may a tree stand in the yard
    cloths = [(0.74, 0.71, 0.63), (0.40, 0.12, 0.11), (0.22, 0.34, 0.44), (0.60, 0.46, 0.24)]      # curtains: tools/ruins/furnish.py

    # --- what it wears --------------------------------------------------------------------------------------
    def put_on(self, wear):
        self.wear = wear
        if self.wreck is None:
            self.wreck = self.state == 'ruin'
        self.finish = 20 if (self.state != 'ruin' if self.kept is None else self.kept) else 0
        self.coat = wear['coat'] if wear['coat'] >= 30 else min(wear['coat'], self.finish)
        self.room_coat = self.finish
        self.trim = tone(wear['trim'])
        self.iron = tone(wear['iron'], 0.6)

    def colours(self):
        """(House draws lots for these of its own.)"""
        self.paint = tone(self.wear['paint'])
        self.low = tone(PLAIN) if self.wear['coat'] == 40 else self.paint       # the wall round the yard, what stands before the house
        self.block = bool(self.wear['raw'])
        self.burnt = self.state == 'ruin' and self.seed % (2 if self.wreck else 5) == 0

    def side(self, w):
        """A wall's outer face: s along it, y up from the house's floor, d out of it."""
        fr = self.frame(w)
        e = w.ext if abs(w.ext) == 1 else 1
        return Frame(fr.o + fr.n * (e * w.t / 2) - UP * w.y, fr.s, UP, fr.n * e)

    def _seen(self, w):
        """Is there room before this side of the house, or does the neighbour's wall stand there?"""
        if not hasattr(self, '_open'):
            self._open = {}
        k = (w.ax, w.ext)
        if k not in self._open:
            fr = self.frame(w)
            p = fr.at([[w.s0 + (w.s1 - w.s0) * (i + 0.5) / 5, 0.0] for i in range(5)], w.ext * (w.t / 2 + 0.35))
            self._open[k] = any(self.clear(q[0], q[2]) for q in p)
        return self._open[k]

    # --- the simplest pieces ------------------------------------------------------------------------------
    def plate(self, F, p, d0, d1, col, coat=None, tall=0.4, skip=None, back=False, name='Wall', solid=False, edge=None, dim=0):
        """A flat shape on a face, d0 (hidden) to d1 out."""
        m = (self.finish if coat is None else coat, self.id * 255, dim, 0)
        c = (*col, tall)
        face(self.out, p, F, d1, 1, name, c, m, (0, 0.2), None, solid)
        if back:
            face(self.out, p, F, d0, -1, name, c, m, (0, 0.2), None, solid)
        rim(self.out, p, F, d0, d1, name, lambda a, n: (c if edge is None else (*edge, tall), m), solid, skip)

    def strip(self, F, s0, s1, y0, y1, d, col, leave='', d0=0.0, coat=None, back=False, solid=False, dim=0, tall=0.4):
        """A box on a face; leave: ends that are not drawn (l r b t: at s0, at s1, below, on top)."""
        way = dict(l=(-1, 0), r=(1, 0), b=(0, -1), t=(0, 1))
        if d0 >= 0 and d <= 0.09 or back and d <= 0.06 and y1 - y0 < 0.12:      # (seen from afar its lower face is a row of dark dashes; the wall goes on behind it)
            leave += 'b'
        self.plate(F, box(s0, y0, s1, y1), d0, d, col, coat, tall, lambda a, n: any(n[0] * way[k][0] + n[1] * way[k][1] > 0.9 for k in leave), back, 'Wall', solid, None, dim)

    def flat(self, name, P, n, UV, col, mark, tan, solid=False):
        self.out.add(name, P, n, [[0, 1, 2], [0, 2, 3]], UV, col, mark, tan, None, solid)

    def around(self, u0, v0, u1, v1, prof, col, sides=(1, 1, 1, 1), coat=None, name='Wall'):
        """A moulding round a box in plan (sides: front, right, behind, left), its corners mitred.
        prof: points (out of the wall, height) from below to the top."""
        c = [np.array(q, float) for q in ((u0, v0), (u1, v0), (u1, v1), (u0, v1))]
        t = [(c[(i + 1) % 4] - c[i]) / max(np.linalg.norm(c[(i + 1) % 4] - c[i]), 1e-6) for i in range(4)]
        n = [np.array([q[1], -q[0]]) for q in t]
        for i in range(4):
            if not sides[i]:
                continue
            a, b = c[i], c[(i + 1) % 4]
            wa, wb = n[i] + (-t[i] if sides[i - 1] else 0), n[i] + (t[i] if sides[(i + 1) % 4] else 0)
            s3, n3 = self.dir(*t[i]), self.dir(*n[i])
            L, run = np.linalg.norm(b - a), 0.0
            for (d0, y0), (d1, y1) in zip(prof[:-1], prof[1:]):
                e = np.array([d1 - d0, y1 - y0], float)
                h = np.linalg.norm(e)
                N = n3 * e[1] / h - UP * e[0] / h
                q = [a + wa * d0, b + wb * d0, b + wb * d1, a + wa * d1]
                P = [self.at(q[0][0], y0, q[0][1]), self.at(q[1][0], y0, q[1][1]), self.at(q[2][0], y1, q[2][1]), self.at(q[3][0], y1, q[3][1])]
                if name == 'Tile':
                    UV = [[0, run + h], [L, run + h], [L, run], [0, run]]
                else:
                    UV = [[0, y0 + 0.2 + run * (e[1] == 0)], [L, y0 + 0.2 + run * (e[1] == 0)], [L, y1 + 0.2 + (run + h) * (e[1] == 0)], [0, y1 + 0.2 + (run + h) * (e[1] == 0)]]
                self.flat(name, P, N, UV, (*col, 0.4), (0 if name == 'Tile' else (self.finish if coat is None else coat), self.id * 255, 64 if e[0] > 0.12 and abs(e[1]) < 0.02 else 0, 0), s3)
                run += h

    def slab(self, p, y, thick, col=None, top=200, under=64, solid=True):
        """A roof or a floor of its own: y its top."""
        col = (*(self.trim if col is None else col), 0.4)
        fr, gid = self.ground(y), self.id * 255
        coat = 128 if col[:3] == CONCRETE else self.finish
        face(self.out, p, fr, 0.0, 1, 'Floor', (1, 1, 1, 0.45), (top, gid, 0, 0))
        if under is not None:
            face(self.out, p, fr, -thick, -1, 'Wall', col, (coat, gid, under, 0), (1.3, 2.7))
        for q in (p.geoms if hasattr(p, 'geoms') else [p]):
            c = np.asarray(q.exterior.coords)
            if not q.exterior.is_ccw:
                c = c[::-1]
            for a, b in zip(c[:-1], c[1:]):
                L = np.linalg.norm(b - a)
                if L < 1e-3 or max(abs(a[1]), abs(b[1])) < 0.02 and thick < 0.3:      # (against the house)
                    continue
                n = np.array([(b - a)[1], -(b - a)[0]]) / L
                P = [self.at(a[0], y - thick, a[1]), self.at(b[0], y - thick, b[1]), self.at(b[0], y, b[1]), self.at(a[0], y, a[1])]
                self.flat('Wall', P, self.dir(*n), [[0, y - thick + 0.2], [L, y - thick + 0.2], [L, y + 0.2], [0, y + 0.2]], col, (coat, gid, 0, 0), self.dir(*((b - a) / L)))

    def _gaps(self, w, high):
        """Where a wall is broken below a height, as (middle, half its width)."""
        c = getattr(w, 'cutter', None)
        c = None if c is None or c.is_empty else c.intersection(box(w.s0, 0, w.s1, high))
        return [] if c is None else [((q.bounds[0] + q.bounds[2]) / 2, (q.bounds[2] - q.bounds[0]) / 2 + 0.05) for q in (c.geoms if hasattr(c, 'geoms') else [c]) if not q.is_empty]

    def _stands(self, w, s0, s1, y0, y1):
        """Has nothing fallen out of the wall there? (y above the wall's own foot)"""
        c = getattr(w, 'cutter', None)
        return c is None or c.is_empty or not c.intersects(box(s0, y0, s1, y1))

    # --- the openings -----------------------------------------------------------------------------------------
    def _shape_openings(self):
        """After the plain openings are made: round heads, pairs of narrow windows."""
        a = self.wear
        for w in [w for w in self.walls if w.ext]:
            if a['window'] != 'arch' or not (w is self.walls[0] or w.ax == 'u' and w.ext < 0):
                continue
            new = []
            for q in w.holes:
                if q['kind'] != 'window' or q['w'] < 1.0:
                    new.append(q)
                    continue
                pair = self.seed % 3 == 0 and all(p is q or abs(p['s'] - q['s']) > 1.25 + p['w'] / 2 for p in w.holes) and q['s'] - 1.15 > w.s0 and q['s'] + 1.15 < w.s1
                for s, ww in ((q['s'] - 0.56, 0.80), (q['s'] + 0.56, 0.80)) if pair else ((q['s'], q['w']),):
                    h = 1.62 if pair else q['h'] + 0.18
                    p = dict(q, s=s, w=ww, y=q['y'] - (0.05 if pair else 0.0), h=h, round=ww * (0.5 if pair else 0.32))
                    p['cut'] = round_top(s, ww, p['y'], p['y'] + h - p['round'], p['y'] + h)
                    new.append(p)
            w.holes = new

    def _vents(self, w, s0, s1, y, bay=3.0, gap=0.30):
        """A row of pierced blocks (40 cm each) in a wall, a pillar every `bay` metres."""
        L = s1 - s0
        if L < 0.75:
            return
        n = max(1, round(L / bay))
        k = int((L / n - gap) / 0.40 + 1e-6)
        for i in range(n if k > 0 else 0):
            w.holes.append(dict(kind='vent', s=s0 + L * (i + 0.5) / n, w=k * 0.40, y=y, h=0.40, n=k))

    def _roof_edge(self):
        """How high the parapet is, and what is pierced in it."""
        t = self.wear['top']
        self.parapet = dict(rail=0.32, bars=0.20, tiles=0.62, crest=0.75).get(t, 0.92)
        if min(self.W, self.D) < 5.6:
            self.parapet = min(self.parapet, 0.5)
        for w in self.rails:
            w.h = self.parapet
        if t == 'vents' and self.parapet > 0.9:
            f, _, l, r = self.rails
            self._vents(f, f.s0 + 0.15, f.s1 - 0.15, 0.36)
            for w in (l, r):
                self._vents(w, w.s0 + 0.1, w.s1 - 0.3, 0.36)

    def _unseen(self, w, mid, n2):
        """Edges of a wall that nothing looks at: its foot, and its top under a whole slab."""
        if n2[1] < -0.9 and mid[1] < 0.02:
            return True
        whole = getattr(w, 'cutter', None) is None or w.cutter.is_empty
        inner = w not in self.rails and w not in self.hut
        if whole and inner and n2[1] > 0.9 and mid[1] > w.h - 0.01:
            return True
        return whole and inner and w.ax == 'v' and abs(n2[0]) > 0.9 and (abs(mid[0] - w.s0) < 0.01 or abs(mid[0] - w.s1) < 0.01)

    def _edge(self, w, mid, n2):
        """A wall's ends and its top lie as open as its face and wear what it wears."""
        c, m = super()._edge(w, mid, n2)
        if w.ext and (abs(n2[0]) > 0.9 and min(abs(mid[0] - w.s0), abs(mid[0] - w.s1)) < 0.01 or n2[1] > 0.9 and mid[1] > w.h - 0.01):
            return self._paint_of(w, w.ext if abs(w.ext) == 1 else 1)[0], (self.coat_of(w), m[1], 0, 0)
        return c, (self.finish if not self.block else 255, m[1], m[2], 0)

    def _paint_of(self, w, side):
        c, k = super()._paint_of(w, side)
        if self.shops and k == 0 and w is self.walls[0]:
            return (*tone(self.wear['shop']), c[3]), 0
        if self.coat == 40 and k == 0 and w.lev == 0 and self.floors > 1:                # (the lattice is on the upper floors)
            return (*tone(PLAIN), c[3]), 0
        return c, k

    def coat_of(self, w):
        """Which coat a wall wears: a painted lattice only upstairs."""
        if self.block:
            return 255
        return 20 if self.coat == 40 and (w.lev == 0 and self.floors > 1 or w.lev == 9) else self.coat

    def _wall(self, w, p):
        if not self.shell or w in self.rails or w in self.hut or p.is_empty:
            return super()._wall(w, p)
        # nobody goes in: the outer face, and the openings as deep as their panes stand
        F, gid = self.side(w), self.id * 255
        c, _ = self._paint_of(w, w.ext)
        m = (self.coat_of(w), gid, 0, 0)
        run = 0.8 * round(w.c * 3.1 / 0.8) + 0.2
        q = affinity.translate(p, 0, w.y)
        face(self.out, q, F, 0.0, 1, 'Wall', c, m, (run, 0.2), None, True)
        lo, hi = w.s0 + 0.01, w.s1 - 0.01
        rim(self.out, q, F, -0.12, 0.0, 'Wall', lambda a, n: ((*c[:3], 0.5), (0, gid, 64, 0)), False,
            lambda a, n: a[1] < w.y + 0.02 and n[1] < -0.9 or a[1] > w.y + w.h - 0.01 and n[1] > 0.9 or not lo < a[0] < hi)
        if w.ax == 'u':                                          # (its ends stand at the corners)
            for s, sg in ((w.s0, -1), (w.s1, 1)):
                P = np.vstack([F.at([[s, w.y]], -w.t), F.at([[s, w.y]], 0), F.at([[s, w.y + w.h]], 0), F.at([[s, w.y + w.h]], -w.t)])
                self.flat('Wall', P, F.s * sg, [[-w.t, w.y + 0.2], [0, w.y + 0.2], [0, w.y + w.h + 0.2], [-w.t, w.y + w.h + 0.2]], c, m, F.n, True)
        for q in w.holes:
            self._fill(w, self.frame(w), q, w.cutter)

    def _slabs(self, slabs, well):
        if not self.shell:
            return super()._slabs(slabs, well)
        gid = self.id * 255
        for lev in range(self.floors + 1):
            y = lev * STOREY
            fr = self.ground(y)
            if lev == self.floors:
                face(self.out, box(0, 0, self.W, self.D), fr, 0.0, 1, 'Floor', (1, 1, 1, min(1.0, self.sandy + 0.35)), (200, gid, 0, 0), (0, 0), None, True)
            thick = SLAB if lev else 0.45
            self.around(0, 0, self.W, self.D, [(0.0, y - thick), (0.0, y)], CONCRETE if self.block or not lev else self.paint, coat=128 if self.block or not lev else self.coat)

    # --- what fills them -----------------------------------------------------------------------------------------
    def _fill(self, w, fr, q, near):
        k = q['kind']
        if k == 'window':
            return self._window(w, q, near)
        if k == 'vent':
            return self._vent(w, q, near)
        if k == 'shop':
            return self._shop(w, q)
        if k in ('entry', 'gap') and self.shell:
            return self._shut_door(w, q)
        super()._fill(w, fr, q, near)
        if k == 'entry' and w.ext:
            a = self.wear
            main = w is self.walls[0]
            up = w.lev > 0
            name = 'door_' + (a['door'] if main else ('glass' if up and a['family'] not in ('terracotta', 'cement', 'blocks') else ('louvre' if up else 'sheet')))
            col = tone(a['doorpaint'], 0.6) if main or up else self.iron
            if name == 'door_glass':
                col = FRAMES[a['frame']][0] if a['frame'] != 'iron' else rgb('a9aba6')
            self.doors[-1].update(thing=NO[name], paint=[round(float(c), 3) for c in col])

    def _things_of(self, q):
        """A window's frame, its paint, what stands before it."""
        a = self.wear
        f, code = FRAMES[a['frame']]
        size = 'small' if q['w'] < 0.7 else ('tall' if q['w'] < 1.0 else '')
        pane = 'window_' + (size or ('wood' if a['frame'] == 'iron' or a['family'] in ('terracotta', 'lattice') else 'slide'))
        return pane, self.iron if f is None else f, code, 'grille_' + (size or a['grille'])

    def _window(self, w, q, near):
        r, a = self.rng, self.wear
        u = r.random(4)                                          # (the same lots whatever comes of it)
        s, y, ww, hh = q['s'], w.y + q['y'], q['w'], q['h']
        q['hit'] = hit = near.intersects(box(s - ww / 2 - 0.12, q['y'] - 0.12, s + ww / 2 + 0.12, q['y'] + hh + 0.12))
        if hit:
            return
        F, out, gid = self.side(w), self.out, self.id
        pane, frame, code, bars = self._things_of(q)
        q['bars'] = barred = u[0] < (0.88 if w.lev == 0 else 0.45) * (0.6 if self.wreck else 1.0)
        no = (s * 0.37 + y * 0.71 + self.id + F.o[0] * 0.13 + F.o[1] * 0.29) % 1.0
        x0, x1 = s - ww / 2, s + ww / 2
        shut = self._shutters(w, q, F, u[1], u[2]) if a['shutters'] != 'none' and 0.95 < ww < 1.8 and 'cut' not in q else 0
        if self.raw_window(u[3]):                                # an unfinished house: boards, or nothing
            if not self.shell and not barred:
                return
        tw, th = SIZE[pane]
        if shut == 2:                                            # closed: nothing is seen of the window from outside
            return
        if self.shell:
            d = -0.045 if barred else -0.10
            self.flat('Glass', F.at([[x0, y], [x1, y], [x1, y + hh], [x0, y + hh]], d), F.n, [[0, 0], [tw, 0], [tw, th], [0, th]], (*self.iron, code),
                      (NO[pane], no * 255, ww / 4 * 255, NO[bars] if barred else 255), F.s, True)
            return
        left = 1.0 if u[1] > (0.72 if self.wreck else 0.24 if self.state != 'ruin' else 0.50) else 0.15 + 0.6 * u[2]
        S = lambda name, d, col, side, sky, left=1.0: show(out, name, F, x0, x1, y, y + hh, d, col, side, None, False, no, sky, left)
        # (from outside the pane first, from inside the grille: the order they are drawn in)
        if not self.wear['raw']:
            S(pane, -0.115, frame, 1, 0.75, left)
        if barred:
            S(bars, -0.045, self.iron, 1, 0.9)
            S(bars, -0.050, self.iron, -1, 0.40)
        if not self.wear['raw']:
            S(pane, -0.120, frame, -1, 0.30, left)
        d = -0.05 if barred else -0.115
        if barred or left > 0.5 and not self.wear['raw']:
            A, B = F.at([[x0, y], [x1, y]], d)
            V = UP * hh
            out.solid.append(np.array([A, B, B + V, A, B + V, A + V]))

    def raw_window(self, u):
        return bool(self.wear['raw'])

    def _shutters(self, w, q, F, u, v):
        """Two leaves: 0 none hung, 1 open against the wall, 2 closed."""
        a, s, y, ww, hh = self.wear, q['s'], w.y + q['y'], q['w'], q['h']
        name, col, h2 = 'shutter_' + a['shutters'], tone(a['wood'], 0.6), ww / 2
        room = s - ww - 0.05 > w.s0 and s + ww + 0.05 < w.s1 and all(p is q or abs(p['s'] - s) > ww + p['w'] / 2 + 0.05 for p in w.holes)
        gid = (self.id + s * 0.31) % 1.0
        if u < 0.42 or not room:
            if u > 0.75:
                return 0
            for sg in (-1, 1):
                n = F.n
                o = F.at([[s + sg * h2, y]], -0.02)[0]
                leaf(self.out, name, o, -F.s * sg, n, h2 - 0.004, hh, col, 0.03, gid, (0.95, 0.35), solid=True, edges=False)
            return 2
        for sg in (-1, 1):                                       # hinged at the opening's edges, back against the wall, one of them often ajar
            t = math.radians(4 if sg > 0 or v < 0.55 else 60 * v)
            o = F.at([[s + sg * h2, y]], 0.055)[0]
            d = F.s * sg * math.cos(t) + F.n * math.sin(t)
            n = F.n * math.cos(t) - F.s * sg * math.sin(t)
            leaf(self.out, name, o, d, n, h2 - 0.004, hh, col, 0.03, gid, (1.0, 0.7), solid=False)
        return 1

    def _vent(self, w, q, near):
        if near is not None and not near.is_empty and near.intersects(box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h'])):
            return
        F, y, L = self.side(w), w.y + q['y'], q['n'] * 0.40
        name, col = 'vent_' + self.wear['vent'], tone(self.wear['ventpaint'])
        k = (0.0, L, 0.0, 0.40)
        e = 0.03 if not self.shell or w in self.rails or w in self.hut else 0.0
        mid = -w.t / 2
        show(self.out, name, F, q['s'] - L / 2, q['s'] + L / 2, y, y + 0.40, mid - e, col, -1, k, False, self.id, 0.8)
        show(self.out, name, F, q['s'] - L / 2, q['s'] + L / 2, y, y + 0.40, mid + e, col, 1, k, False, self.id, 0.9, solid=True)

    def _shut_door(self, w, q):
        """Closed for good, some of them boarded up."""
        F, a, y = self.side(w), self.wear, w.y + q['y']
        x0, x1 = q['s'] - q['w'] / 2, q['s'] + q['w'] / 2
        main = w is self.walls[0]
        name = 'door_' + (a['door'] if main else ('sheet' if w.lev == 0 or w.lev >= self.floors else 'louvre'))
        col = tone(a['doorpaint'], 0.6)
        show(self.out, name, F, x0, x1, y, y + q['h'], -0.10 if w.ext != 2 else -w.t / 2, col, 1, None, (self.seed + w.lev) % 2 == 0, self.id, 0.9, solid=True)
        if main and self.seed % 3 == 0:                           # boards across it: two of the shutter's own
            for k, (h, tilt) in enumerate(((0.78, -0.12), (1.27, 0.10), (1.68, -0.05))):
                s = F.s * math.cos(tilt) + UP * math.sin(tilt)
                up = UP * math.cos(tilt) - F.s * math.sin(tilt)
                c = F.at([[q['s'], y + h]], 0.012)[0]
                L, b = q['w'] / 2 + 0.16, 0.085
                x = 0.05 + 0.18 * k
                self.flat('Front', [c - s * L - up * b, c + s * L - up * b, c + s * L + up * b, c - s * L + up * b], F.n, [[x, 0.05], [x, 1.35], [x + 0.10, 1.35], [x + 0.10, 0.05]], (*rgb('8a6f52'), 1), (NO['shutter_board'], self.id * 255, 255, 0), up)

    def _shop(self, w, q):
        """A shop's shutter, down, or up part of the way."""
        F, s, h2, y1 = self.side(w), q['s'], q['w'] / 2, w.y + q['h']
        up = 0.0 if self.shell else [0.0, 0.0, 1.35, 2.2][int(self.rng.integers(4))]
        k = int(s * 7 + self.seed)
        col = tone(SHUTTERS[k % len(SHUTTERS)])
        for sg in (-1, 1):
            for d, side, sky in ((-0.06, 1, 1.0), (-0.075, -1, 0.35)):
                if side > 0 or not self.shell:
                    a, b = (s - h2, s) if sg < 0 else (s, s + h2)
                    show(self.out, 'roller', F, a, b, w.y + up, y1, d, col, side, (0.0, 1.25, 0.0, q['h'] - up), sg > 0, (self.id + k * 0.13) % 1, sky, solid=side > 0)

    # --- the outside -----------------------------------------------------------------------------------------------
    def _emit(self):
        if self.bare:
            return self._far()
        super()._emit()
        if self.shell and self.stairs:                           # (the hut's roof)
            ax, s0, s1, c0, c1 = self.stairs
            self.slab(box(s0 - 0.3, c0 - 0.3, s1 + TE + 0.05, c1 + 0.3) if ax == 'u' else box(c0 - 0.3, s0 - 0.3, c1 + 0.3, s1 + TE + 0.05), self.floors * STOREY + 2.61, 0.16, self.paint)
        self._dress()
        if self.walled:
            self._yard()
        else:
            self._drifts(0.0, 0.0, self.W, self.D, [(q['s'], q['w'] + 0.6) for q in self.walls[0].holes if q['y'] < 0.1], True)

    def _dress(self):
        a, ruin = self.wear, self.state == 'ruin'
        for w in [w for w in self.walls if w.ext and self._seen(w)]:
            F = self.side(w)
            for q in w.holes:
                x, y = q['w'] / 2 + 0.2, q['y']
                if self._stands(w, q['s'] - x, q['s'] + x, y - 0.2, y + q['h'] + 0.3):
                    if q['kind'] == 'window':
                        self._surround(F, q, w.y + y, w.ax == 'u' and w.ext < 0)
                    elif q['kind'] == 'entry' and w.ax == 'u' and w.ext < 0:
                        self._doorway(F, q, w.y, w.lev == 0)
        if not a['raw']:
            self._mouldings()
        self._crown()
        if a['pilasters']:
            self._pilasters()
        self._pipes()
        self.front_side = self.side(self.walls[0])
        if self.shops:
            self._shop_front()
        elif self.front == 'arcade':
            self._arcade()
        elif self.front == 'porch':
            self._porch()
        else:
            self._step()
        if a['foot'] != 'none' and not self.walled and not self.wreck and not self.shops:
            w = self.walls[0]
            self._skirt(self.side(w), w.s0, w.s1, [(q['s'], q['w'] / 2 + 0.16) for q in w.holes if q['y'] < 0.5] + self._gaps(w, 0.7))

    def _surround(self, F, q, y, front):
        """The frame of a window and its sill."""
        a, s, w, h, m = self.wear, q['s'], q['w'], q['h'], 0.12
        kind = a['window'] if w > 0.7 else 'plain'
        if kind != 'plain' and not front and self.seed % 3:       # (what the street does not see is plain)
            kind = 'plain'
        if a['raw']:
            return
        hole = affinity.translate(q['cut'], 0, y - q['y']) if 'cut' in q else box(s - w / 2, y, s + w / 2, y + h)
        foot = lambda c, n: n[1] < -0.9 and c[1] < y + 0.01
        col = self.trim if kind != 'plain' else np.minimum(self.paint * 1.04, 1.0)
        e = 0.05 if w < 0.7 else 0.14
        self.strip(F, s - w / 2 - e, s + w / 2 + e, y - 0.08, y, 0.09, col, leave='' if kind != 'plain' else 'b')
        if kind == 'hood':                                        # heavy grey frames, a small roof over them, its middle higher
            m = 0.17
            self.plate(F, box(s - w / 2 - m, y, s + w / 2 + m, y + h + m).difference(hole), 0.0, 0.075, col, skip=foot)
            x, t = w / 2 + m + 0.14, y + h + m
            roof = Polygon([(s - x, t), (s + x, t), (s + x, t + 0.10), (s + x * 0.60, t + 0.13), (s + x * 0.42, t + 0.25), (s - x * 0.42, t + 0.25), (s - x * 0.60, t + 0.13), (s - x, t + 0.10)])
            self.plate(F, roof, 0.0, 0.20, col)
        elif kind == 'arch' and 'cut' in q:
            k = q['round']
            outer = round_top(s, w + 2 * m, y, y + h - k, y + h + m)
            self.plate(F, outer.difference(hole), 0.0, 0.045, col, skip=foot)
        elif kind != 'plain':
            self.plate(F, box(s - w / 2 - m, y, s + w / 2 + m, y + h + m).difference(hole), 0.0, 0.04, col, skip=foot)
            if front and w > 1.0 and self.seed % 2:
                self.strip(F, s - w / 2 - m - 0.07, s + w / 2 + m + 0.07, y + h + m, y + h + m + 0.08, 0.14, col)

    def _doorway(self, F, q, y, ground):
        """The house's own door and that of the balcony."""
        a, s, w, h = self.wear, q['s'], q['w'], q['h']
        if a['raw'] or a['family'] in ('cement', 'terracotta') and not ground:
            return
        hole, m = box(s - w / 2, y, s + w / 2, y + h), 0.16 if ground else 0.12
        foot = lambda c, n: n[1] < -0.9 and c[1] < y + 0.01
        if ground and a['window'] == 'arch':
            top = min(h + 0.62, CLEAR - 0.30)
            outer = round_top(s, w + 2 * m, y, y + h, y + top, 10)
            self.plate(F, outer.difference(hole), 0.0, 0.05, self.trim, skip=foot)
        elif a['window'] == 'plain' and a['family'] in ('cement', 'terracotta'):
            return
        else:
            self.plate(F, box(s - w / 2 - m, y, s + w / 2 + m, y + h + m).difference(hole), 0.0, 0.05, self.trim, skip=foot)

    def _mouldings(self):
        """The bands round the house: over the foot, between the storeys, under the roof."""
        a, L = self.wear, self.floors
        sides = [int(self._seen(self.walls[i])) for i in (0, 3, 1, 2)]
        plain = a['family'] in ('terracotta', 'cement')
        if self.state == 'ruin':
            for w in [w for w in self.walls if w.ext and self._seen(w)]:
                top = w.lev == L - 1
                if not plain:
                    self._band(w, STOREY - SLAB - 0.10, 0.16 if top else 0.12, 0.18 if top else 0.07)
            return
        for lev in range(L):
            y = (lev + 1) * STOREY - SLAB
            if lev == L - 1 and a['top'] == 'tiles':
                continue
            if plain:
                if lev == L - 1 and a['top'] == 'plain':
                    self.around(0, 0, self.W, self.D, [(0.05, y + 0.02), (0.05, y + 0.14), (0.0, y + 0.14)], self.trim, sides)
            elif lev == L - 1:                                   # two steps
                self.around(0, 0, self.W, self.D, [(0.09, y - 0.30), (0.09, y - 0.16), (0.19, y - 0.16), (0.19, y), (0.0, y + 0.02)], self.trim, sides)
            else:
                self.around(0, 0, self.W, self.D, [(0.07, y - 0.14), (0.07, y - 0.02), (0.0, y)], self.trim, sides)

    def _band(self, w, y, high, deep):
        """A moulding along a wall where it still stands."""
        F = self.side(w)
        g = self.stand[w].intersection(box(w.s0, y - 0.02, w.s1, y + 0.02))
        for q in (g.geoms if hasattr(g, 'geoms') else [g]):
            if not q.is_empty and q.bounds[2] - q.bounds[0] > 0.25:
                self.strip(F, q.bounds[0], q.bounds[2], w.y + y - high / 2, w.y + y + high / 2, deep, self.trim)

    def _crown(self):
        """The roof's edge."""
        a, t, ruin = self.wear, self.wear['top'], self.state == 'ruin'
        y, P = self.floors * STOREY, self.parapet
        sides = [int(self._seen(self.walls[i])) for i in (0, 3, 1, 2)]
        if t in ('plain', 'vents', 'crest') and a['family'] not in ('terracotta', 'cement') or t == 'rail':        # its cap
            if ruin:
                for w in self.rails:
                    F = self.side(w)
                    g = self.stand[w].intersection(box(w.s0, P - 0.03, w.s1, P))
                    for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                        if not q.is_empty and q.bounds[2] - q.bounds[0] > 0.2:
                            self.strip(F, q.bounds[0], q.bounds[2], y + P - 0.05, y + P + 0.06, 0.035, self.trim, d0=-w.t - 0.035, back=True)
            else:
                c, th = self.trim, self.rails[0].t
                self.around(0, 0, self.W, self.D, [(0.04, y + P - 0.07), (0.04, y + P + 0.07), (-th - 0.04, y + P + 0.07), (-th - 0.04, y + P - 0.05)], c)
        if ruin:
            return
        f = self.rails[0]
        F = self.side(f)
        W = self.W
        if t == 'corners':                                        # it rises at the corners, in a slanting step
            k = min(1.5, W * 0.28)
            hi = 0.34
            foot = lambda c, n: n[1] < -0.9
            both = self.seed % 3 != 0
            for s0, sg in ((0.0, 1), (W, -1))[:2 if both else 1]:
                p = Polygon([(s0, y + P), (s0 + sg * k, y + P), (s0 + sg * (k - 0.34), y + P + hi), (s0, y + P + hi)])
                self.plate(F, p, -f.t, 0.0, self.paint, self.coat, skip=foot, back=True)
                w = self.rails[2 if s0 == 0.0 else 3]
                G = self.side(w)
                p = Polygon([(w.s0, y + P), (w.s0 + 0.9, y + P), (w.s0 + 0.6, y + P + hi), (w.s0, y + P + hi)])
                self.plate(G, p, -w.t, 0.0, self.paint, self.coat, skip=lambda c, n: n[1] < -0.9 or n[0] < -0.9, back=True)
        elif t == 'crest' and W > 6.0:                            # a stepped piece over the door
            c = min(max(self.entry['s'], 2.4), W - 2.4)
            p = Polygon([(c - 1.75, y + P), (c + 1.75, y + P), (c + 1.75, y + P + 0.30), (c + 1.0, y + P + 0.30), (c + 1.0, y + P + 0.62), (c - 1.0, y + P + 0.62), (c - 1.0, y + P + 0.30), (c - 1.75, y + P + 0.30)])
            self.plate(F, p, -f.t, 0.0, self.paint, self.coat, skip=lambda q, n: abs(n[1]) > 0.9, back=True)
            for x0, x1, h in ((c - 1.82, c - 1.0, 0.30), (c + 1.0, c + 1.82, 0.30), (c - 1.08, c + 1.08, 0.62)):
                self.strip(F, x0, x1, y + P + h - 0.04, y + P + h + 0.07, 0.05, self.trim, d0=-f.t - 0.05, back=True)
            if a['vent'] != 'slots':
                show(self.out, 'vent_' + a['vent'], F, c - 0.8, c + 0.8, y + P + 0.12, y + P + 0.52, 0.004, tone(a['ventpaint']), 1, (0.0, 1.6, 0.0, 0.4), gid=self.id)
        elif t == 'rail':
            for i, w in enumerate(self.rails):
                if i == 1 or not self._seen(self.walls[(0, 1, 2, 3)[i]]):
                    continue
                G, L = self.side(w), w.s1 - w.s0
                for sg in (-1, 1):
                    show(self.out, 'rail', G, w.s0, w.s1, y + P + 0.06, y + P + 0.72, -w.t / 2 + sg * 0.004, self.iron, sg, (0.0, L, 0.0, 0.85), gid=self.id)
        elif t == 'tiles':
            c = tone(a['clay'])
            self.around(0, 0, W, self.D, [(0.52, y + 0.02), (0.0, y + 0.34)], c, sides, name='Tile')
            self.around(0, 0, W, self.D, [(0.0, y - 0.06), (0.52, y - 0.02), (0.52, y + 0.02)], self.trim, sides)
        elif t == 'bars':                                         # columns that wait for the next storey
            n = max(2, round(W / 4.2) + 1)
            for i in range(n):
                for v in (0.14, self.D - 0.14):
                    u = 0.14 + (W - 0.28) * i / (n - 1)
                    self._box(self.at(u, y + 0.28, v), self.dir(1, 0), self.dir(0, 1), (0.24, 0.56, 0.24), 'Wall', (*CONCRETE, 0.3), (128, self.id * 255, 0, 0))
                    for j, (x, z) in enumerate(((-0.08, -0.08), (0.08, -0.08), (0.08, 0.08), (-0.08, 0.08))):
                        lean = (self.seed * 7 + i * 5 + j * 3) % 11 / 11 - 0.5
                        b = self.at(u + x, y + 0.5, v + z)
                        bar(self.out, b, b + UP * (0.65 + 0.3 * lean) + self.dir(lean * 0.24, 0.1 * lean), 0.008, sides=3)
        if t == 'tiles' and self.hut and not a['raw']:            # a tiled tent over the stairs
            s = self.stair or self.stairs
            ax, s0, s1, c0, c1 = s
            u0, v0, u1, v1 = (s0 - 0.14, c0 - 0.14, s1 + TE, c1 + 0.14) if ax == 'u' else (c0 - 0.14, s0 - 0.14, c1 + 0.14, s1 + TE)
            half, h = min(u1 - u0, v1 - v0) / 2, y + 2.62
            self.around(u0, v0, u1, v1, [(0.42, h), (0.02 - half, h + 0.62 * half + 0.15)], tone(a['clay']), name='Tile')

    def _pilasters(self):
        """Flat pillars in the trims' colour: at the corners, and between the windows."""
        for w in [w for w in self.walls if w.ax == 'u' and w.ext < 0]:
            F, top = self.side(w), w.y + CLEAR - (0.30 if w.lev == self.floors - 1 else 0.14)
            if self.shops and w.lev == 0:
                continue
            holes = sorted((q['s'] - q['w'] / 2, q['s'] + q['w'] / 2) for q in w.holes)
            gaps = [(a[1] + b[0]) / 2 for a, b in zip(holes, holes[1:]) if b[0] - a[1] > 0.95]
            for s in [w.s0 + 0.17, w.s1 - 0.17] + (gaps if self.seed % 2 else []):
                if self._stands(w, s - 0.15, s + 0.15, 0, CLEAR):
                    self.strip(F, s - 0.16, s + 0.16, w.y + (GROUND if w.lev == 0 else 0.0), top, 0.05, self.trim, leave='bt')

    def _pipes(self):
        """Spouts for the rain, a plastic pipe down the wall."""
        a, y, r = self.wear, self.floors * STOREY, np.random.default_rng(self.seed + 31)
        for w in [self.walls[i] for i in (0, 2, 3)]:
            if not self._seen(w):
                continue
            F, L = self.side(w), w.s1 - w.s0
            if a['spouts'] and L > 3 and self.state != 'ruin':
                for k in range(max(1, int(L / 5.5))):
                    s = w.s0 + L * (k + r.uniform(0.3, 0.7)) / max(1, int(L / 5.5))
                    p = F.at([[s, y + 0.06]], -0.05)[0]
                    bar(self.out, p, p + F.n * 0.42 - UP * 0.05, 0.045, (*steel('9a958a'), 1.0), sides=5)
        if a['pipe'] and not self.wreck:
            w = self.walls[0]
            F = self.side(w)
            s = next((s for s in (w.s0 + 0.32, w.s1 - 0.32, w.s0 + 1.0, w.s1 - 1.0) if all(abs(s - q['s']) > q['w'] / 2 + 0.25 for v in self.walls if v.ax == 'u' and v.ext < 0 for q in v.holes)), None)
            if s is not None and self.front == 'step' and all(self._stands(v, s - 0.1, s + 0.1, 0, v.h) for v in self.walls if v.ax == 'u' and v.ext < 0):
                p = F.at([[s, 0]], 0.075)[0]
                bar(self.out, p + UP * GROUND, p + UP * (y - 0.35), 0.055, (*steel('8f8f8c'), 1.0), sides=6)

    def _skirt(self, F, s0, s1, gaps, high=0.60, y=GROUND):
        """Tiles or stones along the foot of a wall."""
        name = 'tiles_' + self.wear['foot']
        at = s0
        for g, h in sorted(gaps) + [(s1 + 9, 9.0)]:
            a, b = at, min(g - h, s1)
            if b - a > 0.3:
                show(self.out, name, F, a, b, y, y + high, 0.022, (1, 1, 1), 1, (a - s0, b - s0, 0.0, high), gid=self.id)
                self.strip(F, a, b, y + high, y + high + 0.045, 0.035, self.trim, leave='')
            at = max(at, g + h)

    # --- before the door ----------------------------------------------------------------------------------------
    def _column(self, u, v, y0, y1, r=0.14, square=False, col=None):
        """A pillar with a foot and a head."""
        col = self.low if col is None else col
        for y, s, h in ((y0 + 0.11, 0.40, 0.22), (y1 - 0.08, 0.38, 0.16)):
            self._box(self.at(u, y, v), self.dir(1, 0), self.dir(0, 1), (s, h, s), 'Wall', (*self.trim, 0.3), (self.finish, self.id * 255, 0, 0))
        n = 4 if square else 9
        ang = (np.arange(n + 1) + 0.5) * 2 * math.pi / n
        R = r * math.sqrt(2) if square else r
        P = np.array([[math.cos(a), 0, math.sin(a)] for a in ang])
        o, up = self.at(u, y0 + 0.2, v), UP * (y1 - y0 - 0.3)
        U3, V3 = self.dir(1, 0), self.dir(0, 1)
        for i in range(n):
            A, E = (U3 * P[k][0] + V3 * P[k][2] for k in (i, i + 1))
            N = np.stack([A, E, E, A]) if not square else (A + E) / np.linalg.norm(A + E)
            self.out.add('Wall', [o + A * R, o + E * R, o + E * R + up, o + A * R + up], N, [[0, 1, 2], [0, 2, 3]], [[i * .1, y0 + .4], [i * .1 + .1, y0 + .4], [i * .1 + .1, y1], [i * .1, y1]], (*col, 0.4), (self.finish, self.id * 255, 0, 0),
                         np.cross(UP, A + E) / np.linalg.norm(A + E), None, i % 2 == 0)

    def _balustrade(self, u0, u1, deep, y):
        """Round a balcony or a terrace before the house: rails, or a low wall with pierced blocks."""
        a = self.wear
        ends = [('u', -deep, u0, u1), ('v', u0, -deep, 0.0), ('v', u1, -deep, 0.0)]
        if a['top'] == 'rail' or a['family'] in ('blue', 'terracotta') or self.seed % 3 == 0:
            for ax, c, s0, s1 in ends:
                w = Wall(ax, c, s0, s1, 9, -1 if ax == 'u' or c < (u0 + u1) / 2 else 1, 0.85, 0.02, y)
                F = self.side(w)
                for sg in (-1, 1):
                    show(self.out, 'rail', F, s0, s1, y + 0.03, y + 0.95, -0.01 + sg * 0.004, self.iron, sg, (0.0, s1 - s0, 0.0, 0.85), gid=self.id, solid=sg > 0)
            return
        for ax, c, s0, s1 in ends:
            w = Wall(ax, c, s0 - (0.06 if ax == 'u' else -0.06), s1 + (0.06 if ax == 'u' else 0.0), 9, -1 if ax == 'u' or c < (u0 + u1) / 2 else 1, 0.82, 0.12, y)
            self._vents(w, w.s0 + 0.05, w.s1 - 0.05, 0.26, 2.4, 0.22)
            self._loose(w)
        t = 0.10
        self.around(u0 - 0.06, -deep - 0.06, u1 + 0.06, 0.0, [(0.04, y + 0.77), (0.04, y + 0.90), (-0.12 - 0.04, y + 0.90), (-0.16, y + 0.77)], self.trim, (1, 1, 0, 1))

    def _porch(self):
        """Columns before the door, the balcony or a small roof on them, two steps."""
        c, deep, wide = self.entry['s'], 1.7, 3.6
        gid, ruin = self.id * 255, self.wreck
        square = self.seed % 2 == 0
        self.slab(box(c - wide / 2 - 0.2, -deep - 0.3, c + wide / 2 + 0.2, 0), 0.0, 0.2, CONCRETE, 40 * self.tile, None)
        self._box(self.at(c, -0.15, -deep - 0.45), self.dir(1, 0), self.dir(0, 1), (2.2, 0.10, 0.32), 'Wall', (*CONCRETE, 0.3), (128, gid, 0, 0))
        for sg in (-1, 1):
            self._column(c + sg * wide / 2, -deep, 0.0, 2.75 if not (ruin and sg > 0) else 1.3, 0.14 if not square else 0.15, square)
        if ruin:                                                  # it has come down on one side
            R = np.array([[math.cos(-0.42), -math.sin(-0.42), 0], [math.sin(-0.42), math.cos(-0.42), 0], [0, 0, 1.0]])
            cuboid(self.out, 'Wall', self.at(c, 1.95, -deep / 2 - 0.1), (wide + 0.5, 0.2, deep + 0.3), (*CONCRETE, 0.3), (128, gid, 0, 0), R=R)
            return
        F = Frame(self.at(0, 0, -deep - 0.13), self.dir(1, 0), UP, self.dir(0, -1))
        beam = box(c - wide / 2 - 0.13, 2.74, c + wide / 2 + 0.13, 3.0)
        self.plate(F, beam, -0.26, 0.0, self.low, back=True, skip=lambda q, n: n[1] > 0.9)
        for sg in (-1, 1):
            G = Frame(self.at(c + sg * (wide / 2 + 0.13), 0, 0), self.dir(0, 1), UP, self.dir(sg, 0))
            self.plate(G, box(-deep + 0.13, 2.74, 0.0, 3.0), -0.26, 0.0, self.low, back=True, skip=lambda q, n: n[1] > 0.9 or abs(n[0]) > 0.9)
        y = STOREY - 0.05
        tiled = not self.balcony and (self.wear['top'] == 'tiles' or self.wear['family'] in ('ochre', 'rose', 'blue') and self.seed % 3 == 0)
        self.slab(box(c - wide / 2 - 0.28, -deep - 0.28, c + wide / 2 + 0.28, 0.0), y, 0.20, self.trim, 200)
        if tiled:                                                 # a small tiled roof leaning on the house
            u0, u1, v0, hi = c - wide / 2 - 0.4, c + wide / 2 + 0.4, -deep - 0.42, 0.75
            k = tone(self.wear['clay'])
            m = (0, gid, 0, 0)
            a, b, e, f = self.at(u0, y, v0), self.at(u1, y, v0), self.at(u1 - 1.0, y + hi, 0.0), self.at(u0 + 1.0, y + hi, 0.0)
            L = math.hypot(-v0, hi)
            n = np.cross(self.dir(1, 0), self.at(0, hi, 0) - self.at(0, 0, v0))
            self.flat('Tile', [a, b, e, f], n / np.linalg.norm(n) * np.sign(n[1]), [[u0, L], [u1, L], [u1 - 1, 0], [u0 + 1, 0]], (*k, 0.4), m, self.dir(1, 0))
            for p, q, r, sg in ((a, f, self.at(u0, y, 0.0), -1), (b, e, self.at(u1, y, 0.0), 1)):
                n = np.cross(q - p, r - p)
                n *= np.sign(n[1]) / np.linalg.norm(n)
                self.out.add('Tile', [p, r, q], n, [[0, 1, 2]], [[0, L], [-v0, L], [-v0, 0]], (*k, 0.4), m, self.dir(0, 1))
        elif self.balcony:
            self._balustrade(c - wide / 2 - 0.14, c + wide / 2 + 0.14, deep + 0.14, y)

    def _arcade(self):
        """A veranda of round arches along the whole front."""
        W, deep, gid = self.W, min(2.0, self.gv - 1.0), self.id * 255
        ruin = self.wreck
        n = max(2, round(W / 2.75))
        bay, pier, t = W / n, 0.40, 0.26
        self.slab(box(0.0, -deep - 0.12, W, 0.0), 0.0, 0.2, CONCRETE, 40 * self.tile, None)
        self._box(self.at(self.entry['s'], -0.15, -deep - 0.28), self.dir(1, 0), self.dir(0, 1), (2.2, 0.10, 0.32), 'Wall', (*CONCRETE, 0.3), (128, gid, 0, 0))
        rise = min((bay - pier) / 2, 0.80)
        F = Frame(self.at(0, 0, -deep), self.dir(1, 0), UP, self.dir(0, -1))
        top = STOREY - 0.22
        p = box(0, 0, W, top)
        for i in range(n):
            p = p.difference(round_top((i + 0.5) * bay, bay - pier, -0.1, 1.95, 1.95 + rise, 10))
        if ruin:
            sd = self.seed
            p = p.difference(fallen_blocks(box(0, 0, W, top), lambda s, y: s > W * 0.55 + 1.5 * noise2(y, y * 0 + 3, sd) - (2.5 - y) * 0.6))
        inner = lambda a, k: ((*(self.trim if k[1] < -0.05 or a[1] > 1.2 and abs(k[0]) < 0.98 else self.low), 0.4), (self.finish, gid, 0, 0))
        skip = lambda a, k: k[1] < -0.9 and a[1] < 0.02 or k[1] > 0.9 and a[1] > top - 0.01
        c, m = (*self.low, 0.4), (self.finish, gid, 0, 0)
        for d, sg in ((0.0, 1), (-t, -1)):
            face(self.out, p, F, d, sg, 'Wall', c, m, (0, 0.2), None, True)
        rim(self.out, p, F, -t, 0.0, 'Wall', inner, True, skip)
        for u, sg in ((0.0, -1), (W, 1)):                         # its two ends
            if ruin and sg > 0 or not self._seen(self.walls[2 if sg < 0 else 3]):
                continue
            G = Frame(self.at(u, 0, 0), self.dir(0, 1), UP, self.dir(sg, 0))
            q = box(-deep + t, 0, 0.0, top)
            if deep > 1.6:
                q = q.difference(round_top(-deep / 2 + t / 2, deep - t - 0.55, -0.1, 1.95, 1.95 + min(0.6, (deep - t - 0.55) / 2), 8))
            for d, k in ((0.0, 1), (-0.2, -1)):
                face(self.out, q, G, d, k, 'Wall', c, m, (0, 0.2), None, True)
            rim(self.out, q, G, -0.2, 0.0, 'Wall', inner, True, skip)
        roof = box(-0.12, -deep - 0.22, W * (1.0 if not ruin else 0.5) + (0.12 if not ruin else 0), 0.0)
        y = STOREY - 0.05
        self.slab(roof, y, 0.18, self.trim, 200)
        if ruin:
            return
        if self.floors > 1:
            self._balustrade(0.06, W - 0.06, deep, y)
        elif self.wear['top'] == 'tiles' or self.seed % 3 == 0:
            self.around(0.0, -deep, W, 0.0, [(0.52, y - 0.05), (-0.25, y + 0.36)], tone(self.wear['clay']), (1, 1, 0, 1), name='Tile')

    def _step(self):
        """A door straight onto the street, or into a narrow yard: a step, something over it."""
        c, gid = self.entry['s'], self.id * 255
        self._box(self.at(c, -0.13, -0.24), self.dir(1, 0), self.dir(0, 1), (1.7, 0.16, 0.48), 'Wall', (*CONCRETE, 0.3), (128, gid, 0, 0), True)
        if self.wreck or self.wear['window'] == 'arch' or not self._stands(self.walls[0], c - 1.1, c + 1.1, 2.2, 3.0):
            return
        k = self.seed % 4
        if k < 2 and self.wear['family'] not in ('terracotta', 'blocks'):
            self.slab(box(c - 1.0, -0.75, c + 1.0, 0.0), 2.70, 0.13)
        elif k == 2 and self.wear['family'] in ('ochre', 'yellow', 'rose', 'blue', 'sand'):          # a few rows of tiles
            F, y = self.side(self.walls[0]), 2.62
            a, b = c - 1.05, c + 1.05
            P = [F.at([[a, y]], 0.62)[0], F.at([[b, y]], 0.62)[0], F.at([[b, y + 0.36]], 0)[0], F.at([[a, y + 0.36]], 0)[0]]
            n = F.n * 0.36 + UP * 0.62
            n /= np.linalg.norm(n)
            self.flat('Tile', P, n, [[0, 0.72], [2.1, 0.72], [2.1, 0], [0, 0]], (*tone(self.wear['clay']), 0.4), (0, gid, 0, 0), F.s)
            self.flat('Wall', P, -n, [[0, y], [2.1, y], [2.1, y + 0.7], [0, y + 0.7]], (*self.trim, 0.4), (self.finish, gid, 64, 0), F.s)
            for s in (a + 0.12, b - 0.12):
                bar(self.out, F.at([[s, y - 0.45]], 0)[0], F.at([[s, y + 0.02]], 0.52)[0], 0.02, (*steel('4a4038'), 1), sides=4)

    def _shop_front(self):
        """Boards over the shutters, a raised step along the street, an awning here and there."""
        F, f, gid = self.side(self.walls[0]), self.walls[0], self.id * 255
        self.strip(F, 0.0, self.W, GROUND, -0.04, 0.55, CONCRETE, coat=128, solid=True)
        shops = sorted((q for q in f.holes if q['kind'] == 'shop'), key=lambda q: q['s'])
        for q in shops:
            k, s, x = int(q['s'] * 11 + self.seed), q['s'], q['w'] / 2 + 0.12
            self.strip(F, s - x, s + x, 2.52, 2.98, 0.10, tone(SIGNS[k % len(SIGNS)]))
            if self.wreck or k % 5 > 1 or not self._stands(f, s - x, s + x, 2.0, 2.9):
                continue
            # sheets of ribbed steel on two arms
            a, b, y0, y1, d = s - x, s + x, 2.12, 2.50, 1.25
            col = tone(SHUTTERS[(k // 3) % len(SHUTTERS)])
            P = [F.at([[a, y0]], d)[0], F.at([[b, y0]], d)[0], F.at([[b, y1]], 0.02)[0], F.at([[a, y1]], 0.02)[0]]
            n = F.n * (y1 - y0) + UP * d
            n /= np.linalg.norm(n)
            for sg, sky in ((1, 1.0), (-1, 0.5)):
                self.flat('Front', [p + n * 0.006 * sg for p in P], n * sg, [[0.05, 0.05], [1.5, 0.05], [1.5, 0.95], [0.05, 0.95]], (*col, 1), (NO['gate_ribs'], (self.id + 0.3) % 1 * 255, sky * 255, 0), F.s)
            for e in (a + 0.06, b - 0.06):
                bar(self.out, F.at([[e, y0 - 0.35]], 0.0)[0], F.at([[e, y0 + 0.03]], d - 0.05)[0], 0.016, (*steel('5a5048'), 1), sides=3)

    # --- the plot ---------------------------------------------------------------------------------------------------
    def _loose(self, w, cutter=None, col=None, coat=None):
        """A wall that is none of the house's."""
        p = w.box()
        for q in w.holes:
            p = p.difference(q['cut'] if 'cut' in q else box(q['s'] - q['w'] / 2, q['y'] - 0.001, q['s'] + q['w'] / 2, q['y'] + q['h']))
        w.cutter = cutter if cutter is not None else Polygon()
        self.stand[w] = p.difference(w.cutter)
        self.hut.append(w)
        keep = self.burnt, self.coat, self.paint, self.block
        self.burnt, self.coat, self.block = False, self.finish if coat is None else coat, coat == 255
        self.paint = self.low if col is None else col
        self._wall(w, self.stand[w])
        self.burnt, self.coat, self.paint, self.block = keep

    def _plot(self):
        """Where the wall round the yard goes, its gates, its posts: the same from near and from afar."""
        a = self.wear
        u0, v0, u1, v1 = -self.gu, -self.gv, self.pw - self.gu, self.pd - self.gv
        T_ = 0.16
        H = self.yard_high = dict(vents=2.55, blocks=2.2).get(a['wall'], 2.35)
        left, right, behind = self.sides
        ws = [Wall('u', v0 + T_ / 2, u0, u1, 9, -1, H, T_, GROUND), Wall('v', u0 + T_ / 2, v0 + T_, v1 - T_ if left and behind else (v1 if left else 0.0), 9, -1, H, T_, GROUND),
              Wall('v', u1 - T_ / 2, v0 + T_, v1 - T_ if right and behind else (v1 if right else 0.0), 9, 1, H, T_, GROUND)]
        ws += [Wall('u', v1 - T_ / 2, p, q, 9, 1, H, T_, GROUND) for p, q in ([(u0, u1)] if behind else [(u0, 0.0)] * left + [(self.W, u1)] * right)]
        f = ws[0]
        # the car's gate at the side with more room, the small door before the house's own
        e, room = self.entry['s'], self.gv > 4.4 or right and u1 - self.W > 3.0 or u1 - u0 > 13
        self.gate = u1 - 2.35 if u1 - e >= e - u0 else u0 + 2.35
        self.car = bool(room and abs(self.gate - e) > 3.2)
        self.small = e
        f.holes += [dict(kind='gate', s=self.gate, w=3.2, y=0.0, h=H + 0.1)] * self.car + [dict(kind='gate', s=e, w=1.1, y=0.0, h=2.1)]
        self.yard_walls, self.plot_box = ws, (u0, v0, u1, v1)
        # the stretches between them, each cut into bays
        at, self.stretches = u0 + 0.10, []
        for s, h in sorted((q['s'], q['w'] / 2 + (0.42 if q['w'] > 2 else 0.18)) for q in f.holes) + [(u1 + 9.0, 9.1)]:
            if s - h - at > 0.8:
                self.stretches.append((at, s - h))
            at = s + h

    def _yard(self):
        """The wall round it, the gate, the guard's room, what grows there."""
        a, ruin, worn = self.wear, self.wreck, self.state == 'ruin' and not self.wreck
        u0, v0, u1, v1 = self.plot_box
        gid, H, T_, r = self.id * 255, self.yard_high, 0.16, self.rng
        face(self.out, box(u0, v0, u1, v1).difference(box(0, 0, self.W, self.D)), self.ground(GROUND + 0.03), 0.0, 1, 'Floor', (1, 1, 1, 0.55 if not ruin else 0.8), (160, gid, 0, 0), (0, 0), None, True)
        walls, f = self.yard_walls, self.yard_walls[0]
        raw = a['wall'] == 'blocks'
        if a['wall'] == 'vents':                                  # a strip of pierced blocks near the top
            for s0, s1 in self.stretches:
                self._vents(f, s0, s1, H - 0.62, 3.2, 0.32)
        for i, w in enumerate(walls):
            cut = None
            if ruin:
                sd = self.seed + i
                hit = w.s0 + (w.s1 - w.s0) * r.uniform(0.2, 0.8)
                cut = fallen_blocks(w.box(), lambda s, y, sd=sd, hit=hit: (np.abs(s - hit) < 1.5 * (0.4 + noise2(y * 1.1, y * 0 + 2, sd)) * (0.35 + y / 2.0)) | (y > 1.5 + 2.2 * noise2(s * 0.35, s * 0 + 5, sd)))
            elif worn:                                            # a few blocks off its top, one breach at most
                sd = self.seed + i
                hit = w.s0 + (w.s1 - w.s0) * (r.uniform(0.2, 0.8) if r.random() < 0.4 else 9.0)
                cut = fallen_blocks(w.box(), lambda s, y, sd=sd, hit=hit: (np.abs(s - hit) < 1.2 * (0.4 + noise2(y * 1.1, y * 0 + 2, sd)) * (0.1 + y / 2.4)) | (y > 1.9 + 2.6 * noise2(s * 0.45, s * 0 + 5, sd)))
            bare_ = raw or i and a['family'] in ('cement', 'terracotta', 'yellow') and self.seed % 2
            self._loose(w, cut, None if not bare_ else rgb('a59c8f'), 255 if bare_ else (30 if a['coat'] == 30 else None))
            if bare_:
                continue
            F = self.side(w)
            g = self.stand[w].intersection(box(w.s0, H - 0.04, w.s1, H))
            for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                if not q.is_empty and q.bounds[2] - q.bounds[0] > 0.2 and a['family'] != 'terracotta':
                    self.strip(F, q.bounds[0], q.bounds[2], GROUND + H - 0.04, GROUND + H + 0.07, 0.05, self.trim, d0=-T_ - 0.05, back=True, leave='lr' if i else '')
        F = self.side(f)
        if a['wall'] == 'bays' and not ruin:                      # pillars, a hand higher than the wall
            for s0, s1 in self.stretches:
                n = max(1, round((s1 - s0) / 3.0))
                for i in range(n + 1):
                    s = s0 + 0.10 + (s1 - s0 - 0.20) * i / n
                    if not self._stands(f, s - 0.2, s + 0.2, 0, H - 0.5):
                        continue
                    self.strip(F, s - 0.16, s + 0.16, GROUND, GROUND + H + 0.16, 0.07, self.trim, leave='b', d0=-T_ - 0.04, back=True)
        if a['foot'] != 'none' and not ruin and not raw:
            self._skirt(F, u0, u1, [(q['s'], q['w'] / 2 + (0.40 if q['w'] > 2 else 0.14)) for q in f.holes if q['kind'] == 'gate'] + self._gaps(f, 0.7), 0.60)
        self._gates(F)
        self._drifts(u0, v0, u1, v1, [(q['s'], q['w']) for q in f.holes if q['kind'] == 'gate'])
        e = self.entry['s']
        if self.gv > 3.6 and e - u0 > 4.2 and (not self.car or self.gate > e):
            self._guard(u0 + T_, v0 + T_)
        self._grow(u0, v0, u1, v1)

    def _gates(self, F):
        """The gate for the car and the small door, with what stands round them."""
        a, ruin, H, T_ = self.wear, self.wreck, self.yard_high, 0.16
        v = self.plot_box[1] + T_ / 2
        name, col = 'gate_' + a['gate'], tone(a['gatepaint'], 0.6)
        kind = a['portal']
        big = [(self.gate, 1.6)] if self.car else []
        for s, h in big + [(self.small, 0.55)]:
            wide = h > 1
            t = 0.36 if wide else 0.22
            top = GROUND + (2.62 if wide else 2.45)
            if kind == 'none' or ruin and kind != 'posts' or not wide and kind == 'posts':
                continue
            pillar = dict(d0=-T_ - 0.10, back=True)
            hi = {'posts': top + 0.05, 'arch': top + 0.50}.get(kind, top + 0.02)
            for sg in (-1, 1):
                x0, x1 = sorted((s + sg * h, s + sg * (h + t)))
                self.strip(F, x0, x1, GROUND, hi, 0.10, self.trim if a['pilasters'] or kind == 'arch' else self.low, leave='b', solid=True, **pillar)
                if kind == 'posts':
                    self.strip(F, x0 - 0.05, x1 + 0.05, hi, hi + 0.09, 0.15, self.trim, d0=-T_ - 0.15, back=True)
            if kind == 'posts':
                continue
            if kind == 'arch':                                    # a flat arch, the wall goes up over it
                p = box(s - h, top - 0.34, s + h, hi).difference(round_top(s, 2 * h, top - 0.4, top - 0.30, top + 0.02, 8))
                self.plate(F, p, -T_ - 0.04, 0.04, self.low, back=True, skip=lambda q, n: abs(n[0]) > 0.95 or n[1] > 0.9)
            else:
                self.strip(F, s - h - t, s + h + t, hi, hi + 0.28, 0.12, self.low if kind == 'beam' else self.trim, d0=-T_ - 0.12, back=True)
                hi += 0.28
            x = h + t + 0.10
            if kind == 'roof':                                    # two small slopes of tiles
                k, y, d = tone(a['clay']), hi + 0.02, 0.55
                for sg in (1, -1):
                    m, n = -T_ / 2, F.n * sg * 0.40 + UP * d
                    n /= np.linalg.norm(n)
                    P = [F.at([[s - x, y]], m + sg * d)[0], F.at([[s + x, y]], m + sg * d)[0], F.at([[s + x, y + 0.40]], m)[0], F.at([[s - x, y + 0.40]], m)[0]]
                    self.flat('Tile', P, n, [[0, 0.68], [2 * x, 0.68], [2 * x, 0], [0, 0]], (*k, 0.4), (0, self.id * 255, 0, 0), F.s)
                for sg in (-1, 1):
                    P = [F.at([[s + sg * x, y]], -T_ / 2 - d)[0], F.at([[s + sg * x, y]], -T_ / 2 + d)[0], F.at([[s + sg * x, y + 0.40]], -T_ / 2)[0]]
                    self.out.add('Wall', P, F.s * sg, [[0, 1, 2]], [[-d, y], [d, y], [0, y + 0.4]], (*self.trim, 0.4), (self.finish, self.id * 255, 0, 0), F.n)
                G = Frame(self.at(0, y, v), self.dir(1, 0), self.dir(0, 1), UP)
                face(self.out, box(s - x, -d, s + x, d), G, 0.0, -1, 'Wall', (*self.trim, 0.4), (self.finish, self.id * 255, 64, 0), (0, 2.6))
            else:
                self.strip(F, s - x, s + x, hi, hi + 0.10, 0.20, self.trim, d0=-T_ - 0.20, back=True)
        # the leaves
        swing = dict(open=(1.25, 0.12), shut=(0.0, 0.0), ruin=(0.5, None))['open' if self.state == 'ruin' and not ruin else self.state]
        gid = self.id
        for sg, t in zip((-1, 1), swing):
            if t is None or not self.car:
                continue
            s = self.dir(-sg * math.cos(t), math.sin(t))
            n = self.dir(-sg * math.sin(t) * -1, -math.cos(t)) if False else np.cross(s, UP) * (1 if np.cross(s, UP) @ F.n > 0 else -1)
            if abs(t) > 1.2:                                      # (which side is the front when it stands open)
                n = np.cross(s, UP) * (1 if np.cross(self.dir(-sg, 0), UP) @ F.n > 0 else -1)
            leaf(self.out, name, self.at(self.gate + sg * 1.585, GROUND + 0.05, v), s, n, 1.575, 2.25, col, 0.045, gid)
            if a['gate'] in ('ribs', 'boards', 'diamond') and self.seed % 2:
                G = Frame(self.at(self.gate + sg * 1.585, GROUND + 0.05, v), s, UP, n)
                for k in (1, -1):
                    show(self.out, 'spears', G, 0.0, 1.575, 2.24, 2.48, 0.004 * k, self.iron, k, (0.0, 1.56, 0.0, 0.24), gid=gid)
        if not ruin:
            t = 1.35 if self.state != 'shut' else 0.0
            s = self.dir(math.cos(t), math.sin(t))
            n = np.cross(s, UP) * (1 if np.cross(self.dir(1, 0), UP) @ F.n > 0 else -1)
            small = name if a['gate'] != 'panels' or self.seed % 2 else 'door_' + ('steel' if a['door'] == 'glass' else a['door'])
            leaf(self.out, small, self.at(self.small - 0.545, GROUND + 0.05, v), s, n, 1.085, 2.04, col, 0.045, (gid + 0.21) % 1)
            if self.seed % 2:                                     # the meter, on the wall beside it
                s0 = self.small + 0.85
                if all(abs(s0 - q['s']) > q['w'] / 2 + 0.4 for q in self.yard_walls[0].holes if q['kind'] == 'gate'):
                    show(self.out, 'meter', F, s0 - 0.15, s0 + 0.15, 1.05, 1.55, 0.05 if a['foot'] == 'none' else 0.06, (1, 1, 1), 1, gid=gid)

    def _grow(self, u0, v0, u1, v1):
        """Hedges and flowers along the wall, on the street and over its top, what stands in the yard."""
        a, r, ruin = self.wear, np.random.default_rng(self.seed + 57), self.wreck
        rich = a['family'] in ('ochre', 'lace', 'yellow', 'blue', 'rose', 'lattice')
        H = self.yard_high + GROUND
        gates = [(q['s'], q['w'] / 2 + 0.5) for q in self.yard_walls[0].holes if q['kind'] == 'gate']
        free = lambda s, m=0.0: all(abs(s - g) > h + m for g, h in gates)
        if rich and r.random() < 0.55:                            # a hedge at the foot of the wall, on the street: of one kind, seldom something else in it
            dry = ruin or self.state != 'open' and r.random() < 0.6
            kind, other = (r.choice(['shrubcard_c', 'shrubcard_b'], 2, p=[0.7, 0.3]) if not dry else ('bougain_dry', 'shrub_dry_d'))
            for s in np.arange(u0 + 0.6, u1 - 0.4, 0.85):
                if free(s) and r.random() < (0.85 if not dry else 0.5):
                    k = str(kind if r.random() < 0.85 else other)
                    self.put_out(k, s + r.uniform(-0.1, 0.1), GROUND, v0 - 0.45, r.uniform(1.0, 1.7) * (1.0 if k.startswith('shrubc') else 0.8))
        if rich and not ruin and r.random() < 0.6:                # what hangs over the wall from inside
            k = str(r.choice(['bougain_a', 'bougain_b', 'bougain_c', 'bougain_d'])) if self.state == 'open' or r.random() < 0.4 else 'bougain_dry'
            s = r.uniform(u0 + 0.8, u1 - 0.8)
            for i in range(int(r.integers(2, 5))):
                x = s + (i - 1) * 1.05
                if u0 + 0.6 < x < u1 - 0.6 and free(x, 0.3):
                    self.put_out(k, x, H - 0.62 + r.uniform(-0.15, 0.15), v0 + 0.42, r.uniform(0.95, 1.35))
        side = self.pw - self.gu - self.W
        if self.gv > 3.4 and self.trees and r.random() < (0.45 if rich else 0.2):
            k = str(r.choice(['street_tree_near', 'fanpalm_a_near', 'fanpalm_c_near', 'palm_a_near'], p=[0.5, 0.2, 0.2, 0.1]))
            s = u0 + 1.3 if abs(u0 + 1.3 - self.gate) > 2.4 or not self.car else u1 - 1.3
            if abs(s - self.small) > 1.4 and (not self.car or abs(s - self.gate) > 2.3):
                self.put_out(k, s, GROUND, v0 + 1.35, r.uniform(0.75, 1.05))
        porch = self.front in ('porch', 'arcade')
        left, right, behind = self.sides
        for n, u, v in (('pot_plant', self.entry['s'] - 1.4, -1.2), ('pot_plant', self.entry['s'] + 1.4, -1.2), ('gas_bottle', self.W + 0.8, self.D - 1.0), ('drum_blue_plastic', self.W + 1.0, self.D - 2.2), ('plastic_chair', u0 + 3.4, v0 + 1.6), ('tyre', -0.8, self.D - 1.5), ('crate_wood', -0.9, self.D - 3.0)):
            if (u > 0 or left and u0 < -1.4) and (u < self.W or right and u1 > self.W + 1.5) and (porch or n != 'pot_plant') and r.random() < 0.8:
                self.put_out(n, u, GROUND + 0.03 if n != 'pot_plant' else 0.0, v, 1.0)

    def _drifts(self, u0, v0, u1, v1, gates, bare=False):
        """The sand the wind has laid against the walls: along the street, at the back, beside the house."""
        k = 0.9 + self.sandy * 1.714 if self.state == 'ruin' else 1.0
        for ax, c, a, b, way, high, reach, gaps in [('u', v0, u0 + 0.02, u1 - 0.02, -1, 0.42, 1.8, gates)] if bare else (('u', v0, u0 + 0.02, u1 - 0.02, -1, 0.50, 2.6, gates), ('u', v1 - 0.16, u0 + 0.2, u1 - 0.2, -1, 0.42, min(1.9, v1 - self.D - 0.3), ()),
                                                    ('v', u0 + 0.16, v0 + 3.0, v1 - 0.2, 1, 0.40, min(1.7, -u0 - 0.3), ()), ('u', -0.03, 0.0, self.W, -1, 0.16, 1.1, [(self.entry['s'], 4.6)])):
            if reach < 0.5 or b - a < 1.0:
                continue
            s = np.linspace(a, b, max(4, int((b - a) / 0.80)))
            d = np.linspace(0, 1, 5) ** 1.5 * reach
            X, Z = np.meshgrid(s, d)
            sd = self.seed + int(c * 10)
            A = k * high * (0.25 + 1.25 * noise2(X * 0.33, X * 0 + 4, sd)) * (0.85 + 0.3 * noise2(X * 1.3, Z * 1.3, sd + 1))
            for e, sg in ((a, -1), (b, 1)):                       # (it runs out where nothing stands beside it)
                q = self.at(e + sg * 0.6, 0, c + 0.1) if ax == 'u' else self.at(c + 0.1 * way, 0, e + sg * 0.6)
                if ax == 'v' or self.clear(q[0], q[2]):
                    A = A * np.clip(np.abs(X - e) / 1.6, 0.0, 1.0) ** 0.8
            for g, w in gaps:
                A = A * np.clip((np.abs(X - g) - w / 2 + 0.35) / 1.5, 0.0, 1.0) ** 1.5
            H = A * (1 - Z / reach) ** 2 * (1 + 0.8 * Z / reach) - 0.05 * (Z / reach) ** 2 - 0.012
            u, v = (X, c + way * Z) if ax == 'u' else (c + way * Z, X)
            q = self.o[None, None] + u[..., None] * self.U + v[..., None] * self.V
            base = self.y0 + GROUND + (0.0 if c == v0 else 0.03)
            field(self.out, 'Drift', q[..., 0], q[..., 1], H + base, (1, 1, 1, 1), (0, self.id * 255, 0, 0), None, self.out.sand, base - 0.06)

    def put_out(self, name, u, y, v, size, yaw=None):
        y -= 0.32 * size if name == 'bush_green_c' else 0.0     # (its thin stem is not drawn from afar: the leaves would hang in the air)
        self.props.append([name, self.at(u, y, v).round(3).tolist(), round(float(self.rng.uniform(0, 6.28) if yaw is None else yaw), 2), round(float(size), 2), [1, 1, 1, 1.0], 0.0, 0.0])

    def _guard(self, u, v):
        if 'guard' not in self.things:
            return
        w, d, hi, t = 2.4, 2.4, 2.5, 0.14
        ws = [Wall('v', u + w - t / 2, v, v + d, 9, 1, hi, t, GROUND + 0.03), Wall('u', v + d - t / 2, u, u + w - t, 9, 1, hi, t, GROUND + 0.03)]
        ws[0].holes += [dict(kind='gate', s=v + 1.75, w=0.9, y=0.0, h=2.05), dict(kind='gate', s=v + 0.7, w=0.6, y=1.1, h=0.6)]
        for q in ws:
            self._loose(q)
        if not self.wreck:
            self.slab(box(u - 0.16, v - 0.16, u + w + 0.15, v + d + 0.15), GROUND + hi + 0.17, 0.14)
        if self.state == 'open':
            self.props.append(['matla', self.at(u + 0.6, GROUND + 0.04, v + 1.2).round(3).tolist(), 1.57, 1.0, [0.5, 0.35, 0.3, 0.4], 0.0, 0.0])

    # --- for the distance ---------------------------------------------------------------------------------------------
    def _far(self):
        """All of it as plain boxes, its openings as pictures on them."""
        a, W, D, gid = self.wear, self.W, self.D, self.id * 255
        self.stand, self.slabs = {}, {}
        top = self.floors * STOREY + self.parapet
        skin = 255 if self.block else self.coat
        self.around(0, 0, W, D, [(0.0, GROUND), (0.0, top)], self.paint, coat=skin)
        y, t = self.floors * STOREY, 0.15
        self.around(0, 0, W, D, [(0.0, top), (-t, top), (-t, y)], self.trim if not self.block else CONCRETE)
        face(self.out, box(0, 0, W, D), self.ground(y), 0.0, 1, 'Floor', (1, 1, 1, 0.6), (200, gid, 0, 0))
        sides = [int(self._seen(self.walls[i])) for i in (0, 3, 1, 2)]
        if a['top'] == 'tiles':
            self.around(0, 0, W, D, [(0.0, y - 0.06), (0.52, y + 0.0)], self.trim, sides)
            self.around(0, 0, W, D, [(0.52, y + 0.0), (0.0, y + 0.34)], tone(a['clay']), sides, name='Tile')
        elif a['family'] not in ('terracotta', 'cement', 'blocks'):
            self.around(0, 0, W, D, [(0.0, y - 0.46), (0.17, y - 0.36), (0.17, y - SLAB), (0.0, y - SLAB)], self.trim, sides)
        if a['family'] not in ('terracotta', 'cement', 'blocks'):
            for lev in range(1, self.floors):
                self.around(0, 0, W, D, [(0.03, lev * STOREY - SLAB - 0.15), (0.03, lev * STOREY - SLAB)], self.trim, sides)
        if a['pilasters']:
            f = self.walls[0]
            for lev in range(1 if self.shops else 0, self.floors):
                for s in (0.17, W - 0.17):
                    self.flat('Wall', self.side(f).at([[s - 0.16, lev * STOREY], [s + 0.16, lev * STOREY], [s + 0.16, (lev + 1) * STOREY - 0.3], [s - 0.16, (lev + 1) * STOREY - 0.3]], 0.03), self.side(f).n,
                              [[0, lev * STOREY + 0.2], [0.32, lev * STOREY + 0.2], [0.32, (lev + 1) * STOREY], [0, (lev + 1) * STOREY]], (*self.trim, 0.4), (self.finish, gid, 0, 0), self.side(f).s)
        for w in [w for w in self.walls if w.ext and self._seen(w)]:
            F = self.side(w)
            for q in w.holes:
                x0, x1, y0, y1 = q['s'] - q['w'] / 2, q['s'] + q['w'] / 2, w.y + q['y'], w.y + q['y'] + q['h']
                front = w.ax == 'u' and w.ext < 0
                if q['kind'] == 'window':
                    if a['window'] != 'plain' and front and not self.block:
                        self.flat('Wall', F.at([[x0 - 0.13, y0 - 0.08], [x1 + 0.13, y0 - 0.08], [x1 + 0.13, y1 + 0.13], [x0 - 0.13, y1 + 0.13]], 0.02), F.n, [[x0, y0], [x1, y0], [x1, y1], [x0, y1]], (*self.trim, 0.4), (self.finish, gid, 0, 0), F.s)
                    pane, frame, code, bars = self._things_of(q)
                    tw, th = SIZE[pane]
                    no = (q['s'] * 0.37 + y0 * 0.71 + self.id + F.o[0] * 0.13 + F.o[1] * 0.29) % 1.0
                    self.flat('Glass', F.at([[x0, y0], [x1, y0], [x1, y1], [x0, y1]], 0.035), F.n, [[0, 0], [tw, 0], [tw, th], [0, th]], (*self.iron, code), (NO[pane], no * 255, q['w'] / 4 * 255, 255), F.s)
                elif q['kind'] == 'entry':
                    show(self.out, 'door_' + a['door'], F, x0, x1, y0, y1, 0.03, tone(a['doorpaint'], 0.6), gid=self.id)
                elif q['kind'] == 'shop':
                    k = int(q['s'] * 7 + self.seed)
                    show(self.out, 'roller', F, x0, x1, y0, y1, 0.03, tone(SHUTTERS[k % len(SHUTTERS)]), gid=self.id)
        if self.shops:
            F = self.side(self.walls[0])
            self.flat('Wall', F.at([[0, GROUND], [W, GROUND], [W, 3.0], [0, 3.0]], 0.01), F.n, [[0, 0], [W, 0], [W, 3.2], [0, 3.2]], (*tone(a['shop']), 0.4), (self.finish, gid, 0, 0), F.s)
            for q in self.walls[0].holes:
                if q['kind'] == 'shop':
                    self.strip(F, q['s'] - 1.37, q['s'] + 1.37, 2.52, 2.98, 0.10, tone(SIGNS[int(q['s'] * 11 + self.seed) % len(SIGNS)]), leave='lr')
        if self.stairs:                                           # the hut on the roof
            ax, s0, s1, c0, c1 = self.stairs
            u0, v0, u1, v1 = (s0 - 0.14, c0 - 0.14, s1 + TE, c1 + 0.14) if ax == 'u' else (c0 - 0.14, s0 - 0.14, c1 + 0.14, s1 + TE)
            self.around(u0, v0, u1, v1, [(0.0, y), (0.0, y + 2.5)], self.paint, coat=skin)
            if a['top'] == 'tiles':
                half = min(u1 - u0, v1 - v0) / 2
                self.around(u0, v0, u1, v1, [(0.4, y + 2.6), (0.02 - half, y + 2.75 + 0.62 * half)], tone(a['clay']), name='Tile')
            else:
                self.slab(box(u0 - 0.15, v0 - 0.15, u1 + 0.05, v1 + 0.15), y + 2.61, 0.16, self.paint, under=None)
        if self.front == 'arcade' and not self.shops:
            deep = min(2.0, self.gv - 1.0)
            n = max(2, round(W / 2.75))
            F = Frame(self.at(0, 0, -deep), self.dir(1, 0), UP, self.dir(0, -1))
            p = box(0, GROUND, W, STOREY - 0.22)
            for i in range(n):
                p = p.difference(round_top((i + 0.5) * W / n, W / n - 0.40, -1.0, 1.95, 1.95 + min(W / n / 2 - 0.2, 0.8), 4))
            for d, sg in ((0.0, 1), (-0.2, -1)):
                face(self.out, p, F, d, sg, 'Wall', (*self.paint, 0.4), (self.finish, gid, 0, 0), (0, 0.2))
            self.slab(box(-0.12, -deep - 0.22, W + 0.12, 0.0), STOREY - 0.05, 0.18, self.trim)
        elif self.front == 'porch' and not self.shops:
            c = self.entry['s']
            self.slab(box(c - 2.08, -1.98, c + 2.08, 0.0), STOREY - 0.05, 0.45, self.paint)
            for sg in (-1, 1):
                self.around(c + sg * 1.8 - 0.14, -1.84, c + sg * 1.8 + 0.14, -1.56, [(0.0, GROUND), (0.0, 2.75)], self.paint)
        if self.walled:
            u0, v0, u1, v1 = self.plot_box
            H = GROUND + self.yard_high
            col, coat = (rgb('a59c8f'), 255) if a['wall'] == 'blocks' else (self.low, None)
            for i, w in enumerate(self.yard_walls):
                F, gate = self.side(w), i == 0 and self.car
                for x0, x1 in ([(w.s0, self.gate - 1.6), (self.gate + 1.6, w.s1)] if gate else [(w.s0, w.s1)]):
                    self.strip(F, x0, x1, GROUND, H, 0.0, col, leave='b', d0=-w.t, back=True, coat=coat)
            F = self.side(self.yard_walls[0])
            name, col = 'gate_' + a['gate'], tone(a['gatepaint'], 0.6)
            for k in (1, -1):
                if self.car:
                    show(self.out, name, F, self.gate - 1.6, self.gate + 1.6, GROUND, GROUND + 2.3, -0.08 + 0.02 * k, col, k, gid=self.id)
                show(self.out, name, F, self.small - 0.55, self.small + 0.55, GROUND, GROUND + 2.1, 0.02 if k > 0 else -0.18, col, k, gid=self.id)
            if self.car and a['portal'] != 'none':
                for sg in (-1, 1):
                    self.around(self.gate + sg * 1.78 - 0.18, v0 - 0.1, self.gate + sg * 1.78 + 0.18, v0 + 0.26, [(0.0, GROUND), (0.0, H + 0.3)], self.trim if a['pilasters'] or a['portal'] == 'arch' else self.low)
            face(self.out, box(u0, v0, u1, v1).difference(box(0, 0, W, D)), self.ground(GROUND + 0.03), 0.0, 1, 'Floor', (1, 1, 1, 0.55), (160, gid, 0, 0))


from study import SHUTTER as SHUTTERS                        # noqa: E402

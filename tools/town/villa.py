"""A whole plot of the larger town from one of the plans in plans.py: yard
wall, gate, guard room, the villa with its trims, porch and pierced parapet,
and its furniture. The house itself, its breaks and its light are those of the
ruins (tools/ruins). The front of the villa looks along -z.

python3 villa.py <out folder> <type 1-12> <plan a-c> [styles, e.g. 012] [jobs]
writes <type><plan><style>_{open,ruin,shut,far}.ruin:
  open  can be entered, furnished
  ruin  in ruins already when the game begins (it does not break further)
  shut  cannot be entered: outside only, windows with a painted depth
  far   the same outside with nothing but its shape, for the distance
So far it is made for plans with one stair at the right outer wall (3a)."""
import math
import multiprocessing
import os
import sys
import time

import numpy as np
from shapely.geometry import Polygon, box

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '../ruins')]
import blocks                                               # noqa: E402
import light                                                # noqa: E402
import plans                                                # noqa: E402
from furnish import Home                                    # noqa: E402
from house import SLAB, STOREY, TE, TI, House, Room, Wall, rgb   # noqa: E402
from shape import bar, cuboid, face, fallen_blocks, field, noise2  # noqa: E402

KIND = dict(S='salon', M='salon', F='salon', D='salon', B='bed', K='kitchen', W='wash', H='hall', C='hall', T='stair', R='store', A='store', N='bed', O='store')
# from photographs of the quarter: the paint, the trims, the iron, whether the coat is a painted lattice
STYLES = [dict(paint='f1e8d6', trim='d8b070', iron='7d9a92', coat=0),        # white, cream mouldings, sea-green steel
          dict(paint='5c9a80', trim='9a948a', iron='9fa39a', coat=40),       # green lattice, heavy grey frames
          dict(paint='d6a27a', trim='e6d9a8', iron='7489a0', coat=0)]        # rough orange coat, pale vents
def steel(h):
    """A colour for the iron: its shader takes the tint for one not yet made linear, the writer has made it so."""
    return rgb(h) ** (1 / 2.2)


CONCRETE = (0.62, 0.59, 0.54, 0.3)
GROUND = -0.20                                             # the plot below the ground floor


def cells(text):
    """A floor's rooms; the same kind one behind the other and as wide is one room."""
    rooms, w, d = plans.floor(text)
    rooms = [list(r) for r in rooms if r[0] != 'X']
    i = 0
    while i < len(rooms):
        for q in rooms:
            r = rooms[i]
            if q is not r and q[0] == r[0] and q[0] in 'HCT' and abs(q[1] - r[1]) + abs(q[3] - r[3]) < 0.01 and abs(q[2] - r[4]) < 0.01:
                r[4] = q[4]
                rooms.remove(q)
                break
        else:
            i += 1
    return [tuple(r) for r in rooms], w, d


def dividers(rooms, W, D):
    """The inner walls between the rooms: (axis, place, from, to), cut where they meet."""
    lines = {}
    for i, a in enumerate(rooms):
        for b in rooms[i + 1:]:
            for ax, p, q, lo, hi in (('v', 3, 1, 2, 4), ('u', 4, 2, 1, 3)):
                for x, y in ((a, b), (b, a)):
                    s, e = max(x[lo], y[lo]), min(x[hi], y[hi])
                    if abs(x[p] - y[q]) < 0.01 and e - s > 0.01:
                        lines.setdefault((ax, x[p]), []).append([s, e])
    runs = []
    for (ax, c), ss in lines.items():
        ss.sort()
        m = [ss[0][:]]
        for s, e in ss[1:]:
            if s <= m[-1][1] + 0.01:
                m[-1][1] = max(m[-1][1], e)
            else:
                m.append([s, e])
        runs += [(ax, c, s, e) for s, e in m]
    h, out = TI / 2, []
    for ax, c, s, e in runs:
        most = W if ax == 'u' else D
        over = [(q[1], q) for q in runs if q[0] != ax and q[2] - 0.01 <= c <= q[3] + 0.01]
        cuts = [s] + [k for k, q in over if s + 0.01 < k < e - 0.01 and q[2] + 0.01 < c < q[3] - 0.01 and ax == 'u'] + [e]
        for a, b in zip(sorted(cuts), sorted(cuts)[1:]):
            ends = []
            for k, sg in ((a, 1), (b, -1)):
                if k < 0.01 or k > most - 0.01:
                    ends.append(k + sg * TE)
                    continue
                q = [q for kk, q in over if abs(kk - k) < 0.01]
                through = q and (q[0][2] + 0.01 < c < q[0][3] - 0.01 or ax == 'u')
                ends.append(k + sg * h if through else k - sg * h)
            out.append((ax, c, *ends))
    return out


class Villa(House):
    walled, porch, crest, sides = True, True, True, (1, 1, 1)     # a yard; columns before the door; a stepped parapet; yard left, right, behind
    ground_off = 0.0

    def __init__(self, plan, seed, state='open', style=0, y0=0.2):
        self.pw, self.pd, self.back, floors, things = plan
        self.texts = [t for n, t in floors for _ in range(n)]
        self.things, self.state = things.split(), state
        self.style = STYLES[style]
        self.shell, self.bare = state in ('shut', 'far'), state == 'far'
        self.finish = 0 if state == 'ruin' else 20
        self.coat, self.room_coat = self.style['coat'] or self.finish, self.finish
        self.trim = rgb(self.style['trim'])
        self.trims = 0
        rooms, W, D = cells(self.texts[0])
        self.gu, self.gv = (self.pw - W) / 2, self.back      # the house in its plot
        super().__init__((0.0, 0.0), (1, 0), (0, 1), W, D, len(self.texts), seed, y0, {'ruin': 0.8}.get(state, 0.12), 0.35 if state == 'ruin' else 0.12)

    # --- the plan -------------------------------------------------------------------------------------------
    def _plan(self):
        W, D = self.W, self.D
        self.patio, self.block, self.burnt = False, False, self.state == 'ruin'
        self.paint = rgb(self.style['paint'])
        self.ways = []
        h = TI / 2
        for lev, text in enumerate(self.texts):
            rooms, _, _ = cells(text)
            self.walls += [Wall('u', TE / 2, 0, W, lev, -1), Wall('u', D - TE / 2, 0, W, lev, 1),
                           Wall('v', TE / 2, TE, D - TE, lev, -1), Wall('v', W - TE / 2, TE, D - TE, lev, 1)]
            if not self.shell:
                self.walls += [Wall(*q, lev) for q in dividers(rooms, W, D)]
            made = []
            for k, u0, v0, u1, v1 in rooms:
                r = tuple(c + sg * (TE if edge else h) for c, sg, edge in ((u0, 1, u0 < 0.01), (v0, 1, v0 < 0.01), (u1, -1, u1 > W - 0.01), (v1, -1, v1 > D - 0.01)))
                made.append(Room(r, KIND[k], lev))
            self.rooms += made
            self.ways.append(plans.doors(rooms, lev == 0)[0])
            st = [m for m in made if m.kind == 'stair']
            if st and len(self.texts) > 1:
                self.stair = ('u', st[0].r[0], st[0].r[2], st[0].r[1], st[0].r[3])
        y, L = self.floors * STOREY, self.floors
        self.parapet, P = 0.95, 0.15
        self.rails = [Wall('u', P / 2, 0, W, L, -1, self.parapet, P, y), Wall('u', D - P / 2, 0, W, L, 1, self.parapet, P, y),
                      Wall('v', P / 2, P, D - P, L, -1, self.parapet, P, y), Wall('v', W - P / 2, P, D - P, L, 1, self.parapet, P, y)]
        self.hut = []
        if self.stair:
            _, s0, s1, c0, c1 = self.stair
            hh = 2.45
            self.hut = [Wall('u', c0 - h, s0 - TI, s1 + TE, L, 2, hh, TI, y), Wall('u', c1 + h, s0 - TI, s1 + TE, L, 2, hh, TI, y),
                        Wall('v', s1 + TE / 2, c0, c1, L, 2, hh, TE, y), Wall('v', s0 - h, c0, c1, L, 2, hh, TI, y)]
            self.hut[3].holes.append(dict(kind='gap', s=(c0 + c1) / 2, w=0.98, y=0.0, h=2.08))
        if not self.bare:
            self._pierce()

    def _pierce(self):
        """The parapet's pierced panels: along the front, and a stretch of each side."""
        for w, far in ((self.rails[0], self.W), (self.rails[2], 5.2), (self.rails[3], 5.2)):
            n = int((far - 0.4) / 1.25)
            for i in range(n):
                self._screen(w, w.s0 + 0.3 + (far - 0.4) * (i + 0.5) / n, 0.44, 0.92, 0.56)

    def _screen(self, w, s, y, wide, high):
        a, n, m = 0.082, round(wide / 0.23), round(high / 0.28)
        for i in range(n):
            for j in range(m):
                c, d = s + (i + 0.5) * wide / n - wide / 2, y + (j + 0.5) * high / m - high / 2
                w.holes.append(dict(kind='screen', s=c, w=0.0, y=d, h=0.0, cut=Polygon([(c - a, d), (c, d - a * 1.35), (c + a, d), (c, d + a * 1.35)])))

    # --- doors and windows -----------------------------------------------------------------------------------
    def _openings(self):
        for lev, ways in enumerate(self.ways):
            for x, y, o in ways:
                ax, c, s = ('u', y, x) if o == 'h' else ('v', x, y)
                for w in self.walls:
                    if w.lev != lev or w.ax != ax or not (w.s0 < s < w.s1) or abs(w.c - c) > 0.15:
                        continue
                    if w.ext:
                        hub = next(m for m in self.rooms if m.lev == lev and (self._beside(w, m) or (9e9, 0))[0] < s < (self._beside(w, m) or (0, -9e9))[1])
                        w.holes.append(dict(kind='entry', s=s, w=1.16, y=0.0, h=2.2, rooms=(hub, None)))
                        continue
                    m = [q for sg in (-1, 1) for q in self.rooms if (self._beside(w, q) or (0, 0, 0))[2] == sg and self._beside(w, q)[0] - 0.1 < s < self._beside(w, q)[1] + 0.1]
                    if len(m) != 2:
                        continue
                    grand = 'salon' in (m[0].kind, m[1].kind) and 'hall' in (m[0].kind, m[1].kind) and min(self._beside(w, q)[1] - self._beside(w, q)[0] for q in m) > 2.3
                    w.holes.append(dict(kind='arch' if grand else 'door', s=s, w=1.8 if grand else (0.98 if 'wash' in (m[0].kind, m[1].kind) else 1.08), y=0.0, h=2.45 if grand else 2.12, rooms=tuple(m)))
        # the balcony over the door
        self.entry = next(q for q in self.walls[0].holes if q['kind'] == 'entry')
        self.balcony = self.floors > 1
        for w in [w for w in self.walls if w.ext]:
            for m in self.rooms:
                x = self._beside(w, m)
                if not x:
                    continue
                a, b, _ = x
                front = w.ax == 'u' and w.ext < 0
                if self.balcony and front and w.lev == 1 and a < self.entry['s'] < b:
                    w.holes.append(dict(kind='entry', s=self.entry['s'], w=1.16, y=0.0, h=2.2, rooms=(m, None)))
                    continue
                ww, sill, wh = {'wash': (0.55, 1.95, 0.55), 'stair': (0.80, 1.25, 1.35), 'salon': (1.55, 0.88, 1.40)}.get(m.kind, (1.55, 0.88, 1.40) if front else (1.20, 0.95, 1.15))
                n = max(1, int((b - a) / (ww + 1.75))) if b - a > ww + 0.5 else 0
                for i in range(n):
                    s = a + (b - a) * (i + 0.5) / n
                    if all(abs(s - q['s']) > (ww + q['w']) / 2 + 0.3 for q in w.holes):
                        w.holes.append(dict(kind='window', s=s, w=ww, y=sill, h=wh, rooms=(m, None)))
        if self.shell:
            self.inside, self.rooms, self.stairs, self.stair = self.rooms, [], self.stair, None

    def _break(self):
        self.gone = None
        if self.state == 'ruin':
            super()._break()

    # --- drawing -----------------------------------------------------------------------------------------------
    def _emit(self):
        super()._emit()
        if self.shell and self.stairs:                          # (the hut's roof)
            ax, s0, s1, c0, c1 = self.stairs
            self._slab(box(s0 - 0.3, c0 - 0.3, s1 + TE + 0.05, c1 + 0.3) if ax == 'u' else box(c0 - 0.3, s0 - 0.3, c1 + 0.3, s1 + TE + 0.05), self.floors * STOREY + 2.61, 0.16)
        if self.walled:
            self._yard()
        elif not self.bare:
            self._drifts(0.0, 0.0, self.W, self.D, [(q['s'], q['w'] + 0.6) for q in self.walls[0].holes if q['y'] < 0.1], True)
        self._mouldings()
        if not self.bare:
            (self._porch if self.porch else self._step)()

    def _fill(self, w, fr, q, near):
        if self.state == 'ruin' or q['kind'] not in ('window', 'entry') and not self.shell:
            return super()._fill(w, fr, q, near)
        h, out = w.t / 2, (w.ext if abs(w.ext) == 1 else 1)
        a, y0 = q['s'] - q['w'] / 2, q['y']
        g = box(0, 0, q['w'], q['h'])
        if q['kind'] == 'window':
            if self.shell:
                self._glass(fr, a, y0, g, out, h, q)
            else:
                self._panes(fr, q, out * (h - 0.10))
            if not self.bare:
                self._bars(fr, q, out * (h - 0.03))
        elif q['kind'] == 'entry' and not self.shell:
            super()._fill(w, fr, q, near)
        elif q['kind'] in ('entry', 'gap'):                      # shut for good: a steel leaf, boards across it
            c = fr.at([[q['s'], y0 + q['h'] / 2]], out * (h - 0.10))[0]
            self._box(c, fr.s, fr.n * out, (q['w'], q['h'], 0.05), 'Iron', (*steel(self.style['iron']), 1), (0, 0, 0, 0), True)
            if not self.bare:
                for k, y in enumerate((0.75, 1.25, 1.65)):
                    d = fr.s + np.array([0, (-0.12, 0.10, -0.05)[k], 0])
                    d /= np.linalg.norm(d)
                    c = fr.at([[q['s'], y0 + y]], out * (h + 0.02))[0]
                    cuboid(self.out, 'Iron', c, (q['w'] + 0.3, 0.17, 0.03), (*steel('6b5136'), 1), (0, 0, 0, 0), R=np.stack([d, np.cross(fr.n * out, d), fr.n * out], 1))

    def _glass(self, fr, a, y0, g, out, h, q):
        ids = (q['s'] * 0.37 + y0 * 0.71 + self.id + fr.o[0] * 0.13 + fr.o[1] * 0.29) % 1.0
        c = [(0.55, 0.42, 0.30), (0.42, 0.14, 0.13), (0.24, 0.36, 0.40), (0.68, 0.64, 0.54)][int(ids * 97) % 4]
        d = out * (h - 0.10)
        s = fr.s if out > 0 else -fr.s                            # (left to right for who looks at it)
        s = -s if np.dot(np.cross(fr.n * out, s), (0, 1.0, 0)) > 0 else s
        o = fr.at([[a if np.dot(s, fr.s) > 0 else a + q['w'], y0]], d)[0]
        P = [o, o + s * q['w'], o + s * q['w'] + np.array([0, q['h'], 0]), o + np.array([0, q['h'], 0])]
        self.out.add('Glass', P, fr.n * out, [[0, 1, 2], [0, 2, 3]], [[0, 0], [q['w'], 0], [q['w'], q['h']], [0, q['h']]], (*c, 0.5), (0, ids * 255, q['w'] / 4 * 255, 0), s, None, True)

    def _panes(self, fr, q, d):
        """An aluminium sliding window, whole but for a pane here and there."""
        a, b, y0, y1 = q['s'] - q['w'] / 2, q['s'] + q['w'] / 2, q['y'], q['y'] + q['h']
        col = (*steel('a9aba6'), 0.7)
        P = lambda s, y: fr.at([[s, y]], d)[0]
        for s in (a + 0.02, (a + b) / 2, b - 0.02):
            bar(self.out, P(s, y0), P(s, y1), 0.025, col)
        for y in (y0 + 0.02, y1 - 0.02):
            bar(self.out, P(a, y), P(b, y), 0.025, col)
        for i in range(2):
            if self.rng.random() < 0.22:
                continue
            m = a + i * (b - a) / 2
            for side in (1, -1):
                face(self.out, box(m + 0.03, y0 + 0.03, m + (b - a) / 2 - 0.03, y1 - 0.03), fr, d, side, 'Pane', (0.5, 0.56, 0.55, 0.5), (0, 0, 0, 0))

    def _bars(self, fr, q, d):
        a, b, y0, y1 = q['s'] - q['w'] / 2 + 0.02, q['s'] + q['w'] / 2 - 0.02, q['y'] + 0.02, q['y'] + q['h'] - 0.02
        col = (*steel(self.style['iron']), 1.0)
        P = lambda s, y: fr.at([[s, y]], d)[0]
        for y in (y0 + 0.05, (y0 + y1) / 2, y1 - 0.05):
            bar(self.out, P(a, y), P(b, y), 0.011, col, sides=3)
        n = max(3, round((b - a) / 0.14))
        for i in range(n + 1):
            bar(self.out, P(a + (b - a) * i / n, y0), P(a + (b - a) * i / n, y1), 0.008, col, sides=3)
        A, B, up = P(a, y0), P(b, y0), np.array([0, y1 - y0, 0])
        self.out.solid.append(np.array([A, B, B + up, A, B + up, A + up]))

    def _slab(self, p, y, thick, col=None, top=200):
        col = (*self.trim, 0.4) if col is None else col
        fr, gid = self.ground(y), self.id * 255
        from shape import rim
        face(self.out, p, fr, 0.0, 1, 'Floor', (1, 1, 1, 0.45), (top, gid, 0, 0))
        face(self.out, p, fr, -thick, -1, 'Wall', col, (self.finish, gid, 0, 0), (1.3, 2.7))
        rim(self.out, p, fr, -thick, 0.0, 'Wall', lambda m, n: (col, (self.finish, gid, 0, 0)))

    def _band(self, w, y, high, deep, col=None):
        """A moulding along a wall where it still stands; round the corners by the walls along the front."""
        fr = self.frame(w)
        g = self.stand[w].intersection(box(w.s0, y - 0.02, w.s1, y + 0.02))
        for q in (g.geoms if hasattr(g, 'geoms') else [g]):
            if q.is_empty or q.bounds[2] - q.bounds[0] < 0.25:
                continue
            a, _, b, _ = q.bounds
            t = w.t / 2
            if w.ax == 'u':
                a, b = a - (deep if a < 0.01 else 0), b + (deep if b > self.W - 0.01 else 0)
            else:
                a, b = a - (t * 2 if a < w.s0 + 0.01 else 0), b + (t * 2 if b > w.s1 - 0.01 else 0)
            c = fr.at([[(a + b) / 2, y]], w.ext * (t + deep / 2))[0]
            self._box(c, fr.s, fr.n * w.ext, (b - a, high, deep), 'Wall', (*(self.trim if col is None else col), 0.35), (self.finish, self.id * 255, 0, 0))

    def _mouldings(self):
        for w in [w for w in self.walls if w.ext]:
            top = w.lev == self.floors - 1
            self._band(w, STOREY - SLAB - 0.10, 0.16 if top else 0.12, 0.20 if top else 0.07)
            if self.bare:
                continue
            if top:
                self._band(w, STOREY - SLAB - 0.26, 0.14, 0.10)
            if w.lev == 0:
                self._band(w, 0.16, 0.32, 0.035)
            fr, h, out = self.frame(w), w.t / 2, w.ext
            for q in w.holes:
                if q['kind'] != 'window' or w.cutter.intersects(box(q['s'] - q['w'] / 2 - 0.2, q['y'] - 0.2, q['s'] + q['w'] / 2 + 0.2, q['y'] + q['h'] + 0.3)):
                    continue
                m = 0.13 if q['w'] > 0.7 else 0.08
                part = lambda s, y, wide, high, deep: self._box(fr.at([[s, y]], out * (h + deep / 2))[0], fr.s, fr.n * out, (wide, high, deep), 'Wall', (*self.trim, 0.3), (self.finish, self.id * 255, 0, 0))
                for sg in (-1, 1):
                    part(q['s'] + sg * (q['w'] + m) / 2, q['y'] + q['h'] / 2, m, q['h'], 0.045)
                part(q['s'], q['y'] - 0.05, q['w'] + 2 * m + 0.08, 0.10, 0.11)
                part(q['s'], q['y'] + q['h'] + m / 2, q['w'] + 2 * m, m, 0.045)
                if q['w'] > 1.0:
                    part(q['s'], q['y'] + q['h'] + m + 0.05, q['w'] + 2 * m + 0.16, 0.10, 0.17)
        # the parapet's cap: the front one higher in the middle, a step on either side
        for w in self.rails:
            self._band(w, self.parapet - 0.05, 0.10, 0.06)
            fr = self.frame(w)
            g = self.stand[w].intersection(box(w.s0, self.parapet - 0.03, w.s1, self.parapet))
            for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                if not q.is_empty:
                    self._box(fr.at([[(q.bounds[0] + q.bounds[2]) / 2, self.parapet + 0.03]])[0], fr.s, fr.n, (q.bounds[2] - q.bounds[0], 0.06, 0.20), 'Wall', (*self.trim, 0.3), (self.finish, self.id * 255, 0, 0))
        f = self.rails[0]
        c = self.entry['s']
        if self.crest and self.stand[f].buffer(0.05).contains(box(c - 1.7, 0.86, c + 1.7, self.parapet)):
            fr = self.frame(f)
            for wide, y, hi in ((3.3, 0.06, 0.34), (1.9, 0.40, 0.28)):
                self._box(fr.at([[c, self.parapet + y + hi / 2]])[0], fr.s, fr.n, (wide, hi, 0.16), 'Wall', (*self.paint, 0.4), (self.coat, self.id * 255, 0, 0))
                self._box(fr.at([[c, self.parapet + y + hi]])[0], fr.s, fr.n, (wide + 0.12, 0.07, 0.26), 'Wall', (*self.trim, 0.3), (self.finish, self.id * 255, 0, 0))

    def _porch(self):
        """Columns before the door, the balcony on them, two steps."""
        c, deep, wide = self.entry['s'], 1.7, 3.6
        gid = self.id * 255
        trim, wall = (*self.trim, 0.3), (*self.paint, 0.35)
        B = lambda u, y, v, s, col, solid=False, mark=0: self._box(self.at(u, y, v), self.dir(1, 0), self.dir(0, 1), s, 'Wall', col, (mark, gid, 0, 0), solid)
        self._slab(box(c - wide / 2 - 0.15, -deep - 0.3, c + wide / 2 + 0.15, 0), 0.0, 0.2, CONCRETE, 40 * self.tile)
        B(c, -0.15, -deep - 0.45, (2.2, 0.10, 0.32), CONCRETE, mark=128)
        ruin = self.state == 'ruin'
        for sg in (-1, 1):
            u, v = c + sg * wide / 2, -deep
            top = 2.75 if not (ruin and sg > 0) else 1.3
            for y, s, hi in ((0.12, 0.44, 0.24), (top - 0.08, 0.42, 0.16)):
                if hi > 0.2 or top > 2:
                    B(u, y, v, (s, hi, s), trim, mark=self.finish)
            n, R = 10, 0.15                                       # (a round shaft)
            ang = np.arange(n) * 2 * math.pi / n
            for i in range(n):
                p, q = ang[i], ang[(i + 1) % n]
                A, E = np.array([math.cos(p), 0, math.sin(p)]), np.array([math.cos(q), 0, math.sin(q)])
                o = self.at(u, 0.2, v)
                up = np.array([0, top - 0.3, 0])
                N = np.stack([A, E, E, A])
                self.out.add('Wall', [o + A * R, o + E * R, o + E * R + up, o + A * R + up], N, [[0, 1, 2], [0, 2, 3]], [[i * .1, .4], [i * .1 + .1, .4], [i * .1 + .1, top], [i * .1, top]], wall, (self.finish, gid, 0, 0), np.cross((0, 1.0, 0), A + E) / np.linalg.norm(A + E))
        if ruin:                                                  # it has come down on one side
            R = lambda a: np.array([[math.cos(a), -math.sin(a), 0], [math.sin(a), math.cos(a), 0], [0, 0, 1.0]])
            cuboid(self.out, 'Wall', self.at(c, 1.95, -deep / 2 - 0.1), (wide + 0.5, 0.2, deep + 0.3), CONCRETE, (128, gid, 0, 0), R=R(-0.42))
            return
        self._slab(box(c - wide / 2 - 0.25, -deep - 0.25, c + wide / 2 + 0.25, -0.0), STOREY - 0.05, 0.22, trim, 200)
        B(c, 2.87, -deep, (wide + 0.3, 0.26, 0.26), wall, mark=self.finish)
        for sg in (-1, 1):
            B(c + sg * wide / 2, 2.87, -deep / 2, (0.24, 0.26, deep - 0.26), wall, mark=self.finish)
        # the balustrade: pierced, like the parapet
        y = STOREY - 0.05
        r = [Wall('u', -deep - 0.12, c - wide / 2 - 0.12, c + wide / 2 + 0.12, 9, -1, 0.85, 0.12, y)] + [Wall('v', c + sg * (wide / 2 + 0.12), -deep - 0.06, 0.0, 9, sg, 0.85, 0.12, y) for sg in (-1, 1)]
        for w in r:
            n = max(1, round((w.s1 - w.s0) / 1.2))
            for i in range(n):
                self._screen(w, w.s0 + (w.s1 - w.s0) * (i + 0.5) / n, 0.42, 0.92, 0.56)
            self._loose(w)
            fr = self.frame(w)
            self._box(fr.at([[(w.s0 + w.s1) / 2, 0.88]])[0], fr.s, fr.n, (w.s1 - w.s0 + 0.1, 0.07, 0.20), 'Wall', trim, (self.finish, gid, 0, 0))

    def _step(self):
        """A door straight onto the street, or into a narrow yard: a step, a slab over it."""
        c, gid = self.entry['s'], self.id * 255
        self._box(self.at(c, -0.13, -0.24), self.dir(1, 0), self.dir(0, 1), (1.7, 0.16, 0.48), 'Wall', CONCRETE, (128, gid, 0, 0), True)
        if self.state != 'ruin':
            self._slab(box(c - 1.0, -0.75, c + 1.0, 0.0), 2.62, 0.13)

    def _loose(self, w, cutter=None):
        """A wall that is none of the house's."""
        p = w.box()
        for q in w.holes:
            p = p.difference(q['cut'] if 'cut' in q else box(q['s'] - q['w'] / 2, q['y'] - 0.001, q['s'] + q['w'] / 2, q['y'] + q['h']))
        w.cutter = cutter or Polygon()
        self.stand[w] = p.difference(w.cutter)
        self.hut.append(w)
        keep, coat = self.burnt, self.coat
        self.burnt, self.coat = False, self.finish
        self._wall(w, self.stand[w])
        self.burnt, self.coat = keep, coat

    # --- the plot -------------------------------------------------------------------------------------------------
    def _yard(self):
        """The wall round it, the gate, the guard's room, what grows there."""
        u0, v0, u1, v1 = -self.gu, -self.gv, self.pw - self.gu, self.pd - self.gv
        gid, H, T_ = self.id * 255, 2.45, 0.16
        r = self.rng
        plot = box(u0, v0, u1, v1).difference(box(0, 0, self.W, self.D))
        face(self.out, plot, self.ground(GROUND + 0.03), 0.0, 1, 'Floor', (1, 1, 1, 0.55 if self.state != 'ruin' else 0.8), (160, gid, 0, 0), (0, 0), None, True)
        left, right, behind = self.sides
        walls = [Wall('u', v0 + T_ / 2, u0, u1, 9, -1, H, T_, GROUND), Wall('v', u0 + T_ / 2, v0 + T_, v1 - T_ if left and behind else (v1 if left else 0.0), 9, -1, H, T_, GROUND),
                 Wall('v', u1 - T_ / 2, v0 + T_, v1 - T_ if right and behind else (v1 if right else 0.0), 9, 1, H, T_, GROUND)]
        walls += [Wall('u', v1 - T_ / 2, a, b, 9, 1, H, T_, GROUND) for a, b in ([(u0, u1)] if behind else [(u0, 0.0)] * left + [(self.W, u1)] * right)]
        f = walls[0]
        # the car's gate at the side with more room, the small door before the house's own
        e, room = self.entry['s'], self.gv > 4.4 or right and u1 - self.W > 3.0 or u1 - u0 > 13
        self.gate = u1 - 2.35 if u1 - e >= e - u0 else u0 + 2.35
        self.car = bool(room and abs(self.gate - e) > 3.2)
        f.holes += [dict(kind='gate', s=self.gate, w=3.2, y=0.0, h=H + 0.1)] * self.car + [dict(kind='gate', s=e, w=1.1, y=0.0, h=2.1)]
        if not self.bare:
            for s in np.arange(u0 + 1.0, u1 - 0.6, 1.5):          # a strip of pierced blocks near the top
                if all(abs(s - q['s']) > q['w'] / 2 + 0.75 for q in f.holes if q['kind'] == 'gate'):
                    self._screen(f, s, 2.0, 1.15, 0.28)
        for i, w in enumerate(walls):
            cut = None
            if self.state == 'ruin':
                sd = self.seed + i
                hit = w.s0 + (w.s1 - w.s0) * r.uniform(0.2, 0.8)
                cut = fallen_blocks(w.box(), lambda s, y, sd=sd, hit=hit: (np.abs(s - hit) < 1.5 * (0.4 + noise2(y * 1.1, y * 0 + 2, sd)) * (0.35 + y / 2.0)) | (y > 1.5 + 2.2 * noise2(s * 0.35, s * 0 + 5, sd)))
            self._loose(w, cut)
            if self.bare:
                continue
            fr = self.frame(w)
            g = self.stand[w].intersection(box(w.s0, H - 0.04, w.s1, H))
            for q in (g.geoms if hasattr(g, 'geoms') else [g]):
                if not q.is_empty and q.bounds[2] - q.bounds[0] > 0.2:
                    self._box(fr.at([[(q.bounds[0] + q.bounds[2]) / 2, H + 0.04]])[0], fr.s, fr.n, (q.bounds[2] - q.bounds[0], 0.08, 0.26), 'Wall', (*self.trim, 0.3), (self.finish, gid, 0, 0))
        if self.bare and self.car:
            c = self.at(self.gate, GROUND + 1.15, v0 + T_ / 2)
            self._box(c, self.dir(1, 0), self.dir(0, 1), (3.1, 2.2, 0.05), 'Iron', (*steel(self.style['iron']), 1), (0, 0, 0, 0), True)
        elif not self.bare:
            for s in (self.gate - 1.78, self.gate + 1.78) if self.car else ():        # the gate's posts
                self._box(self.at(s, GROUND + 1.35, v0 + T_ / 2), self.dir(1, 0), self.dir(0, 1), (0.36, 2.7, 0.36), 'Wall', (*self.paint, 0.15), (self.finish, gid, 0, 0))
                self._box(self.at(s, GROUND + 2.74, v0 + T_ / 2), self.dir(1, 0), self.dir(0, 1), (0.48, 0.10, 0.48), 'Wall', (*self.trim, 0.15), (self.finish, gid, 0, 0))
            swing = dict(open=(1.25, 0.12), shut=(0.0, 0.0), ruin=(0.5, None))[self.state]
            for sg, a in zip((-1, 1), swing):
                if a is not None and self.car:
                    self._leaf(self.gate + sg * 1.58, v0 + T_ / 2, 1.55, 2.25, -sg, a)
            if self.state != 'ruin':
                self._leaf(self.entry['s'] - 0.53, v0 + T_ / 2, 1.05, 2.05, 1, 1.35 if self.state == 'open' else 0.0)
        if not self.bare:
            self._drifts(u0, v0, u1, v1, [(q['s'], q['w']) for q in f.holes if q['kind'] == 'gate'])
        if self.gv > 3.6 and e - u0 > 4.2 and (not self.car or self.gate > e):
            self._guard(u0 + T_, v0 + T_)
        if self.state != 'far':
            green, n_porch = self.state != 'ruin', self.porch
            for s in np.arange(u0 + 0.9, self.entry['s'] - 1.2, 1.7):     # bushes along the foot of the wall, on the street
                if r.random() < (0.5 if green else 0.3):
                    self.put_out(str(r.choice(['bush_green_c'] if green else ['shrub_dry_d', 'bush_c'])), s, GROUND, v0 - 0.45, r.uniform(0.9, 1.5))
            for n, u, v in [q for q in (('pot_plant', self.entry['s'] - 1.4, -1.2), ('pot_plant', self.entry['s'] + 1.4, -1.2), ('gas_bottle', self.W + 0.8, self.D - 1.0), ('drum_blue_plastic', self.W + 1.0, self.D - 2.2), ('plastic_chair', u0 + 3.4, v0 + 1.6), ('aircon', self.W + 0.22, 2.0), ('tyre', -0.8, self.D - 1.5), ('crate_wood', -0.9, self.D - 3.0)) if (q[1] > 0 or left and u0 < -1.4) and (q[1] < self.W or right and u1 > self.W + 1.5) and (n_porch or q[0] != 'pot_plant')]:
                y = GROUND + 0.03 if n not in ('pot_plant', 'aircon') else (0.0 if n == 'pot_plant' else 2.5)
                if (n != 'aircon' or self.state != 'ruin') and r.random() < 0.85:
                    self.put_out(n, u, y, v, 1.0, math.pi / 2 if n == 'aircon' else None)

    def _drifts(self, u0, v0, u1, v1, gates, bare=False):
        """The sand the wind has laid against the walls: along the street, at the back, beside the house."""
        k = 1.5 if self.state == 'ruin' else 1.0
        for ax, c, a, b, way, high, reach, gaps in [('u', v0, u0 + 0.02, u1 - 0.02, -1, 0.42, 1.8, gates)] if bare else (('u', v0, u0 + 0.02, u1 - 0.02, -1, 0.50, 2.6, gates), ('u', v1 - 0.16, u0 + 0.2, u1 - 0.2, -1, 0.42, min(1.9, v1 - self.D - 0.3), ()),
                                                    ('v', u0 + 0.16, v0 + 3.0, v1 - 0.2, 1, 0.40, min(1.7, -u0 - 0.3), ()), ('u', -0.03, 0.0, self.W, -1, 0.16, 1.1, [(self.entry['s'], 4.6)])):
            if reach < 0.5:
                continue
            s = np.linspace(a, b, max(6, int((b - a) / 0.45)))
            d = np.linspace(0, 1, 8) ** 1.4 * reach
            X, Z = np.meshgrid(s, d)
            sd = self.seed + int(c * 10)
            A = k * high * (0.25 + 1.25 * noise2(X * 0.33, X * 0 + 4, sd)) * (0.85 + 0.3 * noise2(X * 1.3, Z * 1.3, sd + 1))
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

    def _leaf(self, u, v, wide, high, way, a):
        """A leaf of sheet steel hinged at u, with a frame, a cross and spikes; it opens inwards."""
        col = (*steel(self.style['iron']), 1.0)
        s = self.dir(way * math.cos(a), math.sin(a))
        n = np.cross(s, (0, 1.0, 0))
        o = self.at(u, GROUND + 0.08, v)
        P = lambda x, y, d=0.0: o + s * x + n * d + np.array([0, y, 0])
        c = P(wide / 2, high / 2)
        cuboid(self.out, 'Iron', c, (wide, high, 0.012), col, (0, 0, 0, 0), R=np.stack([s, (0, 1.0, 0), n], 1), solid=True)
        pale = (*np.minimum(np.array(col[:3]) * 1.12 + 0.05, 1), 1.0)
        for d in (0.02, -0.02):
            for p, q in (((0, 0), (wide, 0)), ((0, high), (wide, high)), ((0, 0), (0, high)), ((wide, 0), (wide, high)), ((0, high * .5), (wide, high * .5)),
                         ((wide * .5, high * .56), (wide * .85, high * .75)), ((wide * .85, high * .75), (wide * .5, high * .94)), ((wide * .5, high * .94), (wide * .15, high * .75)), ((wide * .15, high * .75), (wide * .5, high * .56))):
                bar(self.out, P(*p, d), P(*q, d), 0.022, pale if p[0] and q[0] and p[0] != wide else col)
        for i in range(int(wide / 0.14)):
            bar(self.out, P(0.07 + i * 0.14, high), P(0.07 + i * 0.14, high + 0.14), 0.008, col, sides=3)

    def _guard(self, u, v):
        if 'guard' not in self.things:
            return
        w, d, hi, t = 2.4, 2.4, 2.5, 0.14
        ws = [Wall('v', u + w - t / 2, v, v + d, 9, 1, hi, t, GROUND + 0.03), Wall('u', v + d - t / 2, u, u + w - t, 9, 1, hi, t, GROUND + 0.03)]
        ws[0].holes.append(dict(kind='gate', s=v + 1.75, w=0.9, y=0.0, h=2.05))
        if not self.bare:
            ws[0].holes.append(dict(kind='gate', s=v + 0.7, w=0.6, y=1.1, h=0.6))
        for q in ws:
            self._loose(q)
        if self.state != 'ruin':
            self._slab(box(u - 0.16, v - 0.16, u + w + 0.15, v + d + 0.15), GROUND + hi + 0.17, 0.14)
        if self.state == 'open':
            self.props.append(['matla', self.at(u + 0.6, GROUND + 0.04, v + 1.2).round(3).tolist(), 1.57, 1.0, [0.5, 0.35, 0.3, 0.4], 0.0, 0.0])


class Fitted(Villa):
    """A house for any outline of the map: the rooms are drawn to its size
    (tools/ruins/house.py), the front is a villa's. yard: metres of it to the
    left, before, to the right, behind."""

    def __init__(self, o, U, V, W, D, floors, seed, state='open', style=0, y0=0.2, yard=(0, 0, 0, 0), shops=False, clear=None):
        self.texts, self.state, self.shops = None, state, shops
        self.things = ['guard'] if seed % 3 == 0 else []
        self.style = STYLES[style]
        self.shell, self.bare = state in ('shut', 'far'), state == 'far'
        self.plain = self.bare
        self.finish = 0 if state == 'ruin' else 20
        self.coat, self.room_coat = self.style['coat'] or self.finish, self.finish
        self.trim = rgb(self.style['trim'])
        l, f, r, b = yard
        self.walled = f >= 1.6
        self.gu, self.gv, self.pw, self.pd = l, f, l + W + r, f + D + b
        self.sides = (int(l > 0.6), int(r > 0.6), int(b > 0.6))
        self.crest, self.pierced = seed % 7 < 3, seed % 5 < 3
        self.want = clear
        House.__init__(self, o, U, V, W, D, floors, seed, y0, {'ruin': 0.8}.get(state, 0.12), 0.35 if state == 'ruin' else 0.12, clear)

    def _plan(self):
        if min(self.W, self.D) < 5.6 or self.W < 4.2:            # one room
            W, D = self.W, self.D
            self.patio = False
            self.walls = [Wall('u', TE / 2, 0, W, 0, -1), Wall('u', D - TE / 2, 0, W, 0, 1), Wall('v', TE / 2, TE, D - TE, 0, -1), Wall('v', W - TE / 2, TE, D - TE, 0, 1)]
            self.rooms = [Room((TE, TE, W - TE, D - TE), 'store', 0)]
            P, y = 0.15, STOREY
            self.floors = 1
            self.rails = [Wall('u', P / 2, 0, W, 1, -1, 0.5, P, y), Wall('u', D - P / 2, 0, W, 1, 1, 0.5, P, y), Wall('v', P / 2, P, D - P, 1, -1, 0.5, P, y), Wall('v', W - P / 2, P, D - P, 1, 1, 0.5, P, y)]
            self.hut, self.parapet, self.crest, self.pierced = [], 0.5, False, False
        else:
            House._plan(self)
            self.parapet = 0.95
            for w in self.rails:
                w.h = 0.95
        self.block, self.burnt = False, self.state == 'ruin' and self.seed % 2 == 0
        self.paint = rgb(self.style['paint'])
        if self.pierced and not self.bare:
            self._pierce()

    def _openings(self):
        House._openings(self)
        f = self.walls[0]
        self.entry = e = next(q for q in f.holes if q['kind'] == 'entry')
        self.porch = self.walled and self.gv >= 2.9 and 2.1 < e['s'] < self.W - 2.1
        self.balcony = self.porch and self.floors > 1
        if self.balcony:
            g = self.walls[[w.lev for w in self.walls].index(1)]
            m = [m for m in self.rooms if m.lev == 1 and m.r[1] < 0.3 and m.r[0] + 0.7 < e['s'] < m.r[2] - 0.7]
            g.holes = [q for q in g.holes if abs(q['s'] - e['s']) > 0.9 + q['w'] / 2]
            if m:
                g.holes.append(dict(kind='entry', s=e['s'], w=1.16, y=0.0, h=2.2, rooms=(m[0], None)))
        if self.shops:                                            # roller shutters along the street
            f.holes = [e]
            for m in [m for m in self.rooms if m.lev == 0]:
                x = self._beside(f, m)
                n = int((x[1] - x[0]) / 3.1) if x else 0
                for i in range(n):
                    s = x[0] + (x[1] - x[0]) * (i + 0.5) / n
                    if abs(s - e['s']) > 2.1:
                        f.holes.append(dict(kind='shop', s=s, w=2.5, y=0.0, h=2.5, rooms=(m, None)))
        if self.shell:
            self.rooms, self.stairs, self.stair = [], self.stair, None
            self.walls = [w for w in self.walls if w.ext]

    def _fill(self, w, fr, q, near):
        if q['kind'] != 'shop':
            return super()._fill(w, fr, q, near)
        # ribs of sheet steel, down, or up part of the way
        up = 0.0 if self.shell else [0.0, 0.0, 1.35, 2.2][int(self.rng.integers(4))]
        n = 1 if self.bare else 14
        y = np.linspace(up, q['h'], n + 1)
        col = (*steel(['8fa3a8', '6f8f7c', 'a8987c', '7d8794'][int(q['s'] * 7 + self.seed) % 4]), 1.0)
        for i in range(n):
            d0, d1 = (-0.05, -0.05) if n == 1 else ((-0.045, -0.075) if i % 2 else (-0.075, -0.045))
            for side in ((-1,) if self.shell else (-1, 1)):
                P = fr.at([[q['s'] - q['w'] / 2, y[i]], [q['s'] + q['w'] / 2, y[i]]], d0).tolist() + fr.at([[q['s'] + q['w'] / 2, y[i + 1]], [q['s'] - q['w'] / 2, y[i + 1]]], d1).tolist()
                N = fr.n * side + np.array([0, 0.45 * side * (1 if d1 > d0 else -1) * (n > 1), 0])
                self.out.add('Iron', P, N / np.linalg.norm(N), [[0, 1, 2], [0, 2, 3]], [[0, 0], [q['w'], 0], [q['w'], .2], [0, .2]], col, (0, 0, 0, 0), fr.s, None, True)
        if not self.bare:                                         # the box it rolls into, and the board over it
            self._box(fr.at([[q['s'], q['h'] + 0.28]], -0.19)[0], fr.s, fr.n, (q['w'] + 0.3, 0.62, 0.12), 'Iron', (*steel(['a8503c', '3f7a5a', '3d6a94', 'c9a040', 'd8d2c2'][int(q['s'] * 11 + self.seed) % 5]), 1.0), (0, 0, 0, 0))


def make(job):
    out, name, plan, state, style, seed = job
    t = time.time()
    h = Villa(plan, seed, state, style)
    if state != 'far':
        Home(h)
    g = 200.0
    atlas = sheet = None
    rooms = []
    if h.out.charts:
        atlas, sheet, tr = light.bake(h.out, np.array([[[-g, 0, -g], [g, 0, -g], [g, 0, g]], [[-g, 0, -g], [g, 0, g], [-g, 0, g]]], float), 64)
        light.lamps(tr, [p for p in h.props if len(p[4]) < 4 or p[4][3] == 0.3])
        for m in h.rooms:
            u0, v0, u1, v1 = m.r
            rooms.append(dict(at=h.at((u0 + u1) / 2, m.lev * STOREY, (v0 + v1) / 2).round(2).tolist(), size=[round(m.w, 2), round(m.d, 2)], kind=m.kind, lev=m.lev))
    doors = [{k: (v.round(3).tolist() if hasattr(v, 'round') else v) for k, v in d.items()} for d in h.doors]
    name = '%s%d' % (name, style)
    size = blocks.write(os.path.join(out, '%s_%s.ruin' % (name, state)), h.out, dict(props=h.props, doors=doors, loot=h.loot, rooms=rooms, flights=getattr(h, 'flights', [])), atlas, sheet)
    n = {k: sum(len(q) for q in s['T']) for k, s in h.out.surf.items()}
    return '%s_%s: %d triangles %s, %d things, %d places for loot, %d doors, %d KB, %.0f s' % (name, state, sum(n.values()), n, len(h.props), len(h.loot), len(doors), size // 1024, time.time() - t)


if __name__ == '__main__':
    out, kind, abc = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    styles = sys.argv[4] if len(sys.argv) > 4 else '012'
    jobs = [(out, '%d%s' % (kind, abc), plans.T[kind - 1][1]['abc'.index(abc)], s, int(y), 100 * kind + 'abc'.index(abc) + 7 + 31 * int(y)) for y in styles for s in ('open', 'ruin', 'shut', 'far')]
    with multiprocessing.get_context('fork').Pool(int(sys.argv[5]) if len(sys.argv) > 5 else 3) as pool:
        for line in pool.imap(make, jobs):
            print(line)

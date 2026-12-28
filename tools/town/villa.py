"""A whole plot of the larger town from one of the plans in plans.py: yard
wall, gate, guard room, the villa and its furniture. The house itself, its
breaks and its light are those of the ruins (tools/ruins), what it wears comes
from the study of the streets (study.py) and is drawn by facade.py. The front
of the villa looks along -z.

python3 villa.py <out folder> <type 1-12> <plan a-c> [styles, e.g. 012: the families of STYLES] [jobs]
writes <type><plan><style>_{open,ruin,shut,far}.ruin:
  open  can be entered, furnished
  ruin  in ruins already when the game begins (it does not break further)
  shut  cannot be entered: outside only, windows with a painted depth
  far   the same outside with nothing but its shape, for the distance
So far it is made for plans with one stair at the right outer wall (3a)."""
import multiprocessing
import os
import sys
import time

import numpy as np
from shapely.geometry import box

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '../ruins')]
import blocks                                               # noqa: E402
import light                                                # noqa: E402
import plans                                                # noqa: E402
import study                                                # noqa: E402
from facade import WRECK, Facade                            # noqa: E402
from furnish import Home                                    # noqa: E402
from house import STOREY, TE, TI, House, Room, Wall         # noqa: E402

KIND = dict(S='salon', M='salon', F='salon', D='salon', B='bed', K='kitchen', W='wash', H='hall', C='hall', T='stair', R='store', A='store', N='bed', O='store')
STYLES = ('lace', 'lattice', 'terracotta', 'ochre', 'yellow', 'sand', 'cement', 'blue', 'rose', 'blocks')      # which family of study.py the test houses wear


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


class Villa(Facade):
    walled, sides = True, (1, 1, 1)                               # a yard; to the left, to the right, behind

    def __init__(self, plan, seed, state='open', style=0, y0=0.2):
        self.pw, self.pd, self.back, floors, things = plan
        self.texts = [t for n, t in floors for _ in range(n)]
        self.things, self.state = things.split(), state
        self.shell, self.bare = state in ('shut', 'far'), state == 'far'
        self.put_on(study.wear(seed, len(self.texts), 200.0, yard=5.0, family=STYLES[style]))
        self.front = self.wear['front']
        rooms, W, D = cells(self.texts[0])
        self.gu, self.gv = (self.pw - W) / 2, self.back      # the house in its plot
        super().__init__((0.0, 0.0), (1, 0), (0, 1), W, D, len(self.texts), seed, y0, {'ruin': 0.8}.get(state, 0.12), 0.35 if state == 'ruin' else 0.12)

    # --- the plan -------------------------------------------------------------------------------------------
    def _plan(self):
        W, D = self.W, self.D
        self.patio = False
        self.colours()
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
        self._roof_edge()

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
        self._shape_openings()
        self._plot()
        if self.shell:
            self.inside, self.rooms, self.stairs, self.stair = self.rooms, [], self.stair, None

    def _break(self):
        self.gone = None
        if self.state == 'ruin':
            super()._break()


class Fitted(Villa):
    """A house for any outline of the map: the rooms are drawn to its size
    (tools/ruins/house.py), the front is a villa's. yard: metres of it to the
    left, before, to the right, behind."""

    def __init__(self, o, U, V, W, D, floors, seed, state='open', wear=None, y0=0.2, yard=(0, 0, 0, 0), shops=False, clear=None, dmg=None, sand=None, damp=0.0, kept=None):
        """dmg, sand, damp: how far it is gone (tools/ruins/city.py); kept: its coat is still whole but for patches."""
        self.texts, self.state, self.shops, self.kept = None, state, shops, kept
        dmg = {'ruin': 0.8}.get(state, 0.12) if dmg is None else dmg
        self.wreck = state == 'ruin' and dmg >= WRECK
        self.things = ['guard'] if seed % 3 == 0 else []
        self.shell, self.bare = state in ('shut', 'far'), state == 'far'
        self.plain = self.bare
        l, f, r, b = yard
        self.put_on(wear or study.wear(seed, floors, W * D, shops=shops, yard=f))
        self.walled = f >= 1.6
        self.gu, self.gv, self.pw, self.pd = l, f, l + W + r, f + D + b
        self.sides = (int(l > 0.6), int(r > 0.6), int(b > 0.6))
        House.__init__(self, o, U, V, W, D, floors, seed, y0, dmg, (0.35 if state == 'ruin' else 0.12) if sand is None else sand, clear, damp)

    def _plan(self):
        if min(self.W, self.D) < 5.6 or self.W < 4.2:            # one room
            W, D = self.W, self.D
            self.patio = False
            self.walls = [Wall('u', TE / 2, 0, W, 0, -1), Wall('u', D - TE / 2, 0, W, 0, 1), Wall('v', TE / 2, TE, D - TE, 0, -1), Wall('v', W - TE / 2, TE, D - TE, 0, 1)]
            self.rooms = [Room((TE, TE, W - TE, D - TE), 'store', 0)]
            P, y = 0.15, STOREY
            self.floors = 1
            self.rails = [Wall('u', P / 2, 0, W, 1, -1, 0.5, P, y), Wall('u', D - P / 2, 0, W, 1, 1, 0.5, P, y), Wall('v', P / 2, P, D - P, 1, -1, 0.5, P, y), Wall('v', W - P / 2, P, D - P, 1, 1, 0.5, P, y)]
            self.hut = []
        else:
            House._plan(self)
        self.colours()
        self._roof_edge()

    def _openings(self):
        House._openings(self)
        f = self.walls[0]
        self.entry = e = next(q for q in f.holes if q['kind'] == 'entry')
        self.front = self.wear['front']
        if self.front == 'porch' and not (self.walled and self.gv >= 2.9 and 2.1 < e['s'] < self.W - 2.1) or self.front == 'arcade' and not (self.walled and self.gv >= 2.9 and self.W > 6.5) or self.shops:
            self.front = 'step'
        self.balcony = self.front in ('porch', 'arcade') and self.floors > 1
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
        self._shape_openings()
        if self.walled:
            self._plot()
        self.stairs = self.stair
        if self.shell:
            self.rooms, self.stair = [], None
            self.walls = [w for w in self.walls if w.ext]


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
            rooms.append(dict(at=h.at((u0 + u1) / 2, m.lev * STOREY, (v0 + v1) / 2).round(2).tolist(), size=[round(m.w, 2), round(m.d, 2)], yaw=0.0, kind=m.kind, lev=m.lev))
    doors = [{k: (v.round(3).tolist() if hasattr(v, 'round') else v) for k, v in d.items()} for d in h.doors]
    name = '%s%d' % (name, style)
    size = blocks.write(os.path.join(out, '%s_%s.ruin' % (name, state)), h.out, dict(props=h.props, doors=doors, loot=h.loot, rooms=rooms, flights=getattr(h, 'flights', [])), atlas, sheet)
    n = {k: sum(len(q) for q in s['T']) for k, s in h.out.surf.items()}
    return '%s_%s: %d triangles %s, %d things, %d places for loot, %d doors, %d KB, %.0f s' % (name, state, sum(n.values()), n, len(h.props), len(h.loot), len(doors), size // 1024, time.time() - t)


if __name__ == '__main__':
    out, kind, abc = sys.argv[1], int(sys.argv[2]), sys.argv[3]
    styles = sys.argv[4] if len(sys.argv) > 4 else '012'
    os.makedirs(out, exist_ok=True)
    jobs = [(out, '%d%s' % (kind, abc), plans.T[kind - 1][1]['abc'.index(abc)], s, int(y), 100 * kind + 'abc'.index(abc) + 7 + 31 * int(y)) for y in styles for s in ('open', 'ruin', 'shut', 'far')]
    with multiprocessing.get_context('fork').Pool(int(sys.argv[5]) if len(sys.argv) > 5 else 3) as pool:
        for line in pool.imap(make, jobs):
            print(line)

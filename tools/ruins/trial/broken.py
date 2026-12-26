"""A trial, not the game's: the same houses (tools/ruins/house.py), their breaks made in layers: what stands is the
concrete frame; its filling of hollow blocks breaks through the blocks; the coat comes off in plates farther than the
blocks; what fell lies under the hole. Why and what it costs: docs/BROKEN_WALLS.md.
  python3 tools/ruins/trial/broken.py <out.ruin> W D floors seed dmg sand      (FAR=1: as it is drawn from 40 m on)"""
import math, os, sys, time
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import numpy as np
import shapely
from shapely.geometry import LineString, MultiPoint, Point, Polygon, box
import blocks, light
import house as HS
from furnish import Home
from house import CLEAR, INSIDE, SLAB, STOREY, TE, TI, House, rgb
from shape import Frame, _hash, face, field, held, noise2, polys, rim, soot, triangles

COAT, SHELL, POST = 0.02, 0.034, 0.22
CELLS = ((0.036, 0.182), (0.218, 0.364))
BW, BH = 0.40, 0.20
BARE = (0.500, 0.490, 0.462)
COATED, CONCRETE, BLOCKS, FRESH, DARK, RUST = 0, 128, 255, 160, 96, 48


FAR = os.environ.get('FAR') == '1'
COUNT = {}
WHAT = ['']
def quad(out, P, N, uv, col, mark, tan=(1.0, 0, 0)):
    COUNT[WHAT[0]] = COUNT.get(WHAT[0], 0) + 2
    c = np.asarray(col, float)
    out.add('Wall', P, N, [[0, 1, 2], [0, 2, 3]], uv, c if c.ndim == 2 else np.tile(c, (4, 1)), mark, tan)


def _face(out, p, *a, **k):
    n = sum(len(t) for v in out.surf.values() for t in v['T'])
    HF(out, p, *a, **k)
    w = 'coat' if a[5][0] == COATED else 'bare'
    COUNT[w] = COUNT.get(w, 0) + sum(len(t) for v in out.surf.values() for t in v['T']) - n


HF = face
face = _face


def grey(*k):
    return np.array([[q, q, q, 0.15] for q in k])


def rough(p, amp, seed, step=0.045):
    if FAR:
        return shapely.union_all([q.simplify(0.05) for q in polys(p)]) if polys(p) else Polygon()
    """An outline as it breaks: small bites along it."""
    out = []
    for q in polys(p):
        q = shapely.segmentize(q, step)
        def ring(r):
            c = np.asarray(r.coords)[:-1]
            n = (noise2(c[:, 0] * 23, c[:, 1] * 23, seed) - 0.5) * 2 * amp
            m = (noise2(c[:, 0] * 23 + 50, c[:, 1] * 23, seed + 1) - 0.5) * 2 * amp
            return np.stack([c[:, 0] + n, c[:, 1] + m], 1)
        g = Polygon(ring(q.exterior), [ring(r) for r in q.interiors if r.length > 0.2]).buffer(0)
        out.append(g.simplify(0.008))
    return shapely.union_all(out) if out else Polygon()


class Broken(House):
    # --- what stands -------------------------------------------------------------------------------
    def _posts(self):
        """The frame: a post in every corner and wherever a wall meets the outside."""
        P = [(TE / 2, TE / 2), (self.W - TE / 2, TE / 2), (TE / 2, self.D - TE / 2), (self.W - TE / 2, self.D - TE / 2)]
        for w in self.walls:
            if not w.ext:
                for s in (w.s0, w.s1):
                    u, v = w.uv(s)
                    for e in self.walls:
                        if e.ext and e.lev == w.lev and e.ax != w.ax:
                            a = u if e.ax == 'v' else v
                            if abs(a - e.c) < 0.25:
                                P.append((e.c, v) if e.ax == 'v' else (u, e.c))
        out = []
        for p in P:
            if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 0.9 for q in out):
                out.append(p)
        return out

    def _on(self, w):
        """The posts in a wall: (from, to) along it."""
        o = []
        for u, v in self.posts:
            s, d = (u, v) if w.ax == 'u' else (v, u)
            if abs(d - w.c) < 0.12 and w.s0 - 0.15 < s < w.s1 + 0.15:
                a, b = max(w.s0, s - POST / 2), min(w.s1, s + POST / 2)
                if s < w.s0 + 0.2:
                    a, b = w.s0, w.s0 + POST - 0.02
                if s > w.s1 - 0.2:
                    a, b = w.s1 - POST + 0.02, w.s1
                if b - a > 0.05:
                    o.append((a, b, u, v))
        return o

    def _deep(self, w):
        """How far inside the damage a place is (metres; below 0: it stands)."""
        def g(s, y):
            s, y = np.asarray(s, float), np.asarray(y, float)
            u, v = w.uv(s)
            f = np.full(np.broadcast(s, y).shape, -9.0)
            for bu, bv, by, rad, sd in self.blasts:
                dy = w.y + y - by
                q = np.sqrt((u - bu) ** 2 + (v - bv) ** 2 + (dy * 0.85) ** 2)
                f = np.maximum(f, rad * (0.80 + 0.42 * noise2(s * 1.3, y * 1.5, sd)) - q + 0.16 * np.clip(dy, -0.5, 2.0))
            if self.gone is not None and w.lev >= self.floors - 1 and w not in self.hut:
                lim = self._limit(u, v) - (STOREY if w.lev == self.floors else 0.0)
                f = np.maximum(f, (y - lim) * 0.7 + (noise2(s * 1.9, y * 0.4, 77) - 0.5) * 0.5)
            return f
        return g

    def _fall(self, w, extra=None):
        """What has fallen out of a wall: block by block, some of them broken through."""
        g = self._deep(w)
        sd = int(self.seed * 31 + w.c * 97 + w.lev * 7 + (3 if w.ax == 'u' else 0))
        n = int(np.ceil(w.h / BH))
        m0, m1 = int(np.floor(w.s0 / BW)) - 1, int(np.ceil(w.s1 / BW)) + 1
        kept = {}
        opening = shapely.union_all([box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h']) for q in w.holes]) if w.holes else Polygon()
        cells, state = {}, {}
        for k in range(n):
            off = BW * 0.5 * (k % 2)
            for i in range(m0, m1):
                x0 = off + i * BW
                if x0 + BW < w.s0 - 0.01 or x0 > w.s1 + 0.01:
                    continue
                c = float(g(x0 + BW / 2, k * BH + BH / 2))
                if extra is not None:
                    c = max(c, float(extra(x0 + BW / 2, k * BH + BH / 2)))
                h = float(_hash(i, k, sd))
                e = 0.17
                if c > e or (c > -e and h < 0.24):
                    state[k, i] = 0
                elif c > -e and h > 0.46:
                    state[k, i] = 1                       # broken through
                else:
                    state[k, i] = 2
                cells[k, i] = x0
        beside = lambda k, i: [(k, i - 1), (k, i + 1)] + [(k + d, i + e) for d in (-1, 1) for e in ((-1, 0) if k % 2 == 0 else (0, 1))]
        for _ in range(2):
            for q in [q for q in state if state[q] < 2]:
                c = float(g(cells[q] + BW / 2, q[0] * BH + BH / 2))
                if c < 0.10 and sum(state.get(b, 2) == 0 for b in beside(*q)) < (2 if state[q] == 0 else 1):
                    state[q] = 2
        # nothing hangs in the air: from below up, a block needs something under it, or a neighbour each side
        def under(k, i):
            if k == 0:
                return 1.0
            a = [(k - 1, i - 1 if k % 2 == 0 else i), (k - 1, i if k % 2 == 0 else i + 1)]
            t = 0.0
            for q in a:
                if q not in state:
                    t += 0.5
                elif opening.contains(Point(cells[q] + BW / 2, q[0] * BH + 0.1)):
                    t += 0.5
                else:
                    t += [0.0, 0.25, 0.5][state[q]]
            return t
        for k in range(1, n):
            row = [q for q in state if q[0] == k]
            for q in row:
                if state[q] and under(*q) < 0.24 and not (float(_hash(q[1], q[0], sd + 9)) < 0.30 and under(q[0], q[1]) > 0.0):
                    state[q] = 0
            for q in row:
                a, b = state.get((k, q[1] - 1), 2), state.get((k, q[1] + 1), 2)
                if state[q] and under(*q) < 0.49 and a == 0 and b == 0:
                    state[q] = 0
        gone = []
        self._how = getattr(self, '_how', {})
        for (k, i), st in state.items():
            x0 = cells[k, i]
            b = box(x0, k * BH, x0 + BW, (k + 1) * BH)
            if st == 0:
                gone.append(b)
                continue
            r = np.random.default_rng(sd * 7919 + k * 131 + i)
            left, right = state.get((k, i - 1), 2) == 0, state.get((k, i + 1), 2) == 0
            up = state.get((k + 1, i), 2) == 0 or state.get((k + 1, i - 1 if (k + 1) % 2 == 0 else i + 1), 2) == 0
            if st == 1 and (left or right):
                # a ragged line through it: the side of the hole goes
                x = x0 + BW * (r.uniform(0.28, 0.75))
                lean = r.uniform(-0.09, 0.09)
                ys = np.concatenate([[0], np.sort(r.uniform(0.02, 0.18, 4)), [BH]])
                xs = x + lean * (ys / BH - 0.5) * 2 + r.uniform(-0.024, 0.024, 6)
                pts = [(a, k * BH + y) for a, y in zip(xs, ys)]
                far = x0 - 0.001 if left and (not right or r.random() < 0.5) else x0 + BW + 0.001
                gone.append(Polygon(pts + [(far, (k + 1) * BH), (far, k * BH)]).buffer(0))
            elif up and r.random() < 0.65:
                # a corner knocked off
                at = x0 if (left or (not right and r.random() < 0.5)) else x0 + BW
                sg = 1 if at == x0 else -1
                a, c = r.uniform(0.05, 0.17), r.uniform(0.05, 0.14)
                top = (k + 1) * BH + 0.0005
                gone.append(Polygon([(at - sg * 0.0005, top), (at + sg * a, top), (at + sg * a * r.uniform(0.35, 0.75), top - c * r.uniform(0.35, 0.8)), (at - sg * 0.0005, top - c)]).buffer(0))
        gone = shapely.union_all(gone) if gone else Polygon()
        # the posts stay up, higher than the blocks between them
        for a, b, u, v in self._on(w):
            top = 9.0
            if self.gone is not None and w.lev >= self.floors - 1:
                lim = float(self._limit(np.array([u]), np.array([v]))[0]) - (STOREY if w.lev == self.floors else 0.0)
                if lim < CLEAR:
                    top = max(0.0, min(CLEAR, lim + 0.35 + 1.1 * float(_hash(int(u * 10), int(v * 10), self.seed))))
            if top > 0.05:
                gone = gone.difference(box(a, -1, b, top))
                if top < CLEAR:
                    t = np.linspace(a, b, 5)
                    gone = gone.union(Polygon([(a - .001, 9), (b + .001, 9)] + [(q, top + float(_hash(j, 5, self.seed + int(u * 7))) * 0.09) for j, q in enumerate(t)][::-1]).buffer(0))
                    self.stubs.append((u, v, w.y + top))
        return gone.intersection(w.box())

    def _slabs(self, slabs, well):
        keep = self.paint
        near = {}
        for lev, s in slabs.items():
            y = lev * STOREY
            b = [Point(bu, bv).buffer(rad * 1.35) for bu, bv, by, rad, sd in self.blasts if abs(by - y) < rad * 1.2]
            if b and lev and not s.is_empty:
                z = shapely.union_all(b)
                s = shapely.union_all([Polygon(self._fine(q.exterior, z), [self._fine(r, z) for r in q.interiors]) for q in polys(s)])
            near[lev] = s
        rim0 = HS.rim
        blasts, seed = self.blasts, self.seed
        def rim_(out, p, fr, d0, d1, name, style, *a):
            y = fr.o[1] - self.y0
            b = [(bu, bv, rad) for bu, bv, by, rad, sd in blasts if abs(by - y) < rad * 1.2 and y > 1]
            def st(mid, n2):
                c, m = style(mid, n2)
                k = min([math.hypot(mid[0] - u, mid[1] - v) - r for u, v, r in b] or [9]) + 0.9 * (float(noise2(mid[0] * 1.6, mid[1] * 1.6, seed)) - 0.5)
                return ((*BARE, c[3]), (CONCRETE, m[1], m[2], 0)) if k < -0.15 and abs(d1 - d0) > 0.18 else (c, m)
            n0 = len(out.surf[name]['UV']) if name in out.surf else 0
            if b and abs(d1 - d0) > 0.18 and not a:
                # the beam in front: the coat comes off it as off a wall, not from one corner to the next
                line = box(0, 0, self.W, self.D).exterior
                rim0(out, p, fr, d0, d1, name, st, False, lambda mid, n2: line.distance(Point(mid)) < 0.02)
                for o_, sdir, n_, L in (((0, 0), (1, 0), (0, -1), self.W), ((0, self.D), (1, 0), (0, 1), self.W), ((0, 0), (0, 1), (-1, 0), self.D), ((self.W, 0), (0, 1), (1, 0), self.D)):
                    e = LineString([o_, (o_[0] + sdir[0] * L, o_[1] + sdir[1] * L)]).buffer(0.01).intersection(p.exterior)
                    k = 0 if sdir[0] else 1
                    here = shapely.union_all([box(min(c[k] for c in q.coords), d0, max(c[k] for c in q.coords), d1) for q in (e.geoms if hasattr(e, 'geoms') else [e]) if q.geom_type == 'LineString' and q.length > 0.05]) if not e.is_empty else Polygon()
                    if here.is_empty:
                        continue
                    zone = []
                    for (bu, bv, by, rad, sd) in blasts:
                        far = abs((bv if k == 0 else bu) - o_[1 - k])
                        if abs(by - y) < rad * 1.2 and far < rad:
                            zone.append(rough(Point((bu, bv)[k], (by - y) * 0.3).buffer(math.sqrt(rad * rad - far * far) * 1.32, 7), 0.10, sd & 0xffff, 0.10))
                    zone = shapely.union_all(zone) if zone else Polygon()
                    f2 = Frame(self.at(o_[0], y, o_[1]), self.dir(*sdir), (0, 1, 0), self.dir(*n_))
                    c, m = style(np.array([o_[0] + sdir[0] * L * .5, o_[1] + sdir[1] * L * .5]), np.array(n_))
                    HF(out, here.difference(zone), f2, 0.0, 1, name, c, m, (0.0, 0.0))
                    HF(out, here.intersection(zone), f2, -0.012, 1, name, (*BARE, c[3]), (CONCRETE, m[1], m[2], 0), (0.0, 0.0))
            else:
                rim0(out, p, fr, d0, d1, name, st if b else style, *a)
            if y > 1:
                for k in range(n0, len(out.surf[name]['UV'])):
                    out.surf[name]['UV'][k] = out.surf[name]['UV'][k] + np.array([0.0, y + 0.2])
        HS.rim = rim_
        try:
            super()._slabs(near, well)
        finally:
            HS.rim = rim0

    def _fine(self, ring, z):
        c = np.asarray(ring.coords)
        out = [c[0]]
        for a, b in zip(c[:-1], c[1:]):
            n = int(np.ceil(np.hypot(*(b - a)) / 0.17)) if z.intersects(LineString([a, b])) else 1
            out += [a + (b - a) * i / n for i in range(1, n + 1)]
        return out

    def _slab_gone(self, y, lev):
        g = super()._slab_gone(y, lev)
        if g.is_empty:
            return g
        g = rough(g, 0.05, self.seed + lev, 0.12)
        # the beam round the house and over the posts stays where they stand
        ring = box(0, 0, self.W, self.D).difference(box(0.23, 0.23, self.W - 0.23, self.D - 0.23))
        for bu, bv, by, rad, sd in self.blasts:
            if abs(by - y) < rad:
                keep = ring.intersection(Point(bu, bv).buffer(rad * 1.8))
                if self.gone is not None and lev == self.floors:
                    nx, nz, off, _ = self.gone
                    t = np.array([-nz, nx]) * 60
                    c0 = np.array([nx, nz]) * (off + 0.25)
                    keep = keep.difference(Polygon([c0 + t, c0 - t, c0 - t + np.array([nx, nz]) * 60, c0 + t + np.array([nx, nz]) * 60]))
                g = g.difference(keep)
        return g

    def _emit(self):
        r = self.rng
        self.posts, self.stubs = self._posts(), []
        whole = box(0, 0, self.W, self.D)
        st = self._stair_box()
        well = None
        if st is not None:
            ax, s0, s1, c0, c1 = self.stair
            well = box(s0 + 1.0, c0, s1, c1) if ax == 'u' else box(c0, s0 + 1.0, c1, s1)
        patio = [m.box() for m in self.rooms if m.open]
        stand, slabs = {}, {0: whole}
        for lev in range(self.floors + 1):
            if lev:
                y = lev * STOREY
                gone_ = self._slab_gone(y, lev)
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
            for w in [w for w in self.walls + self.rails + self.hut if w.lev == lev]:
                p = w.box()
                for q in w.holes:
                    p = p.difference(box(q['s'] - q['w'] / 2, q['y'] - (0.001 if q['y'] == 0 else 0), q['s'] + q['w'] / 2, q['y'] + q['h']))
                extra = None
                if lev:
                    base = shapely.union_all([slabs[lev]] + [self._top(x, stand[x]) for x in self.walls if x.lev == lev - 1]).buffer(0.06)
                    lost = LineString([w.uv(w.s0), w.uv(w.s1)]).difference(base)
                    if lost.length > 0.4:
                        ax_ = 0 if w.ax == 'u' else 1
                        sp = [(min(c[ax_] for c in q.coords), max(c[ax_] for c in q.coords)) for q in (lost.geoms if hasattr(lost, 'geoms') else [lost]) if q.length > 0.4]
                        extra = lambda s, y, sp=sp: max(min(s - a, b - s) for a, b in sp) * 1.0 - 0.1
                gone = self._fall(w, extra)
                w.cutter = gone
                p = p.difference(gone)
                stand[w] = held(p, LineString([(w.s0, 0.0), (w.s1, 0.0)]), 0.012)
        self.stand, self.slabs = stand, slabs
        for w in self.walls + self.rails + self.hut:
            self._wall(w, stand[w])
        self._slabs(slabs, well)
        self._bars()
        if self.stair:
            self._stairs()
        self._sand()
        self._heaps()

    # --- drawing it --------------------------------------------------------------------------------
    def _plates(self, w, near, side):
        """Where the coat is off round a break: plate by plate. And the cracks round the plates that still hang."""
        if near.is_empty:
            return Polygon(), []
        sd = int(self.seed * 17 + w.c * 53 + w.lev * 5 + side)
        r = np.random.default_rng(sd & 0x7fffffff)
        edge = near.buffer(0.95).intersection(w.box())
        a, b, c, d = edge.bounds
        n = int((c - a) * (d - b) / 0.026)
        pts = np.stack([r.uniform(a, c, n), r.uniform(b, d, n)], 1)
        cells = [q for q in shapely.voronoi_polygons(MultiPoint(pts), extend_to=box(a, b, c, d)).geoms]
        cen = np.array([[q.centroid.x, q.centroid.y] for q in cells])
        dist = shapely.distance(near, shapely.points(cen))
        reach = 0.03 + 0.62 * noise2(cen[:, 0] * 1.15, cen[:, 1] * 1.15, sd) ** 1.7 + r.uniform(-0.03, 0.10, len(cen))
        off = [q for q, x, y in zip(cells, dist, reach) if x < y]
        g = rough(shapely.union_all(off + [near.buffer(0.012, join_style='mitre')]), 0.011, sd, 0.075)
        g = shapely.union_all([q for q in polys(g) if q.area > 0.01])
        hang = []
        if not g.is_empty and not FAR:
            ends = {}
            for q in cells:
                c_ = np.round(np.asarray(q.exterior.coords), 4)
                for u, v in zip(c_[:-1], c_[1:]):
                    ends[tuple(sorted((tuple(u), tuple(v))))] = 1
            E = np.array(list(ends))
            d0, d1 = shapely.distance(g, shapely.points(E[:, 0])), shapely.distance(g, shapely.points(E[:, 1]))
            E = np.where((d0 < d1)[:, None, None], E, E[:, ::-1])
            d0, d1 = np.minimum(d0, d1), np.maximum(d0, d1)
            first = np.nonzero((d0 < 0.02) & (d1 > 0.05) & (r.random(len(E)) < 0.42))[0]
            for i in first:
                line, wide = [E[i, 0], E[i, 1]], r.uniform(0.0022, 0.0045)
                for _ in range(3):
                    go = [e for e in list(E) + list(E[:, ::-1]) if np.hypot(*(e[0] - line[-1])) < 1e-3 and np.hypot(*(e[1] - line[-2])) > 1e-3 and (e[1] - e[0]) @ (line[-1] - line[-2]) > 0 and np.hypot(*(e[1] - e[0])) > 0.03]
                    if not go or r.random() < 0.3:
                        break
                    line.append(go[int(r.integers(len(go)))][1])
                hang.append((np.array(line), wide))
        return g, hang

    def _wall(self, w, p):
        if p.is_empty:
            return
        o = self.out
        fr, h, gid = self.frame(w), w.t / 2, self.id * 255
        hc = h - COAT
        near = w.cutter
        up0, run, dampk = w.y + 0.2, 0.8 * round(w.c * 3.1 / 0.8), self.damp
        posts = [box(a, 0, b, w.h) for a, b, _, _ in self._on(w)] if not near.is_empty else []
        frame_ = shapely.union_all(posts) if posts else Polygon()
        touched = near.buffer(0.03, join_style='mitre') if not near.is_empty else None
        coats = {}
        for side in (1, -1):
            outside = w.ext == side or w in self.rails or w in self.hut
            off, hang = self._plates(w, near, side)
            extra = []
            for _ in range(int(self.rng.integers(0, 3 if outside else 2))):
                c = (self.rng.uniform(w.s0, w.s1), self.rng.uniform(0, 1.1) if self.rng.random() < 0.7 else self.rng.uniform(0, w.h))
                extra.append(rough(Point(c).buffer(self.rng.uniform(0.18, 0.55), 5), 0.05, int(self.rng.integers(1 << 30)), 0.09))
            off = shapely.union_all([off] + extra)
            if self.block and outside:
                off = w.box()
            coat = p.difference(off)
            coat = shapely.union_all([q for q in polys(coat) if q.area > 0.008]) if not coat.is_empty else coat
            bare = p.difference(coat) if not coat.is_empty else p
            coats[side] = coat
            sheets = [(coat, COATED, side * h), (bare.difference(frame_), BLOCKS, side * hc), (bare.intersection(frame_), CONCRETE, side * hc)]
            if outside:
                col, _ = self._paint_of(w, side)
                for q, kind, d in sheets:
                    c = col if kind == COATED else ((*BARE, col[3]) if kind == CONCRETE else (1, 1, 1, col[3]))
                    face(o, q, fr, d, side, 'Wall', c, (kind, gid, 0, dampk * 255), (run + 0.2, up0))
                charts = None
            else:
                rest = p
                for m in self.rooms:
                    x = self._beside(w, m)
                    if not (x and x[2] == side):
                        continue
                    a, b = x[0], x[1]
                    cut = box(a - 0.001, -1, b + 0.001, 9)
                    k = self.paint if m.open else rgb(INSIDE[int((self.seed * 7 + (self.rooms.index(m) * 5)) % len(INSIDE))])
                    ch = o.chart(fr.at([[a, 0]], side * h)[0], fr.s, fr.t, fr.n * side, b - a, w.h)
                    for q, kind, d in sheets:
                        c = (*k, 0.15) if kind == COATED else ((*BARE, 0.15) if kind == CONCRETE else (1, 1, 1, 0.15))
                        face(o, q.intersection(cut), fr, d, side, 'Wall', c, (kind, gid, 255 if not m.open else 128, dampk * 255), (run, 0.0), ch)
                    rest = rest.difference(cut)
                if not rest.is_empty:
                    face(o, rest, fr, side * h, side, 'Wall', (*rgb(INSIDE[0]), 0.15), (255, gid, 255, 0))
            inn = 0 if outside else 255
            # the coat's own thickness where it ends, and the shade under its lip
            WHAT[0] = 'lip'
            self._lip(fr, coat, p, side, hc, h, (gid, inn))
            # plates that still hang, cracked all round
            WHAT[0] = 'cracks'
            for c, wide in hang:
                c = shapely.get_coordinates(shapely.segmentize(LineString(c), 0.05))
                c[1:-1] += (np.stack([noise2(c[1:-1, 0] * 31, c[1:-1, 1] * 31, 7), noise2(c[1:-1, 0] * 31, c[1:-1, 1] * 31, 8)], 1) - 0.5) * 0.02
                k = np.linspace(1.0, 0.25, len(c)) * wide
                for i in range(len(c) - 1):
                    a, b = c[i], c[i + 1]
                    if not coat.contains(LineString([a, b])):
                        continue
                    nn = np.array([-(b - a)[1], (b - a)[0]]) / max(np.hypot(*(b - a)), 1e-6)
                    quad(o, fr.at([a - nn * k[i], b - nn * k[i + 1], b + nn * k[i + 1], a + nn * k[i]], side * (h + 0.0012)), fr.n * side, np.zeros((4, 2)), grey(.16, .16, .16, .16), (DARK, gid, inn, 0), fr.s)
        WHAT[0] = 'edge'
        self._edge(w, p, fr, coats, h, hc, touched, frame_, gid)
        for q in w.holes:
            self._fill(w, fr, q, near)
        if self.burnt and w.ext and w not in self.rails and w not in self.hut:
            for q in w.holes:
                if q['kind'] != 'walled' and not near.intersects(box(q['s'] - 0.2, q['y'], q['s'] + 0.2, q['y'] + q['h'])) and self.rng.random() < 0.8:
                    soot(o, p, fr, w.ext * h, w.ext, q['s'], q['y'] + q['h'], q['w'], self.rng.uniform(1.1, 2.2))

    def _lip(self, fr, coat, p, side, d0, d1, m):
        if FAR:
            return
        for q in polys(coat):
            for ring, sg in [(q.exterior, 1.0)] + [(r, -1.0) for r in q.interiors]:
                c = np.asarray(ring.coords)[:-1]
                if shapely.is_ccw(ring) != (sg > 0):
                    c = c[::-1]
                a, b = c, np.roll(c, -1, 0)
                e = b - a
                L = np.maximum(np.linalg.norm(e, axis=1), 1e-9)
                n2 = np.stack([e[:, 1], -e[:, 0]], 1) / L[:, None]
                mid = (a + b) / 2 + n2 * 0.006
                on = shapely.contains_xy(p, mid[:, 0], mid[:, 1]) & (L > 1e-3)
                vn = n2 + np.roll(n2, 1, 0)
                vn /= np.maximum(np.linalg.norm(vn, axis=1, keepdims=True), 0.35)
                foot = c + vn * 0.014
                fa, fb = foot, np.roll(foot, -1, 0)
                for i in np.nonzero(on)[0]:
                    P = np.vstack([fr.at([fa[i], fb[i]], side * d0), fr.at([b[i], a[i]], side * d1)])
                    n = fr.s * n2[i][0] * 0.82 + fr.t * n2[i][1] * 0.82 + fr.n * side * 0.57
                    s = a[i][0] + a[i][1]
                    quad(self.out, P, n, [[s, 0], [s + L[i], 0], [s + L[i], .02], [s, .02]], grey(.40, .40, 1.0, 1.0), (FRESH, m[0], m[1], 0), fr.s if abs(n2[i][1]) > .7 else (0, 1.0, 0))

    def _edge(self, w, p, fr, coats, h, hc, touched, frame_, gid):
        """The wall's edges: plaster in the openings; where it broke, blocks with their hollows."""
        o = self.out
        out2 = lambda c, sd: shapely.contains_xy(coats[sd], c[0], c[1]) if not coats[sd].is_empty else False
        wall_out = (*self.paint, 0.5)
        for q in polys(p):
            for ring, sg in [(q.exterior, 1.0)] + [(r, -1.0) for r in q.interiors]:
                c = np.asarray(ring.coords)[:-1]
                if shapely.is_ccw(ring) != (sg > 0):
                    c = c[::-1]
                for a, b in zip(c, np.roll(c, -1, 0)):
                    e = b - a
                    L = float(np.hypot(*e))
                    if L < 1e-4:
                        continue
                    n2 = np.array([e[1], -e[0]]) / L
                    mid = (a + b) / 2
                    if n2[1] < -0.9 and mid[1] < 0.02:
                        continue
                    n = fr.s * n2[0] + fr.t * n2[1]
                    tan = fr.s if abs(n2[1]) > 0.7 else np.array([0, 1.0, 0])
                    inn = mid - n2 * 0.008
                    if touched is None or not touched.contains(Point(mid)):
                        run = a[0] + a[1]
                        uv = [[-h, a[1]], [-h, b[1]], [h, b[1]], [h, a[1]]] if abs(n2[0]) > abs(n2[1]) else [[run, -h], [run + L, -h], [run + L, h], [run, h]]
                        quad(o, np.vstack([fr.at([a, b], -h), fr.at([b, a], h)]), n, uv, wall_out, (COATED, gid, 64 if w.ext else 255, 0), tan)
                        continue
                    lo, hi = (-h if out2(inn, -1) else -hc), (h if out2(inn, 1) else hc)
                    def strip(d0, d1, k0=1.0, k1=1.0, A=a, B=b, N=n, kind=FRESH):
                        s = A[0] * 0.7 + A[1]
                        quad(o, np.vstack([fr.at([A, B], d0), fr.at([B, A], d1)]), N, [[s, d0], [s + L, d0], [s + L, d1], [s, d1]], grey(k0, k0, k1, k1), (kind, gid, 0, 0), tan)
                    if not frame_.is_empty and frame_.buffer(0.002).contains(Point(inn)):
                        quad(o, np.vstack([fr.at([a, b], lo), fr.at([b, a], hi)]), n, [[lo, a[1]], [lo, b[1]], [hi, b[1]], [hi, a[1]]] if abs(n2[0]) > .7 else [[a[0], lo], [b[0], lo], [b[0], hi], [a[0], hi]], (*BARE, 0.15), (CONCRETE, gid, 0, 0), tan)
                        continue
                    if FAR:
                        strip(lo, hi, .6, .6)
                        continue
                    k = int(np.floor(inn[1] / BH + 1e-6))
                    x0 = BW * 0.5 * (k % 2) + math.floor((inn[0] - BW * 0.5 * (k % 2)) / BW) * BW
                    x = inn[0] - x0
                    si = hc - SHELL
                    if n2[1] > 0.97 or n2[1] < -0.97:
                        # seen from above or from under: the two hollows of each block
                        s0, s1 = min(a[0], b[0]), max(a[0], b[0])
                        y, up = a[1], 1 if n2[1] > 0 else -1
                        holes = []
                        i = math.floor((s0 - BW * 0.5 * (k % 2)) / BW)
                        while BW * 0.5 * (k % 2) + i * BW < s1:
                            xb = BW * 0.5 * (k % 2) + i * BW
                            for c0, c1 in CELLS:
                                u0, u1 = max(xb + c0, s0 + 0.012), min(xb + c1, s1 - 0.012)
                                if u1 - u0 > 0.05:
                                    holes.append((u0, u1, i))
                            i += 1
                        N = fr.t * up
                        def flat(u0, u1, d0, d1, kk=1.0):
                            if u1 - u0 > 1e-3 and d1 - d0 > 1e-3:
                                quad(o, fr.at([[u0, y], [u1, y]], d0).tolist() + fr.at([[u1, y], [u0, y]], d1).tolist(), N, [[u0, d0], [u1, d0], [u1, d1], [u0, d1]], grey(kk, kk, kk, kk), (FRESH, gid, 0, 0), fr.s)
                        flat(s0, s1, lo, -si); flat(s0, s1, si, hi)
                        at = s0
                        for u0, u1, i in holes:
                            flat(at, u0, -si, si)
                            at = u1
                            dp = 0.045 if _hash(i, k, self.seed + 3) < 0.25 else 0.155
                            y1 = y - up * dp
                            dk = 0.30 if dp < 0.1 else 0.10
                            for (A, B, NN) in (([u0, -si], [u1, -si], fr.n), ([u0, si], [u1, si], -fr.n), ([u0, -si], [u0, si], fr.s), ([u1, -si], [u1, si], -fr.s)):
                                T = [fr.at([[A[0], y]], A[1])[0], fr.at([[B[0], y]], B[1])[0], fr.at([[B[0], y1]], B[1])[0], fr.at([[A[0], y1]], A[1])[0]]
                                quad(o, T, NN, [[0, 0], [.15, 0], [.15, dp], [0, dp]], grey(.62, .62, dk, dk), (FRESH, gid, 0, 0), (0, 1.0, 0))
                            quad(o, [fr.at([[u0, y1]], -si)[0], fr.at([[u1, y1]], -si)[0], fr.at([[u1, y1]], si)[0], fr.at([[u0, y1]], si)[0]], N, [[u0, -si], [u1, -si], [u1, si], [u0, si]], grey(dk, dk, dk, dk), (FRESH, gid, 0, 0), fr.s)
                        flat(at, s1, -si, si)
                        continue
                    into = -np.sign(n2[0])
                    web = None
                    for c0, c1 in CELLS:
                        if c0 + 0.004 < x < c1 - 0.004:
                            web = x0 + (c1 if into > 0 else c0)
                    if web is None or abs(n2[0]) < 0.45 or abs(web - mid[0]) < 0.02:
                        strip(lo, hi, kind=FRESH)
                        continue
                    # broken into a hollow: the two shells, and the dark between them
                    strip(lo, -si); strip(si, hi)
                    A2, B2 = np.array([web, a[1]]), np.array([web, b[1]])
                    for d, NN in ((-si, fr.n), (si, -fr.n)):
                        quad(o, [fr.at([a], d)[0], fr.at([b], d)[0], fr.at([B2], d)[0], fr.at([A2], d)[0]], NN, [[a[0], a[1]], [b[0], b[1]], [web, b[1]], [web, a[1]]], grey(.60, .60, .22, .22), (FRESH, gid, 0, 0), fr.s)
                    quad(o, [fr.at([A2], -si)[0], fr.at([B2], -si)[0], fr.at([B2], si)[0], fr.at([A2], si)[0]], fr.s * n2[0] / abs(n2[0]), [[-si, a[1]], [-si, b[1]], [si, b[1]], [si, a[1]]], grey(.26, .26, .26, .26), (FRESH, gid, 0, 0), (0, 1.0, 0))
                    for q_ in (a, b):
                        for yk, dn in ((k * BH, 1.0), ((k + 1) * BH, -1.0)):
                            if abs(q_[1] - yk) < 1.5e-3:
                                quad(o, [fr.at([q_], -si)[0], fr.at([q_], si)[0], fr.at([[web, q_[1]]], si)[0], fr.at([[web, q_[1]]], -si)[0]], fr.t * dn, [[0, 0], [.1, 0], [.1, .1], [0, .1]], grey(.55, .55, .22, .22), (FRESH, gid, 0, 0), fr.s)

    # --- the steel ---------------------------------------------------------------------------------
    def _rod(self, pts, r=0.0065):
        if FAR:
            return
        WHAT[0] = 'steel'
        for a, b in zip(pts[:-1], pts[1:]):
            d = b - a
            L = np.linalg.norm(d)
            if L < 1e-3:
                continue
            d = d / L
            s = np.cross(d, [0, 1.0, 0] if abs(d[1]) < 0.9 else [1.0, 0, 0]); s /= np.linalg.norm(s)
            u = np.cross(s, d)
            for i in range(4):
                t0, t1 = 2 * np.pi * (i + .5) / 4, 2 * np.pi * (i + 1.5) / 4
                o0, o1 = s * np.cos(t0) + u * np.sin(t0), s * np.cos(t1) + u * np.sin(t1)
                m = o0 + o1
                quad(self.out, [a + o0 * r, a + o1 * r, b + o1 * r, b + o0 * r], m / np.linalg.norm(m), [[0, 0], [.02, 0], [.02, L], [0, L]], (1, 1, 1, .15), (RUST, 0, 0, 0), d)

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
            for i in range(int(ln.length / 0.20)):
                if r.random() < 0.3:
                    continue
                c = ln.interpolate((i + r.uniform(0.3, 0.7)) * 0.20)
                if not inner.contains(c):
                    continue
                m = sl.centroid if False else None
                e = ln.interpolate(min(ln.length, ln.project(c) + 0.1)); f = ln.interpolate(max(0.0, ln.project(c) - 0.1))
                t = np.array([e.x - f.x, e.y - f.y]); t /= max(np.hypot(*t), 1e-6)
                n = np.array([t[1], -t[0]])
                if sl.contains(Point(c.x + n[0] * .1, c.y + n[1] * .1)):
                    n = -n
                a = self.at(c.x, y + r.uniform(-0.06, 0.02), c.y)
                d = self.dir(*n) + self.dir(*t) * r.uniform(-0.25, 0.25)
                l, dr = r.uniform(0.15, 0.85), r.uniform(0.2, 1.3)
                pts = [a - d * 0.05]
                for k in range(1, 6):
                    q = k / 5
                    pts.append(a + d * l * (q - 0.25 * dr * q ** 3) - np.array([0, l * dr * 0.75 * q ** 2.2, 0]))
                self._rod(np.array(pts))

    def _bars(self):
        """What sticks out of the posts that broke."""
        r = self.rng
        for u, v, y in {(round(a, 2), round(b, 2)): (a, b, c) for a, b, c in self.stubs}.values():
            for du, dv in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                l = r.uniform(0.25, 0.95)
                lean = r.normal(0, 0.16, 2)
                a = self.at(u + du * 0.055, y - 0.05, v + dv * 0.055)
                self._rod(np.array([a + np.array([lean[0] * (q ** 2) * l, l * q, lean[1] * (q ** 2) * l]) for q in np.linspace(0, 1, 5)]), 0.007)

    # --- what fell ---------------------------------------------------------------------------------
    def _heaps(self):
        r = self.rng
        self.heaps = []
        shell = box(0, 0, self.W, self.D)
        spots = [(bu, bv, by, rad) for bu, bv, by, rad, sd in self.blasts]
        if self.gone is not None:
            nx, nz, off, sd = self.gone
            for _ in range(3):
                u, v = r.uniform(1, self.W - 1), r.uniform(1, self.D - 1)
                if u * nx + v * nz - off > 0.8:
                    spots.append((u, v, self.floors * STOREY, r.uniform(1.2, 1.9)))
        for bu, bv, by, rad in spots:
            lev = max(0, min(self.floors - 1, int((by - 0.6) / STOREY)))
            for tier in ({lev, 0}):
                y = tier * STOREY
                if tier and not self.slabs[tier].buffer(-0.3).contains(Point(bu, bv)):
                    continue
                R, top = rad * r.uniform(1.35, 1.65), rad * r.uniform(0.40, 0.55) * (1.0 if tier == lev else 0.75)
                n = 31
                X, Z = np.meshgrid(np.linspace(bu - R * 1.25, bu + R * 1.25, n), np.linspace(bv - R * 1.25, bv + R * 1.25, n))
                sd = int(r.integers(1 << 30))
                def high(X, Z, sd=sd, bu=bu, bv=bv, R=R, top=top):
                    ang = np.arctan2(Z - bv, X - bu)
                    q = np.sqrt((X - bu) ** 2 + (Z - bv) ** 2) / (R * (0.75 + 0.45 * noise2(np.cos(ang) * 1.6 + 5, np.sin(ang) * 1.6 + 5, sd)))
                    b = np.clip(1 - q, 0, 1)
                    b = b * b * (3 - 2 * b) * 0.55 + b * 0.45                       # runs out flat
                    return top * b * (0.72 + 0.56 * noise2(X * 2.1, Z * 2.1, sd + 1)) + 0.05 * b ** 0.3 * noise2(X * 7, Z * 7, sd + 2)
                H = high(X, Z)
                pts = shapely.points(X.reshape(-1), Z.reshape(-1))
                ok = np.zeros(X.size, bool)
                homes = [m for m in self.rooms if m.lev == tier and m.box().distance(Point(bu, bv)) < 0.35 and m.kind != 'stair']
                for m in homes:
                    ok |= shapely.contains(m.box(0.12), pts)
                if tier == 0:
                    ok |= ~shapely.contains(shell.buffer(-0.05), pts)
                if tier:
                    ok &= shapely.contains(self.slabs[tier].buffer(-0.12), pts)
                ok = ok.reshape(X.shape)
                H0 = np.where(ok & (H > 0.004), H, -0.25)
                if (H0 > 0.05).sum() < 6:
                    continue
                inside = shapely.contains(shell, pts).reshape(X.shape)
                low = 0.18 if tier == 0 else 0.0
                g = self.o[None, None] + X[..., None] * self.U + Z[..., None] * self.V
                Y = H0 + self.y0 + y - np.where(inside, 0.0, low)
                edge = np.clip(H / 0.16, 0, 1)
                col = np.stack([np.ones(n * n), np.ones(n * n), np.ones(n * n), edge.reshape(-1)], 1)
                self._mound(g, Y, col, self.y0 + y - 0.24)
                self.heaps.append((bu, bv, y, R, top, sd))
                # and in it, on it, round it: what it is made of
                WHAT[0] = 'pieces'
                m = 0 if FAR else int(98 * rad * (1.0 if tier == lev else 0.75))
                for j in range(m):
                    a = r.uniform(0, 2 * math.pi)
                    d = R * (r.uniform(0, 1) ** 0.62) * 1.22
                    u, v = bu + math.cos(a) * d, bv + math.sin(a) * d
                    q = Point(u, v)
                    ins = shell.contains(q)
                    if ins and not any(k_.box(-0.10).contains(q) for k_ in homes):
                        continue
                    if tier and (not ins or not self.slabs[tier].buffer(-0.15).contains(q)):
                        continue
                    hy = float(high(np.array([u]), np.array([v]))[0])
                    c = self.at(u, y + max(hy, 0.0) - (0 if ins else low), v)
                    z = r.random()
                    if z < 0.52:
                        self._lump(c, r, 0.025 + 0.085 * r.random() ** 2)
                    elif z < 0.76:
                        self._brick(c, r, r.uniform(0.35, 1.0) if r.random() < 0.7 else 1.0)
                    else:
                        self._plate(c, r)

    def _mound(self, g, Y, col, floor):
        P = np.stack([g[..., 0], Y, g[..., 1]], -1)
        N = np.cross(np.gradient(P, axis=0), np.gradient(P, axis=1))
        N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        N[N[..., 1] < 0] *= -1
        h, w = Y.shape
        i = np.arange(h * w).reshape(h, w)
        q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
        q = q[(Y.reshape(-1)[q] > floor + 0.001).any(1)]
        T = np.concatenate([q[:, [0, 1, 2]], q[:, [0, 2, 3]]])
        use, inv = np.unique(T, return_inverse=True)
        P = P.reshape(-1, 3)[use]
        self.out.add('Rubble', P, N.reshape(-1, 3)[use], inv.reshape(-1, 3), P[:, [0, 2]], col[use], (0, self.id * 255, 0, 0), (1.0, 0, 0))

    def _turn(self, r, flat=0.45):
        a, b, c = r.uniform(0, 6.283), r.normal(0, flat), r.normal(0, flat)
        ca, sa, cb, sb, cc, sc = math.cos(a), math.sin(a), math.cos(b), math.sin(b), math.cos(c), math.sin(c)
        return np.array([[ca, 0, sa], [0, 1, 0], [-sa, 0, ca]]) @ np.array([[1, 0, 0], [0, cb, -sb], [0, sb, cb]]) @ np.array([[cc, -sc, 0], [sc, cc, 0], [0, 0, 1]])

    def _brick(self, c, r, part):
        """A hollow block, or what is left of one: lying on a side or upright, broken off at one end."""
        R = self._turn(r, 0.35)
        lie = r.random() < 0.6
        L, W_, H_ = BW * part, 0.18, BH
        if lie:                                                     # on its face: the hollows look to the side
            R = R @ np.array([[1, 0, 0], [0, 0, -1.0], [0, 1, 0]])
        c = c + np.array([0, (W_ if lie else H_) * r.uniform(0.15, 0.42), 0])
        jag = r.uniform(-0.03, 0.03, 4) if part < 0.98 else np.zeros(4)
        t = SHELL
        pt = lambda x, y, z: c + R @ np.array([x - L / 2, y - H_ / 2, z - W_ / 2])
        ex = [L + jag[0], L + jag[1], L + jag[2], L + jag[3]]          # (y0z0, y1z0, y1z1, y0z1)
        gid = self.id * 255
        tone = r.uniform(0.75, 1.1)
        def Q(P, n, k=1.0, kind=FRESH, uv=((0, 0), (.3, 0), (.3, .2), (0, .2))):
            k = np.array(k) * tone
            quad(self.out, P, R @ np.array(n, float), np.array(uv) + r.uniform(0, 3), grey(*(np.broadcast_to(k, 4))), (kind, gid, 0, 0), R[:, 0])
        Q([pt(0, 0, 0), pt(ex[0], 0, 0), pt(ex[1], H_, 0), pt(0, H_, 0)], (0, 0, -1))
        Q([pt(0, 0, W_), pt(ex[3], 0, W_), pt(ex[2], H_, W_), pt(0, H_, W_)], (0, 0, 1))
        Q([pt(0, 0, 0), pt(0, H_, 0), pt(0, H_, W_), pt(0, 0, W_)], (-1, 0, 0))
        webs = [(0, 0.036), (0.182, 0.218), (0.364, 0.40)]
        cells = [(a, min(b, L)) for a, b in CELLS if a < L - 0.03]
        open_end = part < 0.98 and any(a < L - 0.03 and b > L + 0.0 for a, b in CELLS)
        for yy, ny in ((0, -1.0), (H_, 1.0)):
            for z0, z1 in ((0, t), (W_ - t, W_)):
                Q([pt(0, yy, z0), pt(L, yy, z0), pt(L, yy, z1), pt(0, yy, z1)], (0, ny, 0))
            for a, b in webs:
                if a < L - 0.004:
                    Q([pt(a, yy, t), pt(min(b, L), yy, t), pt(min(b, L), yy, W_ - t), pt(a, yy, W_ - t)], (0, ny, 0))
        for a, b in cells:
            Q([pt(a, 0, t), pt(b, 0, t), pt(b, H_, t), pt(a, H_, t)], (0, 0, 1), (.34, .34, .34, .34))
            Q([pt(a, 0, W_ - t), pt(b, 0, W_ - t), pt(b, H_, W_ - t), pt(a, H_, W_ - t)], (0, 0, -1), (.34, .34, .34, .34))
            Q([pt(a, 0, t), pt(a, H_, t), pt(a, H_, W_ - t), pt(a, 0, W_ - t)], (1, 0, 0), .30)
            if not (open_end and b >= L - 1e-6):
                Q([pt(b, 0, t), pt(b, H_, t), pt(b, H_, W_ - t), pt(b, 0, W_ - t)], (-1, 0, 0), .30)
        if open_end:
            for z0, z1, e0, e1 in ((0, t, ex[0], ex[1]), (W_ - t, W_, ex[3], ex[2])):
                Q([pt(e0, 0, z0), pt(e1, H_, z0), pt(e1, H_, z1), pt(e0, 0, z1)], (1, 0, 0), 1.15)
                Q([pt(L, 0, z1 if z0 == 0 else z0), pt(L, H_, z1 if z0 == 0 else z0), pt(e1, H_, z1 if z0 == 0 else z0), pt(e0, 0, z1 if z0 == 0 else z0)], (0, 0, 1 if z0 == 0 else -1), .8)
        else:
            Q([pt(ex[0], 0, 0), pt(ex[1], H_, 0), pt(ex[2], H_, W_), pt(ex[3], 0, W_)], (1, 0, 0), 1.1)

    def _lump(self, c, r, s):
        """A knob of mortar or concrete."""
        R = self._turn(r, 1.0)
        v = np.array([[1, 0, 0], [-1, 0, 0], [0, .8, 0], [0, -.8, 0], [0, 0, 1], [0, 0, -1]], float) * s * r.uniform(0.6, 1.35, (6, 3)).clip(0.6, 1.3) + r.uniform(-.2, .2, (6, 3)) * s
        v = v @ R.T + c + np.array([0, s * 0.25, 0])
        t = np.array([[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0], [4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5]])
        mid = v.mean(0)
        k = r.uniform(0.7, 1.1)
        COUNT['pieces'] = COUNT.get('pieces', 0) + 8
        for f in t:
            P = v[f]
            n = np.cross(P[1] - P[0], P[2] - P[0]); n /= max(np.linalg.norm(n), 1e-9)
            if n @ (P.mean(0) - mid) < 0:
                n = -n
            self.out.add('Wall', P, n, [[0, 1, 2]], P[:, [0, 2]] * 1.0 + P[:, [1, 1]], (k, k, k, .15), (FRESH, self.id * 255, 0, 0), R[:, 0])

    def _plate(self, c, r):
        """A piece of the coat with its paint on one side."""
        n = int(r.integers(5, 8))
        a = np.sort(r.uniform(0, 6.283, n))
        s = r.uniform(0.07, 0.24)
        q = np.stack([np.cos(a) * s * r.uniform(0.7, 1.25, n), np.sin(a) * s * r.uniform(0.6, 1.1, n)], 1)
        R = self._turn(r, 0.42)
        up = 1.0 if r.random() < 0.62 else -1.0                     # the paint's side up or down
        c = c + np.array([0, r.uniform(0.01, 0.05), 0])
        T = [[0, i, i + 1] for i in range(1, n - 1)]
        gid = self.id * 255
        top = np.stack([q[:, 0], np.full(n, .011), q[:, 1]], 1) @ R.T + c
        bot = np.stack([q[:, 0], np.full(n, -.011), q[:, 1]], 1) @ R.T + c
        uv = q + np.array([r.uniform(0, 9), 2.4])
        t = r.uniform(0.85, 1.05)
        paint, back = (*(self.paint * t), 0.15), (0.92 * t,) * 3 + (0.15,)
        self.out.add('Wall', top, R[:, 1], T, uv, paint if up > 0 else back, (COATED if up > 0 else FRESH, gid, 0, 0), R[:, 0])
        self.out.add('Wall', bot, -R[:, 1], T, uv, back if up > 0 else paint, (FRESH if up > 0 else COATED, gid, 0, 0), R[:, 0])
        for i in range(n):
            j = (i + 1) % n
            e = q[j] - q[i]
            nn = np.array([e[1], 0, -e[0]]); nn /= max(np.linalg.norm(nn), 1e-9)
            if nn @ np.array([q[i][0], 0, q[i][1]]) < 0:
                nn = -nn
            quad(self.out, [bot[i], bot[j], top[j], top[i]], R @ nn, [[0, 0], [.1, 0], [.1, .02], [0, .02]], (1.05, 1.05, 1.05, .15), (FRESH, gid, 0, 0), R[:, 0])


if __name__ == '__main__':
    a = sys.argv
    t = time.time()
    h = Broken((0.0, 0.0), (1, 0), (0, 1), float(a[2]), float(a[3]), int(a[4]), int(a[5]), 0.2, *[float(x) for x in a[6:8]])
    Home(h)
    print(COUNT)
    print('drawn %.1f s, posts %d' % (time.time() - t, len(h.posts)), {k: sum(len(t) for t in v['T']) for k, v in h.out.surf.items()})
    t = time.time()
    g = 200.0
    atlas, sheet, tr = light.bake(h.out, np.array([[[-g, 0, -g], [g, 0, -g], [g, 0, g]], [[-g, 0, -g], [g, 0, g], [-g, 0, g]]], float))
    light.lamps(tr, h.props)
    doors = [{k: (v.round(3).tolist() if hasattr(v, 'round') else v) for k, v in d.items()} for d in h.doors]
    print('light %.1f s' % (time.time() - t), blocks.write(a[1], h.out, {'props': h.props, 'doors': doors, 'loot': h.loot}, atlas, sheet) // 1024, 'KB')

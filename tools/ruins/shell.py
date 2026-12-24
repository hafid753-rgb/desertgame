"""The other buildings of the ruined city, on any footprint:
  shell    roofless walls with real openings, one stands in the sand inside
  shut     a house that kept its doors closed; nobody gets in
  fallen   storeys lying on one another over a heap
  fence    the walls round the plots, broken in places
All heights are the world's; `ground(x, z)` is the sand's height."""
import math

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box

from house import INSIDE, PAINTS, SLAB, STOREY, TE, rgb
from shape import Frame, Out, bar, cuboid, face, fallen_blocks, field, held, noise2, polys, ragged, rim, soot, triangles

STEEL = ['5f7d9a', '4d7058', '8a4a3a', '7a7466', '9a8f78']


class Building:
    def __init__(self, out, props, poly, floors, seed, ground, kind='shell', dmg=0.6, damp=0.0, front=None, party=None, street=None):
        self.out, self.props, self.seed, self.kind, self.dmg, self.damp = out, props, seed, kind, dmg, damp
        self.r = np.random.default_rng(seed)
        self.id = (seed * 0.6180339) % 1.0
        self.poly = shapely.geometry.polygon.orient(poly, 1.0)
        self.ground, self.floors = ground, floors
        self.paint = rgb(PAINTS[int(self.r.integers(len(PAINTS)))])
        self.inner = [rgb(INSIDE[int(self.r.integers(len(INSIDE)))]) for _ in range(3)]
        self.block = self.r.random() < 0.14
        self.burnt = self.r.random() < 0.34
        self.c = np.asarray(self.poly.exterior.coords)[:-1]
        g = np.array([(street or ground)(x, z) for x, z in self.c])           # (`street`: the ground before the sand came)
        self.low, self.high = float(g.min()), float(g.max())
        self.base = self.low - 0.4
        self.floor = float(np.median(g)) + 0.15
        self.top = self.floor + floors * STOREY
        self.party = party or (lambda x, z: False)
        if front is None:
            L = np.linalg.norm(np.roll(self.c, -1, 0) - self.c, axis=1)
            front = int(L.argmax())
        self.front = front
        self.blasts = []
        for _ in range(int(self.r.integers(0, 3)) + (kind == 'shell') * int(1 + 2 * dmg)):
            i = int(self.r.integers(len(self.c)))
            a, b = self.c[i], self.c[(i + 1) % len(self.c)]
            p = a + (b - a) * self.r.random()
            self.blasts.append((p[0], p[1], self.floor + self.r.uniform(0.6, max(1.2, floors * STOREY - 0.8)), self.r.uniform(1.1, 2.2) + dmg * self.r.random(), int(self.r.integers(1 << 30))))
        getattr(self, kind)()

    # --- a wall for every side ------------------------------------------------------------------------------
    def sides(self):
        n = len(self.c)
        for i in range(n):
            a, b = self.c[i], self.c[(i + 1) % n]
            L = float(np.linalg.norm(b - a))
            if L < 0.12:
                continue
            d = (b - a) / L
            o = np.array([d[1], -d[0]])                                   # out of a polygon running anticlockwise
            nx = self.c[(i + 2) % n] - b
            reflex = d[0] * nx[1] - d[1] * nx[0] < -1e-6
            yield i, a, d, o, L, reflex

    def height(self, x, z):
        """How high the ruin still stands at a place."""
        k = noise2(np.asarray(x) * 0.17 + 3.1, np.asarray(z) * 0.17, self.seed)
        k2 = noise2(np.asarray(x) * 0.6, np.asarray(z) * 0.6, self.seed + 1)
        f = np.clip((k - 0.22) * 1.9 + (0.75 - self.dmg) * 0.9, 0.0, 1.25)
        return self.floor + 0.2 + f * (self.floors * STOREY + 0.6) + (k2 - 0.5) * 1.1

    def openings(self, i, L, a, d, o):
        r = self.r
        y0 = self.floor - self.base
        out = []
        if L < 2.4:
            return out
        n = max(1, min(14, int(L / 3.5)))
        for lev in range(self.floors):
            for k in range(n):
                s = L * (k + 0.5) / n
                p = a + d * s + o * 1.0
                if self.party(p[0], p[1]):
                    continue
                if i == self.front and lev == 0 and k == n // 2:
                    out.append(dict(kind='entry', s=s, w=1.12, y=y0, h=2.15))
                    continue
                if r.random() < 0.13:
                    continue
                w, h, sill = (1.5, 1.35, 0.9) if (i == self.front and r.random() < 0.4) else (1.15, 1.15, 0.95)
                if L / n < w + 0.8:
                    w = max(0.7, L / n - 0.9)
                out.append(dict(kind='window', s=s, w=w, y=y0 + lev * STOREY + sill, h=h))
        return out

    def shell(self):
        out, r = self.out, self.r
        gid = self.id * 255
        H = self.top + 0.75 - self.base
        # (whole courses, so that the joints meet the breaks)
        up0 = 0.0
        for i, a, d, o, L, reflex in self.sides():
            fr = Frame((a[0], self.base, a[1]), (d[0], 0, d[1]), (0, 1, 0), (o[0], 0, o[1]))
            s1 = L + (TE if reflex else 0.0)
            whole = box(0.0, 0.0, s1, H)
            holes = self.openings(i, L, a, d, o)

            def gone(s, y, extra=0.0):
                x, z = a[0] + d[0] * s, a[1] + d[1] * s
                g = self.base + y > self.height(x, z) - extra
                for bx, bz, by, rad, sd in self.blasts:
                    q = np.sqrt((x - bx) ** 2 + (z - bz) ** 2 + (self.base + y - by) ** 2)
                    g |= q < rad * (0.86 + 0.34 * noise2(np.asarray(s) * 1.7, np.asarray(y) * 2.3, sd)) + extra
                return g
            cut = fallen_blocks(whole, gone)
            p = whole
            for q in holes:
                p = p.difference(box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h']))
            p = held(p.difference(cut), LineString([(0, 0), (s1, 0)]), 0.06)
            strewn(self.props, cut.intersection(box(0, self.floor - self.base, s1, min(H, self.floor - self.base + 1.7 * STOREY))), a, d, o, self.ground, r, 0.10, 34)
            if p.is_empty:
                continue
            off = [fallen_blocks(whole, lambda s, y: gone(s, y, 0.30)).union(cut.buffer(0.10, join_style='mitre'))] if not cut.is_empty else []
            for _ in range(int(L / 5) + 1):
                off.append(ragged((r.uniform(0, L), r.uniform(0.3, H)), r.uniform(0.3, 1.0), int(r.integers(1 << 30)), 18, 0.5))
            off = shapely.union_all(off)
            if self.block:
                off = whole
            tall = (self.top + 0.7 - self.floor) / 20.0
            y_ = -(self.floor - self.base)                          # the paint's heights count from the floor
            row = 0.4 * round(y_ / 0.4)
            for q, kind in ((p.difference(off), 0), (p.intersection(off), 255)):
                face(out, q, fr, 0.0, 1, 'Wall', (*self.paint, tall), (kind, gid, 0, self.damp * 255), (0.8 * i, row if kind else y_))
                face(out, q, fr, -TE, -1, 'Wall', (*self.inner[i % 3], 0.15), (kind, gid, 128, self.damp * 255), (0.8 * i, row if kind else y_))
            near = cut.buffer(0.03, join_style='mitre')

            def style(mid, n2):
                if near.contains(Point(mid[0], mid[1])):
                    return (0.62, 0.58, 0.52, 0.5), (255, gid, 0, 0)
                return (*self.paint, 0.5), (0, gid, 0, 0)
            rim(out, p, fr, -TE, 0.0, 'Wall', style, False, lambda mid, n2: n2[1] < -0.9 and mid[1] < 0.02)
            for q in holes:
                g = box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h'])
                if q['kind'] == 'window' and not cut.intersects(g.buffer(0.15)):
                    self.sill(fr, q)
                    if r.random() < 0.35:
                        self.grille(fr, q)
                if self.burnt and not cut.intersects(g) and r.random() < 0.8:
                    soot(out, p, fr, 0.0, 1, q['s'], q['y'] + q['h'], q['w'], r.uniform(1.1, 2.4))
        self.ledges()
        self.stumps()
        self.heaps(int(r.integers(1, 4)))

    def sill(self, fr, q):
        P = fr.at([[q['s'], q['y'] - 0.03]], 0.02)[0]
        cuboid(self.out, 'Wall', P, (q['w'] + 0.16, 0.06, 0.16), (*np.minimum(self.paint * 1.05, 1), 0.3), (128, self.id * 255, 0, 0), R=np.stack([fr.s, (0, 1.0, 0), fr.n], 1))

    def grille(self, fr, q, d=-0.05):
        r = self.r
        a, b, y0, y1 = q['s'] - q['w'] / 2 + 0.02, q['s'] + q['w'] / 2 - 0.02, q['y'] + 0.02, q['y'] + q['h'] - 0.02
        col = (*rgb(STEEL[int(self.seed) % 5]) * 0.7, 0.0)
        P = lambda s, y: fr.at([[s, y]], d)[0]
        for y in (y0, y1, y0 + (y1 - y0) * 0.36, y0 + (y1 - y0) * 0.70):
            bar(self.out, P(a, y), P(b, y), 0.012, col, sides=4)
        n = max(3, int(round((b - a) / 0.15)))
        for i in range(0, n + 1):
            if r.random() < 0.06:
                continue
            s = a + (b - a) * i / n
            bar(self.out, P(s, y0), P(s, y1), 0.008, col, sides=3)
        A, B = P(a, y0), P(b, y0)
        up = np.array([0, y1 - y0, 0])
        self.out.solid.append(np.array([A, B, B + up, A, B + up, A + up]))

    def ledges(self):
        """What is left of the floors along the walls."""
        inner = self.poly.buffer(-TE, join_style='mitre')
        gid = self.id * 255
        for lev in range(1, self.floors + 1):
            y = self.floor + lev * STOREY
            for q in polys(inner):
                ring = q.exterior
                n = max(8, int(ring.length / 0.45))
                P = [ring.interpolate(k / n, True) for k in range(n)]
                x, z = np.array([p.x for p in P]), np.array([p.y for p in P])
                w = 2.6 * np.clip(noise2(x * 0.33 + 5, z * 0.33, self.seed + 40 + lev) - 0.40, 0, 1) * 1.6 + 0.35 * noise2(x * 1.9, z * 1.9, self.seed + 9) - 0.1
                w = np.where(self.height(x, z) < y + 0.1, 0.0, np.clip(w, 0, 3.2))
                if w.max() < 0.25:
                    continue
                t = np.roll(np.stack([x, z], 1), -1, 0) - np.roll(np.stack([x, z], 1), 1, 0)
                t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-6)
                m = np.stack([-t[:, 1], t[:, 0]], 1)                 # inwards (the ring runs anticlockwise)
                hole = Polygon(np.stack([x, z], 1) + m * w[:, None]).buffer(0)
                led = q.difference(hole).buffer(-0.02, join_style='mitre').buffer(0.02, join_style='mitre')
                fr = Frame((0, y, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0))
                for s in polys(led):
                    if s.area < 0.4:
                        continue
                    face(self.out, s, fr, 0.0, 1, 'Floor', (1, 1, 1, 0.5), (160, gid, 128, 0))
                    face(self.out, s, fr, -SLAB, -1, 'Wall', (0.66, 0.63, 0.58, 0.15), (128, gid, 128, 0))
                    rim(self.out, s, fr, -SLAB, 0.0, 'Wall', lambda a, b: ((0.62, 0.59, 0.54, 0.3), (128, gid, 0, 0)))
                    for k in range(n):
                        if w[k] > 0.5 and self.r.random() < 0.45:
                            p = np.array([x[k] + m[k][0] * w[k], y - 0.1, z[k] + m[k][1] * w[k]])
                            d = np.array([m[k][0], 0, m[k][1]])
                            l = self.r.uniform(0.15, 0.7)
                            e = p + d * l * 0.6
                            bar(self.out, p - d * 0.05, e, 0.007, sides=3)
                            bar(self.out, e, e + d * l * 0.4 - np.array([0, l * self.r.uniform(0.1, 0.6), 0]), 0.007, sides=3)

    def stumps(self):
        """The partitions, worn down to knee or shoulder height."""
        r = self.r
        inner = self.poly.buffer(-TE - 0.02, join_style='mitre')
        x0, z0, x1, z1 = inner.bounds if not inner.is_empty else (0, 0, 0, 0)
        i = self.front
        a, b = self.c[i], self.c[(i + 1) % len(self.c)]
        d = (b - a) / max(np.linalg.norm(b - a), 1e-6)
        c = np.array(self.poly.centroid.coords[0])
        for k in range(int(r.integers(1, 4))):
            e = d if k % 2 else np.array([-d[1], d[0]])
            o = np.array([-e[1], e[0]])
            q = c + o * r.uniform(-0.3, 0.3) * math.sqrt(self.poly.area)
            ln = LineString([q - e * 60, q + e * 60]).intersection(inner)
            for s in (ln.geoms if hasattr(ln, 'geoms') else [ln]):
                if s.geom_type != 'LineString' or s.length < 2.0:
                    continue
                p0, p1 = np.array(s.coords[0]), np.array(s.coords[-1])
                L = float(np.linalg.norm(p1 - p0))
                dd = (p1 - p0) / L
                n = np.array([dd[1], -dd[0]])
                sd = int(r.integers(1 << 30))
                H = 3.2 + self.floor - self.base
                fr = Frame((p0[0], self.base, p0[1]), (dd[0], 0, dd[1]), (0, 1, 0), (n[0], 0, n[1]))
                whole = box(0, 0, L, H)
                y0 = self.floor - self.base
                door = r.uniform(0.8, L - 0.8)
                cut = fallen_blocks(whole, lambda s_, y: y > y0 + 0.2 + 3.4 * np.clip(noise2(s_ * 0.55, s_ * 0 + 2, sd) * 1.5 - 0.25, 0, 1))
                w = held(whole.difference(cut).difference(box(door - 0.55, 0, door + 0.55, y0 + 2.1)), LineString([(0, 0), (L, 0)]), 0.06)
                if w.is_empty:
                    continue
                gid = self.id * 255
                off = cut.buffer(0.16, join_style='mitre')
                for side in (1, -1):
                    for q_, kind in ((w.difference(off), 0), (w.intersection(off), 255)):
                        face(self.out, q_, fr, side * 0.07, side, 'Wall', (*self.inner[k % 3], 0.15), (kind, gid, 128, self.damp * 255), (0.0, 0.0 if kind else -y0))
                rim(self.out, w, fr, -0.07, 0.07, 'Wall', lambda m, n_: ((0.62, 0.58, 0.52, 0.5), (255, gid, 0, 0)), False, lambda m, n2: n2[1] < -0.9 and m[1] < 0.02)

    def heaps(self, n, spots=None, big=1.0):
        r = self.r
        inside = self.poly.buffer(-TE)
        for k in range(n):
            if spots:
                x, z = spots[k]
            else:
                b = self.blasts[int(r.integers(len(self.blasts)))] if self.blasts and r.random() < 0.6 else None
                if b:
                    x, z = b[0], b[1]
                else:
                    x0, z0, x1, z1 = self.poly.bounds
                    x, z = r.uniform(x0, x1), r.uniform(z0, z1)
                    if not self.poly.contains(Point(x, z)):
                        continue
            mound(self.out, self.props, x, z, r.uniform(1.7, 3.6) * big, r.uniform(0.45, 1.25) * big, self.ground, r, self.id)

    # --- shut up --------------------------------------------------------------------------------------------
    def shut(self):
        out, r = self.out, self.r
        gid = self.id * 255
        H = self.top + 0.7 - self.base
        y0 = self.floor - self.base
        tall = (self.top + 0.7 - self.floor) / 20.0
        steel = rgb(STEEL[int(r.integers(5))])
        for i, a, d, o, L, reflex in self.sides():
            fr = Frame((a[0], self.base, a[1]), (d[0], 0, d[1]), (0, 1, 0), (o[0], 0, o[1]))
            whole = box(0.0, 0.0, L, H)
            holes = self.openings(i, L, a, d, o)

            def gone(s, y, extra=0.0):
                x, z = a[0] + d[0] * s, a[1] + d[1] * s
                k = noise2(np.asarray(x) * 0.35, np.asarray(z) * 0.35, self.seed + 3)
                return y > H - 0.1 - np.clip(k - 0.55, 0, 1) * 4.0 * self.dmg - 0.0 + 0.12 - extra
            cut = fallen_blocks(box(0, H - 0.8, L, H), gone, 0.0)
            p = whole.difference(cut)
            for q in holes:
                p = p.difference(box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h']))
            off = [cut.buffer(0.18, join_style='mitre')]
            for _ in range(int(L / 4) + 1):
                off.append(ragged((r.uniform(0, L), r.uniform(0.3, H)), r.uniform(0.3, 1.1), int(r.integers(1 << 30)), 18, 0.5))
            off = shapely.union_all(off) if not self.block else whole
            row = 0.4 * round(-y0 / 0.4)
            for q, kind in ((p.difference(off), 0), (p.intersection(off), 255)):
                face(out, q, fr, 0.0, 1, 'Wall', (*self.paint, tall), (kind, gid, 0, self.damp * 255), (0.8 * i, row if kind else -y0))
            # the parapet's back, the reveals
            face(out, p.intersection(box(0, H - 0.72, L, H)), fr, -0.15, -1, 'Wall', (*self.paint, 0.05), (0, gid, 0, 0), (0.8 * i, 1.0))
            rim(out, p.intersection(box(0, H - 0.72, L, H)), fr, -0.15, 0.0, 'Wall', lambda m, n: ((0.62, 0.58, 0.52, 0.5), (255 if m[1] < H - 0.08 else 0, gid, 0, 0)), False, lambda m, n: n[1] < 0.5)
            out.solid.append(np.array([fr.at([[0, 0]])[0], fr.at([[L, 0]])[0], fr.at([[L, H]])[0], fr.at([[0, 0]])[0], fr.at([[L, H]])[0], fr.at([[0, H]])[0]]))
            for q in holes:
                g = box(q['s'] - q['w'] / 2, q['y'], q['s'] + q['w'] / 2, q['y'] + q['h'])
                rim(out, g, fr, -0.16, 0.0, 'Wall', lambda m, n: ((*self.paint, 0.5), (0, gid, 0, 0)), False)
                self.stop(fr, q, g, steel)
                if self.burnt and r.random() < 0.5:
                    soot(out, p, fr, 0.0, 1, q['s'], q['y'] + q['h'], q['w'], r.uniform(1.0, 2.0))
        fr = Frame((0, self.top, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0))
        face(out, self.poly.buffer(-0.02), fr, 0.0, 1, 'Floor', (1, 1, 1, 0.6), (200, gid, 0, 0))
        v, t = triangles(self.poly)
        out.solid.append(fr.at(v)[t].reshape(-1, 3))
        inner = self.poly.buffer(-1.2)
        for n, p, k in (('water_tank', 0.6, 1), ('dish', 0.6, 1), ('aerial', 0.4, 1), ('aircon_rusted', 0.3, 1)):
            if r.random() < p and not inner.is_empty:
                for _ in range(8):
                    x0, z0, x1, z1 = inner.bounds
                    x, z = r.uniform(x0, x1), r.uniform(z0, z1)
                    if inner.contains(Point(x, z)):
                        tip = r.random() < 0.3 and n != 'aircon_rusted'
                        self.props.append([n, [round(x, 2), round(self.top + (0.45 if tip and n == 'water_tank' else 0), 2), round(z, 2)], round(r.uniform(0, 6.28), 2), 1.0, [1, 1, 1, 1], round((math.pi / 2 if n == 'water_tank' else 1.1) if tip else 0.0, 2), 0.0])
                        break

    def stop(self, fr, q, g, steel):
        """What closes an opening for good."""
        r = self.r
        gid = self.id * 255
        if q['kind'] == 'entry':
            face(self.out, g, fr, -0.10, 1, 'Iron', (*steel * 0.62, 0.0), (0, 0, 0, 0))
            for k in range(4):
                y = q['y'] + 0.06 + k * 0.67
                P = fr.at([[q['s'], y]], -0.09)[0]
                cuboid(self.out, 'Iron', P, (q['w'], 0.05, 0.03), (*steel * 0.75, 0), (0, 0, 0, 0), R=np.stack([fr.s, (0, 1.0, 0), fr.n], 1))
            for s in (-0.5, 0.0, 0.5):
                P = fr.at([[q['s'] + s * (q['w'] - 0.05), q['y'] + q['h'] / 2]], -0.09)[0]
                cuboid(self.out, 'Iron', P, (0.05, q['h'], 0.03), (*steel * 0.75, 0), (0, 0, 0, 0), R=np.stack([fr.s, (0, 1.0, 0), fr.n], 1))
            return
        self.sill(fr, q)
        k = r.random()
        if k < 0.38:                                      # blocks
            face(self.out, g, fr, -0.06, 1, 'Wall', (0.62, 0.58, 0.52, 0.15), (255, gid, 0, 0), (0.0, 0.0))
        elif k < 0.72:                                    # sheet iron
            c = rgb(STEEL[int(r.integers(5))]) * r.uniform(0.35, 0.65)
            face(self.out, g, fr, -0.10, 1, 'Iron', (*c, 0.0), (0, 0, 0, 0))
            for j in range(3):
                P = fr.at([[q['s'], q['y'] + 0.05 + j * (q['h'] - 0.1) / 2]], -0.088)[0]
                cuboid(self.out, 'Iron', P, (q['w'], 0.045, 0.025), (*c * 1.25, 0), (0, 0, 0, 0), R=np.stack([fr.s, (0, 1.0, 0), fr.n], 1))
        else:                                             # a dark hole with a grille before it
            face(self.out, g, fr, -0.15, 1, 'Iron', (0.05, 0.045, 0.04, 0.0), (0, 0, 0, 0))
            self.grille(fr, q)

    # --- fallen -------------------------------------------------------------------------------------------------
    def fallen(self):
        """Its floors lie on one another; here and there a corner still stands."""
        out, r = self.out, self.r
        gid = self.id * 255
        area = self.poly.area
        c = np.array(self.poly.centroid.coords[0])
        k = math.sqrt(area)
        # the mass under it
        n = 1 + int(area / 90)
        for _ in range(n):
            x0, z0, x1, z1 = self.poly.bounds
            for _ in range(20):
                x, z = r.uniform(x0, x1), r.uniform(z0, z1)
                if self.poly.buffer(-0.12 * k).contains(Point(x, z)):
                    break
            mound(out, self.props, x, z, min(0.62 * k, r.uniform(3.4, 6.0)), r.uniform(0.8, 1.5) * (0.7 + 0.3 * self.floors), self.ground, r, self.id, 17)
        for lev in range(self.floors, 0, -1):
            body = self.poly.buffer(-0.25 - 0.2 * r.random(), join_style='mitre')
            shift = r.normal(0, 0.5, 2)
            body = shapely.affinity.translate(body, shift[0], shift[1])
            parts = [body]
            for _ in range(int(r.integers(1, 3)) + int(area > 180)):
                a = r.uniform(0, math.pi)
                q = c + r.normal(0, 0.16, 2) * k
                t = np.linspace(-40, 40, 60)
                w = 0.5 * noise2(t * 0.9, t * 0, int(r.integers(1 << 30)))
                e = np.array([math.cos(a), math.sin(a)])
                m = np.array([-e[1], e[0]])
                ln = q + t[:, None] * e + w[:, None] * m
                half = Polygon(np.vstack([ln, ln[::-1] + m * 90])).buffer(0)
                gap = LineString(ln).buffer(0.10, join_style='mitre', cap_style='flat')
                parts = [s for p in parts for s in polys(p.intersection(half).difference(gap)) + polys(p.difference(half).difference(gap)) if s.area > 2.0]
            for s in parts:
                if r.random() < 0.22:
                    continue
                g = np.array(s.centroid.coords[0])
                lean = (g - c) / max(np.linalg.norm(g - c), 0.4)
                tilt = math.radians(r.uniform(3, 17))
                a = math.atan2(lean[1], lean[0]) + r.normal(0, 0.5)
                nrm = np.array([math.cos(a) * math.sin(tilt), math.cos(tilt), math.sin(a) * math.sin(tilt)])
                sx = np.cross((0, 0, 1.0), nrm)
                sx = np.array([1.0, -nrm[0] / nrm[1], 0.0])
                sz = np.array([0.0, -nrm[2] / nrm[1], 1.0])
                y = self.ground(g[0], g[1]) + 0.45 + lev * r.uniform(0.38, 0.62) * (1.0 if area > 60 else 0.8)
                fr = Frame((0, y + (nrm[0] * g[0] + nrm[2] * g[1]) / nrm[1], 0), sx, sz, nrm)
                th = 0.19
                top = lev == self.floors
                face(out, s, fr, 0.0, 1, 'Floor', (1, 1, 1, 0.55), (200 if top else int(r.integers(3)) * 40, gid, 0, 0))
                face(out, s, fr, -th, -1, 'Wall', (0.66, 0.63, 0.58, 0.15), (128, gid, 128, 0))
                rim(out, s, fr, -th, 0.0, 'Wall', lambda m, n: ((0.62, 0.59, 0.54, 0.3), (128, gid, 0, 0)))
                b = s.exterior
                for _ in range(int(b.length / 1.1)):
                    q = b.interpolate(r.random(), True)
                    d = np.array([q.x, q.y]) - g
                    d /= max(np.linalg.norm(d), 1e-3)
                    p = fr.at([[q.x, q.y]], -0.1)[0]
                    e = p + np.array([d[0], r.uniform(-0.3, 0.3), d[1]]) * r.uniform(0.15, 0.8)
                    bar(out, p, e, 0.007, sides=3)
        # stumps of the outer walls
        for i, a, d, o, L, reflex in self.sides():
            fr = Frame((a[0], self.base, a[1]), (d[0], 0, d[1]), (0, 1, 0), (o[0], 0, o[1]))
            y0 = self.floor - self.base
            H = y0 + 3.0
            whole = box(0, 0, L, H)
            sd = self.seed + 17

            def gone(s, y):
                x, z = a[0] + d[0] * s, a[1] + d[1] * s
                return y > y0 - 0.1 + 3.6 * np.clip(noise2(np.asarray(x) * 0.23, np.asarray(z) * 0.23, sd) * 1.7 - 0.72, 0, 1) + 0.5 * noise2(np.asarray(x) * 1.3, np.asarray(z) * 1.3, sd + 1)
            cut = fallen_blocks(whole, gone)
            p = held(whole.difference(cut), LineString([(0, 0), (L, 0)]), 0.06)
            if p.is_empty:
                continue
            off = cut.buffer(0.22, join_style='mitre')
            for q, kind in ((p.difference(off), 0), (p.intersection(off), 255)):
                face(out, q, fr, 0.0, 1, 'Wall', (*self.paint, 0.3), (kind, gid, 0, self.damp * 255), (0.8 * i, 0.0 if kind else -y0))
                face(out, q, fr, -TE, -1, 'Wall', (*self.inner[i % 3], 0.15), (kind, gid, 128, self.damp * 255), (0.8 * i, 0.0 if kind else -y0))
            rim(out, p, fr, -TE, 0.0, 'Wall', lambda m, n: ((0.62, 0.58, 0.52, 0.5), (255, gid, 0, 0)), False, lambda m, n2: n2[1] < -0.9 and m[1] < 0.02)


def strewn(props, cut, a, d, o, ground, r, share=0.20, most=22, base=None, both=True, start=None):
    """What a broken wall has lost lies at its foot: blocks, some of them whole. `cut` is what is gone, in the wall's
    own measure (along, up); a, d, o: where it begins, its direction, its outer side."""
    lost = [q for q in polys(cut) if q.area > 0.05]
    area = sum(q.area for q in lost)
    if not lost:
        return
    n = int(min(area / 0.08 * share * r.uniform(0.7, 1.3), most))
    p = np.array([q.area for q in lost]) / area
    for _ in range(n):
        q = lost[int(r.choice(len(lost), p=p))]
        x0, y0, x1, y1 = q.bounds
        s = r.uniform(x0 - 0.25, x1 + 0.25)
        far = 0.16 + min(r.exponential(0.55), 2.6)
        sg = 1 if not both or r.random() < 0.55 else -1
        w = np.array(a) + np.array(d) * s + np.array(o) * far * sg
        k = str(r.choice(['chunk_g', 'chunk_h', 'chunk_c', 'chunk_d', 'chunk_e', 'chunk_f', 'chunk_b'], p=[.27, .27, .10, .11, .10, .12, .03]))
        t = r.uniform(0.70, 1.0)
        lie = r.random()
        y = ground(w[0], w[1])
        size = r.uniform(0.5, 1.0) if k == 'chunk_b' else r.uniform(0.85, 1.12) if k in ('chunk_g', 'chunk_h') else r.uniform(0.5, 1.2)
        c = (1.16, 1.20, 1.28) if k in ('chunk_g', 'chunk_h') else (1.0, 0.98, 0.95)              # (the grey of the wall they fell out of)
        props.append([k, [round(float(w[0]), 2), round(float(y - r.uniform(0.0, 0.10)), 2), round(float(w[1]), 2)], round(r.uniform(0, 6.28), 2), round(size, 2), [round(t * q_, 2) for q_ in c] + [1.0],
                      round(r.normal(0, 0.16) + (math.pi / 2 if lie < 0.35 else 0), 2), round(r.normal(0, 0.22), 2)])


def mound(out, props, x, z, R, top, ground, r, gid, n=15, lumps=True):
    """A heap on the open ground: one of the ready ones (inside.py), stretched, and lumps round it."""
    k, yaw = int(r.integers(5)), r.uniform(0, 6.28)
    y = ground(x, z)
    props.append(['heap_%d' % k, [round(x, 2), round(y - 0.02, 2), round(z, 2)], round(yaw, 2), [round(R, 2), round(top, 2), round(R, 2)], [1, 1, 1, 1], 0.0, 0.0])
    if not lumps:
        return
    for _ in range(int(4 + 3.2 * R)):
        a, d = r.uniform(0, 2 * math.pi), R * math.sqrt(r.uniform(0.02, 1.2))
        u, v = x + math.cos(a) * d, z + math.sin(a) * d
        q = d / R
        h = top * max(0.0, 1 - q * 1.02) ** 1.1 * 0.92                    # (about where the heap's face lies)
        y = ground(u, v) + h - 0.05
        kind = str(r.choice(['chunk_a', 'chunk_b', 'chunk_g', 'chunk_h', 'chunk_c', 'chunk_d', 'chunk_e', 'chunk_f'], p=[.13, .13, .15, .15, .11, .11, .11, .11]))
        s = r.uniform(0.45, 1.25) if kind in ('chunk_a', 'chunk_b') else r.uniform(0.7, 1.5)
        t = r.uniform(0.80, 1.05)
        props.append([kind, [round(u, 2), round(float(y), 2), round(v, 2)], round(r.uniform(0, 6.28), 2), round(s, 2), [round(t, 2), round(t * 0.97, 2), round(t * 0.92, 2), 1.0], round(r.normal(0, 0.35), 2), round(r.normal(0, 0.35), 2)])


def fence(out, props, a, b, ground, seed, h=2.2, state=0.6, gate=None, paint=None):
    """One straight stretch of a plot's wall, from a to b (x, z)."""
    r = np.random.default_rng(seed)
    a, b = np.array(a, float), np.array(b, float)
    L = float(np.linalg.norm(b - a))
    if L < 0.8:
        return
    d = (b - a) / L
    o = np.array([d[1], -d[0]])
    s = np.linspace(0, L, max(2, int(L / 1.5) + 1))
    g = np.array([ground(*(a + d * x)) for x in s])
    base = float(g.min()) - 0.35
    H = float(np.median(g)) - base + h
    fr = Frame((a[0], base, a[1]), (d[0], 0, d[1]), (0, 1, 0), (o[0], 0, o[1]))
    whole = box(0, 0, L, H)
    sd = int(r.integers(1 << 30))
    foot = H - h
    lie = np.random.default_rng(sd + 5)

    def gone(x, y):
        k = noise2(np.asarray(x) * 0.28 + 1.7, np.asarray(x) * 0 + 4, sd)
        k2 = noise2(np.asarray(x) * 1.6, np.asarray(x) * 0 + 1, sd + 1)
        lim = np.where(k < state, 9.0, foot + h * np.clip(1.0 - (k - state) * 7.0, 0.0, 1.0)) + (k2 - 0.5) * 0.5
        return y > lim
    cut = fallen_blocks(whole, gone)
    p = whole.difference(cut)
    strewn(props, cut.intersection(box(0, foot + 0.1, L, H + 1)), a, d, o, ground, lie, 0.22, 26)
    if gate:
        p = p.difference(box(gate - 1.6, 0, gate + 1.6, H + 1))
    p = held(p, LineString([(0, 0), (L, 0)]), 0.1)
    if p.is_empty:
        return
    gid = float(r.random()) * 255
    col = (*(paint if paint is not None else rgb(PAINTS[int(r.integers(len(PAINTS)))])), h / 20.0)
    bare = r.random() < 0.45
    off = whole if bare else cut.buffer(0.2, join_style='mitre')
    t = 0.075
    for side in (1, -1):
        for q, kind in ((p.difference(off), 0), (p.intersection(off), 255)):
            face(out, q, fr, side * t, side, 'Wall', col, (kind, gid, 0, 0), (0.0, 0.0 if kind else -foot))
    rim(out, p, fr, -t, t, 'Wall', lambda m, n: ((0.62, 0.58, 0.52, 0.5), (255, gid, 0, 0)), False, lambda m, n2: n2[1] < -0.9 and m[1] < 0.02)

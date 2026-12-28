"""The land round the Sheraton (its plan: tools/town/sheraton_site.py): drives,
lawns, kerbs, the terraces before both fronts, stairs, the pool, the walls with
their gates, what grows and what stands in the garden. The hotel has been
empty for some years: the turf is dry, sand lies in the corners, half of the
flowers still bloom, the pool holds a green rest of its water.
All of the land is one skin without gaps (surface 'Grounds'): layers of
outlines, the later over the earlier, cut along each other and along a grid."""
import shapely
from shapely import affinity
from shapely.geometry import LineString, MultiLineString, Point, Polygon, box
from shapely.ops import polygonize, unary_union

from sheraton_plan import *  # noqa: F403
from sheraton_plan import _unit3
import sheraton_site as S  # noqa: E402
from shape import noise2  # noqa: E402
from sheraton_site import H  # noqa: E402

STONE, SLABS, TAR, TURF, EARTH, PALE, MOSAIC, PAINT, CEMENT, SAND, TILES = range(11)       # what grounds.gdshader knows
TINT = {STONE: (0.665, 0.565, 0.455), SLABS: (0.655, 0.575, 0.485), TAR: (0.30, 0.29, 0.28), TURF: (0.98, 0.98, 0.98), EARTH: (0.80, 0.66, 0.53), PALE: (0.76, 0.70, 0.61),
        MOSAIC: (0.45, 0.63, 0.71), PAINT: (0.80, 0.78, 0.73), CEMENT: (0.66, 0.62, 0.56), SAND: (0.76, 0.66, 0.52), TILES: (0.77, 0.695, 0.585)}
CREAM = (0.80, 0.715, 0.56)
STEP = (0.165, 0.15, 0.14, 0.6)                                # the dark slate of the steps
STEEL = (0.17, 0.155, 0.14, 0.45)
DECK = 0.45                                                    # the terraces before the front
FOOT_H = Polygon([(-14.29, -1.55), (14.3, -1.55), (14.3, 0), (24.6, 0), (24.6, -4.55), (32.0, -4.55), (32.0, 0), (42.2, 0), (42.2, 1.9), (43.4, 1.9), (43.4, -1.75), (56.4, -1.75), (56.4, 17.85), (52.1, 17.85), (52.1, 21.2), (55.75, 21.2), (55.75, 27.0),
                  (54.65, 27.0), (54.65, 56.6), (56.25, 56.6), (56.25, 73.4), (38.0, 73.4), (38.0, 79.37), (26.4, 79.37), (26.4, 32.63), (25.69, 33.34), (21.31, 28.96), (22.02, 28.25), (-18.69, 28.25), (-18.69, 9.69), (-14.29, 9.69)])
FOOT_C = Polygon([(59.35, 0.96), (72.25, 0.96), (72.25, -1.55), (117.9, -1.55), (117.9, 0), (119.7, 0), (119.7, -1.55), (130.35, -1.55), (130.35, 7.9), (127.1, 7.9), (127.1, 26.9), (130.5, 26.9), (130.5, 56.5), (69.2, 56.5), (69.2, 5.8), (59.35, 5.8)])
ARCADE = Polygon([(-20.05, 29.2), (20.95, 29.2), (25.4, 33.65), (25.4, 51.3), (14.6, 51.3), (14.6, 58.4), (25.4, 58.4), (25.4, 76.9), (26.4, 76.9), (26.4, 87.7), (24.5, 87.7), (24.5, 89.9), (38.6, 89.9), (38.6, 73.0), (26.8, 73.0), (26.8, 30.0), (20.0, 27.9),
                  (-18.6, 27.9), (-18.6, 9.6), (-14.2, 9.6), (-14.2, -1.2), (-20.05, -1.2), (-20.05, 3.9), (-21.65, 3.9), (-21.65, 5.7), (-20.05, 5.7)])
RAMP2 = box(22.9, 76.9, 26.4, 87.7)                            # the two flights up to the bar at wing B's end
FRONT = Polygon([(36.7, -2.95), (104.6, -2.95), (104.6, -1.0), (71.0, -1.0), (71.0, 2.0), (59.3, 2.0), (59.3, 6.1), (56.4, 6.1), (56.4, 0.2), (36.7, 0.2)])
FRONT_L = Polygon([(-5.2, -2.95), (20.7, -2.95), (20.7, 0.2), (-5.2, 0.2)])
FRONT_B = Polygon([(118.0, -3.2), (129.0, -3.2), (129.0, -1.4), (118.0, -1.4)])


def dense(P, step=1.6):
    """The same line with a point at least every `step` metres."""
    P = np.asarray(P, float)
    out = [P[0]]
    for a, b in zip(P[:-1], P[1:]):
        n = max(int(np.ceil(np.linalg.norm(b - a) / step)), 1)
        out += [a + (b - a) * i / n for i in range(1, n + 1)]
    out = np.array(out)
    return out[np.concatenate([[True], np.linalg.norm(np.diff(out, axis=0), axis=1) > 1e-3])]


def ring(p, step=1.6):
    """A polygon's outline, counter-clockwise, first point not repeated."""
    c = np.asarray(shapely.geometry.polygon.orient(p).exterior.coords)
    return dense(c, step)[:-1]


def soft(x, a, b):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


LAND = S.PLOT.union(box(-55, -124, 153, -40)).union(S.ROAD).union(box(16, -118, 128.5, -111.5))        # all that is the hotel's


def room(Room):
    """What the town has to know to leave this land free (tools/ruins/plots.py)."""
    world = lambda p: Polygon([SITE.at(tuple(q))[[0, 2]] for q in p.exterior.coords])
    back = lambda x, z: SITE.back(np.stack([np.ravel(x), np.zeros(np.size(x)), np.ravel(z)], 1))

    def high(x, z):
        return (SITE.o[1] + H(back(x, z))).reshape(np.shape(x))

    def floor(x, z):                                           # the pool
        q = back(x, z)
        near = shapely.dwithin(S.POOL, shapely.points(q), 3.0)
        return (SITE.o[1] + np.where(near, -4.6, 9.0)).reshape(np.shape(x))
    roads = unary_union([S.ROAD, S.BAYS_N, S.BAYS_S, S.ENTRY, S.PARK_W, S.PARK_E, S.PARK_F, S.LANE_F, S.BACKLANE]).difference(S.MEDIAN)
    stone = unary_union([S.PAVED, S.WESTSQUARE, S.SQUARE, S.WALK_W, S.WALK_E, S.APRON, S.CAPRON, FOOT_H, FOOT_C]).difference(unary_union([S.LAWN, S.OVAL, S.BED_L, S.BED_A, S.BED_B, S.BED_C]).buffer(0))
    return Room('sheraton', world(LAND), high, floor, [(world(p), 60) for q in (stone, roads) for p in polys(q)])


class Grounds(Base):
    PARTS = 'abfgcde'                                          # d: what is fine before the front, e: in the garden

    def grounds(self):
        self.land = Out()                                      # always drawn
        self.props = []
        self.r = np.random.default_rng(1964)
        self.heaps = self.blown_in()
        self.surface()
        self.edges()
        self.marks()
        self.terraces()
        self.court()
        self.plinths()
        self.pool()
        self.walls()
        self.dunes()
        self.nets()
        self.street()
        self.plants()
        self.things()

    # -- the land -----------------------------------------------------------------------------------------
    def lay(self, layers, region, grids, high=H):
        """layers: (outline, kind, sand, options) from below upwards; grids: (box, step) where the land is not flat."""
        o = self.land
        lines = [region.boundary] + [l[0].intersection(region).boundary for l in layers]
        for b, step in grids:
            u0, v0, u1, v1 = b.bounds
            g = [LineString([(u, v0), (u, v1)]) for u in np.arange(u0, u1 + 0.01, step)] + [LineString([(u0, v), (u1, v)]) for v in np.arange(v0, v1 + 0.01, step)]
            lines.append(MultiLineString(g).intersection(region))
        for at, d, m, long, wide in self.where:                # rings round the drifts: there is more sand there
            for e in (0.80, 1.35):
                t = np.arange(12) * np.pi / 6
                g = Polygon(at + np.outer(0.35 * long + np.cos(t) * e * 0.75 * long, d) + np.outer(np.sin(t) * e * 0.62 * wide, m))
                if g.intersects(region):
                    lines.append(g.exterior.intersection(region))
        for d in (2.5, 8.0):                                   # along the land's edge: the desert comes in over it
            g = LAND.buffer(-d).boundary
            if g.intersects(region):
                lines.append(g.intersection(region))
        cells = list(polygonize(unary_union(lines)))
        c = np.array([q.representative_point().coords[0] for q in cells])
        inside = shapely.contains_xy(region, c[:, 0], c[:, 1])
        which = np.full(len(cells), -1)
        for i, l in enumerate(layers):
            which[shapely.contains_xy(l[0], c[:, 0], c[:, 1])] = i
        tan = SITE.way((1, 0))
        for i, l in enumerate(layers):
            P, T, n = [], [], 0
            for j in np.nonzero((which == i) & inside)[0]:
                v, t = triangles(cells[j])
                P.append(v)
                T.append(t + n)
                n += len(v)
            if not n:
                continue
            P, T = np.concatenate(P), np.concatenate(T)
            P, inv = np.unique(P.round(4), axis=0, return_inverse=True)
            T = inv.reshape(-1)[T]
            kind, sand, k = l[1], l[2], l[3] if len(l) > 3 else {}
            swell, edge = k.get('swell', 0.0), l[0].boundary

            def up(q):
                y = high(q) if 'high' not in k else k['high'](q)
                return y + swell * soft(shapely.distance(edge, shapely.points(q)), 0.0, 2.2) if swell else y
            e = 0.4
            du = (up(P + [e, 0]) - up(P - [e, 0])) / (2 * e)
            dv = (up(P + [0, e]) - up(P - [0, e])) / (2 * e)
            N = np.stack([-du, np.ones(len(P)), -dv], 1)
            W = np.stack([SITE.way(q) for q in P]) + SITE.o
            W[:, 1] = SITE.o[1] + up(P)
            N = N[:, :1] * SITE.way((1, 0)) + N[:, 1:2] * UP + N[:, 2:] * SITE.way((0, 1))
            N /= np.linalg.norm(N, axis=1, keepdims=True)
            C = np.tile((*k.get('tint', TINT[kind]), sand), (len(P), 1))
            if kind != MOSAIC:
                C[:, 3] = np.clip(sand + np.maximum(self.dusted(P) * 0.62, 0.9 * (1 - soft(shapely.distance(LAND.exterior, shapely.points(P)), 0.0, 8.0))), 0, 1)
            o.add('Grounds', W, N, T, P, C, (kind * 20, 0, 0, 0), tan, None, k.get('solid', True))

    def dusted(self, P):
        """How near a place is to a drift: 1 beside it, 0 away from all of them."""
        out = np.zeros(len(P))
        for at, d, m, long, wide in self.where:
            q = P - at
            e = np.hypot((q @ d - 0.35 * long) / (0.75 * long), (q @ m) / (0.62 * wide))
            out = np.maximum(out, 1 - soft(e, 0.75, 1.32))
        return out

    def surface(self):
        """Everything one walks on out of doors."""
        plot = LAND
        inside = unary_union([FOOT_H, FOOT_C, ARCADE, RAMP2.intersection(box(0, 0, 99, 86.3)), box(24.5, 86, 26.4, 87.7), FRONT, FRONT_L, FRONT_B, S.POOL])
        self.region = plot.difference(inside)
        court = Polygon([(56.2, 9), (69.2, 5.6), (69.2, 56.6), (131, 56.6), (131, 0.4), (164.6, 0.4), (164.6, 74), (110, 86), (20, 86), (26, 79), (38, 73), (56.2, 73)])
        roads = unary_union([S.ROAD, S.BAYS_N, S.BAYS_S, S.ENTRY, S.PARK_W, S.PARK_E, S.PARK_F, S.LANE_F, S.BACKLANE])
        pit = [box(u - 0.75, v - 0.75, u + 0.75, v + 0.75) for u, v in S.PITS + S.WPITS + [(1.0, -47.4), (90.0, -43.4), (-14.0, -47.0), (-28.0, -47.0), (104.0, -43.4), (124.0, -43.4)]]
        lawn = dict(swell=0.10)
        layers = [(plot, SAND, 0.95), (court, CEMENT, 0.45), (S.GARDEN, STONE, 0.36), (S.PAVED, STONE, 0.30),
                  (S.WESTSQUARE.union(box(-8, -36.9, -3, -30)), SLABS, 0.34), (S.SQUARE.buffer(0.6).intersection(box(50, -31.4, 90, 0)), SLABS, 0.34), (S.WALK_W, SLABS, 0.42), (S.WALK_E, SLABS, 0.40),
                  (roads, TAR, 0.24), (S.APRON, SLABS, 0.24), (S.CAPRON, SLABS, 0.24)]
        layers += [(p, CEMENT, 0.40, dict(tint=(0.70, 0.67, 0.62))) for p in S.CROSS]
        layers += [(p, PALE, 0.25, dict(tint=(0.62, 0.55, 0.46))) for p in [q.buffer(0.14, join_style='mitre') for q in pit]] + [(p, EARTH, 0.40, dict(tint=(0.45, 0.38, 0.32))) for p in pit]
        layers += [(p, TURF, 0.20, lawn) for p in [S.LAWN, S.OVAL, S.MEDIAN, S.GLAWN] + S.SLAWNS]
        layers += [(p, EARTH, 0.42, dict(swell=0.16)) for p in [S.BED_L, S.BED_A, S.BED_B, S.BED_C, S.GRASSBED] + S.WBEDS + list(S.GBEDS.values())]
        # round the pool: brown slabs, the white grate, slabs again, a thin white edge
        w = [S.POOL.buffer(d) for d in (0.45, 0.60, 1.05, 1.13)]
        layers += [(w[3], PALE, 0.25, dict(tint=(0.80, 0.76, 0.68))), (w[2], PALE, 0.30, dict(tint=(0.60, 0.50, 0.40))), (w[1], PALE, 0.20, dict(tint=(0.80, 0.77, 0.70))), (w[0], PALE, 0.30, dict(tint=(0.62, 0.52, 0.41)))]
        self.lay(layers, self.region, [(box(-37, -36, 143, 0), 3.0), (box(-54, 0, 26, 104), 6.0), (box(-70, -36, -37, 104), 11.0), (box(143, -36, 165, 104), 11.0), (box(26, 0, 143, 104), 9.0)])
        # what the ramps lie on
        a = Polygon([(36.7, -2.95), (40.0, -2.95), (40.0, 0.0), (36.7, 0.0)])
        self.lay([(a, SLABS, 0.35, dict(high=lambda q: np.interp(q[:, 0], [36.7, 40.0], [-0.05, DECK])))], a, [])
        a = Polygon([(17.4, -2.95), (20.7, -2.95), (20.7, 0.0), (17.4, 0.0)])
        self.lay([(a, SLABS, 0.35, dict(high=lambda q: np.interp(q[:, 0], [17.4, 20.7], [DECK, -0.07])))], a, [])
        a = Polygon([(118.0, -3.2), (121.75, -3.2), (121.75, -1.4), (118.0, -1.4)])
        self.lay([(a, SLABS, 0.35, dict(high=lambda q: np.interp(q[:, 0], [118.0, 121.75], [-0.40, DECK])))], a, [])

    def kerb(self, line, w=0.17, h=0.11, closed=False, tint=(0.77, 0.71, 0.62), high=H, k=1):
        """A stone edge along a line, its outer face on it, the rest to the left (k = -1: to the right)."""
        P = np.vstack([line, line[:1]]) if closed else np.asarray(line, float)
        P = dense(np.asarray(LineString(P).simplify(0.018).coords), 4.0)
        d = np.diff(P, axis=0)
        L = np.linalg.norm(d, axis=1)
        m = np.stack([-d[:, 1], d[:, 0]], 1) / L[:, None] * k
        if closed:
            a, b = np.vstack([m[-1:], m]), np.vstack([m, m[:1]])
        else:
            a, b = np.vstack([m[:1], m]), np.vstack([m, m[-1:]])
        n = a + b
        n /= np.maximum((n * a).sum(1), 0.5)[:, None]
        Q = P + n * w
        run = np.concatenate([[0], np.cumsum(L)])
        y = high(P)
        A = lambda p, z: np.stack([SITE.way(q) for q in p]) + SITE.o + np.outer(z, UP)
        rows = [(A(P, y - 0.06), A(P, y + h), 0.0, h, -n), (A(P, y + h), A(Q, y + h), h, h + w, None), (A(Q, y + h), A(Q, y - 0.02), h + w, 2 * h + w, n)]
        t = np.gradient(P, axis=0)
        t = np.stack([SITE.way(q / np.linalg.norm(q)) for q in t])
        t = np.vstack([t, t])
        i = np.arange(len(P) - 1)
        c = len(P)
        T = np.concatenate([np.stack([i, i + 1, i + 1 + c], 1), np.stack([i, i + 1 + c, i + c], 1)])
        for lo, hi, v0, v1, m in rows:
            N = np.repeat(UP[None], c, 0) if m is None else np.stack([SITE.way(q) for q in m])
            N = N / np.linalg.norm(N, axis=1, keepdims=True)
            self.land.add('Grounds', np.vstack([lo, hi]), np.vstack([N, N]), T, np.vstack([np.stack([run, np.full(c, v0)], 1), np.stack([run, np.full(c, v1)], 1)]), (*tint, 0.22), (PALE * 20, 0, 0, 0), t)

    def edges(self):
        for p in [S.LAWN, S.OVAL, S.MEDIAN, S.GLAWN, S.GRASSBED] + S.SLAWNS + S.WBEDS + [S.BED_L, S.BED_A, S.BED_B, S.BED_C]:
            self.kerb(ring(p, 9.0), closed=True)
        for p in S.GBEDS.values():
            self.kerb(ring(p, 9.0), closed=True, w=0.13, h=0.07, tint=(0.66, 0.57, 0.46))
        self.kerb(S.KERB_L, k=1, h=0.05)
        self.kerb(S.CKERB_L, k=1, h=0.05)
        self.kerb(S.CKERB_R, k=1, h=0.07)
        # the road's own edges, open where the drives and the crossings meet it
        v = lambda u, s: np.stack([u, S.road_middle(u) + s * S.HALFROAD], 1)
        for s, spans in ((1, ((-37, -13.8), (-13.8, -7.0), (142, 164))), (-1, ((-37, -7.0), (-2.1, 14.0), (46.0, 57.8), (84.0, 110.6), (117.4, 142.0)))):
            for a, b in spans:
                self.kerb(v(np.arange(a, b + 0.01, (b - a) / max(round((b - a) / 4), 1)), s), k=s)
        self.kerb(np.array([(46.0, -41.6), (43.3, -45.7), (41.2, -46.7), (38.2, -51.8), (37.5, -54.1), (37.5, -110)], float), k=1)
        self.kerb(np.array([(14.0, -43.8), (18.6, -44.8), (20.2, -47.0), (20.2, -110)], float), k=-1)

    def stripe(self, a, b, w=0.12, z=0.012, no=None):
        """A painted line from a to b."""
        a, b = np.asarray(a, float), np.asarray(b, float)
        d = (b - a) / np.linalg.norm(b - a)
        n = np.array([-d[1], d[0]]) * w / 2
        self.paint(np.array([a - n, b - n, b + n, a + n]), z)

    def paint(self, P, z=0.012):
        P = np.asarray(P, float)
        for q in polys(Polygon(P)):
            v, t = triangles(q)
            W = np.stack([SITE.way(p) for p in v]) + SITE.o + np.outer(H(v) + z, UP)
            self.land.add('Grounds', W, UP, t, v, (*TINT[PAINT], 0.24), (PAINT * 20, 0, 0, 0), SITE.way((1, 0)))

    def arrow(self, at, way, turn=0, k=1.0):
        """An arrow on the asphalt, 4 m long; turn: -1, 1 = with a branch to that side."""
        d = np.asarray(way, float) / np.linalg.norm(way)
        n = np.array([-d[1], d[0]])
        for q in [[(-2, -0.09), (0.9, -0.09), (0.9, 0.09), (-2, 0.09)], [(0.8, -0.36), (2.0, 0), (0.8, 0.36)]] + ([[(-0.7, 0), (0.1, 0.62 * turn), (0.25, 0.50 * turn), (-0.5, -0.02)], [(-0.25, 0.75 * turn), (0.55, 1.05 * turn), (0.42, 0.20 * turn)]] if turn else []):
            self.paint(np.asarray(at) + np.array([d * x * k + n * y * k for x, y in q]))

    def marks(self):
        # the lay-bys on both sides of the way across
        for v0, v1 in ((-31.65, -34.45), (-41.15, -43.75)):
            for v in (v0, v1):
                self.stripe((62.6, v), (79.6, v))
            for i in range(6):
                u = 62.6 + 17.0 * i / 6
                self.stripe((u, v0 if i % 2 else v1), (u + 17.0 / 6, v1 if i % 2 else v0), 0.10)
                self.stripe((u, v0), (u, v1), 0.10)
            self.stripe((79.6, v0), (79.6, v1), 0.10)
        for u in list(np.arange(-34, 16, 11.0)) + [25.0, 38.4, 49.5] + list(np.arange(88, 174, 11.0)):
            self.stripe((u, S.road_middle(u)), (u + 3, S.road_middle(u + 3)))
        self.stripe((62.6, -38.0), (79.6, -38.0))
        # squares across the mouths of the drives
        for a, b in ((-0.6, 16.0), (40.5, 56.0), (86.2, 98.5), (127.5, 139.6)):
            for u in np.arange(a, b, 1.05):
                v = S.road_middle(u) + S.HALFROAD + 0.28
                self.paint([(u, v - 0.24), (u + 0.5, v - 0.24), (u + 0.5, v + 0.24), (u, v + 0.24)])
        for u in np.arange(30.8, 37.4, 1.05):
            self.paint([(u, -49.5), (u + 0.5, -49.5), (u + 0.5, -49.0), (u, -49.0)])
        for at, way, turn in (((33.0, -38.7), (1, 0), 0), ((14.5, -42.0), (-1, 0), 1), ((52.0, -36.9), (-1, 0), 1), ((52.5, -40.3), (1, 0), 0), ((86.8, -36.3), (-1, 0), 0), ((105.0, -39.7), (1, 0), -1), ((23.4, -52.0), (0, -1), 0), ((34.0, -54.5), (0, 1), 1), ((114.0, -52.0), (0, 1), 0)):
            self.arrow(at, way, turn)
        # the car parks' bays
        rows = [(u, -112.0, -56.0) for u in (-27.0, -17.0, -5.0, 5.0)] + [(-47.0, -112.0, -44.0)]
        for u, v0, v1 in rows:
            for v in np.arange(v0, v1 + 0.1, 2.5):
                self.stripe((u - 5 if u != -47.0 else u - 5, v), (u + 5, v), 0.10)
            self.stripe((u, v0), (u, v1), 0.10)
        for u in (59.0, 84.5):
            for v in np.arange(-108.0, -54.0, 2.5):
                self.stripe((u - 5, v), (u + 5, v), 0.10)
            self.stripe((u, -108.0), (u, -55.5), 0.10)
        for u in (133.0, 148.0):
            for v in np.arange(-112.0, -56.0, 2.5):
                self.stripe((u - 2.6, v), (u + 2.6, v), 0.10)

    # -- terraces, stairs ---------------------------------------------------------------------------------
    def foot(self, a, b, y, o=None, col=CREAM, cap=0.10, y1=None, deep=0.30, high=H, solid=True):
        """The wall under an edge (outside on the right hand going a -> b), y high there (y1 at its end), a white stone on it."""
        o = self.land if o is None else o
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = float(np.linalg.norm(b - a))
        y1 = y if y1 is None else y1
        n = max(int(L / 3), 1)
        s = np.linspace(0, L, n + 1)
        g = high(a + (b - a) * (s / L)[:, None])
        fr = SITE.frame(a, b)
        p = Polygon(np.vstack([np.stack([s, np.minimum(g - deep, min(y, y1) - 0.02)], 1), [(L, y1), (0, y)]])).buffer(0)
        face(o, p, fr, 0, 1, 'Wall', (*col, 0.1), (OUTER, 0.31 * 255, 0, 0), (0, -float(g.mean())), None, solid)
        if cap:
            q = Polygon([(-0.0, y - cap), (L, y1 - cap), (L, y1 + 0.012), (-0.0, y + 0.012)])
            f2 = Frame(fr.o, fr.s, fr.t, fr.n)
            plate(o, q, f2, -0.30, 0.05, 'Trim', WHITE, skip=lambda m, k: k[1] < -0.9)
        return fr, L

    def balustrade(self, o, fr, P, d=-0.12, h=1.10, gap=1.42, glass=True):
        """A dark rail on thin posts with glass between them, along points (metres along, up); some of the glass is gone."""
        P = np.asarray(P, float)
        for a, b in zip(P[:-1], P[1:]):
            w = b[0] - a[0]
            k = max(int(round(w / gap)), 1)
            for i in range(k + 1):
                p = a + (b - a) * i / k
                slab(o, fr, 'Trim', p[0] - 0.022, p[0] + 0.022, p[1], p[1] + h, d - 0.022, d + 0.022, STEEL, leave='bt')
                if i == k or not glass or self.r.random() < 0.22:
                    continue
                q0, q1 = p + [0.05, 0], a + (b - a) * (i + 1) / k - [0.05, 0]
                q = np.array([q0 + [0, 0.10], q1 + [0, 0.10], q1 + [0, h - 0.12], q0 + [0, h - 0.12]])
                if self.r.random() < 0.10:                     # a corner still hangs in the frame
                    q[2] = q0 + (q1 - q0) * 0.45 + [0, 0.35]
                for sg in (1, -1):
                    o.add('Pane', fr.at(q, d + sg * 0.004), fr.n * sg, [[0, 1, 2], [0, 2, 3]], q, (1, 1, 1, 1), (0, 0, 0, 0), fr.s)
            bar(o, fr.at([a + [0, h]], d)[0], fr.at([b + [0, h]], d)[0], 0.03, STEEL, 'Trim', sides=5)
            if not glass:
                bar(o, fr.at([a + [0, h * 0.55]], d)[0], fr.at([b + [0, h * 0.55]], d)[0], 0.016, STEEL, 'Trim', sides=3)
            r = np.array([a, b, b + [0, h], a + [0, h]])
            o.solid.append(fr.at(r, d)[[0, 1, 2, 0, 2, 3]])

    def steps(self, a, b, y, n, rise, tread=0.36, rest=None, near=None, sides=(True, True), rails=True, col=STEP, wall=(0.72, 0.655, 0.54, 0.9)):
        """n dark steps down from the edge a-b (outside on the right hand going there), y high; rest: (after how many, how long)."""
        o, near = self.land, near
        fr = SITE.frame(a, b)
        W = float(np.hypot(b[0] - a[0], b[1] - a[1]))
        prof, d, h = [(0.0, y)], 0.0, y
        lamps = []
        for i in range(n):
            h -= rise
            prof.append((d, h))
            if i % 2 == 0:
                lamps.append((d, h + rise / 2))
            if i == n - 1:
                break
            d += tread if not (rest and i == rest[0] - 1) else rest[1]
            prof.append((d, h))
        prism(o, fr, 'Trim', 0, W, prof, col, ends=False)
        for q in lamps:
            slab(near, fr, 'Trim', W / 2 - 0.07, W / 2 + 0.07, q[1] - 0.05, q[1] + 0.05, q[0] - 0.01, q[0] + 0.012, (0.70, 0.66, 0.55, 0.4), leave='wlrbt')
        nose = np.array([prof[2 * i] for i in range(n)] + [(d + tread, h)])                            # the line over the noses
        for p, q in zip(nose[:-1], nose[1:]):
            R = np.array([fr.o + fr.s * s + fr.n * z[0] + UP * z[1] for s, z in ((0, p), (W, p), (W, q), (0, q))])
            o.solid.append(R[[0, 1, 2, 0, 2, 3]])
        for s, on in zip((-0.30, W), sides):
            if not on:
                continue
            f2 = Frame(fr.o + fr.s * (s + 0.30), fr.n, UP, fr.s)
            top = np.vstack([[(0, y + 0.14)], nose[1:] + [0.0, 0.26]])
            p = Polygon(np.vstack([[(0, h - 0.6)], top, [(nose[-1][0], h - 0.6)]])).buffer(0)
            plate(o, p, f2, -0.30, 0, 'Trim', wall, back=True, solid=True)
            c = np.vstack([top, top[::-1] + [0, 0.045]])
            plate(o, Polygon(c).buffer(0), f2, -0.33, 0.03, 'Trim', WHITE, back=True)
            if rails and near is not None:
                k = [0, *[i for i in range(1, len(top) - 1) if abs((top[i + 1] - top[i])[1] / max((top[i + 1] - top[i])[0], 0.01) - (top[i] - top[i - 1])[1] / max((top[i] - top[i - 1])[0], 0.01)) > 0.12], len(top) - 1]
                self.balustrade(near, f2, top[k] + [0, 0.045], -0.15, 0.92, glass=False)
        return fr, W, nose

    def tiled(self, p, y, sand=0.34):
        self.lay([(p, TILES, sand, dict(high=lambda q: np.full(len(q), float(y))))], p, [(p.envelope, 6.0)])

    def terraces(self):
        """Before the front on both sides of the porch, and at the conference centre's box."""
        o, d = self.land, self.near['d']
        for p, y in ((FRONT.difference(box(30, -9, 40, 9)), DECK), (FRONT_L.difference(box(17.4, -9, 30, 9)), DECK), (FRONT_B.difference(box(110, -9, 121.75, 9)), DECK)):
            self.tiled(p.difference(FOOT_H.union(FOOT_C)), y)
        v = -2.95
        a, b = 69.0, 72.05                                     # the steps to the middle square
        self.foot((40.0, v), (a - 0.3, v), DECK)
        self.foot((b + 0.3, v), (104.6, v), DECK)
        self.foot((104.6, v), (104.6, -1.5), DECK)
        self.foot((36.7, v), (40.0, v), -0.05, y1=DECK)
        fr = SITE.frame((36.7, v), (104.6, v))
        self.balustrade(d, fr, [(0, -0.04), (3.3, DECK)])
        self.balustrade(d, fr, [(3.3, DECK), (a - 36.7 - 0.15, DECK)])
        self.balustrade(d, fr, [(b - 36.7 + 0.15, DECK), (104.6 - 36.7 - 0.1, DECK)])
        self.balustrade(d, SITE.frame((104.6, v), (104.6, -1.55)), [(0.1, DECK), (1.35, DECK)])
        self.steps((a, v), (b, v), DECK, 10, 0.155, near=d)
        # a wall closes the way between the hotel and the conference centre
        s = self.side((59.35, 6.15), (56.4, 6.15), -0.6, 3.2, thick=0.2)
        s.cut.append(rect(0.9, 2.0, DECK, 2.65))
        s.draw(o, None)
        self.metal(o, s.fr, 0.9, 2.0, DECK, 2.65, -0.12)
        s = self.side((56.4, 5.95), (59.35, 5.95), -0.4, 3.2, thick=0.2)
        self.metal(o, s.fr, s.L - 2.0, s.L - 0.9, DECK, 2.65, -0.05)
        s.cut.append(rect(s.L - 2.0, s.L - 0.9, DECK, 2.65))
        s.draw(o, None)
        slab(o, SITE.frame((56.4, 5.95), (59.35, 5.95)), 'Trim', 0, 2.95, 3.2, 3.32, -0.24, 0.04, WHITE, leave='lr')
        self.steps((58.55, 6.15), (57.3, 6.15), DECK, 5, 0.155, near=d, rails=False)
        # the left one, from the cafe's steps to the porch
        self.foot((-5.2, v), (17.4, v), DECK)
        self.foot((17.4, v), (20.7, v), DECK, y1=-0.07)
        self.foot((-5.2, -1.55), (-5.2, v), DECK)
        fr = SITE.frame((-5.2, v), (20.7, v))
        self.balustrade(d, fr, [(0.12, DECK), (22.6, DECK)])
        self.balustrade(d, fr, [(22.6, DECK), (25.9, -0.06)])
        # at the box
        self.foot((118.0, -3.2), (121.75, -3.2), -0.40, y1=DECK)
        self.foot((121.75, -3.2), (129.0, -3.2), DECK)
        fr = SITE.frame((118.0, -3.2), (129.0, -3.2))
        self.balustrade(d, fr, [(0.1, -0.40), (3.75, DECK)])
        self.balustrade(d, fr, [(3.75, DECK), (10.9, DECK)])
        self.steps((129.0, -3.2), (129.0, -1.6), DECK, 12, 0.155, near=d, sides=(True, False))

    def court(self):
        """The garden's side: the walk before the arcades and round the west end, the wide stair, the stair from the corner's portal, the ramps, the bar on its terrace beyond wing B."""
        o, e = self.land, self.near['e']
        corner = Polygon([(19.0, 29.2), (20.95, 29.2), (25.4, 33.65), (25.4, 36.0), (27, 36), (27, 27), (19, 27)])
        self.tiled(ARCADE.union(corner).difference(FOOT_H.buffer(-0.02)), 0.0)
        # the walls under it, seen from the garden, and their glass
        A = [(25.4, 76.9), (25.4, 58.4), (14.6, 58.4), (14.6, 51.3), (25.4, 51.3), (25.4, 33.65), (20.95, 29.2), (-20.05, 29.2), (-20.05, 5.7), (-21.65, 5.7), (-21.65, 3.9), (-20.05, 3.9), (-20.05, -1.2)]
        for i, (a, b) in enumerate(zip(A[:-1], A[1:])):
            if i in (2, 5, 8):                                 # stairs go down here
                continue
            fr, L = self.foot(a, b, 0.0)
            spans = [(0.1, L - 0.1)]
            if i == 6:                                         # the ramp's head
                spans = [(0.1, 20.95 + 2.5 - 0.1), (20.95 + 5.0, L - 0.1)]
            for p, q in spans:
                self.balustrade(e, fr, [(p, 0), (q, 0)])
        self.steps(A[2], A[3], 0.0, 13, 0.1615, rest=(6, 1.3), near=e)
        self.steps(A[8], A[9], 0.0, 15, 0.163, tread=0.32, rest=(8, 1.2), near=e, sides=(False, True))
        # the portal's stair, across the corner
        m, w = np.array([23.175, 31.425]), 2.35
        t = np.array([HALF, HALF])
        self.steps(m + t * w, m - t * w, 0.0, 12, 0.155, tread=0.355, near=e)
        for sg in (-1, 1):
            p, q = (m + t * w, np.array(A[5])) if sg > 0 else (np.array(A[6]), m - t * w)
            a, b = (np.array(A[5]), m + t * w) if sg > 0 else (m - t * w, np.array(A[6]))
            if np.linalg.norm(b - a) > 0.05:
                fr, L = self.foot(a, b, 0.0)
                self.balustrade(e, fr, [(0.05, 0), (L - 0.05, 0)])
        # the ramp down along wing A
        a = Polygon([(-2.5, 29.2), (-2.5, 31.0), (-19.6, 31.0), (-19.6, 29.2)])
        up = lambda q: np.interp(q[:, 0], [-19.6, -5.0, -2.5], [-2.0, 0.0, 0.0])
        self.lay([(a, SLABS, 0.45, dict(high=up))], a, [(a, 3.0)])
        self.foot((-2.5, 29.2), (-2.5, 31.0), 0.0)
        self.foot((-2.5, 31.0), (-5.0, 31.0), 0.0)
        fr, L = self.foot((-5.0, 31.0), (-19.6, 31.0), 0.0, y1=-2.0)
        self.balustrade(e, fr, [(0, 0), (L - 0.05, -2.0)])
        self.balustrade(e, SITE.frame((-2.5, 29.2), (-2.5, 31.0)), [(0.05, 0), (1.75, 0)])
        self.balustrade(e, SITE.frame((-2.5, 31.0), (-5.0, 31.0)), [(0.05, 0), (2.5, 0)])

        self.bar_terrace(o, e)
        self.arbour(o)

    def bar_terrace(self, o, e):
        """Beyond wing B's end: a ramp in two flights between slanting walls, the terrace with its white pergola."""
        low, mid, k = -2.0, -1.15, 0.25                        # where the ramp starts, where it turns; how thick its walls are
        r1 = lambda q: np.interp(q[:, 1], [78.6, 86.3], [mid, low])
        r2 = lambda q: np.interp(q[:, 1], [78.6, 87.7], [mid, 0.0])
        flat = lambda y: lambda q: np.full(len(q), float(y))
        for p, h in ((box(22.9 + k, 78.6, 24.5, 86.3), r1), (box(24.5 + k, 78.6, 26.4, 87.7), r2), (box(22.9 + k, 76.9 + k, 26.4, 78.6), flat(mid))):
            self.lay([(p, SLABS, 0.45, dict(high=h))], p, [])
        self.foot((22.9, 86.3), (22.9, 76.9), -0.65, y1=-0.15)                                # its outer wall
        self.foot((22.9 + k, 76.9 + k), (22.9 + k, 86.3), -0.15, y1=-0.65, cap=0, high=lambda q: np.interp(q[:, 1], [78.6, 86.3], [mid, low]))
        self.foot((22.9 + k, 86.3), (22.9, 86.3), -0.65, cap=0)
        self.foot((22.9, 76.9), (25.4, 76.9), -0.15)
        self.foot((25.4, 76.9 + k), (22.9 + k, 76.9 + k), -0.15, cap=0, high=flat(mid))
        fr, L = self.foot((26.4, 76.9 + k), (25.4, 76.9 + k), 0.0, high=flat(mid))
        self.balustrade(e, fr, [(0.05, 0), (0.95, 0)])
        self.foot((24.5, 87.7), (24.5, 78.6), 0.30, y1=-0.50, high=lambda q: np.where(q[:, 1] < 86.35, r1(q), H(q)))          # between the flights
        self.foot((24.5 + k, 78.6), (24.5 + k, 87.7), -0.50, y1=0.30, cap=0, high=r2)
        self.foot((24.5, 78.6), (24.5 + k, 78.6), -0.50, cap=0, high=flat(mid))
        fr, L = self.foot((26.4, 87.7), (26.4, 79.42), 0.30, y1=1.05, high=r2)                 # the terrace's own, slanting the other way
        self.foot((26.4 + k, 79.42), (26.4 + k, 87.7), 1.05, y1=0.30, cap=0, high=flat(0.0), solid=False)
        self.foot((26.4 + k, 87.7), (26.4, 87.7), 0.30, cap=0, high=flat(0.0))
        self.balustrade(e, fr, [(0.05, 0), (L, 0)], h=1.16)
        # the terrace: a low kerb with glass on it, steps down to the yard
        E = [(24.5, 87.7), (24.5, 89.9), (38.6, 89.9)]
        for a, b, spans in (((38.6, 89.9), (24.5, 89.9), None), ((24.5, 89.9), (24.5, 87.7), None), ((38.6, 79.4), (38.6, 82.6), None), ((38.6, 85.4), (38.6, 89.9), None)):
            fr, L = self.foot(a, b, 0.0)
            slab(o, fr, 'Trim', 0, L, 0, 0.26, -0.27, 0.03, WHITE, leave='b')
            self.balustrade(e, fr, [(0.06, 0.1), (L - 0.06, 0.1)], h=1.06)
        self.steps((38.6, 82.6), (38.6, 85.4), 0.0, 12, 0.158, near=e)
        a, b = SITE.frame((36.9, 86.35), (25.05, 86.35)), SITE.frame((25.05, 89.95), (36.9, 89.95))
        posts = [0.31, 4.05, 7.8, 11.54]
        pergola(o, None, a, 0, 11.85, 0.0, 3.55, 0.31, 3.60, posts, pitch=0.30)
        pergola(o, None, b, 0, 11.85, 0.0, 3.55, 0.31, 3.60, posts, slats=False)

    def arbour(self, o):
        """The pergola in the garden's far corner: square cream posts, two beams, slats."""
        c, w = np.array([8.6, 95.4]), np.radians(156)
        d, m = np.array([np.cos(w), np.sin(w)]), np.array([-np.sin(w), np.cos(w)])
        g = float(H([c])[0])
        for sg in (-1, 1):
            p, q = c - d * 4.0 + m * sg * 2.3, c + d * 4.0 + m * sg * 2.3
            fr = SITE.frame(p, q)
            for s in (0.25, 4.0, 7.75):
                slab(o, fr, 'Trim', s - 0.19, s + 0.19, g - 0.5, g + 2.45, -0.19, 0.19, (*CREAM, 0.9), leave='bt', solid=True)
            slab(o, fr, 'Trim', -0.35, 8.35, g + 2.45, g + 2.72, -0.13, 0.13, (*CREAM, 0.9))
        fr = SITE.frame(c - d * 4.0, c + d * 4.0)
        for s in np.linspace(-0.2, 8.2, 17):
            slab(o, fr, 'Trim', s - 0.045, s + 0.045, g + 2.72, g + 2.92, -2.95, 2.95, SLAT)

    def plinths(self):
        """Where the hotel's walls begin above the ground outside the terraces, their foot."""
        o = self.land
        near = unary_union([ARCADE, RAMP2, FRONT, FRONT_L, S.APRON]).buffer(0.12)
        P = np.asarray(shapely.geometry.polygon.orient(FOOT_H).exterior.coords)
        for a, b in zip(P[:-1], P[1:]):
            n = np.array([b[1] - a[1], a[0] - b[0]]) / np.linalg.norm(b - a)
            left = LineString([a + n * 0.04, b + n * 0.04]).difference(near)
            for q in (left.geoms if hasattr(left, 'geoms') else [left]):
                if q.length > 0.3:
                    c = np.asarray(q.coords)
                    d = (c[-1] - c[0]) / q.length * 0.04       # the corners closed
                    self.foot(c[0] - d, c[-1] + d, 0.55, cap=0)

    def metal(self, o, fr, a, b, y0, y1, d, col=(0.30, 0.27, 0.23, 0.6)):
        """A plain steel door."""
        quad(o, fr, 'Trim', a, b, y0, y1, d, col, solid=True)
        for x in (a + 0.05, (a + b) / 2, b - 0.05):
            slab(o, fr, 'Trim', x - 0.03, x + 0.03, y0, y1, d, d + 0.03, col, leave='wbt')
        for y in (y0 + 0.05, y0 + (y1 - y0) * 0.45, y1 - 0.05):
            slab(o, fr, 'Trim', a, b, y - 0.03, y + 0.03, d, d + 0.03, col, leave='wlr')

    # -- the pool -----------------------------------------------------------------------------------------
    def bed(self, P):
        """How deep the pool is."""
        P = np.asarray(P, float).reshape(-1, 2)
        t = soft(P[:, 1], 66.6, 82.0)
        y = -2.95 - 0.88 * t
        r = np.hypot(P[:, 0] - S.ROUND[0][0], P[:, 1] - S.ROUND[0][1])
        return np.where(r < S.ROUND[1] + 0.05, -2.85, y)

    def pool(self):
        o = self.land
        c, R = S.ROUND
        ringed = Point(c).buffer(R + 0.35, 20).intersection(S.POOL)
        basin = Point(c).buffer(R, 20).intersection(S.POOL)
        deep = S.POOL.difference(ringed)
        tan = SITE.way((1, 0))

        def wall(P, closed, y0, y1, n=1.0, sand=0.35, top=None):
            """Upright mosaic along points, seen from their left (n = 1)."""
            P = np.asarray(P, float)
            Q = np.vstack([P, P[:1]]) if closed else P
            run = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(Q, axis=0), axis=1))])
            d = np.gradient(Q, axis=0)
            if closed:
                d[0] = d[-1] = Q[1] - Q[-2]
            m = np.stack([-d[:, 1], d[:, 0]], 1) * n
            m /= np.linalg.norm(m, axis=1, keepdims=True)
            N = np.stack([SITE.way(q) for q in m])
            W = np.stack([SITE.way(q) for q in Q]) + SITE.o
            lo, hi = (np.resize(np.broadcast_to(y, len(P)), len(Q)) for y in (y0, y1))
            rows = [lo, lo + (hi - lo) * 0.72, hi]
            k, i = len(Q), np.arange(len(Q) - 1)
            X = np.vstack([W + np.outer(y, UP) for y in rows])
            T = np.concatenate([np.concatenate([np.stack([i + j * k, i + 1 + j * k, i + 1 + (j + 1) * k], 1), np.stack([i + j * k, i + 1 + (j + 1) * k, i + (j + 1) * k], 1)]) for j in (0, 1)])
            U = np.vstack([np.stack([run, y], 1) for y in rows])
            C = np.vstack([np.tile((*TINT[MOSAIC], a), (k, 1)) for a in (0.20, 0.42, 0.95)])
            o.add('Grounds', X, np.tile(N, (3, 1)), T, U, C, (MOSAIC * 20, 0, 0, 0), np.tile(np.cross(UP, N), (3, 1)), None, True)

        rim_ = ring(S.POOL, 1.0)
        wall(rim_, True, self.bed(rim_ + (np.array(c) - rim_) * 0.02) - 0.02, H(rim_))
        # the floor
        for p, sand in ((deep, 0.62), (basin, 0.80)):
            grid = [(box(*p.bounds), 1.9)]
            self.lay([(p, MOSAIC, sand, dict(high=self.bed))], p, grid)
        # the low wall round the small basin
        for r, n in ((R, 1.0), (R + 0.35, -1.0)):
            a = np.linspace(0, 2 * np.pi, 65)
            P = np.array(c) + r * np.stack([np.cos(a), np.sin(a)], 1)
            m = shapely.contains_xy(S.POOL.buffer(0.02), P[:, 0], P[:, 1])
            i0 = int(np.nonzero(m & ~np.roll(m, 1))[0][0]) if not m.all() else 0
            idx = [(i0 + j) % 64 for j in range(65)]
            run = []
            for j in idx:
                if not m[j]:
                    break
                run.append(P[j])
            wall(np.array(run), False, self.bed(np.array(run)) - 0.4, -1.98, n=n)
        self.lay([(ringed.difference(basin), PALE, 0.35, dict(tint=(0.72, 0.72, 0.68), high=lambda q: np.full(len(q), -1.98)))], ringed.difference(basin), [])
        # a green rest of the water
        y = -3.22
        p = deep.intersection(box(-60, 71.0, 0, 100))
        cells = [q for a in np.arange(-44, -24, 2.0) for b in np.arange(71, 93, 2.0) for q in polys(p.intersection(box(a, b, a + 2, b + 2)))]
        for q in cells:
            v, t = triangles(q)
            W = np.stack([SITE.way(k) for k in v]) + SITE.o + UP * y
            dp = np.clip((y - self.bed(v + 0.0)) / 0.5, 0, 1)
            o.add('Basin', W, UP, t, v, np.stack([dp * 0 + 1, dp * 0 + 1, dp * 0 + 1, dp], 1), (0, 0, 0, 0), tan)
        # ladders and handrails
        e = self.near['e']
        pale = (0.62, 0.61, 0.58, 0.35)
        for at, way in (((-42.55, 84.95), (1, 0.05)), ((-30.4, 92.0), (0.15, -1)), ((-28.4, 67.15), (-0.3, 1)), ((-29.6, 66.75), (0.1, 1))):
            w = _unit3(SITE.way(way))
            sd = np.cross(UP, w)
            b = SITE.at(at, float(H([at])[0]))
            for sg in (-0.26, 0.26):
                f = b + sd * sg
                pts = [f - w * 0.35, f - w * 0.33 + UP * 0.72, f + w * 0.12 + UP * 0.78, f + w * 0.24 + UP * 0.40, f + w * 0.24 - UP * 0.95]
                for p, q in zip(pts[:-1], pts[1:]):
                    bar(e, p, q, 0.021, pale, 'Trim', sides=5)

    # -- walls and gates ------------------------------------------------------------------------------------
    def barrier(self, a, b, top, cuts=(), thick=0.30, cap=0.30, low=0.45, band=True, posts=None, broken=()):
        """A free wall from a to b (its front on the right hand going there): both faces, a white cap, openings cut through."""
        o = self.land
        a, b = np.asarray(a, float), np.asarray(b, float)
        L = float(np.linalg.norm(b - a))
        fr = SITE.frame(a, b)
        s = np.linspace(0, L, max(int(L / 4), 1) + 1)
        g = H(a + (b - a) * (s / L)[:, None])
        p = Polygon(np.vstack([np.stack([s, g - low], 1), [(L, top), (0, top)]])).buffer(0)
        for q in list(cuts) + list(broken):
            p = p.difference(q)
        col, mk = (*OCHRE, 0.15), (OUTER, 0.31 * 255, 0, 0)
        uv = (0, -float(g.mean()))
        face(o, p, fr, 0, 1, 'Wall', col, mk, uv, None, True)
        face(o, p, fr, -thick, -1, 'Wall', col, mk, uv, None, True)
        rim(o, p, fr, -thick, 0, 'Wall', lambda m, n: (col, mk), True, lambda m, n: (n[1] < -0.8 and m[1] < np.interp(m[0], s, g) - low + 0.35) or (n[1] > 0.9 and m[1] > top - 0.01 and not broken))
        whole = rect(-0.02, L + 0.02, top, top + cap)
        for q in broken:
            x0, y0, x1, y1 = q.bounds
            if y1 > top - 0.05:
                whole = whole.difference(rect(x0, x1, top - 1, top + 3))
        plate(o, whole, Frame(fr.o, fr.s, fr.t, fr.n), -thick - 0.05, 0.05, 'Trim', WHITE, back=True)
        if band:
            for q in polys(rect(0, L, float(g.max()) + 0.05, float(g.max()) + 0.95).intersection(p)):
                face(o, q, fr, 0.03, 1, 'Trim', WHITE, (0, 0, 0, 0))
        for x in posts or ():
            i = float(np.interp(x, s, g))
            slab(o, fr, 'Trim', x - 0.27, x + 0.27, i - 0.3, top + cap + 0.35, -thick - 0.14, 0.14, (0.80, 0.75, 0.65, 0.9), leave='b', solid=True)
            self.ball(o, fr, x, top + cap + 0.35, -thick / 2, 0.24)
        return fr

    def ball(self, o, fr, s, y, d, r, n=8, m=3, col=WHITE):
        """A round white cap."""
        c = fr.o + fr.s * s + UP * y + fr.n * d
        a, t = np.linspace(0, 2 * np.pi, n + 1), np.linspace(0, np.pi / 2, m + 1)
        N = np.array([[np.cos(k) * np.cos(j), np.sin(j), np.sin(k) * np.cos(j)] for j in t for k in a])
        i, j = np.meshgrid(np.arange(m), np.arange(n), indexing='ij')
        q = (i * (n + 1) + j).ravel()
        o.add('Trim', c + N * [r, r * 0.95, r], N, np.concatenate([np.stack([q, q + n + 1, q + 1], 1), np.stack([q + 1, q + n + 1, q + n + 2], 1)]), np.zeros((len(N), 2)), col, (0, 0, 0, 0), (1.0, 0, 0))

    def gate(self, fr, s, w, spring, top, y0, open_=(0.0, 0.0), border=0.40, thick=0.30, arch_=0.34):
        """An arched opening with a white border and two lattice leaves with brass studs; returns what to cut out of the wall."""
        o = self.land
        inn = arch(s, w, y0 - 0.5, spring, top, n=12)
        out_ = arch(s, w + 2 * border, y0 - 0.5, spring + 0.05, top + border * 0.95, n=12)
        for d, sg in ((0.0, 1), (-thick, -1)):
            f2 = Frame(fr.o + fr.n * d, fr.s, fr.t, fr.n * sg)
            plate(o, out_.difference(inn), f2, 0, 0.05, 'Trim', WHITE)
        for sg, turn in zip((-1, 1), open_):
            x = s + sg * (w / 2 - 0.04)
            c, q = np.cos(turn), np.sin(turn)
            ax = -sg * fr.s * c - fr.n * q
            f2 = Frame(fr.o + fr.s * x - fr.n * (thick / 2), ax, UP, _unit3(np.cross(ax, UP)))
            W = w / 2 - 0.05
            half = affinity.translate(affinity.scale(inn, sg * -1.0, 1.0, origin=(s, 0)), w / 2 - 0.04 - s, 0).intersection(rect(0, W, y0 + 0.04, 9)) if sg < 0 else affinity.translate(affinity.scale(inn, -1.0, 1.0, origin=(s, 0)), w / 2 - 0.04 - s, 0).intersection(rect(0, W, y0 + 0.04, 9))
            frame = half.difference(half.buffer(-0.11, join_style='mitre'))
            for q2 in polys(half.buffer(-0.10, join_style='mitre')):
                for e in (1, -1):
                    face(o, q2, f2, 0.0 + e * 0.006, e, 'Trim', DARKLATT, (0, 0, 0, 0), solid=e > 0)
            plate(o, frame.union(rect(0.05, W - 0.05, spring - 0.10, spring).intersection(half)), f2, -0.045, 0.045, 'Trim', (0.20, 0.155, 0.115, 0.55), back=True)
            for i in range(1, 4):
                for j in range(1, 8):
                    y = y0 + 0.14 + j * (spring - y0 - 0.3) / 8
                    slab(o, f2, 'Trim', i * W / 4 - 0.028, i * W / 4 + 0.028, y - 0.028, y + 0.028, 0.0, 0.03, (0.52, 0.40, 0.20, 0.35), leave='wlrbt')
        return inn

    def walls(self):
        o = self.land
        # west of the hotel, a gate in it, a stepped piece where it meets the house
        a, b = (-70.0, -1.30), (-14.29, -1.30)
        fr = SITE.frame(a, b)
        g = 70.0 - 28.35
        hole = self.gate(fr, g, 3.53, 1.35, 2.34, -1.95, open_=(0.0, 1.15), border=0.47)
        x = lambda u: u + 70.0
        self.barrier(a, b, 4.40, [hole], cap=0.32, posts=None)
        f2 = SITE.frame((-15.35, -1.30), (-14.29, -1.30))
        plate(o, Polygon([(0, 4.40), (1.06, 4.40), (1.06, 5.55), (0.78, 5.55), (0.78, 5.30), (0.50, 5.30), (0.50, 5.02), (0, 5.02)]), f2, -0.34, 0.06, 'Trim', WHITE, back=True)
        plate(o, affinity.translate(dome(0, 0.72, 0.62), g, 4.72), fr, -0.34, 0.06, 'Trim', WHITE, back=True)
        # east of the conference centre
        a, b = (130.35, 0.0), (165.0, 0.0)
        fr = SITE.frame(a, b)
        g = 136.25 - 130.35
        hole = self.gate(fr, g, 3.6, 1.75, 2.62, -1.25, open_=(0.55, 1.35), border=0.41)
        self.barrier(a, b, 4.20, [hole], cap=0.30, band=False)
        quad(o, fr, 'Trim', 0, 34.6, 3.62, 3.86, 0.02, WHITE)
        plate(o, Polygon([(0, 4.2), (0.92, 4.2), (0.92, 4.75), (0.62, 4.75), (0.62, 5.0), (0.32, 5.0), (0.32, 5.32), (0, 5.32)]), fr, -0.34, 0.06, 'Trim', WHITE, back=True)
        # round the rest of the plot: lower, white posts with round caps, broken in places
        r = self.r
        for a, b, holes in (((-70, 104), (-70, -1.3), (31.0, 78.0)), ((165, 104), (-70, 104), (58.0, 149.0)), ((165, 0), (165, 104), (42.0,))):
            a, b = np.asarray(a, float), np.asarray(b, float)
            L = float(np.linalg.norm(b - a))
            way = (b - a) / L
            n = int(round(L / 8.2))
            for i in range(n):
                s0, s1 = L * i / n, L * (i + 1) / n
                p, q = a + way * s0, a + way * s1
                top = float(H(np.array([p, q])).max()) + 2.55
                gone = []
                for h in holes:
                    if s0 - 3 < h < s1 + 3:
                        c, w = h - s0, r.uniform(2.6, 3.8)
                        k = np.linspace(-1, 1, 11)
                        rough = r.uniform(-0.28, 0.28, 11)
                        y = top - 2.7 + 2.9 * np.abs(k) ** 1.6 + rough * (np.abs(k) < 0.95)
                        gone.append(Polygon(np.vstack([np.stack([c + k * w, y], 1), [(c + w, top + 2), (c - w, top + 2)]])).buffer(0))
                        for j in range(3):
                            self.put('heap_%d' % (1 + j), p + way * (c + r.uniform(-1.6, 1.6)) + np.array([-way[1], way[0]]) * r.uniform(-1.6, 1.6), size=[r.uniform(1.0, 1.7), r.uniform(0.35, 0.6), r.uniform(1.0, 1.7)], yaw=r.uniform(0, 6))
                self.barrier(p, q, top, cap=0.12, band=False, broken=gone, posts=[0.0] if not any(abs(s0 - h) < 3.5 for h in holes) else None, low=0.35)

    # -- sand ---------------------------------------------------------------------------------------------
    def drift(self, at, way, long, wide, high, seed, n=(9, 7), free=False):
        """A tongue of sand: from `at` along `way`, highest near its foot, which stands against a wall;
        `free`: it lies in the open, and rises from the ground to its crest."""
        o = self.land
        d = np.asarray(way, float) / np.linalg.norm(way)
        m = np.array([-d[1], d[0]])
        s, t = np.linspace(0, 1, n[0]), np.linspace(-1, 1, n[1])
        X, Y = np.meshgrid(t, s)
        P = np.asarray(at, float) + X.reshape(-1, 1) * wide / 2 * m + Y.reshape(-1, 1) * long * d
        k = noise2(P[:, 0] * 0.55, P[:, 1] * 0.55, seed)
        rise = soft(Y, 0.0, 0.36) * 1.5 if free else 0.4 + 0.6 * np.minimum(Y / 0.12, 1.0) ** 0.7
        shape = (1 - Y) ** 1.35 * rise * np.clip(1 - np.abs(X) ** 2.2, 0, 1) ** 0.8
        y = high * shape.reshape(-1) * (0.60 + 0.80 * k) - 0.05
        W = np.stack([SITE.way(p) for p in P]) + SITE.o + np.outer(H(P) + y, UP)
        Q = W.reshape(n[0], n[1], 3)
        N = np.cross(np.gradient(Q, axis=0), np.gradient(Q, axis=1))
        N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        N[N[..., 1] < 0] *= -1
        i, j = np.meshgrid(np.arange(n[0] - 1), np.arange(n[1] - 1), indexing='ij')
        c = (i * n[1] + j).ravel()
        T = np.concatenate([np.stack([c, c + 1, c + n[1] + 1], 1), np.stack([c, c + n[1] + 1, c + n[1]], 1)])
        T = T[(y[T] > -0.04).any(1)]
        o.add('Grounds', W, N.reshape(-1, 3), T, P, (*TINT[SAND], 1.0), (SAND * 20, 0, 0, 0), SITE.way((1, 0)))
        o.sand.append(W[T].reshape(-1, 3))

    def blown_in(self):
        """Where the sand lies: against the walls, on the side the wind comes to (it blows towards +U and -V), behind them, in tongues over the squares and the roads."""
        r = self.r
        out = [(at, way, long, wide, high, (9, 7)) for at, way, long, wide, high in (
            ((-69.7, 88), (1, -0.1), 7, 16, 1.1), ((-69.7, 55), (1, -0.1), 6, 20, 0.9), ((-69.7, 18), (1, 0.1), 7, 15, 1.2), ((-50, 103.7), (0.1, -1), 6, 22, 1.0), ((-8, 103.7), (0.1, -1), 5, 18, 0.8), ((60, 103.7), (0, -1), 6, 24, 1.0), ((120, 103.7), (0, -1), 6, 20, 0.9),
            ((-60, -1.4), (0.1, -1), 5.5, 15, 1.1), ((-41, -1.4), (0.2, -1), 4.0, 11, 0.7), ((-20.5, -1.4), (0.3, -1), 2.6, 6, 0.45), ((150, -0.1), (0.1, -1), 5, 17, 0.9), ((164.7, 30), (-1, 0.1), 6, 18, 0.9), ((164.7, 70), (-1, 0.1), 5, 18, 0.8),
            ((-20.15, 21), (-1, 0.1), 4.2, 12, 0.75), ((-21.8, 0.5), (-1, 0.2), 3.0, 5, 0.6), ((12, 29.25), (0, 1), 3.2, 9, 0.6), ((25.3, 44), (-1, 0.1), 3.4, 10, 0.65), ((25.3, 65.5), (-1, 0.1), 3.4, 9, 0.6), ((24.4, 90.0), (-0.2, 1), 3.2, 6, 0.6), ((14.4, 58.6), (-0.2, 1), 2.6, 5, 0.5),
            ((58.0, -2.95), (0.1, -1), 1.8, 7, 0.35), ((90, -2.95), (0, -1), 1.6, 9, 0.35), ((20.7, -9.0), (-0.3, -1), 3.2, 4.5, 0.32), ((36.5, -10.5), (0.4, -1), 3.4, 4.0, 0.30), ((105.3, -14.8), (-0.4, -1), 3.0, 4.0, 0.30), ((121.6, -10), (0.7, -1), 3.0, 4.4, 0.32),
            ((131.0, 40), (1, 0), 4.5, 15, 0.8), ((131.0, 15), (1, 0), 4.0, 11, 0.8), ((69.0, 45), (-1, 0), 3.8, 13, 0.6), ((69.0, 20), (-1, 0), 3.6, 11, 0.6), ((56.5, 65), (1, 0), 3.4, 10, 0.5), ((100, 56.7), (0, 1), 5, 22, 0.9), ((80, 56.7), (0, 1), 4, 14, 0.7))]
        for i in range(15):
            u, v = r.uniform(-50, 150), r.uniform(-122, -44)
            if S.ENTRY.buffer(3).contains(Point(u, v)) and r.random() < 0.6:
                continue
            out.append(((u, v), (1, -0.62), r.uniform(6, 13), r.uniform(4, 8), r.uniform(0.18, 0.42), (7, 6)))
        out += [(at, (1, -0.62), long, wide, high, (7, 6)) for at, long, wide, high in (((-33, -31), 9, 5, 0.32), ((-26, -18.5), 6, 4, 0.22), ((8, -36.5), 8, 5, 0.26), ((62, -29.5), 6, 4, 0.22), ((86, -20), 7, 4, 0.25), ((128, -33), 9, 5, 0.3), ((-40, 98), 8, 6, 0.35), ((-52, 72), 9, 6, 0.40), ((-14, 62), 6, 4, 0.28), ((-44, 50), 9, 6, 0.36), ((4, 49.5), 7, 4, 0.30))]
        self.where = []
        for at, way, long, wide, _, _ in out:
            d = np.asarray(way, float) / np.linalg.norm(way)
            self.where.append((np.asarray(at, float), d, np.array([-d[1], d[0]]), long, wide))
        return out

    def dunes(self):
        for i, (at, way, long, wide, high, n) in enumerate(self.heaps):
            self.drift(at, way, long, wide, high, 700 + i, n=n, free=n == (7, 6))
        # into the pool, over its edge: here one climbs out
        c = np.array([-40.9, 81.0])
        d = np.array([0.78, 0.62])
        m = np.array([-d[1], d[0]])
        s, t = np.linspace(-0.7, 5.6, 11), np.linspace(-1, 1, 9)
        X, Y = np.meshgrid(t, s)
        P = c + X.reshape(-1, 1) * 3.6 * m + Y.reshape(-1, 1) * d
        fl = self.bed(P)
        rim_ = float(H([c])[0])
        bell = np.clip(1 - np.abs(X.reshape(-1)) ** 2.4, 0, 1)
        y = fl + (rim_ - 0.04 - 0.31 * np.maximum(Y.reshape(-1), 0) + 0.10 * noise2(P[:, 0], P[:, 1], 9) - fl) * bell - 0.05
        y = np.maximum(y, fl - 0.06)
        W = np.stack([SITE.way(p) for p in P]) + SITE.o + np.outer(y, UP)
        Q = W.reshape(11, 9, 3)
        N = np.cross(np.gradient(Q, axis=0), np.gradient(Q, axis=1))
        N /= np.maximum(np.linalg.norm(N, axis=-1, keepdims=True), 1e-9)
        N[N[..., 1] < 0] *= -1
        i, j = np.meshgrid(np.arange(10), np.arange(8), indexing='ij')
        q = (i * 9 + j).ravel()
        T = np.concatenate([np.stack([q, q + 1, q + 10], 1), np.stack([q, q + 10, q + 9], 1)])
        self.land.add('Grounds', W, N.reshape(-1, 3), T, P, (*TINT[SAND], 1.0), (SAND * 20, 0, 0, 0), SITE.way((1, 0)))
        self.land.sand.append(W[T].reshape(-1, 3))

    def nets(self):
        """The blue shade over the western row of bays: steel arms on one row of posts, half of the cloth torn."""
        o, r = self.land, self.r
        blue, steel = (0.13, 0.27, 0.46), (0.52, 0.50, 0.46, 0.55)
        vs = np.arange(-112.0, -43.9, 8.5)
        y0 = -2.3
        for v in vs:
            b = SITE.at((-47.0, v), y0)
            bar(o, b, b + UP * 2.75, 0.075, steel, 'Trim', sides=6, solid=True)
            for sg in (-1, 1):
                bar(o, b + UP * 2.45, SITE.at((-47.0 + sg * 5.0, v), y0 + 3.05), 0.045, steel, 'Trim', sides=4)
        for sg in (-1, 1):
            for x, y in ((5.0, 3.05), (0.25, 2.62)):
                bar(o, SITE.at((-47.0 + sg * x, vs[0]), y0 + y), SITE.at((-47.0 + sg * x, vs[-1]), y0 + y), 0.03, steel, 'Trim', sides=3)
            for i in range(len(vs) - 1):
                u = r.random()
                if u < 0.22:
                    continue
                X, Y = np.meshgrid(np.linspace(0, 1, 6), np.linspace(0, 1, 6))
                hang = 0.0 if u < 0.62 else r.uniform(0.9, 2.1)               # it has come off at one corner
                side = r.random() < 0.5
                sag = 0.34 * np.sin(np.pi * X) * np.sin(np.pi * Y) + hang * (X * (Y if side else 1 - Y)) ** 1.6 + 0.10 * noise2(X * 3 + i, Y * 3, 5)
                P = np.stack([SITE.at((-47.0 + sg * (0.25 + 4.75 * a), vs[i] + (vs[i + 1] - vs[i]) * b), y0 + 2.62 + 0.43 * a - c) for a, b, c in zip(X.ravel(), Y.ravel(), sag.ravel())])
                Q = P.reshape(6, 6, 3)
                N = np.cross(np.gradient(Q, axis=0), np.gradient(Q, axis=1)).reshape(-1, 3)
                N /= np.linalg.norm(N, axis=1, keepdims=True)
                N[N[:, 1] < 0] *= -1
                a, b = np.meshgrid(np.arange(5), np.arange(5), indexing='ij')
                c = (a * 6 + b).ravel()
                T = np.concatenate([np.stack([c, c + 1, c + 7], 1), np.stack([c, c + 7, c + 6], 1)])
                gone = r.random(25) < (0.05 if hang == 0 else 0.16)            # holes
                T = T[~np.concatenate([gone, gone])]
                k = r.uniform(0.85, 1.12)
                for e in (1, -1):
                    o.add('Trim', P + N * 0.004 * e, N * e, T, np.stack([X.ravel(), Y.ravel()], 1) * 4, (*[q * k for q in blue], 1.0), (0, 0, 0, 0), SITE.way((1, 0)))

    def street(self):
        """The wall towards the street in the west, as on the owner's own photograph from there: white posts under wide flat caps, cream
        panels in broad flutes between them, green posts with wires on top; before it a red and white kerb and the street's black lamps."""
        o, r = self.land, np.random.default_rng(83)            # (dice of its own: the garden stays as it was)
        a, b = np.array([-54.45, -44.3]), np.array([-54.45, -123.85])
        L, n, g, top = float(b[1] - a[1]) * -1, 13, -2.3, 0.30
        fr = SITE.frame(a, b)                                  # it looks west
        xs = np.linspace(0.25, L - 0.25, n + 1)
        paint, mk, white = (0.80, 0.765, 0.655, 0.15), (OUTER, 0.62 * 255, 0, 0), (0.80, 0.775, 0.70, 0.9)
        gone = 10                                              # one panel has come down
        for i in range(n):
            s0, s1 = xs[i] + 0.23, xs[i + 1] - 0.23
            if i == gone:
                for j in range(3):
                    self.put('heap_%d' % (1 + j), a + (b - a) / L * (s0 + 1.0 + 1.7 * j) + np.array([r.uniform(-0.9, 0.9), 0]), size=[r.uniform(0.9, 1.4), r.uniform(0.28, 0.45), r.uniform(0.9, 1.4)], yaw=r.uniform(0, 6))
                continue
            p = (s1 - s0) / 8
            at = np.array([(k + q, d) for k in range(8) for q, d in ((0, 0), (0.42, 0), (0.50, 0.09), (0.92, 0.09))] + [(8, 0)]) * [p, 1] + [s0, 0]
            for (x0, d0), (x1, d1) in zip(at[:-1], at[1:]):
                k = np.hypot(x1 - x0, d1 - d0)
                m = fr.n * ((x1 - x0) / k) - fr.s * ((d1 - d0) / k)
                for e, t in ((1, 0.0), (-1, -0.09)):
                    P = np.stack([fr.at([[x, y]], d + t)[0] for x, d, y in ((x0, d0, g - 0.4), (x1, d1, g - 0.4), (x1, d1, top), (x0, d0, top))])
                    o.add('Wall', P, m * e, [[0, 1, 2], [0, 2, 3]], np.array([[x0, -0.4], [x1, -0.4], [x1, top - g], [x0, top - g]]), paint, mk, fr.s)
            slab(o, fr, 'Trim', s0, s1, top, top + 0.07, -0.13, 0.13, white, leave='lr')
            slab(o, fr, None, s0, s1, g - 0.4, top + 0.07, -0.09, 0.09, white, leave='b', solid=True)
        for x in xs:
            slab(o, fr, 'Trim', x - 0.23, x + 0.23, g - 0.4, top + 0.14, -0.23, 0.23, white, leave='bt', solid=True)
            for w, y0, y1 in ((0.29, 0.14, 0.21), (0.38, 0.21, 0.32), (0.27, 0.32, 0.38)):
                slab(o, fr, 'Trim', x - w, x + w, top + y0, top + y1, -w, w, white, leave='b')
        # wires over it, half of them down
        green, wire = (0.11, 0.23, 0.13, 0.5), (0.30, 0.29, 0.27, 0.5)
        stands = []
        for i in range(2 * n):
            x = xs[i // 2] + 0.36 if i % 2 == 0 else (xs[i // 2] + xs[i // 2 + 1]) / 2
            if i // 2 == gone or r.random() < 0.10:
                stands.append(None)
                continue
            lean = r.normal(0, 0.03) if r.random() < 0.85 else r.uniform(-0.35, 0.35)
            foot, head = fr.at([[x, top + 0.05]], -0.03)[0], fr.at([[x + lean * 0.8, top + 0.86]], -0.03 + r.normal(0, 0.03))[0]
            bar(o, foot, head, 0.022, green, 'Trim', sides=4)
            stands.append((foot, head))
        for p, q in zip(stands[:-1], stands[1:]):
            if p is None or q is None or np.linalg.norm(p[0] - q[0]) > 4 or r.random() < 0.25:
                continue
            for k in (0.25, 0.45, 0.65, 0.85, 0.98):
                if r.random() < 0.85:
                    bar(o, p[0] + (p[1] - p[0]) * k, q[0] + (q[1] - q[0]) * k, 0.005, wire, 'Trim', sides=3)
        # the kerb, a stone red, a stone white
        m = int(L / 0.66)
        for i in range(m):
            f = 1.0 if r.random() < 0.55 else 0.88
            slab(o, fr, 'Trim', i * L / m, (i + 1) * L / m, g - 0.3, g + 0.13, 0.37, 0.55, (*[c * f for c in ((0.52, 0.14, 0.10) if i % 2 else (0.76, 0.73, 0.67))], 0.8), leave='blr')
        # the street's lamps, two arms each; not every one still burns
        black = (0.045, 0.045, 0.045, 0.45)
        for x, burns in ((9.4, (1, 0)), (30.8, (1, 1)), (52.2, (0, 1)), (73.4, (1, 1))):
            c = fr.at([[x, 0.0]], 2.85)[0]
            up = lambda y: c + UP * y
            bar(o, up(g - 0.7), up(2.1), 0.095, black, 'Trim', sides=8, solid=True)
            bar(o, up(2.1), up(4.45), 0.060, black, 'Trim', sides=6)
            slab(o, Frame(up(0.0), fr.s, UP, fr.n), 'Trim', -0.12, 0.12, 2.02, 2.14, -0.12, 0.12, black)
            for sg, on in zip((1, -1), burns):
                tip_ = up(5.10) + fr.n * sg * 1.15
                bar(o, up(4.40), tip_, 0.032, black, 'Trim', sides=5)
                w = _unit3(fr.n * sg + UP * 0.20)
                f2 = Frame(tip_, w, _unit3(UP - fr.n * sg * 0.20), _unit3(np.cross(w, _unit3(UP - fr.n * sg * 0.20))))
                slab(o, f2, 'Trim', -0.08, 0.52, -0.02, 0.06, -0.12, 0.12, black)
                if on:
                    lamp(o, 'street', f2.at([[0.24, -0.07]], 0.0)[0], -UP - fr.n * sg * 0.12)

    # -- what grows and stands there ------------------------------------------------------------------------
    def put(self, name, at, y=None, way=None, yaw=0.0, size=1.0, col=(1, 1, 1, 1), pitch=0.0, roll=0.0):
        at = np.asarray(at, float)
        y = float(H([at])[0]) if y is None else y
        w = SITE.at(at, y)
        t = SITE.yaw(way) if way is not None else yaw
        s = [round(float(v), 3) for v in size] if isinstance(size, (list, tuple)) else round(float(size), 3)
        self.props.append([name, [round(float(v), 3) for v in w], round(float(t), 3), s, [round(float(c), 3) for c in col], round(float(pitch), 3), round(float(roll), 3)])

    def spots(self, p, gap, margin=0.35, tries=26):
        """Places in an outline, none nearer to another than about `gap`."""
        p = p.buffer(-margin)
        if p.is_empty:
            return []
        u0, v0, u1, v1 = p.bounds
        n = int((u1 - u0) * (v1 - v0) / gap ** 2 * tries) + 30
        Q = np.stack([self.r.uniform(u0, u1, n), self.r.uniform(v0, v1, n)], 1)
        Q = Q[shapely.contains_xy(p, Q[:, 0], Q[:, 1])]
        out = []
        cell = {}
        for q in Q:
            c = (int(q[0] // gap), int(q[1] // gap))
            if any(np.hypot(*(q - k)) < gap for i in (-1, 0, 1) for j in (-1, 0, 1) for k in cell.get((c[0] + i, c[1] + j), ())):
                continue
            cell.setdefault(c, []).append(q)
            out.append(q)
        return out

    def mix(self, p, gap, kinds, margin=0.35, size=(0.85, 1.25), lift=0.06):
        """Plants in a bed; kinds: (name, how often, tint)."""
        r = self.r
        w = np.array([k[1] for k in kinds], float)
        # what stands together is of one kind: the number comes from a slow noise
        for q in self.spots(p, gap, margin):
            u = float(np.clip((noise2(q[0] * 0.22, q[1] * 0.22, 31) - 0.5) * 1.7 + 0.5 + r.normal(0, 0.13), 0, 0.999))
            k = kinds[int(np.searchsorted(np.cumsum(w / w.sum()), u))]
            c = np.array(k[2]) * r.uniform(0.82, 1.12)
            self.put(k[0], q, y=float(H([q])[0]) + lift, yaw=r.uniform(0, 6.28), size=r.uniform(*size), col=(*np.clip(c, 0, 1), 1))

    def palm(self, at, k=None, size=None, **q):
        r = self.r
        self.put('fanpalm_%s_near' % (k or 'abc'[int(r.integers(3))]), at, yaw=r.uniform(0, 6.28), size=size or r.uniform(0.86, 1.10), **q)

    def plants(self):
        r = self.r
        one = (1, 1, 1)
        bloom = [('bougain_a', 5, one), ('bougain_dry', 2.4, one), ('bougain_b', 4, one), ('bougain_c', 3, one), ('shrubcard_c', 1.2, one), ('bougain_d', 2.6, one), ('bougain_dry', 1.6, one)]
        for p in (S.BED_L, S.BED_A, S.BED_B, S.BED_C):
            self.mix(p, 1.22, bloom, margin=0.62)
        red = [('shrubcard_a', 5, one), ('bougain_dry', 1.4, one), ('shrubcard_a', 3, one), ('shrubcard_c', 0.7, one)]
        sage = [('shrubcard_b', 6, one), ('bougain_dry', 0.8, one), ('shrubcard_b', 3, one)]
        green = [('shrubcard_c', 3, one), ('tuftgrass_a', 1.6, one), ('agave_a', 0.9, one), ('shrubcard_b', 1.2, one), ('bougain_dry', 0.9, one), ('agave_b', 0.8, one), ('tuftgrass_dry', 0.8, one), ('shrubcard_a', 1.0, one)]
        lavender = unary_union(S.LAVENDER)
        self.mix(lavender.intersection(S.GBEDS['island'].union(S.GBEDS['front'])), 1.12, sage, margin=0.45, size=(1.0, 1.45))
        for n, gap, kinds in (('red', 1.30, red), ('front', 1.32, red), ('island', 1.70, red + green), ('near', 1.75, green), ('wing', 1.7, green + red[:1]), ('corner', 1.5, green), ('strip', 1.35, green[1:3] + green[:1]), ('side', 1.6, green), ('far', 1.65, green), ('west', 2.15, green)):
            self.mix(S.GBEDS[n].difference(lavender.buffer(0.3)), gap, kinds, margin=0.50, size=(1.0, 1.55))
        for q in S.GPALMS:
            self.palm(q)
        for q in S.BANANAS:
            self.put('banana_a', q, yaw=r.uniform(0, 6.28), size=r.uniform(1.0, 1.35))
        for q, k in S.SAPLINGS:
            self.put('sapling_b' if k else 'sapling_a', q, yaw=r.uniform(0, 6.28), size=r.uniform(0.9, 1.15), roll=r.normal(0, 0.05))
        self.mix(S.WBEDS[0], 0.95, [('shrubcard_c', 3, (0.75, 0.75, 0.75)), ('shrubcard_a', 1, one)], margin=0.3)
        for p in S.WBEDS[1:] + [S.GRASSBED, S.MEDIAN] + S.SLAWNS:
            self.mix(p, 1.15 if p.area < 60 else 1.9, [('tuftgrass_dry', 3, one), ('tuftgrass_a', 2, one), ('tuftgrass_dry', 1, one)], margin=0.3, size=(1.0, 1.7))
        # the lawns: cushions of green and of red leaves, some of it dry, tufts between them
        for lawn, planted in ((S.LAWN, S.PLANTED), (S.OVAL, S.CPLANTED)):
            inner = lawn.buffer(-0.75)
            taken = []
            for c, (a, b), turn, kind in planted:
                p = affinity.translate(affinity.rotate(affinity.scale(Point(0, 0).buffer(1.0), a, b), turn, use_radians=True), *c)
                taken.append(p)
                kinds = {'g': [('shrubcard_c', 3, one), ('bougain_dry', 1, one), ('shrubcard_c', 3, one)], 'r': [('shrubcard_a', 3, one), ('bougain_dry', 1, one), ('shrubcard_a', 3, one)], 't': [('tuftgrass_a', 2, one), ('tuftgrass_dry', 1, one), ('shrubcard_b', 2, one)]}[kind]
                self.mix(p.intersection(inner), 0.92, kinds, margin=0.12, size=(0.78, 1.05), lift=0.07)
            self.mix(inner.difference(unary_union(taken).buffer(0.5)), 2.5, [('tuftgrass_dry', 2, one), ('tuftgrass_a', 1.6, one)], margin=0.2, size=(0.8, 1.5), lift=0.05)
        for q in S.PITS + S.WPITS + [(1.0, -47.4), (90.0, -43.4), (-14.0, -47.0), (-28.0, -47.0), (104.0, -43.4), (124.0, -43.4)]:
            self.palm(q)
        for u in np.arange(48, 142, 13.5):                     # behind the car parks' edge, along the entry
            if abs(u - 114) > 6:
                self.palm((u, -48.4))
        for v in np.arange(-117, -52, 13.0):
            self.palm((28.5, v))
        for q in ((-46, 30), (-54, 44), (-60, 63), (-58, 86), (-52, 97), (12, 97), (22, 92), (-60, 8), (-48, 12), (-33, 18), (-26, 10), (148, -20), (156, -12), (150, -31), (147, 14), (158, 26), (-48, -12), (-58, -22), (-46, -28)):
            self.palm(np.array(q) + r.normal(0, 0.8, 2))

    def things(self):
        r = self.r
        # sunshades and loungers round the pool; each looks at the water
        mid = np.array(S.POOL.centroid.coords[0])
        near = lambda q: np.array(S.POOL.boundary.interpolate(S.POOL.boundary.project(Point(q))).coords[0]) - q
        for i, q in enumerate(S.PARASOLS):
            u = r.random()
            if i in (5, 12, 19):                               # gone
                continue
            down = i == 17                                     # blown over
            self.put('parasol_torn' if u < 0.42 or down else 'parasol', q, yaw=r.uniform(-0.12, 0.12) + SITE.turn, pitch=1.36 if down else r.normal(0, 0.03), roll=r.normal(0, 0.03), y=float(H([q])[0]) + (0.35 if down else 0.0))
        rows = [((-20.3, 89.6), (-19.6, 74.6), 13), ((-29.3, 62.9), (-18.4, 69.4), 8), ((-45.4, 80.4), (-31.4, 61.7), 14), ((-43.3, 90.4), (-36.0, 94.6), 6), ((-31.8, 95.4), (-24.6, 95.6), 6)]
        for a, b, n in rows:
            a, b = np.array(a, float), np.array(b, float)
            for i in range(n):
                q = a + (b - a) * (i + 0.5) / n + r.normal(0, 0.10, 2)
                way = near(q)
                k = np.hypot(*way)
                q = q + way / k * 0.4
                u = r.random()
                if u < 0.10:
                    continue
                turn = r.normal(0, 0.10) if u < 0.8 else r.uniform(-1.4, 1.4)
                way = np.array([way[0] * np.cos(turn) - way[1] * np.sin(turn), way[0] * np.sin(turn) + way[1] * np.cos(turn)])
                over = u > 0.92
                self.put('lounger_bare' if u < 0.42 else 'lounger', q, way=way, roll=1.75 if over else 0.0, y=float(H([q])[0]) + (0.55 if over else 0.0))
                if u > 0.5 and not over and r.random() < 0.5:
                    self.put('towel_roll', q + way / np.hypot(*way) * 0.62, way=(-way[1], way[0]), y=float(H([q])[0]) + 0.42)
                if i % 2 and r.random() < 0.8:
                    s = np.array([-way[1], way[0]]) / np.hypot(*way)
                    self.put('table_teak', q + s * 0.78, way=way)
        for q in S.ROPESETS:
            q = np.array(q, float)
            self.put('table_round', q, yaw=r.uniform(0, 6))
            for k in range(4):
                a = k * 1.571 + r.normal(0, 0.25)
                d = np.array([np.cos(a), np.sin(a)])
                over = r.random() < 0.25
                self.put('rope_chair', q + d * r.uniform(0.75, 1.15), way=-d, roll=1.5 if over else 0.0, y=float(H([q])[0]) + (0.32 if over else 0.0))
        for v in (38.0, 41.5, 45.0, 62.0, 66.5, 71.0, 75.5):     # high tables on the terrace before wing B
            self.put('table_high', (26.05, v), y=0.0)
            for s in (-0.75, 0.75):
                self.put('stool_white', (26.05, v + s + r.normal(0, 0.08)), y=0.0, way=(0, -s))
        for q in S.LAMPS:
            self.put('garden_lamp', q, yaw=r.uniform(0, 6), roll=r.normal(0, 0.02) if r.random() < 0.85 else 0.35)
        for q, w in S.SEATS:
            self.put('bench_dark', q, way=w)
        self.put('totem', (-8.6, 87.9), way=(-0.6, 0.8), size=0.62)
        for q in ((27.2, 88.2), (31.0, 88.0), (34.8, 88.3)):   # the bar under the pergola
            self.put('table_high', q, y=0.0)
            for k in (-0.75, 0.75):
                if r.random() < 0.8:
                    self.put('stool_white', (q[0] + r.normal(0, 0.1), q[1] + k), y=0.0, way=(0, -k))
        for q in ((29.6, 82.6), (33.6, 82.0)):
            self.put('table_round', q, y=0.0, yaw=r.uniform(0, 6))
            for k in range(3):
                a = k * 2.09 + r.normal(0, 0.25)
                d = np.array([np.cos(a), np.sin(a)])
                self.put('rope_chair', np.array(q) + d * r.uniform(0.75, 1.0), way=-d, y=0.0)
        # before the front: lamps, bollards, the two dark signs, benches
        for q in ((23.6, -31.4), (57.0, -33.6), (102.0, -41.0), (-9.0, -43.5), (133.0, -34.0), (12.8, -53.0), (43.0, -57.0), (90.0, -60.0), (90.0, -95.0), (-11.0, -70.0), (-11.0, -100.0), (133.0, -70.0), (133.0, -104.0), (-38.5, -70.0), (-38.5, -100.0), (59.0, -78.0)):
            self.put('mast', q, yaw=r.uniform(0, 6))
        for q in ((37.8, -13.7), (46.9, -21.6), (44.5, -33.9), (34.5, -36.5), (22.5, -36.5), (12.4, -34.2), (9.7, -20.8), (18.9, -13.7), (3.6, -30.5), (2.9, -20), (7.4, -9.8), (54.7, -30.5), (53.6, -20.0), (49.5, -10.0), (93.8, -22), (95.6, -31), (100.4, -13.1), (112.9, -34.5), (130.2, -31), (131.9, -22), (125.4, -13.2), (84.5, -30), (84.7, -18), (88, -7.4), (66, -45.2), (79.3, -45.2), (57.6, -41.4), (-13.0, -37.0), (-7.4, -37.0), (141.2, -22), (140.2, -31)):
            if r.random() < 0.86:
                self.put('bollard', q, roll=r.normal(0, 0.025) if r.random() < 0.93 else r.uniform(0.2, 0.5))
        self.put('totem', (-10.4, -34.0), way=(0, -1))
        self.put('totem', (70.7, -28.7), way=(0.35, -1))
        self.put('totem', (38.9, -53.0), way=(0, -1))
        for q, w in (((-13.0, -32.0), (-1, 0)), ((-15.2, -12.2), (1, 0)), ((72.6, -28.8), (0, 1)), ((-19.0, -12.2), (-1, 0)), ((-15.0, -28.9), (0, 1))):
            self.put('bench_dark', q, way=w)
        for q in ((21.2, -1.0), (35.6, -1.0), (105.6, -2.3), (118.7, -0.9), (-13.2, -2.4)):
            self.put('pot_square', q)
            self.put('shrubcard_c' if r.random() < 0.4 else 'bougain_dry', q, y=float(H([q])[0]) + 0.55, size=0.62, yaw=r.uniform(0, 6))
        for u in np.arange(-3.0, 16, 4.6):
            self.put('spot_low', (u, -3.5), way=(0, 1))
        for u in np.arange(42.0, 66, 4.8):
            self.put('spot_low', (u, -3.5), way=(0, 1))
        for u in np.arange(76.0, 104, 4.8):
            self.put('spot_low', (u, -3.4), way=(0, 1))

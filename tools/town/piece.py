"""One piece of the larger town, 256 m square, from the map: every outline
gets a house of its size at its place and angle, its front to its street.
python3 piece.py <i> <j> [jobs] [rays]     (x from i*256, z from j*256, in the game's metres)
Writes game/shooter/town/pieces/<i>_<j>/: piece.json, ground.bin, ground.png,
near_<a>_<b>.ruin (64 m blocks in full) and far_<a>_<b>.ruin (their shapes).

What the map gives: outline, place, angle, road, name, sometimes the floors.
What is drawn from chance (the same every time): floors where the map has
none, the state (enterable, shut, in ruins), rooms, yard walls, and what it wears
(study.py: as often as the photographs of the quarter show it)."""
import json
import math
import multiprocessing
import os
import sys
import time

import cv2
import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.strtree import STRtree

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '../ruins')]
import blocks                                               # noqa: E402
import light                                                # noqa: E402
import study                                                # noqa: E402
from furnish import Home                                    # noqa: E402
from house import House                                     # noqa: E402
from shape import Out, bar                                  # noqa: E402
from villa import Fitted                                    # noqa: E402

SIZE, BLOCK, EDGE = 256.0, 64.0, 60.0
PAVED = ('trunk', 'primary', 'secondary', 'tertiary')
KSAR = 2100.0                                               # east of it lies Le Ksar, the older quarter: other houses (study.py)
cv2.setNumThreads(1)


class Map:
    def __init__(self, i, j):
        m = json.load(open(os.path.join(here, 'map.json')))
        self.x0, self.z0 = i * SIZE, j * SIZE
        zone = box(self.x0 - EDGE, self.z0 - EDGE, self.x0 + SIZE + EDGE, self.z0 + SIZE + EDGE)
        self.roads = []
        for kind, wide, name, c in m['roads']:
            ln = LineString(np.array(c).reshape(-1, 2) / 10.0).intersection(zone)
            for q in (ln.geoms if hasattr(ln, 'geoms') else [ln]):
                if q.geom_type == 'LineString' and q.length > 1:
                    self.roads.append((kind, wide, name, q))
        self.road_tree = STRtree([r[3] for r in self.roads])
        self.lanes = shapely.union_all([r[3].buffer(r[1] / 2) for r in self.roads])
        shapely.prepare(self.lanes)
        self.homes = []
        for id_, fl, kind, name, c in m['homes']:
            p = Polygon(np.array(c).reshape(-1, 2) / 10.0).buffer(0)
            if p.geom_type == 'Polygon' and zone.contains(p.centroid) and p.area > 8:
                self.homes.append(dict(id=id_, floors=fl, kind=kind, name=name, p=p))
        for name, kind, x, z in m['places']:                      # a business's pin names the building it falls on
            if zone.contains(Point(x, z)):
                near = min(self.homes, key=lambda h: h['p'].distance(Point(x, z)))
                if near['p'].distance(Point(x, z)) < 6 and not near['name']:
                    near['name'], near['kind'] = name, kind
        g = m['ground']
        self.g, self.H = g, np.array(g['cm'], np.float32).reshape(g['nz'], g['nx']) / 100
        self._fit()

    def ground(self, x, z):
        g = self.g
        return cv2.remap(self.H, np.float32(np.atleast_2d((np.asarray(x) - g['x0']) / g['step'])), np.float32(np.atleast_2d((np.asarray(z) - g['z0']) / g['step'])), cv2.INTER_CUBIC, borderMode=cv2.BORDER_REPLICATE)

    def _fit(self):
        """Every outline as a rectangle of its own area, turned to its street."""
        done = []
        for h in sorted(self.homes, key=lambda h: -h['p'].area):
            p, rng = h['p'], np.random.default_rng(h['id'])
            r = shapely.geometry.polygon.orient(p.minimum_rotated_rectangle, 1.0)
            k = min(1.0, math.sqrt(p.area / r.area) * 1.03)
            r = shapely.affinity.scale(r, k, k)
            for q in done:                                         # two outlines of one house, from two sources
                if q['r'].intersection(r).area > 0.45 * r.area:
                    break
            else:
                c = np.array(r.exterior.coords)[:4]
                best = None
                for s in range(4):
                    a, e = c[s], c[(s + 1) % 4]
                    n = np.array([(e - a)[1], -(e - a)[0]]) / max(np.linalg.norm(e - a), 1e-6)      # out of the house
                    mid = (a + e) / 2
                    ray = LineString([mid + n * 0.5, mid + n * 45])
                    hits = [(ray.intersection(self.roads[t][3]).distance(Point(mid)), t) for t in self.road_tree.query(ray) if ray.intersects(self.roads[t][3])]
                    d, t = min(hits) if hits else (60.0 + self.roads[self.road_tree.nearest(Point(mid))][3].distance(Point(mid)) if self.roads else 60.0, None)
                    shut_in = any(q['r'].distance(Point(mid + n * 1.2)) < 0.6 for q in done)
                    d += 40 * shut_in + (6 if np.linalg.norm(e - a) < 5 else 0)
                    if best is None or d < best[0]:
                        best = (d, s, t)
                _, s, t = best
                a, e, f = c[s], c[(s + 1) % 4], c[(s + 2) % 4]
                h.update(r=r, o=a, W=float(np.linalg.norm(e - a)), D=float(np.linalg.norm(f - e)), road=self.roads[t][0] if t is not None else '')
                if min(h['W'], h['D']) < 2.4:
                    continue
                h['U'], h['V'] = (e - a) / h['W'], (f - e) / h['D']
                done.append(h)
        self.homes = done
        big = [h for h in done if h['W'] * h['D'] > 45]
        taken = []
        for h in big:                                              # its yard: as far as the neighbours and the street leave room
            rng = np.random.default_rng(h['id'] + 5)
            others = shapely.union_all([q['r'].buffer(0.12) for q in big if q is not h and q['r'].distance(h['r']) < 16] + [y for y in taken if y.distance(h['r']) < 16] + [self.lanes.intersection(h['r'].buffer(16)).buffer(0.8)])
            most = dict(f=rng.uniform(3.5, 7.0), l=rng.uniform(1.5, 4.0), r=rng.uniform(2.0, 5.0), b=rng.uniform(1.5, 4.0))
            y = dict(f=0.0, l=0.0, r=0.0, b=0.0)
            hit0 = self.yard(h, y).intersection(others).area
            for step in range(24):
                for k in 'flrb':
                    if y[k] + 0.3 <= most[k]:
                        q = dict(y, **{k: y[k] + 0.3})
                        if self.yard(h, q).intersection(others).area < hit0 + 0.05:
                            y = q
            h['shops'] = bool(h['road'] in PAVED and h['W'] > 7 and rng.random() < 0.65)      # on the avenues the front is shops, without a yard
            if y['f'] < 1.6 or h['shops']:
                y = dict(f=0.0, l=0.0, r=0.0, b=0.0)
            for k in 'lrb':
                if y[k] < 0.7:
                    y[k] = 0.0
            h['yard'] = (y['l'], y['f'], y['r'], y['b'])
            taken.append(self.yard(h, y).buffer(0.05))
        for h in done:
            rng = np.random.default_rng(h['id'] + 9)
            h.setdefault('yard', (0, 0, 0, 0))
            a, main = h['W'] * h['D'], h['road'] in PAVED
            if not h['floors']:
                h['floors'] = 1 if a < 70 else int(rng.choice([1, 2, 3, 4], p=[0.10, 0.40, 0.35, 0.15] if main else ([0.42, 0.50, 0.08, 0.0] if a < 420 else [0.15, 0.5, 0.3, 0.05])))
            h['state'] = str(rng.choice(['open', 'shut', 'ruin'], p=[0.62, 0.23, 0.15] if a < 650 else [0.0, 0.8, 0.2]))
            h.setdefault('shops', False)
            h['wear'] = study.wear(h['id'] % 100003, h['floors'], a, main, int(h['o'][0] > KSAR), h['shops'], h['yard'][1])
            yp = self.yard(h, dict(zip('lfrb', h['yard'])))
            c = np.array(yp.exterior.coords)[:4]
            h['y'] = float(np.max(self.ground(c[:, 0], c[:, 1]))) + 0.03
            h['plot'] = yp
        self.tree = STRtree([h['r'] for h in done])

    @staticmethod
    def yard(h, y):
        a = lambda u, v: h['o'] + h['U'] * u + h['V'] * v
        return Polygon([a(-y['l'], -y['f']), a(h['W'] + y['r'], -y['f']), a(h['W'] + y['r'], h['D'] + y['b']), a(-y['l'], h['D'] + y['b'])])

    def draw(self, h, state=None):
        i = self.homes.index(h)
        near = [self.homes[k]['r'] for k in self.tree.query(h['r'].buffer(3)) if k != i]
        clear = lambda x, z: not any(q.distance(Point(x, z)) < 0.25 for q in near)
        return Fitted(h['o'], h['U'], h['V'], h['W'], h['D'], h['floors'], h['id'] % 100003, state or h['state'], h['wear'], h['y'] + 0.2, h['yard'], h['shops'], clear)


M = None


def cell(h):
    c = h['r'].centroid
    return int((c.x - M.x0) // BLOCK), int((c.y - M.z0) // BLOCK)


def block(job):
    key, out, rays = job
    t0 = time.time()
    a, b = key
    mine = [h for h in M.homes if cell(h) == key]
    o, far = Out(), Out()
    props, doors, loot, rooms, flights, made = [], [], [], [], [], []
    for h in mine:
        v = M.draw(h)
        Home(v)
        n0 = len(doors)
        doors += v.doors
        for l in v.loot:
            if 'holder' in l:
                l['holder'] += n0
            loot.append(l)
        props += v.props
        flights += getattr(v, 'flights', [])
        o.merge(v.out)
        if h['state'] == 'ruin':                                 # a ruin keeps its shape from afar: its own walls without what is small
            w = Out()
            for n in ('Wall', 'Floor', 'Rubble'):
                if n in v.out.surf:
                    w.surf[n] = v.out.surf[n]
            w.charts = v.out.charts
            far.merge(w)
        else:
            far.merge(M.draw(h, 'far').out)
        made.append((h, v))
    street(M, key, o, props)
    zone = box(M.x0 + a * BLOCK - 25, M.z0 + b * BLOCK - 25, M.x0 + (a + 1) * BLOCK + 25, M.z0 + (b + 1) * BLOCK + 25)
    g, x, z = 400.0, M.x0 + 128, M.z0 + 128
    y = float(np.mean([h['y'] for h in mine])) if mine else 0.0
    extra = [np.array([[[x - g, y, z - g], [x + g, y, z - g], [x + g, y, z + g]], [[x - g, y, z - g], [x + g, y, z + g], [x - g, y, z + g]]], float)]
    for h in M.homes:                                            # the neighbours take light away
        if cell(h) != key and zone.intersects(h['r']):
            w = M.draw(h, 'far').out.arrays('Wall')
            extra.append(w['P'][w['T']])
    atlas = sheet = None
    if o.charts:
        atlas, sheet, tr = light.bake(o, np.concatenate(extra), rays)
        light.lamps(tr, [p for p in props if len(p[4]) < 4 or p[4][3] == 0.3])
        if doors:
            dl = [['door', [d['at'][0], d['at'][1] + 0.7, d['at'][2]], 0, 1, [1, 1, 1], 0, 0] for d in doors]
            light.lamps(tr, dl)
            for d, q in zip(doors, dl):
                d['light'] = q[4][3]
        for h, v in made:
            for m in v.rooms:
                u0, v0, u1, v1 = m.r
                ps = [['lamp', [float(q) for q in v.at(u0 + (u1 - u0) * s, m.lev * 3.2 + 0.8, v0 + (v1 - v0) * t)], 0, 1, [1, 1, 1], 0, 0] for s, t in ((.5, .5), (.25, .3), (.75, .7))]
                light.lamps(tr, ps)
                d = v.dir(0, 1)
                rooms.append(dict(at=v.at((u0 + u1) / 2, m.lev * 3.2, (v0 + v1) / 2).round(2).tolist(), size=[round(m.w, 2), round(m.d, 2)], yaw=round(math.atan2(d[0], d[2]), 3), light=round(float(np.mean([q[4][3] for q in ps])), 3), kind=m.kind, lev=m.lev, house=h['id'], open=bool(m.open)))
    plain = lambda d: {k: (v.round(3).tolist() if hasattr(v, 'round') and hasattr(v, 'tolist') else v) for k, v in d.items()}
    kb = blocks.write('%s/near_%d_%d.ruin' % (out, a, b), o, dict(props=props, doors=[plain(d) for d in doors], loot=[plain(l) for l in loot], rooms=rooms, flights=flights), atlas, sheet)
    fb = blocks.write('%s/far_%d_%d.ruin' % (out, a, b), far, {}) if far.surf else 0
    n = lambda q: sum(len(t) for s in q.surf.values() for t in s['T'])
    return dict(key=[a, b], homes=len(mine), near=n(o), far=n(far), kb=kb // 1024, farkb=fb // 1024, props=len(props), doors=len(doors), loot=len(loot), s=round(time.time() - t0, 1))


def pole_at(o, at, y, t, nrm, rng, lamp):
    """A pole of the street's line as on the photographs: a trunk seldom quite upright, dark, two hooks for the cable, sometimes a lamp.
    Returns where the cables hang. (The model of a western pole that stood here had 9000 triangles; this one has about 60.)"""
    col = [(0.42, 0.35, 0.29, 1.0), (0.36, 0.31, 0.27, 1.0), (0.50, 0.47, 0.42, 1.0)][int(rng.integers(3))]
    lean = rng.normal(0, 0.018, 2)
    P = lambda h: np.array([at[0] + lean[0] * h, y + h, at[1] + lean[1] * h])
    for h0, h1, r in ((-0.6, 3.4, 0.125), (3.4, 7.3, 0.10)):
        bar(o, P(h0), P(h1), r, col, sides=7 if h0 < 0 else 6, solid=h0 < 0)
    n3, t3 = np.array([nrm[0], 0, nrm[1]]), np.array([t[0], 0, t[1]])
    hang = [P(7.05) - n3 * 0.20, P(6.55) - n3 * 0.20]
    for q in hang:
        bar(o, q + n3 * 0.22, q, 0.02, (0.55, 0.54, 0.52, 1.0), sides=3)
    if lamp:                                                  # its arm over the street
        a, b = P(6.0) - n3 * 0.08, P(6.5) - n3 * 1.15
        bar(o, a, b, 0.028, (0.55, 0.54, 0.52, 1.0), sides=4)
        bar(o, b + n3 * 0.05, b - n3 * 0.50 + np.array([0, 0.06, 0]), 0.075, (0.62, 0.62, 0.60, 1.0), sides=5)
    return hang


def cable(o, A, B, r=0.013, n=6):
    L = np.linalg.norm(B - A)
    pts = [A + (B - A) * f - np.array([0, L * 0.10 * f * (1 - f), 0]) for f in np.linspace(0, 1, n)]
    for c, d in zip(pts, pts[1:]):
        bar(o, c, d, r, (0.22, 0.22, 0.22, 1.0), sides=3)


def street(M, key, o, props):
    """Poles with their wires along the unpaved streets, trees and what lies about, in this block."""
    a, b = key
    zone = box(M.x0 + a * BLOCK, M.z0 + b * BLOCK, M.x0 + (a + 1) * BLOCK, M.z0 + (b + 1) * BLOCK)
    inside = lambda p: zone.bounds[0] <= p[0] < zone.bounds[2] and zone.bounds[1] <= p[1] < zone.bounds[3]
    free = lambda p, r: not any(M.homes[k]['plot'].distance(Point(p)) < r for k in STREE.query(Point(p).buffer(r + 0.1)))
    n_ = M.level.shape[0]

    def y(p):                                                  # (the ground as it was levelled round the plots, on the drawn triangles' own points)
        u, v = np.clip((p[0] - M.x0) / 2, 0, n_ - 1.001), np.clip((p[1] - M.z0) / 2, 0, n_ - 1.001)
        i, j = int(v), int(u)
        f, g = v - i, u - j
        L = M.level
        return float((L[i, j] * (1 - g) + L[i, j + 1] * g) * (1 - f) + (L[i + 1, j] * (1 - g) + L[i + 1, j + 1] * g) * f)
    tint = [1, 1, 1, 1.0]
    for n, (kind, wide, name, ln) in enumerate(M.roads):
        if kind in ('service', 'track') or ln.length < 25:
            continue
        rng = np.random.default_rng(int(abs(ln.coords[0][0] * 10) * 7919 + abs(ln.coords[0][1] * 10)) % (1 << 31))
        side = 1 if rng.random() < 0.5 else -1
        last = None
        for i in range(int(ln.length // 33) + 1):
            s = min(4 + i * 33.0, ln.length - 0.5)
            p, q = ln.interpolate(s), ln.interpolate(min(s + 0.4, ln.length))
            q0 = ln.interpolate(max(s - 0.4, 0))
            t = np.array([q.x - q0.x, q.y - q0.y])
            t /= max(np.linalg.norm(t), 1e-6)
            nrm = np.array([t[1], -t[0]]) * side
            pole = np.array([p.x, p.y]) + nrm * (wide / 2 + 0.25)
            if free(pole, 0.25) and not any(r is not ln and r.distance(Point(pole)) < w / 2 for _, w, _, r in M.roads):
                r2 = np.random.default_rng(int(abs(pole[0] * 100) * 31 + abs(pole[1] * 100)) % (1 << 31))
                here_ = inside(pole)
                hang = pole_at(o if here_ else Out(), pole, y(pole), t, nrm, r2, i % 2 == 1)
                if here_ and last is not None and np.linalg.norm(pole - last[0]) < 45:
                    for A, B in zip(last[1], hang):
                        cable(o, A, B)
                last = (pole, hang)
            else:
                last = None
            for _ in range(5):
                u = rng.random()
                at = ln.interpolate(min(s + rng.uniform(0, 33), ln.length))
                spot = np.array([at.x, at.y]) + nrm * rng.choice([-1, 1]) * (wide / 2 + rng.uniform(-0.4, 1.4))
                name_, room, size = [(str(rng.choice(['street_tree_near', 'sapling_a', 'sapling_b'], p=[0.7, 0.15, 0.15])), 1.0, rng.uniform(0.9, 1.25)), ('covered_car', 1.3, 1.0), ('trash_can', 0.5, 1.0), ('trash_bag', 0.3, 1.0), ('tyre', 0.4, 1.0), ('shrub_dry_d', 0.4, 1.0), ('weed_b', 0.1, 1.0), ('cement_bag', 0.4, 1.0), (str(rng.choice(['shrubcard_b', 'shrubcard_c'])), 0.5, rng.uniform(1.1, 1.8))][int(rng.choice(9, p=[.20, .06, .06, .12, .08, .14, .14, .06, .14]))]
                if inside(spot) and free(spot, room) and M.lanes.distance(Point(spot)) >= 0 and (name_ in ('trash_bag', 'weed_b', 'tyre', 'shrub_dry_d') or not any(r.distance(Point(spot)) < w / 2 - 0.5 for _, w, _, r in M.roads)):
                    props.append([name_, [round(float(spot[0]), 2), round(y(spot) - (0.32 * size if name_ == 'bush_green_c' else 0.02), 2), round(float(spot[1]), 2)], round(math.atan2(t[0], t[1]) + (rng.normal(0, 0.06) if name_ == 'covered_car' else rng.uniform(0, 6.28)), 2), round(float(size), 2), tint, 0.0, 0.0])


def ground(M, out):
    """Heights every 2 m, level under each plot; and what lies where, 4 texels a metre:
    red the distance to the asphalt's edge, green trodden earth, blue the foot of walls."""
    n = int(SIZE / 2) + 1
    gx, gz = np.meshgrid(M.x0 + np.arange(n) * 2.0, M.z0 + np.arange(n) * 2.0)
    H = M.ground(gx, gz).astype(float)
    pts = shapely.points(gx.reshape(-1), gz.reshape(-1))
    top, W = np.zeros(gx.size), np.full(gx.size, 1e-6)
    for h in M.homes:
        d = shapely.distance(h['plot'], pts)
        w = np.exp(-(d / 1.8) ** 2) * (1 + 50 * (d < 0.8))
        top += w * h['y']
        W += w
    k = np.clip(W, 0, 1).reshape(gx.shape)
    H = H * (1 - k) + (top / W).reshape(gx.shape) * k
    M.level = H
    open(out + '/ground.bin', 'wb').write(H.astype('<f4').tobytes())
    S = 1024
    def paint(gs):
        im = np.zeros((S, S), np.uint8)
        for g in gs:
            for p in (g.geoms if hasattr(g, 'geoms') else [g]):
                if p.geom_type == 'Polygon' and not p.is_empty:
                    ring = lambda r: np.round((np.array(r.coords) - [M.x0, M.z0]) * S / SIZE * 16).astype(np.int32)
                    cv2.fillPoly(im, [ring(p.exterior)] + [ring(r) for r in p.interiors], 255, shift=4)
        return im
    asphalt = paint([shapely.union_all([r[3].buffer(r[1] / 2, cap_style='round') for r in M.roads if r[0] in PAVED] or [Polygon()])])
    # the signed distance, metres: the shader lets sand run over the edge
    sd = (cv2.distanceTransform(asphalt, cv2.DIST_L2, 5) - cv2.distanceTransform(255 - asphalt, cv2.DIST_L2, 5)) * SIZE / S
    lane = paint([shapely.union_all([r[3].buffer(r[1] / 2 - 0.6) for r in M.roads] or [Polygon()])])
    wall = 255 - np.clip(cv2.distanceTransform(255 - paint([h['plot'] for h in M.homes]), cv2.DIST_L2, 5) * SIZE / S / 2.5 * 255, 0, 255)
    cv2.imwrite(out + '/ground.png', np.dstack([wall.astype(np.uint8), cv2.GaussianBlur(lane, (0, 0), 3.5), np.clip(128 + sd * 16, 0, 255).astype(np.uint8)]))


if __name__ == '__main__':
    t0 = time.time()
    i, j = int(sys.argv[1]), int(sys.argv[2])
    jobs, rays = int(sys.argv[3]) if len(sys.argv) > 3 else 4, int(sys.argv[4]) if len(sys.argv) > 4 else 48
    out = os.path.normpath(os.path.join(here, '../../game/shooter/town/pieces/%d_%d' % (i, j)))
    os.makedirs(out, exist_ok=True)
    M = Map(i, j)
    STREE = STRtree([h['plot'] for h in M.homes])
    ground(M, out)
    mine = [h for h in M.homes if 0 <= cell(h)[0] < 4 and 0 <= cell(h)[1] < 4]
    print('%d outlines; ground and plots %.0f s' % (len(mine), time.time() - t0), flush=True)
    with multiprocessing.get_context('fork').Pool(jobs) as pool:
        todo = sorted([(a, b) for a in range(4) for b in range(4)], key=lambda k: -sum(cell(h) == k for h in mine))
        done = []
        for d in pool.imap_unordered(block, [(k, out, rays) for k in todo]):
            done.append(d)
            print(d, flush=True)
    json.dump(dict(x=M.x0, z=M.z0, size=SIZE, block=BLOCK, blocks=sorted([d['key'] + [d['homes']] for d in done]),
                   roads=[[r[0], r[2], np.round(np.array(r[3].coords), 1).tolist()] for r in M.roads],
                   homes=[dict(id=h['id'], name=h['name'], kind=h['kind'], at=[round(float(q), 1) for q in (h['o'] + h['U'] * h['W'] / 2 + h['V'] * h['D'] / 2)], y=round(h['y'], 2), size=[round(h['W'], 1), round(h['D'], 1)], front=[round(float(-q), 3) for q in h['V']], floors=h['floors'], state=h['state'], yard=[round(q, 1) for q in h['yard']], shops=h['shops']) for h in mine],
                   credit='(c) OpenStreetMap contributors, Overture Maps Foundation (ODbL 1.0); modified Copernicus GLO-30 data'), open(out + '/piece.json', 'w'), ensure_ascii=False, separators=(',', ':'))
    import collections
    print(len(mine), 'buildings', dict(collections.Counter(h['state'] for h in mine)), 'with yards', sum(h['yard'][1] > 0 for h in mine), 'shops', sum(h['shops'] for h in mine), '%.1f MB' % (sum(d['kb'] + d['farkb'] for d in done) / 1024), '%.0f s' % (time.time() - t0))

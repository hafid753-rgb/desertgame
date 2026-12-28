"""What stands and lies between the buildings: the plots' walls, the drowned
stadium, wrecks, leaning poles and their wires, dead palms, reeds, litter;
and where the dead may be met. Works on what city.py has laid out."""
import math

import numpy as np
import shapely
from shapely.geometry import LineString, Point, Polygon, box
from shapely.strtree import STRtree

from shape import Frame, bar, cuboid, noise2
from shell import fence, mound


def joined(cells):
    """Neighbouring cells as one plot; GEOS stumbles over some of them unless they are made a hair larger."""
    try:
        return shapely.union_all(cells)
    except shapely.errors.GEOSException:
        return shapely.union_all([c.buffer(0.004, join_style='mitre') for c in cells])


def held_places(C, r, put, clear, open_, core, say):
    """What people left when they still held the streets: barricades across them, camps under a tent, containers; and
    their things, carried out of the houses and dropped. Returns where all this stands: (x, z, radius)."""
    HALF, sample, SAND, MARSH, ground, cell, wanted, road_area = C['HALF'], C['sample'], C['SAND'], C['MARSH'], C['ground'], C['cell'], C['wanted'], C['road_area']
    out = []

    def dry(x, z, sand=0.7, marsh=0.25):
        return max(abs(x), abs(z)) < HALF - 16 and float(sample(SAND, x, z)) < sand and float(sample(MARSH, x, z)) < marsh and not core.buffer(14).contains(Point(x, z))

    def stop(x, z, yaw, size, up=0.0):
        cuboid(cell(x, z)['out'], None, np.array([x, ground(x, z) + size[1] / 2 + up, z]), size, (1, 1, 1, 1), (0, 0, 0, 0), yaw, True)

    def lies(x, z, face, room):
        cell(x, z)['loot'].append(dict(at=[round(float(x), 3), round(float(ground(x, z)) + 0.02, 3), round(float(z), 3)], out=[round(float(face[0]), 3), round(float(face[1]), 3)], h=0.02, where='floor', room=room, house=-1))

    # --- barricades
    roads = [(w, ln) for _, _, w, ln in C['ROADS'] if ln.length > 45 and w > 4.5]
    n = 0
    for _ in range(500):
        if n >= 13:
            break
        w, ln = roads[int(r.integers(len(roads)))]
        s = r.uniform(12, ln.length - 12)
        q, q2 = ln.interpolate(s), ln.interpolate(s + 0.5)
        x, z = q.x, q.y
        if not dry(x, z) or any(math.hypot(x - a[0], z - a[1]) < 75 for a in out) or not clear(Point(x, z), w / 2 + 1.2):
            continue
        n += 1
        out.append((x, z, 5.5))
        if not wanted(x, z):
            continue
        d = np.array([q2.x - q.x, q2.y - q.y])
        d /= np.linalg.norm(d)
        o = np.array([d[1], -d[0]])
        yaw = math.atan2(-o[1], o[0])
        t = -w / 2 - 1.6
        gap = r.uniform(-w * 0.3, w * 0.3)                        # one still gets through
        while t < w / 2 + 1.6:
            p = np.array([x, z]) + o * t + d * r.normal(0, 0.28)
            if abs(t - gap) < 0.95:
                t += 0.8
                continue
            u = r.random()
            if u < 0.46:
                b = str(r.choice(['barrier_plain', 'barrier_plain', 'barrier_painted']))
                a = yaw + r.normal(0, 0.10)
                over = r.random() < 0.12
                put(b, p[0], p[1], a, 1.0, (0.9, 0.88, 0.84), 0.06 if not over else -0.20, math.pi / 2 if over else 0.0, r.normal(0, 0.03))
                stop(p[0], p[1], a, (1.55, 0.5 if over else 1.0, 0.55))
                t += 1.66
            elif u < 0.62:
                a = yaw + r.normal(0, 0.06)
                put('sandbags', p[0] + o[0] * 1.0, p[1] + o[1] * 1.0, a, 1.0, (1, 1, 1), 0.04)
                stop(p[0] + o[0] * 1.0, p[1] + o[1] * 1.0, a, (3.6, 0.78, 0.7))
                t += 3.7
            elif u < 0.82:
                b = str(r.choice(['drum_red', 'drum_blue', 'drum_blue_plastic']))
                put(b, p[0], p[1], r.uniform(0, 6.28), 1.0, (0.9, 0.9, 0.9), 0.03, r.normal(0, 0.03), r.normal(0, 0.03))
                stop(p[0], p[1], 0.0, (0.52, 0.88, 0.52))
                t += 0.74
            else:
                for h in range(int(r.integers(2, 5))):
                    put('tyre', p[0] + r.normal(0, 0.04), p[1] + r.normal(0, 0.04), r.uniform(0, 6.28), 1.05, (1, 1, 1), -0.09 - h * 0.17, math.pi / 2)
                stop(p[0], p[1], 0.0, (0.5, 0.5, 0.5))
                t += 0.78
        back = d * r.choice([-1, 1])
        for b in ('crate_military_wood', 'ammo_box', 'jerrycan_green', 'tin', 'plastic_chair', 'crate_wood', 'cardboard'):
            if r.random() < 0.6:
                p = np.array([x, z]) + back * r.uniform(1.2, 3.4) + o * r.uniform(-w * 0.45, w * 0.45)
                put(b, p[0], p[1], r.uniform(0, 6.28), 1.0, (0.95, 0.95, 0.95), -0.05 if b == 'tin' else 0.0, math.pi / 2 if b == 'tin' else 0.0)
        for k in range(2):
            p = np.array([x, z]) + back * r.uniform(0.9, 2.2) + o * r.uniform(-w * 0.35, w * 0.35)
            lies(p[0], p[1], back, 'post')
    say(n, 'barricades')

    # --- camps: a tent on open ground, what they cooked and slept on
    n = 0
    for _ in range(4000):
        if n >= 5:
            break
        x, z = r.uniform(-HALF + 40, HALF - 40, 2)
        if not dry(x, z, 0.5, 0.2) or not clear(Point(x, z), 9.5) or road_area.distance(Point(x, z)) < 8.5 or any(math.hypot(x - a[0], z - a[1]) < 130 for a in out if a[2] > 6):
            continue
        g = [ground(x + a, z + b) for a in (-5, 0, 5) for b in (-4, 0, 4)]
        if max(g) - min(g) > 0.42:
            continue
        n += 1
        out.append((x, z, 8.5))
        if not wanted(x, z):
            continue
        yaw = r.uniform(0, 6.28)
        c, s = math.cos(yaw), math.sin(yaw)
        P = lambda a, b: (x + c * a + s * b, z - s * a + c * b)
        put('khaima', x, z, yaw, 1.0, (0.92, 0.90, 0.86), 0.02)
        for b, a_, b_, turn in (('mat_roll', -1.6, 0.4, 0.1), ('matla', 1.4, 0.9, 0.2), ('matla', -1.2, -1.3, 1.5), ('blankets', 2.4, -0.8, 0.6), ('tea_tray', 0.2, 0.1, 0.0), ('kettle', 0.7, -0.3, 1.0), ('pot', 4.9, 1.6, 0.4), ('gas_small', 4.5, 0.9, 0.0), ('jerrycan_plastic', 3.2, 2.2, 0.8),
                                ('jerrycan_plastic', 3.6, 2.4, 2.1), ('drum_blue_plastic', -3.6, 2.4, 0.0), ('crate_military_wood', -3.0, -2.2, 0.4), ('sack', -2.4, -2.6, 0.9), ('sack', -1.9, -2.8, 2.2), ('basin', 5.4, -0.4, 0.0), ('television', 2.9, -2.4, 3.6), ('cart', 7.6, -2.6, 2.2), ('radio_set', -0.9, 0.9, 2.8)):
            if r.random() < 0.80:
                q = P(a_ + r.normal(0, 0.2), b_ + r.normal(0, 0.2))
                put(b, q[0], q[1], yaw + turn, 1.0, (0.95, 0.95, 0.95), 0.0)
        for a_, b_ in ((0.9, 0.6), (-2.2, -1.6), (2.6, 1.6), (4.6, 1.9)):
            q = P(a_, b_)
            lies(q[0], q[1], (0.0, 1.0), 'camp')
    say(n, 'camps')

    # --- containers, where the lorries left them
    n = 0
    for _ in range(3000):
        if n >= 9:
            break
        x, z = r.uniform(-HALF + 25, HALF - 25, 2)
        if not dry(x, z, 1.1, 0.5) or not clear(Point(x, z), 4.4) or road_area.distance(Point(x, z)) > 6 or road_area.distance(Point(x, z)) < 2.6 or any(math.hypot(x - a[0], z - a[1]) < 60 for a in out):
            continue
        n += 1
        out.append((x, z, 4.2))
        if not wanted(x, z):
            continue
        yaw = r.uniform(0, 6.28)
        put('container', x, z, yaw, 1.0, (0.9, 0.9, 0.9), r.uniform(0.05, 0.5), 0.0, r.normal(0, 0.05))
        stop(x, z, yaw, (6.0, 2.4, 2.4))
    say(n, 'containers')

    # --- carried out of the houses and dropped before their doors
    n = 0
    things = ['matla', 'mat_roll', 'tv', 'chair_wood', 'plastic_chair', 'cushion', 'bucket', 'basin', 'kettle', 'pot', 'blankets', 'trash_bag', 'trash_bag', 'sack', 'crate_yellow', 'crate_red', 'jerrycan_plastic', 'cardboard', 'cardboard', 'football', 'leaf_wood', 'leaf_steel', 'fridge', 'nightstand', 'basket_low', 'bottle', 'tin', 'tin']
    for h in C['CITY']['houses']:
        x0, y0, z0 = h['door']
        d = np.array([x0 - h['at'][0], z0 - h['at'][2]])
        d /= max(np.linalg.norm(d), 1e-6)
        for _ in range(int(r.integers(2, 9))):
            x, z = np.array([x0, z0]) + d * (0.8 + r.exponential(2.2)) + np.array([d[1], -d[0]]) * r.normal(0, 2.0)
            if not wanted(x, z) or not open_(Point(x, z), 0.4) or float(sample(MARSH, x, z)) > 0.5:
                continue
            b = str(r.choice(things))
            t = r.uniform(0.7, 1.0)
            flat = b in ('chair_wood', 'plastic_chair', 'leaf_wood', 'leaf_steel', 'fridge', 'nightstand', 'bottle', 'tin')
            up = {'chair_wood': 0.25, 'plastic_chair': 0.30, 'leaf_wood': 0.06, 'leaf_steel': 0.06, 'fridge': 0.27, 'nightstand': 0.24, 'bottle': 0.05, 'tin': 0.05}.get(b, 0.0)
            put(b, x, z, r.uniform(0, 6.28), 1.0, (t, t * 0.98, t * 0.95), 0.04 - up, math.pi / 2 if flat else r.normal(0, 0.06), r.normal(0, 0.06))
            n += 1
    say(n, 'things dropped')
    return out


def lay(C):
    """C: city.py's own names (cell, sample, ground, ...)."""
    r = np.random.default_rng(C['SEED'] + 21)
    HALF, WATER = C['HALF'], C['WATER']
    ground, sample, cell, wanted = C['ground'], C['sample'], C['cell'], C['wanted']
    SAND, MARSH, H = C['SAND'], C['MARSH'], C['H']
    road_area = C['road_area']
    homes = C['YARDS']                                        # a house one can enter, with its yard
    ids = [i for i, b in enumerate(C['RAW']) if max(abs(b['c'][0]), abs(b['c'][1])) < HALF + 14]
    solid = [homes.get(i, C['RAW'][i]['p']) for i in ids]
    tree = STRtree(solid)
    # what one can stand on: the yards too
    ext = C['EXT']
    house = {h[0]: Polygon(h[1]) for h in C['homes']}
    walled = {i: p for i, p in homes.items() if max(ext[i]) > 0}
    bodies = [house.get(i, C['RAW'][i]['p']) for i in ids] + [p.exterior.buffer(0.2) for p in walled.values()]
    body_tree, yards, yard_tree = STRtree(bodies), list(walled.values()), STRtree(list(walled.values()))
    hotel = box(-34, -14, 34, 29)
    core = box(*C['CORE'])
    say = C['say']

    def clear(p, m):
        return not any(solid[k].distance(p) < m for k in tree.query(p.buffer(m))) and hotel.distance(p) > m

    def open_(p, m):
        """The same, but a yard is a place, too."""
        return not any(bodies[k].distance(p) < m for k in body_tree.query(p.buffer(m))) and hotel.distance(p) > m

    def in_yard(p):
        return any(yards[k].contains(p) for k in yard_tree.query(p))

    # what lies before a yard's gate stays open
    ways = {}
    for i, c, side in C['homes']:
        if i in walled:
            a, e, f = c[side], c[(side + 1) % 4], c[(side + 2) % 4]
            v = (f - e) / np.linalg.norm(f - e)
            ways[i] = Polygon([a - v * (ext[i][side] - 0.5), e - v * (ext[i][side] - 0.5), e - v * (ext[i][side] + 7.0), a - v * (ext[i][side] + 7.0)])
    # --- the plots: every house its share of the block, walled ---------------------------------------------------------
    town = box(-HALF + 6, -HALF + 6, HALF - 6, HALF - 6)
    blocks = town.difference(shapely.union_all([ln.buffer(w / 2 + 1.7) for _, _, w, ln in C['ROADS']])).buffer(-0.3)
    count = 0
    for blk in (blocks.geoms if hasattr(blocks, 'geoms') else [blocks]):
        if blk.geom_type != 'Polygon' or blk.area < 220:
            continue
        inn = [k for k in tree.query(blk) if blk.contains(solid[k].centroid)]
        if not inn or len(inn) > 80:
            continue
        pts, own, seen = [], [], set()
        for k in inn:
            ring = solid[k].buffer(-0.4).exterior if not solid[k].buffer(-0.4).is_empty and solid[k].buffer(-0.4).geom_type == 'Polygon' else solid[k].exterior
            n = max(4, int(ring.length / 2.5))
            for t in range(n):
                q = ring.interpolate(t / n, True)
                q = (round(q.x, 2), round(q.y, 2))
                if q in seen:
                    continue
                seen.add(q)
                pts.append(q)
                own.append(k)
        vor = shapely.voronoi_polygons(shapely.MultiPoint(pts), extend_to=blk.envelope.buffer(10), ordered=True)
        by = {}
        for k, c in zip(own, vor.geoms):
            if c.geom_type == 'Polygon' and c.area > 1e-6:
                by.setdefault(k, []).append(c)
        plots = {k: joined(v).intersection(blk) for k, v in by.items()}
        # nobody walls in half a block: a plot reaches at most 7 m beyond its house; a house one can enter has its own wall
        plots = {k: p.intersection(solid[k].buffer(7.0, join_style='mitre')).buffer(-0.02).simplify(0.7) for k, p in plots.items() if ids[k] not in walled}
        lines = shapely.union_all([q.exterior for p in plots.values() for q in (p.geoms if hasattr(p, 'geoms') else [p]) if q.geom_type == 'Polygon' and q.area > 25])
        lines = lines.difference(shapely.union_all([solid[k].buffer(0.7) for k in inn] + [ways[ids[k]] for k in inn if ids[k] in ways])).difference(core.buffer(2)).difference(hotel.buffer(6))
        lines = shapely.line_merge(lines) if lines.geom_type == 'MultiLineString' else lines
        done = []
        for ln in (lines.geoms if hasattr(lines, 'geoms') else [lines]):
            if ln.geom_type != 'LineString':
                continue
            c = np.asarray(ln.simplify(0.5).coords)
            for a, b in zip(c[:-1], c[1:]):
                L = float(np.linalg.norm(b - a))
                m = (a + b) / 2
                if L < 1.6 or not wanted(m[0], m[1]) or r.random() < 0.16:
                    continue
                seg = LineString([a, b])
                if any(seg.distance(d) < 0.5 and abs(np.dot((b - a) / L, e)) > 0.96 and seg.buffer(0.6).intersection(d).length > 0.5 * min(L, d.length) for d, e in done):
                    continue
                done.append((seg, (b - a) / L))
                if float(sample(MARSH, *m)) > 0.62 or float(sample(SAND, *m)) > 2.4:
                    continue
                street = road_area.distance(Point(m)) < 3.0
                k = cell(*m)
                state = float(np.clip(r.normal(0.52, 0.16), 0.2, 0.9))
                # a house one can enter must be reached: its wall on the street has a gate or lies down
                near_home = any(p.distance(seg) < 9 for i, p in homes.items() if i not in walled)
                gate = r.uniform(1.9, L - 1.9) if L > 4.6 and (street and (near_home or r.random() < 0.55)) else None
                if near_home and gate is None:
                    state = min(state, 0.42)
                o = np.array([(b - a)[1], -(b - a)[0]]) / L * 1.5
                out_ = 1 if road_area.distance(Point(m + o)) <= road_area.distance(Point(m - o)) else -1
                whose = C['RAW'][ids[int(tree.nearest(Point(m)))]]
                fence(k['out'], k['props'], a, b, ground, int(r.integers(1 << 30)), r.uniform(1.8, 2.5), state, gate, None, whose.get('wear'), out_)
                count += 1
    say('plot walls', count)

    # --- the palace's and the sports ground's own walls, the stadium ----------------------------------------------------------
    for w in C['g']['walls']:
        for a, b in zip(w[:-1], w[1:]):
            a, b = np.array(a, float), np.array(b, float)
            L = np.linalg.norm(b - a)
            n = max(1, int(L / 14))
            for i in range(n):
                p, q = a + (b - a) * i / n, a + (b - a) * (i + 1) / n
                m = (p + q) / 2
                if wanted(*m) and max(abs(m[0]), abs(m[1])) < HALF and not core.buffer(1).contains(Point(m)):
                    k = cell(*m)
                    fence(k['out'], k['props'], p, q, ground, int(r.integers(1 << 30)), 2.45, 0.50, None, np.array([0.77, 0.67, 0.53]))
    mid = np.array([287.0, 357.0])
    here = mid * [-1, 1]
    cs, sn = math.cos(0.283), math.sin(0.283)
    turn = lambda x, z: (mid + np.array([x * cs + z * sn, -x * sn + z * cs])) * [-1, 1]            # (turned like all the town)
    for i in range(64):
        a, b = i * math.tau / 64, (i + 1) * math.tau / 64
        p, q = turn(63 * math.cos(a), 87 * math.sin(a)), turn(63 * math.cos(b), 87 * math.sin(b))
        m = (p + q) / 2
        if not wanted(*m) or max(abs(m[0]), abs(m[1])) > HALF + 6 or noise2(i * 0.35, 1.0, 77) < 0.30:
            continue
        k = cell(*m)
        hi = 9 + 6 * abs(math.cos(a)) ** 4
        hi *= 0.55 + 0.6 * noise2(i * 0.22, 3.0, 78)
        fence(k['out'], k['props'], p, q, ground, int(r.integers(1 << 30)), hi, 0.62, None, np.array([0.80, 0.74, 0.64]))
        # the raked terrace behind it, in steps
        inn = [here + (v - here) * 0.77 for v in (p, q)]
        y1, y0 = ground(*m) + hi * 0.92, ground(*((inn[0] + inn[1]) / 2)) + 0.5
        if noise2(i * 0.6, 9.0, 79) < 0.36:
            continue
        n = 9
        gid = 40
        for s in range(n):
            f0, f1 = s / n, (s + 1) / n
            y = y0 + (y1 - y0) * (s + 1) / n
            A, B = inn[0] + (p - inn[0]) * f0, inn[1] + (q - inn[1]) * f0
            D, E = inn[0] + (p - inn[0]) * f1, inn[1] + (q - inn[1]) * f1
            low = y - (y1 - y0) / n
            P = np.array([[A[0], y, A[1]], [B[0], y, B[1]], [E[0], y, E[1]], [D[0], y, D[1]]])
            k['out'].add('Wall', P, (0, 1, 0), [[0, 1, 2], [0, 2, 3]], P[:, [0, 2]], (0.62, 0.59, 0.54, 0.3), (128, gid, 0, 0), (1, 0, 0), None, True)
            F = np.array([[A[0], low, A[1]], [B[0], low, B[1]], [B[0], y, B[1]], [A[0], y, A[1]]])
            o = here - m
            o = o / np.linalg.norm(o)
            L = np.linalg.norm(B - A)
            k['out'].add('Wall', F, (o[0], 0, o[1]), [[0, 1, 2], [0, 2, 3]], [[0, low], [L, low], [L, y], [0, y]], (0.62, 0.59, 0.54, 0.3), (128, gid, 0, 0), ((B - A)[0] / L, 0, (B - A)[1] / L), None, True)
    # goals, standing in the water
    for pit in C['g']['pitches']:
        c = np.array(pit[1], float)
        if len(c) != 4:
            continue
        u, v = c[1] - c[0], c[3] - c[0]
        if np.linalg.norm(u) > np.linalg.norm(v):
            u, v = v, u
        if np.linalg.norm(u) < 28:
            continue
        m0 = c[0] + u / 2 if np.linalg.norm(c[1] - c[0]) < np.linalg.norm(c[3] - c[0]) else c[0] + u / 2
        for e in (0, 1):
            m = m0 + v * e
            if not wanted(*m) or max(abs(m[0]), abs(m[1])) > HALF:
                continue
            k = cell(*m)
            d = u / np.linalg.norm(u)
            y = ground(*m)
            lean = r.normal(0, 0.12)
            P = lambda s, h: np.array([m[0] + d[0] * s + d[1] * lean * h, y + h, m[1] + d[1] * s - d[0] * lean * h])
            for s in (-3.66, 3.66):
                bar(k['out'], P(s, -0.5), P(s, 2.44), 0.06, (0.75, 0.72, 0.66, 0), sides=6)
            bar(k['out'], P(-3.66, 2.44), P(3.66, 2.40 if r.random() < 0.6 else 1.1), 0.06, (0.75, 0.72, 0.66, 0), sides=6)
    say('stadium and long walls')

    # --- along the streets: poles and wires, wrecks, heaps ------------------------------------------------------------------------
    CITY = C['CITY']
    poles = 0
    for id_, kind, w, ln in C['ROADS']:
        if id_ == 450861495 or ln.length < 40 or r.random() < 0.35:
            continue
        side = r.choice([-1, 1])
        last = None
        n = int(ln.length / 27)
        for i in range(n):
            s = (i + 0.5) * 27
            q, q2 = ln.interpolate(s), ln.interpolate(s + 0.5)
            d = np.array([q2.x - q.x, q2.y - q.y])
            d /= max(np.linalg.norm(d), 1e-6)
            o = np.array([d[1], -d[0]]) * side
            p = np.array([q.x, q.y]) + o * (w / 2 + 0.8)
            if not wanted(*p) or max(abs(p[0]), abs(p[1])) > HALF - 8 or core.buffer(4).contains(Point(p)) or not clear(Point(p), 0.5) or road_area.contains(Point(p)):
                last = None
                continue
            k = cell(*p)
            u = r.random()
            y = ground(*p)
            yaw = math.atan2(d[0], d[1]) + r.normal(0, 0.06)
            name = str(r.choice(['power_pole_a', 'power_pole_b', 'power_pole_c']))
            lean = r.normal(0, 0.05) if u < 0.6 else (r.uniform(0.12, 0.45) * r.choice([-1, 1]) if u < 0.82 else 1.45)
            k['props'].append([name, [round(p[0], 2), round(y - 0.1 + (0.25 if lean == 1.45 else 0), 2), round(p[1], 2)], round(yaw, 3), 1.22, [1, 1, 1, 1], round(lean, 3), 0.0])
            poles += 1
            f = np.array([math.sin(yaw), math.cos(yaw)])
            top = np.array([p[0] + f[0] * math.sin(lean) * 8.4, y - 0.1 + math.cos(lean) * 8.4, p[1] + f[1] * math.sin(lean) * 8.4])
            if abs(lean) < 0.6:
                a_ = [np.array([p[0], y + 1.2, p[1]]), top - [0, 0.4, 0]]
                k['out'].solid.append(np.array([a_[0] + [0.12, 0, 0], a_[0] - [0.12, 0, 0], a_[1], a_[0] + [0, 0, 0.12], a_[0] - [0, 0, 0.12], a_[1]]))
            if last is not None and abs(lean) < 1.0:
                for j in (-1, 0, 1):
                    if r.random() < 0.42:
                        continue
                    A, B = last[0] + np.array([last[1][0], 0, last[1][1]]) * j * 0.5, top + np.array([o[0], 0, o[1]]) * j * 0.5
                    sag = r.uniform(0.7, 1.6) if r.random() < 0.72 else None
                    prev = A
                    m = 9
                    if sag is None:                               # it has come down: from the pole to the ground
                        e = A + (B - A) * r.uniform(0.25, 0.7)
                        e[1] = ground(e[0], e[2]) + 0.02
                        for t in range(1, m + 1):
                            v = t / m
                            q3 = A + (e - A) * v
                            q3[1] = e[1] + (A[1] - e[1]) * (1 - v) ** 2.4
                            bar(k['out'], prev, q3, 0.011, (0.06, 0.055, 0.05, 0), sides=3)
                            prev = q3
                        continue
                    for t in range(1, m + 1):
                        v = t / m
                        q3 = A + (B - A) * v - np.array([0, 4 * v * (1 - v) * sag, 0])
                        bar(k['out'], prev, q3, 0.011, (0.06, 0.055, 0.05, 0), sides=3)
                        prev = q3
            last = (top, o)
        # what is left of the traffic, and what fell into the street
        for i in range(int(ln.length / 46)):
            s = r.uniform(4, ln.length - 4)
            q, q2 = ln.interpolate(s), ln.interpolate(s + 0.5)
            d = np.array([q2.x - q.x, q2.y - q.y])
            d /= max(np.linalg.norm(d), 1e-6)
            o = np.array([d[1], -d[0]])
            off = r.choice([-1, 1]) * (w / 2 - 0.9) if r.random() < 0.7 else r.uniform(-1, 1)
            p = np.array([q.x, q.y]) + o * off
            if not wanted(*p) or max(abs(p[0]), abs(p[1])) > HALF - 20 or core.buffer(6).contains(Point(p)) or not clear(Point(p), 1.8):
                continue
            if float(sample(SAND, *p)) > 1.6:
                continue
            if r.random() < 0.52:
                if any(math.hypot(p[0] - c[3], p[1] - c[4]) < 9 for c in CITY['cars']):
                    continue
                yaw = math.atan2(-d[1], d[0]) + r.normal(0, 0.35) + (math.pi if r.random() < 0.5 else 0)
                f = np.array([math.cos(yaw), -math.sin(yaw)])
                gy = [ground(*(p + f * a + np.array([f[1], -f[0]]) * b)) for a, b in ((1.4, 0), (-1.4, 0), (0, 0.7), (0, -0.7))]
                CITY['cars'].append([str(r.choice(['saloon', 'saloon', 'pickup'])), str(r.choice(['white', 'burnt', 'blue', 'cream', 'red', 'green', 'taxi', 'taxi', 'sand'])), str(r.choice(['wreck', 'wreck', 'stripped', 'dusty'])), round(p[0], 2), round(p[1], 2),
                                     round((gy[0] + gy[1]) / 2 - r.uniform(0.0, 0.12), 2), round(yaw, 3), round(math.atan2(gy[0] - gy[1], 2.8), 3), round(math.atan2(gy[2] - gy[3], 1.4), 3)])
            else:
                k = cell(*p)
                mound(k['out'], k['props'], p[0], p[1], r.uniform(1.1, 2.4), r.uniform(0.25, 0.75), ground, r, r.random(), 13)
    say(poles, 'poles', len(CITY['cars']), 'wrecks')

    # --- what grows, and what the wind has left ---------------------------------------------------------------------------------------
    def put(name, x, z, yaw, size, tint=(1, 1, 1), sink=0.03, pitch=0.0, roll=0.0):
        k = cell(x, z)
        up = 0.04 if in_yard(Point(x, z)) else 0.0                # (a yard's own floor)
        k['props'].append([name, [round(x, 2), round(ground(x, z) + up - sink, 2), round(z, 2)], round(yaw, 2), round(size, 2), [round(t, 2) for t in tint] + [1.0], round(pitch, 2), round(roll, 2)])
    n = 0
    for _ in range(26000):
        x, z = r.uniform(-HALF, HALF, 2)
        m = float(sample(MARSH, x, z))
        if m < 0.12 or not wanted(x, z):
            continue
        d = WATER - ground(x, z)                                  # how deep it stands
        if not -0.35 < d < 0.55 or noise2(x * 0.075, z * 0.075, 91) < 0.50 or n > 2600:
            continue
        if not clear(Point(x, z), 0.4) or road_area.contains(Point(x, z)) and r.random() < 0.8:
            continue
        t = r.uniform(0.75, 1.05)
        dry = r.random() < 0.3
        put('reeds_a' if r.random() < 0.5 else 'reeds_b', x, z, r.uniform(0, 6.28), r.uniform(0.75, 1.25) * (0.7 if d < -0.1 else 1.0), (t * (1.25 if dry else 1.0), t * (1.05 if dry else 1.0), t * (0.8 if dry else 1.0)), 0.05)
        n += 1
    # reed beds: thick stands along the water's edge, each thinning out from its middle
    q = np.random.default_rng(77)
    beds = []
    for _ in range(9000):
        x, z = q.uniform(-HALF, HALF, 2)
        if len(beds) >= 120 or float(sample(MARSH, x, z)) < 0.25 or not -0.12 < WATER - ground(x, z) < 0.42:
            continue
        if any((x - a) ** 2 + (z - b) ** 2 < 8.0 ** 2 for a, b, _ in beds) or road_area.contains(Point(x, z)):
            continue
        beds.append((x, z, q.uniform(2.2, 6.5)))
    for a, b, R in beds:
        for _ in range(int(R * R * 2.3)):
            w, u = q.uniform(0, 6.28), R * q.random() ** 0.75
            x, z = a + math.cos(w) * u, b + math.sin(w) * u
            d = WATER - ground(x, z)
            if not wanted(x, z) or not -0.22 < d < 0.62 or not clear(Point(x, z), 0.35):
                continue
            t = q.uniform(0.75, 1.05)
            dry = q.random() < 0.25
            put('reeds_a' if q.random() < 0.55 else 'reeds_b', x, z, q.uniform(0, 6.28), q.uniform(0.95, 1.3) * (1.12 - 0.42 * u / R), (t * (1.25 if dry else 1.0), t * (1.05 if dry else 1.0), t * (0.8 if dry else 1.0)), 0.05)
            n += 1
    say(n, 'reeds,', len(beds), 'beds of them')
    held_ = held_places(C, r, put, clear, open_, core, say)
    for _ in range(10500):
        x, z = r.uniform(-HALF + 5, HALF - 5, 2)
        if not wanted(x, z) or core.buffer(3).contains(Point(x, z)):
            continue
        s, m = float(sample(SAND, x, z)), float(sample(MARSH, x, z))
        if m > 0.45 or s > 1.2 or not open_(Point(x, z), 0.8) or any(math.hypot(x - q[0], z - q[1]) < q[2] for q in held_):
            continue
        # where nothing stands near, little has fallen
        near = min((solid[k].distance(Point(x, z)) for k in tree.query(Point(x, z).buffer(16))), default=16.0)
        if near > 9 and r.random() < 0.55:
            continue
        on = road_area.contains(Point(x, z))
        u = r.random()
        t = r.uniform(0.8, 1.05)
        if u < 0.20 and not on:
            put(str(r.choice(['shrub_dry_a', 'shrub_dry_b', 'shrub_dry_d', 'bush_c', 'bush_d'])), x, z, r.uniform(0, 6.28), r.uniform(0.7, 1.5), (t, t, t))
        elif u < 0.34 and not on:
            put(str(r.choice(['weed_a', 'weed_b', 'grass_b', 'grass_c'])), x, z, r.uniform(0, 6.28), r.uniform(0.8, 1.6), (t, t, t))
        elif u < 0.62:
            put(str(r.choice(['stone_a', 'stone_b', 'stone_c', 'stone_d', 'chunk_c', 'chunk_d', 'chunk_e', 'chunk_f', 'chunk_g', 'chunk_h'])), x, z, r.uniform(0, 6.28), r.uniform(0.7, 1.4), (t, t * 0.97, t * 0.92), 0.02, r.normal(0, 0.2), r.normal(0, 0.2))
        elif u < 0.80:
            k = str(r.choice(['tin', 'bottle', 'cardboard', 'branch_a', 'branch_b', 'branch_c', 'tyre', 'oil_tin', 'trash_bag', 'jerrycan_plastic', 'crate_red', 'crate_yellow']))
            put(k, x, z, r.uniform(0, 6.28), 1.0, (t, t, t), -0.05 if k in ('tin', 'bottle', 'oil_tin', 'tyre') else 0.0, math.pi / 2 if k in ('tin', 'bottle', 'oil_tin', 'tyre') else 0.0)
        elif u < 0.86 and not on:
            put(str(r.choice(['rock_a', 'rock_b', 'rock_c', 'log'])), x, z, r.uniform(0, 6.28), r.uniform(0.6, 1.2), (t, t, t))
        elif u < 0.885:
            put(str(r.choice(['drum_blue', 'drum_red', 'trash_can', 'crate_wood'])), x, z, r.uniform(0, 6.28), 1.0, (t, t, t))
    # palms and street trees: most of them dead, some without a crown
    trees = []
    for _ in range(900):
        x, z = r.uniform(-HALF + 8, HALF - 8, 2)
        if not wanted(x, z) or core.buffer(5).contains(Point(x, z)) or road_area.contains(Point(x, z)) or not clear(Point(x, z), 2.4):
            continue
        if float(sample(MARSH, x, z)) > 0.55 or any(math.hypot(x - q[1], z - q[2]) < 11 for q in trees) or len(trees) >= 110:
            continue
        dead = r.random() < 0.55
        kind = str(r.choice(['palm_a', 'palm_b', 'palm_c'])) if r.random() < 0.72 else 'street_tree'
        trees.append(['palm_dead' if dead and kind != 'street_tree' else kind, round(x, 2), round(z, 2), round(ground(x, z) - 0.05, 2), round(r.uniform(0, 6.28), 2), round(r.uniform(0.75, 1.15), 2), round(r.normal(0, 0.06) + (0.35 if r.random() < 0.08 else 0), 2)])
        k = cell(x, z)
        y = ground(x, z)
        if kind != 'street_tree':
            c0 = np.array([x, y + 2.4, z])
            cuboid(k['out'], None, c0, (0.34, 5.0, 0.34), (1, 1, 1, 1), (0, 0, 0, 0), solid=True)
    CITY['trees'] = trees
    say(len(trees), 'trees')

    # --- where the dead may be met: in rooms, in doorways, in the streets ---------------------------------------------------------------
    posts = []
    for no, h in enumerate(CITY['houses']):
        for kind, lev, at in h['rooms']:
            if kind in ('hall', 'salon', 'bed', 'store', 'patio', 'kitchen') and (lev == 0 or lev == 1 and kind != 'hall' and r.random() < 0.4):
                posts.append([at[0], round(at[1] + 0.05, 2), at[2], no])
    for _ in range(1400):
        x, z = r.uniform(-HALF + 25, HALF - 25, 2)
        if len(posts) > 640:
            break
        if core.buffer(6).contains(Point(x, z)) or not open_(Point(x, z), 1.2) or float(sample(MARSH, x, z)) > 0.35 or float(sample(SAND, x, z)) > 1.0 or road_area.distance(Point(x, z)) > 5:
            continue
        if any(math.hypot(x - q[0], z - q[2]) < 9 for q in posts):
            continue
        posts.append([round(x, 1), round(ground(x, z) + 0.05, 2), round(z, 1), -1])
    CITY['posts'] = posts
    say(len(posts), 'posts')

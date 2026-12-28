"""Puts a home's things into the rooms of a ruined house, and marks where
something worth taking may lie. Sizes are those of the pieces (inside.glb,
furniture.glb, props.glb): along the wall, out from it, height."""
import math

import numpy as np
import shapely
from shapely.geometry import Point, box

from shape import cuboid

BIG = {'wardrobe': (1.36, 0.63, 2.0), 'buffet': (2.02, 0.67, 2.23), 'bookshelf': (1.37, 0.58, 2.06), 'shelf_white': (1.0, 0.26, 2.08), 'rack_steel': (1.10, 0.50, 2.14), 'fridge': (0.58, 0.64, 1.49),
       'cabinet_white': (1.19, 0.62, 1.18), 'counter': (1.86, 0.60, 0.90), 'stove': (0.50, 0.65, 0.85), 'desk_metal': (2.0, 0.95, 0.79), 'table_wood': (1.13, 0.71, 0.80), 'table_small': (0.92, 0.44, 0.53),
       'nightstand': (0.50, 0.51, 0.62), 'shelf_red': (0.51, 0.37, 1.13), 'chair_wood': (0.43, 0.54, 0.96), 'plastic_chair': (0.58, 0.58, 0.82), 'trunk': (1.02, 0.55, 0.48), 'blankets': (0.72, 0.49, 0.45),
       'bed_iron': (0.93, 2.01, 1.17), 'matla': (1.88, 0.80, 0.22), 'gas_bottle': (0.32, 0.32, 0.6), 'drum_blue': (0.6, 0.6, 0.9), 'drum_red': (0.6, 0.6, 0.9), 'drum_blue_plastic': (0.6, 0.6, 0.95),
       'crate_wood': (0.62, 0.45, 0.42), 'crate_yellow': (0.42, 0.32, 0.27), 'crate_red': (0.42, 0.32, 0.27), 'cardboard': (0.5, 0.42, 0.36), 'sack': (0.6, 0.42, 0.22), 'tool_chest': (0.68, 0.41, 0.42), 'crate_long': (0.53, 1.17, 0.46),
       'box_plastic': (0.89, 0.63, 0.43), 'jerrycan_plastic': (0.24, 0.16, 0.34), 'bucket': (0.31, 0.31, 0.27), 'basin': (0.65, 0.65, 0.15), 'pot': (0.46, 0.4, 0.24), 'kettle': (0.35, 0.23, 0.25), 'toilet': (0.56, 0.72, 0.08),
       'tyre': (0.6, 0.6, 0.18), 'tv': (0.40, 0.36, 0.41), 'mat_roll': (1.72, 0.2, 0.19), 'broom': (0.4, 0.3, 1.2), 'pot_plant': (0.5, 0.5, 0.8), 'crate_military': (0.8, 0.45, 0.4), 'desk_school': (0.71, 0.55, 0.88)}
CLOTHS = [(0.55, 0.42, 0.30), (0.34, 0.10, 0.10), (0.20, 0.30, 0.34), (0.62, 0.60, 0.52)]       # curtains
WEAVE = [(0.62, 0.13, 0.12), (0.58, 0.40, 0.12), (0.16, 0.30, 0.22), (0.17, 0.22, 0.42), (0.46, 0.20, 0.36), (0.52, 0.44, 0.34)]


class Home:
    def __init__(self, h):
        self.h, self.r = h, np.random.default_rng(h.seed + 77)
        self.weave = WEAVE[int(self.r.integers(len(WEAVE)))]
        for m in h.rooms:
            self.room(m)
        self.roof()

    # --- putting a thing somewhere ---------------------------------------------------------------------------
    def put(self, name, u, y, v, face=(0, 1), turn=0.0, size=1.0, tint=(1, 1, 1), pitch=0.0, roll=0.0, light=0.3):
        """A piece at a place in the house, its front looking along `face` (u, v)."""
        d = self.h.dir(*face)
        p = self.h.at(u, y, v)
        t = [round(float(x), 3) for x in tint] + [light]
        self.h.props.append([name, [round(float(x), 3) for x in p], round(math.atan2(d[0], d[2]) + turn, 3), round(float(size), 3), t, round(float(pitch), 3), round(float(roll), 3)])

    def solid(self, u, y, v, face, size):
        f = self.h.dir(*face)
        s = np.cross((0, 1.0, 0), f)
        cuboid(self.h.out, None, self.h.at(u, y + size[2] / 2, v), (size[0], size[2], size[1]), (1, 1, 1, 1), (0, 0, 0, 0), R=np.stack([s, (0, 1.0, 0), f], 1), solid=True)

    def loot(self, u, y, v, face, where, lev, room):
        f = self.h.dir(*face)
        base = lev * 3.20
        self.h.loot.append(dict(at=[round(float(x), 3) for x in self.h.at(u, y, v)], out=[round(float(f[0]), 3), round(float(f[2]), 3)], h=round(float(y - base), 2), where=where, room=room))

    def start(self, m):
        """What is taken in a room before anything stands in it: the ways through, the heaps, the holes."""
        h = self.h
        self.m, self.y = m, m.lev * 3.20
        self.busy = []
        self.sides = []
        self.goals = []                                   # where one has to get to: from every door to everything that holds something
        u0, v0, u1, v1 = m.r
        for ax, c, inw in (('u', v0, 1), ('u', v1, -1), ('v', u0, 1), ('v', u1, -1)):
            ws = [(w, h._beside(w, m)) for w in h.walls if w.lev == m.lev and w.ax == ax]
            ws = [(w, b) for w, b in ws if b and b[2] == inw]
            self.sides.append((ax, c, inw, ws))
            for w, b in ws:
                for q in w.holes:
                    if q['kind'] in ('door', 'entry', 'arch') and b[0] - 0.1 < q['s'] < b[1] + 0.1:
                        a, e = q['s'] - q['w'] / 2 - 0.12, q['s'] + q['w'] / 2 + 0.12
                        lo, hi = (c, c + 1.0 * inw) if inw > 0 else (c + 1.0 * inw, c)
                        self.busy.append(box(a, lo, e, hi) if ax == 'u' else box(lo, a, hi, e))
                        self.goals.append((q['s'], c + inw * 0.55) if ax == 'u' else (c + inw * 0.55, q['s']))
        ways = len(self.busy)
        for bu, bv, by, rad, sd in h.blasts:
            if abs(by - self.y - 1.0) < rad + 0.9:
                self.busy.append(Point(bu, bv).buffer(rad * 0.85))
        for bu, bv, y, R, top, sd in h.heaps:
            if abs(y - self.y) < 0.1:
                self.busy.append(Point(bu, bv).buffer(R * 0.9))
        self.floor = h.slabs[m.lev].buffer(-0.05).intersection(m.box()) if m.lev else m.box()
        self.taken = shapely.union_all(self.busy) if self.busy else shapely.Polygon()
        self.hard = shapely.union_all(self.busy[ways:]) if self.busy[ways:] else shapely.Polygon()      # what one cannot stand in

    def free(self, b, m=0.0):
        return self.floor.contains(b.buffer(-0.03)) and not self.taken.intersects(b.buffer(m - 0.01))

    def take(self, b, hard=True):
        self.taken = self.taken.union(b)
        if hard:
            self.hard = self.hard.union(b)

    def stand(self, b):
        """Room for somebody to stand there."""
        return self.floor.contains(b.buffer(-0.03)) and not self.hard.intersects(b.buffer(-0.02))

    def way(self, b, more=()):
        """With `b` standing there one still gets from the first door to every other place (70 cm wide)."""
        def parts(hard):
            w = self.floor.difference(hard).buffer(-0.35)
            return list(w.geoms) if hasattr(w, 'geoms') else ([] if w.is_empty else [w])

        def reached(ps, goals):
            home = [p for p in ps if p.distance(Point(self.goals[0])) < 0.15]
            return {g for g in goals if home and home[0].distance(Point(g)) < 0.15}
        if not self.goals:
            return True
        before = reached(parts(self.hard), self.goals)
        return before | set(more) <= reached(parts(self.hard.union(b)), list(self.goals) + list(more))

    def on(self, x, name, y, m, along=0.0, kind='table'):
        """Something may lie on it, at its front edge."""
        u, v, f = x
        d = max(BIG[name][1] / 2 - 0.15, 0.0)
        s = self.side(f)
        self.loot(u + f[0] * d + s[0] * along, self.y + y, v + f[1] * d + s[1] * along, f, kind, m.lev, m.kind)

    def wall(self, name, size=None, sides=None, tries=26, gap=0.03, solid=True, turn=0.05, tint=(1, 1, 1), scale=1.0, near=None, put=True, front=0.0):
        """Against a wall that still stands there, with `front` metres free before it; returns (u, v, face) or None."""
        w, d, hi = size or BIG[name]
        r = self.r
        order = list(self.sides) if sides is None else [self.sides[i] for i in sides]
        for _ in range(tries):
            ax, c, inw, ws = order[int(r.integers(len(order)))]
            u0, v0, u1, v1 = self.m.r
            a, e = (u0, u1) if ax == 'u' else (v0, v1)
            if e - a < w + 0.1:
                continue
            s = r.uniform(a + w / 2 + 0.04, e - w / 2 - 0.04)
            if near is not None:
                s = min(max(near + r.normal(0, 0.5), a + w / 2 + 0.04), e - w / 2 - 0.04)
            q = c + inw * (gap + d / 2)
            b = box(s - w / 2, q - d / 2, s + w / 2, q + d / 2) if ax == 'u' else box(q - d / 2, s - w / 2, q + d / 2, s + w / 2)
            if not self.free(b):
                continue
            if front:
                k, e0 = min(w / 2, 0.42), q + inw * d / 2
                lo, hi_ = min(e0, e0 + inw * front), max(e0, e0 + inw * front)
                z = box(s - k, lo, s + k, hi_) if ax == 'u' else box(lo, s - k, hi_, s + k)
                if not self.stand(z):
                    continue
            ok = False
            for x, bb in ws:
                if bb[0] - 0.02 <= s - w / 2 and s + w / 2 <= bb[1] + 0.02:
                    want = box(s - w / 2, 0.05, s + w / 2, min(max(hi, 0.5), 2.6))
                    ok = self.h.stand[x].intersection(want).area > 0.90 * want.area
            if not ok:
                continue
            if solid and put:
                m0 = (float(z.centroid.x), float(z.centroid.y)) if front else None
                if not self.way(b, (m0,) if front else ()):
                    continue
                if front:
                    self.goals.append(m0)
            self.take(b, solid)
            if front:
                self.take(z, False)
            face = (0, inw) if ax == 'u' else (inw, 0)
            u, v = (s, q) if ax == 'u' else (q, s)
            if put:
                self.put(name, u, self.y, v, face, r.normal(0, turn), scale, tint)
                if solid:
                    self.solid(u, self.y, v, face, (w, d, hi))
            return u, v, face
        return None

    def open(self, name, size=None, tries=20, solid=True, tint=(1, 1, 1), scale=1.0, pitch=0.0, lift=0.0, margin=0.0, put=True):
        """Somewhere in the room, turned any way."""
        w, d, hi = size or BIG[name]
        r = self.r
        k = math.hypot(w, d) / 2
        u0, v0, u1, v1 = self.m.r
        for _ in range(tries):
            if u1 - u0 < 2 * k * 0.8 or v1 - v0 < 2 * k * 0.8:
                return None
            u, v, a = r.uniform(u0 + k * 0.7, u1 - k * 0.7), r.uniform(v0 + k * 0.7, v1 - k * 0.7), r.uniform(0, 2 * math.pi)
            f = (math.sin(a), math.cos(a))
            b = shapely.affinity.translate(shapely.affinity.rotate(box(-w / 2, -d / 2, w / 2, d / 2), -math.degrees(a), origin=(0, 0)), u, v)
            if not self.free(b, margin) or solid and put and not self.way(b):
                continue
            self.take(b, solid)
            if put:
                self.put(name, u, self.y + lift, v, f, 0.0, scale, tint, pitch)
                if solid:
                    self.solid(u, self.y, v, f, (w, d, hi))
            return u, v, f
        return None

    def side(self, f):
        return (f[1], -f[0])

    # --- the rooms ----------------------------------------------------------------------------------------------
    def room(self, m):
        if m.kind == 'stair':
            return
        self.start(m)
        getattr(self, {'salon': 'salon', 'bed': 'bed', 'kitchen': 'kitchen', 'wash': 'wash', 'store': 'store', 'hall': 'hall', 'patio': 'patio'}[m.kind])(m)
        self.litter(m)
        self.above(m)
        if m.kind not in ('patio', 'wash'):
            self.windows(m)

    def salon(self, m):
        r = self.r
        w2 = tuple(np.array(self.weave) * 0.8)
        seats = []
        for i in range(int(r.integers(3, 6))):
            x = self.wall('matla', gap=0.02, turn=0.02, tint=self.weave, solid=False)
            if not x:
                break
            u, v, f = x
            s = self.side(f)
            seats.append(x)
            for k in (-0.62, 0.0, 0.62):
                if r.random() < 0.72:
                    self.put('bolster', u + s[0] * k - f[0] * 0.24, self.y + 0.19, v + s[1] * k - f[1] * 0.24, f, r.normal(0, 0.08), 1.0, w2, 0.0, r.normal(0, 0.05))
        if m.w > 3.4 and m.d > 3.0:
            along = m.w > m.d
            k = min(1.25, (max(m.w, m.d) - 1.6) / 3.0, (min(m.w, m.d) - 1.2) / 1.5)
            if k > 0.75:
                u, v = (m.r[0] + m.r[2]) / 2 + r.normal(0, 0.15), (m.r[1] + m.r[3]) / 2 + r.normal(0, 0.15)
                if self.floor.buffer(-0.2).contains(Point(u, v)) and not self.taken.contains(Point(u, v)):
                    self.put(str(r.choice(['rug_a', 'rug_b'])), u, self.y + 0.004, v, (0, 1) if along else (1, 0), r.normal(0, 0.06), k)
        if seats:
            u, v, f = seats[0]
            q = (u + f[0] * 0.95, v + f[1] * 0.95)
            b = Point(q).buffer(0.26)
            if self.free(b):
                self.take(b)
                self.put('tea_tray', q[0], self.y + 0.02, q[1], f, r.uniform(0, 6))
                self.loot(q[0], self.y + 0.05, q[1], f, 'floor', m.lev, m.kind)
                g = (q[0] + self.side(f)[0] * 0.5, q[1] + self.side(f)[1] * 0.5)
                if self.free(Point(g).buffer(0.14)):
                    self.put('gas_small', g[0], self.y, g[1], f, r.uniform(0, 6))
        if r.random() < 0.65:
            x = self.wall('buffet', front=0.62)
            if x:
                self.on(x, 'buffet', 0.98, m)
        if r.random() < 0.6:
            x = self.wall('table_small')
            if x:
                u, v, f = x
                self.put('tv', u, self.y + 0.53, v, f, r.normal(0, 0.15))
        for _ in range(int(r.integers(1, 4))):
            x = self.open(None, (0.5, 0.5, 0.2), put=False)
            if x:
                self.put('cushion', x[0], self.y + 0.01, x[1], x[2], 0, 1.0, self.weave, r.normal(0, 0.1), r.normal(0, 0.1))
        self.pictures(m, 2)

    def bed(self, m):
        r = self.r
        if r.random() < 0.55:
            # an iron bed, its head to a wall
            x = self.wall('bed_iron', (0.95, 2.05, 0.55), turn=0.03, tint=(0.8, 0.8, 0.8))
            if x and r.random() < 0.8:
                u, v, f = x
                self.put('matla', u, self.y + 0.455, v, self.side(f), 0.0, 1.0, tuple(np.array([0.62, 0.58, 0.50]) * r.uniform(0.6, 1.0)))
                # on the mattress, at the side one can stand on
                for sg in (1, -1):
                    s = np.array(self.side(f)) * sg
                    c = np.array([u, v]) + np.array(f) * 0.3
                    z = Point(c + s * 0.86).buffer(0.38)
                    if self.stand(z) and self.way(z.buffer(-0.379), (tuple((c + s * 0.86).tolist()),)):
                        self.take(z, False)
                        self.goals.append(tuple((c + s * 0.86).tolist()))
                        self.loot(*(c + s * 0.28)[:1], self.y + 0.665, (c + s * 0.28)[1], tuple(s), 'table', m.lev, m.kind)
                        break
        else:
            for _ in range(int(r.integers(1, 3))):
                x = self.wall('matla', gap=0.05, turn=0.12, tint=tuple(np.array(self.weave) * r.uniform(0.7, 1.1)), solid=False)
                if x and r.random() < 0.6:
                    self.put('cushion', x[0] + self.side(x[2])[0] * 0.6, self.y + 0.20, x[1] + self.side(x[2])[1] * 0.6, x[2], r.normal(0, 0.3), 1.0, (0.7, 0.66, 0.58))
        if r.random() < 0.80:
            x = self.wall('wardrobe', solid=True, turn=0.0, front=0.85)
            if x:
                self.cupboard(x, m)
        n = int(r.integers(1, 3))
        for _ in range(n):
            x = self.wall('trunk', gap=0.11, turn=0.03, front=0.70, tint=tuple(np.array([(0.55, 0.75, 1.0), (0.5, 0.9, 0.55), (1.0, 0.6, 0.45)][int(r.integers(3))])))
            if x:
                self.trunk(x, m)
        if r.random() < 0.5:
            x = self.wall('nightstand', front=0.62)
            if x:
                self.on(x, 'nightstand', 0.63, m)
        if r.random() < 0.35:
            x = self.wall('shelf_red', front=0.62)
            if x:
                self.on(x, 'shelf_red', 0.62, m)
        if r.random() < 0.4:
            self.open('chair_wood', (0.45, 0.96, 0.5), pitch=math.pi / 2, lift=0.26, solid=False) if r.random() < 0.5 else self.open('chair_wood', solid=False)
        self.pictures(m, 1)
        self.floor_spot(m)

    def cupboard(self, x, m):
        """A wardrobe: its doors are the game's own (they open), what lies in it is loot."""
        u, v, f = x
        self.h.doors.append(dict(kind='wardrobe', at=self.h.at(u, self.y, v), out=self.h.dir(*f), lev=m.lev))
        self.loot(u + self.side(f)[0] * 0.30 + f[0] * 0.12, self.y + 0.92, v + self.side(f)[1] * 0.30 + f[1] * 0.12, f, 'wardrobe', m.lev, m.kind)
        self.h.loot[-1]['holder'] = len(self.h.doors) - 1

    def trunk(self, x, m):
        u, v, f = x
        self.h.doors.append(dict(kind='trunk', at=self.h.at(u, self.y, v), out=self.h.dir(*f), lev=m.lev, tint=self.h.props[-1][4][:3]))
        self.loot(u + f[0] * 0.08, self.y + 0.23, v + f[1] * 0.08, f, 'trunk', m.lev, m.kind)
        self.h.loot[-1]['holder'] = len(self.h.doors) - 1

    def kitchen(self, m):
        r = self.r
        x = self.wall('counter', turn=0.0, front=0.65)
        if x:
            u, v, f = x
            s = self.side(f)
            self.put('pot', u - s[0] * 0.55, self.y + 0.89, v - s[1] * 0.55, f, r.uniform(0, 6), r.uniform(0.8, 1.1))
            self.on(x, 'counter', 0.90, m, -0.10)
            if r.random() < 0.7:
                self.put('gas_bottle', u - s[0] * 0.45, self.y, v - s[1] * 0.45, f, r.uniform(0, 6))
        for n, p in (('stove', 0.55), ('fridge', 0.6), ('cabinet_white', 0.6), ('rack_steel', 0.45)):
            if r.random() < p:
                x = self.wall(n, scale=0.1 if n == 'rack_steel' else 1.0, front=0.62)
                if x and n in ('cabinet_white', 'rack_steel'):
                    u, v, f = x
                    self.on(x, n, 1.17 if n == 'cabinet_white' else 0.98, m)
                    for k in range(int(r.integers(1, 4))):
                        s = self.side(f)
                        o = r.uniform(-0.4, 0.4)
                        self.put(str(r.choice(['kettle', 'pot', 'bottle', 'tin'])), u + s[0] * o, self.y + (1.17 if n == 'cabinet_white' else r.choice([0.55, 1.41])), v + s[1] * o, f, r.uniform(0, 6), 0.8)
        for n in ('bucket', 'basin', 'jerrycan_plastic', 'sack', 'kettle', 'crate_yellow', 'basin'):
            if r.random() < 0.62:
                c = {'bucket': (0.5, 0.6, 0.7), 'basin': [(0.12, 0.42, 0.24), (0.70, 0.16, 0.12), (0.12, 0.26, 0.55)][int(r.integers(3))]}.get(n, (1, 1, 1))
                self.wall(n, solid=False, turn=1.0, tint=c)
        self.floor_spot(m)

    def wash(self, m):
        r = self.r
        self.wall('toilet', solid=False, turn=0.0, gap=0.12)
        for n in ('bucket', 'kettle', 'basin', 'drum_blue_plastic'):
            if r.random() < 0.7:
                self.wall(n, solid=n.startswith('drum'), turn=1.0, tint=(0.30, 0.42, 0.62) if n == 'bucket' else (1, 1, 1))
        if r.random() < 0.5:
            self.floor_spot(m)

    def store(self, m):
        r = self.r
        for n, p in (('rack_steel', 0.8), ('shelf_white', 0.4), ('tool_chest', 0.55), ('crate_long', 0.4), ('drum_blue', 0.5), ('box_plastic', 0.5), ('desk_metal', 0.35)):
            if r.random() < p:
                x = self.wall(n, scale=0.1 if n == 'rack_steel' else 1.0, front=0.62)
                if x and n in ('rack_steel', 'shelf_white', 'desk_metal', 'tool_chest'):
                    self.on(x, n, {'rack_steel': 0.98, 'shelf_white': 0.96, 'desk_metal': 0.79, 'tool_chest': 0.43}[n], m)
        for n in ('crate_wood', 'cardboard', 'crate_red', 'sack', 'sack', 'cardboard', 'tyre', 'jerrycan_plastic', 'mat_roll'):
            if r.random() < 0.6:
                self.wall(n, solid=n == 'crate_wood', turn=0.4)
        self.floor_spot(m)

    def hall(self, m):
        r = self.r
        for n in ('plastic_chair', 'cardboard', 'mat_roll', 'pot_plant', 'broom', 'bucket'):
            if r.random() < 0.35:
                self.wall(n, solid=False, turn=0.5, tint=(0.4, 0.5, 0.6) if n == 'bucket' else (1, 1, 1))
        if r.random() < 0.5:
            self.floor_spot(m)
        self.pictures(m, 1)

    def patio(self, m):
        r = self.r
        for n in ('drum_blue_plastic', 'drum_blue', 'basin', 'bucket', 'plastic_chair', 'plastic_chair', 'pot_plant', 'pot_plant', 'crate_yellow', 'jerrycan_plastic', 'gas_bottle', 'tyre'):
            if r.random() < 0.55:
                self.wall(n, solid=n.startswith('drum'), turn=0.9)
        x = self.open(None, (3.1, 1.6, 0.1), put=False, solid=False)
        if x:
            self.put('rug_b', x[0], self.y + 0.004, x[1], x[2])
            self.put('tea_tray', x[0], self.y + 0.02, x[1], x[2])
        self.floor_spot(m)
        self.floor_spot(m)

    def floor_spot(self, m):
        x = self.wall(None, (0.40, 0.40, 0.2), put=False, gap=0.10, front=0.55)
        if x:
            self.loot(x[0], self.y + 0.01, x[1], x[2], 'floor', m.lev, m.kind)

    # --- on the walls, in the windows, from the ceiling, on the floor ------------------------------------------------
    def pictures(self, m, n):
        r = self.r
        for _ in range(n):
            if r.random() < 0.45:
                continue
            for _ in range(12):
                ax, c, inw, ws = self.sides[int(r.integers(4))]
                if not ws:
                    continue
                w, b = ws[int(r.integers(len(ws)))]
                if b[1] - b[0] < 1.4:
                    continue
                s, y = r.uniform(b[0] + 0.5, b[1] - 0.5), r.uniform(1.45, 1.85)
                q = box(s - 0.4, y - 0.55, s + 0.4, y + 0.55)
                if self.h.stand[w].intersection(q).area < 0.99 * q.area:
                    continue
                face = (0, inw) if ax == 'u' else (inw, 0)
                p = c + inw * 0.02
                u, v = (s, p) if ax == 'u' else (p, s)
                n_ = 'wall_clock' if r.random() < 0.35 else 'picture_frame'
                self.put(n_, u, self.y + y - (0.16 if n_ == 'wall_clock' else 0.42), v, face, 0.0, 1.0, (1, 1, 1), 0.0, r.normal(0, 0.10))
                break

    def windows(self, m):
        r = self.r
        for ax, c, inw, ws in self.sides:
            for w, b in ws:
                for q in w.holes:
                    if q['kind'] != 'window' or q.get('hit') or not (b[0] < q['s'] < b[1]) or q['h'] < 1.0 or r.random() > 0.40:
                        continue
                    face = (0, inw) if ax == 'u' else (inw, 0)
                    p = c + inw * 0.07
                    o = r.choice([-1, 1]) * q['w'] * 0.32
                    u, v = (q['s'] + o, p) if ax == 'u' else (p, q['s'] + o)
                    self.put('curtain', u, self.y + q['y'] + q['h'] + 0.16, v, face, 0.0, float(np.clip(q['w'] / 1.6, 0.6, 1.0)), tuple(np.array(getattr(self.h, 'cloths', CLOTHS)[int(r.integers(4))])), 0.0, r.normal(0, 0.03), 0.5)

    def above(self, m):
        r = self.r
        if m.open or self.h.slabs[m.lev + 1].is_empty:
            return
        u, v = (m.r[0] + m.r[2]) / 2, (m.r[1] + m.r[3]) / 2
        up = self.h.slabs[m.lev + 1].buffer(-0.25)
        if not up.contains(Point(u, v)):
            return
        y = self.y + 3.0
        if m.kind in ('salon', 'bed') and r.random() < 0.55:
            self.put('ceiling_fan', u, y - 0.52, v, (0, 1), r.uniform(0, 6), 1.0, (1, 1, 1), r.normal(0, 0.05), r.normal(0, 0.05))
        else:
            self.put('bulb_wire', u, y, v, (0, 1), r.uniform(0, 6))

    def litter(self, m):
        r = self.r
        n = int(m.area * (0.35 + 0.5 * self.h.dmg))
        for _ in range(n):
            u, v = r.uniform(m.r[0] + 0.15, m.r[2] - 0.15), r.uniform(m.r[1] + 0.15, m.r[3] - 0.15)
            if not self.floor.contains(Point(u, v)) or self.taken.contains(Point(u, v)) and r.random() < 0.7:
                continue
            k = str(r.choice(['stone_a', 'stone_b', 'stone_c', 'chunk_f', 'chunk_d', 'chunk_h', 'tin', 'bottle', 'cardboard', 'branch_a', 'branch_b', 'football'], p=[.13, .13, .13, .14, .08, .08, .09, .07, .06, .045, .04, .005]))
            lay = k in ('tin', 'bottle')
            s = r.uniform(0.25, 0.75) if k.startswith('chunk') else (r.uniform(0.7, 1.0))
            t = r.uniform(0.75, 1.0)
            self.put(k, u, self.y + (0.05 if lay else 0.0), v, (0, 1), r.uniform(0, 6), s, (t, t, t), math.pi / 2 if lay else 0.0, 0.0)

    def roof(self):
        """The water tank, the dish and the aerial on what is left of the roof."""
        h, r = self.h, self.r
        L = h.floors
        sl = h.slabs[L]
        if sl.is_empty:
            return
        ok = sl.buffer(-0.7)
        st = h._stair_box()
        if st is not None:
            ok = ok.difference(st.buffer(1.0))
        y = L * 3.20
        for n, p, k in (('water_tank', 0.75, 0.62), ('water_tank', 0.3, 0.62), ('dish', 0.7, 0.6), ('aerial', 0.5, 0.3), ('aircon_rusted', 0.4, 0.5), ('dish', 0.25, 0.6)):
            if r.random() > p or ok.is_empty:
                continue
            for _ in range(20):
                u, v = r.uniform(0.6, h.W - 0.6), r.uniform(0.6, h.D - 0.6)
                if ok.contains(Point(u, v).buffer(k * 0.6)):
                    tip = n in ('water_tank', 'dish', 'aerial') and r.random() < 0.3
                    d = h.dir(0, 1)
                    self.put(n, u, y + (0.45 if tip and n == 'water_tank' else 0.0), v, (0, 1), r.uniform(0, 6), 1.0, (1, 1, 1), (math.pi / 2 if n == 'water_tank' else 1.1) if tip else 0.0, 0.0, 1.0)
                    if n == 'water_tank' and not tip:
                        self.solid(u, y, v, (0, 1), (1.0, 1.0, 1.35))
                    ok = ok.difference(Point(u, v).buffer(k + 0.4))
                    break

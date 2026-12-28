"""What is left of Nouakchott: a square of the real town (OpenStreetMap's
streets and footprints, zeina_map.json) ruined, half under sand on the side
the wind comes from, half under water on the other, and nothing but dunes
round it.
Usage: python3 city.py [half=448] [seed=3] [only=x0,z0,x1,z1] [rays=64]
Writes game/shooter/ruins/city/: relief.bin (heights every 2 m), ground.png,
marsh.png, block_<i>_<j>.ruin (and .lod, how it looks from farther off) and
city.json. The street before the hotel stays as tools/zeina/plan.py laid it,
and plots.py leaves room for the buildings with land of their own."""
import glob
import json
import math
import multiprocessing
import os
import sys
import time

import cv2
import numpy as np
import shapely
import zstandard
from shapely.geometry import LineString, Point, Polygon, box
from shapely.strtree import STRtree

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.normpath(os.path.join(here, '../..'))
sys.path.insert(0, os.path.join(here, '../terrain'))
sys.path.append(os.path.join(here, '../town'))
import blocks
import light
import study
from bake_dunes import barchan_patch, fbm, profile, smax
from facade import WRECK
from furnish import Home
from house import WIND
from shape import Out, bar, noise2
from shell import Building, fence, mound
from villa import Fitted

ARG = dict(a.split('=', 1) for a in sys.argv[1:] if '=' in a)
HALF = float(ARG.get('half', 448))
SEED = int(ARG.get('seed', 3))
OUT = ARG.get('out', os.path.join(root, 'game/shooter/ruins/city'))
os.makedirs(OUT, exist_ok=True)
CORE = (-96.0, -62.0, 96.0, 34.0)                     # the dressed street and the forecourt: nothing changes there
CELL, SPAN = 2.0, 1024.0                              # the relief: a height every 2 m, to 1,024 m from the middle
N = int(2 * SPAN / CELL) + 1
BLOCK = 64.0
WATER = -0.45
rng = np.random.default_rng(SEED)
g = json.load(open(root + '/game/shooter/zeina_map.json'))
g = g.get('data', g)
os.makedirs(OUT, exist_ok=True)
xs = np.linspace(-SPAN, SPAN, N)
X, Z = np.meshgrid(xs, xs)
t0 = time.time()


def say(*a):
    print('%6.1f s ' % (time.time() - t0), *a, flush=True)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# --- the ground as it was -----------------------------------------------------------------------------------
old = np.array(g['heights'], float).reshape(65, 65)


def street_height(x, z):
    """The 16 m lattice of the map (tevragh_zeina.gd's own two triangles a square)."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    c, r = np.clip(x / 16 + 32, 0, 63.99999), np.clip(z / 16 + 32, 0, 63.99999)
    i, j = np.floor(r).astype(int), np.floor(c).astype(int)
    u, v = c - j, r - i
    return old[i, j] * (1 - np.maximum(u, v)) + old[i + 1, j + 1] * np.minimum(u, v) + np.where(u > v, old[i, np.minimum(j + 1, 64)], old[np.minimum(i + 1, 64), j]) * np.abs(u - v)


base = street_height(X, Z)
away = np.maximum(np.maximum(np.abs(X), np.abs(Z)) - 512, 0)
base = base * np.exp(-away / 60) + 0.9 * (1 - np.exp(-away / 60))
base = np.maximum(base, WATER + 0.16)
core = np.clip(1 - np.maximum(np.maximum(CORE[0] - X, X - CORE[2]), np.maximum(CORE[1] - Z, Z - CORE[3])) / 22.0, 0, 1)     # 1 inside, 0 from 22 m off
core = core * core * (3 - 2 * core)

# --- roads ---------------------------------------------------------------------------------------------------------
ROADS = [(int(r[0]), r[1], float(r[2]), LineString(r[3])) for r in g['roads'] if len(r[3]) > 1]
road_area = shapely.union_all([ln.buffer(w / 2) for _, _, w, ln in ROADS])
main_road = shapely.union_all([ln.buffer(w / 2 + 2) for _, k, w, ln in ROADS if k in ('secondary', 'primary', 'tertiary', 'trunk')])
square = box(-HALF, -HALF, HALF, HALF)
shapely.prepare(road_area)

# --- the footprints and what becomes of them ---------------------------------------------------------------------------
RAW = []
for id_, ring, lv in g['buildings']:
    p = Polygon(ring).buffer(0)
    if p.geom_type != 'Polygon' or p.area < 14:
        continue
    a = p.area
    fl = int(lv) if int(lv) >= 1 else (1 + abs(int(id_) * 17) % 3 if a > 150 else 1)
    if int(id_) in (453754197, 1010183915):
        fl = 4
    RAW.append(dict(id=int(id_), p=p.simplify(0.15), floors=fl, c=np.array(p.centroid.coords[0]), area=a))
tree = STRtree([b['p'] for b in RAW])


def dunes():
    """Sand over the old ground, metres: the erg outside, its front standing over the
    windward streets, sheets and tongues of sand further in."""
    say('dunes')
    e1, e2 = X + HALF, Z + HALF                                              # how far inside the two windward edges
    e = np.where((e1 > 0) & (e2 > 0), np.minimum(e1, e2), np.where((e1 <= 0) & (e2 <= 0), -np.hypot(e1, e2), np.minimum(e1, e2)))
    k = 14.0                                                                 # (the corner rounded)
    e = -k * np.logaddexp(-e1 / k, -e2 / k) if True else e
    along = np.where(e1 < e2, Z, X) + np.where(e1 < e2, 0, 4000)
    n1 = fbm(X, Z, 1 / 95.0, 31, 3)
    n2 = fbm(X, Z, 1 / 32.0, 32, 2)
    crest = 34 + 34 * n1 + 9 * n2
    Hf = np.clip(7.2 + 5.5 * fbm(X, Z, 1 / 150.0, 33, 2), 2.5, 13)
    lee = np.minimum(HALF - X, HALF - Z)
    tail = smooth(-20, 90, lee)                                              # the front dies out where it meets the leeward corner
    front = profile(e - crest, Hf * (0.35 + 0.65 * tail), math.radians(9.5), 0.5, 0.5)
    front = np.where(e < crest - 2 * Hf / math.tan(math.radians(9.5)), 0, front)
    S = np.maximum(front, 0)
    # the erg: rows of dunes across the wind, outside the square
    r = np.random.default_rng(SEED + 100)
    out = np.maximum(np.maximum(-HALF - X, X - HALF), np.maximum(-HALF - Z, Z - HALF))
    W2 = WIND / np.linalg.norm(WIND)
    PP = np.array([-W2[1], W2[0]])
    put, tries = [], 0
    while tries < 5200:
        tries += 1
        x, z = r.uniform(-SPAN - 60, SPAN + 60, 2)
        d = max(-HALF - x, x - HALF, -HALF - z, z - HALF)
        wind_side = x < -HALF + 10 or z < -HALF + 10
        if d < (75 if wind_side else 46):
            continue
        big = len(put) < 150
        H = float(np.clip(r.lognormal(math.log(9.5), 0.28), 6.0, 17.0)) if big else float(np.clip(r.lognormal(math.log(3.6), 0.35), 1.8, 7.0))
        W = H * r.uniform(5.4, 7.6)
        c = np.array([x, z])
        if any(((abs((c - o) @ W2)) / (1.15 * (q + W) / 2)) ** 2 + ((abs((c - o) @ PP)) / (0.85 * (q + W) / 2)) ** 2 < 1 for o, q in put):
            continue
        put.append((c, W))
        a = r.normal(0, 0.16)
        w = np.array([W2[0] * math.cos(a) - W2[1] * math.sin(a), W2[0] * math.sin(a) + W2[1] * math.cos(a)])
        kind = 'transverse' if r.random() < (0.72 if big else 0.3) else 'barchan'
        dn = dict(W=W * (r.uniform(1.6, 2.6) if kind == 'transverse' else 1.0), H=H, C=W * r.uniform(0.3, 0.9), p=r.uniform(0.5, 1.0), alpha=math.radians(r.uniform(7, 12)), kind=kind, wave=r.uniform(3, 9), wl=r.uniform(25, 45), ph=r.uniform(0, 6.3))
        R = dn['W'] * 2.6 + 20
        i0, i1 = np.clip(np.searchsorted(xs, [x - R, x + R]), 0, N)
        j0, j1 = np.clip(np.searchsorted(xs, [z - R, z + R]), 0, N)
        if i1 - i0 < 2 or j1 - j0 < 2:
            continue
        s = np.s_[j0:j1, i0:i1]
        dx, dz = X[s] - x, Z[s] - z
        new = barchan_patch(dn, dx * w[0] + dz * w[1], -dx * w[1] + dz * w[0])
        S[s] = smax(S[s], new, 0.02 + 0.8 * np.clip(np.minimum(S[s], new), 0, 1))              # (blended only where both are there)
    say(len(put), 'dunes outside')
    # sheets of sand running into the town from its windward side, and on the sill of the other
    inside = np.clip(e - crest, 0, None)
    veil = 0.55 + 0.45 * fbm(X * W2[0] * 0.35 + Z * W2[1] * 0.35 + (X * PP[0] + Z * PP[1]), Z * 0 + X * W2[0] * 0.2 + Z * W2[1] * 0.2, 1 / 26.0, 41, 3)
    S += 1.9 * np.exp(-inside / 85) * np.clip(veil, 0, 1.2) * smooth(26, -26, out)
    S += np.clip(0.10 + 0.34 * n1 + 0.22 * n2, 0, None) * smooth(HALF + 40, HALF - 60, np.maximum(np.abs(X), np.abs(Z))) * 0.8
    S += 0.9 * np.exp(-np.abs(np.minimum(out + 12, 0)) / 26) * (0.5 + 0.5 * n2) * smooth(-150, -90, out)
    S += smooth(-30, 60, out) * (0.35 + 0.5 * n2 + 0.25 * fbm(X, Z, 1 / 11.0, 44, 2) + 1.3 * np.clip(n1 + 0.2, 0, 1))
    return np.maximum(S, 0), e - crest, out


SAND, INNER, OUTSIDE = dunes()
road_px = np.zeros((N, N), np.uint8)
main_px = np.zeros((N, N), np.uint8)


def paint(img, geom, v=255):
    for p in (geom.geoms if hasattr(geom, 'geoms') else [geom]):
        if p.geom_type != 'Polygon':
            continue
        pts = [np.round((np.asarray(r.coords) + SPAN) / CELL * 16).astype(np.int32) for r in [p.exterior] + list(p.interiors)]
        cv2.fillPoly(img, pts, v, cv2.LINE_8, 4)


paint(road_px, road_area)
paint(main_px, main_road)
main_soft = cv2.GaussianBlur((main_px > 0).astype(np.float32), (0, 0), 1.6)
# the avenue stays open: only low tongues lie across it
open_ = smooth(8, 34, INNER) * smooth(6, -30, OUTSIDE)
lid = 0.10 + 0.50 * np.clip(fbm(X, Z, 1 / 18.0, 52, 2), 0, 1) ** 2 + 30.0 * (1 - open_)
SAND = SAND * (1 - main_soft) + np.minimum(SAND, lid) * main_soft
SAND *= 1 - core

# --- the marsh: the salt water that has come up on the sea's side ---------------------------------------------------------------
POOLS = [(150, 150, 74), (228, 128, 72), (290, 357, 86), (205, 262, 58), (345, 205, 48), (92, 232, 34), (395, 300, 45), (330, 60, 26), (190, -372, 62), (250, -300, 40), (-150, 232, 40), (-196, 262, 26), (372, -120, 48), (320, -170, 34)]
M = np.zeros_like(X)
for x, z, r_ in POOLS:
    M += np.exp(-1.15 * ((X - x) ** 2 + (Z - z) ** 2) / r_ ** 2)
M += 0.30 * fbm(X, Z, 1 / 34.0, 61, 3)
M *= (1 - core) * smooth(HALF + 10, HALF - 50, np.maximum(np.abs(X), np.abs(Z)))
MARSH = np.clip(M, 0, 1)
SAND *= 1 - 0.9 * smooth(0.22, 0.45, MARSH)


def strays():
    """Dunes that have broken away from the front and lie in the town: across a street, over a yard, against a ruin.
    None on the avenue, before the hotel or in the water."""
    r = np.random.default_rng(SEED + 140)
    W2 = WIND / np.linalg.norm(WIND)
    built = np.zeros((N, N), np.uint8)
    for b in RAW:
        paint(built, b['p'])
    thick = cv2.blur((built > 0).astype(np.float32), (11, 11))
    at = lambda A, x, z: float(A[min(max(int((z + SPAN) / CELL), 0), N - 1), min(max(int((x + SPAN) / CELL), 0), N - 1)])
    put = []
    for _ in range(6000):
        if len(put) >= 30:
            break
        x, z = r.uniform(-HALF + 45, HALF - 45, 2)
        H = r.uniform(3.0, 4.8) if len(put) < 9 else r.uniform(1.3, 2.6)
        W = H * r.uniform(6.2, 8.0)
        if at(INNER, x, z) < 55 or at(MARSH, x, z) > 0.12 or math.hypot(x, z) < 135 or CORE[0] - 40 < x < CORE[2] + 40 and CORE[1] - 40 < z < CORE[3] + 40:
            continue
        if main_road.distance(Point(x, z)) < W * 0.75 + 3 or at(thick, x, z) > (0.30 if H < 2.7 else 0.42) or any(math.hypot(x - a, z - b) < 52 + (W + w) / 2 for a, b, w in put):
            continue
        put.append((x, z, W))
        a = r.normal(0, 0.2)
        w = np.array([W2[0] * math.cos(a) - W2[1] * math.sin(a), W2[0] * math.sin(a) + W2[1] * math.cos(a)])
        dn = dict(W=W, H=H, C=W * r.uniform(0.4, 0.9), p=r.uniform(0.6, 1.0), alpha=math.radians(r.uniform(8, 12)), kind='barchan', wave=2.0, wl=30.0, ph=r.uniform(0, 6.3))
        R = W * 2.6 + 12
        i0, i1 = np.searchsorted(xs, [x - R, x + R])
        j0, j1 = np.searchsorted(xs, [z - R, z + R])
        s = np.s_[j0:j1, i0:i1]
        dx, dz = X[s] - x, Z[s] - z
        new = barchan_patch(dn, dx * w[0] + dz * w[1], -dx * w[1] + dz * w[0]) * (1 - core[s]) * (1 - main_soft[s])
        SAND[s] = smax(SAND[s], new, 0.02 + 0.5 * np.clip(np.minimum(SAND[s], new), 0, 1))
    say(len(put), 'dunes in the town')


strays()


def with_marsh(H):
    deep = WATER + 0.34 - 0.95 * smooth(0.30, 0.80, MARSH) + 0.10 * fbm(X, Z, 1 / 9.0, 62, 2)
    k = smooth(0.20, 0.40, MARSH)
    return H * (1 - k) + np.minimum(H, deep) * k


# the avenue crosses it on its bank
bank = main_soft * smooth(0.2, 0.4, MARSH)
MARSH = MARSH * (1 - 0.72 * main_soft)

# --- which houses can be walked into ---------------------------------------------------------------------------------------------------


def sample(A, x, z):
    c, r = np.clip((np.asarray(x) + SPAN) / CELL, 0, N - 1.0001), np.clip((np.asarray(z) + SPAN) / CELL, 0, N - 1.0001)
    i, j = np.floor(r).astype(int), np.floor(c).astype(int)
    u, v = c - j, r - i
    # (two triangles a cell, as the game's physics parts it: LastCity.height_at)
    return np.where(u + v < 1, A[i, j] * (1 - u - v) + A[i, j + 1] * u + A[i + 1, j] * v, A[i + 1, j + 1] * (u + v - 1) + A[i + 1, j] * (1 - u) + A[i, j + 1] * (1 - v))


def fit(p):
    """The footprint as a rectangle: corners in order, its share of the true area."""
    r = p.minimum_rotated_rectangle
    q = p.area / r.area
    c = np.asarray(shapely.geometry.polygon.orient(r, 1.0).exterior.coords)[:-1]
    m = c.mean(0)
    return m + (c - m) * math.sqrt(q), q


def facing(c):
    """The side of a footprint that looks on a road, and how near it is."""
    best = (1e9, 0)
    for i in range(len(c)):
        a, b = c[i], c[(i + 1) % len(c)]
        L = np.linalg.norm(b - a)
        if L < 3.5:
            continue
        d = (b - a) / L
        o = np.array([d[1], -d[0]])
        q = (a + b) / 2 + o * 1.5
        k = road_area.distance(Point(q)) - 0.05 * L
        if k < best[0]:
            best = (k, i)
    return best


prio = np.random.default_rng(SEED + 5)
cand = []
for i, b in enumerate(RAW):
    x, z = b['c']
    if max(abs(x), abs(z)) > HALF - 6 or b['area'] < 62 or b['area'] > 400:
        continue
    c, q = fit(b['p'])
    s = sorted([np.linalg.norm(c[1] - c[0]), np.linalg.norm(c[2] - c[1])])
    if q < 0.88 or s[0] < 7.4 or s[1] > 25:
        continue
    if CORE[0] < x < CORE[2] and CORE[1] < z < CORE[3]:
        continue
    sand = float(sample(SAND, x, z))
    if sand > 1.15 or float(sample(MARSH, x, z)) > 0.62:
        continue
    k, side = facing(c)
    if k > 16:
        continue
    near = math.hypot(x, z + 31)
    cand.append((prio.random() + 0.9 * min(near / 260, 1.6) + (0.3 if s[0] < 8.5 else 0), i, c, side, k))
cand.sort(key=lambda t: t[0])
homes = []
for w, i, c, side, k in cand:
    m = c.mean(0)
    near = math.hypot(m[0], m[1] + 31)
    if any(np.linalg.norm(m - h[1].mean(0)) < (19 if near < 190 else 30) for h in homes):
        continue
    homes.append((i, c, side))
    if len(homes) >= int(ARG.get('homes', 74)):
        break
is_home = {h[0] for h in homes}
say(len(cand), 'could be entered,', len(homes), 'can')


# --- their yards: before the house, beside it and behind it, as far as the neighbours, the street and the sand leave room ---------------------
def aside(x):
    """How far a turned place moves along z, by its new x (see "the right way round")."""
    x = np.asarray(x, float)
    return np.where(x < 0, 1.0, -1.0) * 3.6 * np.exp(-np.maximum(np.abs(x) - CORE[2], 0) / 90.0)


def wider(c, ext):
    """A house's corners, each side moved out by its share of the yard."""
    o = []
    for q in range(4):
        d = c[(q + 1) % 4] - c[q]
        o.append(np.array([d[1], -d[0]]) / np.linalg.norm(d))
    return np.array([c[q] + o[q] * ext[q] + o[q - 1] * ext[q - 1] for q in range(4)])


def yards():
    """What each house one can enter has of a yard, by the sides of its footprint; and which have shops instead."""
    import plots
    c = [(-np.asarray(q.outline.exterior.coords)[:, 0], np.asarray(q.outline.exterior.coords)) for q in plots.rooms()]
    land = shapely.union_all([box(*CORE).buffer(4.0)] + [Polygon(np.stack([x, q[:, 1] - aside(q[:, 0])], 1)).buffer(3.0) for x, q in c])      # (what brings its own land, as it lies before the turn)
    ext, shops, taken = {}, {}, {}
    for i, c, side in homes:
        r = np.random.default_rng(RAW[i]['id'] % 100003 + 5)
        W = float(np.linalg.norm(c[(side + 1) % 4] - c[side]))
        front = (c[side] + c[(side + 1) % 4]) / 2
        near = 0.6 if main_road.distance(Point(front)) < 11.0 else 0.12 if road_area.distance(Point(front)) < 7.0 else 0.0
        shops[i] = bool(W > 7.5 and r.random() < near)
        most = [0.0] * 4
        for q, a, b in ((0, 3.6, 6.6), (1, 2.0, 5.0), (2, 1.5, 4.0), (3, 1.5, 4.0)):          # before, right, behind, left
            most[(side + q) % 4] = r.uniform(a, b)
        e = [0.0] * 4
        me = Polygon(c)
        reach = me.buffer(12.0)
        others = [RAW[int(k)]['p'].buffer(0.75, join_style='mitre') for k in tree.query(reach) if int(k) != i] + [p.buffer(0.9, join_style='mitre') for k, p in taken.items() if p.intersects(reach)]
        others += [Polygon(h[1]).buffer(0.9, join_style='mitre') for h in homes if h[0] != i and Polygon(h[1]).intersects(reach)]
        others = shapely.union_all(others + [road_area.intersection(reach).buffer(0.9), land])
        hit = me.intersection(others).area
        ok = lambda p: p.intersection(others).area < hit + 0.02 and square.buffer(-7).contains(p) and all(float(sample(SAND, *v)) < 1.3 and float(sample(MARSH, *v)) < 0.7 for v in p.exterior.coords[:-1])
        for _ in range(0 if shops[i] else 24):
            for q in range(4):
                k = (side + q) % 4
                if e[k] + 0.3 <= most[k]:
                    t = list(e)
                    t[k] += 0.3
                    if ok(Polygon(wider(c, t))):
                        e = t
        if e[side] < 1.6:
            e = [0.0] * 4
        e = [v if v >= 0.7 else 0.0 for v in e]
        ext[i] = e
        taken[i] = Polygon(wider(c, e))
    return ext, shops


EXT, SHOPS = yards()
say(sum(max(e) > 0 for e in EXT.values()), 'have a yard,', sum(SHOPS.values()), 'have shops')

# --- pads: a house that can be entered has been kept clear by the wind itself ----------------------------------------------------------------
floor_of = {}
street = base.copy()
pad = np.zeros_like(X)
pad_y = np.zeros_like(X)
for i, c, side in homes:
    y = float(sample(base, c[:, 0], c[:, 1]).max()) + 0.22
    x, z = c.mean(0)
    wet = float(sample(MARSH, x, z))
    if wet > 0.34:
        y = WATER - 0.16                                   # its floor is under water
    floor_of[i] = y
    p = Polygon(wider(c, EXT[i]))
    R = 34
    i0, i1 = np.searchsorted(xs, [x - R, x + R])
    j0, j1 = np.searchsorted(xs, [z - R, z + R])
    s = np.s_[j0:j1, i0:i1]
    d = shapely.distance(p, shapely.points(X[s], Z[s]))
    k = 1 - smooth(2.6, 8.0, d) + (d < 1.5)                  # (its own ground before all, also where a neighbour's reaches as far)
    m = k > pad[s]
    pad[s] = np.where(m, k, pad[s])
    pad_y[s] = np.where(m, y - (0.21 if max(EXT[i]) > 0 else 0.17), pad_y[s])          # (a yard has its own floor, a hand's breadth lower than the house's)
pad = np.minimum(pad, 1.0)

# --- sand banked against what stands, behind it and before it ---------------------------------------------------------------------------------
occ = np.zeros((N, N), np.uint8)
for i, b in enumerate(RAW):
    if i not in is_home and max(abs(b['c'][0]), abs(b['c'][1])) < HALF + 20:
        paint(occ, b['p'])
occ = (occ > 0).astype(np.float32)
bankd = np.zeros_like(X, dtype=np.float32)
for k in range(1, 7):
    d = k * CELL
    T1 = np.float32([[1, 0, WIND[0] * d / CELL], [0, 1, WIND[1] * d / CELL]])
    T2 = np.float32([[1, 0, -WIND[0] * d / CELL], [0, 1, -WIND[1] * d / CELL]])
    bankd = np.maximum(bankd, cv2.warpAffine(occ, T1, (N, N)) * (0.95 * math.exp(-(d - 2) / 5.5)))      # the tail in its lee
    bankd = np.maximum(bankd, cv2.warpAffine(occ, T2, (N, N)) * (0.75 * math.exp(-(d - 2) / 3.2)))      # the ramp before it
bankd = cv2.GaussianBlur(np.maximum(bankd, occ * 0.8), (0, 0), 0.8)
supply = np.clip(0.30 + 1.1 * np.exp(-np.clip(INNER, 0, None) / 150) + 0.35 * fbm(X, Z, 1 / 60.0, 71, 2), 0.05, 1.5)
SAND += bankd * supply * (1 - core) * (1 - smooth(0.2, 0.4, MARSH)) * smooth(30, -4, OUTSIDE) * (1 - 0.75 * (road_px > 0))
H = with_marsh(base + SAND)
H = np.where(bank > 0.02, H * (1 - bank) + np.maximum(H, WATER + 0.10 + 0.10 * fbm(X, Z, 1 / 14.0, 63, 2)) * bank, H)
H = H * (1 - pad) + pad_y * pad
H = np.where(core > 0.999, street_height(X, Z), H)
SAND = np.maximum(H - np.maximum(base, WATER), 0) * (1 - core)
ground = lambda x, z: float(sample(H, x, z))
was = lambda x, z: float(sample(base, x, z))
say('relief', H.min().round(2), H.max().round(2), 'water share %.3f' % ((H < WATER) & (OUTSIDE < 0)).mean())

# --- the right way round ---------------------------------------------------------------------------------------------------------------
# The map's first version has east and west changed over: its x runs to the west-southwest, which with y up and z to the
# south-southeast is the view in a mirror. The hotel and the street before it were built and dressed on it, so they stay as
# they are; all the rest is turned here, x -> -x, sand and wind with it. The avenue's two ends come out 3.6 m beside the
# street's; everything near them is moved by that, less and less with the distance.
KEEP = box(*CORE)
own = [i for i, b in enumerate(RAW) if b['p'].intersects(KEEP)]


def turned(ring, whole=True):
    c = np.asarray(ring, float).copy()
    c[:, 0] *= -1
    c[:, 1] += aside(c[:, 0].mean()) if whole else aside(c[:, 0])
    return c


H, SAND, MARSH, INNER, OUTSIDE, base, core, main_soft = (A[:, ::-1].copy() for A in (H, SAND, MARSH, INNER, OUTSIDE, base, core, main_soft))
WIND[0] *= -1                                              # (house.py's own array: the sand in the rooms follows)
kept = shapely.union_all([RAW[i]['p'] for i in own]).union(KEEP).buffer(0.6)
gone_ = set()
for i, b in enumerate(RAW):
    if i in own:
        continue
    b['p'] = Polygon(turned(b['p'].exterior.coords))
    b['c'] = np.array(b['p'].centroid.coords[0])
    if b['p'].intersects(kept):                          # it would stand in the street, which has its own houses
        gone_.add(i)
        b['p'], b['c'] = shapely.affinity.translate(b['p'], 9000, 9000), b['c'] + 9000
new = []
for i, c, side in homes:
    if i in gone_:
        continue
    new.append((i, c, side) if i in own else (i, turned(c)[::-1], (2 - side) % 4))
    if i not in own:
        EXT[i] = [EXT[i][(2 - q) % 4] for q in range(4)]
homes = new
is_home = {h[0] for h in homes}
tree = STRtree([b['p'] for b in RAW])
was_ = ROADS
ROADS = []
for id_, k, w, ln in was_:
    for part in (LineString(turned(ln.segmentize(8.0).coords, False)).difference(KEEP), ln.intersection(KEEP)):
        for q in (part.geoms if hasattr(part, 'geoms') else [part]):
            if q.geom_type == 'LineString' and q.length > 1.0:
                ROADS.append((id_, k, w, q))
road_area = shapely.union_all([ln.buffer(w / 2) for _, _, w, ln in ROADS])
shapely.prepare(road_area)
g['walls'] = [turned(w, False).tolist() for w in g['walls']]
g['pitches'] = [[q[0], turned(q[1]).tolist()] + list(q[2:]) for q in g['pitches']]
road_px[:] = 0
paint(road_px, road_area)
say('turned the right way round:', len(own), 'houses of the street kept,', len(gone_), 'left out,', len(homes), 'can be entered')

if ARG.get('stop') == 'relief':
    gx, gz = np.gradient(H, axis=1) / CELL, np.gradient(H, axis=0) / CELL
    nrm = np.stack([-gx, np.ones_like(H), -gz], -1)
    nrm /= np.linalg.norm(nrm, axis=-1, keepdims=True)
    lit = np.clip(nrm @ light.SUN, 0, 1) / light.SUN[1]
    im = np.clip(np.array([110, 150, 185]) * (0.35 + 0.60 * lit[..., None]), 0, 255)
    im = np.where((road_px > 0)[..., None] & (SAND < 0.25)[..., None], im * [0.75, 0.68, 0.60], im)
    im = np.where((H < WATER)[..., None], np.array([120, 105, 60]) * (0.75 + 0.25 * lit[..., None]), im).astype(np.uint8).copy()
    for i, b in enumerate(RAW):
        if max(abs(b['c'][0]), abs(b['c'][1])) < HALF + 14:
            pts = np.round((np.asarray(b['p'].exterior.coords) + SPAN) / CELL * 16).astype(np.int32)
            cv2.polylines(im, [pts], True, (40, 40, 220) if i in is_home else (60, 60, 60), 1, cv2.LINE_AA, 4)
    cv2.imwrite('/tmp/loot/relief.png', im)
    cv2.imwrite('/tmp/loot/relief_mid.png', cv2.resize(im[250:775, 250:775], (1400, 1400), interpolation=cv2.INTER_CUBIC))
    sys.exit()

# --- the relief and the ground's marks -------------------------------------------------------------------------------------------------------------------
with open(OUT + '/relief.bin', 'wb') as f:
    f.write(zstandard.ZstdCompressor(level=19).compress(blocks.even(H, 256).tobytes()))
S2 = 2048                                                 # the inner 1,024 m, half a metre a pixel
far = cv2.imread(root + '/game/shooter/zeina/far_mask.png')
gx, gz = np.meshgrid((np.arange(S2) + 0.5) / 2 - 512, (np.arange(S2) + 0.5) / 2 - 512)
inside = np.minimum(CORE[2] - np.abs(gx), np.minimum(gz - CORE[1], CORE[3] - gz))
in_street = smooth(0.0, 6.0, inside)                      # (as the shader takes over to the street's own mask)
turned_far = cv2.remap(far, ((512 - gx) * 2 - 0.5).astype(np.float32), ((gz - aside(gx) + 512) * 2 - 0.5).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
far = (far * in_street[..., None] + turned_far * (1 - in_street[..., None])).astype(np.uint8)
# the two side streets of the dressed part end at its edge: under sand
for x, z in ((-52.3, 34.0), (-53.4, -62.0), (52.3, 34.0), (53.4, -62.0)):
    far[:, :, 1] = np.maximum(far[:, :, 1], np.clip(1.6 - np.hypot(gx - x, (gz - z) * 0.8) / 9.0, 0, 1) * 255)
sand = np.clip(sample(SAND, gx, gz) / 0.55, 0, 1)
near = far[:, :, 1].astype(np.float32) / 255
in_core = sample(core, gx, gz)
green = np.clip(np.maximum(near * (0.55 + 0.45 * in_core), sand), 0, 1)
cv2.imwrite(OUT + '/ground.png', np.dstack([far[:, :, 0], (green * 255).astype(np.uint8), far[:, :, 2]]), [cv2.IMWRITE_PNG_COMPRESSION, 9])
cv2.imwrite(OUT + '/marsh.png', (np.clip(cv2.resize(MARSH[256:769, 256:769].astype(np.float32), (1024, 1024), interpolation=cv2.INTER_CUBIC), 0, 1) * 255).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
if ARG.get('stop') == 'ground':
    sys.exit()

# --- the buildings ----------------------------------------------------------------------------------------------------------------------------------
cells = {}


def cell(x, z):
    k = (int(math.floor((x + 512) / BLOCK)), int(math.floor((z + 512) / BLOCK)))
    if k not in cells:
        cells[k] = dict(out=Out(), props=[], doors=[], loot=[], homes=[])
    return cells[k]


only = [float(v) for v in ARG['only'].split(',')] if 'only' in ARG else None


def wanted(x, z):
    return only is None or (only[0] <= x <= only[2] and only[1] <= z <= only[3])


def beside(i):
    """Is this place taken by another building than number i?"""
    def f(x, z):
        q = Point(x, z)
        return any(int(k) != i and RAW[int(k)]['p'].distance(q) < 0.25 for k in tree.query(q.buffer(0.3)))
    return f


class Ruin(Fitted):
    """A house of the town one can enter; its trees are the town's own (streets.py)."""
    trees = False


main_way = shapely.union_all([ln for _, k, w, ln in ROADS if k in ('secondary', 'primary', 'tertiary', 'trunk')])
YARDS = {i: Polygon(wider(c, EXT[i])) for i, c, side in homes}
CITY = dict(half=HALF, water=WATER, cell=CELL, span=SPAN, block=BLOCK, blocks=[], houses=[], posts=[], cars=[], trees=[], credit=g['credit'])
stats = {}
for i, c, side in homes:
    b = RAW[i]
    x, z = c.mean(0)
    if not wanted(x, z):
        continue
    a, e, f = c[side], c[(side + 1) % 4], c[(side + 2) % 4]
    W, D = float(np.linalg.norm(e - a)), float(np.linalg.norm(f - e))
    U, V = (e - a) / W, (f - e) / D                              # along the front, and into the house
    k = cell(x, z)
    near = beside(i)
    wet = float(sample(MARSH, x, z))
    damp = 0.0 if wet < 0.16 else min(0.5, (WATER + 0.42 + 0.35 * wet - floor_of[i]) / 3.0)
    dm = float(np.clip(0.38 + 0.4 * noise2(x / 60, z / 60, SEED) + prio.normal(0, 0.12), 0.22, 0.95))
    sd = float(np.clip(0.16 + 0.75 * math.exp(-max(float(sample(INNER, x, z)), 0) / 120) + 0.10 * prio.random(), 0.1, 0.8))
    if wet > 0.3:
        sd = 0.05
    seed = abs(b['id']) % 100003 + SEED
    yard = [EXT[i][(side + q) % 4] for q in (3, 0, 1, 2)]         # to the left, before, to the right, behind
    main = main_way.distance(Point((a + e) / 2)) < 16.0
    b['wear'] = study.wear(seed, min(b['floors'], 3), W * D, main, 0, SHOPS[i], yard[1])
    h = Ruin(a, U, V, W, D, min(b['floors'], 3), seed, 'ruin', b['wear'], floor_of[i], yard, SHOPS[i], lambda p, q, near=near: not near(p, q), dm, sd, damp, dm < 0.62)
    Home(h)
    stats['yard'] = stats.get('yard', 0) + (yard[1] > 0)
    stats['wreck'] = stats.get('wreck', 0) + (dm >= WRECK)
    no = h.no = len(CITY['houses'])
    k['homes'].append(h)
    n0 = len(k['doors'])
    for d in h.doors:
        k['doors'].append({q: (np.round(v, 3).tolist() if isinstance(v, np.ndarray) else (float(v) if isinstance(v, np.floating) else v)) for q, v in d.items()} | {'house': no})
    for l in h.loot:
        if 'holder' in l:
            l['holder'] += n0
        k['loot'].append(l | {'house': no})
    k['out'].merge(h.out)
    k['props'] += h.props
    ent = min((d for d in h.doors if d['kind'] == 'street'), key=lambda d: d['at'][1])
    CITY['houses'].append(dict(at=[round(float(x), 1), round(floor_of[i], 2), round(float(z), 1)], size=[round(W, 1), round(D, 1)], yaw=round(math.atan2(-V[0], -V[1]), 3), floors=h.floors, door=np.round(ent['at'], 2).tolist(), block=[int((x + 512) // BLOCK), int((z + 512) // BLOCK)],
                               rooms=[[m.kind, m.lev, np.round(h.at((m.r[0] + m.r[2]) / 2, m.lev * 3.2, (m.r[1] + m.r[3]) / 2), 2).tolist()] for m in h.rooms if m.kind != 'stair']))
    stats['house'] = stats.get('house', 0) + 1
say('houses drawn')
r = np.random.default_rng(SEED + 9)
standing = []
for i, b in enumerate(RAW):
    if i in is_home:
        standing.append(b['p'])
        continue
    x, z = b['c']
    if max(abs(x), abs(z)) > HALF + 14 or not wanted(x, z):
        continue
    if b['p'].intersects(box(-32, -10, 32, 27)):
        continue
    top = float(sample(base, x, z)) + b['floors'] * 3.2 + 0.7
    if float(sample(H, x, z)) > top - 0.5 and b['area'] < 500:
        continue                                                     # the dune has it
    deep = float(sample(SAND, x, z))
    wet = float(sample(MARSH, x, z))
    q = r.random()
    if b['area'] > 700:
        kind = 'shell'
    elif deep > 2.0:
        kind = 'shell'
    else:
        kind = 'shell' if q < 0.40 else ('shut' if q < 0.70 else 'fallen')
    if b['area'] < 40 and kind == 'shell':
        kind = 'shut' if q < 0.2 else 'fallen'
    c = np.asarray(shapely.geometry.polygon.orient(b['p'], 1.0).exterior.coords)[:-1]
    k = cell(x, z)
    dm = float(np.clip(0.52 + 0.35 * noise2(x / 60, z / 60, SEED) + r.normal(0, 0.1), 0.35, 0.95))
    damp = 0.0 if wet < 0.16 else min(0.5, (WATER + 0.42 + 0.35 * wet - was(x, z)) / 3.0)
    seed = abs(b['id']) % 100003 + SEED
    b['wear'] = study.wear(seed, b['floors'], b['area'], main_way.distance(b['p']) < 14.0, 0)
    Building(k['out'], k['props'], b['p'], b['floors'], seed, ground, kind, dm, max(damp, 0.0), facing(c)[1], beside(i), was, b['wear'])
    stats[kind] = stats.get(kind, 0) + 1
    standing.append(b['p'])
    # something may lie in the open ruins too
    if kind == 'shell' and deep < 0.8 and wet < 0.3:
        floor_ = b['p'].buffer(-1.3)
        for _ in range(12 if r.random() < 0.55 and not floor_.is_empty else 0):
            x0, z0, x1, z1 = floor_.bounds
            u, v = r.uniform(x0, x1), r.uniform(z0, z1)
            if not floor_.contains(Point(u, v)) or any(p[0].startswith('heap_') and math.hypot(p[1][0] - u, p[1][2] - v) < p[3][0] * 0.95 for p in k['props']):
                continue
            cell(u, v)['loot'].append(dict(at=[round(u, 3), round(float(ground(u, v)) + 0.02, 3), round(v, 3)], out=[0.0, 1.0], h=0.02, where='floor', room='ruin', house=-1))
            break
say('buildings', stats)
import streets                                              # noqa: E402

streets.lay(globals())

# --- the rooms' light, block by block, and everything written down ------------------------------------------------------------------------------------


def near_ground(x0, z0, x1, z1, step=4.0):
    """The ground round a block, for the light."""
    a = np.arange(x0 - 60, x1 + 60.1, step)
    b = np.arange(z0 - 60, z1 + 60.1, step)
    gx, gz = np.meshgrid(a, b)
    y = np.maximum(sample(H, gx, gz), WATER)
    P = np.stack([gx, y, gz], -1)
    q = np.stack([P[:-1, :-1], P[:-1, 1:], P[1:, 1:], P[:-1, :-1], P[1:, 1:], P[1:, :-1]], 2)
    return q.reshape(-1, 3, 3)


for f in glob.glob(OUT + '/block_*.ruin'):
    if only is None:
        os.remove(f)
RAYS = int(ARG.get('rays', 64))


def finish(key):
    """One block: its rooms' light, then its file."""
    i, j = key
    k = cells[key]
    o = k['out']
    atlas = sheet = None
    rooms = []
    if o.charts:
        x0, z0 = i * BLOCK - 512, j * BLOCK - 512
        extra = [near_ground(x0, z0, x0 + BLOCK, z0 + BLOCK)]
        for a in (-1, 0, 1):                               # the neighbours' walls take light away too
            for b in (-1, 0, 1):
                q = cells.get((i + a, j + b))
                if (a or b) and q and 'Wall' in q['out'].surf:
                    w = q['out'].arrays('Wall')
                    t = w['P'][w['T']]
                    c = t.mean(1)
                    extra.append(t[(np.abs(c[:, 0] - x0 - BLOCK / 2) < BLOCK * 0.8) & (np.abs(c[:, 2] - z0 - BLOCK / 2) < BLOCK * 0.8)])
        atlas, sheet, tr = light.bake(o, np.concatenate(extra), RAYS)
        light.lamps(tr, [p for p in k['props'] if len(p[4]) < 4 or p[4][3] == 0.3])
        if k['doors']:
            dl = [['door', [d['at'][0], d['at'][1] + 0.7, d['at'][2]], 0, 1, [1, 1, 1], 0, 0] for d in k['doors']]
            light.lamps(tr, dl)
            for d, q in zip(k['doors'], dl):
                d['light'] = q[4][3]
        # the light a man has on him in each room (RoomLight)
        for h in k['homes']:
            for m in h.rooms:
                u0, v0, u1, v1 = m.r
                pts = [h.at(u0 + (u1 - u0) * a, m.lev * 3.2 + b, v0 + (v1 - v0) * c) for a, c, b in ((0.5, 0.5, 0.75), (0.25, 0.3, 0.6), (0.75, 0.3, 0.9), (0.3, 0.75, 0.9), (0.75, 0.7, 0.6))]
                ps = [['lamp', [float(x) for x in p], 0, 1, [1, 1, 1], 0, 0] for p in pts]
                light.lamps(tr, ps)
                c = h.at((u0 + u1) / 2, m.lev * 3.2, (v0 + v1) / 2)
                d = h.dir(0, 1)
                rooms.append(dict(at=[round(float(x), 2) for x in c], size=[round(u1 - u0, 2), round(v1 - v0, 2)], yaw=round(math.atan2(d[0], d[2]), 3), light=round(float(np.mean([q[4][3] for q in ps])), 3), kind=m.kind, lev=m.lev, house=h.no, open=bool(m.open)))
    size = blocks.write(os.path.join(OUT, 'block_%d_%d.ruin' % key), o, {'props': k['props'], 'doors': k['doors'], 'loot': k['loot'], 'rooms': rooms, 'flights': [f for h in k['homes'] for f in getattr(h, 'flights', [])]}, atlas, sheet)
    n = sum(len(t) for s in o.surf.values() for t in s['T'])
    lo = min((np.concatenate(s['P'])[:, 1].min() for s in o.surf.values()), default=0)
    hi = max((np.concatenate(s['P'])[:, 1].max() for s in o.surf.values()), default=1)
    return [i, j, n, round(float(lo), 1), round(float(hi), 1)], size


todo = sorted((k for k in cells if cells[k]['out'].surf or cells[k]['props']), key=lambda k: -len(cells[k]['out'].charts))
with multiprocessing.get_context('fork').Pool(int(ARG.get('jobs', 2))) as pool:
    done = pool.map(finish, todo, chunksize=1)
CITY['blocks'] = sorted(d[0] for d in done)
say(len(done), 'blocks', '%.1f MB' % (sum(d[1] for d in done) / 1e6), sum(d[0][2] for d in done) // 1000, 'k triangles')

CITY['turned'] = dict(street=list(CORE), by=3.6, over=90.0)
json.dump(CITY, open(OUT + '/city.json', 'w'), separators=(',', ':'))
say({f: '%.1f MB' % (os.path.getsize(OUT + '/' + f) / 1e6) for f in ('relief.bin', 'ground.png', 'marsh.png', 'city.json')})

if only is None:
    # the town's real buildings bring their own land: their plots are left free; and what everything looks like from afar
    import lods
    import plots
    plots.make_room(OUT, OUT, plots.rooms())
    lods.make(OUT, int(ARG.get('jobs', 2)))
    say('plots and distances')

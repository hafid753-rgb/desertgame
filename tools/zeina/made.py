"""The street's own pieces, built with kit.py: broken concrete, blocks, kerbs,
sandbags, lamps, water tanks, dishes, the houses' windows, doors and
balconies, the container shop, the market stalls, the khaima, the water cart.
Usage: python3 made.py [folder with the CC0 clones, to pack the materials too]"""
import glob, math, os, sys
import numpy as np
from scipy.spatial import ConvexHull
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here)
import kit
from kit import Mesh, Book, rot
OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
kit.TILE.update(concrete=2.6, broken=1.1, block=1.9, wood=1.7, planks=1.7, green=1.5, blue=1.9, rust=1.4, white=1.6, iron=1.7, redtin=1.8, container=2.0, sack=0.42, check=0.85, check2=0.8, canvas=1.2, carpet=1.6, plaster=2.4, plain=1.0, glass=1.0, rubber=0.7)
B = Book(); rng = np.random.default_rng(5)


def hull(m, mat, pts, C=(1, 1, 1)):
    h = ConvexHull(pts); return m.flat(mat, pts, h.simplices, C)


# --- broken concrete -------------------------------------------------------------------
def slab(name, size, thick, bars):
    m = Mesh(name); k = rng.integers(5, 8); a = np.sort(rng.uniform(0, 2 * math.pi, k)); r = rng.uniform(0.62, 1.0, k) * size; top = np.stack([np.cos(a) * r, np.full(k, thick / 2), np.sin(a) * r * rng.uniform(0.6, 0.9)], 1)
    ring = []                                    # the broken edge: jagged between the corners
    for i in range(k):
        p, q = top[i], top[(i + 1) % k]
        for t in np.linspace(0, 1, 5)[:-1]:
            ring.append(p + (q - p) * t + rng.normal(0, 0.028, 3) * [1, 0, 1])
    ring = np.array(ring); n = len(ring); low = ring * [1, -1, 1] + rng.normal(0, 0.03, (n, 3)) * [1, 0.2, 1]; mid = ring * [1, 0, 1] * (1 + rng.uniform(-0.05, 0.10, (n, 1))) + rng.normal(0, 0.02, (n, 3))
    c1, c2 = np.array([[0, thick / 2, 0]]), np.array([[0, -thick / 2, 0]])
    m.flat('concrete', np.vstack([ring, c1]), [[i, (i + 1) % n, n] for i in range(n)], out=(0, 0, 0)); m.flat('concrete', np.vstack([low, c2]), [[i, (i + 1) % n, n] for i in range(n)], out=(0, 0, 0))
    for x, y in ((ring, mid), (mid, low)):
        m.flat('broken', np.vstack([x, y]), [t for i in range(n) for t in ([i, (i + 1) % n, n + (i + 1) % n], [i, n + (i + 1) % n, n + i])], out=(0, 0, 0))
    for _ in range(bars):
        a = rng.uniform(0, 6.28); p = np.array([math.cos(a), 0, math.sin(a)]) * size * 0.62; d = p / np.linalg.norm(p); q = [p, p + d * 0.22 + rng.normal(0, 0.03, 3)]
        for _ in range(3):
            q.append(q[-1] + d * 0.12 + rng.normal(0, 0.06, 3) + [0, -0.03, 0])
        m.tube('rust', q, 0.007, 5)
    B.put(m)


def lump(name, s):
    m = Mesh(name); p = rng.normal(0, 1, (16, 3)); p /= np.linalg.norm(p, axis=1, keepdims=True); p *= rng.uniform(0.75, 1.0, (16, 1)) * s; hull(m, 'broken', p); B.put(m)


slab('chunk_a', 0.62, 0.17, 4); slab('chunk_b', 0.48, 0.15, 3)
lump('chunk_c', [0.30, 0.19, 0.24]); lump('chunk_d', [0.22, 0.16, 0.20]); lump('chunk_e', [0.26, 0.13, 0.18]); lump('chunk_f', [0.17, 0.12, 0.13])


def block(name, broken):
    """The hollow cement block every wall in town is made of, 40 x 20 x 15 cm."""
    m = Mesh(name); L, H, W, t = 0.40, 0.20, 0.15, 0.028; k = 2 if broken else 3; x1 = L if not broken else 0.27
    for z in (-W / 2 + t / 2, W / 2 - t / 2):
        m.box('broken', (x1 / 2 - L / 2, H / 2, z), (x1, H, t), 0.004, yaw=0.0)
    for i in range(k + 1 if not broken else k):
        m.box('broken', (-L / 2 + t / 2 + i * (L - t) / 3, H / 2, 0), (t, H - 0.002, W - 0.01), 0.003)
    B.put(m)


block('chunk_g', False); block('chunk_h', True)
m = Mesh('rebar')
for i in range(9):
    a = rng.uniform(-0.9, 0.9); p = np.array([rng.normal(0, 0.12), 0, rng.normal(0, 0.12)]); d = np.array([math.sin(a), 0.9, math.cos(a) * rng.choice([-1, 1]) * 0.6]); q = [p]
    for k in range(7):
        q.append(q[-1] + d * 0.16); d = d + rng.normal(0, 0.22, 3) + [0, -0.16, 0]
    m.tube('rust', q, 0.008, 5)
B.put(m)

# --- kerb, manhole frame, sandbags ----------------------------------------------------------
m = Mesh('kerb'); y0, y1 = -0.06, 0.145
prof = [(-0.075, y0), (-0.075, y1 - 0.012), (-0.063, y1), (0.040, y1), (0.066, y1 - 0.028), (0.078, y0)]      # z: + is the road's side
for i in range(len(prof) - 1):
    (z, y), (z2, y2) = prof[i], prof[i + 1]; n = np.array([0, z2 - z, -(y2 - y)]) * [1, 1, 1]
    n = np.array([0, abs(z2 - z) if y > 0.05 and y2 > 0.05 else 0.0, (y - y2)]) if i > 1 else np.array([0, (y2 > 0.13) * (z2 - z), -(y2 - y)])
    m.add('kerb', [[-0.535, y, z], [0.535, y, z], [0.535, y2, z2], [-0.535, y2, z2]], [n] * 4, [[0, 1, 2], [0, 2, 3]])
for s in (-1, 1):
    m.add('kerb', [[s * 0.535, y, z] for z, y in prof], [[s, 0, 0]] * len(prof), [[0, i, i + 1] for i in range(1, len(prof) - 1)])
B.put(m)

m = Mesh('sandbags')


def bag(m, c, L=0.62, H=0.17, W=0.36, yaw=0.0, col=(1, 1, 1)):
    G = np.zeros((7, 15, 3)); R = rot(yaw + rng.normal(0, 0.05), rng.normal(0, 0.03), rng.normal(0, 0.04)); sag = rng.uniform(0.85, 1.1); f = rng.uniform(0, 6)
    for i, v in enumerate(np.linspace(-1, 1, 7)):
        for j, t in enumerate(np.linspace(0, 2 * math.pi, 15)):
            e = (1 - abs(v) ** 3.2) ** 0.45 if abs(v) < 1 else 0.10; cy, sy = math.sin(t), math.cos(t); y = math.copysign(abs(cy) ** 0.72, cy) * H * 0.5 * e * sag; z = math.copysign(abs(sy) ** 0.62, sy) * W * 0.5 * (0.55 + 0.45 * e)
            y += 0.006 * math.sin(v * 9 + t * 3 + f); G[i, j] = np.array([v * L * 0.5, y, z]) @ R.T + c
    m.sheet('sack', G, col)


for r in range(5):
    n = 6 - (1 if r % 2 else 0) - (1 if r > 3 else 0)
    for i in range(n):
        for d in (0, 1):
            if r > 3 and d:
                continue
            bag(m, (-1.55 + (r % 2) * 0.30 + i * 0.61 + rng.normal(0, 0.012) + (0.3 if r > 3 else 0), 0.085 + r * 0.152, -0.17 + d * 0.34 + rng.normal(0, 0.012)), col=np.array([1.0, 0.95, 0.86]) * rng.uniform(0.72, 1.05))
B.put(m)

# --- lamps, tanks, dishes, aerials -----------------------------------------------------------------
m = Mesh('lamp'); m.box('steel', (0, 0.02, 0), (0.42, 0.04, 0.42), 0.006)
for x in (-0.15, 0.15):
    for z in (-0.15, 0.15):
        m.rod('steel', (x, 0.03, z), (x, 0.09, z), 0.016, sides=6)
m.rod('steel', (0, 0.04, 0), (0, 1.1, 0), 0.105, 0.105, 10); m.rod('steel', (0, 1.1, 0), (0, 1.16, 0), 0.105, 0.085, 10, False); m.box('steel', (0, 0.72, 0.10), (0.12, 0.34, 0.02), 0.006)
m.rod('steel', (0, 1.16, 0), (0, 8.1, 0), 0.085, 0.048, 10); arm = [(0, 8.0, 0), (0, 8.5, 0.10), (0, 8.80, 0.42), (0, 8.92, 0.95), (0, 8.98, 1.55)]; m.tube('steel', arm, 0.034, 8)
m.at((0, 9.0, 1.85), pitch=-0.10); m.box('steel', (0, 0.02, 0), (0.26, 0.085, 0.66), 0.03, C=(1.25, 1.25, 1.22)); m.box('steel', (0, 0.0, -0.36), (0.12, 0.09, 0.16), 0.02); m.box('lampglass', (0, -0.030, 0.05), (0.19, 0.02, 0.46), 0.006); m.at(); B.put(m)

m = Mesh('water_tank'); p = [(0.0, 0.0), (0.54, 0.0), (0.56, 0.03)]
for i in range(6):
    y = 0.10 + i * 0.17; p += [(0.56, y), (0.585, y + 0.03), (0.585, y + 0.08), (0.56, y + 0.11)]
p += [(0.56, 1.14), (0.50, 1.24), (0.30, 1.33), (0.235, 1.34), (0.235, 1.41), (0.21, 1.43), (0.0, 1.44)]
m.lathe('tank', p, (0, 0.24, 0), 22); m.box('block', (0, 0.10, 0), (1.25, 0.20, 1.25), 0.01); m.tube('tank', [(0.56, 0.36, 0.1), (0.72, 0.36, 0.1), (0.74, 0.33, 0.1), (0.74, 0.02, 0.1), (0.9, 0.0, 0.1), (1.7, 0.0, 0.12)], 0.02, 6, C=(1.6, 1.6, 1.6)); B.put(m)

m = Mesh('dish'); G = np.zeros((7, 21, 3))
for i, r in enumerate(np.linspace(0, 0.45, 7)):
    for j, t in enumerate(np.linspace(0, 2 * math.pi, 21)):
        G[i, j] = (r * math.cos(t), r * math.sin(t) * 1.08, r * r * 0.62)
m.at((0, 0.95, 0), pitch=-0.62); m.sheet('white', G, both=True); m.tube('steel', [(0, -0.46, 0.13), (0, -0.30, 0.42), (0, -0.05, 0.60)], 0.011, 5); m.rod('steel', (0, -0.05, 0.56), (0, 0.02, 0.66), 0.03, sides=8, C=(1.5, 1.5, 1.5)); m.at(); m.rod('steel', (0, 0, -0.12), (0, 0.98, -0.12), 0.022, sides=8); m.rod('steel', (0, 0.93, -0.12), (0, 0.95, -0.01), 0.03, sides=6)
for a in (0.4, 2.5, 4.6):
    m.rod('steel', (math.cos(a) * 0.34, 0.0, -0.12 + math.sin(a) * 0.34), (0, 0.42, -0.12), 0.012, sides=5)
B.put(m)
m = Mesh('aerial'); m.rod('steel', (0, 0, 0), (0, 2.6, 0), 0.018, sides=6); m.rod('steel', (-0.55, 2.45, 0), (0.55, 2.45, 0), 0.011, sides=5)
for i in range(8):
    m.rod('steel', (-0.52 + i * 0.148, 2.45, -0.30 + i * 0.022), (-0.52 + i * 0.148, 2.45, 0.30 - i * 0.022), 0.006, sides=4)
B.put(m)

# --- the houses' openings: they stand proud of the wall, their glass at its face ---------------------------------
def surround(m, w, h, t=0.11, d=0.07, sill=True, C=(1, 1, 1)):
    for x in (-w / 2 - t / 2, w / 2 + t / 2):
        m.box('trim', (x, h / 2, d / 2), (t, h, d), 0.012, C)
    m.box('trim', (0, h + t / 2, d / 2), (w + 2 * t, t, d), 0.012, C)
    if sill:
        m.box('trim', (0, -0.035, d * 0.95), (w + 2 * t + 0.10, 0.07, d * 1.9), 0.014, C)


def pane(m, x, y, w, h, z, f=0.045, C=(1, 1, 1)):
    for sx in (-1, 1):
        m.box('alu', (x + sx * (w / 2 - f / 2), y + h / 2, z), (f, h, 0.03), 0.004, C)
    for yy in (y + f / 2, y + h - f / 2):
        m.box('alu', (x, yy, z), (w - 2 * f, f, 0.03), 0.004, C)
    m.add('glass', [[x - w / 2 + f, y + f, z], [x + w / 2 - f, y + f, z], [x + w / 2 - f, y + h - f, z], [x - w / 2 + f, y + h - f, z]], [[0, 0, 1]] * 4, [[0, 1, 2], [0, 2, 3]], [[0, 1], [1, 1], [1, 0], [0, 0]])


m = Mesh('window_slide'); surround(m, 1.2, 1.35); pane(m, -0.29, 0.0, 0.62, 1.35, 0.018); pane(m, 0.29, 0.0, 0.62, 1.35, 0.042); B.put(m)
m = Mesh('window_wide'); surround(m, 1.9, 1.35); pane(m, -0.62, 0.0, 0.66, 1.35, 0.018); pane(m, 0.0, 0.0, 0.66, 1.35, 0.042); pane(m, 0.62, 0.0, 0.66, 1.35, 0.018); B.put(m)
m = Mesh('window_grille'); surround(m, 1.2, 1.35); pane(m, -0.29, 0.0, 0.62, 1.35, 0.014); pane(m, 0.29, 0.0, 0.62, 1.35, 0.022)
for i in range(9):
    m.rod('irongrey', (-0.56 + i * 0.14, 0.01, 0.085), (-0.56 + i * 0.14, 1.34, 0.085), 0.0075, sides=5, caps=False)
for y in (0.12, 0.46, 0.90, 1.24):
    m.box('irongrey', (0, y, 0.085), (1.2, 0.022, 0.008))
for i in range(4):
    x = -0.42 + i * 0.28
    m.tube('irongrey', [(x + 0.11 * math.cos(t), 0.68 + 0.17 * math.sin(t), 0.092) for t in np.linspace(0, 2 * math.pi, 9)], 0.006, 4)
B.put(m)
m = Mesh('window_shut'); surround(m, 1.2, 1.35)
for s in (-1, 1):
    x = s * 0.30; m.box('shutter', (x, 0.675, 0.045), (0.585, 1.33, 0.026), 0.004, C=(0.86, 0.86, 0.86))
    for a in (x - 0.265, x + 0.265):
        m.box('shutter', (a, 0.675, 0.065), (0.055, 1.33, 0.02), 0.004)
    for y in (0.03, 0.675, 1.32):
        m.box('shutter', (x, y, 0.065), (0.50, 0.06, 0.02), 0.004)
    for i in range(20):
        y = 0.095 + i * 0.0275 + (0.085 if i > 9 else 0) + (i > 9) * 0.0; m.box('shutter', (x, 0.085 + i * 0.0615 + (0.0 if i < 10 else 0.0), 0.064), (0.47, 0.044, 0.006), 0.0, pitch=-0.6)
B.put(m)
m = Mesh('window_arch'); w, h, t, d = 1.1, 1.05, 0.13, 0.08
for x in (-w / 2 - t / 2, w / 2 + t / 2):
    m.box('trim', (x, h / 2, d / 2), (t, h, d), 0.012)
N = 18; r0, r1 = w / 2, w / 2 + t
A = [(math.cos(a), math.sin(a)) for a in np.linspace(0, math.pi, N + 1)]; y = lambda s: h + s * 1.12
for i in range(N):
    (c, s), (c2, s2) = A[i], A[i + 1]; f = [[c * r0, y(s * r0), d], [c * r1, y(s * r1), d], [c2 * r1, y(s2 * r1), d], [c2 * r0, y(s2 * r0), d]]
    m.add('trim', f, [[0, 0, 1]] * 4, [[0, 1, 2], [0, 2, 3]]); m.add('trim', [f[1], [*f[1][:2], 0], [*f[2][:2], 0], f[2]], [[c, s, 0], [c, s, 0], [c2, s2, 0], [c2, s2, 0]], [[0, 1, 2], [0, 2, 3]]); m.add('trim', [f[0], [*f[0][:2], 0], [*f[3][:2], 0], f[3]], [[-c, -s, 0], [-c, -s, 0], [-c2, -s2, 0], [-c2, -s2, 0]], [[0, 1, 2], [0, 2, 3]])
m.add('glass', [[c * r0, y(s * r0), 0.012] for c, s in A] + [[0, h, 0.012]], [[0, 0, 1]] * (N + 2), [[i, i + 1, N + 1] for i in range(N)], [[0.5 + c * 0.5, 0.45 - s * 0.45] for c, s in A] + [[0.5, 0.45]])
m.add('glass', [[-w / 2, 0, 0.012], [w / 2, 0, 0.012], [w / 2, h, 0.012], [-w / 2, h, 0.012]], [[0, 0, 1]] * 4, [[0, 1, 2], [0, 2, 3]], [[0, 1], [1, 1], [1, 0.45], [0, 0.45]])
m.box('alu', (0, h / 2, 0.03), (0.05, h, 0.03), 0.004); m.box('alu', (0, h, 0.03), (w, 0.05, 0.03), 0.004); m.box('trim', (0, -0.035, 0.075), (w + 2 * t + 0.1, 0.07, 0.15), 0.014); B.put(m)
m = Mesh('door_steel'); surround(m, 1.7, 2.45, 0.14, 0.09, False)
for s in (-1, 1):
    x = s * 0.425; m.box('shutter', (x, 1.225, 0.035), (0.84, 2.42, 0.03), 0.004, C=(0.9, 0.9, 0.9))
    for a, b_, c, e in ((0.0, 0.10, 0.80, 0.05), (0.0, 1.05, 0.80, 0.05), (0.0, 1.22, 0.80, 0.05), (0.0, 2.35, 0.80, 0.07), (-0.385, 1.225, 0.05, 2.42), (0.385, 1.225, 0.05, 2.42), (0, 0.575, 0.03, 0.95)):
        m.box('shutter', (x + a, b_, 0.058), (c, e, 0.018), 0.004)
    for i in range(6):
        m.rod('irongrey', (x - 0.32 + i * 0.128, 1.27, 0.062), (x - 0.32 + i * 0.128, 2.31, 0.062), 0.008, sides=5, caps=False)
    m.box('irongrey', (x - s * 0.33, 1.13, 0.075), (0.035, 0.16, 0.03), 0.006)
B.put(m)
m = Mesh('balcony'); m.box('trim', (0, -0.09, 0.55), (2.7, 0.18, 1.1), 0.02)
for x in np.linspace(-1.31, 1.31, 22):
    m.rod('irongrey', (x, 0.0, 1.06), (x, 0.95, 1.06), 0.009, sides=5, caps=False)
for z in np.linspace(0.12, 0.98, 7):
    for x in (-1.31, 1.31):
        m.rod('irongrey', (x, 0.0, z), (x, 0.95, z), 0.009, sides=5, caps=False)
for q in ((0, 1.06, 2.66, 0.04), ):
    m.box('irongrey', (0, 0.97, 1.06), (2.68, 0.045, 0.05), 0.008); m.box('irongrey', (0, 0.10, 1.06), (2.62, 0.03, 0.03), 0.004)
    for x in (-1.31, 1.31):
        m.box('irongrey', (x, 0.97, 0.55), (0.05, 0.045, 1.04), 0.008); m.box('irongrey', (x, 0.10, 0.55), (0.03, 0.03, 1.0), 0.004)
B.put(m)

# the same openings for beyond 80 m: a frame and a pane; and a parapet's cap, a shop's board
for n, w, h in (('window_slide', 1.2, 1.35), ('window_wide', 1.9, 1.35), ('window_grille', 1.2, 1.35), ('window_shut', 1.2, 1.35), ('window_arch', 1.1, 1.62), ('door_steel', 1.7, 2.45)):
    m = Mesh(n + '_far'); t, d = 0.12, 0.07; mat = 'glass' if n not in ('window_shut', 'door_steel') else 'shutter'
    o, i = [(-w / 2 - t, -0.07), (w / 2 + t, -0.07), (w / 2 + t, h + t), (-w / 2 - t, h + t)], [(-w / 2, 0), (w / 2, 0), (w / 2, h), (-w / 2, h)]
    for k in range(4):
        a, b_, c, e = o[k], o[(k + 1) % 4], i[(k + 1) % 4], i[k]; m.add('trim', [[*a, d], [*b_, d], [*c, d], [*e, d]], [[0, 0, 1]] * 4, [[0, 1, 2], [0, 2, 3]]); nn = [[0, -1, 0], [1, 0, 0], [0, 1, 0], [-1, 0, 0]][k]; m.add('trim', [[*a, d], [*b_, d], [*b_, 0], [*a, 0]], [nn] * 4, [[0, 1, 2], [0, 2, 3]])
    m.add(mat, [[*p, 0.02] for p in i], [[0, 0, 1]] * 4, [[0, 1, 2], [0, 2, 3]], [[0, 1], [1, 1], [1, 0], [0, 0]], (1, 1, 1)); B.put(m)
m = Mesh('cap'); m.box('trim', (0, 0.03, 0), (1.0, 0.08, 0.24), 0.0); B.put(m)
m = Mesh('shop_sign'); m.box('signboard', (0, 0, 0.02), (2.3, 0.66, 0.05), 0.008); B.put(m)

# --- the container shop: "Épicerie", its long side open under a flap ----------------------------------------------
m = Mesh('container'); L, H, W = 6.06, 2.59, 2.44


def corrugated(m, a, b, y0, y1, out, depth=0.036, pitch=0.28, C=(1, 1, 1), mat='container'):
    a, b, out = np.array(a, float), np.array(b, float), np.array(out, float); n = int(round(np.linalg.norm(b - a) / pitch)); d = (b - a) / n; P, N, T, U = [], [], [], []; s = 0.0; last = None
    for i in range(n):
        for f, o in ((0.0, 0.0), (0.25, 0.0), (0.5, -1.0), (0.75, -1.0)) + (((1.0, 0.0),) if i == n - 1 else ()):
            p = a + d * (i + f) + out * depth * o; last = p if last is None else last; s += np.linalg.norm(p - last); last = p; P += [p + [0, y0, 0], p + [0, y1, 0]]; U += [[s / 2.0, -y0 / 2.0], [s / 2.0, -y1 / 2.0]]
    P = np.array(P); k = len(P) // 2 - 1; Q, NN, UU = [], [], []
    for i in range(k):
        q = P[[2 * i, 2 * i + 1, 2 * i + 3, 2 * i + 2]]; fn = np.cross(q[1] - q[0], q[2] - q[0]); fn *= np.sign(fn @ out) or 1; b_ = len(Q); Q += list(q); NN += [fn] * 4; UU += [U[2 * i], U[2 * i + 1], U[2 * i + 3], U[2 * i + 2]]; T += [[b_, b_ + 1, b_ + 2], [b_, b_ + 2, b_ + 3]]
    m.add(mat, Q, NN, T, UU, C)


g = (0.60, 0.80, 0.62)
corrugated(m, (-L / 2 + 0.08, 0, -W / 2), (L / 2 - 0.08, 0, -W / 2), 0.16, H - 0.1, (0, 0, -1), C=g)
for s in (-1, 1):
    corrugated(m, (s * L / 2, 0, -W / 2 + 0.08), (s * L / 2, 0, W / 2 - 0.08), 0.16, H - 0.1, (s, 0, 0), C=g)
corrugated(m, (-L / 2 + 0.08, 0, W / 2), (-1.55, 0, W / 2), 0.16, H - 0.1, (0, 0, 1), C=g); corrugated(m, (1.95, 0, W / 2), (L / 2 - 0.08, 0, W / 2), 0.16, H - 0.1, (0, 0, 1), C=g)
corrugated(m, (-1.55, 0, W / 2), (1.95, 0, W / 2), 0.16, 0.98, (0, 0, 1), C=g); corrugated(m, (-1.55, 0, W / 2), (1.95, 0, W / 2), 2.22, H - 0.1, (0, 0, 1), C=g)
for x in (-L / 2 + 0.08, L / 2 - 0.08):
    for z in (-W / 2 + 0.08, W / 2 - 0.08):
        m.box('container', (x, H / 2, z), (0.16, H, 0.16), 0.012, C=g)
for y in (0.08, H - 0.06):
    for z in (-W / 2 + 0.06, W / 2 - 0.06):
        m.box('container', (0, y, z), (L - 0.3, 0.14, 0.12), 0.01, C=g)
    for x in (-L / 2 + 0.06, L / 2 - 0.06):
        m.box('container', (x, y, 0), (0.12, 0.14, W - 0.3), 0.01, C=g)
m.box('container', (0, H - 0.02, 0), (L - 0.1, 0.03, W - 0.1), C=(0.55, 0.72, 0.56)); m.box('planks', (0, 0.17, 0), (L - 0.2, 0.03, W - 0.2)); m.box('plain', (0, 1.3, -W / 2 + 0.075), (L - 0.2, 2.2, 0.02), C=(0.30, 0.36, 0.33)); m.box('plain', (-1.75, 1.3, 0), (0.03, 2.2, W - 0.2), C=(0.33, 0.38, 0.35)); m.box('plain', (2.2, 1.3, 0), (0.03, 2.2, W - 0.2), C=(0.33, 0.38, 0.35))
m.box('planks', (0.2, 1.01, W / 2 + 0.10), (3.6, 0.045, 0.52), 0.006)                                     # the counter
for y in (0.75, 1.15, 1.55, 1.95):
    m.box('planks', (0.2, y, -W / 2 + 0.25), (3.8, 0.03, 0.34), 0.004)
cols = [(0.78, 0.16, 0.12), (0.92, 0.72, 0.16), (0.16, 0.42, 0.66), (0.88, 0.86, 0.80), (0.20, 0.50, 0.24), (0.88, 0.45, 0.14), (0.55, 0.20, 0.40)]
for y in (0.765, 1.165, 1.565, 1.965):                                                                    # tins, packets, milk powder, tea
    x = -1.55
    while x < 1.95:
        w = rng.uniform(0.07, 0.16); h = rng.uniform(0.12, 0.27); c = cols[rng.integers(len(cols))]
        if rng.random() < 0.80:
            for k in range(rng.integers(1, 4)):
                if rng.random() < 0.5:
                    m.rod('plain', (x + w / 2, y, -W / 2 + 0.34 - k * 0.1), (x + w / 2, y + h * 0.8, -W / 2 + 0.34 - k * 0.1), w * 0.45, sides=9, C=c)
                else:
                    m.box('plain', (x + w / 2, y + h / 2, -W / 2 + 0.33 - k * 0.1), (w * 0.9, h, 0.075), 0.004, C=c, yaw=rng.normal(0, 0.12))
        x += w + rng.uniform(0.0, 0.06)
fl = [(-1.6, 2.24, W / 2 + 0.02), (2.0, 2.24, W / 2 + 0.02)]                                                # the flap, propped open
m.at((0.2, 2.24, W / 2 + 0.03), pitch=-0.16); corrugated(m, (-1.75, 0, 0), (1.75, 0, 0), 0, 0.01, (0, 0, 1)); m.box('iron', (0, 0.01, 0.62), (3.6, 0.025, 1.24), 0.004); m.at()
for x in (-1.45, 1.85):
    m.rod('steel', (x, 1.05, W / 2 + 0.25), (x, 2.40, W / 2 + 1.12), 0.012, sides=6)
m.box('signboard', (0.2, H + 0.30, W / 2 - 0.05), (3.9, 0.62, 0.05), 0.008, C=(0.93, 0.90, 0.80)); m.box('steel', (-1.4, H + 0.1, W / 2 - 0.1), (0.04, 0.5, 0.04)); m.box('steel', (1.8, H + 0.1, W / 2 - 0.1), (0.04, 0.5, 0.04))
B.put(m)


# --- market stalls ---------------------------------------------------------------------------------------------------
def stall(name, cloth, C, w=3.0, d=2.2):
    m = Mesh(name); r = np.random.default_rng(len(name) * 7); posts = [(-w / 2, -d / 2, 2.35), (w / 2, -d / 2, 2.30), (w / 2, d / 2, 2.05), (-w / 2, d / 2, 2.12)]
    for x, z, h in posts:
        q = [(x + r.normal(0, 0.012), y, z + r.normal(0, 0.012)) for y in np.linspace(-0.1, h + 0.06, 5)]; m.tube('bark', q, [0.034, 0.033, 0.031, 0.030, 0.026], 7)
    for a, b_ in ((0, 1), (1, 2), (2, 3), (3, 0)):
        (x, z, h), (x2, z2, h2) = posts[a], posts[b_]; m.rod('bark', (x, h - 0.03, z), (x2, h2 - 0.03, z2), 0.022, 0.020, 6)
    G = np.zeros((13, 17, 3))
    for i, v in enumerate(np.linspace(-0.12, 1.16, 13)):
        for j, u in enumerate(np.linspace(-0.08, 1.08, 17)):
            uu, vv = min(max(u, 0), 1), min(max(v, 0), 1); h = (2.35 * (1 - uu) + 2.30 * uu) * (1 - vv) + (2.12 * (1 - uu) + 2.05 * uu) * vv
            sag = 0.22 * math.sin(math.pi * uu) * math.sin(math.pi * vv) + 0.02 * math.sin(u * 17 + v * 5) * math.sin(math.pi * uu); over = max(-v, 0) + max(v - 1, 0) * 1.0; ov2 = max(-u, 0) + max(u - 1, 0)
            G[i, j] = (-w / 2 + uu * w + (u - uu) * w * 0.35, h - sag - over * d * 0.95 - ov2 * w * 0.9 + 0.012, -d / 2 + vv * d + (v - vv) * d * 0.45)
    m.sheet(cloth, G, C, both=True)
    m.box('planks', (0, 0.78, 0.15), (w - 0.5, 0.035, 1.05), 0.005)
    for x in (-w / 2 + 0.4, w / 2 - 0.4):
        for z in (-0.3, 0.6):
            m.box('planks', (x, 0.38, z), (0.06, 0.78, 0.06), 0.004)
    m.sheet('sack', np.array([[(x, 0.80 + 0.004 * math.sin(x * 21), z) for x in np.linspace(-w / 2 + 0.28, w / 2 - 0.28, 9)] for z in (-0.36, 0.1, 0.66)] + [[(x, 0.52 + 0.03 * math.sin(x * 9), 0.70 + 0.015 * math.sin(x * 14)) for x in np.linspace(-w / 2 + 0.28, w / 2 - 0.28, 9)]]), (0.95, 0.85, 0.7), both=True)
    # heaps in bowls: tomatoes, onions, dates, millet, mint
    for i, (c, k, s) in enumerate([((0.62, 0.10, 0.05), 26, 0.036), ((0.66, 0.42, 0.22), 22, 0.036), ((0.24, 0.11, 0.05), 40, 0.018), ((0.80, 0.66, 0.36), 0, 0), ((0.16, 0.30, 0.10), 30, 0.022), ((0.80, 0.48, 0.10), 20, 0.040)]):
        x, z = -w / 2 + 0.55 + (i % 3) * (w - 1.1) / 2, -0.12 + (i // 3) * 0.52; m.lathe('plain', [(0.10, 0.0), (0.20, 0.07), (0.215, 0.075), (0.195, 0.068), (0.09, 0.012), (0, 0.012)], (x, 0.80, z), 16, C=[(0.75, 0.75, 0.72), (0.22, 0.42, 0.62), (0.70, 0.20, 0.16)][i % 3])
        if k == 0:
            m.lathe('plain', [(0.185, 0.0), (0.12, 0.06), (0.05, 0.10), (0, 0.112)], (x, 0.86, z), 14, C=c); continue
        for _ in range(k):
            a, q = r.uniform(0, 6.28), math.sqrt(r.random()) * 0.15; y = 0.86 + (0.15 - q) * 0.55 * r.uniform(0.6, 1.0); hull(m, 'plain', (lambda v: v / np.linalg.norm(v, axis=1, keepdims=True) * s * r.uniform(0.85, 1.15))(r.normal(0, 1, (9, 3))) + [x + math.cos(a) * q, y, z + math.sin(a) * q], C=np.array(c) * r.uniform(0.8, 1.2))
    B.put(m)


stall('stall', 'check', (1.0, 0.97, 0.90)); stall('stall_b', 'canvas', (0.86, 0.40, 0.16), 2.7, 2.0)

# --- the khaima: the wide low tent, white cotton out, patchwork in ------------------------------------------------------------
m = Mesh('khaima'); w, d, top = 7.2, 5.4, 2.75; nu, nv = 33, 25; G = np.zeros((nv, nu, 3)); CO = np.zeros((nv, nu, 3))
for i, v in enumerate(np.linspace(-1, 1, nv)):
    for j, u in enumerate(np.linspace(-1, 1, nu)):
        r = (abs(u) ** 2.1 + abs(v) ** 2.1) ** (1 / 2.1); e = 1.02 + 0.06 * math.cos(u * math.pi * 3) * abs(v) ** 6 + 0.06 * math.cos(v * math.pi * 2) * abs(u) ** 6
        h = e + (top - e) * max(0.0, 1 - r) ** 1.35; h -= 0.030 * math.sin((u * 5 + 1) * math.pi) ** 2 * (1 - min(r, 1)) * 2
        if r > 1:
            h -= (r - 1) * 1.6
        G[i, j] = (u * w / 2, max(h, 0.35), v * d / 2); band = 0.86 if (j // 2) % 2 else 1.0; CO[i, j] = np.array([0.93, 0.89, 0.80]) * band
m.sheet('canvas', G, CO, both=False)
P = G - [0, 0.012, 0]; pal = [(0.62, 0.13, 0.10), (0.12, 0.26, 0.34), (0.80, 0.56, 0.16), (0.16, 0.34, 0.20), (0.88, 0.82, 0.70), (0.38, 0.12, 0.20)]
for i in range(nv - 1):                                          # its lining, sewn from squares
    for j in range(nu - 1):
        ring = max(abs(i - (nv - 1) / 2) / ((nv - 1) / 2), abs(j - (nu - 1) / 2) / ((nu - 1) / 2)); c = pal[(int(ring * 7) + (i + j) % 2 * 2 + (3 if (i * j) % 7 == 0 else 0)) % 6]; q = P[[i, i, i + 1, i + 1], [j, j + 1, j + 1, j]]; m.add('canvas', q, [[0, -1, 0]] * 4, [[0, 1, 2], [0, 2, 3]], None, c)
for x in (-0.55, 0.55):
    m.rod('bark', (x, 0, 0), (x * 0.25, top - 0.03, 0), 0.045, 0.035, 8)
m.box('planks', (0, top - 0.03, 0), (0.7, 0.07, 0.10), 0.02)
for sx in (-1, 0, 1):
    for sz in (-1, 0, 1):
        if sx or sz:
            a = np.array([sx * w / 2 * (1.0 if sx and not sz else 0.86), 0.98, sz * d / 2 * (1.0 if sz and not sx else 0.86)]); o = np.array([sx, 0, sz]) / max(np.hypot(sx, sz), 1)
            m.tube('rope', [a, a + o * 0.9 + [0, -0.48, 0], a + o * 1.75 + [0, -0.98, 0]], 0.008, 4); m.rod('bark', a + o * 1.75 + [0, -0.86, 0] + o * 0.05, a + o * 1.68 + [0, -1.08, 0], 0.022, sides=5)
            if sx and sz:
                m.rod('bark', (a[0] * 0.98, 0, a[2] * 0.98), (a[0], 1.0, a[2]), 0.028, sides=6)
m.sheet('carpet', np.array([[(x, 0.015 + 0.008 * math.sin(x * 4 + z * 3), z) for x in np.linspace(-2.5, 2.5, 9)] for z in np.linspace(-1.7, 1.7, 7)]), (1.6, 0.62, 0.45)); m.sheet('check', np.array([[(x, 0.028 + 0.008 * math.sin(x * 5 + z * 2), z) for x in np.linspace(-0.4, 2.0, 7)] for z in np.linspace(-1.2, 0.4, 5)]), (1.0, 0.78, 0.62))
for x, z, y, c in ((-1.9, -1.2, 0.2, pal[0]), (-1.5, -1.35, -0.3, pal[2]), (2.0, -1.2, 0.5, pal[1]), (-2.1, 0.4, 1.4, pal[5])):
    bag(m, (x, 0.11, z), 0.62, 0.20, 0.36, y, c)
m.box('plain', (0.5, 0.05, 0.1), (0.46, 0.02, 0.34), 0.006, C=(0.62, 0.62, 0.60)); m.lathe('plain', [(0.0, 0), (0.065, 0.0), (0.078, 0.05), (0.055, 0.10), (0.022, 0.115), (0.022, 0.135), (0.0, 0.15)], (0.45, 0.06, 0.12), 14, C=(0.16, 0.34, 0.50))
m.tube('plain', [(0.52, 0.09, 0.12), (0.565, 0.12, 0.12), (0.585, 0.15, 0.12)], [0.013, 0.010, 0.007], 6, C=(0.16, 0.34, 0.50))
for i in range(3):
    m.lathe('plain', [(0.017, 0.0), (0.022, 0.055), (0.020, 0.055), (0.015, 0.006), (0, 0.006)], (0.60 + i * 0.05, 0.06, 0.02 + (i % 2) * 0.05), 9, C=(0.75, 0.80, 0.78))
B.put(m)

# --- the water cart: a donkey's, two blue drums ----------------------------------------------------------------------------------
m = Mesh('cart'); m.at((0, 0, 0), roll=0.085)
for i in range(7):
    m.box('planks', (0, 0.71, -0.48 + i * 0.16), (2.05, 0.032, 0.148), 0.004, C=np.ones(3) * rng.uniform(0.75, 1.15))
for z in (-0.40, 0.40):
    m.box('rust', (0.0, 0.655, z), (2.0, 0.07, 0.05), 0.004); m.tube('rust', [(0.95, 0.66, z), (1.7, 0.60, z * 0.92), (2.75, 0.62, z * 0.80), (2.95, 0.64, z * 0.78)], 0.024, 7)
m.rod('rust', (-0.15, 0.32, -0.72), (-0.15, 0.32, 0.72), 0.028, sides=8)
for z in (-0.36, 0.36):
    m.box('rust', (-0.15, 0.48, z), (0.30, 0.32, 0.03), 0.004)
m.box('rust', (-1.0, 0.86, 0), (0.03, 0.30, 1.05), 0.004); m.box('rust', (1.0, 0.86, 0), (0.03, 0.30, 1.05), 0.004); m.at(); B.put(m)

m = Mesh('kiosk'); w, d, h = 2.1, 1.6, 2.35; c = (1, 1, 1)
for s in (-1, 1):
    m.box('blue', (s * w / 2, h / 2, 0), (0.03, h, d), 0.004)
m.box('blue', (0, h / 2, -d / 2), (w, h, 0.03), 0.004); m.box('blue', (0, 0.48, d / 2), (w, 0.96, 0.03), 0.004); m.box('blue', (0, h - 0.17, d / 2), (w, 0.34, 0.03), 0.004); m.box('blue', (0, h + 0.03, 0.18), (w + 0.35, 0.05, d + 0.7), 0.01); m.box('planks', (0, 0.98, d / 2 + 0.12), (w, 0.04, 0.36), 0.005); m.box('plain', (0, 1.3, -d / 2 + 0.03), (w - 0.1, 1.9, 0.02), C=(0.25, 0.27, 0.26)); m.box('blue', (0, 0.05, 0), (w, 0.10, d), 0.01)
for x in np.linspace(-w / 2 + 0.05, w / 2 - 0.05, 4):
    m.box('steel', (x, 1.45, d / 2), (0.035, 1.0, 0.035))
B.put(m)
B.save(os.path.join(OUT, 'made.glb'))

if len(sys.argv) > 1:
    import cv2
    S = sys.argv[1]; T = OUT + '/tex/'
    src = {'wood': 'textures-wood*/weathered_planks', 'planks': 'textures-wood*/wood_planks_grey', 'green': 'textures-metal/green_metal_rust', 'blue': 'textures-metal/blue_metal_plate', 'rust': 'textures-metal/rust_coarse_01', 'white': 'textures-metal/rusty_metal_02', 'iron': 'textures-metal/corrugated_iron', 'redtin': 'textures-metal/rusty_painted_metal',
           'container': 'textures-metal/container_side', 'sack': 'textures-textiles*/hessian_230', 'check': 'textures-textiles*/fabric_pattern_05', 'check2': 'textures-textiles*/fabric_pattern_07', 'carpet': 'textures-textiles*/dirty_carpet', 'canvas': 'textures-textiles*/caban', 'block': 'textures-brick*/ribbed_block_wall', 'palm_trunk': 'textures-wood*/palm_tree_bark'}
    for k, p in src.items():
        d = glob.glob(S + '/polyhaven-' + p + '/1k'); assert d, p; d = d[0]
        f = (glob.glob(d + '/*diff*1k.jpg') + glob.glob(d + '/*col*1k.jpg'))[0]; n = glob.glob(d + '/*nor_gl*1k.jpg')[0]; a = glob.glob(d + '/*arm*1k.jpg')
        im = cv2.imread(f).astype(np.float32)
        if k in ('container', 'canvas'):                         # tinted by the piece: only light and dark are kept
            g_ = im.mean(2, keepdims=True); im = np.repeat(np.clip(g_ / g_.mean() * 205, 0, 255), 3, 2)
        z = 1024 if k in ('planks', 'blue', 'green', 'white', 'container', 'block') else 512
        r_ = lambda x: cv2.resize(x, (z, z), interpolation=cv2.INTER_AREA)
        pre = T + ('' if k == 'palm_trunk' else 'm_') + k
        cv2.imwrite(pre + '_diff.jpg', r_(im).astype(np.uint8), [cv2.IMWRITE_JPEG_QUALITY, 88]); cv2.imwrite(pre + '_nor.jpg', r_(cv2.imread(n)), [cv2.IMWRITE_JPEG_QUALITY, 90])
        if a and k in ('green', 'blue', 'rust', 'white', 'iron', 'redtin', 'container'):
            cv2.imwrite(pre + '_arm.jpg', r_(cv2.imread(a[0])), [cv2.IMWRITE_JPEG_QUALITY, 86])
    print('materials packed')

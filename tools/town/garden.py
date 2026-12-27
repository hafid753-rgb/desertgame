"""What stands in a hotel's grounds, light to draw: fan palms, bougainvillea,
shrubs, agaves, bananas, tufts of grass; loungers, umbrellas, tables, chairs,
bollards, lamps, signs. The plants' cards are painted here, nothing is copied.
Writes garden.glb and three textures beside the other models.
Usage: python3 garden.py"""
import math
import os
import sys

import cv2
import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '../zeina'))
import kit  # noqa: E402
from kit import Book, Mesh, rot  # noqa: E402

OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
kit.TILE.update(planks=1.7, wood=1.7, canvas=1.2, h_linen=0.8, steel=1.0, plain=1.0, concrete=2.6, h_rope=1.0, alu=1.0, palm_trunk=1.0, signboard=1.0)
B = Book()
rng = np.random.default_rng(2511)


# --- the cards -------------------------------------------------------------------------------------

def bleed(rgb, a):
    """The colours carried past the cut edge, so that no dark rim shows."""
    inside = a > 0.5
    _, lab = cv2.distanceTransformWithLabels((~inside).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(inside)
    order = np.zeros(lab.max() + 1, np.int64)
    order[lab[ys, xs]] = np.arange(len(ys))
    k = order[lab]
    return rgb[ys[k], xs[k]]


def save(name, rgb, a, size):
    im = np.dstack([bleed(rgb, a), a])
    im = cv2.resize(im, (size, size), interpolation=cv2.INTER_AREA)
    im = (np.clip(im, 0, 1) * 255 + 0.5).astype(np.uint8)
    cv2.imwrite(os.path.join(OUT, 'tex', name), im[:, :, [2, 1, 0, 3]], [cv2.IMWRITE_PNG_COMPRESSION, 9])


def fan_card(size=512):
    """A fan palm's leaf, its stalk at the bottom: pleats that part into tips."""
    s = size * 2
    y, x = np.mgrid[0:s, 0:s] / (s - 1.0)
    x, y = x - 0.5, 0.94 - y
    r, t = np.hypot(x, y), np.arctan2(x, y)
    n, span = 38, math.radians(236)
    k = (t / span + 0.5) * n
    i = np.floor(k)
    f = k - i - 0.5                                            # -0.5..0.5 across one pleat
    u = np.abs(i + 0.5 - n / 2) / (n / 2)
    h = rng.random(n + 1)[np.clip(i, 0, n).astype(int)]
    reach = (0.50 + 0.44 * np.cos(np.clip(u, 0, 1) * 1.25) ** 0.8) * (0.93 + 0.10 * h) * 0.97
    reach = np.minimum(reach, 0.485 / np.maximum(np.abs(np.sin(t)), 1e-6) * (0.93 + 0.07 * h))
    split = reach * (0.50 + 0.10 * h)
    w = np.where(r < split, 0.5, 0.5 * np.clip((reach - r) / np.maximum(reach - split, 1e-6), 0, 1) ** 0.85)
    a = ((np.abs(f) <= w) & (np.abs(k - n / 2) <= n / 2) & (r < reach)).astype(float)
    a = np.maximum(a, ((np.abs(x) < 0.008 + 0.010 * np.clip(0.1 - y, 0, 1)) & (y < 0.10)).astype(float))
    pleat = 0.80 + 0.36 * np.where(f > 0, 0.5 - f, f + 0.5) * 2 * 0.55 - 0.10 * (np.abs(f) < 0.05)
    v = pleat * (0.86 + 0.20 * h) * (1.06 - 0.22 * np.clip(r - 0.55, 0, 1))
    tip = np.clip((r - split) / np.maximum(reach - split, 1e-6), 0, 1) ** 2
    base = np.stack([0.80 * v, 0.92 * v, 0.62 * v], -1)
    dry = np.stack([1.02 * v, 0.88 * v, 0.55 * v], -1)
    save('fan_palm_diff.png', base + (dry - base) * (tip * (0.35 + 0.65 * h))[..., None], a, size)


def flower_card(size=512):
    """A spray of bougainvillea, pale: the plants' own colour is laid over it."""
    s = size * 2
    rgb, a = np.zeros((s, s, 3)), np.zeros((s, s))
    for i in range(230):
        d = 0.45 * math.sqrt(rng.random())
        t = rng.uniform(0, 2 * math.pi)
        c = np.array([0.5 + d * math.cos(t), 0.5 + d * math.sin(t)]) * s
        L = s * rng.uniform(0.036, 0.054)
        leaf = i < 70
        tone = rng.uniform(0.70, 1.0) * (0.84 + 0.16 * i / 230)
        for k in range(1 if leaf else 3):
            q = rng.uniform(0, 2 * math.pi) if k == 0 else q + 2 * math.pi / 3 + rng.normal(0, 0.25)
            e = np.array([math.cos(q), math.sin(q)])
            nn = np.array([-e[1], e[0]])
            m = np.linspace(0, 1, 13)
            ww = np.sin(m * math.pi) ** 0.75 * (1 - 0.35 * m) * L * (0.46 if leaf else 0.62)
            mid = c + np.outer(m * L * (1.5 if leaf else 1.15), e)
            P = np.vstack([mid + nn * ww[:, None], (mid - nn * ww[:, None])[::-1]])
            mask = np.zeros((s, s), np.uint8)
            cv2.fillPoly(mask, [np.round(P).astype(np.int32)], 255, cv2.LINE_AA)
            M = mask[..., None] / 255.0
            ground = np.array([0.34, 0.42, 0.22]) if leaf else np.array([1.0, 0.985, 0.95])
            col = ground * tone * rng.uniform(0.92, 1.04)
            rgb = rgb * (1 - M) + col * M
            a = np.maximum(a, mask / 255.0)
            cv2.line(mask, tuple(int(v) for v in c), tuple(int(v) for v in mid[-2]), 0, 1)
            vein = (mask == 0) & (M[..., 0] > 0.5)
            rgb[vein] *= 0.86
    save('bougain_diff.png', rgb, a, size)


def leaf_card(size=512):
    """A spray of small leaves without a colour of its own: tinted plant by plant."""
    s = size * 2
    rgb, a = np.zeros((s, s, 3)), np.zeros((s, s))
    twigs = []
    for i in range(15):                                        # twigs from the foot outwards, leaves along them
        t = math.radians(-78 + 156 * (i + 0.5) / 15) + rng.normal(0, 0.08)
        L = (0.60 + 0.28 * math.cos(t)) * rng.uniform(0.75, 1.05)
        twigs.append((np.array([0.5, 0.93]), np.array([math.sin(t), -math.cos(t)]), L))
    todo = []
    for o, d, L in twigs:
        bend = rng.normal(0, 0.25)
        for q in np.linspace(0.16, 1.0, 15):
            e = np.array([d[0] + bend * q * d[1], d[1] - bend * q * d[0]])
            todo.append((q, (o + d * L * q + np.array([d[1], -d[0]]) * bend * L * q * q * 0.4), e))
        P = np.array([o + d * L * q + np.array([d[1], -d[0]]) * bend * L * q * q * 0.4 for q in np.linspace(0, 1, 9)]) * s
        mask = np.zeros((s, s), np.uint8)
        cv2.polylines(mask, [np.round(P).astype(np.int32)], False, 255, 5, cv2.LINE_AA)
        M = mask[..., None] / 255.0
        rgb = rgb * (1 - M) + np.array([0.62, 0.52, 0.40]) * M
        a = np.maximum(a, mask / 255.0)
    for q, c, e in sorted(todo, key=lambda k: k[0]):
        for g in (-1, 1):
            t = math.atan2(e[1], e[0]) + g * rng.uniform(0.45, 1.05)
            f = np.array([math.cos(t), math.sin(t)])
            nn = np.array([-f[1], f[0]])
            L = s * rng.uniform(0.050, 0.078)
            m = np.linspace(0, 1, 11)
            w = np.sin(m * math.pi) ** 0.8 * (1.05 - 0.45 * m) * L * 0.27
            mid = c * s + np.outer(m * L, f)
            tone = rng.uniform(0.62, 1.0)
            for h, k in ((1, 1.0), (-1, 0.84)):
                P = np.vstack([mid, (mid + nn * w[:, None] * h)[::-1]])
                mask = np.zeros((s, s), np.uint8)
                cv2.fillPoly(mask, [np.round(P).astype(np.int32)], 255, cv2.LINE_AA)
                M = mask[..., None] / 255.0
                rgb = rgb * (1 - M) + np.array([0.98, 1.0, 0.92]) * tone * k * M
                a = np.maximum(a, mask / 255.0)
    save('leaf_pale_diff.png', rgb, a, size)


# --- plants ----------------------------------------------------------------------------------------

def strip(m, mat, mid, side, w, n, col, U=None, bend=None):
    """A bent band: its middle line, its sideways direction, its half width a point."""
    mid, side, w, n = np.asarray(mid, float), np.asarray(side, float), np.asarray(w, float), np.asarray(n, float)
    k = len(mid)
    side = np.broadcast_to(side, mid.shape)
    P = np.stack([mid - side * w[:, None], mid + side * w[:, None]], 1).reshape(-1, 3)
    N = np.repeat(np.broadcast_to(n, mid.shape), 2, 0)
    T = [t for i in range(k - 1) for t in ([2 * i, 2 * i + 1, 2 * i + 3], [2 * i, 2 * i + 3, 2 * i + 2])]
    U = np.zeros((2 * k, 2)) if U is None else U
    col = np.asarray(col, float)
    col = np.repeat(np.broadcast_to(col, (k, 3)), 2, 0)
    grow(m, mat, P, N, U, T, col, np.zeros(2 * k) if bend is None else np.repeat(bend, 2))


def grow(m, mat, P, N, U, T, C, A):
    """Like kit's add, with the vertices' own alpha (how far the wind takes them) and no turning of triangles."""
    P, N, U, T = np.asarray(P, float), np.asarray(N, float), np.asarray(U, float), np.asarray(T, int).reshape(-1, 3)
    N = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    d = m.parts.setdefault(mat, [[], [], [], [], [], 0])
    d[0].append(P)
    d[1].append(N)
    d[2].append(U)
    d[3].append(T + d[5])
    d[4].append(np.hstack([np.broadcast_to(np.asarray(C, float), (len(P), 3)), np.asarray(A, float).reshape(-1, 1)]))
    d[5] += len(P)


def fan(m, at, out, up, size, droop, col, bend, rows=3):
    """One leaf of the fan palm: stalk end at `at`, `out` where it points."""
    out = out / np.linalg.norm(out)
    sd = np.cross(out, up)
    sd /= np.linalg.norm(sd)
    nn = np.cross(sd, out)
    P, U, N, C = [], [], [], []
    for j in range(rows + 1):
        t = j / rows
        a = droop * t * t
        c = at + (out * math.cos(a * 0.5) - nn * math.sin(a * 0.5)) * size * t
        for q in (-1, 0, 1):
            v = 0.0 if q == 0 else 1.0
            P.append(c + sd * q * size * 0.56 - nn * v * size * (0.10 + 0.16 * t) * (1 + 0.4 * droop))
            U.append([0.5 + q * 0.5, 0.97 - 0.97 * t])
            N.append(nn + sd * q * 0.5 + out * 0.2)
            C.append(np.asarray(col) * (0.84 + 0.16 * t))
    T = [t for j in range(rows) for i in range(2) for t in ([3 * j + i, 3 * j + i + 1, 3 * j + i + 4], [3 * j + i, 3 * j + i + 4, 3 * j + i + 3])]
    grow(m, 'fan_palm', P, N, U, T, C, [bend] * len(P))


def fan_palm(name, seed, high, leaves, far=False):
    r = np.random.default_rng(seed)
    m = Mesh(name)
    lean = r.normal(0, 0.05, 2)
    sides, rings = (9, 7) if not far else (5, 1)
    P, N, U, T, C = [], [], [], [], []
    for i in range(rings + 1):
        t = i / rings
        y = high * t
        rad = 0.155 + 0.10 * (1 - t) ** 1.5 + 0.10 * math.exp(-t * 16) + 0.04 * math.exp(-((1 - t) * 7) ** 2)
        for k in range(sides + 1):
            a = 2 * math.pi * k / sides
            o = np.array([math.cos(a), 0, math.sin(a)])
            P.append(o * rad * (1 + 0.05 * ((i * 7 + k % sides * 3) % 5 - 2) / 2) + [lean[0] * high * t * t, y - 0.06 * (i == 0), lean[1] * high * t * t])
            N.append(o + [0, 0.15, 0])
            U.append([k / sides * 2, y / 1.0])
            C.append(np.array([1.0, 0.80, 0.60]) * (0.72 + 0.34 * t))
        if i:
            for k in range(sides):
                a = (i - 1) * (sides + 1) + k
                b = a + sides + 1
                T += [[a, b + 1, a + 1], [a, b, b + 1]]
    m.add('palm_trunk', P, N, T, U, C)
    top = np.array([lean[0] * high, high, lean[1] * high])
    count = leaves if not far else 10
    for i in range(count):
        t = (i + 0.5) / count
        a = i * 2.39996 + r.normal(0, 0.12)
        el = math.radians(82 - 118 * t ** 0.85 + r.normal(0, 5))
        flat = np.array([math.cos(a), 0, math.sin(a)])
        d = flat * math.cos(el) + np.array([0, math.sin(el), 0])
        stalk = (0.62 + 0.38 * math.sin(min(t * 1.6, 1) * math.pi / 2)) * r.uniform(0.85, 1.1)
        tip = top + d * stalk - np.array([0, 0.16 * stalk * stalk * math.cos(el), 0])
        old = max(0.0, (t - 0.80) / 0.20)
        green = np.array([0.215, 0.305, 0.085]) * r.uniform(0.78, 1.20)
        col = green + (np.array([0.50, 0.36, 0.17]) - green) * min(old * 0.9 + (r.random() < 0.10) * 0.6, 1)
        if not far:
            sd = np.cross(d, [0, 1, 0]) if abs(d[1]) < 0.98 else np.array([1.0, 0, 0])
            sd /= np.linalg.norm(sd)
            strip(m, 'palm_leaf', [top + d * 0.05, tip + d * 0.05], sd, [0.028, 0.016], np.cross(sd, d), [[0.26, 0.25, 0.10], [0.24, 0.28, 0.09]], None, np.array([0, 0.35]))
        out = d * 0.8 + flat * 0.25 - np.array([0, 0.20 + 0.55 * t, 0])
        up = np.array([0, 1.0, 0]) if abs(out[1]) / np.linalg.norm(out) < 0.9 else flat
        fan(m, tip, out, up, r.uniform(1.02, 1.28) * (1.0 if not far else 1.45), 0.35 + 0.75 * t, col, 0.7, 3 if not far else 1)
    if not far:                                                # the old leaves hang down round the stem
        for i in range(9):
            a = i * 2.39996 + 0.7
            flat = np.array([math.cos(a), 0, math.sin(a)])
            fan(m, top + flat * 0.17 - [0, 0.10 + 0.05 * (i % 3), 0], flat * 0.42 - np.array([0, 1.0, 0]), flat, r.uniform(0.80, 1.02), 0.1, np.array([0.44, 0.30, 0.15]) * r.uniform(0.75, 1.1), 0.25, 2)
    B.put(m)


def card(m, mat, c, n, size, col, spin, bend):
    n = n / np.linalg.norm(n)
    s = np.cross(n, [0, 1.0, 0]) if abs(n[1]) < 0.95 else np.array([1.0, 0, 0])
    s /= np.linalg.norm(s)
    u = np.cross(s, n)
    a, b = s * math.cos(spin) + u * math.sin(spin), -s * math.sin(spin) + u * math.cos(spin)
    P = [c - a * size - b * size, c + a * size - b * size, c + a * size + b * size, c - a * size + b * size]
    grow(m, mat, P, [n * 0.8 + [0, 0.35, 0]] * 4, [[0, 1], [1, 1], [1, 0], [0, 0]], [[0, 1, 2], [0, 2, 3]], col, [bend] * 4)


MAGENTA, IVORY, ORANGE = (0.60, 0.014, 0.15), (0.78, 0.74, 0.62), (0.66, 0.085, 0.022)


def mound(name, seed, r0, high, flowers, leaves, shoots, hues=(MAGENTA,), leafcol=(0.13, 0.17, 0.05), size=(0.15, 0.23), twig=(0.24, 0.17, 0.07)):
    """A bush: small sprays on a few lumps, in two shells; long shoots over them."""
    r = np.random.default_rng(seed)
    m = Mesh(name)
    k = flowers + leaves
    lumps = [(np.array([math.cos(q) * r0 * 0.42, 0, math.sin(q) * r0 * 0.42]), r.uniform(0.62, 1.0)) for q in np.arange(5) * 1.2566 + r.uniform(0, 1)]
    lumps[0] = (np.zeros(3), 1.05)
    for i in range(k):
        y = (i + 0.5) / k
        a = i * 2.39996 + r.normal(0, 0.2)
        c0, q = lumps[i % 5]
        flat = math.sqrt(max(1 - y * y * 0.92, 0))
        d = np.array([math.cos(a) * flat, y, math.sin(a) * flat])
        leaf = (i * leaves) % k < leaves
        shell = 0.80 if leaf else r.uniform(0.90, 1.08)
        c = c0 + d * [r0 * 0.60 * q, high * 0.86 * q, r0 * 0.60 * q] * shell + [0, 0.08, 0]
        shade = (0.58 + 0.50 * y) * r.uniform(0.82, 1.12)
        s = r.uniform(*size)
        if leaf:
            card(m, 'leaf_pale', c, d * [1, 0.5, 1] + r.normal(0, 0.30, 3), s * 1.15, np.array(leafcol) * shade * 1.35, r.normal(0, 0.55), 0.15 + 0.3 * y)
        else:
            card(m, 'bougain', c, d + r.normal(0, 0.38, 3), s, np.array(hues[int(r.integers(len(hues)))]) * shade, r.uniform(0, 6.28), 0.15 + 0.3 * y)
    for i in range(shoots):
        a = r.uniform(0, 6.28)
        foot = np.array([math.cos(a), 0, math.sin(a)]) * r0 * r.uniform(0.1, 0.55)
        h = high * r.uniform(1.10, 1.45)
        for j in range(2):
            n = np.array([math.cos(a + 1.57 * j + 0.4), 0.1, math.sin(a + 1.57 * j + 0.4)])
            sd = np.cross(n, [0, 1.0, 0])
            lo, hi = foot + [0, high * 0.60, 0], foot * 1.25 + [0, h, 0]
            grow(m, 'leaf_pale', [lo - sd * 0.10, lo + sd * 0.10, hi + sd * 0.10, hi - sd * 0.10], [n] * 4, [[0.38, 0.9], [0.62, 0.9], [0.62, 0.08], [0.38, 0.08]], [[0, 1, 2], [0, 2, 3]], np.array(twig), [0.2, 0.2, 0.8, 0.8])
    B.put(m)


def sapling(name, seed, high, leafcol):
    """A young tree: a thin leaning trunk, a loose round crown of sprays."""
    r = np.random.default_rng(seed)
    m = Mesh(name)
    lean = np.array([r.normal(0, 0.05), 0, r.normal(0, 0.05)]) * high
    fork = lean * 0.6 + [0, high * 0.52, 0]
    mid = lean + [0, high * 0.74, 0]
    m.tube('plain', [[0, -0.1, 0], lean * 0.25 + [0, high * 0.28, 0], fork, mid], [0.036, 0.030, 0.022, 0.008], 5, (0.27, 0.205, 0.145))
    for i in range(4):
        a = i * 1.571 + r.normal(0, 0.3)
        m.tube('plain', [fork + [0, 0.06 * i, 0], mid + [math.cos(a) * high * 0.17, r.uniform(-0.06, 0.12) * high, math.sin(a) * high * 0.17]], [0.014, 0.004], 3, (0.25, 0.19, 0.13))
    k = 46
    for i in range(k):
        y = 1 - 2 * (i + 0.5) / k
        a = i * 2.39996 + r.normal(0, 0.25)
        flat = math.sqrt(1 - y * y)
        d = np.array([math.cos(a) * flat, y, math.sin(a) * flat])
        c = mid + d * [high * 0.235, high * 0.225, high * 0.235] * r.uniform(0.55, 1.08)
        card(m, 'leaf_pale', c, d + r.normal(0, 0.45, 3), high * r.uniform(0.066, 0.092), np.array(leafcol) * (0.80 + 0.34 * y) * r.uniform(0.8, 1.25), r.uniform(0, 6.28), 0.35 + 0.35 * (y + 1) / 2)
    B.put(m)


def agave(name, seed, count, long_):
    r = np.random.default_rng(seed)
    m = Mesh(name)
    for i in range(count):
        t = i / count
        a = i * 2.39996
        el = math.radians(80 - 62 * t)
        flat = np.array([math.cos(a), 0, math.sin(a)])
        sd = np.array([-math.sin(a), 0, math.cos(a)])
        L = long_ * (0.55 + 0.45 * math.sin(math.pi * min(t + 0.25, 1))) * r.uniform(0.9, 1.1)
        d = flat * math.cos(el) + np.array([0, math.sin(el), 0])
        n = np.cross(sd, d) * -1
        base = np.array([0.19, 0.24, 0.155]) * r.uniform(0.85, 1.12)
        w = [0.050, 0.075, 0.050, 0.003]
        s = [0.02, 0.38, 0.74, 1.0]
        for g in (-1, 1):                                      # two halves folded along the middle
            P, N, C = [], [], []
            for q, ww in zip(s, w):
                mid = d * L * q - np.array([0, 0.10 * L * q * q, 0]) + [0, 0.03, 0]
                P += [mid, mid + sd * g * ww * long_ * 1.5 + n * ww * 0.7 * long_]
                N += [n - sd * g * 0.55] * 2
                C += [base * (0.72 + 0.4 * q), np.array([0.40, 0.36, 0.18]) * (0.8 + 0.2 * q)]
            T = [x for j in range(3) for x in ([2 * j, 2 * j + 1, 2 * j + 3], [2 * j, 2 * j + 3, 2 * j + 2])]
            grow(m, 'palm_leaf', P, N, np.zeros((8, 2)), T, C, np.zeros(8))
    B.put(m)


def banana(name, seed, stems):
    r = np.random.default_rng(seed)
    m = Mesh(name)
    for s in range(stems):
        a0 = r.uniform(0, 6.28)
        foot = np.array([math.cos(a0), 0, math.sin(a0)]) * 0.45 * (s > 0)
        h = r.uniform(1.0, 1.8)
        m.rod('palm_leaf', foot, foot + [0, h, 0], 0.085, 0.05, 6, False, (0.22, 0.20, 0.08))
        for i in range(7):
            a = i * 2.39996 + a0
            flat = np.array([math.cos(a), 0, math.sin(a)])
            sd = np.array([-math.sin(a), 0, math.cos(a)])
            L = r.uniform(1.2, 1.7)
            el = math.radians(r.uniform(38, 74))
            dry = r.random() < 0.45
            base = np.array([0.30, 0.20, 0.10]) if dry else np.array([0.15, 0.24, 0.05])
            q = np.linspace(0, 1, 6)
            mid = np.array([foot + [0, h - 0.05, 0] + flat * L * math.cos(el) * x + np.array([0, L * math.sin(el) * x - (0.75 + 0.6 * dry) * L * x ** 2.2, 0]) for x in q])
            w = np.array([0.02, 0.13, 0.20, 0.21, 0.15, 0.01]) * (0.55 if dry else 1)
            strip(m, 'palm_leaf', mid, sd, w, [0, 1.0, 0] + flat * 0.3, np.outer(0.75 + 0.35 * q, base), None, q * 0.8)
    B.put(m)


def tuft(name, seed, count, high, col, plumes=0):
    r = np.random.default_rng(seed)
    m = Mesh(name)
    for i in range(count + plumes):
        a = r.uniform(0, 6.28)
        d = 0.16 * math.sqrt(r.random())
        foot = np.array([math.cos(a) * d, 0, math.sin(a) * d])
        a += r.normal(0, 0.5)
        flat = np.array([math.cos(a), 0, math.sin(a)])
        sd = np.array([-math.sin(a), 0, math.cos(a)])
        h = high * r.uniform(0.65, 1.1) * (1.0 if i < count else 1.3)
        lean = r.uniform(0.15, 0.75) * high
        q = np.array([0, 0.5, 1.0])
        mid = np.array([foot + flat * lean * x ** 2 + np.array([0, h * x * (1 - 0.28 * x), 0]) for x in q])
        c = np.array(col) * r.uniform(0.75, 1.2)
        if i < count:
            strip(m, 'reed', mid, sd, np.array([0.011, 0.010, 0.001]), flat * 0.5 + [0, 0.8, 0], np.outer([0.6, 0.95, 1.15], c), None, q * 0.8)
        else:
            strip(m, 'reed', mid, sd, np.array([0.003, 0.003, 0.002]), flat * 0.5 + [0, 0.8, 0], np.outer([0.8, 1, 1], c), None, q * 0.8)
            t = mid[2]
            e = (mid[2] - mid[1]) / np.linalg.norm(mid[2] - mid[1])
            strip(m, 'reed', [t - e * 0.16, t - e * 0.02, t + e * 0.10], sd, np.array([0.004, 0.022, 0.002]), flat, np.outer([1, 1, 1], [0.52, 0.40, 0.24]), None, np.array([0.7, 0.8, 0.9]))
    B.put(m)


# --- things ----------------------------------------------------------------------------------------
TEAK = (0.66, 0.42, 0.24)
TAUPE = (0.44, 0.415, 0.37)


def box(m, mat, a, b, C=(1, 1, 1), bevel=0.0, **k):
    a, b = np.asarray(a, float), np.asarray(b, float)
    m.box(mat, (a + b) / 2, np.abs(b - a), bevel, C, **k)


def lounger():
    m = Mesh('lounger')
    for x in (-0.31, 0.31):
        m.box('planks', (x, 0.27, 0.0), (0.045, 0.085, 1.98), 0, TEAK)
    for x in (-0.29, 0.29):
        for z in (-0.74, 0.62):
            m.box('planks', (x, 0.115, z), (0.075, 0.23, 0.10), 0, TEAK)
    for z in (-0.97, 0.97):
        m.box('planks', (0, 0.27, z), (0.60, 0.075, 0.045), 0, TEAK)
    a = math.radians(33)                                       # the back stands up at -z
    m.box('h_linen', (0, 0.365, 0.33), (0.62, 0.10, 1.30), 0.025, TAUPE)
    c = np.array([0, 0.34 + 0.35 * math.sin(a) + 0.04, -0.33 - 0.35 * math.cos(a) + 0.02])
    m.box('h_linen', c, (0.62, 0.10, 0.74), 0.025, TAUPE, pitch=a)
    m.box('planks', c - [0, 0.075, 0.03], (0.60, 0.03, 0.72), 0, TEAK, pitch=a)
    for x in (-0.26, 0.26):
        m.rod('planks', (x, 0.27, -0.72), (x, 0.60, -0.80), 0.016, None, 4, False, TEAK)
    B.put(m)
    m = Mesh('lounger_bare')                                   # its cushion is gone: slats
    for x in (-0.31, 0.31):
        m.box('planks', (x, 0.27, 0.0), (0.045, 0.085, 1.98), 0, TEAK)
    for x in (-0.29, 0.29):
        for z in (-0.74, 0.62):
            m.box('planks', (x, 0.115, z), (0.075, 0.23, 0.10), 0, TEAK)
    for i in range(12):
        m.box('planks', (0, 0.305, -0.92 + i * 0.165), (0.60, 0.022, 0.09), 0, tuple(np.array(TEAK) * rng.uniform(0.8, 1.1)))
    B.put(m)


def towel():
    m = Mesh('towel_roll')
    m.rod('h_linen', (-0.21, 0.065, 0), (0.21, 0.065, 0), 0.065, None, 9, True, (0.90, 0.89, 0.86))
    B.put(m)


def parasol():
    for name, bare in (('parasol', False), ('parasol_torn', True)):
        m = Mesh(name)
        m.rod('planks', (0, 0.05, 0), (0, 2.62, 0), 0.028, 0.026, 7, True, TEAK)
        m.box('plain', (0, 0.025, 0), (0.62, 0.05, 0.62), 0, (0.86, 0.85, 0.82))
        m.rod('plain', (0, 0.05, 0), (0, 0.42, 0), 0.040, 0.040, 7, False, (0.86, 0.85, 0.82))
        s, y0, y1 = 1.50, 2.28, 2.66
        ring = []
        for i in range(8):
            a = math.pi / 4 * i
            d = np.array([math.cos(a), math.sin(a)])
            d = d / np.abs(d).max() * s * (0.975 if i % 2 == 0 else 1.0)
            ring.append([d[0], y0 + (0.05 if i % 2 == 0 else -0.02), d[1]])
        ring = np.array(ring)
        tip = np.array([0, y1, 0])
        for i in range(8):
            r_ = ring[i] - [0, 0.035, 0]
            m.rod('planks', tip - [0, 0.07, 0], r_, 0.013, 0.011, 4, False, TEAK)
            q = tip * 0.45 + r_ * 0.55
            m.rod('planks', (0, 1.98, 0), q - [0, 0.02, 0], 0.010, None, 4, False, TEAK)
            if bare and i in (1, 2, 5):
                continue
            a, b = ring[i], ring[(i + 1) % 8]
            sag = (a + b + tip) / 3 - [0, 0.045, 0]
            P = np.array([tip, a, b, sag])
            n = np.cross(b - tip, a - tip)
            n = n / np.linalg.norm(n) * (1 if n[1] > 0 else -1)
            for sg in (1, -1):
                m.add('canvas', P + n * 0.004 * sg, [n * sg] * 4, [[0, 1, 3], [1, 2, 3], [2, 0, 3]], P[:, [0, 2]] / 1.2, (0.93, 0.91, 0.86) if sg > 0 else (0.80, 0.77, 0.70))
        B.put(m)


def small_things():
    m = Mesh('table_teak')
    m.box('planks', (0, 0.36, 0), (0.46, 0.035, 0.46), 0.006, TEAK)
    for x in (-0.19, 0.19):
        for z in (-0.19, 0.19):
            m.box('planks', (x, 0.17, z), (0.05, 0.34, 0.05), 0, TEAK)
    m.box('planks', (0, 0.10, 0), (0.36, 0.02, 0.36), 0, TEAK)
    B.put(m)

    m = Mesh('rope_chair')                                     # white frame, a round back of rope
    W, R = (0.88, 0.87, 0.84), (0.52, 0.45, 0.36)
    for sx in (-1, 1):
        for z, z2 in ((0.24, 0.20), (-0.24, -0.20)):
            m.rod('plain', (0.27 * sx, 0, z), (0.24 * sx, 0.42, z2), 0.014, 0.018, 5, False, W)
    m.box('h_linen', (0, 0.45, 0.01), (0.54, 0.07, 0.52), 0.02, (0.70, 0.66, 0.58))
    t = np.linspace(math.radians(-25), math.radians(205), 13)
    G = np.array([[[0.31 * math.cos(a) * (1 + 0.10 * v), 0.40 + v * (0.20 + 0.22 * max(math.sin(a), 0) ** 0.7), -0.29 * math.sin(a) * (1 + 0.16 * v)] for a in t] for v in (0.0, 0.5, 1.0)])
    m.sheet('h_rope', G, R, both=True)
    m.tube('plain', G[2], 0.013, 4, W)
    B.put(m)

    m = Mesh('table_round')
    m.lathe('plain', [(0, 0.735), (0.40, 0.735), (0.41, 0.745), (0.40, 0.755), (0, 0.755)], (0, 0, 0), 16, (0.90, 0.89, 0.86))
    m.rod('plain', (0, 0.02, 0), (0, 0.735, 0), 0.032, 0.026, 7, False, (0.86, 0.85, 0.82))
    m.lathe('plain', [(0.24, 0.0), (0.24, 0.018), (0, 0.03)], (0, 0, 0), 12, (0.86, 0.85, 0.82))
    B.put(m)

    m = Mesh('table_high')
    m.lathe('planks', [(0, 1.045), (0.34, 1.045), (0.345, 1.06), (0.34, 1.075), (0, 1.075)], (0, 0, 0), 14, TEAK)
    m.rod('plain', (0, 0.02, 0), (0, 1.045, 0), 0.032, 0.028, 7, False, (0.86, 0.85, 0.82))
    m.lathe('plain', [(0.25, 0.0), (0.25, 0.018), (0, 0.03)], (0, 0, 0), 12, (0.86, 0.85, 0.82))
    B.put(m)

    m = Mesh('stool_white')
    for sx in (-1, 1):
        for sz in (-1, 1):
            m.rod('plain', (0.20 * sx, 0, 0.20 * sz), (0.15 * sx, 0.74, 0.15 * sz), 0.012, 0.014, 4, False, W)
        m.rod('plain', (0.185 * sx, 0.26, -0.185), (0.185 * sx, 0.26, 0.185), 0.009, None, 4, False, W)
    m.rod('plain', (-0.185, 0.26, 0.185), (0.185, 0.26, 0.185), 0.009, None, 4, False, W)
    m.box('h_rope', (0, 0.755, 0), (0.36, 0.05, 0.36), 0.012, (0.80, 0.76, 0.68))
    m.box('h_rope', (0, 0.93, -0.17), (0.36, 0.12, 0.025), 0, (0.80, 0.76, 0.68))
    for sx in (-1, 1):
        m.rod('plain', (0.16 * sx, 0.74, -0.16), (0.17 * sx, 0.99, -0.18), 0.011, None, 4, False, W)
    B.put(m)

    m = Mesh('bollard')                                        # the small white lights along the kerbs
    m.rod('plain', (0, 0.0, 0), (0, 0.86, 0), 0.062, None, 10, True, (0.90, 0.89, 0.85))
    m.rod('lampglass', (0, 0.70, 0), (0, 0.78, 0), 0.0635, None, 10, False)
    m.box('concrete', (0, 0.01, 0), (0.24, 0.06, 0.24), 0, (0.8, 0.78, 0.74))
    B.put(m)

    m = Mesh('mast')                                           # the drives' tall lamps
    m.rod('plain', (0, 0, 0), (0, 7.9, 0), 0.075, 0.048, 8, False, (0.36, 0.34, 0.31))
    m.box('plain', (0, 0.03, 0), (0.34, 0.06, 0.34), 0, (0.36, 0.34, 0.31))
    m.rod('plain', (0, 7.85, 0), (0, 7.95, 0.34), 0.032, None, 6, False, (0.36, 0.34, 0.31))
    m.box('plain', (0, 7.98, 0.42), (0.34, 0.085, 0.60), 0.012, (0.30, 0.29, 0.27), pitch=-0.12)
    m.box('lampglass', (0, 7.928, 0.44), (0.27, 0.02, 0.44), 0, pitch=-0.12)
    B.put(m)

    m = Mesh('garden_lamp')                                    # a post with a flat round hat
    D = (0.16, 0.15, 0.14)
    m.rod('plain', (0, 0, 0), (0, 3.35, 0), 0.052, 0.040, 8, False, D)
    m.lathe('plain', [(0.10, 0.0), (0.10, 0.05), (0.052, 0.07)], (0, 0, 0), 8, D)
    m.rod('lampglass', (0, 3.35, 0), (0, 3.50, 0), 0.075, 0.075, 8, False)
    m.lathe('plain', [(0.0, 3.50), (0.30, 3.50), (0.31, 3.52), (0.06, 3.57), (0, 3.575)], (0, 0, 0), 14, D)
    B.put(m)

    m = Mesh('spot_low')
    m.box('concrete', (0, 0.03, 0), (0.22, 0.06, 0.22), 0, (0.85, 0.80, 0.70))
    m.rod('plain', (0, 0.06, 0), (0, 0.15, 0), 0.016, None, 5, False, D)
    m.rod('plain', (0, 0.17, -0.06), (0, 0.22, 0.07), 0.055, 0.062, 8, True, (0.52, 0.45, 0.36))
    B.put(m)

    m = Mesh('totem')                                          # the hotel's black signs: arrows and two languages, too worn to read
    m.box('gloss', (0, 1.06, 0), (0.96, 1.52, 0.20), 0.008, (0.045, 0.043, 0.042))
    m.box('concrete', (0, 0.15, 0), (0.98, 0.30, 0.22), 0, (0.62, 0.58, 0.50))
    for j, y in enumerate((1.66, 1.18, 0.86)):
        for sg in (1, -1):
            z = 0.101 * sg
            for i in range((3, 2, 5)[j]):
                w = (0.30, 0.44, 0.24, 0.36, 0.28)[(i + j) % 5]
                box(m, 'plain', (0.36 - w, y - i * 0.062, z), (0.36, y - i * 0.062 + 0.026, z + 0.002 * sg), (0.80, 0.78, 0.72))
            box(m, 'plain', (-0.40, y - 0.02, z), (-0.35, y + 0.03, z + 0.002 * sg), (0.80, 0.78, 0.72))
            if j:
                box(m, 'plain', (-0.42, y + 0.10, z), (0.42, y + 0.106, z + 0.002 * sg), (0.62, 0.58, 0.50))
    B.put(m)

    m = Mesh('bench_dark')
    m.box('planks', (0, 0.42, 0.02), (1.80, 0.05, 0.48), 0.008, (0.13, 0.12, 0.11))
    m.box('planks', (0, 0.72, -0.24), (1.80, 0.42, 0.045), 0.008, (0.13, 0.12, 0.11), pitch=-0.14)
    for x in (-0.74, 0.74):
        m.box('plain', (x, 0.20, 0.0), (0.06, 0.40, 0.44), 0, (0.10, 0.095, 0.09))
    B.put(m)

    m = Mesh('pot_square')
    m.box('plain', (0, 0.32, 0), (0.62, 0.64, 0.62), 0.015, (0.42, 0.40, 0.37))
    m.box('broken', (0, 0.62, 0), (0.54, 0.05, 0.54), 0, (0.34, 0.26, 0.19))
    B.put(m)


if __name__ == '__main__':
    fan_card()
    flower_card()
    leaf_card()
    for q, seed, h, n in (('a', 3, 3.7, 27), ('b', 8, 4.5, 30), ('c', 21, 5.4, 28)):
        fan_palm('fanpalm_%s_near' % q, seed, h, n)
        fan_palm('fanpalm_%s_far' % q, seed, h, n, True)
    mound('bougain_a', 1, 0.95, 0.95, 42, 20, 0)
    mound('bougain_b', 2, 0.85, 0.75, 38, 16, 0, (IVORY,))
    mound('bougain_c', 3, 0.85, 1.10, 36, 24, 1, (MAGENTA, MAGENTA, ORANGE))
    mound('bougain_d', 12, 0.80, 0.85, 34, 20, 0, (ORANGE, IVORY, ORANGE))
    mound('bougain_dry', 4, 0.80, 0.80, 0, 42, 1, leafcol=(0.31, 0.215, 0.11))
    sapling('sapling_a', 31, 2.7, (0.105, 0.15, 0.04))
    sapling('sapling_b', 32, 2.4, (0.085, 0.022, 0.018))
    mound('shrubcard_a', 5, 0.62, 0.60, 0, 44, 0, leafcol=(0.075, 0.018, 0.014), size=(0.12, 0.18))
    mound('shrubcard_b', 6, 0.55, 0.48, 0, 38, 0, leafcol=(0.17, 0.20, 0.12), size=(0.11, 0.16))
    mound('shrubcard_c', 16, 0.62, 0.62, 0, 42, 0, leafcol=(0.09, 0.13, 0.035), size=(0.12, 0.18))
    agave('agave_a', 7, 22, 0.75)
    agave('agave_b', 9, 16, 0.50)
    banana('banana_a', 11, 3)
    tuft('tuftgrass_a', 13, 46, 0.62, (0.21, 0.23, 0.07), 6)
    tuft('tuftgrass_dry', 14, 34, 0.50, (0.42, 0.30, 0.14), 3)
    lounger()
    towel()
    parasol()
    small_things()
    B.save(os.path.join(OUT, 'garden.glb'))

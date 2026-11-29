"""Offline dune bake for the journey demo.

    python3 tools/terrain/bake_dunes.py

Writes
    game/journey/data/heights.f32   float32 little-endian, N x N, row = z, 1 m cells
    game/journey/data/layout.json   grid, ksar buildings, well/oasis/spawn points, stats

The model (docs/TERRAIN.md has the derivations and parameter sources):

  cross-section (wind along +u):
      Lw = 2H / tan(alpha)      Ls = H / tan(theta)
      h(x) = H (1 + x/Lw)^2     -Lw <= x <= 0        windward, slope at brink = tan(alpha)
      h(x) = H - x tan(theta)    0 < x <= Ls         slip face
      brink rounded with a polynomial smooth-min (k_b), toe with a smooth-max (k_t)
  barchan:
      crest(v) = C (v/W)^2       H(v) = Hmax max(0, 1-(v/W)^2)^p
      D(u, v)  = h(u - crest(v); H(v))                horns point downwind
  union of dunes: smooth max blended only where both surfaces are substantial
  geography: a sand-supply field S picks isolated barchans (low S), barchanoid
  ridges (medium) and transverse ridges (high); seif ridges along the east flank
  sand around buildings: wind deposition (windward pile-up, lee wake) followed by
  conservative angle-of-repose relaxation
      dh = k/2 max(0, h_i - h_j - d tan(theta))
  with building interiors excluded (sand may only sit on a roof once the
  surrounding surface reaches it).
These are procedural approximations, not an aeolian simulation.
"""
import json
import math
import os

import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "game", "journey", "data")

SIZE = 1100.0
CELL = 1.0
N = int(SIZE / CELL) + 1
HALF = SIZE * 0.5
WIND = np.array([0.38, -0.925])           # toward NNE (x east, z south): slip faces look north
WIND = WIND / np.linalg.norm(WIND)
PERP = np.array([-WIND[1], WIND[0]])
TILT = 0.024                               # metres of drop per metre north (z decreasing)
THETA = math.radians(32.0)                 # slip angle
REPOSE = math.radians(33.0)

rng = np.random.default_rng(1979)
xs = np.linspace(-HALF, HALF, N)
X, Z = np.meshgrid(xs, xs)                 # X[j, i] = x_i, Z[j, i] = z_j


# --- smooth operators -----------------------------------------------------------
def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0.0, 1.0)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


# --- value noise (deterministic, vectorised) --------------------------------------
def _hash(ix, iz, seed):
    h = (ix * 374761393 + iz * 668265263 + seed * 2147483647) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def vnoise(x, z, freq, seed):
    x = x * freq
    z = z * freq
    ix = np.floor(x).astype(np.int64)
    iz = np.floor(z).astype(np.int64)
    fx = x - ix
    fz = z - iz
    fx = fx * fx * (3 - 2 * fx)
    fz = fz * fz * (3 - 2 * fz)
    a = _hash(ix, iz, seed)
    b = _hash(ix + 1, iz, seed)
    c = _hash(ix, iz + 1, seed)
    d = _hash(ix + 1, iz + 1, seed)
    return (a * (1 - fx) + b * fx) * (1 - fz) + (c * (1 - fx) + d * fx) * fz * 1.0 - 0.0


def fbm(x, z, freq, seed, octaves=3):
    s = 0.0
    amp = 1.0
    tot = 0.0
    for o in range(octaves):
        s = s + vnoise(x, z, freq * (2 ** o), seed + o * 17) * amp
        tot += amp
        amp *= 0.5
    return s / tot * 2.0 - 1.0


# --- the dune cross-section -------------------------------------------------------
def profile(x, H, alpha, k_b=0.25, k_t=0.3):
    """h(x; H) with a rounded brink and a soft toe. H may be an array."""
    H = np.maximum(H, 1e-4)
    Lw = 2.0 * H / math.tan(alpha)
    hw = H * (1.0 + x / Lw) ** 2                      # windward parabola, extended past the brink
    hw = np.where(x < -Lw, 0.0, hw)
    hl = H - x * math.tan(THETA)                      # slip face, extended upwind
    h = smin(hw, hl, k_b)                             # brink: the lower of the two, rounded
    return smax(h, np.zeros_like(h), k_t) - k_t * 0.25   # toe; remove smax's flat-ground offset


def barchan_patch(dune, u, v):
    """D(u, v) for one dune over local arrays."""
    W, Hmax, C, p, alpha, kind = dune["W"], dune["H"], dune["C"], dune["p"], dune["alpha"], dune["kind"]
    t = (v / W) ** 2
    if kind == "seif":
        # longitudinal: crest along the wind, symmetric flanks near the slip angle
        Hs = Hmax * np.clip(1.0 - (u / dune["L"]) ** 2, 0.0, 1.0) ** 0.6
        return np.maximum(0.0, profile(-np.abs(v), Hs, math.radians(26.0), 0.6, 0.4))
    if kind == "transverse":
        # broad, flat-topped along the crest, tapering smoothly at the ends
        Hv = Hmax * np.clip(1.0 - t, 0.0, 1.0) ** 0.35 * np.clip(1.0 - t ** 2, 0.0, 1.0) ** p
        crest = C * t * 0.25 + dune["wave"] * np.sin(v / dune["wl"] + dune["ph"])
    else:
        Hv = Hmax * np.clip(1.0 - t, 0.0, 1.0) ** p
        crest = C * t
    return np.maximum(0.0, profile(u - crest, Hv, alpha))


# --- geography --------------------------------------------------------------------
def supply(x, z):
    """Sand supply 0..1: reg plains near the start and the ksour (low), the
    central erg (high), patches in between."""
    s = 0.55 + 0.35 * fbm(x, z, 1 / 380.0, 5)
    s = s + 0.25 * np.exp(-((z - 300) / 120.0) ** 2)            # erg south of the empty ksar
    s = s + 0.2 * np.exp(-((z + 260) / 110.0) ** 2)             # sunset erg north of the Adrar
    s = s - 0.45 * np.exp(-((z - 470) / 60.0) ** 2)             # start: a reg plain with barchans
    return np.clip(s, 0.0, 1.0)


ROUTE = [(10, 470), (-5, 300), (-25, 230), (40, 90), (72, 10), (78, -130), (45, -220), (25, -320), (18, -380)]


def route_distance(x, z):
    best = 1e9
    for (ax, az), (bx, bz) in zip(ROUTE[:-1], ROUTE[1:]):
        dx, dz = bx - ax, bz - az
        t = max(0.0, min(1.0, ((x - ax) * dx + (z - az) * dz) / (dx * dx + dz * dz)))
        best = min(best, math.hypot(x - ax - t * dx, z - az - t * dz))
    return best


def place_dunes():
    """Poisson-disk-ish placement in wind coordinates, size scaled by supply."""
    dunes = []
    occupied = []
    tries = 0
    while tries < 9000:
        tries += 1
        x = rng.uniform(-HALF - 80, HALF + 80)
        z = rng.uniform(-HALF - 80, HALF + 80)
        if -125 < z < -10:
            continue                                            # the Adrar band
        s = float(supply(np.array(x), np.array(z)))
        east = x > 300
        if east and rng.random() < 0.6:
            kind = "seif"
        elif s > 0.6:
            kind = "transverse"
        else:
            kind = "barchan"
        H = float(np.clip(rng.lognormal(math.log(3.2 + 7.5 * s), 0.42), 2.0, 16.0))
        W = H * rng.uniform(5.0, 6.5) * (1.6 if kind == "transverse" else 1.0)
        rad = W * (1.25 if kind != "seif" else 0.7)
        ok = True
        c = np.array([x, z])
        for (o, r) in occupied:
            d = c - o
            du = abs(d @ WIND)
            dv = abs(d @ PERP)
            # spacing: ~1.5-3 W downwind, 1.2-2 W across (elliptic test)
            if (du / (1.6 * max(r, rad))) ** 2 + (dv / (1.05 * max(r, rad))) ** 2 < 1.0:
                ok = False
                break
        if not ok:
            continue
        # along the old caravan route the windward slopes are gentler, so a
        # rider who reads the line keeps momentum from crest to crest
        near = route_distance(x, z) < 70.0
        alpha = rng.uniform(5.0, 8.0) if near else rng.uniform(6.0, 12.0)
        dune = {"x": x, "z": z, "H": H, "W": W, "C": W * rng.uniform(0.3, 1.0), "p": rng.uniform(0.5, 1.0),
                "alpha": math.radians(alpha), "kind": kind, "rot": float(rng.normal(0.0, 0.13))}
        if kind == "transverse":
            dune.update({"wave": rng.uniform(3, 9), "wl": rng.uniform(25, 45), "ph": rng.uniform(0, 6.3)})
        if kind == "seif":
            dune["H"] = H * 0.9
            dune["W"] = H * 3.0
            dune["L"] = rng.uniform(140, 260)
        occupied.append((c, rad))
        dunes.append(dune)
    return dunes


# --- the field ----------------------------------------------------------------------
def dune_field(dunes):
    # directional domain warp: crests snake (along v), lines stagger (along u)
    U0 = X * WIND[0] + Z * WIND[1]
    V0 = X * PERP[0] + Z * PERP[1]
    wv = 14.0 * fbm(U0, V0 * 0.4, 1 / 260.0, 31)
    wu = 6.0 * fbm(U0 * 0.4, V0, 1 / 300.0, 47)
    Xw = X + PERP[0] * wv + WIND[0] * wu
    Zw = Z + PERP[1] * wv + WIND[1] * wu
    acc = np.zeros_like(X)
    K = 1.6
    for d in dunes:
        ext = max(d["W"], d.get("L", 0.0)) + 2.5 * d["H"] / math.tan(d["alpha"]) + d["H"] / math.tan(THETA) + 40
        i0 = int(max(0, (d["x"] - ext + HALF) / CELL))
        i1 = int(min(N, (d["x"] + ext + HALF) / CELL + 1))
        j0 = int(max(0, (d["z"] - ext + HALF) / CELL))
        j1 = int(min(N, (d["z"] + ext + HALF) / CELL + 1))
        if i0 >= i1 or j0 >= j1:
            continue
        dx = Xw[j0:j1, i0:i1] - d["x"]
        dz = Zw[j0:j1, i0:i1] - d["z"]
        # local wind veers a little from dune to dune
        cr, sr = math.cos(d["rot"]), math.sin(d["rot"])
        w = np.array([WIND[0] * cr - WIND[1] * sr, WIND[0] * sr + WIND[1] * cr])
        pp = np.array([-w[1], w[0]])
        u = dx * w[0] + dz * w[1]
        v = dx * pp[0] + dz * pp[1]
        D = barchan_patch(d, u, v)
        a = acc[j0:j1, i0:i1]
        k = K * np.clip(np.minimum(a, D) / K, 0.0, 1.0) + 1e-4  # blend only where both are substantial
        acc[j0:j1, i0:i1] = np.where(D > 0.0, smax(a, D, k), a)
    return acc


def base_surface():
    sheet = 0.35 * fbm(X, Z, 1 / 60.0, 3) + 0.9 * fbm(X, Z, 1 / 420.0, 9)
    return sheet + Z * TILT


# --- layout: ksour, oasis, spawn ------------------------------------------------------
def ksar_layout(cx, cz, seed, buried):
    r = np.random.default_rng(seed)
    cell = 6.4
    cols, rows = 6, 5
    houses = []
    for j in range(rows):
        for i in range(cols):
            gx = (i - (cols - 1) * 0.5) * cell
            gz = (j - (rows - 1) * 0.5) * cell
            if abs(gx) < cell * 0.9 and abs(gz) < cell * 1.1:
                continue                                    # courtyard (with the well)
            if r.random() < 0.12:
                continue                                    # collapsed: a gap
            w = cell - r.uniform(1.5, 2.2)
            d = cell - r.uniform(1.5, 2.2)
            h = r.uniform(3.0, 4.6)
            houses.append({"x": cx + gx + r.uniform(-0.4, 0.4), "z": cz + gz + r.uniform(-0.4, 0.4),
                           "w": w, "d": d, "h": h, "yaw": r.uniform(-0.05, 0.05),
                           "fallen": bool(r.random() < 0.3), "seed": int(r.integers(0, 1 << 30))})
    walls = []
    half = (cols * cell * 0.5 + 2.0, rows * cell * 0.5 + 2.0)
    for side in range(4):
        horiz = side < 2
        length = half[0] * 2 if horiz else half[1] * 2
        segs = int(length / 4.0)
        for k in range(segs):
            t = (k + 0.5) / segs - 0.5
            if side == 0 and abs(t) < 0.08:
                continue                                    # the gate, south side
            if horiz:
                x, z = cx + t * length, cz + (half[1] if side == 0 else -half[1])
                w, d = 4.05, 0.7
            else:
                x, z = cx + (half[0] if side == 2 else -half[0]), cz + t * length
                w, d = 0.7, 4.05
            h = r.uniform(1.2, 2.2) * (0.6 if r.random() < 0.2 else 1.0)
            walls.append({"x": x, "z": z, "w": w, "d": d, "h": h, "yaw": 0.0})
    return {"center": [cx, cz], "houses": houses, "walls": walls, "buried": buried, "half": list(half)}


def pan(H, cx, cz, radius, height):
    d = np.hypot(X - cx, Z - cz)
    k = 1.0 - np.clip((d - radius * 0.75) / (radius * 0.6), 0, 1)
    k = k * k * (3 - 2 * k)
    return H * (1 - k) + height * k


def escarpment_ramp(H):
    # the dunes rise to meet the Adrar band (z -20 .. -110); the rock is built in Godot
    t = 1.0 - np.clip((np.abs(Z + 65.0) - 45.0) / 70.0, 0, 1)
    t = t * t * (3 - 2 * t)
    return np.maximum(H, H * (1 - t * 0.6) + (6.0 + 0.4 * H) * t * 0.6)


# --- sand around buildings ----------------------------------------------------------
def rasterise(boxes, ground):
    """solid mask and roof heights for building footprints."""
    solid = np.zeros_like(X, dtype=bool)
    roof = np.full_like(X, -1e9)
    for b in boxes:
        c, s = math.cos(b["yaw"]), math.sin(b["yaw"])
        ext = 0.5 * math.hypot(b["w"], b["d"]) + 1
        i0, i1 = int((b["x"] - ext + HALF) / CELL), int((b["x"] + ext + HALF) / CELL) + 2
        j0, j1 = int((b["z"] - ext + HALF) / CELL), int((b["z"] + ext + HALF) / CELL) + 2
        dx = X[j0:j1, i0:i1] - b["x"]
        dz = Z[j0:j1, i0:i1] - b["z"]
        lx = dx * c - dz * s
        lz = dx * s + dz * c
        inside = (np.abs(lx) <= b["w"] * 0.5) & (np.abs(lz) <= b["d"] * 0.5)
        solid[j0:j1, i0:i1] |= inside
        top = ground + b["h"] - b.get("sink", 0.0)
        roof[j0:j1, i0:i1] = np.where(inside, np.maximum(roof[j0:j1, i0:i1], top), roof[j0:j1, i0:i1])
    return solid, roof


def deposit(H, k, solid, roof, buried):
    """Wind deposition around the obstacles of one ksar (local window)."""
    cx, cz = k["center"]
    sup = 0.18 + 0.75 * buried     # overlapping wakes add up, keep the base low
    add = np.zeros_like(H)
    for b in k["houses"] + k["walls"]:
        hb = b["h"]
        d = np.array([X - b["x"], Z - b["z"]])
        u = d[0] * WIND[0] + d[1] * WIND[1]
        v = d[0] * PERP[0] + d[1] * PERP[1]
        half_w = 0.5 * (abs(b["w"] * PERP[0]) + abs(b["d"] * PERP[1]) + abs(b["w"] * PERP[1]) + abs(b["d"] * PERP[0])) * 0.7
        half_d = 0.5 * max(b["w"], b["d"])
        # windward pile-up (echo dune) ~1.5 h upwind of the face
        pu = np.exp(-(((u + half_d + 1.4 * hb) / (1.1 * hb)) ** 2)) * np.exp(-((v / (half_w + 1.5)) ** 2))
        # lee wake: sand settles in the sheltered zone, widening ~10 deg, ~6 h long
        lu = u - half_d
        wake_w = half_w + np.maximum(lu, 0) * math.tan(math.radians(10))
        lp = np.maximum(lu, 0.0)
        lee = np.where(lu > 0, np.exp(-lp / (3.0 * hb)) * (1 - np.exp(-lp / (0.8 * hb))), 0.0)
        lee = lee * np.exp(-((v / np.maximum(wake_w, 0.5)) ** 2))
        add += sup * hb * (0.55 * pu + 0.75 * lee)
    win = np.hypot(X - cx, Z - cz) < 75
    H2 = H + np.where(win, add, 0.0) * (1 - solid)
    # solid cells start at their roof; sand stacks on a roof only by relaxation
    Hs = np.where(solid, np.maximum(roof, H2), H2)
    return relax(Hs, solid, roof, win)


def relax(Hs, solid, roof, window, iters=260, k=0.5):
    """Conservative angle-of-repose relaxation (8 neighbours), interiors excluded."""
    tan_t = math.tan(REPOSE)
    j0, j1 = np.where(window.any(axis=1))[0][[0, -1]]
    i0, i1 = np.where(window.any(axis=0))[0][[0, -1]]
    j0, i0 = max(j0 - 2, 1), max(i0 - 2, 1)
    j1, i1 = min(j1 + 3, N - 1), min(i1 + 3, N - 1)
    h = Hs[j0:j1, i0:i1].copy()
    sol = solid[j0:j1, i0:i1]
    rf = roof[j0:j1, i0:i1]
    nbrs = [(0, 1, 1.0), (1, 0, 1.0), (1, 1, math.sqrt(2)), (1, -1, math.sqrt(2))]

    def pair(arr, dj, di):
        R, C = arr.shape
        ra, rb = slice(0, R - dj), slice(dj, R)
        if di >= 0:
            ca, cb = slice(0, C - di), slice(di, C)
        else:
            ca, cb = slice(-di, C), slice(0, C + di)
        return arr[ra, ca], arr[rb, cb]

    for _ in range(iters):
        for (dj, di, d) in nbrs:
            a, b = pair(h, dj, di)
            sa, sb = pair(sol, dj, di)
            ra, rb = pair(rf, dj, di)
            diff = a - b
            dh = 0.5 * k * np.maximum(0.0, np.abs(diff) - d * tan_t)
            # a solid cell may only give the sand above its roof
            give_a = np.where(sa, np.maximum(a - ra, 0.0), np.inf)
            give_b = np.where(sb, np.maximum(b - rb, 0.0), np.inf)
            flow = np.where(diff > 0, np.minimum(dh, give_a), -np.minimum(dh, give_b))
            a -= flow
            b += flow
    Hs = Hs.copy()
    Hs[j0:j1, i0:i1] = h
    return Hs


def route_energy(H, route):
    """1D surf along the route (gravity, mu, drag) to check momentum carries."""
    g, mu, c = 9.81, 0.035, 0.0025
    v = 3.0
    stalls = 0
    stalled = False
    pts = []
    for a, b in zip(route[:-1], route[1:]):
        n = int(math.dist(a, b) / 2.0)
        for t in range(n):
            pts.append((a[0] + (b[0] - a[0]) * t / n, a[1] + (b[1] - a[1]) * t / n))

    def hgt(p):
        i = int(round((p[0] + HALF) / CELL))
        j = int(round((p[1] + HALF) / CELL))
        return float(H[min(max(j, 0), N - 1), min(max(i, 0), N - 1)])

    vmax_since = 0.0
    for p, q in zip(pts[:-1], pts[1:]):
        vmax_since = max(vmax_since, v)
        ds = math.dist(p, q)
        dh = hgt(q) - hgt(p)
        e = 0.5 * v * v - g * dh - mu * g * ds - c * v * v * ds
        if e < 0.5:
            # a stall only counts when the rider had real momentum (>= 7 m/s)
            # since the last stop: slow starts on flat reg are by design
            if not stalled and vmax_since >= 7.0:
                stalls += 1
            vmax_since = 0.0
            stalled = True
            e = 0.5 * 3.0 ** 2          # the player walks over and drops in again
        else:
            stalled = False
        v = math.sqrt(2 * e)
    return stalls, v


def main():
    os.makedirs(OUT, exist_ok=True)
    dunes = place_dunes()
    H = base_surface() + dune_field(dunes)
    H = escarpment_ramp(H)
    def hat(x, z):
        return float(H[int((z + HALF) / CELL), int((x + HALF) / CELL)])
    ksars = []
    for (cx, cz, seed, buried, kind) in [(-36.0, 175.0, 31, 0.55, "dry"), (18.0, -405.0, 47, 0.08, "working")]:
        g = hat(cx, cz)
        H = pan(H, cx, cz, 34.0, g)
        k = ksar_layout(cx, cz, seed, buried)
        k["ground"] = g
        k["well"] = kind
        ksars.append(k)
    oasis = (-36.0, -446.0)
    H = pan(H, oasis[0], oasis[1], 26.0, ksars[1]["ground"] - 0.4)
    # a shallow bowl under the oasis pond (Oasis: pond radius ~4.6 m, water at the pan)
    d = np.hypot(X - oasis[0], Z - oasis[1])
    H = H - 0.7 * np.clip(1.0 - (d / 5.6) ** 2, 0.0, 1.0) ** 1.2
    # sand around buildings (the buried south side sinks houses in as well)
    for k in ksars:
        for hs in k["houses"]:
            hs["sink"] = k["buried"] * (1.2 if hs["z"] > k["center"][1] else 0.3)
        solid, roof = rasterise(k["houses"] + k["walls"], k["ground"])
        Hs = deposit(H, k, solid, roof, k["buried"])
        # terrain under a building stays at the floor unless sand capped the roof
        on_roof = solid & (Hs > roof + 0.05)
        H = np.where(solid & ~on_roof, k["ground"] - 0.3, Hs)
        # how buried: sand height against the walls relative to wall height
        ring = np.zeros_like(solid)
        for dj, di in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ring |= np.roll(solid, (dj, di), axis=(0, 1))
        ring &= ~solid
        walls = (roof - k["ground"])[np.roll(solid, (1, 0), axis=(0, 1)) & ring]
        sand = (H - k["ground"])[ring]
        k["burial"] = float(np.clip(np.mean(sand) / max(np.mean(roof[solid] - k["ground"]), 0.1), 0, 2))
        k["roofs_capped"] = int(on_roof.sum())
    route = ROUTE
    # momentum check on the dune legs only (the Adrar band is climbed on foot)
    stalls_s, _ = route_energy(H, route[:4])
    stalls_n, vend = route_energy(H, route[6:])
    stalls = stalls_s + stalls_n
    # stats: slope histogram on dune flanks
    gz, gx = np.gradient(H, CELL)
    slope = np.degrees(np.arctan(np.hypot(gx, gz)))
    lee = (slope > 25).mean()
    H.astype("<f4").tofile(os.path.join(OUT, "heights.f32"))
    layout = {
        "size": SIZE, "cell": CELL, "n": N, "wind": WIND.tolist(), "tilt": TILT,
        "ksars": ksars, "oasis": [oasis[0], ksars[1]["ground"] - 0.4, oasis[1]],
        "spawn": [10.0, hat(10.0, 470.0), 470.0],
        "route": route,
        "dunes": len(dunes),
        "kinds": {k: sum(1 for d in dunes if d["kind"] == k) for k in ("barchan", "transverse", "seif")},
        "stats": {"route_stalls": stalls, "route_end_speed": vend, "share_slope_gt25": float(lee),
                  "h_min": float(H.min()), "h_max": float(H.max())},
    }
    with open(os.path.join(OUT, "layout.json"), "w") as f:
        json.dump(layout, f, indent=1)
    # a quick top-down preview + slope histogram for the docs
    try:
        from PIL import Image
        hs = (H - H.min()) / (H.max() - H.min())
        light = np.clip(0.5 + 0.5 * (-gx * 0.6 - gz * 0.8) / np.sqrt(1 + gx * gx + gz * gz), 0, 1)
        rgb = np.stack([0.55 + 0.45 * light, 0.38 + 0.4 * light, 0.3 + 0.3 * light], -1) * (0.75 + 0.25 * hs[..., None])
        Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).save(os.path.join(OUT, "preview.png"))
        hist, edges = np.histogram(slope[slope > 2], bins=40, range=(0, 40))
        layout["stats"]["slope_hist"] = hist.tolist()
        with open(os.path.join(OUT, "layout.json"), "w") as f:
            json.dump(layout, f, indent=1)
    except ImportError:
        pass
    print("ksar burial", [round(k["burial"], 2) for k in ksars], "capped roof cells", [k["roofs_capped"] for k in ksars])
    print("dunes", layout["kinds"], "route stalls", stalls, "end speed %.1f" % vend,
          "slope>25: %.1f%%" % (lee * 100), "h %.1f..%.1f" % (H.min(), H.max()))


if __name__ == "__main__":
    main()

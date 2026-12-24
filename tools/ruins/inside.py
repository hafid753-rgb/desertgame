"""What a home in Nouakchott has that no scanned set of furniture does: the
salon's mattresses and bolsters, carpets, the tea tray, striped kettles,
basins, the tin trunk, a wardrobe, blankets, a squat toilet, a counter with
its sink, steel and wooden door leaves; and the small things worth taking.
Built with tools/zeina/kit.py like the street's own pieces. A piece stands on
the ground at its middle, its front towards +z; doors hang on x = 0.
Usage: python3 inside.py  (writes inside.glb)"""
import math
import os
import sys

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '../zeina'))
import kit
from kit import Book, Mesh

OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
kit.TILE.update(damask=0.62, rug=1.0, wood=1.3, planks=1.7, green=1.5, blue=1.9, rust=1.4, white=1.6, check=0.85, check2=0.6, canvas=1.0, carpet=1.6, concrete=2.6, sack=0.42, plain=1.0, alu=1.0, steel=1.0)
B = Book()
rng = np.random.default_rng(23)
W1 = (1.0, 1.0, 1.0)


def pillow(m, mat, c, s, C=W1, yaw=0.0, k=0.42, nu=17, nv=9, soft=0.010, pitch=0.0):
    """A stuffed thing: a box with round sides, a little uneven."""
    R = kit.rot(yaw, pitch)
    f = rng.uniform(0, 6, 4)
    for sg in (1, -1):
        G = np.zeros((nv, nu, 3))
        for i, v in enumerate(np.linspace(-1, 1, nv)):
            for j, u in enumerate(np.linspace(-1, 1, nu)):
                e = (1 - abs(u) ** 6) ** k * (1 - abs(v) ** 5) ** k
                x = u * s[0] / 2 * (1 - 0.03 * (1 - e))
                z = v * s[2] / 2 * (1 - 0.03 * (1 - e))
                y = sg * s[1] / 2 * e + soft * math.sin(u * 5 + f[0]) * math.cos(v * 4 + f[1]) * e
                G[i, j] = [x, y, z if sg > 0 else -z]
        G = G @ R.T + np.array(c)
        U = np.stack(np.meshgrid(np.linspace(0, s[0], nu), np.linspace(0, s[2], nv)), -1) / kit.TILE.get(mat, 1.0)
        m.sheet(mat, G, C, U=U.reshape(-1, 2))


def lathe_bands(m, mat, prof, bands, sides=16, c=(0, 0, 0)):
    """A turned thing whose rings have their own colours."""
    for i in range(len(prof) - 1):
        m.lathe(mat, prof[i:i + 2], c, sides, bands[i % len(bands)])


# --- the salon ---------------------------------------------------------------------------------
m = Mesh('matla')
pillow(m, 'damask', (0, 0.10, 0), (1.90, 0.20, 0.78))
for z in (-0.385, 0.385):
    m.tube('damask', [(x, 0.10 + 0.05 * abs(x / 0.95) ** 6, z * (1 - 0.02 * abs(x / 0.95) ** 6)) for x in np.linspace(-0.93, 0.93, 9)], 0.012, 5, (0.55, 0.55, 0.55))
B.put(m)
m = Mesh('bolster')
pillow(m, 'damask', (0, 0.20, 0), (0.66, 0.24, 0.40), pitch=1.22)
B.put(m)
m = Mesh('cushion')
pillow(m, 'damask', (0, 0.09, 0), (0.46, 0.17, 0.44), k=0.55)
B.put(m)
for k, v0 in (('rug_a', 0.0), ('rug_b', 0.5)):
    m = Mesh(k)
    nu, nv = 25, 15
    G, U = np.zeros((nv, nu, 3)), np.zeros((nv, nu, 2))
    f = rng.uniform(0, 6, 3)
    for i, v in enumerate(np.linspace(0, 1, nv)):
        for j, u in enumerate(np.linspace(0, 1, nu)):
            lift = 0.012 + 0.010 * max(0.0, math.sin(u * 7 + f[0]) * math.sin(v * 5 + f[1])) + 0.045 * max(0.0, 1 - math.hypot((u - 0.93) / 0.12, (v - 0.10) / 0.2))
            G[i, j] = [(u - 0.5) * 3.0, lift, (v - 0.5) * 1.5]
            U[i, j] = [u, v0 + v * 0.5]
    m.sheet('rug', G, W1, both=True, U=U.reshape(-1, 2), thick=0.010)
    B.put(m)
m = Mesh('mat_roll')
m.rod('sack', (-0.85, 0.09, 0), (0.85, 0.09, 0), 0.088, sides=12, C=(1.15, 0.98, 0.70))
m.rod('sack', (-0.858, 0.09, 0), (0.858, 0.09, 0), 0.045, sides=8, C=(0.45, 0.36, 0.25))
for x in (-0.5, 0.45):
    m.tube('rope', [(x, 0.09 + 0.092 * math.sin(a), 0.092 * math.cos(a)) for a in np.linspace(0, 2 * math.pi, 11)], 0.006, 4)
B.put(m)
m = Mesh('tea_tray')
m.lathe('alu', [(0.0, 0.010), (0.21, 0.010), (0.235, 0.030), (0.245, 0.032), (0.243, 0.026), (0.215, 0.002), (0.0, 0.002)], sides=20)
m.lathe('blue', [(0.0, 0.012), (0.050, 0.012), (0.062, 0.030), (0.062, 0.060), (0.045, 0.088), (0.030, 0.098), (0.034, 0.104), (0.020, 0.116), (0.006, 0.122), (0.010, 0.130), (0.0, 0.136)], (-0.06, 0, -0.03), 14)
m.tube('blue', [(-0.002, 0.040, -0.03), (0.030, 0.062, -0.03), (0.046, 0.092, -0.03)], [0.013, 0.009, 0.006], 7)
m.tube('blue', [(-0.105, 0.088, -0.03), (-0.146, 0.090, -0.03), (-0.150, 0.058, -0.03), (-0.120, 0.034, -0.03)], 0.006, 6)
for i in range(4):
    c = (0.055 + 0.055 * (i % 2) + 0.01 * i, 0, 0.045 + 0.055 * (i // 2) - 0.01 * i)
    m.lathe('lampglass', [(0.0, 0.014), (0.017, 0.012), (0.024, 0.066), (0.0225, 0.066), (0.016, 0.018), (0.0, 0.020)], c, 9, (0.95, 0.90, 0.72))
B.put(m)

# --- water, washing, cooking -----------------------------------------------------------------------
m = Mesh('kettle')
prof = [(0.0, 0.0), (0.085, 0.0), (0.105, 0.03), (0.112, 0.07), (0.112, 0.10), (0.108, 0.13), (0.096, 0.16), (0.074, 0.185), (0.055, 0.20), (0.052, 0.235), (0.066, 0.245), (0.0, 0.25)]
lathe_bands(m, 'plain', prof, [(0.80, 0.76, 0.66), (0.10, 0.34, 0.20), (0.78, 0.60, 0.10), (0.10, 0.34, 0.20), (0.62, 0.10, 0.08), (0.80, 0.76, 0.66)])
m.tube('plain', [(0.09, 0.10, 0), (0.15, 0.14, 0), (0.185, 0.215, 0)], [0.022, 0.015, 0.011], 8, (0.10, 0.34, 0.20))
m.tube('plain', [(-0.05, 0.235, 0), (-0.125, 0.225, 0), (-0.150, 0.165, 0), (-0.108, 0.10, 0)], 0.010, 6, (0.78, 0.60, 0.10))
B.put(m)
m = Mesh('basin')
m.lathe('plain', [(0.0, 0.0), (0.20, 0.0), (0.225, 0.012), (0.30, 0.145), (0.325, 0.150), (0.322, 0.142), (0.292, 0.138), (0.215, 0.014), (0.0, 0.012)], sides=22)
B.put(m)
m = Mesh('bucket')
m.lathe('plain', [(0.0, 0.0), (0.105, 0.0), (0.140, 0.265), (0.152, 0.270), (0.150, 0.262), (0.134, 0.258), (0.100, 0.010), (0.0, 0.010)], sides=18)
m.tube('steel', [(0.146 * math.cos(a), 0.262 + 0.02 * 0 - 0.10 * math.sin(a) * 0.9, 0.146 * math.sin(a)) for a in np.linspace(0, math.pi, 13)], 0.004, 5)
B.put(m)
m = Mesh('pot')
m.lathe('alu', [(0.0, 0.0), (0.150, 0.0), (0.178, 0.02), (0.186, 0.09), (0.180, 0.165), (0.194, 0.172), (0.190, 0.176), (0.150, 0.196), (0.06, 0.212), (0.012, 0.216), (0.014, 0.236), (0.0, 0.240)], sides=20, C=(0.85, 0.83, 0.80))
for s in (-1, 1):
    m.tube('alu', [(s * 0.180, 0.135, -0.04), (s * 0.222, 0.138, -0.03), (s * 0.222, 0.138, 0.03), (s * 0.180, 0.135, 0.04)], 0.008, 6)
B.put(m)
m = Mesh('counter')
for x in (-0.87, 0.0, 0.87):
    m.box('plaster' if False else 'concrete', (x, 0.41, -0.01), (0.10, 0.82, 0.54), 0.004)
m.box('concrete', (0, 0.855, 0.0), (1.86, 0.07, 0.58), 0.006)
for i in range(12):                                         # a front row of white tiles
    m.box('plain', (-0.853 + i * 0.155, 0.855, 0.293), (0.150, 0.075, 0.008), 0.002, (0.70, 0.71, 0.68) if rng.random() > 0.2 else (0.42, 0.38, 0.32))
m.box('alu', (0.42, 0.893, 0.02), (0.56, 0.012, 0.44), 0.003)
m.box('irongrey', (0.42, 0.896, 0.02), (0.44, 0.010, 0.32), 0.02)
m.tube('steel', [(0.42, 0.89, -0.22), (0.42, 1.10, -0.22), (0.42, 1.14, -0.16), (0.42, 1.10, -0.10)], 0.011, 7)
B.put(m)
m = Mesh('toilet')
m.box('plain', (0, 0.03, 0), (0.56, 0.06, 0.72), 0.02, (0.62, 0.61, 0.56))
m.box('irongrey', (0, 0.058, -0.10), (0.13, 0.010, 0.34), 0.03)
for s in (-1, 1):
    m.box('plain', (s * 0.155, 0.068, 0.0), (0.12, 0.022, 0.30), 0.008, (0.70, 0.69, 0.64))
B.put(m)
m = Mesh('fridge')
m.box('white', (0, 0.76, 0), (0.58, 1.46, 0.56), 0.02)
m.box('white', (0, 0.53, 0.295), (0.57, 0.96, 0.05), 0.012)
m.box('white', (0, 1.26, 0.295), (0.57, 0.46, 0.05), 0.012)
for y in (0.92, 1.12):
    m.box('steel', (-0.235, y, 0.335), (0.022, 0.16, 0.03), 0.006)
m.box('irongrey', (0, 0.025, 0.0), (0.54, 0.05, 0.50), 0.004)
B.put(m)

# an iron bed: two frames of bent pipe, rails, a net of flat iron (its head towards -z)
m = Mesh('bed_iron')
for z, h in ((-0.97, 1.12), (0.97, 0.80)):
    m.tube('white', [(-0.43, 0.0, z), (-0.43, h - 0.16, z), (-0.41, h - 0.06, z), (-0.34, h, z), (0.34, h, z), (0.41, h - 0.06, z), (0.43, h - 0.16, z), (0.43, 0.0, z)], 0.019, 8)
    m.tube('white', [(-0.43, 0.44, z), (0.43, 0.44, z)], 0.013, 6)
    m.tube('white', [(-0.43, h - 0.20, z), (0.43, h - 0.20, z)], 0.011, 6)
    for x in np.linspace(-0.30, 0.30, 5):
        m.tube('white', [(x, 0.44, z), (x, h - 0.20, z)], 0.007, 5)
    for x in (-0.43, 0.43):
        m.rod('rubber', (x, 0.0, z), (x, 0.035, z), 0.024, sides=8)
for x in (-0.42, 0.42):
    m.box('white', (x, 0.44, 0), (0.028, 0.045, 1.92), 0.003)
for z in np.linspace(-0.86, 0.86, 13):
    m.box('steel', (0, 0.445, z), (0.84, 0.004, 0.030), 0.0, (0.75, 0.72, 0.68))
for x in np.linspace(-0.32, 0.32, 5):
    m.box('steel', (x, 0.449, 0), (0.026, 0.004, 1.90), 0.0, (0.75, 0.72, 0.68))
B.put(m)

# --- what holds things ----------------------------------------------------------------------------------
L, D, H = 0.94, 0.50, 0.40
m = Mesh('trunk')
for s, c in (((L, H, 0.012), (0, H / 2, D / 2)), ((L, H, 0.012), (0, H / 2, -D / 2)), ((0.012, H, D), (L / 2, H / 2, 0)), ((0.012, H, D), (-L / 2, H / 2, 0)), ((L, 0.012, D), (0, 0.012, 0))):
    m.box('blue', c, s, 0.002)
for x in (-L / 2, L / 2):
    for z in (-D / 2, D / 2):
        m.box('rust', (x, H / 2, z), (0.045, H, 0.045), 0.004)
for x in (-0.24, 0.24):
    m.box('rust', (x, H / 2, D / 2 + 0.008), (0.05, H, 0.006), 0.001)
    m.box('steel', (x, H - 0.05, D / 2 + 0.018), (0.06, 0.08, 0.014), 0.003)
for x, z, w_, d_, y, c in ((-0.22, 0.0, 0.44, 0.44, 0.10, (0.34, 0.22, 0.20)), (0.23, 0.02, 0.42, 0.42, 0.12, (0.24, 0.28, 0.36)), (-0.12, -0.03, 0.40, 0.34, 0.17, (0.52, 0.47, 0.38)), (0.25, 0.0, 0.34, 0.36, 0.18, (0.36, 0.33, 0.25))):
    pillow(m, 'canvas', (x, y, z), (w_, 0.11, d_), c, yaw=float(rng.normal(0, 0.08)), k=0.30, nu=9, nv=7, soft=0.014)
for s in (-1, 1):
    m.tube('steel', [(s * (L / 2 + 0.012), 0.25, -0.07), (s * (L / 2 + 0.035), 0.22, -0.05), (s * (L / 2 + 0.035), 0.22, 0.05), (s * (L / 2 + 0.012), 0.25, 0.07)], 0.006, 5)
B.put(m)
m = Mesh('trunk_lid')                                    # hung on its back edge, at y = 0.40, z = -0.25
m.at((0, 0, D / 2))
G = np.array([[[x, 0.055 + 0.030 * (1 - (2 * v - 1) ** 2), (v - 0.5) * (D + 0.03)] for x in np.linspace(-L / 2 - 0.012, L / 2 + 0.012, 5)] for v in np.linspace(0, 1, 7)])
m.sheet('blue', G, both=True, thick=0.006)
for z in (-1, 1):
    m.box('blue', (0, 0.028, z * (D / 2 + 0.012)), (L + 0.024, 0.056, 0.006), 0.001)
for x in (-1, 1):
    m.box('blue', (x * (L / 2 + 0.010), 0.030, 0), (0.006, 0.060, D + 0.02), 0.001)
for x in (-0.24, 0.24):
    m.tube('rust', [(x, 0.0 + 0.056 + 0.034 * (1 - (2 * v - 1) ** 2), (v - 0.5) * (D + 0.036)) for v in np.linspace(0, 1, 7)], 0.012, 5)
m.at()
B.put(m)
W, D, H = 1.30, 0.58, 2.00
m = Mesh('wardrobe')
dk = (0.62, 0.52, 0.46)
for s, c in (((W, 0.05, D), (0, 0.055, 0)), ((W + 0.06, 0.05, D + 0.05), (0, H - 0.025, 0.01)), ((0.025, H - 0.05, D), (-W / 2 + 0.012, H / 2, 0)), ((0.025, H - 0.05, D), (W / 2 - 0.012, H / 2, 0)), ((W, H - 0.05, 0.012), (0, H / 2, -D / 2 + 0.006)), ((0.02, H - 0.12, D - 0.04), (0.10, H / 2, -0.01))):
    m.box('wood', c, s, 0.003, dk)
for y in (0.48, 0.90, 1.32, 1.70):
    m.box('wood', (0.37, y, -0.01), (0.52, 0.018, D - 0.05), 0.002, dk)
m.rod('steel', (-W / 2 + 0.02, 1.78, 0), (0.10, 1.78, 0), 0.012, sides=7)
for x, c, w in ((-0.47, (0.20, 0.26, 0.40), 0.34), (-0.30, (0.55, 0.50, 0.42), 0.38), (-0.12, (0.33, 0.12, 0.13), 0.32)):   # what still hangs
    G = np.array([[[x + 0.018 * math.sin(t * 9 + v * 5 + x * 20) + 0.012, 1.74 - v * 1.02 * (0.92 + 0.05 * math.sin(t * 6)), (t - 0.5) * w * (0.75 + 0.35 * min(1.0, v * 4))] for t in np.linspace(0, 1, 9)] for v in np.linspace(0, 1, 9)])
    m.sheet('canvas', G, c, both=True, thick=0.03)
for x in (-W / 2 + 0.06, W / 2 - 0.06):
    for z in (-D / 2 + 0.05, D / 2 - 0.05):
        m.box('wood', (x, 0.015, z), (0.05, 0.03, 0.05), 0.002, dk)
B.put(m)
for n, s in (('wardrobe_l', 1), ('wardrobe_r', -1)):    # hung at x = -+0.638, z = 0.29
    m = Mesh(n)
    m.box('wood', (s * 0.317, 1.01, 0.011), (0.632, 1.86, 0.020), 0.002, (0.86, 0.72, 0.62))
    for x, w in ((s * 0.045, 0.07), (s * 0.592, 0.07)):
        m.box('wood', (x, 1.01, 0.026), (w, 1.84, 0.012), 0.002, dk)
    for y in (0.12, 0.98, 1.90):
        m.box('wood', (s * 0.317, y, 0.026), (0.62, 0.07, 0.012), 0.002, dk)
    m.box('alu', (s * 0.560, 1.10, 0.050), (0.014, 0.15, 0.020), 0.004)
    B.put(m)
m = Mesh('blankets')
y = 0.0
for i, (mat, c, h) in enumerate((('check', (0.9, 0.55, 0.45), 0.10), ('canvas', (0.42, 0.10, 0.11), 0.09), ('check2', W1, 0.08), ('damask', (0.55, 0.42, 0.16), 0.10), ('canvas', (0.16, 0.20, 0.34), 0.07))):
    pillow(m, mat, (rng.normal(0, 0.012), y + h / 2, rng.normal(0, 0.012)), (0.74 - 0.03 * i, h * 1.12, 0.46 - 0.015 * i), c, rng.normal(0, 0.05), 0.22, 11, 7, 0.006)
    y += h * 0.96
B.put(m)
m = Mesh('shelf_wall')
m.box('planks', (0, 0.0, 0.0), (0.95, 0.028, 0.24), 0.003)
for x in (-0.36, 0.36):
    m.box('steel', (x, -0.09, -0.112), (0.022, 0.16, 0.004), 0.001)
    m.tube('steel', [(x, -0.165, -0.108), (x, -0.016, 0.085)], 0.006, 5)
    m.box('steel', (x, -0.017, -0.01), (0.022, 0.005, 0.20), 0.001)
B.put(m)
m = Mesh('curtain')
G = np.zeros((19, 25, 3))
for i, v in enumerate(np.linspace(0, 1, 19)):
    for j, u in enumerate(np.linspace(0, 1, 25)):
        fold = math.sin(u * 21 + 0.6 * math.sin(v * 3)) * (0.035 + 0.02 * v)
        G[i, j] = [(u - 0.5) * (1.30 - 0.22 * v * (1 - v) * 2), -v * 1.75 - 0.05 * math.sin(u * 17) * v, fold + 0.05 * math.sin(v * 4 + u * 3) * v]
G[14:, 15:20] = G[14:15, 15:20] + (G[14:, 15:20] - G[14:15, 15:20]) * 0.15      # torn away
m.sheet('canvas', G, W1, both=True, thick=0.003)
m.rod('steel', (-0.78, 0.02, 0), (0.78, 0.02, 0), 0.011, sides=7)
B.put(m)
m = Mesh('bulb_wire')                                    # from the ceiling at y = 0
m.lathe('plain', [(0.0, 0.0), (0.045, 0.0), (0.040, -0.022), (0.0, -0.026)][::-1], sides=10, C=(0.75, 0.74, 0.70))
m.tube('rubber', [(0, -0.02, 0), (0.012, -0.30, 0.004), (0.004, -0.62, 0.0)], 0.0035, 5)
m.lathe('rubber', [(0.0, -0.70), (0.017, -0.70), (0.019, -0.65), (0.010, -0.62), (0.0, -0.62)], (0.004, 0, 0), 9)
m.lathe('lampglass', [(0.0, -0.80), (0.018, -0.795), (0.030, -0.768), (0.026, -0.735), (0.014, -0.705), (0.0, -0.700)], (0.004, 0, 0), 10, (0.9, 0.85, 0.7))
B.put(m)

# --- door leaves: hung on x = 0, 1.10 and 1.02 m wide --------------------------------------------------------
m = Mesh('leaf_steel')
W, H = 1.10, 2.14
m.box('plain', (W / 2, H / 2, 0), (W, H, 0.012), 0.0)
for x in (0.022, W - 0.022, W / 2):
    for z in (-1, 1):
        m.box('plain', (x, H / 2, z * 0.018), (0.044, H, 0.026), 0.004)
for y in (0.022, 0.72, 1.42, H - 0.022):
    for z in (-1, 1):
        m.box('plain', (W / 2, y, z * 0.018), (W, 0.044, 0.026), 0.004)
for i in range(2):                                        # pressed diamonds in the lower panels
    x = 0.29 + i * 0.52
    for z in (-1, 1):
        for y, s in ((0.37, 0.17), (1.07, 0.17)):
            P = [[x, y + s * 1.3, z * 0.007], [x + s, y, z * 0.007], [x, y - s * 1.3, z * 0.007], [x - s, y, z * 0.007], [x, y, z * 0.030]]
            m.flat('plain', P, [[0, 1, 4], [1, 2, 4], [2, 3, 4], [3, 0, 4]], W1, out=(x, y, 0))
for i in range(5):                                        # a barred light at the top
    m.rod('steel', (0.10 + i * 0.09, 1.46, 0.014), (0.10 + i * 0.09, 2.08, 0.014), 0.006, sides=5)
m.box('steel', (W - 0.10, 1.03, 0.04), (0.12, 0.17, 0.035), 0.006)
for z in (-1, 1):
    m.tube('steel', [(W - 0.09, 1.05, z * 0.03), (W - 0.09, 1.05, z * 0.075), (W - 0.20, 1.05, z * 0.075)], 0.009, 6)
B.put(m)
m = Mesh('leaf_wood')
W, H = 1.02, 2.08
m.box('wood', (W / 2, H / 2, 0), (W, H, 0.036), 0.003)
for z in (-1, 1):
    for y, h in ((0.52, 0.74), (1.46, 0.92)):
        for x in (0.285, 0.735):
            for dy in (-h / 2, h / 2):
                m.box('wood', (x, y + dy, z * 0.021), (0.36, 0.028, 0.014), 0.004, (0.8, 0.8, 0.8))
            for dx in (-0.166, 0.166):
                m.box('wood', (x + dx, y, z * 0.021), (0.028, h, 0.014), 0.004, (0.8, 0.8, 0.8))
    m.box('alu', (W - 0.065, 1.02, z * 0.022), (0.036, 0.20, 0.008), 0.003)
    m.tube('alu', [(W - 0.065, 1.06, z * 0.022), (W - 0.065, 1.06, z * 0.062), (W - 0.175, 1.058, z * 0.064)], 0.0085, 6)
B.put(m)

# --- worth taking: each about as big as what a hand picks up ------------------------------------------------------
m = Mesh('take_rounds')
m.box('cardboard_' if False else 'canvas', (0, 0.030, 0), (0.115, 0.060, 0.075), 0.002, (0.42, 0.36, 0.22))
m.box('plain', (0, 0.034, 0.0385), (0.070, 0.026, 0.001), 0, (0.10, 0.10, 0.09))
for i in range(5):
    c = (-0.036 + i * 0.018, 0.0, 0.062 + 0.006 * (i % 2))
    m.rod('plain', (c[0], 0.0055, c[2]), (c[0] + 0.004, 0.0055, c[2] + 0.034), 0.0052, sides=8, C=(0.55, 0.36, 0.12))
    m.rod('plain', (c[0] + 0.004, 0.0055, c[2] + 0.034), (c[0] + 0.0055, 0.0055, c[2] + 0.050), 0.0040, 0.0008, 8, C=(0.48, 0.22, 0.10))
B.put(m)
m = Mesh('take_magazine')
pts = [(0.0, 0.016, 0.0), (0.010, 0.016, 0.055), (0.030, 0.016, 0.108), (0.060, 0.016, 0.158), (0.098, 0.016, 0.200)]
for i in range(4):
    a, b = np.array(pts[i]), np.array(pts[i + 1])
    m.box('plain', (a + b) / 2, (0.060, 0.026, np.linalg.norm(b - a) * 1.10), 0.004, (0.055, 0.050, 0.045), yaw=math.atan2(b[0] - a[0], b[2] - a[2]))
B.put(m)
m = Mesh('take_medicine')
m.box('plain', (0, 0.035, 0), (0.17, 0.07, 0.11), 0.006, (0.78, 0.77, 0.72))
m.box('plain', (0, 0.036, 0), (0.172, 0.018, 0.112), 0.004, (0.10, 0.36, 0.22))
m.rod('canvas', (0.045, 0.024, 0.085), (0.105, 0.024, 0.085), 0.024, sides=12, C=(0.86, 0.84, 0.78))
B.put(m)
m = Mesh('take_water')
m.lathe('lampglass', [(0.0, 0.0), (0.042, 0.0), (0.045, 0.012), (0.043, 0.07), (0.046, 0.10), (0.043, 0.14), (0.045, 0.20), (0.030, 0.245), (0.014, 0.265), (0.014, 0.275), (0.0, 0.275)], sides=12, C=(0.62, 0.74, 0.76))
m.lathe('plain', [(0.0, 0.273), (0.017, 0.273), (0.017, 0.294), (0.0, 0.296)], sides=10, C=(0.10, 0.24, 0.50))
m.lathe('plain', [(0.0462, 0.095), (0.0462, 0.165)], sides=12, C=(0.55, 0.66, 0.72))
B.put(m)
m = Mesh('take_food')                                     # a tin, dates in a sack, a cone of sugar in its blue paper
m.lathe('alu', [(0.0, 0.0), (0.050, 0.0), (0.050, 0.004), (0.048, 0.006), (0.048, 0.104), (0.050, 0.106), (0.050, 0.110), (0.0, 0.108)], (-0.06, 0, 0), 14)
m.lathe('plain', [(0.0485, 0.010), (0.0485, 0.100)], (-0.06, 0, 0), 14, (0.55, 0.13, 0.09))
m.lathe('plain', [(0.0, 0.0), (0.052, 0.0), (0.050, 0.03), (0.022, 0.19), (0.010, 0.205), (0.0, 0.206)], (0.06, 0, 0.01), 10, (0.10, 0.16, 0.38))
B.put(m)
m = Mesh('take_tea')
m.box('plain', (0, 0.05, 0), (0.085, 0.10, 0.055), 0.002, (0.14, 0.32, 0.16))
m.box('plain', (0, 0.055, 0.0278), (0.060, 0.045, 0.001), 0, (0.74, 0.62, 0.22))
B.put(m)
m = Mesh('take_battery')
m.box('plain', (0, 0.085, 0), (0.24, 0.17, 0.17), 0.008, (0.07, 0.07, 0.075))
m.box('plain', (0, 0.178, 0), (0.235, 0.016, 0.165), 0.005, (0.30, 0.07, 0.06))
for x in (-0.085, 0.085):
    m.rod('alu', (x, 0.18, 0.055), (x, 0.202, 0.055), 0.010, 0.008, 9)
m.tube('rubber', [(-0.10, 0.185, 0), (-0.09, 0.22, 0), (0.09, 0.22, 0), (0.10, 0.185, 0)], 0.007, 6)
B.put(m)
# --- heaps of what has come down: one metre wide each way, one high; the game stretches them. Built at the size most
# of them have (2.2 m across half, 0.8 m high), so that the blocks in them keep their shape -------------------------
sys.path.insert(0, here)
from shape import noise2                                # noqa: E402

BIG = np.array([2.2, 0.8, 2.2])
PAINT = [(0.86, 0.80, 0.66), (0.80, 0.62, 0.50), (0.62, 0.72, 0.76), (0.84, 0.83, 0.80), (0.78, 0.74, 0.52), (0.66, 0.74, 0.64)]
for k in range(5):
    m = Mesh('heap_%d' % k)
    n = 17
    t = np.linspace(-1, 1, n)
    X, Z = np.meshgrid(t * (0.55 + 0.45 * np.abs(t)), t * (0.55 + 0.45 * np.abs(t)))

    def high(x, z):
        q = np.sqrt(np.asarray(x) ** 2 + np.asarray(z) ** 2)
        return np.clip(1 - q * (0.90 + 0.35 * noise2(np.asarray(x) * 2.1, np.asarray(z) * 2.1, 60 + k)), 0, 1) ** 1.25 * (0.42 + 0.75 * noise2(np.asarray(x) * 4.2, np.asarray(z) * 4.2, 70 + k))
    H = high(X, Z)
    G = np.stack([X, np.where(H < 0.035, -0.45, H), Z], -1)
    # the corners of the square lie under the ground: left out
    P = G.reshape(-1, 3)
    V = G * BIG
    N = np.cross(np.gradient(V, axis=0), np.gradient(V, axis=1)).reshape(-1, 3) / BIG
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    i = np.arange(n * n).reshape(n, n)
    Q = np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 4)
    Q = Q[(P[Q][:, :, 1] > -0.4).any(1)]
    m.add('heap', P, N, np.concatenate([Q[:, [0, 1, 2]], Q[:, [0, 2, 3]]]), P[:, [0, 2]])
    w = Mesh('pieces')                                    # in metres; brought to the heap's own measure below
    paint = PAINT[k]
    for j in range(64):
        q, a = math.sqrt(rng.uniform(0.0, 0.92)), rng.uniform(0, 2 * math.pi)
        x, z = q * math.cos(a), q * math.sin(a)
        y = float(high(np.array([x]), np.array([z]))[0]) * BIG[1]
        c = (x * BIG[0], y + rng.uniform(-0.05, 0.07), z * BIG[2])
        u = rng.random()
        turn = dict(yaw=rng.uniform(0, 6.28), pitch=rng.normal(0, 0.42), roll=rng.normal(0, 0.42) + (math.pi / 2 if rng.random() < 0.3 else 0))
        g = rng.uniform(0.62, 0.92)
        if u < 0.42:                                    # a block, whole or broken
            w.box('broken', c, (rng.choice([0.40, 0.40, 0.27, 0.18]), 0.19, 0.15), 0.0, (g, g * 0.98, g * 0.94), **turn)
        elif u < 0.62:                                  # some that still hold together, plaster on one side
            L, D = rng.uniform(0.55, 1.15), rng.uniform(0.38, 0.78)
            R = kit.rot(turn['yaw'], turn['pitch'] * 0.8, rng.normal(0, 0.3))
            w.box('broken', c, (L, 0.14, D), 0.0, (g, g * 0.98, g * 0.94), turn['yaw'], turn['pitch'] * 0.8, 0.0)
            f = R @ np.array([0, 0.077, 0]) * 0 + kit.rot(turn['yaw'], turn['pitch'] * 0.8, 0.0) @ np.array([rng.uniform(-0.04, 0.04), 0.078, rng.uniform(-0.03, 0.03)])
            w.box('trim', np.array(c) + f, (L * 0.86, 0.016, D * 0.84), 0.0, tuple(np.array(paint) * rng.uniform(0.62, 0.85)), turn['yaw'], turn['pitch'] * 0.8, 0.0)
        elif u < 0.74:                                  # a floor's concrete, its iron out
            L, D = rng.uniform(0.35, 0.85), rng.uniform(0.3, 0.6)
            w.box('concrete', c, (L, 0.13, D), 0.0, (g, g, g * 0.97), turn['yaw'], turn['pitch'], 0.0)
            for h in range(2):
                d = kit.rot(turn['yaw'], turn['pitch'], 0) @ np.array([1.0, 0, rng.uniform(-0.3, 0.3)])
                e = np.array(c) + d * L * 0.5
                w.tube('rust', [e, e + d * 0.16 + [0, 0.02, 0], e + d * 0.30 + rng.normal(0, 0.05, 3), e + d * 0.42 + rng.normal(0, 0.09, 3)], 0.007, 4)
        else:                                           # lumps
            r_ = rng.uniform(0.05, 0.15)
            w.box('broken', c, (r_ * rng.uniform(1.0, 2.0), r_ * rng.uniform(0.7, 1.3), r_ * rng.uniform(1.0, 1.6)), 0.0, (g, g * 0.98, g * 0.95), **turn)
    for mat, (P_, N_, U_, T_, C_, X_) in w.parts.items():
        m.parts[mat] = ([p_ / BIG for p_ in P_], [n_ / BIG / np.maximum(np.linalg.norm(n_ / BIG, axis=1, keepdims=True), 1e-9) for n_ in N_], U_, T_, C_, X_)
    B.put(m)
B.save(os.path.join(OUT, 'inside.glb'))
print(len(B.meshes), 'pieces')

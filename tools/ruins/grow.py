"""What grows, or grew, in the ruins: reed-mace in the marsh (two clumps) and
date palms that have died standing. Uses tools/zeina/trees.py's own palm.
Usage: python3 grow.py <folder with the polyhaven-models-* clones>  (writes ruin_plants.glb)"""
import math
import os
import sys

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
zeina = os.path.join(here, '../zeina')
SRC = open(os.path.join(zeina, 'trees.py')).read().rsplit('\nstreet_tree(); bushes()', 1)[0]
__file__ = os.path.join(zeina, 'trees.py')
exec(compile(SRC, 'trees', 'exec'))


def reeds(name, seed, count, heads):
    rng = np.random.default_rng(seed)
    P, N, U, T, C = [], [], [], [], []
    for i in range(count):
        a, d = rng.uniform(0, 6.28), 0.42 * math.sqrt(rng.random())
        foot = np.array([math.cos(a) * d, 0.0, math.sin(a) * d])
        yaw = a + rng.normal(0, 0.9)
        out = np.array([math.cos(yaw), 0, math.sin(yaw)])
        sd = np.array([-math.sin(yaw), 0, math.cos(yaw)])
        h = rng.uniform(1.25, 2.25)
        lean = rng.uniform(0.05, 0.42)
        w = rng.uniform(0.010, 0.016)
        dry = rng.random() < 0.38
        base = np.array([0.52, 0.42, 0.22]) if dry else np.array([0.24, 0.31, 0.12])
        base = base * rng.uniform(0.75, 1.2)
        bent = rng.random() < 0.16
        k = 5
        for j in range(k):
            t = j / (k - 1)
            y = h * (t if not bent or t < 0.6 else 0.6 + (t - 0.6) * -0.55)
            p = foot + out * lean * h * t ** 2.1 + np.array([0, y, 0])
            ww = w * (1 - t) ** 0.6 + 0.001
            n = np.cross(sd, np.array([0, 1.0, 0]) + out * lean * 2 * t)
            n /= np.linalg.norm(n)
            for s in (-1, 1):
                P.append(p + sd * s * ww)
                N.append(n + sd * s * 0.35)
                U.append([0, 0])
                c = base * (0.55 + 0.55 * t) + np.array([0.16, 0.12, 0.03]) * t ** 3
                C.append([*c, t * 0.9])
            if j:
                z = len(P) - 4
                T += [[z, z + 1, z + 3], [z, z + 3, z + 2]]
    for i in range(heads):
        a, d = rng.uniform(0, 6.28), 0.30 * math.sqrt(rng.random())
        foot = np.array([math.cos(a) * d, 0.0, math.sin(a) * d])
        yaw = rng.uniform(0, 6.28)
        lean = np.array([math.cos(yaw), 0, math.sin(yaw)]) * rng.uniform(0.02, 0.16)
        h = rng.uniform(1.6, 2.2)
        prof = [(0.0, 0.0035), (h * 0.80, 0.0035), (h * 0.805, 0.013), (h * 0.80 + 0.15, 0.014), (h * 0.80 + 0.17, 0.002), (h * 0.80 + 0.27, 0.0015)]
        col = [(0.40, 0.36, 0.18), (0.40, 0.36, 0.18), (0.20, 0.10, 0.05), (0.22, 0.12, 0.06), (0.45, 0.36, 0.2), (0.5, 0.42, 0.25)]
        for j, (y, r) in enumerate(prof):
            for q in range(5):
                b = 2 * math.pi * q / 5
                o = np.array([math.cos(b), 0, math.sin(b)])
                P.append(foot + lean * h * (y / h) ** 2 + np.array([0, y, 0]) + o * r)
                N.append(o)
                U.append([0, 0])
                C.append([*col[j], y / h * 0.9])
            if j:
                z = len(P) - 10
                for q in range(5):
                    e = (q + 1) % 5
                    T += [[z + q, z + e, z + 5 + e], [z + q, z + 5 + e, z + 5 + q]]
    N = np.array(N)
    N /= np.linalg.norm(N, axis=1, keepdims=True)
    put(name, [('reed', P, N, U, T, C)])


reeds('reeds_a', 3, 30, 5)
reeds('reeds_b', 9, 22, 2)
palm('palm_dead', 51, 6.0, 0, 13, (0.35, -0.3))
doc = {'asset': {'version': '2.0', 'generator': 'grow.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(NODES)))}], 'nodes': NODES, 'meshes': MESHES, 'materials': [{'name': m, 'doubleSided': True} for m in MATS]}
save(G, os.path.join(OUT, 'ruin_plants.glb'), doc)
print('ruin_plants.glb %.2f MB' % (os.path.getsize(os.path.join(OUT, 'ruin_plants.glb')) / 1e6))

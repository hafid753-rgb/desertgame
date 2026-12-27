"""Is the Sheraton's shell closed? The game does not draw the back of a face, so a
wall without its other side, a roof with a hole or a face that was put in the
wrong way round lets one look into the building or right through it. Three checks:

  1. faces whose front points against their own light (wound the wrong way round)
  2. holes in the roofs, seen from straight above
  3. from hundreds of places round the hotel, on its terraces, in its arcades and
     on its roofs, 60,000 looks each: where is the first thing one meets the BACK
     of a face? Such a look has come through a gap; the gaps are listed.

Usage: python3 shell_check.py [places, 300] [gaps to list, 12]      (12 s; needs embreex)
Ends with 0 if nothing is wrong. A look in ten thousand that slips between two
corners a millimetre apart is let pass: nobody sees it."""
import os
import sys
from collections import Counter

import numpy as np
import shapely
from embreex import rtcore_scene
from embreex.mesh_construction import TriangleMesh
from scipy import ndimage
from shapely.geometry import Point
from shapely.ops import unary_union

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '../ruins')]
import sheraton_grounds as G  # noqa: E402
from standalone import HOTEL, surfaces  # noqa: E402

THIN = {'Lattice', 'Vitre', 'Pane', 'Basin', 'Glass'}          # one looks through these, or they have one side only and a room drawn in it
LET = 1e-4                                                     # so many looks may slip through
# where one can stand besides the open ground: U, U, V, V, height of the eyes, how many places
STANDS = ((26.8, 31.9, 33, 79, 1.7, 14), (14.5, 32, 22.8, 27.9, 1.7, 6), (33, 37.5, 69, 79, 1.7, 5), (24.8, 31.8, -16, -5, 1.7, 6), (25.3, 31.4, -4.2, -0.2, 1.7, 3), (-13, -5.6, -1.2, 2.6, 1.7, 3), (107.5, 117, -13, -2, 1.7, 5),
          (108.2, 114.4, -1, 4.0, 1.7, 3), (32.8, 37.8, 52, 58, 1.7, 3), (-12, -6.6, 3.6, 7.8, 1.7, 2), (-18, 13, 23, 28, 10.4, 5), (27, 32, 34, 79, 10.4, 5), (-14, 14, -1.3, -0.3, 10.4, 4), (38, 54, 69, 73, 10.4, 3),
          (0, 42, 1, 21, 35.2, 10), (33, 54, 23, 58, 35.2, 10), (-12, -5, 1, 8, 30.4, 3), (33, 53, 60, 68, 30.4, 4), (73, 129, -1, 19, 10.4, 6), (71, 129, 22, 55, 11.7, 8), (20, 31, 14, 34, 30.4, 8))


def unit(x):
    return x / np.maximum(np.linalg.norm(x, axis=-1, keepdims=True), 1e-12)


class Shell:
    """All triangles of the hotel and its land (X = U, Y up, Z = -V), to be looked at."""

    def __init__(self):
        V, N, K, self.names, self.wrong = [], [], [], [], []
        for f in ['near_' + c for c in 'abfgcde'] + ['both_ground']:
            for name, a in surfaces(os.path.join(HOTEL, f + '.ruin'))[1].items():
                P = a['P'][a['T']]
                g = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
                area = np.linalg.norm(g, axis=1) / 2
                against = (g * a['N'][a['T']].mean(1)).sum(1) < 0
                self.wrong.append((float(area[against].sum()), f, name))
                V.append(P)
                N.append(unit(g))
                K += [len(self.names)] * len(P)
                self.names.append((f, name))
        self.V, self.N, self.K = np.concatenate(V).astype(np.float32), np.concatenate(N), np.array(K)
        self.scene = rtcore_scene.EmbreeScene()
        self.mesh = TriangleMesh(self.scene, self.V)
        self.A, self.E1, self.E2 = self.V[:, 0], self.V[:, 1] - self.V[:, 0], self.V[:, 2] - self.V[:, 0]
        self.lo, self.hi = self.V.min(1) - 0.03, self.V.max(1) + 0.03
        self.order = np.argsort(self.lo[:, 0])

    def look(self, o, d):
        """The first triangle on each way (-1: none) and how far off it is."""
        r = self.scene.run(np.asarray(o, np.float32), np.asarray(d, np.float32), output=1)
        return r['primID'], r['tfar']

    def twin(self, q, j):
        """Does another face lie at the same place and look the other way?"""
        c = self.order[:np.searchsorted(self.lo[self.order, 0], q[0])]
        c = c[(self.hi[c] >= q).all(1) & (self.lo[c] <= q).all(1)]
        c = c[(np.abs(((q - self.A[c]) * self.N[c]).sum(1)) < 0.03) & (self.N[c] @ self.N[j] < -0.7)]
        w, a, b = q - self.A[c], self.E1[c], self.E2[c]
        aa, ab, bb, wa, wb = (a * a).sum(1), (a * b).sum(1), (b * b).sum(1), (w * a).sum(1), (w * b).sum(1)
        n = np.maximum(aa * bb - ab * ab, 1e-12)
        s, t = (bb * wa - ab * wb) / n, (aa * wb - ab * wa) / n
        return bool(((s > -0.02) & (t > -0.02) & (s + t < 1.02)).any())


def holes(sh):
    """Places inside a building's outline where one looks deeper than its lowest roof."""
    x, z = np.meshgrid(np.arange(-20, 140, 0.25), np.arange(-82, 12, 0.25))
    o = np.stack([x.ravel(), np.full(x.size, 80.0), z.ravel()], 1)
    i, t = sh.look(o, np.tile([[0.0, -1.0, 0.0]], (len(o), 1)))
    high = np.where(i >= 0, 80 - t, -99).reshape(x.shape)
    out = []
    for name, outline, lowest in (('hotel', G.FOOT_H, 6.5), ('conference centre', G.FOOT_C, 4.0)):
        lab, n = ndimage.label(shapely.contains_xy(outline.buffer(-0.35), x, -z) & (high < lowest))
        for k in range(1, n + 1):
            q = lab == k
            if q.sum() > 1:
                out.append('%s: U %.1f..%.1f V %.1f..%.1f, %.1f m2, one sees down to %.1f m' % (name, x[q].min(), x[q].max(), -z[q].max(), -z[q].min(), q.sum() / 16, high[q].min()))
    return out


def eyes(n, rng):
    solid, out = unary_union([G.FOOT_H, G.FOOT_C]).buffer(1.0), []
    while len(out) < n:
        a, r, y = rng.uniform(0, 2 * np.pi), rng.uniform(5, 150), rng.choice([0.0, 1.7, 1.7, 12, 30, 60, 110])
        q = 40 + r * np.cos(a), y, -25 + r * np.sin(a)
        if y > 45 or not solid.contains(Point(q[0], -q[2])):
            out.append(q)
    for u0, u1, v0, v1, y, k in STANDS:
        out += [(rng.uniform(u0, u1), y, -rng.uniform(v0, v1)) for _ in range(k)]
    return np.array(out, np.float32)


def through(sh, places):
    """How many looks, and those that meet a back: (eye, where, how often)."""
    rng, looks, seen, n = np.random.default_rng(3), 0, {}, 60000
    for e in eyes(places, rng):
        # not from under the land or from inside a wall
        (i, j), _ = sh.look(np.repeat(e[None], 2, 0), [[0, -1, 0], [0, 1, 0]])
        q = rng.normal(size=(200, 3))
        k, _ = sh.look(np.repeat(e[None], 200, 0), q)
        if i < 0 or sh.N[i][1] < 0 or (j >= 0 and sh.N[j][1] > 0) or ((sh.N[k[k >= 0]] * q[k >= 0]).sum(1) > 0).mean() > 0.25:
            continue
        d = unit(np.stack([rng.uniform(-22, 135, n), rng.uniform(-2.5, 43, n), rng.uniform(-90, 14, n)], 1) - e)
        i, t = sh.look(np.repeat(e[None], n, 0), d)
        looks += int((i >= 0).sum())
        for k in np.nonzero((i >= 0) & ((sh.N[i] * d).sum(1) > 0.02))[0]:
            if sh.names[sh.K[i[k]]][1] not in THIN:
                f = seen.setdefault((int(i[k]), *np.round((e + d[k] * t[k]) / 2).astype(int)), [e + d[k] * t[k], Counter()])
                f[1][tuple(e.tolist())] += 1
    return looks, [(np.array(e), f[0].astype(float), m) for (j, *_), f in seen.items() if not sh.twin(f[0].astype(float), j) for e, m in f[1].items()]


def gaps(sh, bad):
    """Where the looks slipped through: round each a ring of others; what those meet, from its front and nearer, is the gap's edge."""
    if not bad:
        return []
    rng = np.random.default_rng(9)
    E, Q, M = (np.array(x) for x in zip(*bad))
    far = np.linalg.norm(Q - E, axis=1)
    D, at = unit(Q - E), np.zeros(len(E))
    for wide in (0.0015, 0.004, 0.01, 0.025):
        for _ in range(6):
            w = rng.normal(size=D.shape)
            d = unit(D + unit(w - (w * D).sum(1)[:, None] * D) * wide)
            i, t = sh.look(E, d)
            ok = (i >= 0) & ((sh.N[i] * d).sum(1) < 0) & (t < far - 0.05) & (at == 0)
            at[ok] = t[ok]
    out = {}
    for p, m in zip((E + D * at[:, None])[at > 0], M[at > 0]):
        g = out.setdefault(tuple(np.round(p).astype(int)), [0, p])
        g[0] += int(m)
    return sorted(out.values(), key=lambda g: -g[0])


def main():
    a = [int(x) for x in sys.argv[1:]]
    sh = Shell()
    print(len(sh.V), 'triangles')
    wrong = [w for w in sh.wrong if w[0] > 0.02]
    print('1. the wrong way round:', ', '.join('%.2f m2 in %s %s' % w for w in wrong) or 'none')
    h = holes(sh)
    print('2. holes in the roofs:', '\n     '.join(h) or 'none')
    looks, bad = through(sh, a[0] if a else 300)
    n = int(sum(m for _, _, m in bad))
    print('3. %d of %s looks meet the back of a face (%.4f %%)' % (n, format(looks, ','), 100 * n / looks))
    for k, p in gaps(sh, bad)[:a[1] if len(a) > 1 else 12]:
        print('     %3d through a gap near U %.1f h %.1f V %.1f' % (k, p[0], p[1], -p[2]))
    return 1 if wrong or h or n > looks * LET else 0


if __name__ == '__main__':
    sys.exit(main())

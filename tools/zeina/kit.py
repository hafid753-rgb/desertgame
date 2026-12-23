"""A small modelling kit in numpy: parts with bevels, tubes, sheets and lathes,
box-mapped in metres (a material's `tile`), written into one GLB of named
meshes. Axes: x right, y up, z towards the viewer; triangles are turned to
their normals here."""
import json, math, os, struct, sys
import numpy as np
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(here, '../agls'))
from to_gltf import Glb
TILE = {}


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    cy, sy, cp, sp, cr, sr = math.cos(yaw), math.sin(yaw), math.cos(pitch), math.sin(pitch), math.cos(roll), math.sin(roll)
    return np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]]) @ np.array([[1, 0, 0], [0, cp, -sp], [0, sp, cp]]) @ np.array([[cr, -sr, 0], [sr, cr, 0], [0, 0, 1]])


class Mesh:
    def __init__(self, name):
        self.name, self.parts, self.M, self.O = name, {}, np.eye(3), np.zeros(3)

    def at(self, o=(0, 0, 0), yaw=0.0, pitch=0.0, roll=0.0):
        """The frame the next parts are built in."""
        self.O, self.M = np.array(o, float), rot(yaw, pitch, roll); return self

    def add(self, mat, P, N, T, U=None, C=(1, 1, 1)):
        P, N, T = np.asarray(P, float), np.asarray(N, float), np.asarray(T, int).reshape(-1, 3)
        n = N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
        if U is None:       # box mapping, by the face's own direction
            fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); ax = np.abs(fn).argmax(1); tile = TILE.get(mat, 1.0)
            Q, NN, UU, TT = [], [], [], []
            for a in range(3):
                t = T[ax == a]
                if not len(t):
                    continue
                v, inv = np.unique(t, return_inverse=True); b = sum(len(q) for q in Q)
                p = P[v]; uv = {0: p[:, [2, 1]], 1: p[:, [0, 2]], 2: p[:, [0, 1]]}[a] / tile
                Q.append(p); NN.append(n[v]); UU.append(uv * [1, -1]); TT.append(inv.reshape(-1, 3) + b)
            P, n, U, T = np.vstack(Q), np.vstack(NN), np.vstack(UU), np.vstack(TT)
        fn = np.cross(P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]); flip = (fn * n[T].sum(1)).sum(1) < 0
        T = T.copy(); T[flip] = T[flip][:, [0, 2, 1]]
        C = np.asarray(C, float); C = np.repeat(C[None], len(P), 0) if C.ndim == 1 else C
        if len(C) != len(P):
            C = np.repeat(C[:1], len(P), 0)
        d = self.parts.setdefault(mat, [[], [], [], [], [], 0])
        d[0].append(P @ self.M.T + self.O); d[1].append(n @ self.M.T); d[2].append(np.asarray(U, float)); d[3].append(T + d[5]); d[4].append(np.hstack([C, np.ones((len(C), 1))])); d[5] += len(P)
        return self

    def flat(self, mat, P, T, C=(1, 1, 1), out=None):
        """Triangles with their own face normals, pointing away from `out` (default: the middle)."""
        P, T = np.asarray(P, float), np.asarray(T, int).reshape(-1, 3); q = P[T].reshape(-1, 3); fn = np.cross(q[1::3] - q[0::3], q[2::3] - q[0::3])
        mid = P.mean(0) if out is None else np.asarray(out, float); s = np.sign(((q[0::3] + q[1::3] + q[2::3]) / 3 - mid) @ np.eye(3) * fn).sum(1)
        s = np.sign((((q[0::3] + q[1::3] + q[2::3]) / 3 - mid) * fn).sum(1)); s[s == 0] = 1
        return self.add(mat, q, np.repeat(fn * s[:, None], 3, 0), np.arange(len(q)), None, C)

    def box(self, mat, c, s, bevel=0.0, C=(1, 1, 1), yaw=0.0, pitch=0.0, roll=0.0):
        c, h = np.array(c, float), np.array(s, float) / 2; R = rot(yaw, pitch, roll); b = min(bevel, h.min() * 0.95)
        P, N, T = [], [], []

        def face(v, n):
            k = len(P); P.extend(v); N.extend([n] * len(v)); T.extend([[k, k + i, k + i + 1] for i in range(1, len(v) - 1)])
        for a in range(3):
            u, w = (a + 1) % 3, (a + 2) % 3
            for sg in (-1, 1):
                v = []
                for su, sw in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    p = np.zeros(3); p[a] = sg * h[a]; p[u] = su * (h[u] - b); p[w] = sw * (h[w] - b); v.append(p)
                n = np.zeros(3); n[a] = sg; face(v, n)
                if b > 0:
                    for su in (-1, 1):
                        p, q = np.zeros(3), np.zeros(3)      # the chamfer between a and u
                        p[a], p[u], q[a], q[u] = sg * h[a], su * (h[u] - b), sg * (h[a] - b), su * h[u]
                        v = []
                        for x, sw in ((p, -1), (p, 1), (q, 1), (q, -1)):
                            y = x.copy(); y[w] = sw * (h[w] - b); v.append(y)
                        n = np.zeros(3); n[a], n[u] = sg, su; face(v, n)
        if b > 0:
            for sx in (-1, 1):
                for sy in (-1, 1):
                    for sz in (-1, 1):
                        s3 = np.array([sx, sy, sz]); v = [s3 * (h - b) + np.eye(3)[a] * s3 * b for a in range(3)]; face(v, s3 / 1.732)
        return self.add(mat, np.array(P) @ R.T + c, np.array(N) @ R.T, T, None, C)

    def rod(self, mat, a, b, r, r2=None, sides=8, caps=True, C=(1, 1, 1)):
        a, b = np.array(a, float), np.array(b, float); r2 = r if r2 is None else r2; d = b - a; L = np.linalg.norm(d); d /= L
        s = np.cross(d, [0, 1, 0] if abs(d[1]) < 0.95 else [1, 0, 0]); s /= np.linalg.norm(s); u = np.cross(s, d); P, N, T, U = [], [], [], []; tile = TILE.get(mat, 1.0)
        for i in range(sides + 1):
            t = 2 * math.pi * i / sides; o = s * math.cos(t) + u * math.sin(t); n = o + d * (r - r2) / L
            for q, rr, v in ((a, r, 0), (b, r2, L)):
                P.append(q + o * rr); N.append(n); U.append([i / sides * max(1, round(2 * math.pi * max(r, r2) / tile)), v / tile])
        for i in range(sides):
            k = 2 * i; T += [[k, k + 1, k + 3], [k, k + 3, k + 2]]
        if caps:
            for q, rr, n in ((a, r, -d), (b, r2, d)):
                if rr > 1e-4:
                    k = len(P); ring = [q + (s * math.cos(2 * math.pi * i / sides) + u * math.sin(2 * math.pi * i / sides)) * rr for i in range(sides)]
                    P += ring; N += [n] * sides; U += [[(p - q) @ s / tile, (p - q) @ u / tile] for p in ring]; T += [[k, k + i, k + i + 1] for i in range(1, sides - 1)]
        return self.add(mat, P, N, T, U, C)

    def tube(self, mat, pts, r, sides=5, C=(1, 1, 1)):
        pts = np.asarray(pts, float); P, N, T, U = [], [], [], []; L = 0; s = None; tile = TILE.get(mat, 1.0)
        for i in range(len(pts)):
            d = pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]; d /= max(np.linalg.norm(d), 1e-9)
            s = np.cross(d, [0, 1, 0] if abs(d[1]) < 0.95 else [1, 0, 0]) if s is None else s - d * (s @ d); s /= np.linalg.norm(s); u = np.cross(s, d); L += np.linalg.norm(pts[i] - pts[i - 1]) if i else 0
            for k in range(sides + 1):
                t = 2 * math.pi * k / sides; o = s * math.cos(t) + u * math.sin(t); P.append(pts[i] + o * (r if np.isscalar(r) else r[i])); N.append(o); U.append([k / sides, L / tile])
            if i:
                for k in range(sides):
                    a = (i - 1) * (sides + 1) + k; b = a + sides + 1; T += [[a, a + 1, b + 1], [a, b + 1, b]]
        return self.add(mat, P, N, T, U, C)

    def sheet(self, mat, G, C=(1, 1, 1), both=False, U=None, thick=0.0):
        """A grid of points (h, w, 3), smooth; `both` draws its back as well."""
        G = np.asarray(G, float); h, w = G.shape[:2]; du = np.gradient(G, axis=1); dv = np.gradient(G, axis=0); n = np.cross(dv, du).reshape(-1, 3); i = np.arange(h * w).reshape(h, w)
        T = np.concatenate([np.stack([i[:-1, :-1], i[:-1, 1:], i[1:, 1:]], -1).reshape(-1, 3), np.stack([i[:-1, :-1], i[1:, 1:], i[1:, :-1]], -1).reshape(-1, 3)])
        if U is None:
            lu = np.concatenate([np.zeros((h, 1)), np.cumsum(np.linalg.norm(np.diff(G, axis=1), axis=2), 1)], 1); lv = np.concatenate([np.zeros((1, w)), np.cumsum(np.linalg.norm(np.diff(G, axis=0), axis=2), 0)], 0); U = np.stack([lu, lv], -1).reshape(-1, 2) / TILE.get(mat, 1.0)
        C = np.asarray(C, float); C = C.reshape(-1, 3) if C.ndim == 3 else C; P = G.reshape(-1, 3)
        self.add(mat, P, n, T, U, C)
        if both or thick:
            nn = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9); self.add(mat, P - nn * max(thick, 0.002), -n, T, U, C)
        return self

    def lathe(self, mat, prof, c=(0, 0, 0), sides=20, C=(1, 1, 1), ribs=None):
        """prof: [(radius, y)] from the bottom up."""
        prof = np.asarray(prof, float); c = np.array(c, float); P, N, T, U = [], [], [], []; d = np.gradient(prof, axis=0); L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(prof, axis=0), axis=1))]); tile = TILE.get(mat, 1.0)
        for i in range(len(prof)):
            for k in range(sides + 1):
                t = 2 * math.pi * k / sides; o = np.array([math.cos(t), 0, math.sin(t)]); P.append(c + o * prof[i, 0] + [0, prof[i, 1], 0]); n = o * d[i, 1]; n[1] = -d[i, 0]; N.append(n); U.append([k / sides * max(1, round(2 * math.pi * prof[:, 0].max() / tile)), L[i] / tile])
            if i:
                for k in range(sides):
                    a = (i - 1) * (sides + 1) + k; b = a + sides + 1; T += [[a, a + 1, b + 1], [a, b + 1, b]]
        return self.add(mat, P, N, T, U, C)


class Book:
    def __init__(self):
        self.g, self.mats, self.meshes = Glb(), [], []

    def put(self, m):
        pr = []; tris = 0
        for mat, (P, N, U, T, C, _) in m.parts.items():
            if mat not in self.mats:
                self.mats.append(mat)
            P, N, U, T, C = np.vstack(P), np.vstack(N), np.vstack(U), np.vstack(T), np.vstack(C); tris += len(T)
            pr.append({'attributes': {'POSITION': self.g.add(P.astype(np.float32), 'VEC3', minmax=True, target=34962), 'NORMAL': self.g.add(N.astype(np.float32), 'VEC3', target=34962), 'TEXCOORD_0': self.g.add(U.astype(np.float32), 'VEC2', target=34962), 'COLOR_0': self.g.add(C.astype(np.float32), 'VEC4', target=34962)},
                       'indices': self.g.add(T.astype(np.uint32).reshape(-1), 'SCALAR', comp=5125, target=34963), 'material': self.mats.index(mat)})
        self.meshes.append({'name': m.name, 'primitives': pr}); lo = np.min([np.vstack(p[0]).min(0) for p in m.parts.values()], 0); hi = np.max([np.vstack(p[0]).max(0) for p in m.parts.values()], 0); print('%-16s %6d tris  %s' % (m.name, tris, (hi - lo).round(2)))

    def save(self, path):
        g = self.g; doc = {'asset': {'version': '2.0', 'generator': 'kit.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(self.meshes)))}], 'nodes': [{'name': m['name'], 'mesh': i} for i, m in enumerate(self.meshes)], 'meshes': self.meshes, 'materials': [{'name': m} for m in self.mats], 'accessors': g.accs, 'bufferViews': g.views, 'buffers': [{'byteLength': len(g.bin)}]}
        js = json.dumps(doc, separators=(',', ':')).encode(); js += b' ' * (-len(js) % 4); b = bytes(g.bin) + b'\0' * (-len(g.bin) % 4)
        with open(path, 'wb') as f:
            f.write(struct.pack('<III', 0x46546C67, 2, 28 + len(js) + len(b)) + struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(b), 0x004E4942) + b)
        print(os.path.basename(path), '%.1f MB' % (os.path.getsize(path) / 1e6), self.mats)

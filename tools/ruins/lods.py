"""How the drawn houses look from farther off: for every .ruin file of a folder
a small .lod file beside it, with fewer triangles for the same surfaces. Godot
takes the coarsest whose error is smaller than a pixel or two (ArrayMesh lods),
RuinBlock.mesh_of reads them.
The walls are full of seams (every edge has two normals). So their corners are
welded for meshoptimizer's simplifier, and each triangle it leaves is given
back what it lost: the paint, the normal and the texture of the wall it lies
on. Most of its corners are there already, the others are added at the end.
Usage: python3 lods.py <folder>...        (needs pip install meshoptimizer scipy)"""
import glob
import json
import os
import struct
import sys
from concurrent.futures import ProcessPoolExecutor

import meshoptimizer as mo
import numpy as np
import zstandard
from scipy.spatial import cKDTree

ERRORS = (0.12, 0.40)                          # metres
SEEN = 0.6                                     # ... of which so much counts for the distance: 1.6 pixels at the most
FLAT = ('Wall', 'Floor', 'Trim')               # made of flat pieces; the others are smooth
SMOOTH = ('Rubble', 'Drift')
KINDS = (('P', '<f4', 3), ('N', '<f4', 3), ('G', '<f4', 4), ('UV', '<f4', 2), ('U2', '<f4', 2), ('C', '<f4', 4), ('M', 'u1', 4))


def read(path):
    b = open(path, 'rb').read()
    nh, nr, nz = struct.unpack('<III', b[4:16])
    return json.loads(b[16:16 + nh]), zstandard.ZstdDecompressor().decompress(b[16 + nh:16 + nh + nz], max_output_size=nr) if nr else b''


def simpler(I, P, e):
    d = np.zeros(I.size, np.uint32)
    n = mo.simplify(d, I.reshape(-1).astype(np.uint32), np.ascontiguousarray(P, np.float32), target_index_count=3, target_error=e, options=mo.SIMPLIFY_ERROR_ABSOLUTE | mo.SIMPLIFY_PRUNE)
    return d[:n].reshape(-1, 3).astype(np.int64)


def front(P, T):
    """The normals of triangles (the front is where they run clockwise) and twice their areas."""
    p = P[T]
    f = np.cross(p[:, 2] - p[:, 0], p[:, 1] - p[:, 0])
    l = np.linalg.norm(f, axis=1)
    return f / np.maximum(l, 1e-12)[:, None], l


class Walls:
    """The old triangles, to be asked which of them a new one lies on."""

    def __init__(self, a, T):
        self.a, P = a, a['P'].astype(float)
        self.f, l = front(P, T)
        n = np.clip(np.ceil(l / 0.18), 1, 400).astype(int)              # a sample for every 0.09 m2
        n[l < 1e-7] = 0
        k = np.repeat(np.arange(len(T)), n)
        r = np.random.default_rng(3).random((len(k), 2))
        first = np.concatenate([[0], np.cumsum(n)])[:-1]
        r[first[n > 0]] = 1 / 3
        s = np.sqrt(r[:, :1])
        p = P[T[k]]
        self.tree, self.of, self.T = cKDTree(p[:, 0] * (1 - s) + p[:, 1] * s * (1 - r[:, 1:]) + p[:, 2] * s * r[:, 1:]), k, T

    def under(self, Q, t):
        """For each new triangle (corners in Q): the vertex whose paint, normal and texture it takes."""
        f, l = front(Q, t)
        c = Q[t].mean(1)
        d, i = self.tree.query(c, k=24, workers=1)
        i = np.minimum(i, len(self.of) - 1)
        o = self.of[i]
        cost = np.where(np.isfinite(d), d, 1e3) + 2.5 * (1 - np.einsum('nkx,nx->nk', self.f[o], f))
        b = o[np.arange(len(t)), cost.argmin(1)]
        return self.T[b, 0], f


def flat(a, T, e, state):
    """Triangles of flat pieces with an error of e metres: indices into the old corners and, from n on, the new ones."""
    P = a['P'].astype(float)
    n = len(P)
    lit = a['U2'][:, 0] >= 0
    inner = lit[T].all(1)
    out = [simpler(T[inner], a['P'], e)] if inner.any() else []          # (rooms with their own light: only between their own corners)
    W = T[~inner]
    if len(W):
        if 'walls' not in state:
            q, inv = np.unique(np.round(P * 200).astype(np.int64), axis=0, return_inverse=True)
            state.update(walls=Walls(a, W), Q=q / 200.0, inv=inv.reshape(-1), old=[])
            order = np.argsort(state['inv'], kind='stable')
            state.update(order=order, start=np.searchsorted(state['inv'][order], np.arange(len(q) + 1)), new={}, extra=[])
        Q, inv = state['Q'], state['inv']
        I = inv[W]
        I = I[(I[:, 0] != I[:, 1]) & (I[:, 1] != I[:, 2]) & (I[:, 0] != I[:, 2])]
        t = simpler(I, Q, e)
        if len(t):
            src, f = state['walls'].under(Q, t)
            N, G = a['N'][src].astype(float), a['G'][src].astype(float)
            turn = np.einsum('ij,ij->i', N, f) < 0.7                    # (nothing there looks that way: its own normal)
            g = np.cross(np.where(np.abs(f[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]]), f)
            g /= np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)
            N[turn], G[turn, :3] = f[turn], g[turn]
            B = np.cross(N, G[:, :3]) * G[:, 3:]
            c = t.reshape(-1)
            s = np.repeat(src, 3)
            d = Q[c] - P[s]
            uv = a['UV'][s] + np.stack([(d * np.repeat(G[:, :3], 3, 0)).sum(1), -(d * np.repeat(B, 3, 0)).sum(1) * state['hand']], 1)
            N3 = np.repeat(N, 3, 0)
            out.append(corners(a, state, c, s, N3, np.repeat(G, 3, 0), uv, n).reshape(-1, 3))
    return np.concatenate(out) if out else np.zeros((0, 3), np.int64)


def corners(a, st, c, s, N, G, uv, n):
    """An old corner at each place if one fits, else a new one."""
    res = np.full(len(c), -1, np.int64)
    look = st['look']
    n0, n1 = st['start'][c], st['start'][c + 1]
    for k in range(int((n1 - n0).max())):
        m = np.nonzero((res < 0) & (n0 + k < n1))[0]
        if not len(m):
            break
        v = st['order'][n0[m] + k]
        ok = ((a['N'][v] * N[m]).sum(1) > 0.94) & (look[v] == look[s[m]]) & (np.abs(a['UV'][v] - uv[m]).max(1) < 0.25) & (a['U2'][v, 0] < 0)
        res[m[ok]] = v[ok]
    m = np.nonzero(res < 0)[0]
    if len(m):
        key = np.concatenate([c[m, None], np.round(N[m] * 10), look[s[m], None], np.round(uv[m] * 5)], 1)
        _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True)
        i = m[first]
        res[m] = n + sum(len(x['P']) for x in st['extra']) + inv.reshape(-1)
        st['extra'].append(dict(P=st['Q'][c[i]], N=N[i], G=G[i], UV=uv[i], U2=np.full((len(i), 2), -1.0), C=a['C'][s[i]], M=a['M'][s[i]]))
    return res


def hand(a, T):
    """Which way the texture's v runs against cross(normal, tangent) * w: 1 or -1 (the same all over a surface); 0: it is not in metres."""
    P, UV = a['P'][T].astype(float), a['UV'][T].astype(float)
    N, G = a['N'][T[:, 0]].astype(float), a['G'][T[:, 0]].astype(float)
    d, u = P[:, 1] - P[:, 0], UV[:, 1] - UV[:, 0]
    B = np.cross(N, G[:, :3]) * G[:, 3:]
    big = np.linalg.norm(d, axis=1) > 0.15
    x, y = (d * G[:, :3]).sum(1), (d * B).sum(1)
    if big.sum() < 8 or np.median(np.abs(x - u[:, 0])[big]) > 0.02:
        return 0
    a_, b_ = np.median(np.abs(y + u[:, 1])[big]), np.median(np.abs(y - u[:, 1])[big])
    return 0 if min(a_, b_) > 0.02 else 1 if a_ < b_ else -1


def one(path):
    head, raw = read(path)
    blob, off, new, n, more = [], 0, {}, [0] * (len(ERRORS) + 1), 0

    def put(x):
        nonlocal off
        b = np.ascontiguousarray(x).tobytes()
        b += b'\0' * (-len(b) % 4)
        blob.append(b)
        o = off
        off += len(b)
        return [o, len(b)]
    for s in head['surfaces']:
        if s['name'] not in FLAT + SMOOTH or s['nt'] < 200:
            continue
        a = {k: np.frombuffer(raw, t, count=s[k][1] // np.dtype(t).itemsize, offset=s[k][0]).reshape(-1, w)[:s['nv']] for k, t, w in KINDS}
        T = np.frombuffer(raw, '<i4', count=s['T'][1] // 4, offset=s['T'][0]).reshape(-1, 3).astype(np.int64)
        _, look = np.unique(np.concatenate([a['M'] // 12, np.round(a['C'] * 24)], 1).astype(np.int64), axis=0, return_inverse=True)
        st = dict(look=look.reshape(-1), hand=hand(a, T) if s['name'] in FLAT else 0)
        n[0] += len(T)
        last, steps = len(T), []
        for j, e in enumerate(ERRORS):
            if s['name'] in SMOOTH or st['hand'] == 0:
                t = simpler(T, a['P'], e)
            else:
                before = len(st.get('extra', []))
                t = flat(a, T, e, st)
            if len(t) > 0.8 * last:                                     # (not worth it)
                if s['name'] in FLAT and st['hand'] != 0:
                    del st['extra'][before:]
                continue
            last = len(t)
            n[1 + j] += len(t)
            steps.append([round(e * SEEN, 4), *put(t.astype('<i4'))])
            if not len(t):
                break
        if not steps:
            continue
        new[s['name']] = {'at': steps}
        if st.get('extra'):
            x = {k: np.concatenate([q[k] for q in st['extra']]) for k, _, _ in KINDS}
            more += len(x['P'])
            r = dict(P=512, N=64, G=64, UV=256, U2=1, C=255)
            new[s['name']].update({k: put((np.round(x[k] * r[k]) / r[k]).astype(t) if k != 'M' else x[k].astype(t)) for k, t, _ in KINDS})
    to = os.path.splitext(path)[0] + '.lod'
    if not new:
        if os.path.exists(to):
            os.remove(to)
        return n, 0, 0
    raw = b''.join(blob)
    h = json.dumps(new, separators=(',', ':')).encode()
    h += b' ' * (-len(h) % 4)
    z = zstandard.ZstdCompressor(level=19).compress(raw)
    with open(to, 'wb') as f:
        f.write(b'RUIN' + struct.pack('<III', len(h), len(raw), len(z)) + h + z)
    return n, more, os.path.getsize(to)


def make(folder, jobs=2):
    files = sorted(glob.glob(os.path.join(folder, '*.ruin')))
    with ProcessPoolExecutor(jobs) as ex:
        r = list(ex.map(one, files, chunksize=4))
    n = np.sum([x[0] for x in r], 0)
    print('%s: %d files, triangles %s, %d k new corners, %.1f MB' % (os.path.basename(os.path.normpath(folder)), len(files), ' > '.join(str(int(x)) for x in n), sum(x[1] for x in r) // 1000, sum(x[2] for x in r) / 1e6))


if __name__ == '__main__':
    for f in sys.argv[1:]:
        make(f)

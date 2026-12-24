"""Writes drawn houses for Godot: one file per block of the city, read by
game/shooter/ruins/ruin_block.gd. `RUIN`, the length of a JSON header, the
header, then every array one after the other, zstd over all of it."""
import json
import struct

import numpy as np
import zstandard


def linear(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def weld(a):
    """Shared corners once: the same place, normal, texture place and marks;
    in the order the triangles use them (it packs better)."""
    k = np.concatenate([np.round(a['P'], 3), np.round(a['N'], 2), np.round(a['UV'], 3), np.round(a['U2'], 3), a['K'][:, None], np.round(a['C'], 3), np.round(a['M']), np.round(a['G'], 2)], 1)
    _, first, inv = np.unique(k, axis=0, return_index=True, return_inverse=True)
    out = {x: a[x][first] for x in a if x != 'T'}
    T = inv.reshape(-1)[a['T']]
    _, seen = np.unique(T.reshape(-1), return_index=True)
    order = T.reshape(-1)[np.sort(seen)]
    back = np.zeros(len(first), int)
    back[order] = np.arange(len(order))
    out = {x: out[x][order] for x in out}
    out['T'] = back[T]
    return out


def hands(a):
    """Which way the texture's v runs against the normal and the tangent (+1 or -1)."""
    P, T, UV = a['P'], a['T'], a['UV']
    e1, e2 = P[T[:, 1]] - P[T[:, 0]], P[T[:, 2]] - P[T[:, 0]]
    d1, d2 = UV[T[:, 1]] - UV[T[:, 0]], UV[T[:, 2]] - UV[T[:, 0]]
    B = e2 * d1[:, :1] - e1 * d2[:, :1]
    B *= np.sign(d1[:, 0] * d2[:, 1] - d2[:, 0] * d1[:, 1])[:, None]
    b = np.zeros_like(P)
    for i in range(3):
        np.add.at(b, T[:, i], B)
    s = np.sign((np.cross(a['N'], a['G']) * b).sum(1))
    s[s == 0] = 1.0
    return s


def even(x, k):
    """Rounded to 1/k: what nobody sees costs no bytes."""
    return (np.round(np.asarray(x) * k) / k).astype('<f4')


def write(path, out, extra, atlas=None, sheet=None):
    """`atlas`: chart index -> (x, y) of its corner in metres and the sheet's size in metres."""
    head, blob = {'surfaces': []}, []
    off = 0

    def put(x):
        nonlocal off
        b = np.ascontiguousarray(x).tobytes()
        b += b'\0' * (-len(b) % 4)
        blob.append(b)
        o = off
        off += len(b)
        return [o, len(b)]
    for name in sorted(out.surf):
        a = weld(out.arrays(name))
        n = len(a['P'])
        u2 = np.full((n, 2), -1.0)
        if atlas is not None:
            at, size = atlas
            k = a['K'].astype(int)
            m = k >= 0
            u2[m] = (at[k[m]] + a['U2'][m]) / size
        c = a['C'].copy()
        c[:, :3] = linear(c[:, :3])
        g = np.concatenate([a['G'], hands(a)[:, None]], 1)
        head['surfaces'].append({'name': name, 'nv': n, 'nt': len(a['T']), 'P': put(even(a['P'], 512)), 'N': put(even(a['N'], 64)), 'G': put(even(g, 64)),
                                 'UV': put(even(a['UV'], 256)), 'U2': put(even(u2, 16384)), 'C': put(even(c, 255)), 'M': put(np.clip(np.round(a['M']), 0, 255).astype(np.uint8)), 'T': put(a['T'].astype('<i4'))})
    for key in ('solid', 'sand'):
        s = getattr(out, key)
        s = np.concatenate(s) if s else np.zeros((0, 3))
        head[key] = put(even(s, 256))
    if sheet is not None:
        head['light'] = [sheet.shape[1], sheet.shape[0], put(sheet)]
    head.update(extra)
    raw = b''.join(blob)
    h = json.dumps(head, separators=(',', ':')).encode()
    h += b' ' * (-len(h) % 4)
    z = zstandard.ZstdCompressor(level=19).compress(raw)
    with open(path, 'wb') as f:
        f.write(b'RUIN' + struct.pack('<III', len(h), len(raw), len(z)) + h + z)
    return len(z) + len(h)

"""Noise in the world's own millimetres, so patterns run on across the texture's seams."""
import numpy as np
from numba import njit, prange, set_num_threads
set_num_threads(2)


@njit(inline='always')
def _h(x, y, z, s):
    h = (x * 374761393 + y * 668265263 + z * 2147483647 + s * 1274126177) & 0xffffffff; h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff; return (h ^ (h >> 16)) & 0xffffffff


@njit(inline='always')
def _g(h, x, y, z):
    h = h & 15; u = x if h < 8 else y; v = y if h < 4 else (x if h == 12 or h == 14 else z); return (u if h & 1 == 0 else -u) + (v if h & 2 == 0 else -v)


@njit(inline='always')
def _perlin(x, y, z, s):
    X, Y, Z = int(np.floor(x)), int(np.floor(y)), int(np.floor(z)); x -= X; y -= Y; z -= Z; u, v, w = x * x * x * (x * (x * 6 - 15) + 10), y * y * y * (y * (y * 6 - 15) + 10), z * z * z * (z * (z * 6 - 15) + 10); r = 0.0
    a = _g(_h(X, Y, Z, s), x, y, z); b = _g(_h(X + 1, Y, Z, s), x - 1, y, z); c = _g(_h(X, Y + 1, Z, s), x, y - 1, z); d = _g(_h(X + 1, Y + 1, Z, s), x - 1, y - 1, z); e = _g(_h(X, Y, Z + 1, s), x, y, z - 1); f = _g(_h(X + 1, Y, Z + 1, s), x - 1, y, z - 1); g = _g(_h(X, Y + 1, Z + 1, s), x, y - 1, z - 1); h = _g(_h(X + 1, Y + 1, Z + 1, s), x - 1, y - 1, z - 1)
    k0 = a + u * (b - a); k1 = c + u * (d - c); k2 = e + u * (f - e); k3 = g + u * (h - g); q0 = k0 + v * (k1 - k0); q1 = k2 + v * (k3 - k2); return q0 + w * (q1 - q0)


@njit(parallel=True, fastmath=True)
def _fbm(P, fx, fy, fz, octv, seed, gain, ridge):
    n = len(P); out = np.empty(n, np.float32)
    for i in prange(n):
        x, y, z = P[i, 0] * fx + 17.3, P[i, 1] * fy + 5.1, P[i, 2] * fz + 9.7; a = 1.0; t = 0.0; m = 0.0
        for o in range(octv):
            q = _perlin(x, y, z, seed + o)
            if ridge: q = 1.0 - 2.0 * abs(q)
            t += a * q; m += a; a *= gain; x = x * 2.03 + 1.7; y = y * 2.03 + 3.1; z = z * 2.03 + 2.3
        out[i] = t / m * (1.0 if ridge else 1.6)
    return out


def fbm(P, mm, octv=5, seed=1, gain=.5, ridge=False):
    """About -1..1. mm: the size of the largest features, one number or three. P in metres."""
    s = np.broadcast_to(np.asarray(mm, float), 3); return _fbm(np.ascontiguousarray(P, np.float32), 1000 / s[0], 1000 / s[1], 1000 / s[2], octv, seed, gain, ridge)


@njit(parallel=True, fastmath=True)
def _cells(P, fx, fy, fz, seed):
    n = len(P); out = np.empty((n, 3), np.float32)
    for i in prange(n):
        x, y, z = P[i, 0] * fx + 31.7, P[i, 1] * fy + 11.3, P[i, 2] * fz + 7.9; X, Y, Z = int(np.floor(x)), int(np.floor(y)), int(np.floor(z)); a = 9.0; b = 9.0; k = 0
        for dx in range(-1, 2):
            for dy in range(-1, 2):
                for dz in range(-1, 2):
                    h = _h(X + dx, Y + dy, Z + dz, seed); px = X + dx + (h & 1023) / 1023.0; py = Y + dy + ((h >> 10) & 1023) / 1023.0; pz = Z + dz + ((h >> 20) & 1023) / 1023.0; d = (px - x) ** 2 + (py - y) ** 2 + (pz - z) ** 2
                    if d < a: b = a; a = d; k = h
                    elif d < b: b = d
        out[i, 0] = np.sqrt(a); out[i, 1] = np.sqrt(b); out[i, 2] = ((k * 2654435761) & 0xffffffff) / 4294967296.0
    return out


def cells(P, mm, seed=1):
    """-> nearest, second nearest (in cell sizes), a number per cell"""
    s = np.broadcast_to(np.asarray(mm, float), 3); r = _cells(np.ascontiguousarray(P, np.float32), 1000 / s[0], 1000 / s[1], 1000 / s[2], seed); return r[:, 0], r[:, 1], r[:, 2]


@njit(parallel=True)
def white(idx, seed):
    out = np.empty(len(idx), np.float32)
    for i in prange(len(idx)): out[i] = _h(idx[i] & 4095, idx[i] >> 12, 7, seed) / 4294967296.0
    return out

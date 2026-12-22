"""For every vertex of the desert, how high the other sand stands in sixteen directions round it (one of them the moon's): soft, exact dune shadows for any far light, without a shadow map.
Written into the tiles: 16 bytes a vertex, elevation = 62 * (b / 255)^1.6 - 2 degrees; direction k is film azimuth 60 + 22.5 k."""
import sys, time, struct, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from transfer3 import *
AZ = np.radians(60 + 22.5 * np.arange(16)); t0 = time.time(); K, IT = 16, 9


def tiles(p):
    b = open(p, "rb").read(); n = struct.unpack("<I", b[4:8])[0]; at = 8; o = []
    for _ in range(n): v, m = struct.unpack("<II", b[at:at + 8]); at += 8; V = np.frombuffer(b[at:at + v * 12], np.float32).reshape(-1, 3); at += v * 12; N = np.frombuffer(b[at:at + v * 12], np.float32).reshape(-1, 3); at += v * 12; F = np.frombuffer(b[at:at + m * 4], np.int32).reshape(-1, 3); at += m * 4; o.append((V, N, F))
    return o


if __name__ == "__main__":
    T = {n: tiles(P_ + "terr_%s.pack" % n) for n in ("near", "far_b")}; X = np.concatenate([V[F] for n in T for V, N, F in T[n]]); X = np.stack([X[..., 0], -X[..., 2], X[..., 1]], -1); sc = rtcs.EmbreeScene(); TriangleMesh(sc, X.astype(np.float32)); del X; print("ready", round(time.time() - t0, 1), flush=True)
    for n in T:
        V = np.concatenate([q[0] for q in T[n]]); N = np.concatenate([q[1] for q in T[n]]); V, N = (np.stack([q[:, 0], -q[:, 2], q[:, 1]], 1) for q in (V, N)); _, first, inv = np.unique(np.round(V * 1e4).astype(np.int64), axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); P, M = V[first], N[first]; out = np.zeros((len(P), K), np.uint8); st = 150000
        for a in range(0, len(P), st):
            p = P[a:a + st]; e = .003 + np.linalg.norm(p, axis=1) * 1.5e-4; o = np.ascontiguousarray((p + M[a:a + st] * e[:, None]).astype(np.float32))
            for k in range(K):
                lo, hi = np.zeros(len(p)), np.ones(len(p)); ca, sa = -np.sin(AZ[k]), -np.cos(AZ[k])
                for i in range(IT): u = (lo + hi) / 2; el = np.radians(62 * u ** 1.6 - 2); d = np.stack([ca * np.cos(el), sa * np.cos(el), np.sin(el)], 1).astype(np.float32); h = sc.run(o, d, query="OCCLUDED"); h = h >= 0 if h.dtype != bool else h; lo, hi = np.where(h, u, lo), np.where(h, hi, u)
                out[a:a + st, k] = np.clip(np.rint((lo + hi) / 2 * 255), 0, 255)
            print(n, a, "/", len(P), round(time.time() - t0, 1), flush=True)
        np.save(D + "hor_%s.npy" % n, out[inv])

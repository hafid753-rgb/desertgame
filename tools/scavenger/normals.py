"""Corner normals: smooth over soft edges, split at sharp ones."""
import numpy as np
from numba import njit


@njit(cache=True)
def corner_normals(V, F, cosang):
    nf = len(F); nv = len(V); fn = np.empty((nf, 3)); fu = np.empty((nf, 3)); cnt = np.zeros(nv + 1, np.int64)
    for i in range(nf):
        a, b, c = V[F[i, 0]], V[F[i, 1]], V[F[i, 2]]; n = np.cross(b - a, c - a); fn[i] = n; l = np.sqrt((n * n).sum()); fu[i] = n / max(l, 1e-15)
        for k in range(3): cnt[F[i, k] + 1] += 1
    cnt = np.cumsum(cnt); pos = cnt[:-1].copy(); inc = np.empty(nf * 3, np.int64)
    for i in range(nf):
        for k in range(3): v = F[i, k]; inc[pos[v]] = i; pos[v] += 1
    out = np.empty((nf, 3, 3), np.float32)
    for i in range(nf):
        for k in range(3):
            v = F[i, k]; s = np.zeros(3)
            for j in range(cnt[v], cnt[v + 1]):
                q = inc[j]
                if (fu[i] * fu[q]).sum() > cosang: s += fn[q]
            l = np.sqrt((s * s).sum()); out[i, k] = s / l if l > 1e-14 else fu[i]
    return out


def split(lv, vm, uf, uv, cosang):
    """Vertices split further where the normal jumps -> vm, uf, uv, normals"""
    C = corner_normals(np.asarray(lv, float), vm[uf].astype(np.int64), cosang).reshape(-1, 3); key = np.c_[uf.ravel(), np.round(C * 24).astype(int)]; _, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); N = np.zeros((len(first), 3)); np.add.at(N, inv, C); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9); o = uf.ravel()[first]; return vm[o], inv.reshape(-1, 3), uv[o], N

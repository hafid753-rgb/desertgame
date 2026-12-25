"""Catmull-Clark refinement as a sparse matrix, the way Blender does it (no limit surface, smooth borders)."""
import numpy as np, scipy.sparse as sp


def once(F, n):
    """F (m,4) quads, -1 in the last slot for a triangle -> S (n' x n), F' (quads). new points: old vertices, then edges, then faces"""
    F = np.asarray(F, np.int64); m = len(F); k = np.where(F[:, 3] < 0, 3, 4); fi = np.repeat(np.arange(m), k); c = np.concatenate([np.arange(q) for q in k]) if (k == 3).any() else np.tile(np.arange(4), m); a = F[fi, c]; b = F[fi, (c + 1) % k[fi]]
    lo, hi = np.minimum(a, b), np.maximum(a, b); E, ei = np.unique(lo * n + hi, return_inverse=True); e0, e1 = E // n, E % n; ne = len(E); cnt = np.bincount(ei, minlength=ne); I = sp.identity(n, format="csr")
    Sf = sp.csr_matrix((1. / k[fi], (fi, a)), (m, n)); mid = sp.csr_matrix((np.full(2 * ne, .5), (np.tile(np.arange(ne), 2), np.concatenate([e0, e1]))), (ne, n)); ef = sp.csr_matrix((np.ones(len(ei)), (ei, fi)), (ne, m)); inner = cnt == 2
    Se = sp.diags(np.where(inner, .5, 1.)) @ mid + sp.diags(np.where(inner, .25, 0.)) @ ef @ Sf
    val = np.zeros(n); np.add.at(val, e0, 1); np.add.at(val, e1, 1); nf = np.bincount(a, minlength=n); vf = sp.csr_matrix((np.ones(len(a)), (a, fi)), (n, m)); ve = sp.csr_matrix((np.ones(2 * ne), (np.concatenate([e0, e1]), np.tile(np.arange(ne), 2))), (n, ne)); bd = ~inner; onb = np.zeros(n, bool); onb[e0[bd]] = onb[e1[bd]] = True
    iv = ~onb & (val > 0); v = np.maximum(val, 1); Q = sp.diags(np.where(iv, 1 / np.maximum(nf, 1), 0)) @ vf @ Sf; R = sp.diags(np.where(iv, 1 / v, 0)) @ ve @ mid; Sv = sp.diags(np.where(iv, 1 / v, 0)) @ Q + sp.diags(np.where(iv, 2 / v, 0)) @ R + sp.diags(np.where(iv, (v - 3) / v, 0)) @ I
    vb = ve @ sp.diags(bd.astype(float)); nb = np.asarray(vb.sum(1)).ravel(); two = onb & (nb == 2); Sv = Sv + sp.diags(np.where(two, .5, 0)) @ I + sp.diags(np.where(two, .25, 0)) @ vb @ mid + sp.diags(np.where((onb & ~two) | (val == 0), 1., 0)) @ I
    S = sp.vstack([Sv, Se, Sf]).tocsr(); S.eliminate_zeros(); pe = ei[np.searchsorted(np.arange(len(fi)), np.arange(len(fi)))]; start = np.r_[0, np.cumsum(k)]; prev = start[fi] + (c - 1) % k[fi]; F2 = np.stack([a, n + ei, n + ne + fi, n + ei[prev]], 1); return S, F2


def refine(F, n, L):
    S = sp.identity(n, format="csr"); F = np.asarray(F)
    for _ in range(L): T, F = once(F, S.shape[0]); S = (T @ S).tocsr()
    return S, F


def rings(F, n):
    """for every point: the pairs (next, previous) of the faces round it -> start, pairs"""
    F = np.asarray(F); k = np.where(F[:, 3] < 0, 3, 4); fi = np.repeat(np.arange(len(F)), k); c = np.concatenate([np.arange(q) for q in k]) if (k == 3).any() else np.tile(np.arange(4), len(F)); v = F[fi, c]; a = F[fi, (c + 1) % k[fi]]; b = F[fi, (c - 1) % k[fi]]; o = np.argsort(v, kind="stable"); return np.r_[0, np.cumsum(np.bincount(v, minlength=n))].astype(np.uint32), np.stack([a[o], b[o]], 1).astype(np.uint32)


def normals(P, F):
    P = np.asarray(P, float); st, pr = rings(F, len(P)); v = np.repeat(np.arange(len(P)), np.diff(st.astype(np.int64))); a, b = P[pr[:, 0]] - P[v], P[pr[:, 1]] - P[v]; N = np.zeros_like(P); np.add.at(N, v, np.cross(a, b)); return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-20)


def bilinear(im, u, v):
    """im read as a picture whose first row is the top; u, v wrap round, v upwards"""
    H, W = im.shape[:2]; x = (u % 1) * W - .5; y = ((1 - v) % 1) * H - .5; x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int); a, b = x - x0, y - y0; g = lambda i, j: im[j % H, i % W]; return (g(x0, y0) * (1 - a) + g(x0 + 1, y0) * a) * (1 - b) + (g(x0, y0 + 1) * (1 - a) + g(x0 + 1, y0 + 1) * a) * b

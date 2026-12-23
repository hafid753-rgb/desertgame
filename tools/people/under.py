"""What lies under something else goes a little further under it. Shared by dress.py and assemble.py."""
import numpy as np
from scipy.sparse import coo_matrix
from mathutils.bvhtree import BVHTree; from mathutils import Vector


def merge(L): o = np.cumsum([0] + [len(v) for v, _ in L]); return np.concatenate([v for v, _ in L]), np.concatenate([f + k for (_, f), k in zip(L, o)])


def tuck(P, F, N, covers, gap, reach, most=.014, only=None):
    """-> the points P (normals N outward) moved in where a cover lies closer than `gap` above them, how many."""
    cv_, cf_ = merge(covers); t_ = BVHTree.FromPolygons(cv_.tolist(), cf_.tolist()); push = np.zeros(len(P))
    for i in range(len(P)):
        if only is not None and not only[i]: continue
        h = t_.ray_cast(Vector(P[i] - N[i] * .010), Vector(N[i]), .010 + reach)
        if h[0] is not None: push[i] = np.clip(gap - (np.array(h[0]) - P[i]) @ N[i], 0, most)
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); a_ = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(P),) * 2); a_ = (a_ + a_.T).tocsr(); g_ = np.maximum(np.asarray(a_.sum(1)).ravel(), 1); push = np.maximum(push, .7 * (a_ @ push) / g_ * (push > 0)); return P - N * push[:, None], int((push > 5e-4).sum())


def blouse(P, boots, down=.062, top=(.30, .42)):
    """Field trousers over boots: the hem goes down over the shaft's top, puffed over it, and rests on it all round."""
    P = P.copy(); z = P[:, 2]; t = np.clip((top[1] - z) / (top[1] - top[0]), 0, 1); s = t * t * (3 - 2 * t); P[:, 2] = z - down * s; n = 40; Z = np.linspace(.20, .30, 6)
    for sx in (1, -1):
        B = boots[boots[:, 0] * sx > 0]; k = (B[:, 2] > .19); c = (B[k][:, :2].min(0) + B[k][:, :2].max(0)) / 2; R = np.zeros((6, n)); a = np.arctan2(B[:, 1] - c[1], B[:, 0] - c[0]); r = np.hypot(*(B[:, :2] - c).T); A = np.linspace(-np.pi, np.pi, n, endpoint=False)
        for i, zz in enumerate(Z):
            for j, aa in enumerate(A): m = (np.abs(B[:, 2] - min(zz, .285)) < .014) & (np.abs(np.angle(np.exp(1j * (a - aa)))) < .14); R[i, j] = r[m].max() if m.any() else np.nan
            bad = np.isnan(R[i]); R[i] = np.interp(A, A[~bad], R[i][~bad], period=2 * np.pi)
        m = np.nonzero((P[:, 0] * sx > 0) & (P[:, 2] < .34))[0]; q = P[m][:, :2] - c; an = np.arctan2(q[:, 1], q[:, 0]); rr = np.hypot(*q.T); zi = np.clip((P[m][:, 2] - Z[0]) / (Z[1] - Z[0]), 0, 4.999); lo = zi.astype(int); f = zi - lo; at = lambda i_: np.array([np.interp(x, A, R[i], period=2 * np.pi) for x, i in zip(an, i_)]); need = at(lo) * (1 - f) + at(lo + 1) * f + .0055
        fade = 1 - np.clip((P[m][:, 2] - .285) / .055, 0, 1); fold = np.clip(rr - need, 0, .05); hem = np.clip((.262 - P[m][:, 2]) / .03, 0, 1); new = need + fold * (1 - .55 * hem) + .003 * np.sin(an * 17) * (1 - hem) * fade; new = np.where(rr < need, new, rr + (new - rr) * hem); P[m, :2] = c + q * (((new * fade + rr * (1 - fade)) / np.maximum(rr, 1e-5))[:, None])
    return P

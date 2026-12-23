"""A robe or coat below the belt: three bones down each of eight strips (the scavenger's names, so ScavCoat and ScavSwing move them),
the panels parting where it is slit at the sides. Shared by tools/people and tools/zombie."""
import numpy as np
CH = ((22, 'fl', 0), (66, 'sl', 0), (122, 'tl', 1), (160, 'bl', 1), (-22, 'fr', 0), (-66, 'sr', 0), (-122, 'tr', 1), (-160, 'br', 1))          # degrees round him (0 in front, his left positive), name, front or back panel
def ss(a, x, y): t = np.clip((np.asarray(a, float) - x) / (y - x), 0, 1); return t * t * (3 - 2 * t)
def turn(P): return np.degrees(np.arctan2(P[:, 0], -(P[:, 1] - .012)))


def chains(V, top=1.030):
    """-> heights of the joints, [(bone, head, tail, parent)] from the garment's own points"""
    trunk = np.abs(V[:, 0]) < .36; low = trunk & (V[:, 2] < 1.0); hem = float(np.percentile(V[low, 2], 1)); ZJ = tuple(np.linspace(top, hem + .012, 4)); th = turn(V); out = []
    for a, n, _ in CH:
        P = []
        for z in ZJ:
            m = trunk & (np.abs((th - a + 180) % 360 - 180) < 12) & (np.abs(V[:, 2] - max(z, hem + .03)) < .035); m = m if m.any() else trunk & (np.abs((th - a + 180) % 360 - 180) < 25) & (np.abs(V[:, 2] - max(z, hem + .05)) < .10); t = np.radians(a); r = np.median(np.hypot(V[m, 0], V[m, 1] - .012)) if m.any() else np.hypot(P[-1][0], P[-1][1] - .012); P.append(np.array([np.sin(t) * r, .012 - np.cos(t) * r, z]))
        out += [('coat_%s_%d' % (n, k + 1), P[k], P[k + 1], 'pelvis' if k == 0 else 'coat_%s_%d' % (n, k)) for k in range(3)]
    return ZJ, hem, out


def weights(P, F, ZJ, slit=94.0, open_=(.905, .985)):
    """Bone weights of the hanging part; above `open_` the strips run into each other, below it the panels are apart."""
    z = P[:, 2]; th = turn(P); t = np.clip((ZJ[0] - z) / (ZJ[0] - ZJ[1]), 0, 2.999); vb = [np.interp(t, [.5, 1.5, 2.5], [1. if q == k else 0. for q in range(3)]) for k in range(3)]; d = np.stack([np.abs((th - a + 180) % 360 - 180) for a, _, _ in CH], 1); pf = (np.abs(turn(P[F].mean(1))) > slit).astype(int); pan = np.zeros(len(P), int); [pan.__setitem__(F[:, k], pf) for k in range(3)]; own = pan[:, None] == np.array([p for _, _, p in CH])[None]; W = {}
    def share(dd): i = np.argsort(dd, 1)[:, :2]; w = np.zeros_like(dd); a, b = np.take_along_axis(dd, i[:, :1], 1), np.take_along_axis(dd, i[:, 1:2], 1); b_ = np.where(b > 400, 1e9, b); q = ss(np.clip(b_ / np.maximum(a + b_, 1e-6), .5, 1), 0, 1); np.put_along_axis(w, i[:, :1], q, 1); np.put_along_axis(w, i[:, 1:2], 1 - q, 1); return w
    f = ss(z, *open_)[:, None]; w = share(np.where(own, d, 1e3)) * (1 - f) + share(d) * f
    for j, (_, n, _) in enumerate(CH):
        for k in range(3): W['coat_%s_%d' % (n, k + 1)] = w[:, j] * vb[k]
    return W

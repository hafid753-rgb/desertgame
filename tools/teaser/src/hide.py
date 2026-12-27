"""Seen from the lens of each shot, skin that comes through the robe over it (or lies too close under it) is drawn in beneath it.
usage: hide.py [write]   reads cache/body_raw.pc2 (made from body.pc2 the first time), daraa.pc2; writes cache/body.pc2"""
import sys, os, shutil, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import pc2, cams, light
import bpy
from mathutils.bvhtree import BVHTree
from scipy.ndimage import gaussian_filter1d, maximum_filter1d
C = cams.C; GAP, REACH = .0045, .028                                                             # how far under the cloth it should lie, how far out it can stand and still count as coming through
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def run(write):
    raw = C + "body_raw.pc2"
    if not os.path.exists(raw): shutil.copy(C + "body.pc2", raw)
    B, b0 = pc2.read(raw); D, d0 = pc2.read(C + "daraa.pc2"); F = np.load(C + "daraa_mesh.npz")["F"]; m = np.load(C + "body_mesh.npz"); rest, Fb = m["rest"], m["F"]; T = np.concatenate([Fb[:, [0, 1, 2]], Fb[:, [0, 2, 3]]]); T = T[(T >= 0).all(1)]
    r = rest; k = np.where((r[:, 0] < -.09) & (r[:, 0] > -.27) & (r[:, 2] > .84) & (r[:, 2] < 1.08))[0]                     # his right shoulder, as the pull lifts it
    polys = [tuple(int(i) for i in f) for f in F]; fr = np.arange(462, 509); mv = np.zeros((len(fr), len(k)), np.float32); near = np.exp(-(np.linalg.norm(r[k][:, None] - r[k][None], axis=2) / .020) ** 2).astype(np.float32); log = []
    for i, f in enumerate(fr):
        cam = cams.back(f / 24.) if f >= light.CUTF else cams.face(f / 24.); o = np.asarray(cam["c"], float); V = B[f - int(b0)].astype(float); bv = BVHTree.FromPolygons([tuple(v) for v in D[f - int(d0)].astype(float)], polys); N = np.zeros_like(V); n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]])
        for c in range(3): np.add.at(N, T[:, c], n)
        N = N[k] / np.maximum(np.linalg.norm(N[k], axis=1, keepdims=True), 1e-12); d = V[k] - o; s = np.linalg.norm(d, axis=1); d /= s[:, None]; cs = -(N * d).sum(1); h = np.zeros(len(k))
        for j in np.where(cs > -.10)[0]:
            hit = bv.ray_cast(tuple(o), tuple(d[j]), float(s[j]) + REACH)
            if hit[0] is None: continue
            g = hit[3] - s[j]                                                                   # > 0: the skin stands in front of the first cloth
            if g > -GAP: h[j] = (g + GAP) / max(cs[j], .45)
        mv[i] = h; log.append((f, int((h > GAP / .45).sum()), 1000 * h.max()))
    mv = np.minimum(mv, .024); mv = np.stack([(near * q[None]).max(1) for q in mv]); mv = gaussian_filter1d(maximum_filter1d(mv, 5, axis=0, mode="nearest"), 1.3, axis=0, mode="nearest"); print("frames with skin drawn in:", [(int(f), "%d pts" % (q > .004).sum(), "%.1f mm" % (1000 * q.max())) for f, q in zip(fr, mv) if q.max() > .006][::8])
    if write:
        O = B.copy()
        for i, f in enumerate(fr):
            V = B[f - int(b0)]; N = np.zeros((len(V), 3)); n = np.cross(V[T[:, 1]] - V[T[:, 0]], V[T[:, 2]] - V[T[:, 0]]).astype(float)
            for c in range(3): np.add.at(N, T[:, c], n)
            N = N[k] / np.maximum(np.linalg.norm(N[k], axis=1, keepdims=True), 1e-12); O[f - int(b0), k] -= (N * mv[i][:, None]).astype(np.float32)
        pc2.write(C + "body.pc2", O, b0); print("written")
    return log


if __name__ == "__main__":
    log = run("write" in sys.argv); print("standing out before:", [(f, n, round(float(h), 1)) for f, n, h in log if n][::4])

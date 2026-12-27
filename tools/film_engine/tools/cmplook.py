"""the engine's finished picture beside the film's: cmplook.py raw frame W out.jpg"""
import sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from cmp import raw, S
srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
a = srgb(np.clip(raw(sys.argv[1])[..., :3], 0, 1)); f, W = int(sys.argv[2]), int(sys.argv[3]); z = np.load(S + "/gm/ref/look_%04d_%d.npz" % (f, W)); F = np.clip(z["fin"], 0, 1); m = z["m"]; print("sizes", a.shape, F.shape)
for n, k in (("open sky", m > .98), ("ground+him", m < .02)): A, B = a[k] * 255, F[k] * 255; print("%-10s engine %s film %s  mean gap %s  typical gap %.1f of 255" % (n, A.mean(0).round(1), B.mean(0).round(1), (A.mean(0) - B.mean(0)).round(1), np.abs(A - B).mean()))
pic = lambda x: (x * 255 + .5).astype(np.uint8)[..., ::-1]; cv2.imwrite(sys.argv[4], np.concatenate([pic(F), pic(a)], 0), [1, 94])

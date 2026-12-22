"""how the film's head skin brightens where one sees it edge-on (from the balls of skin_ball.py): light = by lamp angle x by eye angle -> data/skin_view.npz"""
import numpy as np; np.set_printoptions(linewidth=200, precision=3, suppress=True); S = __import__("os").environ["FILM_WORK"] + ""; N = 16; out = {}
for r in ("0.60", "1.00", "1.80", "3.50", "8.00"):
    d = np.load("/tmp/film_ball_pix_head_%s.npz" % r); L, u, z = d["L"].astype(float), d["u"], d["z"]; q = (u * u + z * z < .985) & (z > .08); nv = np.sqrt(np.clip(1 - u * u - z * z, 0, 1)); i = np.clip((nv[q] * N).astype(int), 0, N - 1); j = np.clip((z[q] * 20).astype(int), 0, 19); V = np.ones((N, 3))
    for k in range(3):
        l = L[q][:, k]
        for _ in range(40): A = np.bincount(j, l * V[i, k], 20) / np.maximum(np.bincount(j, V[i, k] ** 2, 20), 1e-9); v = np.bincount(i, l * A[j], N) / np.maximum(np.bincount(i, A[j] ** 2, N), 1e-9); V[:, k] = np.where(v > 0, v, V[:, k]); V[:, k] /= np.interp(.6, (np.arange(N) + .5) / N, V[:, k])
        e = l - A[j] * V[i, k]; print(r, "rgb"[k], "seen", V[:, k], "miss %.3f" % (np.abs(e).mean() / l.mean()))
    out[r] = V
np.savez(S + "/gm/data/skin_view.npz", **out)

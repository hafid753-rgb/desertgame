"""which way the blade faces, as a small picture (across, along): the film's own mesh, so that the game can look several times inside one pixel"""
import sys, numpy as np
S = __file__.rsplit("/gm/", 1)[0]; sys.path.insert(0, S + "/tz/src"); import takouba as T
V, F, uv = T.blade(); nz, nu = 420, 57; n = nz * nu; F = F[:len(F) // 2]; N = np.zeros((n, 3))
for a, b, c in ((0, 1, 3), (1, 2, 0), (2, 3, 1), (3, 0, 2)):                                  # corner by corner, weighted by its angle
    p = V[F[:, a]]; e = V[F[:, b]] - p; f = V[F[:, c]] - p; x = np.cross(e, f); l = np.linalg.norm(x, axis=1, keepdims=True); ang = np.arctan2(l[:, 0], (e * f).sum(1)); np.add.at(N, F[:, a], x / np.maximum(l, 1e-30) * ang[:, None])
N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-30); N *= np.sign(N[n // 2, 1]); G = N.reshape(nz, nu, 3); u = uv[:n].reshape(nz, nu, 2)
W, H = 256, 1024; x = (np.arange(W) + .5) / W; y = (np.arange(H) + .5) / H; A = np.stack([[np.interp(x, u[i, :, 0], G[i, :, k]) for i in range(nz)] for k in (0, 2)], -1); B = np.stack([np.stack([np.interp(y, u[:, 0, 1], A[:, j, k]) for j in range(W)], 1) for k in range(2)], -1).astype(np.float16)
print("side", G[nz // 2, nu // 2], "range", B.reshape(-1, 2).min(0), B.reshape(-1, 2).max(0)); open(S + "/gm/proj/game/film/data/blade.tex", "wb").write(np.array([W, H, 2], np.uint32).tobytes() + B.tobytes())

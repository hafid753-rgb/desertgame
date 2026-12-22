"""World positions of his eyes and face over the film (for the cameras and the star angles)."""
import sys, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import hair_sim as HS, kidgeo as K
from scipy.ndimage import gaussian_filter1d
C = HS.C; z = np.load(C + "anim.npz"); s, T, hb = HS.anchor(); kd = K.Kid(C + "kid.npz"); D = gaussian_filter1d(z["headR"].astype(float), 1., axis=0); U, _, Vt = np.linalg.svd(D); D = U @ Vt; X = gaussian_filter1d(z["headX"].astype(float), 1., axis=0); t = z["fr"] / 24.; k = t >= -1.01
def W(p): r = s * np.array([p[0], -p[2], p[1]]) + T; return np.einsum("nij,j->ni", D, r - hb) + X
P = dict(eyeL=kd.eyeL[:3] + [0, -.05, 1.35], eyeR=kd.eyeR[:3] + [0, -.05, 1.35], mid=np.array([0, .9, 7.4])); out = {n: gaussian_filter1d(W(p), 4, axis=0)[k] for n, p in P.items()}; np.savez(C + "eyes_path.npz", t=t[k], R=D[k], **out); f = -D[k] @ np.array([0, 1., 0])
for q in (0, 2, 5, 8, 10, 12): i = np.argmin(abs(t[k] - q)); print(q, "eyeL", out["eyeL"][i].round(3), "facing", f[i].round(3), "pitch deg", np.degrees(np.arcsin(f[i][2])).round(1))

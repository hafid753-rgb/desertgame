"""The boy's hair over the whole film: guides in head space (cm), one array per frame.
usage: hair_sim.py  ->  cache/hair_guides.npy (frames 0..612)"""
import sys, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import kidgeo as K
C = K.__file__.rsplit("/", 2)[0] + "/cache/"; SC = 1.04


def anchor():
    """rest-pose placement of the detailed head on the body: p_world_rest = S * B(kid) + T"""
    b = np.load(C + "body.npz"); g = b["grp"]; F = b["F"]; P = b["P"]; e = []
    for n in ("joint-l-eye", "joint-r-eye"): f = F[g == n]; e.append(P[np.unique(f[f >= 0])].mean(0))
    k = np.load(C + "kid.npz"); kd = K.Kid(C + "kid.npz"); m = (kd.eyeL[:3] + kd.eyeR[:3]) / 2; s = SC * .01; return s, (e[0] + e[1]) / 2 - s * np.array([m[0], -m[2], m[1]]), b["head"][[str(q) for q in b["bones"]].index("head")]


def wind_speed(t):
    k = np.array(((0, .8), (9.5, .9), (10.3, 1.5), (12, 1.0), (13.5, .9), (17., 1.2), (18.6, 1.5), (19.6, 2.1), (21, 2.0), (22.0, 3.4), (22.9, 2.7), (23.8, 3.5), (25.5, 3.0))); return float(np.interp(t, k[:, 0], k[:, 1])) * (1 + .16 * np.sin(t * 1.3) + .10 * np.sin(t * 3.1 + 1.))


if __name__ == "__main__":
    kid = K.Kid(C + "kid.npz"); rng = np.random.default_rng(3); nh, nf = 26000, 26000
    # same random stream as head_bl.Head uses, so the guides match its roots
    import head_guides
    h = head_guides.make(kid); z = np.load(C + "anim.npz"); fr = z["fr"]; D, X = z["headR"].astype(float), z["headX"].astype(float); s, T, hb = anchor(); A = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]])                      # kid -> blender axes
    from scipy.ndimage import gaussian_filter1d
    D = gaussian_filter1d(D, 1., axis=0); U, _, Vt = np.linalg.svd(D); D = U @ Vt; X = gaussian_filter1d(X, 1., axis=0); W0 = np.array([.82, .55, .10]); W0 /= np.linalg.norm(W0); f0 = int(np.searchsorted(fr, -30)); out = np.zeros((613, *h.x.shape), np.float32); t0 = time.time(); r2 = np.random.default_rng(9); ks = r2.normal(size=(6, 3)); ks = ks / np.linalg.norm(ks, axis=1, keepdims=True) * 2 * np.pi / np.array([26, 18, 13, 9, 7, 5])[:, None]; am = r2.normal(size=(6, 3)); am = am / np.linalg.norm(am, axis=1, keepdims=True) * np.array([.42, .36, .30, .24, .18, .14])[:, None]; ph = r2.uniform(0, 6.28, 6); acc_v = np.gradient(np.gradient(X, axis=0), axis=0) * 24 * 24; om = np.zeros_like(X)
    for i in range(1, len(D) - 1): Q = D[i + 1] @ D[i - 1].T; om[i] = np.array([Q[2, 1] - Q[1, 2], Q[0, 2] - Q[2, 0], Q[1, 0] - Q[0, 1]]) * .5 * 12
    al = np.gradient(om, axis=0) * 24
    for i in range(f0, len(fr)):
        t = fr[i] / 24.; M = (D[i] @ A).T; g = np.array([0, 0, -981.]); gk = M @ g - np.array([0, -981., 0]); sp = wind_speed(max(t, 0)); w = M @ W0; ac = M @ (acc_v[i] * 100); omk, alk = M @ om[i], M @ al[i]; ck = np.array([0., 0., -2.])
        def f(p):
            tb = sum(np.sin(p @ ks[j] - t * sp * 100 * .55 * np.linalg.norm(ks[j]) * .22 + ph[j])[..., None] * am[j] for j in range(6)); r = (p - ck); return gk * .55 + 78. * sp * (w + .75 * tb) - ac * .8 - np.cross(np.broadcast_to(alk, r.shape), r) * .8 - np.cross(omk, np.cross(np.broadcast_to(omk, r.shape), r)) * .8
        h.step(1 / 24., f)
        if fr[i] >= 0: out[fr[i]] = h.x
        if i % 60 == 0: print(round(t, 2), "s; largest lean %.1f cm" % np.linalg.norm(h.x - h.rest, axis=-1).max(), "median tip %.1f" % np.median(np.linalg.norm(h.x - h.rest, axis=-1)[:, -1]), round(time.time() - t0), "s", flush=True)
    np.save(C + "hair_guides.npy", out)

"""How light wanders under his skin before it comes out again: the film's own random walk, for every point of the once refined head, on the head's real shape (so it also finds its way through an ear).
face_sss.py [walks]   (rtenv, after face_light.py)   -> data/face/sss.npz: for each colour a sparse matrix, light that falls on the points -> light the lens sees come out"""
import sys, json, struct, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); from face_light import *
from scipy.sparse import coo_matrix, save_npz, diags
from scipy.spatial import cKDTree
RAD = np.array([1., .36, .20]) * .0030 / S_; IOR, G = 1.4, .75


def tex(n): b = open(S + "/gm/proj/game/film/data/" + n, "rb").read(); w, h, c = struct.unpack("<III", b[:12]); return np.frombuffer(b[12:], np.float16).reshape(h, w, c).astype(np.float32)
def bil(t, uv): h, w = t.shape[:2]; x, y = np.clip(uv[:, 0] * w - .5, 0, w - 1.001), np.clip((1 - uv[:, 1]) * h - .5, 0, h - 1.001); i, j = x.astype(int), y.astype(int); f, g = (x - i)[:, None], (y - j)[:, None]; return (t[j, i] * (1 - f) + t[j, i + 1] * f) * (1 - g) + (t[j + 1, i] * (1 - f) + t[j + 1, i + 1] * f) * g


def depth(A, rad):                                               # colour of the skin -> how far light runs and how much survives a turn (bssrdf_setup_radius, subsurface_random_walk_remap)
    e = 1 / IOR; F = e * (-1.440 * e + .710) + .668 + .0636 * IOR; f43 = 4 / 3 * (1 + F) / (1 - F); lo, hi = np.zeros_like(A), np.ones_like(A)
    for _ in range(12): m = (lo + hi) / 2; s = np.sqrt(3 * (1 - m)); r = .5 * m * (1 + np.exp(-f43 * s)) * np.exp(-s); lo, hi = np.where(r < A, m, lo), np.where(r < A, hi, m)
    d = rad * np.sqrt(3 * (1 - m)); g = G; p = lambda c: sum(q * g ** i for i, q in enumerate(c))
    a = p((1.8260523782, -1.28451056436, -1.79904629312, 9.19393289202, -22.8215585862, 32.0234874259, -23.6264803333, 7.21067002658)); b = 4.98511194385 + .127355959438 * np.exp(p((0, 31.1491581433, -201.847017512, 841.576016723, -2018.09288505, 2731.71560286, -1935.41424244, 559.009054474))); c = p((1.09686102424, -.394704063468, 1.05258115941, -8.83963712726, 28.8643230661, -46.8802913581, 38.5402837518, -12.7181042538))
    dd = p((.496310210422, .360146581622, -2.15139309747, 17.8896899217, -55.2984010333, 82.065982243, -58.5106008578, 15.8478295021)); ee = 4.23190299701 + .00310603949088 * np.exp(p((0, 76.7316253952, -594.356773233, 2448.8834203, -5576.68528998, 7116.60171912, -4763.54467887, 1303.5318055))); ff = p((2.40602999408, -2.51814844609, 9.18494908356, -79.2191708682, 259.082868209, -403.613804597, 302.85712436, -87.4370473567))
    bl = A ** .25; al = np.clip((1 - bl) * a * np.arctan(b * A) ** c + bl * dd * np.arctan(ee * A) ** ff, 0, .999999); return 1 / d / (1 - g), al


@njit(cache=True)
def frame_(n):
    s = 1. if n[2] >= 0 else -1.; a = -1. / (s + n[2]); b = n[0] * n[1] * a; return np.array([1 + s * n[0] * n[0] * a, s * b, -s * n[0]]), np.array([b, s + n[1] * n[1] * a, -n[1]])


@njit(parallel=True, cache=True)
def enter(N, V, R, D):                                           # half of it scatters in every direction, half is bent in through a rough surface as it is seen
    for i in prange(len(N)):
        n = N[i]; X, Y = frame_(n); nv = (n * V[i]).sum()
        if R[i, 0] < .5 or nv <= .02: r = np.sqrt(R[i, 1]); p = 6.283185307 * R[i, 2]; D[i] = -(n * np.sqrt(1 - R[i, 1]) + X * r * np.cos(p) + Y * r * np.sin(p)); continue
        l0, l1, l2 = (X * V[i]).sum(), (Y * V[i]).sum(), nv; q = np.sqrt(l0 * l0 + l1 * l1); t0, t1 = (-l1 / q, l0 / q) if q > 1e-6 else (1., 0.); b0, b1, b2 = -l2 * t1, l2 * t0, l0 * t1 - l1 * t0                  # rough as can be: normals seen from here, spread over the half ball
        r = np.sqrt(R[i, 1]); p = 6.283185307 * R[i, 2]; a = r * np.cos(p); b = r * np.sin(p); s = .5 * (1 + l2); b = (1 - s) * np.sqrt(1 - a * a) + s * b; c = np.sqrt(max(0., 1 - a * a - b * b)); h0, h1, h2 = a * t0 + b * b0 + c * l0, a * t1 + b * b1 + c * l1, max(1e-6, b * b2 + c * l2)
        H = X * h0 + Y * h1 + n * h2; H /= np.sqrt((H * H).sum()); ch = (H * V[i]).sum(); ne = 1 / 1.4; dn = np.sqrt(max(1 - ne * ne * (1 - ch * ch), 1e-12)); D[i] = -ne * V[i] + (ne * ch - dn) * H


@njit(parallel=True, cache=True)
def turn(D, R, g):
    for i in prange(len(D)):
        if abs(g) < 1e-3: c = 1 - 2 * R[i, 0]
        else: k = (1 - g * g) / (1 - g + 2 * g * R[i, 0]); c = (1 + g * g - k * k) / (2 * g)
        s = np.sqrt(max(0., 1 - c * c)); p = 6.283185307 * R[i, 1]; X, Y = frame_(D[i]); D[i] = D[i] * c + X * s * np.cos(p) + Y * s * np.sin(p)


def walk(sc, P, N, V, sig, al, F, rg, most=256):                 # -> which point (row), three corners, their weights
    n = len(P); D = np.empty((n, 3)); enter(N, V, rg.random((n, 3)), D); ok = (D * N).sum(1) < 0; at = P - N * .0015; row = np.arange(n)[ok]; at, D, sig, al = at[ok], D[ok], sig[ok], al[ok]; w = np.ones(len(row)); out = []
    for b in range(most):
        s_, g = (sig, G) if b <= 9 else (sig * (1 - al * G), 0.); a_ = al if b <= 9 else al * (1 - G) / (1 - al * G)
        if b: turn(D, rg.random((len(D), 2)), g)
        t = -np.log(1 - rg.random(len(D))) / s_; q = sc.run(at.astype(np.float32), D.astype(np.float32), dists=t.astype(np.float32), query="INTERSECT", output=1); hit = q["primID"] >= 0
        if hit.any(): h = hit; f = F[q["primID"][h]]; u, v = q["u"][h], q["v"][h]; out.append((np.repeat(row[h], 3), f.ravel(), (np.stack([1 - u - v, u, v], 1) * w[h, None]).ravel()))
        k = ~hit; at, D, w, sig, al, row, t, a_ = at[k] + D[k] * t[k, None], D[k], w[k] * a_[k], sig[k], al[k], row[k], t[k], a_[k]
        low = w < .08; die = low & (rg.random(len(w)) > w / .08); w = np.where(low, .08, w); k = ~die; at, D, w, sig, al, row = at[k], D[k], w[k], sig[k], al[k], row[k]
        if not len(row): break
    return [np.concatenate(x) for x in zip(*out)]


def near_(P, N, r, bend):                                        # mean over the neighbours on the same side of the skin
    q = cKDTree(P).sparse_distance_matrix(cKDTree(P), 2.2 * r, output_type="coo_matrix"); k = (N[q.row] * N[q.col]).sum(1); w = np.exp(-(q.data / r) ** 2 / 2 - ((1 - np.clip(k, -1, 1)) / (bend * .12)) ** 2 / 2); m = coo_matrix((w, (q.row, q.col)), q.shape).tocsr(); m = m + diags(np.ones(len(P))); return diags(1 / np.asarray(m.sum(1)).ravel()) @ m


if __name__ == "__main__":
    t0 = time.time(); M = int(sys.argv[1]) if len(sys.argv) > 1 else 64; rg = np.random.default_rng(3); z = np.load(D + "shape.npz"); L = np.load(D + "light.npz"); f = int(L["frame"]); j = int(np.where(z["fr"] == f)[0][0]); rows = json.load(open(D + "frames.json")); P = (z["R0"] + z["D"][j].astype(np.float32)).astype(float); vn = normals(P, z["Ff"]); ring = L["ring"]; n1 = int(ring.max()) + 1; P1, N1 = P[:n1], vn[:n1]; T = np.concatenate([ring[:, [0, 1, 2]], ring[:, [0, 2, 3]]]); gn = np.cross(P1[T[:, 1]] - P1[T[:, 0]], P1[T[:, 2]] - P1[T[:, 0]]); print("faces that look out:", ((gn * N1[T[:, 0]]).sum(1) > 0).mean())
    uv = np.zeros((n1, 2)); mi = np.zeros(n1, int); uv[z["Ff"][:, 0]] = z["uvf"][:, 0]; mi[z["Ff"][:, 0]] = z["mif"]; A = np.where((mi == 0)[:, None], bil(tex("skin_face.tex"), uv), bil(tex("skin_head.tex"), uv)); A = np.clip(A, .012, .8); print("skin colour", np.median(A[L["seen"]], 0).round(3))
    cam = np.mean([r["cam_head"] for r in rows if 10 <= r["f"] <= 250], 0); V = unit(cam - P1); nv = (V * N1).sum(1); V = np.where((nv < .15)[:, None], unit(V + N1 * (.15 - nv)[:, None] * 1.2), V); nv = (V * N1).sum(1); sc = rtcs.EmbreeScene(); TriangleMesh(sc, P1[T].astype(np.float32)); s1 = np.where(L["seen"])[0]; print("typical place of the lens", cam.round(1), "points", len(s1))
    if len(sys.argv) > 2 and sys.argv[2] == "flat":              # check: a flat skin has to give back exactly its colour
        q = np.array([[-500, 0, -500], [500, 0, -500], [500, 0, 500], [-500, 0, 500]], float); s2 = rtcs.EmbreeScene(); F2 = np.array([[0, 2, 1], [0, 3, 2]]); TriangleMesh(s2, q[F2].astype(np.float32))
        for a in (.27, .125, .07):
            sg, al = depth(np.full(40000, a), RAD[0])
            for c in (1., .7, .3): v = np.array([np.sqrt(1 - c * c), c, 0]); r, k, w = walk(s2, np.zeros((40000, 3)) + [3., 0, 5.], np.tile([0., 1, 0], (40000, 1)), np.tile(v, (40000, 1)), sg, al, F2, rg); print("flat skin of colour", a, "seen at", c, "gives", round(w.sum() / 40000 / a, 3), "reach cm", round(1 / sg[0], 4), "survives", round(al[0], 4))
        raise SystemExit
    o = dict(nv=nv, A=A)
    for c in range(3):
        sg, al = depth(A[s1, c], RAD[c]); S1 = None; m_ = 16
        for b in range(M // m_): r, k, w = walk(sc, np.repeat(P1[s1], m_, 0), np.repeat(N1[s1], m_, 0), np.repeat(V[s1], m_, 0), np.repeat(sg, m_), np.repeat(al, m_), T, rg); q = coo_matrix((w, (s1[r // m_], k)), (n1, n1)).tocsr(); S1 = q if S1 is None else S1 + q
        S1 = S1.multiply(1 / (M // m_ * m_ * A[:, c:c + 1])).tocsr(); S1.data = S1.data.astype(np.float32); t = np.asarray(S1.sum(1)).ravel()[s1]; print("colour", c, "comes out again 5/50/95 %", np.percentile(t, (5, 50, 95)).round(2), "entries a point", S1.nnz / len(s1), "reach", np.median(1 / sg).round(4), "%.0f s" % (time.time() - t0), flush=True)
        q = np.maximum(t, 1e-3); K_ = near_(P1[s1], N1[s1], .16, .5); g = K_ @ q; S1 = diags(np.bincount(s1, g / q, n1)) @ S1; print("   smoothed, before/after rms", np.std(np.log(q / g)).round(3)); save_npz(D + "sss_%d.npz" % c, S1.tocsr())
    np.savez(D + "sss.npz", **o)

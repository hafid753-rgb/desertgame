"""Skin maps painted per texel in the head's rest space (no UV seams):
albedo (melanin / haemoglobin model), roughness, height (pores, furrows, lip
creases), and masks. Usage: skin_maps.py kid.npz outdir size"""
import sys, os, time
import numpy as np
from scipy.spatial import cKDTree
from scipy.ndimage import gaussian_filter, distance_transform_edt
import cv2

d = np.load(sys.argv[1]); OUT = sys.argv[2]; SZ = int(sys.argv[3])
N, F, FT, VT, mat = d["N"], d["F"], d["FT"], d["VT"], d["mat"]
mats = [str(m) for m in d["mats"]]; lm = N[d["lm"]]
rng = np.random.default_rng(5)


def raster(mname, size):
    """texel -> rest position (cm), triangle normals ignored; NaN outside"""
    sel = mat == mats.index(mname); f, ft = F[sel], FT[sel]
    uv = VT.copy(); uv = uv - np.floor(uv[ft[ft >= 0]].min(0))
    P = np.full((size, size, 3), np.nan, np.float32)
    tris = []
    for a, b in zip(f, ft):
        k = [i for i in range(len(a)) if a[i] >= 0]
        for j in range(1, len(k) - 1):
            tris.append((a[k[0]], a[k[j]], a[k[j + 1]], b[k[0]], b[k[j]], b[k[j + 1]]))
    tris = np.array(tris)
    for a0, a1, a2, b0, b1, b2 in tris:
        p = uv[[b0, b1, b2]] * size; p[:, 1] = size - p[:, 1]
        x0, y0 = np.floor(p.min(0) - 1).astype(int); x1, y1 = np.ceil(p.max(0) + 1).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0); x1, y1 = min(x1, size - 1), min(y1, size - 1)
        if x1 < x0 or y1 < y0: continue
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + .5, np.arange(y0, y1 + 1) + .5)
        v0, v1 = p[1] - p[0], p[2] - p[0]; den = v0[0] * v1[1] - v1[0] * v0[1]
        if abs(den) < 1e-9: continue
        qx, qy = gx - p[0, 0], gy - p[0, 1]
        u = (qx * v1[1] - v1[0] * qy) / den; v = (v0[0] * qy - qx * v0[1]) / den
        e = 0.75 / max(np.sqrt(abs(den)), 1e-3)
        m = (u >= -e) & (v >= -e) & (u + v <= 1 + e)
        if m.any():
            w = 1 - u[m] - v[m]
            P[gy[m].astype(int), gx[m].astype(int)] = w[:, None] * N[a0] + u[m][:, None] * N[a1] + v[m][:, None] * N[a2]
    return P


def dilate(P):
    bad = np.isnan(P[..., 0])
    idx = distance_transform_edt(bad, return_distances=False, return_indices=True)
    return P[tuple(idx)], ~bad


# --- value noise in 3D (rest space), a few octaves, on a KD-free lattice
def vnoise(p, freq, seed):
    q = p * freq; i = np.floor(q).astype(np.int64); f = q - i; f = f * f * (3 - 2 * f)
    def h(ix, iy, iz):
        n = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (seed * 2654435761)
        n = (n ^ (n >> 13)) * 1274126177; return ((n ^ (n >> 16)) & 0xffff) / 65535.0
    out = 0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (f[..., 0] if dx else 1 - f[..., 0]) * (f[..., 1] if dy else 1 - f[..., 1]) * (f[..., 2] if dz else 1 - f[..., 2])
                out = out + w * h(i[..., 0] + dx, i[..., 1] + dy, i[..., 2] + dz)
    return out * 2 - 1


def fbm(p, freq, octs, seed, gain=.5):
    a, s, n = 1., 0., 0.
    for o in range(octs):
        s = s + a * vnoise(p, freq * 2 ** o, seed + o); n += a; a *= gain
    return s / n


def spline(pts, n=240, closed=True):
    pts = np.asarray(pts); m = len(pts); t = np.linspace(0, m if closed else m - 1, n, endpoint=not closed)
    i = np.floor(t).astype(int); f = (t - i)[:, None]
    g = (lambda k: pts[k % m]) if closed else (lambda k: pts[np.clip(k, 0, m - 1)])
    p0, p1, p2, p3 = g(i - 1), g(i), g(i + 1), g(i + 2)
    return .5 * (2 * p1 + (p2 - p0) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f ** 2 + (3 * p1 - p0 - 3 * p2 + p3) * f ** 3)


def inside_xy(P, poly):
    """signed distance (cm, + inside) to a closed contour seen from the front"""
    tr = cKDTree(poly[:, :2]); dd = tr.query(P[..., :2].reshape(-1, 2), workers=-1)[0].reshape(P.shape[:-1])
    x, y = P[..., 0], P[..., 1]; ins = np.zeros(x.shape, bool); n = len(poly)
    bb = (x > poly[:, 0].min()) & (x < poly[:, 0].max()) & (y > poly[:, 1].min()) & (y < poly[:, 1].max())
    xs, ys = x[bb], y[bb]; c = np.zeros(xs.shape, bool)
    for k in range(n):
        a, b = poly[k], poly[(k + 1) % n]
        cr = ((a[1] > ys) != (b[1] > ys)) & (xs < (b[0] - a[0]) * (ys - a[1]) / (b[1] - a[1] + 1e-12) + a[0]); c ^= cr
    ins[bb] = c
    return np.where(ins, dd, -dd)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


MEL = np.array([-0.60, -0.92, -1.10]); HEM = np.array([-0.06, -0.62, -0.42])
BASE = np.log(np.array([0.246, 0.122, 0.066]))


def paint(P):
    """P (...,3) rest cm -> albedo, rough, height (mm), lips mask, scalp mask"""
    s = P.shape[:-1]; p = P.reshape(-1, 3).astype(np.float64)
    def g(c, r): return np.exp(-.5 * (((p - np.asarray(c)) / np.asarray(r)) ** 2).sum(1))
    mel = 0.10 * fbm(p, .35, 3, 1) + 0.055 * fbm(p, 2.2, 3, 7) + 0.05 * fbm(p, 9, 3, 13)
    hem = 0.10 * fbm(p, .6, 3, 21) + 0.07 * fbm(p, 4, 3, 27) + 0.05 * fbm(p, 14, 2, 31)
    front = smooth(2, 6, p[:, 2])
    for sx in (-1, 1):
        hem += .34 * g([sx * 3.7, -.6, 7.4], (1.5, 1.3, 1.6))              # cheeks
        eye = lm[36:42].mean(0) if sx < 0 else lm[42:48].mean(0)
        und = eye + [0.0, -.75, -.1]
        mel += .22 * g(und, (1.05, .36, 1.)); hem += .16 * g(und, (1.05, .36, 1.))    # under the eye
        lid = eye + [0, .55, 0]; mel += .34 * g(lid, (1.30, .40, 1.1)); hem += .24 * g(lid, (1.25, .38, 1.1))
        inn = lm[39] if sx < 0 else lm[42]; hem += .30 * g(inn, (.22, .2, .4))
        ear = np.array([sx * 7.0, 1.6, .6]); hem += .30 * g(ear, (1.1, 2.6, 1.8))
        al = lm[31] if sx < 0 else lm[35]; hem += .30 * g(al + [sx * .25, .25, 0], (.35, .4, .6)); mel += .10 * g(al + [sx * .35, .1, 0], (.35, .5, .6))
    hem += .26 * g(lm[30], (.75, .65, .8))
    mel += .12 * g([0, 8.2, 8.0], (3.8, 2.2, 3)) - .05 * g(lm[28], (.35, 1.1, .8))
    mel += .16 * g(lm[51] + [0, .35, 0], (1.9, .32, 1.)) + .10 * g(lm[57] + [0, -.35, 0], (1.5, .35, 1.))
    mel += .16 * smooth(-7.2, -10.5, p[:, 1])                               # neck, chest
    # lips
    out = spline(lm[48:60]); inn = spline(lm[60:68])
    sd = inside_xy(p, out); lipd = np.where(np.abs(p[:, 1] - lm[62][1]) < 2.2, sd, -9) ; lipd = np.where(p[:, 2] > lm[48][2] - 1.6, lipd, -9)
    edge = .035 * fbm(p, 6, 2, 41)
    lip = smooth(-.05, .11, lipd + edge)
    up = smooth(lm[62][1] - .03, lm[62][1] + .08, p[:, 1])
    wet = smooth(.45, .10, np.abs(p[:, 1] - lm[62][1])) * lip
    mel += lip * (.40 * up + .20 * (1 - up)) - .10 * wet * (1 - up)
    hem += lip * (.42 + .20 * (1 - up)) + .22 * wet
    rimline = np.exp(-(lipd / .06) ** 2) * (lipd > -1); mel -= .10 * rimline * (1 - lip * .5)
    # brows: follicles darken the skin under the hairs
    brow = 0
    for ix in (range(17, 22), range(22, 27)):
        e = d["eyeR"] if ix[0] == 17 else d["eyeL"]; sg = -1 if ix[0] == 17 else 1; c = spline(np.stack([e[0] + sg * np.array([-1.80, -1.10, -.20, .75, 1.58, 2.20]), e[1] + np.array([1.60, 1.74, 1.87, 1.96, 1.86, 1.55])], 1), 90, False); dd = cKDTree(c).query(p[:, :2], workers=-1)[0]; brow = np.maximum(brow, smooth(.60, .10, dd + .1 * fbm(p, 5, 2, 51)) * front)
    mel += .34 * brow
    # scalp under the hair
    hl = 9.3 - .30 * np.abs(p[:, 0]) ** 1.25 * .35
    ang = p[:, 1] - np.interp(np.abs(p[:, 0]), [0, 3, 5, 6.2, 7.2, 9], [9.15, 9.0, 7.7, 5.2, 3.0, 3.0]) - 1.1 * smooth(4, -1, p[:, 2]) * -5
    scalp = smooth(-.55, .75, ang + .35 * fbm(p, 2.5, 3, 61))
    mel += 1.15 * scalp
    # freckles and a few moles
    fr = cKDTree(rng.normal([0, 1.0, 9], [3.6, 1.5, 2.2], (420, 3))); dd = fr.query(p, workers=-1)[0]
    mel += .16 * smooth(.055, .015, dd) * front
    surf = N[: 9409]; pick = surf[[int(np.argmin(((surf - t) ** 2).sum(1))) for t in ([3.6, -1.9, 9], [-2.2, 1.0, 10], [-5.0, 2.2, 7.2], [1.3, -5.0, 9.6], [4.9, 6.0, 7.5])]]
    for c, r, k in zip(pick, (.075, .05, .06, .06, .05), (.9, .8, .8, .75, .7)): mel += k * smooth(r * 1.3, r * .6, np.linalg.norm(p - c, axis=1))
    # pores and furrows
    ext = N[:11248]; area = 700.0
    base = N[F[(mat == mats.index("M_Face")) | (mat == mats.index("M_BackHead"))]]
    q = base[:, :3]; ar = .5 * np.linalg.norm(np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0]), axis=1); pr = ar / ar.sum()
    def scatter(n, sd_):
        r2 = np.random.default_rng(sd_); t = r2.choice(len(base), n, p=pr); quad = base[t]; u, v = r2.random((2, n, 1))
        return quad[:, 0] * (1 - u) * (1 - v) + quad[:, 1] * u * (1 - v) + quad[:, 2] * u * v + quad[:, 3 if base.shape[1] > 3 else 2] * (1 - u) * v
    good = base.shape[1] == 4
    d1 = cKDTree(scatter(70000, 1)).query(p, workers=-1)[0]
    dens = .35 + .65 * np.clip(g(lm[30], (1.6, 1.8, 2.2)) + .8 * g([3.0, -.2, 9], (2, 1.6, 2)) + .8 * g([-3.0, -.2, 9], (2, 1.6, 2)) + .5 * g([0, 6.5, 10], (3.5, 1.6, 2)), 0, 1)
    pore = np.exp(-(d1 / .012) ** 2)
    k2 = cKDTree(scatter(900000, 2)).query(p, k=2, workers=-1)[0]; fur = np.exp(-((k2[:, 1] - k2[:, 0]) / .0055) ** 2)
    k3 = cKDTree(scatter(260000, 3)).query(p, k=2, workers=-1)[0]; fur2 = np.exp(-((k3[:, 1] - k3[:, 0]) / .008) ** 2)
    height = -.060 * pore * dens - .013 * fur - .017 * fur2 + .030 * fbm(p, 5, 3, 71) + .012 * fbm(p, 30, 2, 77)
    # lip creases, mostly vertical, deeper on the lower lip
    fan = p[:, 0] * (1 - .16 * np.clip(np.abs(p[:, 1] - lm[62][1]), 0, 1.2)) + .035 * fbm(p, 3.5, 2, 85)
    lx = np.stack([fan, p[:, 1] * .05, 0 * p[:, 2]], 1); half = .7 * vnoise(np.stack([fan, p[:, 1] * .6, 0 * fan], 1), 6, 87)
    cr = np.abs(vnoise(lx, 9.5, 81)); cr2 = np.abs(vnoise(lx, 21, 83))
    height = height * (1 - .75 * lip) - lip * (.075 * smooth(.22, 0, cr) * smooth(-.35, .35, half) + .030 * smooth(.3, 0, cr2)) * (.75 + .5 * (1 - up))
    # thin creases of the lids
    for sx in (-1, 1):
        eye = lm[36:42].mean(0) if sx < 0 else lm[42:48].mean(0)
        m = g(eye + [0, -.55, 0], (1.1, .30, 1.)); w = np.abs(vnoise(np.stack([p[:, 0] * .25, p[:, 1] - .10 * (p[:, 0] - eye[0]) ** 2, p[:, 2] * .2], 1), 9, 91))
        height -= .030 * m * smooth(.22, 0, w)
    mel += .10 * pore * dens + .035 * fur
    rough = .47 - .10 * g(lm[30], (1.1, 2.4, 1.6)) - .06 * g([0, 7.2, 9.6], (3.2, 1.7, 2)) - .05 * (g([3.6, 1.0, 8.6], (1.3, .8, 1.4)) + g([-3.6, 1.0, 8.6], (1.3, .8, 1.4))) \
        - .05 * lip - .08 * wet + .06 * scalp + .045 * fbm(p, 7, 3, 95) + .10 * pore * dens
    alb = np.exp(BASE + mel[:, None] * MEL + hem[:, None] * HEM)
    return [x.reshape(s + x.shape[1:]).astype(np.float32) for x in (np.clip(alb, .002, .9), np.clip(rough, .12, .9), height, lip, scalp)]


def srgb(x):
    x = np.clip(x, 0, 1); return np.where(x <= .0031308, 12.92 * x, 1.055 * x ** (1 / 2.4) - .055)


def save(tag, mname, size):
    t = time.time(); P = raster(mname, size); P, ok = dilate(P)
    al, ro, he, li, sc = [np.empty((size, size) + ((3,) if k == 0 else ()), np.float32) for k in range(5)]
    for a in range(0, size, 512):                       # rows in blocks (memory)
        r = paint(P[a:a + 512])
        for k, x in zip((al, ro, he, li, sc), r): k[a:a + 512] = x
    cv2.imwrite(OUT + "/%s_albedo.png" % tag, (srgb(al)[..., ::-1] * 65535).astype(np.uint16))
    cv2.imwrite(OUT + "/%s_rough.png" % tag, (np.clip(ro, 0, 1) * 65535).astype(np.uint16))
    cv2.imwrite(OUT + "/%s_height.png" % tag, (np.clip(he / .4 + .6, 0, 1) * 65535).astype(np.uint16))   # 0.4 mm full scale, 0.6 = 0
    cv2.imwrite(OUT + "/%s_lips.png" % tag, (np.clip(li, 0, 1) * 255).astype(np.uint8))
    np.save(OUT + "/%s_pos.npy" % tag, P.astype(np.float16))
    print(tag, size, "%.0f s" % (time.time() - t), "height mm", he.min().round(3), he.max().round(3), "albedo", al.reshape(-1, 3).mean(0).round(3), flush=True)


os.makedirs(OUT, exist_ok=True)
save("face", "M_Face", SZ); save("head", "M_BackHead", SZ // 2)

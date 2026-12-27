"""The real sky over Chinguetti (20.5 N), local sidereal time 18.5 h: he faces
north (-Y, west = +X) with Polaris ahead, the Dipper to the left and
Cassiopeia to the right; the Milky Way's core stands behind him in the south.
Star data: d3-celestial (BSD-3, (c) 2015 Olaf Frohn).

build(): cache/sky_stars.npz, cache/sky_mw.npy (equirect, Blender's layout),
cache/sky_world.exr (for Cycles' world). render(cam, ...): a clean, noise-free
sky plate for one frame."""
import os; os.environ["OPENCV_IO_ENABLE_OPENEXR"] = "1"
import sys, numpy as np, cv2
from scipy.ndimage import gaussian_filter
C = __file__.rsplit("/", 2)[0] + "/cache/"; LAT, LST = np.radians(20.5), np.radians(18.5 * 15)


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


# equatorial -> world: rows are world axes. e_z = zenith, -Y = north, +X = west
def _eq(ra, de): return np.stack([np.cos(de) * np.cos(ra), np.cos(de) * np.sin(ra), np.sin(de)], -1)


ZEN = _eq(LST, LAT); NOR = _eq(LST + np.pi, np.pi / 2 - LAT); WES = np.cross(NOR, ZEN); WES = WES / np.linalg.norm(WES)
if WES @ _eq(LST - np.pi / 2, 0.) < 0: WES = -WES                               # hour angle +6 h is west
E2W = np.stack([WES, -NOR, ZEN])
# galactic frame (J2000)
GC, NGP = _eq(np.radians(266.405), np.radians(-28.936)), _eq(np.radians(192.859), np.radians(27.128)); GY = np.cross(NGP, GC); E2G = np.stack([GC, GY, NGP])


def bv_rgb(bv):
    bv = np.clip(bv, -.4, 2.); T = 4600 * (1 / (.92 * bv + 1.7) + 1 / (.92 * bv + .62)); t = np.clip(T, 2500, 20000) / 100
    r = np.where(t <= 66, 255, 329.7 * np.maximum(t - 60, 1e-3) ** -.1332); g = np.where(t <= 66, 99.47 * np.log(t) - 161.12, 288.12 * np.maximum(t - 60, 1e-3) ** -.0755); b = np.where(t >= 66, 255, np.where(t <= 19, 0, 138.52 * np.log(np.maximum(t - 10, 1e-3)) - 305.04))
    c = (np.clip(np.stack([r, g, b], -1), 0, 255) / 255) ** 2.2; c = c / c.max(-1, keepdims=True); m = c.mean(-1, keepdims=True); return np.clip(m + (c - m) * 1.45, .02, 1.6)


def uv(d):
    """direction -> equirect (Blender world layout), u right, v up, 0..1"""
    return (np.arctan2(d[..., 1], -d[..., 0]) / (2 * np.pi) + .5) % 1., np.arctan2(d[..., 2], np.hypot(d[..., 0], d[..., 1])) / np.pi + .5


def grid(W, H):
    u, v = np.meshgrid((np.arange(W) + .5) / W, 1 - (np.arange(H) + .5) / H); a = (u - .5) * 2 * np.pi; e = (v - .5) * np.pi; return np.stack([-np.cos(e) * np.cos(a), np.cos(e) * np.sin(a), np.sin(e)], -1)


def noise3(p, seed, octs=6, gain=.55, lac=2.05):
    """fbm on the sphere from tiled cubic lattices"""
    from scipy.ndimage import map_coordinates
    r = np.random.default_rng(seed); out = 0; a = 1; n = 0
    for o in range(octs):
        g = r.normal(0, 1, (24, 24, 24)).astype(np.float32); q = (p * lac ** o + 40.) % 24; out = out + a * map_coordinates(g, q.reshape(-1, 3).T, order=1, mode="grid-wrap").reshape(p.shape[:-1]); n += a; a *= gain
    return out / n


def build():
    z = np.load(C + "stars.npz"); d = _eq(np.radians(z["ra"]), np.radians(z["de"])) @ E2W.T; mag = z["mag"]; col = bv_rgb(z["bv"])
    # Milky Way: catalogue outlines (5 brightness levels) rasterised in RA/Dec, then textured
    W, H = 4096, 2048; lev = np.zeros((H, W), np.float32); at = 0
    acc = {k: np.zeros((H, W), np.uint8) for k in np.unique(z["lev"])}
    for n, l in zip(z["rlen"], z["lev"]):
        r = z["rings"][at:at + n].copy(); at += n; r[:, 0] = np.degrees(np.unwrap(np.radians(r[:, 0]))); q = np.stack([(r[:, 0] + 180) / 360 * W, (90 - r[:, 1]) / 180 * H], 1)
        t = np.zeros((H, W), np.uint8)
        for k in (-1, 0, 1): cv2.fillPoly(t, [np.round((q + [k * W, 0]) * 16).astype(np.int32)], 1, cv2.LINE_8, 4)
        acc[l] ^= t
    for k in acc: lev += acc[k]
    lev = gaussian_filter(lev, 14, mode=("nearest", "wrap")) * .6 + gaussian_filter(lev, 34, mode=("nearest", "wrap")) * .4
    G = grid(W, H); e = G @ E2W; ra = np.arctan2(e[..., 1], e[..., 0]); de = np.arcsin(np.clip(e[..., 2], -1, 1)); m = cv2.remap(lev, (((np.degrees(ra) + 180) % 360) / 360 * W - .5).astype(np.float32), ((90 - np.degrees(de)) / 180 * H - .5).astype(np.float32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP) / 5.
    g = e @ E2G.T; l = np.degrees(np.arctan2(g[..., 1], g[..., 0])); b = np.degrees(np.arcsin(np.clip(g[..., 2], -1, 1)))
    n1 = noise3(g * 5, 1); n2 = noise3(g * 14, 2); n3 = noise3(g * 34, 3, 5); gp = g * [1, 1, 2.6]; dn = noise3(gp * 6.5, 4, 7, .6); dn2 = noise3(gp * 17, 5, 6, .6)
    disk = np.exp(-(np.abs(b) / (5.5 + 3.5 * np.exp(-(l / 32) ** 2))) ** 1.35); bulge = np.exp(-((l / 15) ** 2 + ((b + 1.5) / 9.5) ** 2)); reach = .42 + .58 * np.exp(-(l / 75) ** 2)
    I = (.55 * m + .75 * disk * reach) * (1 + .32 * n1 + .22 * n2 + .14 * n3) + 1.25 * bulge * (1 + .20 * n2 + .12 * n3)
    # dust: the Great Rift, ragged, along the plane from the bulge up to Cygnus
    ln = b - 1.2 - 1.8 * np.sin(np.radians(l * 3.1 + 20)) - 1.6 * n1; rift = np.exp(-(ln / (2.3 + 1.7 * np.clip(dn, -1, 1.6))) ** 2) * (np.exp(-((l - 22) / 62) ** 2) * 1.0 + .22); wisps = ss(.05, 1.05, dn2 + .55 * dn) * np.exp(-(b / 9.) ** 2) * np.exp(-(l / 70) ** 2)
    tau = np.clip(2.7 * rift * (1 + .6 * dn) + 1.5 * wisps, 0, 4); I = np.clip(I, 0, None)
    warm = (np.exp(-(l / 34) ** 2) * np.exp(-(b / 11) ** 2))[..., None]; c0 = np.array([.72, .82, 1.0]) * (1 - warm) + np.array([1.0, .80, .60]) * warm; ext = np.exp(-tau[..., None] * np.array([.62, .92, 1.25])); mw = I[..., None] * c0 * ext
    # a few pink nebulae (Lagoon, Trifid, Eagle, North America)
    for (L, Bb, s, a) in ((6.0, -1.2, .75, .9), (7.0, -.3, .4, .6), (17., .8, .55, .7), (15.1, -.7, .5, .7), (85.2, -.3, 1.3, .35), (353.2, .7, .6, .4), (80, 2, 2., .25)):
        dl = (l - L + 180) % 360 - 180; mw += (a * np.exp(-((dl / s) ** 2 + ((b - Bb) / s) ** 2)))[..., None] * np.array([1., .34, .42]) * (1 + .5 * n3[..., None])
    np.save(C + "sky_mw.npy", mw.astype(np.float32))
    # unresolved grains: faint stars drawn from the band's own brightness
    rng = np.random.default_rng(3); p = (mw.sum(-1) * np.hypot(G[..., 0], G[..., 1])).ravel(); p = p / p.sum(); k = rng.choice(len(p), 160000, p=p); f = G.reshape(-1, 3)[k] + rng.normal(0, .0011, (160000, 3)); f /= np.linalg.norm(f, axis=1, keepdims=True); k2 = 40000; iso = rng.normal(0, 1, (k2, 3)); iso /= np.linalg.norm(iso, axis=1, keepdims=True)
    f = np.concatenate([f, iso]); fm = 8 + 3.2 * rng.random(len(f)) ** .55; D = np.concatenate([d, f]); M = np.concatenate([mag, fm]); Cc = np.concatenate([col, bv_rgb(rng.normal(.65, .45, len(f)))])
    up = D[:, 2] > -.06; np.savez(C + "sky_stars.npz", d=D[up].astype(np.float32), mag=M[up].astype(np.float32), col=Cc[up].astype(np.float32), ph=rng.uniform(0, 6.28, up.sum()).astype(np.float32))
    # world light for Cycles: gradient + band + bright stars as small discs (the eyes reflect these)
    w = plate(G) + mw * .034; hz = G[..., 2:] ; br = M < 4.6
    U, Vv = uv(D[br]); px = np.stack([U * W, (1 - Vv) * H], 1)
    for (x, y), mm, c, z_ in zip(px, M[br], Cc[br], D[br][:, 2]):
        if z_ < 0: continue
        fx = 1.0 * 10 ** (-.4 * (mm - 2.0)); xi, yi = int(x), int(y); rx = int(np.clip(1 / max(np.hypot(*D[br][0][:2]), .2), 1, 3)); w[max(yi - 1, 0):yi + 2, max(xi - 1, 0):xi + 2] += c * fx * .55
    w[G[..., 2] < 0] *= .25; cv2.imwrite(C + "sky_world.hdr", np.clip(w, 0, None)[..., ::-1].astype(np.float32))


def plate(d):
    """airglow and dust haze by direction (linear)"""
    z = np.clip(d[..., 2:], -.02, 1); az = d[..., :1]
    zen, mid, hor = np.array([.0030, .0078, .0225]), np.array([.0052, .0165, .0385]), np.array([.0290, .0480, .0600]); t = np.exp(-z / .050); q = np.exp(-z / .30)
    warm = np.array([.036, .022, .011]) * np.exp(-((z - .012) / .030) ** 2) * (.65 + .35 * az); return zen + (mid - zen) * q + (hor - mid) * t * .75 + warm * .6


class Sky:
    def __init__(s):
        z = np.load(C + "sky_stars.npz"); q = np.load(C + "stars.npz"); ix = {int(h): i for i, h in enumerate(q["ids"])}; k = [ix[h] for L in HIP.values() for h in L]; dn = _eq(np.radians(q["ra"][k]), np.radians(q["de"][k])) @ E2W.T; keep = ~((z["d"] @ dn.T > np.cos(np.radians(.05))).any(1) & (z["mag"] < 6)); s.d, s.mag, s.col, s.ph = (z[n][keep] for n in ("d", "mag", "col", "ph")); s.mw = np.load(C + "sky_mw.npy")

    def render(s, R, lens, W, H, t=0., coc=0., sensor=36., gain=1., mw_gain=1., shift=(0, 0), only_stars=False, grains=1.):
        """R: 3x3 camera-to-world (columns right, up, back); coc: defocus disc radius in px"""
        f = lens / sensor * W; jj, ii = np.meshgrid(np.arange(W) + .5, np.arange(H) + .5); ray = np.stack([(jj - W / 2) / f, -(ii - H / 2) / f, -np.ones_like(jj)], -1); ray /= np.linalg.norm(ray, axis=-1, keepdims=True); d = ray @ R.T
        u, v = uv(d); mh, mw_ = s.mw.shape[:2]; band = cv2.remap(s.mw, (u * mw_ - .5).astype(np.float32), ((1 - v) * mh - .5).astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_WRAP); ext = np.exp(-.055 / np.clip(d[..., 2:] + .012, .012, 1)) ; img = plate(d) + np.clip(band, 0, None) * .050 * mw_gain * ext ** np.array([.8, 1., 1.3])
        c = s.d @ R; m = c[:, 2] < -.05; q = c[m]; x = -q[:, 0] / q[:, 2] * f + W / 2; y = q[:, 1] / q[:, 2] * f + H / 2; pad = 6; k = (x > pad) & (x < W - pad) & (y > pad) & (y < H - pad); x, y = x[k], y[k]; mg, col, ph, alt = s.mag[m][k], s.col[m][k], s.ph[m][k], s.d[m][k][:, 2]
        k = alt > -.01; x, y, mg, col, ph, alt = x[k], y[k], mg[k], col[k], ph[k], alt[k]
        tw = 1 + (.10 + .22 * np.exp(-alt / .20)) * np.sin(ph + t * (9 + 5 * np.sin(ph * 7))) * (mg < 6); sc = (W / 1920.) ** 1.2; fl = 1.7 * sc * 10 ** (-.37 * (mg - 2.)) * np.where(mg > 7.9, 7.5 * grains * (1 - ss(.45, 1.6, coc)), 1 + 1.3 * ss(3.0, 1.2, mg)) * (.45 + .55 * ss(6.8, 4.6, mg) + .55 * (mg > 7.9)) * tw * np.exp(-.10 / np.clip(alt + .02, .02, 1)); col = col * (1 - .45 * ss(3.5, 5.5, mg))[:, None] + col.mean(1, keepdims=True) * (.45 * ss(3.5, 5.5, mg))[:, None]; L = np.zeros((H, W, 3), np.float32)
        sg = np.clip(.62 + .10 * (3 - mg), .60, 1.25) * W / 1920. ** 1 if False else np.clip(.62 + .12 * (3 - mg), .60, 1.3) * max(W / 1920., .8); R0 = 4; ox, oy = np.meshgrid(np.arange(-R0, R0 + 1), np.arange(-R0, R0 + 1)); xi, yi = np.floor(x).astype(int), np.floor(y).astype(int)
        dx = xi[:, None, None] + ox + .5 - x[:, None, None]; dy = yi[:, None, None] + oy + .5 - y[:, None, None]; w = np.exp(-(dx ** 2 + dy ** 2) / (2 * sg[:, None, None] ** 2)); w /= w.sum((1, 2), keepdims=True); YY, XX = np.clip(yi[:, None, None] + oy, 0, H - 1), np.clip(xi[:, None, None] + ox, 0, W - 1); val = (w * fl[:, None, None])[..., None] * col[:, None, None]
        for ch in range(3): np.add.at(L[..., ch], (YY, XX), val[..., ch])
        if coc > .7: r = coc; n = int(np.ceil(r)) + 2; a, b = np.meshgrid(np.arange(-n, n + 1), np.arange(-n, n + 1)); K = np.clip(r + .5 - np.hypot(a, b), 0, 1) * (1 + .5 * (np.hypot(a, b) / r) ** 4); L = cv2.filter2D(L, -1, (K / K.sum()).astype(np.float32), borderType=cv2.BORDER_REFLECT); img = cv2.GaussianBlur(img.astype(np.float32), (0, 0), max(r * .5, .5))
        return (L * gain if only_stars else img + L * gain).astype(np.float32)


HIP = {"dipper": [67301, 65378, 62956, 59774, 58001, 53910, 54061], "cass": [8886, 6686, 4427, 3179, 746], "umi": [11767, 85822, 82080, 77055, 72607, 75097, 79822]}
LINK = {"dipper": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 3)], "cass": [(0, 1), (1, 2), (2, 3), (3, 4)], "umi": [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 3)]}


def chart():
    """The three constellations hung in the northern sky exactly as he wears them:
    the Dipper to the left, the Little Dipper over his head, Cassiopeia to the
    right. (The real ones are taken out of the catalogue; this is the film's one
    liberty with the sky.) Returns name -> (directions, weights)."""
    import cams, starmap as SM
    c = cams.back(25.2); W, H = 1440, 604; f = c["lens"] / cams.SENSOR * W; out = {}
    for n, L, (cx, cy), k, (X, Y) in (("dipper", SM.DIPPER, (-3.55, .54), 88., (268, 150)), ("cass", SM.CASS, (3.32, .75), 80., (1172, 168)), ("umi", SM.UMI, (0., 5.81), 47., (742, 128))):
        q = np.array(L); x, y = X + (q[:, 0] - cx) * k, Y - (q[:, 1] - cy) * k; r = np.stack([(x - W / 2) / f, -(y - H / 2) / f, -np.ones(len(q))], 1); r /= np.linalg.norm(r, axis=1, keepdims=True); out[n] = (r @ c["R"].T, q[:, 2])
    return out


def tilt(shot):
    """the south view is tipped so the Milky Way's heart stands just above the dunes behind him: sky direction = T @ view direction"""
    if shot != "face": return np.diag([-1., -1., 1.])                          # ahead of him hangs the southern half: the band the camera sees in Cycles
    a = np.radians(27.5); c, s = np.cos(a), np.sin(a); Rx = np.array([[1, 0, 0], [0, c, -s], [0, s, c]]); b = np.radians(-4.); c, s = np.cos(b), np.sin(b); return Rx @ np.array([[c, -s, 0], [s, c, 0], [0, 0, 1.]])


def smooth(d, shot, base=.40, mw_gain=1.):
    """the sky without its stars, as the camera sees it"""
    global _mw
    if "_mw" not in globals(): _mw = np.load(C + "sky_mw.npy")
    q = d @ (tilt(shot).T if shot == 'face' else np.eye(3)); u, v = uv(q); mh, mw_ = _mw.shape[:2]; band = cv2.remap(_mw, (u * mw_ - .5).astype(np.float32), ((1 - v) * mh - .5).astype(np.float32), cv2.INTER_CUBIC, borderMode=cv2.BORDER_WRAP); ext = np.exp(-.055 / np.clip(d[..., 2:] + .012, .012, 1)); band = np.clip(band, 0, None); lum = band.mean(-1, keepdims=True); band = band * np.clip(lum / 1.05, 0, 3) ** 1.15; m_ = band.mean(-1, keepdims=True); band = np.clip(m_ + (band - m_) * 1.55, 0, None); return (plate(d) * base + band * .050 * mw_gain * ext ** np.array([.8, 1., 1.3])).astype(np.float32)


def camplates():
    G = grid(4096, 2048)
    for sh, b, g in (("back", .29, 1.0), ("face", .28, .62)): cv2.imwrite(C + "sky_cam_%s.hdr" % sh, np.clip(smooth(G, sh, b, 0.), 0, None)[..., ::-1])


if __name__ == "__main__":
    if "build" in sys.argv: build()
    if "cam" in sys.argv: camplates(); sys.exit()
    S = Sky(); from math import radians, cos, sin
    def look(az, alt): f = np.array([-sin(az) * cos(alt), -cos(az) * cos(alt), sin(alt)]); r = np.cross(f, [0, 0, 1.]); r /= np.linalg.norm(r); u = np.cross(r, f); return np.stack([r, u, -f], 1)
    a = S.render(look(0, radians(11)), 21, 1440, 602); b = S.render(look(np.pi, radians(24)), 24, 1440, 602); tm = lambda x: (np.clip((x * 6) / (1 + x * 6), 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)
    cv2.imwrite(C + "../out/sky.jpg", np.concatenate([tm(a), tm(b)])[..., ::-1], [cv2.IMWRITE_JPEG_QUALITY, 92])

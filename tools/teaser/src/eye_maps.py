"""Iris (angle x radius, tiles in angle) and sclera (azimuthal equidistant about
the optical axis) for a macro shot. Usage: eye_maps.py outdir"""
import sys, numpy as np, cv2
from scipy.ndimage import map_coordinates, gaussian_filter, gaussian_filter1d
OUT = sys.argv[1]; rng = np.random.default_rng(21)
W, H = 6144, 1536


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


TH, RR = np.meshgrid((np.arange(W) + .5) / W, (np.arange(H) + .5) / H)       # angle 0..1, radius 0 pupil .. 1 root


def pn(nx, ny, u, v, seed):
    """periodic (in u) cubic noise with nx cells round and ny cells along the radius"""
    g = np.random.default_rng(seed).normal(0, 1, (ny + 5, nx)).astype(np.float32)
    g = np.concatenate([g[:, -4:], g, g[:, :4]], 1)
    return map_coordinates(g, [(v * ny + 2).ravel(), ((u % 1.) * nx + 4).ravel()], order=3, mode="nearest").reshape(u.shape)


def fibres(u, v, n, ny, seed, sharp=2.0):
    """ridged strands: thin bright fibres with dark gaps"""
    a = 1 - np.abs(np.tanh(pn(n, ny, u, v, seed) * 1.25)); return np.clip(a, 0, 1) ** sharp


# crypts: lens-shaped gaps the fibres part around (Fuchs), mostly just outside the collarette
warp = np.zeros_like(TH); crypt = np.zeros_like(TH)
col = .350 + .020 * pn(22, 1, TH, 0 * RR + .5, 3) + .014 * pn(74, 1, TH, 0 * RR + .5, 4) + .007 * pn(210, 1, TH, 0 * RR + .5, 24)     # collarette radius
for k in range(56):
    c = rng.random(); r = np.clip(rng.normal(.50, .10), .40, .88) if k < 34 else rng.uniform(.62, .93)
    wa = rng.uniform(.0028, .0074) * (1 if k < 34 else .5); hr = rng.uniform(.045, .115) * (1 if k < 34 else .55)
    du = (TH - c + .5) % 1. - .5; q = (du / wa) ** 2 + ((RR - r) / hr) ** 2; m = np.exp(-q * .9); s = rng.uniform(.55, 1.)
    crypt = np.maximum(crypt, s * ss(.18, .92, m)); warp += -du * np.exp(-q * .35) * .55 * s
u = TH + warp + .0035 * pn(24, 4, TH, RR, 5) + .0012 * pn(70, 7, TH, RR, 6)
cil = ss(-.015, .03, RR - col)                                                 # ciliary zone
big = fibres(u, RR * .9, 96, 2, 11, 1.6); mid = fibres(u, RR, 210, 3, 12, 2.0); fine = fibres(u, RR, 460, 5, 13, 2.2); hair = fibres(u, RR, 1000, 7, 14, 2.0)
pup = fibres(TH + .0016 * pn(60, 3, TH, RR, 15), RR, 330, 2, 16, 1.8); pupf = fibres(TH, RR, 800, 3, 17, 1.8)
f = cil * (.40 * big + .34 * mid + .20 * fine + .10 * hair) + (1 - cil) * (.55 * pup + .30 * pupf + .12)
ring = np.exp(-((RR - col - .012) / .030) ** 2) * (.35 + .75 * mid) * (.75 + .35 * pn(40, 1, TH, 0 * RR + .5, 25))              # the collarette's raised frill
furrow = 0
for r0, s in ((.62, .7), (.74, 1.), (.85, .8)):                                # contraction furrows
    rr = r0 + .012 * pn(14, 1, TH, 0 * RR + .5, int(r0 * 100)); furrow = furrow + s * np.exp(-((RR - rr) / .010) ** 2) * ss(-.6, .5, pn(9, 1, TH, 0 * RR + .5, int(r0 * 100) + 1))
h = .60 * f + .34 * ring - .52 * crypt - .16 * furrow + .06 * pn(40, 6, u, RR, 18)
ruff = ss(.034, .008, RR + .005 * pn(150, 1, TH, 0 * RR + .5, 19) + .004 * pn(60, 1, TH, 0 * RR + .5, 26)); h = h * (1 - ruff) + .5 * ruff
# colour, from the owner's macro (iris : white of the eye = .39 .57 .94 in linear light): a soft
# blue-grey, a shade greyer by the pupil, fibres barely lighter than the gaps, a dark blurred rim
lin = np.array
mid_, light, gap, near_, rim_ = lin([.150, .222, .372]), lin([.245, .330, .490]), lin([.092, .142, .262]), lin([.128, .166, .238]), lin([.026, .036, .058])
t = gaussian_filter(np.clip(h * 1.15 + .05, 0, 1), 2.2, mode=("nearest", "wrap"))[..., None]; c = gap + (mid_ - gap) * ss(.05, .38, t) + (light - mid_) * ss(.42, .95, t) * .62; c = c * (1 - .42 * ss(.26, .02, RR)[..., None]) + near_ * .42 * ss(.26, .02, RR)[..., None]
sect = (.94 + .07 * pn(7, 2, TH, RR, 20))[..., None]; c = c * np.clip(sect, .75, 1.15); c = c * (1 + .10 * np.exp(-((RR - .52) / .22) ** 2)[..., None])
root = ss(.70, .985, RR + .014 * pn(50, 1, TH, 0 * RR + .5, 22))[..., None]; c = c * (1 - .84 * root) + rim_ * .84 * root; c = c * (1 - ruff[..., None]) + lin([.020, .018, .020]) * ruff[..., None]


def srgb(x):
    x = np.clip(x, 0, 1); return np.where(x <= .0031308, 12.92 * x, 1.055 * x ** (1 / 2.4) - .055)


def save(n, x, bits=16):
    x = x[::-1]                                                                # v up
    x = x[..., ::-1] if x.ndim == 3 else x; cv2.imwrite(OUT + "/" + n, (np.clip(x, 0, 1) * (65535 if bits == 16 else 255)).astype(np.uint16 if bits == 16 else np.uint8))


save("iris_col.png", srgb(c)); h = gaussian_filter(h, 1.2, mode=("nearest", "wrap")); save("iris_h.png", np.clip(h * .5 + .35, 0, 1)); np.save(OUT + "/iris_h.npy", h[::4, ::4].astype(np.float32))

# what the shader multiplies the clip's colours by: 1 = untouched. Ring by ring the average stays 1, so the clip's colours hold; what varies is the weave: bright
# strands, dark gaps between them, the frill of the collarette, crypts, a few contraction furrows; strands lean to grey, gaps to blue, the ring by the pupil to amber
def n_(q, w=(90, 500)): q = q - gaussian_filter(q, w, mode=("nearest", "wrap")); return q / q.std()
G = lambda q, s_: gaussian_filter(q, s_, mode=("nearest", "wrap"))
ci, pu_ = cil, 1 - cil
l_ = ci * (.62 * n_(G(big, 2.2)) + .50 * n_(G(mid, 1.6)) + .30 * n_(fine) + .16 * n_(hair)) + pu_ * (.62 * n_(G(pup, 1.6)) + .34 * n_(pupf)) + .50 * n_(G(ring, 4)) - .46 * n_(G(crypt, 6)) - .24 * n_(G(np.asarray(furrow, float), 4)) + .42 * pn(9, 2, TH, RR, 31) + .30 * pn(26, 3, TH, RR, 32)
d_ = np.exp(.34 * np.clip(l_, -2.6, 2.8)); d_ = d_ / gaussian_filter1d(d_.mean(1, keepdims=True), 30, axis=0, mode="nearest"); edge = (1 - .42 * np.exp(-((RR - .975) / .070) ** 2)) * (1 - .26 * np.exp(-(RR / .035) ** 2)); inner = (ss(.10, -.02, RR - col) * ss(.0, .05, RR))[..., None]
rgb = d_[..., None] * (1 + .16 * np.clip(d_ - 1, -.6, .9)[..., None] * lin([1., .15, -.95])) * (1 + inner * lin([.13, .02, -.13])) * edge[..., None]; save("iris_det.png", .5 * np.clip(rgb, 0, 2))
if "iris" in sys.argv: sys.exit()
# ------------------------------------------------------------------- sclera
Z = 3072; ext = np.radians(115)                                               # half width of the map
y, x = np.mgrid[0:Z, 0:Z]; x = (x + .5) / Z * 2 - 1; y = 1 - (y + .5) / Z * 2; ph = np.hypot(x, y) * ext; th = np.arctan2(y, x)
veins = [np.zeros((Z, Z), np.float32) for _ in range(2)]; limb = np.radians(24.6)


def px(p): return (int((p[0] / ext + 1) * .5 * Z * 16), int((1 - (p[1] / ext + 1) * .5) * Z * 16))


def vein(p, d, w, depth, layer, n):
    pts = [px(p)]; a = np.arctan2(d[1], d[0]); da = 0
    for k in range(n):
        da = .82 * da + rng.normal(0, .115); a += da * .35 + .02 * np.sin(k * .9); r = np.hypot(*p)
        tgt = np.arctan2(-p[1], -p[0]); a += .035 * np.sin(tgt - a)
        if r < limb + .10: a += .5 * np.sin(np.arctan2(p[0], -p[1]) - a)     # turn along the limbus
        q = p + .012 * np.array([np.cos(a), np.sin(a)]); ww = w * (1 - .75 * k / n)
        cv2.line(veins[layer], px(p), px(q), float(np.clip(.35 + .65 * ww / 5, 0, 1)), max(1, int(round(ww))), cv2.LINE_AA, 4); p = q
        if r < limb + .015: break
        if depth < 3 and rng.random() < .055 * (1 + depth * .4):
            s = rng.choice([-1, 1]); b = a + s * rng.uniform(.35, .85); vein(p.copy(), (np.cos(b), np.sin(b)), ww * .62, depth + 1, layer, int(n * .55))


for layer, cnt, w0 in ((0, 15, 6.4), (1, 26, 9.5)):
    for k in range(cnt):
        side = rng.choice([0, np.pi]); a = side + rng.normal(0, .62); r = rng.uniform(1.15, 1.75); p = r * np.array([np.cos(a), np.sin(a)]); vein(p, -p / r + rng.normal(0, .25, 2), w0 * rng.uniform(.45, 1), 0, layer, 90)
v0 = gaussian_filter(veins[0], 1.1); v1 = gaussian_filter(veins[1], 5.)
g2 = np.random.default_rng(5).normal(0, 1, (48, 48)); cloud = gaussian_filter(cv2.resize(g2.astype(np.float32), (Z, Z), interpolation=cv2.INTER_CUBIC), 12)
base = np.array([.600, .565, .535]); s = np.ones((Z, Z, 3)) * base
can = ss(.75, 1.55, np.abs(x) * ext)[..., None]; s = s * (1 - .30 * can * np.array([.25, .85, 1.0])); s = s * (1 + .035 * cloud[..., None] * np.array([.3, .8, 1.2]))
s = s * (1 - .30 * v1[..., None] * np.array([.35, .75, .62])) * (1 - .62 * v0[..., None] * np.array([.22, .92, .95]))
rim = np.exp(-((ph - limb - .015) / .045) ** 2)[..., None]; s = s * (1 - rim * np.array([.52, .56, .54]))         # grey-brown limbal ring seen through
s = s * (1 - .10 * np.exp(-((ph - limb) / .16) ** 2)[..., None] * np.array([1.2, 1., .6]))
cv2.imwrite(OUT + "/sclera_col.png", (srgb(s)[..., ::-1] * 65535).astype(np.uint16))
hh = .5 + .10 * cloud + .32 * gaussian_filter(veins[0], 2.2); cv2.imwrite(OUT + "/sclera_h.png", (np.clip(hh, 0, 1) * 65535).astype(np.uint16))
# preview
prev = np.zeros((1000, 1000, 3)); yy, xx = np.mgrid[0:1000, 0:1000]; xx = (xx - 500) / 480.; yy = (500 - yy) / 480.; r = np.hypot(xx, yy); a = (np.arctan2(yy, xx) / (2 * np.pi)) % 1
t = np.clip((r - .30) / .70, 0, 1); ii = np.clip((t * H).astype(int), 0, H - 1); jj = (a * W).astype(int) % W; prev = c[ii, jj] * ((r > .30) & (r < 1))[..., None]
b = cv2.resize(srgb(s).astype(np.float32), (1000, 1000), interpolation=cv2.INTER_AREA)
cv2.imwrite(OUT + "/prev.jpg", (np.concatenate([srgb(prev * 2.2), b], 1)[..., ::-1] * 255).astype(np.uint8))

q = s / s[Z // 2 - 40:Z // 2 + 40, Z // 2 + 700:Z // 2 + 760].mean((0, 1)); q = np.clip(q, .45, 1.25) ** .85; cv2.imwrite(OUT + "/sclera_det.png", (np.clip(q * .5, 0, 1)[..., ::-1] * 65535).astype(np.uint16))

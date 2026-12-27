"""Compositing and grade: render over the real sky, haze, meteors, bloom, tone curve.
usage: comp.py in.exr out.png shot frame [W]"""
import sys, numpy as np, cv2, OpenEXR
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import cams, sky as SK
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


_sw = {}
def steel_px(shot, t, W):
    """how far out of focus the sword's hilt is, in pixels (radius)"""
    if shot != "face": return 0.
    if not _sw: a = np.load(__file__.rsplit("/", 2)[0] + "/cache/anim.npz"); _sw.update(fr=a["fr"] / 24., P=a["swP"].astype(float))
    c = cam(shot, t); P = np.array([np.interp(t, _sw["fr"], _sw["P"][:, i]) for i in range(3)]) - c["c"]; z = float(P @ -c["R"][:, 2]) * 1000.; s_ = c["focus"] * 1000
    return coc_px(c, W) * abs(z - s_) / max(z, 50.)


RUN = ((482.5, 496.5, .05, .06), (579., 593., .07, .22))                                          # first and last frame, sheen left alone, share of the rest kept: a light runs down the blade from guard to tip
_sword = {}


def run_down(d, t):
    """a blade is never quite flat: a light far away shows as a glint that travels along it, not as a glowing bar"""
    import fx as FX; f = t * 24
    for a, b, base, keep in RUN:
        B = float(ss(a - 2, a, f) * (1 - ss(b, b + 2, f)))
        if B <= 0 or "ix.V" not in d: continue
        if not _sword: q = np.load(cams.C + "anim.npz"); _sword.update(fr=q["fr"], p=q["swP"].astype(float), z=q["swR"][:, :, 2].astype(float))
        at = lambda v: np.array([np.interp(f, _sword["fr"], v[:, k]) for k in range(3)]); p, z = at(_sword["p"]), at(_sword["z"]); z /= np.linalg.norm(z); c = cam("back", t); m = np.rint(d["ix.V"]) == 5; h, w = m.shape; X, Y, _ = FX.proj(c, w, h, np.stack([p, p + .90 * z]) - c["c"]); ax = np.array([X[1] - X[0], Y[1] - Y[0]]); r = max(1, int(round(w / 720))); m = cv2.dilate(m.astype(np.uint8), np.ones((2 * r + 1,) * 2, np.uint8)) > 0; y, x = np.where(m); s = ((x + .5 - X[0]) * ax[0] + (y + .5 - Y[0]) * ax[1]) / (ax @ ax); s0 = -.10 + 1.16 * (f - a) / (b - a); e = s - s0; g = np.where(e > 0, np.exp(-(e / .10) ** 2), np.exp(-(e / .24) ** 2)); k = (1 - B * (1 - (keep + (1 - keep) * g)))[:, None]
        for n in ("gloss", "glossd"):
            v = d[n][y, x, :3]; q = np.maximum(v.max(-1, keepdims=True), 1e-9); d[n] = d[n].copy(); d[n][y, x, :3] = v * np.where(q > base, (base + (q - base) * k) / q, 1.)
    return d


def load(p, steel=0., dry=None, t=None):
    """-> rgb, depth; from a plain render or from its parts (passes.py)"""
    if isinstance(p, tuple): return p
    f = OpenEXR.File(p); d = {}
    for q in f.parts:
        for k, v in q.channels.items(): d[k] = v.pixels
    if "dlight" in d:
        import passes; q = passes.melt(passes.read(p) if t is None else run_down(passes.read(p), t), steel); _sw["env"] = next(q[k] for k in q if k.startswith("env"))[..., :3]; return passes.join(q, dry=dry)
    d = {k.split(".", 1)[-1]: v for k, v in d.items()}; return np.nan_to_num(d["Combined"].astype(np.float32))[..., :3], np.nan_to_num(d["Depth.Z"], nan=1e10, posinf=1e10)


OUT = None                                                                                       # (W, H) of the finished picture; None: as rendered
BASE = dict(back=.29, face=.28)                                                                  # how much airglow the camera's sky plate carries (sky.camplates)
_last = {}
DRY = (.30, .07)                                                                                 # sheen of his skin in the back shot: share kept, and where it starts to be held back


def rays(c, W, H):
    f = c["lens"] / cams.SENSOR * W; jj, ii = np.meshgrid(np.arange(W, dtype=np.float32) + .5, np.arange(H, dtype=np.float32) + .5); r = np.stack([(jj - W / 2) / f, -(ii - H / 2) / f, -np.ones_like(jj)], -1); return r / np.linalg.norm(r, axis=-1, keepdims=True)


def fetch(p, shot, t):
    """-> light, depth, how much open sky each pixel holds (from the environment pass, so hair, blur and defocus are all in it), at the finished size"""
    k = (str(p), shot, OUT)
    if _last.get("k") == k: return _last["v"]
    w = 1440 if isinstance(p, tuple) else OpenEXR.File(p, header_only=True).header()["dataWindow"][1][0] + 1; rgb, z = load(p, steel_px(shot, t, w), DRY if shot == "back" else None, t if shot == "back" else None); h, w = z.shape; cov = (z > 1e6).astype(np.float32); hard = True
    if not isinstance(p, tuple):
        e = [_sw.pop("env")] if "env" in _sw else []
        if e: q = rays(cam(shot, t), w, h) @ cam(shot, t)["R"].T; pl = SK.smooth(q if shot == "face" else q * [-1, -1, 1], shot, BASE[shot], 0.); cov = np.clip((np.nan_to_num(e[0][..., :3].astype(np.float32)).sum(-1) / np.maximum(pl.sum(-1), 1e-5) - .02) / .955, 0, 1).astype(np.float32); hard = False
    if hard: r = np.clip(coc_px(cam(shot, t), w), .8, 40); cov = cv2.GaussianBlur(cov, (0, 0), max(.6, r * .45)) if r > .9 else cov
    if OUT and OUT[0] != w: q = (rgb / (1 + rgb)).astype(np.float32); K3 = np.ones((3, 3), np.uint8); hi, lo = (cv2.resize(g(q, K3), OUT, interpolation=cv2.INTER_LINEAR) for g in (cv2.dilate, cv2.erode)); q = np.clip(np.clip(cv2.resize(q, OUT, interpolation=cv2.INTER_LANCZOS4), lo, hi), 0, .9995); rgb = q / (1 - q); z = cv2.resize(z.astype(np.float32), OUT, interpolation=cv2.INTER_NEAREST); cov = np.clip(cv2.resize(cov, OUT, interpolation=cv2.INTER_CUBIC), 0, 1)
    _last.update(k=k, v=(rgb, z, cov)); return _last["v"]


# ---------------------------------------------------------------- tone curve (AgX, a filmic look on top)
from tone import agx, srgb


def bloom(img, amt=.10, thr=.0, W=1440):
    """energy-spreading lens glow, several octaves"""
    out = np.zeros_like(img); src = np.maximum(img - thr, 0); k = W / 1440.; tot = 0
    for s, w in ((2.2, .34), (6, .26), (16, .19), (44, .13), (110, .08)):
        d = max(1, int(s * k / 3)); q = cv2.resize(src, None, fx=1 / d, fy=1 / d, interpolation=cv2.INTER_AREA) if d > 1 else src; q = cv2.GaussianBlur(q, (0, 0), s * k / d); out += w * (cv2.resize(q, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_LINEAR) if d > 1 else q); tot += w
    return img * (1 - amt) + out / tot * amt


_sky = None


def cam(shot, t): return cams.back(t) if shot == "back" else cams.face(t)


def coc_px(c, W): f = c["lens"]; s_ = c["focus"] * 1000; return f * f / (c["fstop"] * max(s_ - f, 1.)) / cams.SENSOR * W / 2


def stars(shot, t, W, H, gain):
    global _sky
    _sky = _sky or SK.Sky(); c = cam(shot, t); r = coc_px(c, W); r = min(r, 60 * W / 1440.); return _sky.render(SK.tilt(shot) @ c["R"], c["lens"], W, H, t, r if r > .7 else 0, gain=gain, mw_gain=0., only_stars=True, grains=0.)


# the real Milky Way (deepsky.py): glow gain, contrast, colour; grain gain; the night's blue air
DEEP = dict(face=dict(g=.082, p=1.75, sat=1.22, s=.15), back=dict(g=.076, p=1.45, sat=1.18, s=.095))


def deep(shot, t, W, H):
    """the galaxy as the lens sees it, thinned by the air near the horizon, out of focus and smeared like everything else"""
    import deepsky as DS
    P = DEEP[shot]; c = cam(shot, t); f = c["lens"] / cams.SENSOR * W; G0 = SK.E2G @ SK.E2W.T @ SK.tilt(shot); r = min(coc_px(c, W), 60 * W / 1440.); jj, ii = np.meshgrid(np.arange(W) + .5, np.arange(H) + .5); ray = np.stack([(jj - W / 2) / f, -(ii - H / 2) / f, -np.ones_like(jj)], -1); ray /= np.linalg.norm(ray, axis=-1, keepdims=True); z = np.clip((ray @ c["R"].T)[..., 2:], -.02, 1)
    ss_ = 1 if f > 1800 else 2; g, s_ = DS.view(G0 @ c["R"], f, W, H, ss_); c2 = cam(shot, t + 1 / 96.); c1 = cam(shot, t - 1 / 96.); mv = float(np.linalg.norm((c2["R"].T @ c1["R"])[:2, 2]) * f); n = int(np.clip(np.ceil(mv / 1.2), 1, 5))
    if n > 1 and r < 6: s_ = sum(DS.view(G0 @ cam(shot, t + ((i + .5) / n - .5) / 48.)["R"], f, W, H, ss_)[1] for i in range(n)) / n
    s_ = np.maximum(s_, 0); s_ = s_ * s_.max(-1, keepdims=True) ** .85; l = g.mean(-1, keepdims=True); g = np.clip(l + (g - l) * P["sat"], 0, None); q = np.clip(l, 1e-4, None); w = ss(.10, .55, l); g = g * (q / .42) ** (P["p"] - 1) * ((1 - w) * np.array([.72, .90, 1.22]) + w * np.array([1.04, .98, .93])); ext = np.exp(-.055 / np.clip(z + .012, .012, 1)) ** np.array([.8, 1., 1.3])
    if r > .7: k = int(np.ceil(r)) + 2; a, b = np.meshgrid(np.arange(-k, k + 1), np.arange(-k, k + 1)); K = np.clip(r + .5 - np.hypot(a, b), 0, 1) * (1 + .5 * (np.hypot(a, b) / r) ** 4); s_ = np.maximum(cv2.filter2D(s_.astype(np.float32), -1, (K / K.sum()).astype(np.float32), borderType=cv2.BORDER_REFLECT), 0); g = cv2.GaussianBlur(g.astype(np.float32), (0, 0), max(r * .5, .5))
    return ((g * P["g"] + s_ * P["s"]) * ext).astype(np.float32)


def grade(img, exposure=1., power=1.12, sat=1.22):
    img = img * exposure; img = bloom(img, .12, W=img.shape[1]); return srgb(agx(img, power, sat))


def halo(img, W, thr=.85, amt=.55):
    """what a soft-focus lens does with points of light: a small clean halo round
    the stars, the glints in his eyes and the hot streaks"""
    k = W / 1440.; l = img.max(-1, keepdims=True); src = img * np.clip((l - thr) / np.maximum(l, 1e-6), 0, 1); src = src * np.minimum(1, 9. / np.maximum(src.max(-1, keepdims=True), 1e-6)); out = 0
    for s_, w in ((2.6, .46), (7., .34), (20., .20)):
        d = max(1, int(s_ * k / 3)); q = cv2.resize(src, None, fx=1 / d, fy=1 / d, interpolation=cv2.INTER_AREA) if d > 1 else src; q = cv2.GaussianBlur(q, (0, 0), s_ * k / d); out = out + w * (cv2.resize(q, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_LINEAR) if d > 1 else q)
    return img + out * amt


def lerp(a, b, k): return a + (b - a) * k


def sky_mask(z, shot, t, W_):
    o = (z > 1e6).astype(np.float32); r = np.clip(coc_px(cam(shot, t), W_), .8, 40); return cv2.GaussianBlur(o, (0, 0), max(.6, r * .45)) if r > .9 else o


OLDSKY = False
def smooth_old(shot, t, W, H):
    """stills rendered before 22 Dec carry the painted band in camera: take it out (keep the air)"""
    c = cam(shot, t); f = c["lens"] / cams.SENSOR * W; jj, ii = np.meshgrid(np.arange(W) + .5, np.arange(H) + .5); ray = np.stack([(jj - W / 2) / f, -(ii - H / 2) / f, -np.ones_like(jj)], -1); ray /= np.linalg.norm(ray, axis=-1, keepdims=True); d = ray @ c["R"].T; b, g = dict(back=(.42, 1.), face=(.40, .62))[shot]; q = d if shot == "face" else d * [-1, -1, 1]; return SK.smooth(q, shot, b, g) - SK.smooth(q, shot, b, 0.)


def comp(path, shot, f, gain=None, fxs=True):
    t = f / 24.; rgb, z, m = fetch(path, shot, t); H_, W_ = z.shape; m = m[..., None]; old = 0.
    if OLDSKY: old = smooth_old(shot, t, W_, H_)
    img = np.clip(rgb + (stars(shot, t, W_, H_, gain or (4.2 if shot == "back" else 5.)) + deep(shot, t, W_, H_) - old) * m, 0, None)
    return air_and_fire(img, z, m, shot, t) if fxs else img


STARS = dict(gain=22., ember=(.12, .55), size=.62, warm=(.078, .033, .015), p=(3.4, 4.2, 4.8), ray=0., shine=.045, twinkle=(.30, .55))      # the lights under his skin: strength when a lamp finds them; in the light and in the dark without one; size; the warm hairline round them; what the lens spreads; how much each flares and settles by itself
_trk = {}
def face_stars(t, c, W, H, z, shot="face"):
    """every light under his skin as a hard point with a clean edge, drawn at the size of the finished picture from its track (startrack.py): true place, slant, focus and
    motion blur, hidden where nose, lid or hand stands before it; round it the hairline of warm glow that skin lets through"""
    if shot not in _trk: _trk[shot] = {k: v for k, v in np.load(__file__.rsplit("/", 2)[0] + "/cache/startrack_%s.npz" % shot).items()}
    _tr = _trk[shot]
    F0 = _tr["fr"][0]; S_ = STARS
    def at(k, q): i = float(np.clip(q - F0, 0, len(_tr["fr"]) - 1.001)); j = int(i); return _tr[k][j] * (1 - i + j) + _tr[k][j + 1] * (i - j)
    f = t * 24.; fo = c["lens"] / cams.SENSOR * W; XY = []
    for q in (f - .25, f, f + .25): cc = cam(shot, q / 24.); v = (at("P", q) - cc["c"]) @ cc["R"]; XY.append(np.stack([v[:, 0] / -v[:, 2] * cc["lens"] / cams.SENSOR * W + W / 2, -v[:, 1] / -v[:, 2] * cc["lens"] / cams.SENSOR * W + H / 2], 1)); zz = -v[:, 2] if q == f else (zz if q > f else None)
    P = at("P", f); n = at("N", f); w = c["c"] - P; w /= np.linalg.norm(w, axis=1, keepdims=True); cos = (n * w).sum(1); nc = n @ c["R"]; m = np.stack([nc[:, 0], -nc[:, 1]], 1); m /= np.maximum(np.linalg.norm(m, axis=1, keepdims=True), 1e-6)
    rad = at("lit", f) * S_["gain"] + at("emb", f) * (S_["ember"][0] + S_["ember"][1] * float(at("ember", f))); q_ = np.random.default_rng(77).random((4, len(_tr["a"]))); tw = np.exp(np.where(_tr["big"], S_["twinkle"][0], S_["twinkle"][1]) * (.62 * np.sin(2 * np.pi * ((1.0 + 1.1 * q_[0]) * t + q_[1])) + .50 * np.sin(2 * np.pi * ((2.3 + 1.7 * q_[2]) * t + q_[3])))); rad = rad * tw[:, None]; a = _tr["a"] * S_["size"] * tw ** .32 * fo / zz; r_ = .38 * coc_px(c, W) * np.abs(zz - c["focus"]) / zz; near = fo / np.maximum(zz, .02) / 100. * 1440. / W; rad = rad * np.where(_tr["big"], .42 + .58 * ss(9., 34., near), .05 + .95 * ss(14., 44., near))[:, None]; mv = XY[2] - XY[0]; out = np.zeros((H, W, 3), np.float32)
    for i in range(len(a)):
        x0, y0 = XY[1][i]; fc = float(ss(.03, .20, cos[i]))
        if fc <= 0 or zz[i] < .02 or not (-40 < x0 < W + 40 and -40 < y0 < H + 40): continue
        xi, yi = int(np.clip(x0, 1, W - 2)), int(np.clip(y0, 1, H - 2)); q = max(1, int(round(.8 * a[i]))); zb = z[max(yi - q, 0):yi + q + 1, max(xi - q, 0):xi + q + 1]; vis = float(ss(-.011, -.004, zb - zz[i]).mean()) * fc
        if vis < .01: continue
        blur = max(r_[i], .5 * np.hypot(*mv[i])); N, sb = (1, 5) if blur < .30 else (int(np.clip(36 * (blur / max(a[i], .4)) ** 2, 48, 420)), 2); j = np.arange(N) + .5; g = j * 2.39996; O = np.stack([np.sqrt(j / N) * np.cos(g), np.sqrt(j / N) * np.sin(g)], 1) * r_[i] + mv[i] * (((j * .618034) % 1.) - .5)[:, None] if N > 1 else np.zeros((1, 2))
        R_ = int(np.ceil(6.5 * max(a[i], .4) + blur + 1.5)); X0, Y0 = int(np.floor(x0)) - R_, int(np.floor(y0)) - R_; nn = 2 * R_ + 1; s_ = (np.arange(nn * sb) + .5) / sb; gx, gy = np.meshgrid(X0 + s_ - x0, Y0 + s_ - y0); acc = 0.
        for ox, oy in O:
            dx, dy = gx - ox, gy - oy; dm = dx * m[i, 0] + dy * m[i, 1]; dt = -dx * m[i, 1] + dy * m[i, 0]; x = np.sqrt((dm / max(cos[i], .22)) ** 2 + dt ** 2) / a[i]; core = 1 - ss(.84, 1.10, x); rho = .9 / np.sqrt(x * x + .81); e = 1 - ss(3.6, 6.5, x); acc = acc + np.stack([core + w_ * rho ** p_ * e for w_, p_ in zip(S_["warm"], S_["p"])], -1)
        acc = (acc / N).reshape(nn, sb, nn, sb, 3).mean((1, 3)); ax, ay, bx, by = max(X0, 0), max(Y0, 0), min(X0 + nn, W), min(Y0 + nn, H)
        if bx > ax and by > ay: out[ay:by, ax:bx] += (acc[ay - Y0:by - Y0, ax - X0:bx - X0] * rad[i] * vis).astype(np.float32)
        if S_["ray"] > 0 and _tr["big"][i] and blur < 1.5:                                       # the finest glint a lens draws from a hard point: six hairs of light, no longer than a lash
            L_ = 13. * a[i] + 3.; k = int(L_) + 2; g1, g2 = np.meshgrid(np.arange(-k, k + 1) + np.floor(x0) + .5 - x0, np.arange(-k, k + 1) + np.floor(y0) + .5 - y0); ry = 0.
            for an in (.26, .26 + np.pi / 3, .26 + 2 * np.pi / 3): u_, v_ = g1 * np.cos(an) + g2 * np.sin(an), -g1 * np.sin(an) + g2 * np.cos(an); ry = ry + np.exp(-(v_ / .52) ** 2) * np.exp(-np.abs(u_) / (L_ * .30)) * ss(L_, L_ * .3, np.abs(u_))
            X0, Y0 = int(np.floor(x0)) - k, int(np.floor(y0)) - k; nn = 2 * k + 1; ax, ay, bx, by = max(X0, 0), max(Y0, 0), min(X0 + nn, W), min(Y0 + nn, H)
            if bx > ax and by > ay: out[ay:by, ax:bx] += ((ry[..., None] * rad[i] * np.array([1., .97, .94]) * S_["ray"] * vis)[ay - Y0:by - Y0, ax - X0:bx - X0]).astype(np.float32)
    return out


def fade(t): return (1 - float(ss(24.42, 25.30, t))) ** 1.8                                      # the desert goes; what he wears on his face stays a breath longer
def last(t): return (1 - float(ss(25.50, 26.12, t))) * (1 + .7 * float(ss(24.7, 25.4, t)))


_air = []
def air_and_fire(img, z, m, shot, t):
    """what burns, glows and blows between the lens and the horizon (fx.py)"""
    import fx
    H_, W_ = z.shape; c = cam(shot, t)
    if shot == "back":
        g = fx.glow(t, c, W_, H_); far = (1 - np.exp(-np.minimum(z, 1e5) / 900.))[..., None] * (1 - m); img = img + g * (m + .55 * far); fire = np.zeros_like(img)
        for e in fx.STORM: fire = fire + fx.meteor(e, t, c, W_, H_)
        r = coc_px(c, W_)
        if r > .9: n = int(np.ceil(r)) + 1; a, b = np.meshgrid(np.arange(-n, n + 1), np.arange(-n, n + 1)); K = np.clip(r + .5 - np.hypot(a, b), 0, 1); fire = cv2.filter2D(fire.astype(np.float32), -1, (K / K.sum()).astype(np.float32))
        img = img + fire * m; figures = fx.chart(t, c, W_, H_) * m; k = 1.
    else: k = float(ss(10.5, 11.7, t))
    _air.clear()
    if k > .01: T, S = fx.drift(shot, t, c, z, k); img = (img + fx.mica(shot, t, c, z, k)) * T + S; _air.append(T)
    if shot == "back": img = (img + fx.pour(t, c, z)) * fade(t) + figures * last(t)
    return img


BACK = (.60, .10)                                                                                # behind him: how much of the night sky the dust hides, and how much of the lamps' colour it takes
LIFT = .0035


def star_light(t, w, h, z, exposure, shot="face"):
    """his stars go on after the lens glow, so that nothing softens their edge: a hard white point, a hairline of warm skin round it, a breath of shine"""
    q = face_stars(t, cam(shot, t), w, h, z, shot) * exposure; q = q * (_air[0] if _air else 1.); k = w / 1440.
    if STARS["shine"] > 0: s_ = np.minimum(q, 30.).astype(np.float32); q = q + STARS["shine"] * (cv2.GaussianBlur(s_, (0, 0), 2.6 * k) * .62 + cv2.GaussianBlur(s_, (0, 0), 7. * k) * .38)
    return q.astype(np.float32)


def finish_face(path, f, exposure=4.):
    """close-up: the air behind him is dust that takes the colour of each light (states.BG, read off the clip); it thins out as we pull back and becomes the desert"""
    import tone, states, eyelook as EL
    img = comp(path, "face", f) * exposure; z = fetch(path, "face", f / 24.)[1]; h, w = z.shape; t = f / 24.; k = 1 - float(ss(9.9, 11.3, t)); out = float(ss(10.2, 12.2, t))
    if k > .002:
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); u, v = xx / w, yy / h; l, r = states.air(EL.weights(t)); g = ss(.02, .98, u + .10 * (v - .5))[..., None]; wall = (l * (1 - g) + r * g) * (1.06 - .40 * (v[..., None] - .3) ** 2); far = cv2.GaussianBlur(ss(1.4, 5., z).astype(np.float32), (0, 0), 1.0 * w / 900)[..., None]; img = img * (1 - far * k * BACK[0]) + wall * far * k * BACK[1]
    if out > .002: img = vignette(halation(img, w, .040 * out), .34 * out)
    img = halo(img, w, amt=lerp(.16, .22, out)); img = bloom(img, lerp(.11, .12, out), W=w); img = img + star_light(t, w, h, z, exposure); img = agx(img, lerp(tone.POWER, 1.12, out), lerp(tone.SAT, 1.20, out)); lift = lerp(LIFT, .003, out); img = lift * tone.TINT + img * (1 - lift); return srgb(img)


def vignette(img, k):
    h, w = img.shape[:2]; yy, xx = np.mgrid[0:h, 0:w].astype(np.float32); r2 = ((xx - w / 2) / (w / 2)) ** 2 * .80 + ((yy - h / 2) / (h / 2)) ** 2 * .34; return img * (1 - k * ss(.18, 1.22, r2))[..., None].astype(np.float32)


def halation(img, W, amt=.040):
    """light scattered back off the film base: a faint warm breath round what burns"""
    k = W / 1440.; l = img.max(-1, keepdims=True); src = np.minimum(img * np.clip((l - 1.6) / np.maximum(l, 1e-6), 0, 1), 4.); q = cv2.GaussianBlur(cv2.resize(src.astype(np.float32), None, fx=.25, fy=.25, interpolation=cv2.INTER_AREA), (0, 0), 14 * k / 4); return img + cv2.resize(q, (img.shape[1], img.shape[0]), interpolation=cv2.INTER_LINEAR) * np.array([1., .56, .30], np.float32) * amt


def finish_back(path, f, exposure=6.):
    return print_back(comp(path, "back", f) * exposure, f / 24.)                                  # (his cheek never turns far enough here for the lights under his skin to show)


def print_back(img, t):
    w = img.shape[1]; img = halo(vignette(halation(img, w), .34), w, amt=.22); img = bloom(img, .12, W=w); img = agx(img, 1.12, 1.20); return srgb(.003 * (.12 + .88 * fade(t)) * np.array([1., .98, 1.04]) + img * .997)


def finish_tail(f, exposure=6.):
    """after the last frame of the desert: only the three figures are left"""
    import fx; t = f / 24.; W, H = OUT; return print_back(fx.chart(t, cam("back", t), W, H).astype(np.float32) * last(t) * exposure, t)


def grain(img, f, amt=.0105):
    """fine silver grain, new in every frame, strongest in the middle greys; it also keeps the night from banding"""
    r = np.random.default_rng(9000 + f); h, w = img.shape[:2]; n = r.normal(0, 1, (h, w)).astype(np.float32); c = r.normal(0, 1, (h, w, 3)).astype(np.float32); n = cv2.GaussianBlur(n, (0, 0), .62); n = n / n.std(); c = cv2.GaussianBlur(c, (0, 0), .8); c = c / c.std(); l = img.mean(-1, keepdims=True); a = amt * (.45 + 2.2 * np.clip(l * (1 - l), 0, .25)); return img + a * (.88 * n[..., None] + .30 * c)


if __name__ == "__main__":
    p, o, shot, f = sys.argv[1], sys.argv[2], sys.argv[3], int(sys.argv[4]); ex = {k: float(v) for k, v in (q.split("=") for q in sys.argv[5:])}; img = finish_face(p, f, ex.get("exp", 4.)) if shot == "face" else grade(comp(p, shot, f), ex.get("exp", 6.)); cv2.imwrite(o, (np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1])

"""What the camera catches in the air over the dunes: the meteors, the glow they
throw into the sky, sand drifting along the crest, mica in the sand, sand
pouring off the freed blade, and his constellations waking at the end.
Everything is worked out in the scene's own light units and cut by its depth."""
import sys, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import cams, light as LT, terrain as TR
C = TR.C; F32 = np.float32


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def unit(v): return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def proj(c, W, H, d):
    """world directions (or point - camera) -> x, y in pixels and depth along the lens axis"""
    q = d @ c["R"]; f = c["lens"] / cams.SENSOR * W; z = -q[..., 2]; k = f / np.where(abs(z) < 1e-9, 1e-9, z); return q[..., 0] * k + W / 2, -q[..., 1] * k + H / 2, z


def splat(W, H, x, y, w, sg):
    """soft points: weight w (n,3) spread over a Gaussian of radius sg (n,), energy kept"""
    out = np.zeros((H, W, 3), F32); ok = (x > -20) & (x < W + 20) & (y > -20) & (y < H + 20) & (w.max(-1) > 0) & np.isfinite(x) & np.isfinite(y)
    if not ok.any(): return out
    x, y, w, sg = x[ok], y[ok], w[ok], np.clip(sg[ok], .45, 60.); L = np.round(np.log2(sg) * 2.5).astype(int); P = 24
    for l in np.unique(L):
        k = L == l; s = 2. ** (l / 2.5); c = np.zeros((H + 2 * P, W + 2 * P, 3), np.float64); u, v = x[k] + P - .5, y[k] + P - .5; i, j = np.floor(u).astype(int), np.floor(v).astype(int); a, b = u - i, v - j
        for di, dj, q in ((0, 0, (1 - a) * (1 - b)), (1, 0, a * (1 - b)), (0, 1, (1 - a) * b), (1, 1, a * b)):
            I, J = np.clip(i + di, 0, W + 2 * P - 1), np.clip(j + dj, 0, H + 2 * P - 1)
            for ch in range(3): np.add.at(c[..., ch], (J, I), w[k][:, ch] * q)
        s2 = max(s * s - .20, .04) ** .5; out += cv2.GaussianBlur(c.astype(F32), (0, 0), s2)[P:-P, P:-P]
    return out


# ---------------------------------------------------------------- the meteors
TEAL = np.array([.30, .95, .72]); STORM = [e for e in LT.EV if "a" in e and "s" not in e]


def smooth1(x, seed):
    """smooth 1-D noise, about -2..2"""
    n = np.random.default_rng(seed).normal(0, 1, 4096); i = np.floor(x).astype(int); f = x - i; p = [n[(i + q) % 4096] for q in (-1, 0, 1, 2)]; return ((p[0] * (1 - f) ** 3 + p[1] * (3 * f ** 3 - 6 * f ** 2 + 4) + p[2] * (-3 * f ** 3 + 3 * f ** 2 + 3 * f + 1) + p[3] * f ** 3) / 6) * 1.7


def _head(e, t): return LT.path(e, LT.prog(e, t))


def meteor(e, t, c, W, H):
    """the burning head, its wake and the train that hangs after it"""
    big = bool(e.get("great")); k = W / 1440.; t1 = min(t + 1 / 96., e["t"] + e["d"] * 1.02); life = 2.6 if big else 1.0; s0 = max(e["t"], t1 - life)
    if t1 <= e["t"] or t > e["t"] + e["d"] + life: return np.zeros((H, W, 3), F32)
    s = np.linspace(s0, t1, 2600 if big else 1500); d = _head(e, s); x, y, z = proj(c, W, H, d); step = np.hypot(np.gradient(x), np.gradient(y)); age = t1 - s; p = np.array([float(LT.power(e, q)) for q in s[::20]]); p = np.interp(s, s[::20], p); alive = t <= e["t"] + e["d"]
    col = np.array([LT.colour(e, q) for q in s[::50]]); col = np.stack([np.interp(s, s[::50], col[:, i]) for i in range(3)], 1); white = col * .42 + .58 * col.max(1, keepdims=True); train = (col * .5 + TEAL * .5)
    A = (e["p"] / 4.) ** .8 * (2.75 if big else 1.); hd = np.exp(-age / (.020 if big else .016)) * alive; wk = np.exp(-age / (.16 if big else .085)); tr = np.exp(-age / (1.05 if big else .42))
    n = np.exp((.34 * smooth1(s * 23., 7) + .30 * smooth1(s * 61., 8) + .22 * smooth1(s * 140., 9)) * ss(.02, .35, age)); I = p[:, None] * (white * 34. * hd[:, None] + (col * .75 + white * .25) * 5.5 * wk[:, None]) + p[:, None] * train * (.105 if big else .060) * tr[:, None] * np.maximum(n, 0)[:, None]
    wb = lambda f, q: smooth1(s * f, int(e["t"] * 10) + q); tx, ty = np.gradient(x) / np.maximum(step, 1e-6), np.gradient(y) / np.maximum(step, 1e-6); off = k * age ** 1.3 * ((3.0 if big else 1.6) * wb(3.1, 1) + (1.3 if big else .8) * wb(7.5, 2) + .45 * wb(19., 5)); al_ = k * age ** 1.1 * (2.6 if big else 1.4) * wb(5., 3); x, y = x - ty * off + tx * al_ + k * 2.0 * age ** 1.5, y + tx * off + ty * al_ + k * 1.2 * age ** 1.5
    sg = k * ((1.35 + 1.5 * np.minimum(p, 1.3)) * (1.75 if big else 1.) * (.42 + .58 * np.exp(-age / .06)) + (1.7 if big else 1.1) * age ** .8); w = I * A * (np.sqrt(2 * np.pi) * sg * step)[:, None]; w[z <= 0] = 0; out = splat(W, H, x, y, w, sg)
    if big: out += sparks(e, t, c, W, H, A)
    return out


def sparks(e, t, c, W, H, A):
    """pieces that break off in each flare and burn out behind it"""
    r = np.random.default_rng(77); X, Y, Wt, S = [], [], [], []; k = W / 1440.
    for tf, n in ((.62, 16), (1.42, 38), (1.72, 12), (2.05, 16)):
        for i in range(n):
            t0 = e["t"] + tf + r.uniform(-.02, .09); amp = r.uniform(.12, 1.) ** 2.4; fade = r.uniform(.10, .30) + .42 * amp * r.random(); v0 = r.uniform(.45, .97); td = r.uniform(.22, .9); lat = r.normal(0, .0085); drop = r.uniform(.002, .020); hot = r.random(); q = np.array([1., .50 + .34 * hot, .14 + .5 * hot]); ph = r.uniform(0, 6.28)
            if not t0 < t < t0 + 3.2 * fade: continue
            a = np.linspace(0, .16, 90); tt = np.maximum(t - a - t0, 0); run = v0 * td * (1 - np.exp(-tt / td)); P0 = _head(e, np.array([t0]))[0]; d = _head(e, t0 + run); T = unit(_head(e, np.array([t0 + .02]))[0] - _head(e, np.array([t0 - .02]))[0]); N = unit(np.cross(P0, T)); g = np.where(tt > 0, 1., 0.); d = unit(d + (N[None] * lat - np.array([[0, 0, 1.]]) * drop) * tt[:, None]); x, y, z = proj(c, W, H, d)
            I = amp * np.exp(-tt / fade) * np.exp(-a / .050) * (1 + .5 * np.sin(t * 90 + ph)) * g; sg = np.full(90, k * (.50 + .42 * amp)); st = np.maximum(np.hypot(np.gradient(x), np.gradient(y)), .02); X.append(x); Y.append(y); S.append(sg); Wt.append((I * np.sqrt(2 * np.pi) * sg * st)[:, None] * q * 9. * A)
    return splat(W, H, np.concatenate(X), np.concatenate(Y), np.concatenate(Wt), np.concatenate(S)) if X else np.zeros((H, W, 3), F32)


def rays(c, W, H):
    f = c["lens"] / cams.SENSOR * W; j, i = np.meshgrid(np.arange(W, dtype=F32) + .5, np.arange(H, dtype=F32) + .5); d = np.stack([(j - W / 2) / f, -(i - H / 2) / f, -np.ones_like(j)], -1); n = np.linalg.norm(d, axis=-1); return (d / n[..., None]) @ c["R"].T.astype(F32), n


def glow(t, c, W, H):
    """light the air itself gives back round each burning head; more of it low down, where the dust is"""
    out = 0.
    for e in STORM:
        if not e["t"] - .05 < t < e["t"] + e["d"] + .45: continue
        p = float(LT.power(e, t)) * e["p"] * LT.GAIN
        if p < 1e-3: continue
        d, _ = rays(c, W // 4, H // 4); m = _head(e, np.array([min(t, e["t"] + e["d"])]))[0]; a = np.degrees(np.arccos(np.clip(d @ m, -1, 1))); alt = np.degrees(np.arcsin(np.clip(d[..., 2], -1, 1))); g = .030 * np.exp(-a / 1.7) + .0105 * np.exp(-a / 6.) + .0024 * np.exp(-a / 20.) + .0002; g = g * (1 + 1.1 * np.exp(-np.maximum(alt, 0) / 6.)); out = out + g[..., None] * (LT.colour(e, t) * .85 + .15) * p
    return cv2.resize(out.astype(F32), (W, H), interpolation=cv2.INTER_CUBIC) if not np.isscalar(out) else np.zeros((H, W, 3), F32)


# ---------------------------------------------------------------- light on things in the air
def lamps(shot, t):
    """[(direction, irradiance rgb)] of the moon and whatever burns"""
    L = [(LT.MOON, np.array(LT.MOONC) * (.72 if shot == "back" else .22))]
    if shot == "back": L += [(LT.path(e, LT.prog(e, t)), LT.colour(e, t) * e["p"] * float(LT.power(e, t)) * LT.GAIN * (.45 if "s" in e else 1.)) for e in LT.active(t)]
    else: L += [(LT.dirn(az, alt), np.array(q) * e * LT.SHARE[st] * .5) for az, alt, q, e, an, kind, st in LT.face(t)["lamps"] if kind in ("key", "rim")]
    return L


def hg(mu, g): return (1 - g * g) / (4 * np.pi * np.power(1 + g * g - 2 * g * mu, 1.5))


_g = {}
def ground():
    if "H" not in _g:
        x = np.arange(-12, 12.001, .06); y = np.arange(-14, 9.001, .06); X, Y = np.meshgrid(x, y); _g["H"] = TR.height(X, Y, False).astype(F32); r = np.random.default_rng(11); n = r.normal(size=(1024, 1024)).astype(F32); T = []
        for s in (9., 22.):
            q = np.tile(n, (3, 3)); q = cv2.GaussianBlur(q, (0, 0), s)[1024:2048, 1024:2048]; T.append((q - q.mean()) / q.std())
        _g["T"] = T
    return _g["H"], _g["T"]


def hgt(x, y): H, _ = ground(); return cv2.remap(H, ((x + 12) / .06).astype(F32), ((y + 14) / .06).astype(F32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)
def hgt1(x, y):
    H, _ = ground(); u, v = np.clip((x + 12) / .06, 0, H.shape[1] - 1.001), np.clip((y + 14) / .06, 0, H.shape[0] - 1.001); i, j = u.astype(int), v.astype(int); a, b = u - i, v - j; return (H[j, i] * (1 - a) + H[j, i + 1] * a) * (1 - b) + (H[j + 1, i] * (1 - a) + H[j + 1, i + 1] * a) * b
def tex(k, u, v): return cv2.remap(ground()[1][k], np.mod(u, 1024.).astype(F32), np.mod(v, 1024.).astype(F32), cv2.INTER_LINEAR, borderMode=cv2.BORDER_WRAP)


WD = np.array([.82, .55]) / np.hypot(.82, .55)
def gust(t): return float(np.interp(t, (0, 9.5, 11, 12.5, 15, 18, 19.6, 21, 22.4, 24, 25.5), (.5, .6, .9, .8, .75, .8, 1.0, 1.0, 1.35, 1.5, 1.4)))


def drift(shot, t, c, z, amount=1.):
    """sand on the move: snakes of it hugging the crest and a thin veil above them; ray-marched at half size -> (veil transmission, light scattered in)"""
    H0, W0 = z.shape; W, H = W0 // 2, H0 // 2; d, n = rays(c, W, H); zz = np.minimum(cv2.resize(np.minimum(z, 1e4).astype(F32), (W, H), interpolation=cv2.INTER_AREA), 1e4) * n; far = np.clip(zz, .3, 15.); s0 = .22; N = 44; rn = np.random.default_rng(int(round(t * 24)) + 5); j = cv2.resize(rn.random((H, W)).astype(F32), (W, H)); T = np.ones((H, W), F32); S = np.zeros((H, W), F32); G = gust(t); a_ = 2.7 * t; b_ = np.array([-WD[1], WD[0]]); lr = np.log(far / s0)
    for k in range(N):
        s = s0 * np.exp(lr * (k + j) / N); ds = s * lr / N; x, y, h = c["c"][0] + d[..., 0] * s, c["c"][1] + d[..., 1] * s, c["c"][2] + d[..., 2] * s; e = h - hgt(x, y); m = (e > -.02) & (e < 1.0)
        if not m.any(): continue
        u, v = x * WD[0] + y * WD[1], x * b_[0] + y * b_[1]; eh = np.clip(e, 0, .6); u = u - eh * 7.5 - 1.2 * np.sqrt(eh); v = v + .05 * np.sin(u * 1.9 - t * 2.) + eh * (.9 + .5 * np.sin(u * 2.3 + t)); n1 = tex(0, (u - a_) * 20., v * 120.); n2 = tex(0, (u - a_ * 1.25) * 46. + 311, v * 260. + 97); n3 = tex(1, (u - a_ * .7) * 13. + 77, v * 26. + 500); st = ss(.15, 1.9, n1 + .55 * n2 + .55 * n3) * ss(-1.2, .9, n3); vl = .35 + .65 * ss(-1., 1.4, n3 + .35 * n1)
        low = np.exp(-np.maximum(e, 0) / .024) * ss(-.015, .004, e); hi = np.exp(-np.maximum(e, 0) / (.17 * G)) * ss(-.015, .02, e); tau = (3.0 * st * low + .060 * vl * hi) * ds * G * amount * m; a = 1 - np.exp(-tau); S += T * a; T *= 1 - a
    L = np.zeros((H, W, 3), F32); alb = np.array([.80, .62, .44])
    for q, E in lamps(shot, t): mu = d @ q.astype(F32); L += ((.62 * hg(mu, .62) + .38 * hg(mu, -.15)) * 1.)[..., None] * (E * alb).astype(F32)
    L += np.array([.010, .014, .022], F32) * alb.astype(F32); up = lambda q: cv2.resize(cv2.GaussianBlur(q, (0, 0), .8), (W0, H0), interpolation=cv2.INTER_LINEAR); return up(T)[..., None], up(S[..., None] * L)


_m = {}
def mica(shot, t, c, z, amount=1.):
    """flakes of mica in the sand, each a tiny mirror: they flash as the camera and the lights move, like the stars on his skin"""
    H, W = z.shape
    if "P" not in _m:
        r = np.random.default_rng(21); n = 240000; R = 11. * r.random(n) ** .75; a = r.uniform(0, 2 * np.pi, n); x, y = R * np.cos(a), R * np.sin(a) * .8 + 1.4; h = TR.height(x, y); e = .02; gx = (TR.height(x + e, y) - h) / e; gy = (TR.height(x, y + e) - h) / e; N = unit(np.stack([-gx, -gy, np.ones(n)], 1)); N = unit(N + r.normal(0, .42, (n, 3))); _m["P"], _m["N"], _m["s"] = np.stack([x, y, h + .0012], 1), N, r.uniform(.35, 1., n) ** 2.2
    P, N, sz = _m["P"], _m["N"], _m["s"]; q = P - c["c"]; D = np.linalg.norm(q, axis=1); x, y, zp = proj(c, W, H, q); ok = (zp > .3) & (x > 1) & (x < W - 2) & (y > 1) & (y < H - 2); i = np.where(ok)[0]
    if not len(i): return np.zeros((H, W, 3), F32)
    zb = z[y[i].astype(int), x[i].astype(int)]; i = i[abs(zb - zp[i]) < .02 * zp[i] + .012]; V = -q[i] / D[i, None]; out = np.zeros((len(i), 3))
    for l, E in lamps(shot, t): h_ = unit(V + l); out += (np.clip((N[i] * h_).sum(1), 0, 1) ** 1500)[:, None] * E
    k = W / 1440.; return splat(W, H, x[i], y[i], out * sz[i, None] * 2.6 * amount * k * k * np.minimum(1, (3.2 / D[i, None]) ** 1.2), np.full(len(i), .42 * k + .12))


# ---------------------------------------------------------------- sand off the blade
_b = {}
def pour(t, c, z, n=110000, gain=1.):
    """what the blade brings up with it runs off the steel in thin streams; the coarse grains drop, the dust goes with the wind"""
    H, W = z.shape; T0, T1 = 18.95, 22.2
    if not T0 < t < T1: return np.zeros((H, W, 3), F32)
    if "te" not in _b:
        a = np.load(C + "anim.npz"); fr, sp, sR = a["fr"] / 24., a["swP"].astype(float), a["swR"].astype(float); r = np.random.default_rng(9); at = lambda q: (np.stack([np.interp(q, fr, sp[:, k]) for k in range(3)], 1), np.stack([np.stack([np.interp(q, fr, sR[:, i, k]) for k in range(3)], 1) for i in range(3)], 1))
        def pt(q, e, u): p, M = at(q); return p + (M @ np.stack([e * .021, 0 * e, .90 - u], 1)[..., None])[..., 0]
        tt = np.arange(18.4, 20.4, 1 / 96.); tip = pt(tt, 0 * tt, 0 * tt); up = np.maximum.accumulate(tip[:, 2] - hgt1(tip[:, 0], tip[:, 1])); out = lambda u: np.interp(-u, up, tt)   # when the part u above the tip leaves the sand
        m = 30; sid = r.integers(0, m, n); su, se, sl, sw = .248 * r.random(m) ** 1.25, np.clip(r.normal(0, .62, m), -1, 1), .16 + .60 * r.random(m) ** 1.6, r.lognormal(0, 1.0, m); free = r.random(n) < .30; k = r.choice(m, n, p=sw / sw.sum()); u = np.where(free, .248 * r.random(n) ** 1.15, np.clip(su[k] + r.normal(0, .005, n), 0, .25)); e = np.where(free, r.uniform(-1, 1, n), np.clip(se[k] + r.normal(0, .06, n), -1, 1)); hold = r.gamma(1.7, np.where(free, .15, sl[k] / 1.7)); te = out(u) + hold; u = np.abs(u - .035 * hold)   # it slides down the steel before it lets go
        td = np.clip(r.lognormal(np.log(.085), .50, n), .018, .20); v0 = (pt(te + .01, e, u) - pt(te - .01, e, u)) / .02 * .45 + r.normal(0, 1, (n, 3)) * np.where(free, .030, .013)[:, None]; _b.update(te=te, x0=pt(te, e, u), v0=v0, td=td, a=r.lognormal(0, .55, n) * np.clip(td / .085, .25, 1.6) * np.exp(-(hold / 1.1) ** 2), ph=np.where(free, r.uniform(0, 6.28, n), se[k] * 9 + 2.1 * k), soft=np.clip(1.5 - td / .07, 0, 1))
    B = _b; live = np.where((B["te"] < t + .01) & (B["te"] > t - 1.3))[0]
    if not len(live): return np.zeros((H, W, 3), F32)
    q = np.repeat((-.0087, -.0052, -.0017, .0017, .0052, .0087), len(live)); i = np.tile(live, 6); s = t + q - B["te"][i]; ok = s > 0; i, s = i[ok], s[ok][:, None]; td = B["td"][i][:, None]; g = 1.15 * gust(t); wind = np.array([WD[0] * g, WD[1] * g, 0]); vt = wind + np.array([0, 0, -9.81]) * td; X = B["x0"][i] + vt * s + (B["v0"][i] - vt) * td * (1 - np.exp(-s / td)); f, y0 = B["ph"][i], 5.1 * t; w = .055 * s[:, 0] ** 1.3 * (1.6 - np.clip(td[:, 0] / .085, 0, 1.2)); X = X + np.stack([w * np.sin(17 * X[:, 2] + f + y0), w * np.sin(13 * X[:, 2] + 1.7 * f - y0), .6 * w * np.sin(19 * X[:, 0] + f + 1.3 * y0)], 1)
    al = X[:, 2] > hgt1(X[:, 0], X[:, 1]); d = X - c["c"]; x, y, zp = proj(c, W, H, d); j = np.where(al & (zp > .2) & (x > 1) & (x < W - 2) & (y > 1) & (y < H - 2))[0]
    if not len(j): return np.zeros((H, W, 3), F32)
    j = j[zp[j] < z[y[j].astype(int), x[j].astype(int)] * 1.01]; vd = unit(d[j]); L = np.zeros((len(j), 3)); i, s = i[j], s[j, 0]
    for l, E in lamps("back", t): L += (.70 * hg(vd @ l, .55) + .30 * hg(vd @ l, -.1))[:, None] * E * np.array([.9, .74, .55])
    k = W / 1440.; soft = B["soft"][i]; return gain * splat(W, H, x[j], y[j], L * (B["a"][i] * np.exp(-s / (.34 + .5 * (1 - soft))))[:, None] * .0095 * k * k * (3. / zp[j, None]) ** 1.3, k * (.40 + 1.0 * soft + 2.6 * soft * np.clip(s, 0, 1)) + .08)


# ---------------------------------------------------------------- his stars, in the sky
_c = {}
def chart(t, c, W, H, t0=23.55):
    """the three constellations he wears wake one star after another once the great one has gone by"""
    if t < t0 - .1: return np.zeros((H, W, 3), F32)
    if not _c: import sky as SK; _c.update(SK.chart())
    X, Y, Wt, S = [], [], [], []; k = W / 1440.; r = np.random.default_rng(4)
    for m, n in enumerate(("dipper", "umi", "cass")):
        d, mag = _c[n]; x, y, z = proj(c, W, H, d)
        for i in range(len(d)): a = t0 + .16 * m + .105 * i; g = float(ss(a, a + .30, t)) * (1 + 1.5 * np.exp(-((t - a - .22) / .12) ** 2)) * (1 + .07 * np.sin(t * 9 + i * 2.1)); A = 10 ** (-.30 * (1.8 - np.log10(mag[i] / .84) / .095 - 2.)); X.append(x[i]); Y.append(y[i]); S.append(k * (.72 + .30 * A)); Wt.append(np.array([1., .86, .68]) * g * A * 9.5 * k * k)
    return splat(W, H, np.array(X), np.array(Y), np.array(Wt), np.array(S))

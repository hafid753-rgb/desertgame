"""His face for the engine's close-up, as files: face_data.py [shape] [light] [mesh] [flesh] [maps] [frames] [stars]   (bpyenv; after face_dump, face_bake, face_geo, face_light, face_sss, face_lamp)
-> proj/game/film/data/face/*   (read by game/film/face/film_face.gd)"""
import sys, os, io, json, struct, time, numpy as np, cv2
from PIL import Image
S = os.environ["FILM_WORK"]; D = S + "/gm/data/face/"; O = S + "/gm/proj/game/film/data/face/"; os.makedirs(O, exist_ok=True); sys.path.insert(0, S + "/tz/src")
WHAT = sys.argv[1:] or ["shape", "light", "mesh", "flesh", "maps", "frames", "stars"]; t0 = time.time(); g = np.load(D + "geo.npz"); rows = json.load(open(D + "frames.json")); F0, F1 = 0, 304; KEEP = [i for i, r in enumerate(rows) if F0 <= r["f"] <= F1 + 1]
info = json.load(open(O + "face.json")) if os.path.exists(O + "face.json") else {}; f32 = lambda n, a: open(O + n, "wb").write(np.asarray(a, np.float32).tobytes()); n = len(g["used"]); nall = len(g["mean"])
unit = lambda v: v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-12)


def lamp_():                                                     # face_lamp.py's numbers, corrected by face_fit.py where that has run
    q = np.load(D + "lamp.npz"); L = {k: q[k] for k in q.files}
    if os.path.exists(D + "fit.npz"): U = np.load(D + "fit.npz")["U"]; s_ = np.abs(U).max(0); L["U"] = U / s_; L["C"] = L["C"] * s_
    return L


def noise(p):                                                   # the renderer's own noise (film_common.gdshaderinc has the same)
    M = 0xffffffff; rot = lambda x, k: ((x << np.uint64(k)) | (x >> np.uint64(32 - k))) & np.uint64(M); u = lambda a: (a.astype(np.int64) & M).astype(np.uint64)
    def h3(kx, ky, kz):
        a = b = c = np.full(kx.shape, (0xdeadbeef + 25) & M, np.uint64); m = np.uint64(M); c = (c + kz) & m; b = (b + ky) & m; a = (a + kx) & m
        for i, k in enumerate((14, 11, 25, 16, 4, 14, 24)):
            if i % 3 == 0: c = c ^ b; c = (c - rot(b, k)) & m
            elif i % 3 == 1: a = a ^ c; a = (a - rot(c, k)) & m
            else: b = b ^ a; b = (b - rot(a, k)) & m
        return c
    def gr(h, x, y, z): h = (h & np.uint64(15)).astype(int); q = np.where(h < 8, x, y); vt = np.where((h == 12) | (h == 14), x, z); v = np.where(h < 4, y, vt); return np.where(h & 1, -q, q) + np.where(h & 2, -v, v)
    f0 = np.floor(p); f = p - f0; I = f0.astype(np.int64); w = f ** 3 * (f * (f * 6 - 15) + 10); o = 0
    for k in range(8): d = np.array([k & 1, (k >> 1) & 1, k >> 2]); q = f - d; wt = np.prod(np.where(d, w, 1 - w), -1); o = o + wt * gr(h3(*(u(I[..., i] + d[i]) for i in range(3))), q[..., 0], q[..., 1], q[..., 2])
    return .982 * o


def fbm(p, detail, rough=.5):
    s, a, m, f = 0., 1., 0., 1.
    for i in range(int(detail) + 1): s = s + noise(p * f) * a; m += a; a *= rough; f *= 2.
    return .5 * s / m + .5


if "shape" in WHAT:                                              # where every point is: a mean and a few shapes, 16 bits a number, all in one step
    z = np.load(D + "shape.npz"); hz = np.load(D + "hairs.npz"); H = np.concatenate([hz[k].reshape(len(hz[k]), -1, 3) for k in g["keys"]], 1).astype(np.float32); X = np.concatenate([z["R0"][g["used"]] + z["D"][:, g["used"]].astype(np.float32), H], 1)[KEEP]; KS = 32; w8 = np.ones(X.shape[1]); w8[:n][z["R0"][g["used"], 1] < -5.5] = .3; mean = X.mean(0); Y = (X - mean) * np.sqrt(w8)[None, :, None]; G = np.zeros((len(X),) * 2)
    for i in range(0, X.shape[1], 20000): q = Y[:, i:i + 20000].reshape(len(X), -1); G += q @ q.T
    W = np.linalg.eigh(G)[1][:, ::-1][:, :KS]; W = W / np.abs(W).max(0); P = np.linalg.pinv(W); B = np.stack([P @ (X[:, :, c] - mean[:, c]) for c in range(3)], -1); st = 2e-4; q = np.rint(B / st); assert np.abs(q).max() < 32767, np.abs(q).max(); q = q.astype(np.int16); worst = 0
    for j in range(0, len(X), 7): e = np.linalg.norm(mean + np.einsum("k,kpc->pc", W[j].astype(np.float32), q * np.float32(st)) - X[j], axis=1); worst = max(worst, np.percentile(e, 99.9))
    f32("mean.buf", mean); q.tofile(O + "shape.buf"); f32("weight.buf", W); np.save(D + "weight.npy", W); info.update(points=int(n), all=int(nall), shapes=KS, step=st); print("shape: 99.9 %% within %.4f cm, %.0f s" % (worst, time.time() - t0), flush=True)
    g["near"].astype(np.uint32).tofile(O + "near.buf"); g["ref"].astype(np.uint32).tofile(O + "ref.buf")

if "light" in WHAT:
    L = lamp_(); assert (L["frames"][KEEP[0]] == F0); np.rint(L["U"] * 32767).astype(np.int16).tofile(O + "light.buf"); np.rint(L["V"] * 127).clip(-127, 127).astype(np.int8).tofile(O + "open.buf"); info.update(lit=len(L["U"]), parts=L["U"].shape[1], shares=L["V"].shape[1], slots=L["lamps"].shape[1]); print("light", L["U"].shape, L["V"].shape, "%.0f s" % (time.time() - t0), flush=True)

if "mesh" in WHAT:                                               # what is drawn: a point for every place on the picture of his skin; and hairs, tears, corners of the eyes
    F, uv, mat = g["F"], g["uv"], g["mat"]; film = g["film"]; fn = unit(g["film_n"]); out = {}
    hue = np.clip((fbm(np.concatenate([uv.reshape(-1, 2), np.zeros((uv.size // 2, 1))], 1) * 14., 2) - .36) / .28, 0, 1); hp = np.zeros(n); hp[F.ravel()] = hue
    pearl = np.concatenate([fn, film[:, None], hp[:, None]], 1).astype(np.float32)
    for m, nm in ((0, "face"), (1, "head")):
        s = mat == m; f, u = F[s], uv[s]; key = np.concatenate([f.reshape(-1, 1).astype(np.int64), np.rint(u.reshape(-1, 2) * 1e6).astype(np.int64)], 1); un, first, inv = np.unique(key, axis=0, return_index=True, return_inverse=True); inv = inv.reshape(-1, 4); tri = np.concatenate([inv[:, [0, 1, 2]], inv[:, [0, 2, 3]]], 1).reshape(-1, 3); v_uv = u.reshape(-1, 2)[first]; o = np.empty(len(un), int); seen = np.full(len(un), -1); k = 0
        fl = tri.ravel(); _, fst = np.unique(fl, return_index=True); order = np.argsort(fst); rk = np.empty(len(un), int); rk[order] = np.arange(len(un)); tri = rk[tri]; ids = un[order, 0]; v_uv = v_uv[order]
        open(O + nm + ".mesh", "wb").write(struct.pack("<4sII", b"MESH", len(ids), tri.size) + v_uv.astype(np.float32).tobytes() + ids.astype(np.float32).tobytes() + pearl[ids, 4].tobytes() + pearl[ids, :4].tobytes() + tri[:, [0, 2, 1]].astype(np.uint32).tobytes()); print(nm, len(ids), "points", len(tri), "triangles", flush=True)
    from scipy.spatial import cKDTree
    keys = [str(k) for k in g["keys"]]; mean = np.fromfile(O + "mean.buf", np.float32).reshape(-1, 3); tr = cKDTree(mean[:n]); at = n; strands = []; tears = []
    for k, sh in zip(keys, g["key_shape"]):
        a, b = int(sh[0]), int(sh[1])
        if k.startswith("tear"): tears.append([at, a]); at += a; continue
        band = 0 if k.endswith("up") else 1 if k.endswith("lo") else 2; root = tr.query(mean[at:at + a * b].reshape(a, b, 3)[:, 0])[1]; strands.append(dict(kind=band, first=at, many=a, long=b, root=root.tolist())); at += a * b
    assert at == nall; info["strands"] = strands; info["tears"] = [dict(first=t[0], root=int(tr.query(mean[t[0] + t[1] // 2])[1])) for t in tears]; b_ = np.load(D + "brow_rad.npy") if os.path.exists(D + "brow_rad.npy") else None; info["brow_rad"] = float(np.mean(b_)) if b_ is not None else .0045

if "flesh" in WHAT:                                              # the little cushions in the inner corners of his eyes, and what shows of his teeth between the lips
    import kidgeo; from scipy.spatial import cKDTree
    k = kidgeo.Kid(S + "/tz/cache/kid.npz"); mean = np.fromfile(O + "mean.buf", np.float32).reshape(-1, 3)[:n]; tr = cKDTree(mean); V, T = [], []; at = 0
    for e, sg in (("L", 1), ("R", -1)):
        c = k.N[k.lmi[42 if e == "L" else 39]] + [sg * .115, .026, -.108]; a = sg * .22; ph = np.linspace(0, np.pi, 15); th = np.arange(24) * 2 * np.pi / 24; P, H_ = np.meshgrid(ph, th, indexing="ij"); u = np.stack([np.sin(P) * np.cos(H_), np.cos(P), np.sin(P) * np.sin(H_)], -1).reshape(-1, 3); rot = lambda q: np.stack([q[:, 0] * np.cos(a) - q[:, 1] * np.sin(a), q[:, 0] * np.sin(a) + q[:, 1] * np.cos(a), q[:, 2]], 1); r = np.array([.150, .088, .095]); p = c + rot(u * r); m = unit(rot(u / r))
        V.append(np.concatenate([p, m, u, tr.query(p + m * .03)[1][:, None], np.zeros((len(p), 1))], 1)); i = np.arange(14)[:, None] * 24 + np.arange(24); j = np.arange(14)[:, None] * 24 + (np.arange(24) + 1) % 24; T.append(np.stack([i, i + 24, j, j, i + 24, j + 24], -1).reshape(-1, 3) + at); at += len(p)
    te = k.N[np.unique(k.F[k.mat == k.mats.index("M_Teeth")][k.F[k.mat == k.mats.index("M_Teeth")] >= 0])]; lm = k.lm; x = np.linspace(-2.3, 2.3, 31); yu = np.interp(x, lm[[60, 61, 62, 63, 64], 0], lm[[60, 61, 62, 63, 64], 1]); yl = np.interp(x, lm[[60, 67, 66, 65, 64], 0], lm[[60, 67, 66, 65, 64], 1]); y = (yu + yl) / 2; X, Y = np.meshgrid(x, np.linspace(-.45, .45, 7)); Y = Y + y[None]; q = np.stack([X, Y], -1).reshape(-1, 2); z_ = np.array([(te[(np.abs(te[:, :2] - v) < .30).all(1), 2].max() if (np.abs(te[:, :2] - v) < .30).all(1).any() else -99.) for v in q]).reshape(X.shape); z_ = np.where(z_ < -50, z_[z_ > -50].min(), z_); z_ = np.minimum(z_, cv2.GaussianBlur(z_.astype(np.float32), (0, 0), 1.5)); print("teeth lie", (np.interp(x, mean[:, 0][:1], mean[:, 2][:1]) * 0 + z_[3]).round(2)[::6], "lips part at", y.round(2)[::6])
    p = np.stack([X, Y, z_], -1).reshape(-1, 3); m = np.tile([0., 0, 1], (len(p), 1)); low = np.stack([x, yl - .25, np.full(31, 9.)], 1); root = tr.query(np.stack([x, yl - .18, np.interp(x, lm[[60, 67, 66, 65, 64], 0], lm[[60, 67, 66, 65, 64], 2])], 1))[1]; V.append(np.concatenate([p, m, m * 0, np.tile(root, 7)[:, None], np.ones((len(p), 1))], 1)); i = np.arange(6)[:, None] * 31 + np.arange(30); T.append(np.stack([i, i + 1, i + 31, i + 1, i + 32, i + 31], -1).reshape(-1, 3) + at)
    V, T = np.concatenate(V), np.concatenate(T); open(O + "flesh.mesh", "wb").write(struct.pack("<4sII", b"FLSH", len(V), T.size) + V.astype(np.float32).tobytes() + T.astype(np.uint32).tobytes()); print("flesh", len(V), "points", len(T), "triangles")

def brows(W):                                                   # how much of his skin the hairs of his brows stand over, on the picture of his skin (0 to 1)
    from scipy.spatial import cKDTree
    hz = np.load(D + "hairs.npz"); keys = [k for k in hz.files if k.startswith("brow")]; z = np.load(D + "shape.npz"); V = z["R0"][g["used"]] + z["D"][0][g["used"]].astype(np.float32); f = g["mat"] == 0; ids = g["F"][f].ravel(); uv = np.zeros((len(V), 2)); uv[ids] = g["uv"][f].reshape(-1, 2); own = np.unique(ids); near = V[own]; tr = cKDTree(near); per = info.get("cm_per_uv", 24.7); tau = np.zeros((W, W), np.float32); rad = info.get("brow_rad", .0045)
    for k in keys:
        h = hz[k][0].astype(np.float64); n = 8; t = (np.arange(n) + .5) / n; a, b = h[:, :-1], h[:, 1:]; P = (a[:, :, None] * (1 - t)[:, None] + b[:, :, None] * t[:, None]).reshape(-1, 3); L = np.repeat(np.linalg.norm(b - a, axis=-1).ravel() / n, n); s = (np.arange(h.shape[1] - 1)[:, None] + t) / (h.shape[1] - 1); r = np.tile(rad * (1 - .55 * s).ravel(), len(h)); d, i = tr.query(P, 4); w = 1 / np.maximum(d, 1e-3) ** 2; w /= w.sum(1, keepdims=True); q = (uv[own[i]] * w[..., None]).sum(1); np.add.at(tau, (np.clip(((1 - q[:, 1]) * W).astype(int), 0, W - 1), np.clip((q[:, 0] * W).astype(int), 0, W - 1)), 2 * r * L / (per / W) ** 2)
    tau = cv2.GaussianBlur(tau, (0, 0), .05 * W / per); return 1 - np.exp(-tau)


if "maps" in WHAT:                                               # pictures of his skin, eight bits
    b = np.load(D + "bake.npz")
    def save(nm, a, q): Image.fromarray(a).save(O + nm + ".webp", "WEBP", quality=q, method=5); print(nm, a.shape, "%.2f MB" % (os.path.getsize(O + nm + ".webp") / 1e6), "%.0f s" % (time.time() - t0), flush=True)
    srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); down = lambda a, w: cv2.resize(a, (w, w), interpolation=cv2.INTER_AREA)
    for nm, w, wr in (("face", 4096, 2048), ("head", 1024, 512)):
        c = b["skin_" + nm].astype(np.float32); r = b["skin_" + nm + "_r"].astype(np.float32); save(nm + "_colour", np.rint(srgb(c.clip(0, 1)) * 255).astype(np.uint8), 90); r = down(r, wr); under = (1 - brows(wr)) ** .85 if nm == "face" else np.ones((wr, wr), np.float32); print("  brows stand over at most %.2f" % (1 - under.min())); r = np.concatenate([r[..., 0], r[..., 1] * 2. * under, np.sqrt((r[..., 2] * under).clip(0, 1))], 0); save(nm + "_gloss", np.repeat(np.rint(r.clip(0, 1) * 255).astype(np.uint8)[..., None], 3, 2), 88)
        h = cv2.imread(S + "/tz/cache/skin/%s_height.png" % nm, cv2.IMREAD_UNCHANGED).astype(np.float32) / 65535.; h = h if h.ndim == 2 else h[..., 0]; h = down(h, w) if h.shape[0] != w else h; per = info.setdefault("cm_per_uv", 24.7); du = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * .5 * w * .04 / per; dv = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) * .5 * w * .04 / per; k = 4.; top = 1.2; e = lambda s: np.rint(128 + np.arcsinh(s.clip(-top, top) * k) / np.arcsinh(top * k) * 127).clip(1, 255).astype(np.uint8); a = np.concatenate([e(du), e(dv)], 0); save(nm + "_slope", np.repeat(a[..., None], 3, 2), 90); print("  steepness", np.percentile(np.hypot(du, dv), (50, 90, 99, 99.9)).round(3))
    info["slope"] = [4., 1.2]
    import cv2 as _c
    d = _c.imread(S + "/tz/cache/eye/iris_det.png", _c.IMREAD_UNCHANGED); s = _c.imread(S + "/tz/cache/eye/sclera_det.png", _c.IMREAD_UNCHANGED); print("eye pictures", d.shape, d.dtype, s.shape, s.dtype); to8 = lambda a: a if a.dtype == np.uint8 else (a / 257. + .5).astype(np.uint8)
    d8, s8 = to8(d), to8(s); d8 = _c.cvtColor(d8, _c.COLOR_GRAY2RGB) if d8.ndim == 2 else d8[..., 2::-1]; s8 = _c.cvtColor(s8, _c.COLOR_GRAY2RGB) if s8.ndim == 2 else s8[..., 2::-1]; save("iris", _c.resize(d8, (3072, 768), interpolation=_c.INTER_AREA), 90); save("sclera", _c.resize(s8, (1536, 1536), interpolation=_c.INTER_AREA), 90)

if "frames" in WHAT:                                             # one row for every film frame
    import eyelook as EL, tone; L = lamp_(); W = np.load(D + "weight.npy"); z = np.load(D + "eye.npz"); inv = lambda q: np.asarray(tone.inv(np.array(q, float)), float).reshape(3); T = []; col = {}
    for j, i in enumerate(KEEP):
        r = rows[i]; o = []; at = [0]
        def put(k, v): v = np.asarray(v, float).ravel(); col.setdefault(k, [sum(len(x) for x in o), len(v)]); assert len(v) == col[k][1], k; o.append(v)
        c = r["cam"]; put("cam_c", c["c"]); put("cam_R", c["R"]); put("lens", [c["lens"], c["focus"], c["fstop"]]); put("head_R", r["head"]["R"]); put("head_X", r["head"]["X"]); put("weight", W[j]); lam = L["lamps"][i]; put("lamps", lam); put("light", L["C"][i]); put("share", L["S"][i])
        EL.MACRO = r["macro"]; w = dict(r["W"]); k_ = r["key"]
        for e, sd in (("L", "far"), ("R", "near")):
            ir = np.zeros((7, 3)); base = np.zeros(3); lim = np.zeros(3); sc = np.zeros((2, 3))
            for s, k in w.items():
                a = EL.L[s][sd]; ci, cp, cs = (EL.cal(s, sd, x) for x in ("iris", "pup", "scl")); m = k * EL.dim(s); ir += m * ci * np.stack([inv(np.array(a["pup"]) * .9)] + [inv(x) for x in a["iris"]]); base += m * cp * inv(a["pup"]); lim += m * ci * inv(a["iris"][-1]); sc += m * cs * np.stack([inv(a["scl"][0]), inv(a["scl"][1])])
            lid = r["lid"][e]; gl = np.zeros((8, 6)); q = r["glints"][e][:8]
            for x, y in zip(gl, q): x[:] = [y["x"], y["y"], y["r"], *y["c"]]
            put("eye_%s_turn" % e, r["rot"][e]); put("eye_%s_iris" % e, ir); put("eye_%s_pupil" % e, base); put("eye_%s_limb" % e, lim); put("eye_%s_white" % e, sc); put("eye_%s_lid" % e, [lid["x0"], lid["x1"]] + lid["up"] + lid["lo"]); put("eye_%s_glint" % e, gl)
        put("eye", [r["pupil"], r["ember"], *r["red"], r["macro"]]); put("eye_E", r["E"]); put("eye_key", k_); env = np.zeros((5, 7))
        for x, y in zip(env, r["env"][:5]): x[:] = [*y["d"], *y["c"], y["a"]]
        env[len(r["env"]):, 2] = 1.; env[len(r["env"]):, 6] = .3; put("env", env); put("wall", r["wall"]); put("A", r["A"]); put("B", r["B"]); put("glow", r["glow"]); T.append(np.concatenate(o))
    T = np.array(T); f32("frames.buf", T); info.update(first=F0, rows=len(T), row=T.shape[1], col=col); print("frames", T.shape, {k: v for k, v in col.items() if "eye" not in k})
    rim = {sd: inv(np.array(EL.L["flash"][sd]["pup"])) * EL.NIGHT * .9 for sd in ("near", "far")}; info["eye"] = dict(R=float(z["LR"]), zl=float(z["Lzl"]), cc=float(z["Lcc"]), phiL=float(z["LphiL"]), L=z["Lc"].tolist(), RR=float(z["RR"]), Rzl=float(z["Rzl"]), Rcc=float(z["Rcc"]), RphiL=float(z["RphiL"]), Rc=z["Rc"].tolist(), rim=[rim["far"].tolist(), rim["near"].tolist()], hot=(inv((128, 36, 41)) * .90).tolist(), low=[(inv(EL.L["dark"][sd]["pup"]) * .85).tolist() for sd in ("far", "near")], emb=[[a, *inv(b).tolist()] for a, b in EL.EMB]); print({k: v for k, v in info["eye"].items() if k not in ("emb",)})

if "stars" in WHAT:                                              # the lights under his skin: place, slant, light and size, for every film frame
    import comp; tr = {k: v for k, v in np.load(S + "/tz/cache/startrack_face.npz").items()}; S_ = comp.STARS; j = [int(np.where(tr["fr"] == rows[i]["f"])[0][0]) if (tr["fr"] == rows[i]["f"]).any() else len(tr["fr"]) - 1 for i in KEEP]; ns = len(tr["a"]); q = np.random.default_rng(77).random((4, ns)); o = np.zeros((len(j), ns, 12), np.float32)
    for a, i in enumerate(j):
        t = rows[KEEP[a]]["f"] / 24.; tw = np.exp(np.where(tr["big"], S_["twinkle"][0], S_["twinkle"][1]) * (.62 * np.sin(2 * np.pi * ((1.0 + 1.1 * q[0]) * t + q[1])) + .50 * np.sin(2 * np.pi * ((2.3 + 1.7 * q[2]) * t + q[3])))); rad = (tr["lit"][i] * S_["gain"] + tr["emb"][i] * (S_["ember"][0] + S_["ember"][1] * float(tr["ember"][i]))) * tw[:, None]
        o[a, :, 0:3] = tr["P"][i]; o[a, :, 3] = tr["a"] * S_["size"] * tw ** .32; o[a, :, 4:7] = tr["N"][i]; o[a, :, 7] = tr["big"]; o[a, :, 8:11] = rad
    f32("stars.buf", o); info["stars"] = ns; print("stars", o.shape, "brightest", o[..., 8:11].max(), "sizes", o[..., 3].min(), o[..., 3].max())
json.dump(info, open(O + "face.json", "w"), separators=(",", ":")); print({f: round(os.path.getsize(O + f) / 1e6, 2) for f in sorted(os.listdir(O))}, "%.0f s" % (time.time() - t0))

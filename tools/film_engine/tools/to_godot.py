"""npz -> small binary meshes the engine loads. Blender (x, y, z) -> Godot (x, z, -y).
usage: to_godot.py frames f... | terrain"""
import sys, os, json, struct, numpy as np
S = os.environ["FILM_WORK"]; D = S + "/gm/proj/game/film/data/"; C = S + "/tz/cache/"
G = lambda v: np.stack([v[..., 0], v[..., 2], -v[..., 1]], -1).astype(np.float32)


def tex(name, a): a = np.asarray(a, np.float32); a = a[..., None] if a.ndim == 2 else a; h, w, c = a.shape; b = open(D + name + ".tex", "wb"); b.write(struct.pack("<III", w, h, c)); a.astype(np.float16).tofile(b); b.close(); print(name, a.shape)


def mesh(path, V, N, I, uv=None, cs=(), vid=None):
    """V, N in Blender axes; I triangles, counter-clockwise from outside (turned here for the engine)"""
    f = (1 if uv is not None else 0) | sum(2 << i for i, _ in enumerate(cs)) | (32 if vid is not None else 0)
    with open(path, "wb") as h:
        h.write(struct.pack("<4sIII", b"FMSH", len(V), I.size, f)); G(V).tofile(h); G(N).tofile(h)
        if uv is not None: np.asarray(uv, np.float32).tofile(h)
        for c in cs: np.asarray(c, np.float32).tofile(h)
        if vid is not None: np.stack([vid, vid * 0], 1).astype(np.float32).tofile(h)
        I[:, ::-1].astype(np.int32).tofile(h)


def vtx(path, *cols):
    """numbers per vertex as a picture of half floats, 24 a vertex"""
    a = np.concatenate([np.asarray(c, np.float32).reshape(len(cols[0]), -1) for c in cols], 1); assert a.shape[1] == 24, a.shape; n = len(a); b = np.zeros((n, 24), np.float32); b[:, :a.shape[1]] = a; W = 2046; H = -(-n * 6 // W); o = np.zeros((H * W, 4), np.float16); o[:n * 6] = b.reshape(-1, 4)
    with open(path, "wb") as h: h.write(struct.pack("<III", W, H, 4)); o.tofile(h)


def pack(path, V, N, I, kind, hor=None):
    """the desert in tiles, each with its own box, so what is not seen is not drawn"""
    c = V[I].mean(1); r = np.hypot(c[:, 0], c[:, 1]); key = np.floor(c[:, 0] / 1.7).astype(int) * 1000 + np.floor(c[:, 1] / 1.7).astype(int) if kind == "near" else np.floor(np.log(r + 1) * 3.2).astype(int) * 1000 + np.floor(np.degrees(np.arctan2(c[:, 1], c[:, 0])) / 15).astype(int); o = np.argsort(key, kind="stable"); I, key = I[o], key[o]; cut = np.r_[0, np.where(np.diff(key))[0] + 1, len(I)]
    with open(path, "wb") as h:
        h.write(struct.pack("<4sI", b"PACK", len(cut) - 1))
        for a, b in zip(cut, cut[1:]): u, inv = np.unique(I[a:b], return_inverse=True); t = inv.reshape(-1, 3); h.write(struct.pack("<II", len(u), t.size)); G(V[u]).tofile(h); G(N[u]).tofile(h); t[:, ::-1].astype(np.int32).tofile(h)
    print(path.split("/")[-1], len(cut) - 1, "tiles")


def split(V, F):
    """four-sided pieces into triangles so that crests and hollows run along an edge: a thin lit crest far away then stays one line"""
    z = V[:, 2]; s = np.zeros(len(V)); n = np.zeros(len(V))
    for i, j in ((0, 1), (1, 2), (2, 3), (3, 0)): np.add.at(s, F[:, i], z[F[:, j]]); np.add.at(s, F[:, j], z[F[:, i]]); np.add.at(n, F[:, i], 1); np.add.at(n, F[:, j], 1)
    up = z - s / np.maximum(n, 1); crest = up[F].sum(1) > 0; q = z[F]; k = np.where((q[:, 0] + q[:, 2] > q[:, 1] + q[:, 3]) == crest, 0, 1); a, b, c, d = (F[np.arange(len(F)), (i + k) % 4] for i in range(4)); print("turned", k.mean().round(3)); return np.concatenate([np.stack([a, b, c], 1), np.stack([a, c, d], 1)])


def cover(V, H):
    """how thickly hair stands over each point of the skin, 0..1"""
    from scipy.spatial import cKDTree
    q = cKDTree(H[:, :max(2, H.shape[1] // 2)].reshape(-1, 3)[::3]); k = np.array([len(x) for x in q.query_ball_point(V, .006)], float); return np.clip(k / max(np.median(k[k > 20]) * .5, 1), 0, 1) if (k > 20).any() else k * 0


def weld(d, extra=None):
    """loops -> unique (vertex, normal, uv)"""
    L = d["loop"]; k = [L[:, None].astype(np.int64), np.round(d["N"] * 2000).astype(np.int64)]
    if "uv" in d: k.append(np.round(d["uv"] * 1e6).astype(np.int64))
    K = np.concatenate(k, 1); _, first, inv = np.unique(K, axis=0, return_index=True, return_inverse=True); inv = inv.ravel(); return d["V"][L[first]], d["N"][first], inv[d["tri"]], d["uv"][first] if "uv" in d else None, L[first]


if sys.argv[1] == "frames":
    for f in sys.argv[2:]:
        z = np.load(S + "/gm/data/f%04d.npz" % int(f)); o = D + "f%04d/" % int(f); os.makedirs(o, exist_ok=True); parts = {}; tr = np.load(S + "/gm/data/u%04d.npz" % int(f)); an = np.load(C + "anim.npz"); k_ = int(f) - int(an["fr"][0])
        for k in z.files: a, b = k.split("|"); parts.setdefault(a, {})[b] = z[k]
        man = {"frame": int(f), "mesh": {}, "hair": {}, "sword": {"p": an["swP"][k_].tolist(), "R": an["swR"][k_].tolist()}}
        for n, d in parts.items():
            if n == "cam": man["cam"] = dict(c=d["c"].tolist(), R=d["R"].tolist(), k=d["k"].tolist()); continue
            if "tri" in d:
                if n.startswith(("film", "glint", "pupil", "iris", "tear", "mouth", "gumtongue", "teeth", "sockets", "caruncle")): continue
                V, N, I, uv, vi = weld(d); cs = ()
                vid = None
                if n + "|T" in tr: vid = vi; g = d["a_fing"] if n == "body" else cover(d["V"], parts["hair"]["P"]) if n == "skin" else np.zeros(len(d["V"])); vtx(o + n + ".vtx", tr[n + "|T"], tr[n + "|G"], tr[n + "|B"], tr[n + "|O"], g, tr[n + "|F"])
                if n + "|MT" in tr: man.setdefault("bounce", {}).update({n + e: [tr[n + e + "|MT"].tolist(), tr[n + e + "|MG"].tolist()] for e in ("", "_b") if n + e + "|MT" in tr})
                if n + "_b|T" in tr: vtx(o + n + "_b.vtx", *(tr[n + "_b|" + q] for q in "TGBO"), np.zeros(len(tr[n + "_b|F"])), tr[n + "_b|F"])
                for m in np.unique(d["mat"]): fn = "%s_%d.bin" % (n, m); mesh(o + fn, V, N, I[d["mat"] == m], uv, cs, vid); man["mesh"][fn] = str(d["mats"][m])
            elif "P" in d:
                P, R = G(d["P"]), d["R"]; fn = n + ".hair"; R = np.broadcast_to(R, P.shape[:2]).astype(np.float32)
                with open(o + fn, "wb") as h: h.write(struct.pack("<4sII", b"HAIR", *P.shape[:2])); np.concatenate([P, R[..., None]], -1).astype(np.float32).tofile(h)
                man["hair"][fn] = str(d["mat"])
        json.dump(man, open(o + "manifest.json", "w")); print(f, {k: v for k, v in man["mesh"].items()}, man["hair"])
elif sys.argv[1] == "terrain":
    for n in ("near", "far_b"):
        q = np.load(C + "terr_%s.npz" % n); V, F = q["V"].astype(np.float64), q["F"]; a, b, c, d = (V[F[:, i]] for i in range(4)); fn = np.cross(c - a, d - b); fn *= np.sign((fn[:, 2:]).sum() or 1); N = np.zeros_like(V)
        for i in range(4): np.add.at(N, F[:, i], fn)
        N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12); I = split(V, F); t = V[I]; flip = np.cross(t[:, 1] - t[:, 0], t[:, 2] - t[:, 0])[:, 2] < 0; I[flip] = I[flip][:, ::-1]; flip = flip.mean(); pack(D + "terr_%s.pack" % n, V, N, I, n); print(n, V.shape, I.shape, "flip", flip, "N.z", N[:, 2].min().round(3), V.min(0).round(1), V.max(0).round(1))
elif sys.argv[1] == "tex":
    import cv2; O = S + "/gm/data/bake_"; man = {}
    ld = lambda n: np.load(O + n + ".npy"); tint = lambda a: [min(1, c * .6 + .4) for c in a]
    for n, x0, x1, y0, y1, v, t, th in (("daraa", -.46, .46, -.99, .99, .26, tint((.056, .128, .250)), .06), ("hawli", 0., 1.95, 0., .26, .16, tint((.58, .50, .37)), .22), ("serwal", -.25, .25, .15, .75, .30, tint((.030, .036, .062)), 0.)):
        h = ld(n + "_height"); H, W = h.shape; gy, gx = np.gradient(h.astype(np.float64)); tex(n + "_slope", np.stack([gx / ((x1 - x0) / W), -gy / ((y1 - y0) / H)], -1)); c = ld(n + "_colour"); c = c if c.ndim == 3 else np.broadcast_to(c, (H, W, 3)); a = ld(n + "_alpha") if n == "hawli" else np.ones((H, W)); r = ld(n + "_rough"); r = r if r.ndim == 2 else np.full((H, W), r[0]); m = ld(n + "_metal"); m = m if m.ndim == 2 else np.full((H, W), m[0]); k = 2 if n != "serwal" else 1; sm = lambda q: cv2.resize(np.asarray(q, np.float32), (W // k, H // k), interpolation=cv2.INTER_AREA)
        # the colour of the dull part only, gold thread left out before it is made smaller: averaged together, thread and gaps would both come out brown
        tex(n + "_colour", np.concatenate([sm(c * (1 - m)[..., None]), sm(a)[..., None]], -1)); tex(n + "_metal", np.stack([sm(r), sm(m)], -1)); man[n] = dict(rect=[x0, y0, 1 / (x1 - x0), 1 / (y1 - y0)], velvet=v, tint=t, through=th)
    json.dump(man, open(D + "cloth.json", "w")); lin = lambda d: np.where(d <= .04045, d / 12.92, ((d + .055) / 1.055) ** 2.4)
    for n in ("face", "head"): a = cv2.imread(C + "skin/%s_albedo.png" % n)[..., ::-1]; a = lin(a.astype(np.float32) / 255); a = cv2.resize(a.astype(np.float32), (1024, 1024), interpolation=cv2.INTER_AREA); tex("skin_" + n, a[::1]); print(a.mean((0, 1)))
    a = cv2.imread(C + "blade_marks.png")[..., ::-1].astype(np.float32) / 255; tex("marks", cv2.resize(a, (128, 2250), interpolation=cv2.INTER_AREA)[..., :2]); a = cv2.imread(C + "sky_world.hdr", cv2.IMREAD_UNCHANGED)[..., ::-1]; tex("sky_world", cv2.resize(a, (2048, 1024), interpolation=cv2.INTER_AREA))
elif sys.argv[1] == "desert":
    for n in ("near", "far_b"):                                       # the horizon bytes go into the tiles, four by four
        p = D + "terr_%s.pack" % n; b = open(p, "rb").read(); H = np.load(S + "/gm/data/hor_%s.npy" % n); m = struct.unpack("<I", b[4:8])[0]; at, o = 8, 0
        with open(p.replace(".pack", ".hpack"), "wb") as h:
            h.write(b"HPAK" + b[4:8])
            for _ in range(m): v, q = struct.unpack("<II", b[at:at + 8]); h.write(b[at:at + 8 + v * 24]); at += 8 + v * 24; [h.write(H[o:o + v, k:k + 4].tobytes()) for k in (0, 4, 8, 12)]; h.write(b[at:at + q * 4]); at += q * 4; o += v
        print(n, o, len(H))
    for n in ("near", "far"): z = np.load(S + "/gm/data/desert_%s.npz" % n); a = np.concatenate([z["S"], z["M"][..., None], z["G"], np.zeros(z["M"].shape + (3,))], -1).astype(np.float32); [tex("desert_%s_%d" % (n, k), a[..., k * 4:k * 4 + 4]) for k in range(4)]

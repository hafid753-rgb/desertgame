"""the scene's numbers, small enough to keep: pack.py [out dir]
-> film_1.pack ...: "FPAK", length of the list, the list (json: name -> how it is packed), then the packed bytes. game/film/film_data.gd and pack/unpack.glsl read them.
Exact unless named here: his motion to a tenth of a millimetre, his hair's to a tenth of a millimetre, pictures of cloth, skin and sky in eight bits (webp), grains of sand and mica in sixteen bits a number."""
import sys, os, io, json, struct, numpy as np, cv2, zstandard as Z
from PIL import Image
S = os.environ["FILM_WORK"]; D = S + "/gm/proj/game/film/data/"; O = (sys.argv[1] if len(sys.argv) > 1 else S + "/gm/pack").rstrip("/") + "/"; os.makedirs(O, exist_ok=True); cv2.setNumThreads(1)
TOP = """blade.tex brdf.json cam_back.buf chart.buf cloth.json daraa_colour.tex daraa_metal.tex daraa_slope.tex desert_far_0.tex desert_far_1.tex desert_far_2.tex desert_far_3.tex desert_near_0.tex desert_near_1.tex desert_near_2.tex desert_near_3.tex ev_curve.buf grain.tex hawli_colour.tex hawli_metal.tex hawli_slope.tex land.buf marks.tex mica.buf noise.buf pour.buf round.tex round_n.tex serwal_colour.tex serwal_metal.tex serwal_slope.tex skin_face.tex skin_head.tex skin_lut.tex sky.rgbe sky_face.rgbe sky_sh.json sky_world.tex sparks.buf stars.buf stars_face.buf wind_n.tex""".split()
BOY = """body.mesh bones.buf boxes.buf boy.json brow.hair eyes.bin eyes.tex face_stars.buf lash.hair lash.tex lids.buf csr_i.buf csr_start.buf csr_w.buf daraa.mesh guides.buf guides_s.buf hair.buf hair_lobes.buf hair_low.buf hair_see.buf hair_vol.bin hawli.mesh head.buf head_curve.buf head_i.buf head_open.buf head_w.buf keys.buf lift.buf near.buf point_of.buf points.buf ring.buf ring_start.buf serwal.mesh skin.buf skin_face.mesh skin_head.mesh sword.buf sword_brass.bin sword_leather.bin sword_steel.bin tris.buf""".split()
FACE = [f for f in sorted(os.listdir(D + "face")) if not f.startswith(".")]; EARLY = [f for f in sorted(os.listdir(D + "early")) if not f.startswith(".")]
LIVE = [f for f in sorted(os.listdir(D + "live")) if f not in ("bones_film.buf", "start_440.buf")]
man = json.load(open(D + "boy/boy.json")); T = man["last"] - man["first"] + 1; NP = man["coarse"]
zc = lambda b, l=19: Z.ZstdCompressor(level=l).compress(bytes(b)); u16 = lambda a: np.asarray(a).astype(np.int64).astype(np.uint16)


def planes(v, wide): v = np.ascontiguousarray(v).astype("<u%d" % max(wide, 2 if wide == 1 else wide)); b = v.view(np.uint8).reshape(-1, v.dtype.itemsize); return b"".join(b[:, i].tobytes() for i in range(wide))


def rows(v, order, wide):                                       # v: n x len numbers (16 or 32 bits), each as how far it is off its way
    v = np.asarray(v).astype(np.int64)
    if order: r = v.copy(); r[:, 1:] -= v[:, :-1]; r[:, 2:] -= (v[:, 1:-1] - v[:, :-2]) if order == 2 else 0; m = 1 << (8 * wide); r = (r + m // 2) % m - m // 2; v = np.where(r >= 0, r * 2, -r * 2 - 1)
    return planes(v.ravel(), wide)


class Pack:                                                     # what the shader has to do, and the bytes it does it with
    def __init__(s, size, head=()): s.b = []; s.n = 0; s.go = []; s.size = size; s.head = list(head)
    def rows(s, v, at, ds, dl, kind, order=0, wide=2, lo=0., sc=1.): d = rows(v, order, wide); s.go.append([0, v.shape[0], v.shape[1], order, wide, s.n, at, ds, dl, kind, 0, 0, float(lo), float(sc), 0., 0., v.shape[0]]); s.b.append(d); s.n += len(d); return s
    def number(s, v, at, ds, dl, order=0, step=None):           # floats -> sixteen bits between the smallest and the largest
        v = np.asarray(v, np.float64); lo, hi = v.min(), v.max(); sc = step or (hi - lo) / 65535 or 1.; assert (hi - lo) / sc < 65536; return s.rows(np.rint((v - lo) / sc), at, ds, dl, 0, order, 2, lo, sc)
    def done(s): d = b"".join(s.b); return dict(kind="card", go=[[s.size, s.go]], **({"head": s.head} if s.head else {})), [(zc(d), len(d))]


def tex(f): b = open(D + f, "rb").read(); w, h, c = struct.unpack("<3I", b[:12]); return np.frombuffer(b[12:], np.float16).reshape(h, w, c), b
def webp(y, q): o = io.BytesIO(); Image.fromarray(y).save(o, "WEBP", quality=q, method=6); return o.getvalue()


def picture(f, signed, q=96, k=3.):                             # eight bits, one colour below the other
    v, b = tex(f); h, w, c = v.shape; v = v.astype(np.float32); n = c - 1 if c == 4 and np.all(v[..., 3] == 1) else c; p = np.concatenate([v[..., i] for i in range(n)], 0)
    if signed: top = float(np.abs(p).max()) * 1.001; sc = float(np.arcsinh(top * k) / 127); y = 128 + np.arcsinh(p * k) / sc; lo, mid = 0., 128.
    else: lo = float(p.min()); sc = float(p.max()) - lo; k = 2.; mid = 0.; y = 255 * np.sqrt((p - lo) / sc)
    y = np.rint(y).clip(0, 255).astype(np.uint8); d = webp(np.repeat(y[..., None], 3, 2), q); return dict(kind="card", webp=1, head=[w, h, c], go=[[len(b), [[1, n, c, 0, 0, 0, 6, 0, 0, 0 if signed else 1, w, h, lo, sc, mid, k, w * h]]]]), [(d, 0)]


def sky(f="sky.rgbe", W=8192, more=0, smaller=1):                   # tools/look_data.py wrote nine bits a colour; here: averages of 16 x 16 kept exactly, the rest as a picture (more: words before it, smaller: how many ever smaller copies follow)
    raw = np.fromfile(D + f, np.uint32); H = int(raw[1]) if more else len(raw) // W; u = raw[more:more + W * H].reshape(H, W); e = (u >> 27).astype(np.int32); s = np.stack([u & 511, (u >> 9) & 511, (u >> 18) & 511], -1).astype(np.float32) * np.exp2(e - 24.)[..., None].astype(np.float32); l = np.log2(np.maximum(s, 2e-8)); w, h = W // 16, H // 16; b = cv2.resize(l, (w, h), interpolation=cv2.INTER_AREA).astype(np.float16)
    B = cv2.resize(np.concatenate([b[:, -1:], b, b[:, :1]], 1).astype(np.float32), ((w + 2) * 16, H), interpolation=cv2.INTER_LINEAR)[:, 16:-16]; k = 1.5; sc = float(np.arcsinh(5 * k) / 145); y = np.rint(110 + np.arcsinh((l - B) * k) / sc).clip(0, 255).astype(np.uint8); r = b.tobytes()
    go = [[W * H * 4, [[2, 0, 0, 0, 0, 0, 0, w, h, 0, W, H, 0., sc, 110., k, W * H]]]]; out = dict(kind="card", webp=3, go=go)
    if more:                                                    # ... and those are made from the large one, on the card
        at = more; g = []
        for i in range(smaller): ww, hh = W >> i, H >> i; g.append([4, 0, 1 << i, 0, 0, 0, at, W, 0, 0, ww, hh, 0., 0., 0., 0., ww * hh]); at += ww * hh
        assert at == len(raw), (at, len(raw)); go.append([at * 4, g]); out["head"] = [int(x) for x in raw[:more]]
    return out, [(webp(y, 92), 0), (zc(r), len(r))]


def keys(where="boy/", T=T):
    k = np.fromfile(D + where + "keys.buf", np.uint16).reshape(T, NP, 4); bx = np.fromfile(D + where + "boxes.buf", np.float32).reshape(T, -1, 2, 3).astype(np.float64); part = k[0, :, 3]; assert (k[..., 3] == part).all(); P = bx[:, part, 0] + k[..., :3] / 65535. * bx[:, part, 1]; lo = P.min((0, 1)) - 1e-3; st = 1e-4; q = np.rint((P - lo) / st); assert q.max() < 65536 and q.min() >= 0; p = Pack(k.nbytes)
    for a in range(3): p.rows(q[..., a].T, a, 4, NP * 4, 1, 2)
    p.rows(np.repeat(part[:, None], T, 1), 3, 4, NP * 4, 1, 1); nb = np.zeros((T, bx.shape[1], 2, 3), np.float32); nb[:, :, 0] = lo; nb[:, :, 1] = st * 65535; return p.done(), nb.tobytes()


def guides(where="boy/", T=T):
    g = np.fromfile(D + where + "guides.buf", np.int16).reshape(T, -1, 4); s = np.fromfile(D + where + "guides_s.buf", np.float32); v = g[..., :3] / 32767. * s[:, None, None]; st = .01; q = np.rint(v / st); assert np.abs(q).max() < 32768; p = Pack(g.nbytes)
    for a in range(3): p.rows(q[..., a].T, a, 4, g.shape[1] * 4, 1, 2)
    return p.done(), np.full(T, st * 32767, np.float32).tobytes()


def hair():                                                     # what does not follow from the places: step along the lock, how far bends are scaled, which lock; thickness by place
    b = open(D + "boy/hair.buf", "rb").read(); n, L, _ = struct.unpack("<III", b[:12]); a = np.frombuffer(b[12:], np.float32); p = a[:n * L * 4].reshape(n, L, 4); d = a[n * L * 4:n * L * 7].reshape(n, L, 3).astype(np.float64); g = a[n * L * 7:].reshape(n, L, 2); du = (g[:, -1, 1] - g[:, 0, 1]) / (L - 1); P = p[..., :3].astype(np.float64); G = np.gradient(P, axis=1) / du[:, None, None]; lam = (G * d).sum((1, 2)) / (G * G).sum((1, 2)); print("   bends rebuilt, worst gap", np.abs(G * lam[:, None, None] - d).max(), "of", np.abs(d).max()); assert (p[..., 3] == p[0, :, 3]).all()
    q = Pack(n * L * 12)
    for c in range(3): q.number(P[..., c], c, L * 3, 3, 2)
    e, parts = q.done(); m = np.empty((n, 3), np.uint32); m[:, 0] = du.astype(np.float32).view(np.uint32); m[:, 1] = lam.astype(np.float32).view(np.uint32); m[:, 2] = g[:, 0, 0].astype(np.uint32); r = m.tobytes() + p[0, :, 3].astype(np.float32).tobytes(); V = n * L * 2; e["go"].append([V * 36 + n * (L - 1) * 24, [[3, n, L] + [0] * 9 + [0.] * 4 + [n]]]); e["count"] = [n, L]; return e, parts + [(zc(r), len(r))]


def shapes(f="face/shape.buf"):                                   # how his face can move: every shape's numbers one after the other, as steps from point to point
    i = json.load(open(D + "face/face.json")); v = np.fromfile(D + f, np.int16).reshape(i["shapes"], i["all"], 3); p = Pack(v.nbytes); n = i["all"] // 64 * 64; K = i["shapes"]
    for c in range(3):
        q = v[:, :, c].astype(np.int64)
        for k in range(K): p.rows(q[k, :n].reshape(-1, 64), (k * i["all"]) * 3 + c, 192, 3, 1, 1)
        p.rows(q[:, n:], n * 3 + c, i["all"] * 3, 3, 1, 1) if n < i["all"] else None
    return p.done()


def hair_see():
    a = np.fromfile(D + "boy/hair_see.buf", np.float32).reshape(-1, 10, 20); n = len(a); p = Pack(a.nbytes)
    for c in range(3): p.number(a[..., c], c, 200, 20, 1)
    p.number(a[..., 3], 3, 200, 20, 1); b = a[..., 4:].copy().view(np.uint8).reshape(-1, 64)
    for c in range(64): p.rows(b[:, c:c + 1], 16 + c, 80, 0, 3, 0, 1)
    return p.done()


def table(f, cols, used):
    a = np.fromfile(D + f, np.float32).reshape(-1, cols); p = Pack(a.nbytes)
    for c in range(used): p.number(a[:, c:c + 1], c, cols, 0)
    assert not a[:, used:].any(); return p.done()


def exact(f):                                                   # nothing lost: as it is, or in planes of bytes, or as steps from number to number, whatever is smallest
    b = open(D + f, "rb").read(); best = (dict(kind="as"), [(zc(b), len(b))])
    def tried(e): nonlocal best; best = e if sum(len(x) for x, _ in e[1]) < sum(len(x) for x, _ in best[1]) * .93 else best
    if f.endswith(".webp"): return dict(kind="as"), [(b, 0)]
    if len(b) < 60000: return best
    if f.endswith(".tex"):
        v, _ = tex(f); h, w, c = v.shape; u = v.view(np.uint16)
        for o in (0, 1):
            p = Pack(len(b), [w, h, c])
            for i in range(c): p.rows(u[..., i], 6 + i, w * c, c, 1, o)
            tried(p.done())
    elif len(b) % 4 == 0 and len(b) < 40e6:
        u = np.frombuffer(b, np.uint32); n = len(u) // 64 * 64
        for o in (0, 1):
            p = Pack(len(b)); p.rows(u[:n].reshape(-1, 64), 0, 64, 1, 2, o, 4)
            if n < len(u): p.rows(u[n:].reshape(1, -1), n, 0, 1, 2, o, 4)
            tried(p.done())
    return best


if __name__ == "__main__":
    out = {}; (out["boy/keys.buf"], bx), (out["boy/guides.buf"], gs) = keys(), guides(); out["boy/boxes.buf"] = dict(kind="as"), [(zc(bx), len(bx))]; out["boy/guides_s.buf"] = dict(kind="as"), [(zc(gs), len(gs))]; out["boy/hair.buf"] = hair(); out["boy/hair_see.buf"] = hair_see(); out["mica.buf"] = table("mica.buf", 8, 7); out["pour.buf"] = table("pour.buf", 12, 11); out["sky.rgbe"] = sky(); out["sky_face.rgbe"] = sky("sky_face.rgbe", 4096, 7, 6); out["face/shape.buf"] = shapes()
    (out["early/keys.buf"], bx), (out["early/guides.buf"], gs) = keys("early/", 306), guides("early/", 306); out["early/boxes.buf"] = dict(kind="as"), [(zc(bx), len(bx))]; out["early/guides_s.buf"] = dict(kind="as"), [(zc(gs), len(gs))]
    for f in ("daraa_slope", "hawli_slope", "serwal_slope"): out[f + ".tex"] = picture(f + ".tex", True)
    for f in ("daraa_colour", "hawli_colour", "skin_face", "skin_head"): out[f + ".tex"] = picture(f + ".tex", False)
    for f in TOP + ["boy/" + x for x in BOY] + ["live/" + x for x in LIVE] + ["face/" + x for x in FACE] + ["early/" + x for x in EARLY]:
        if f not in out: out[f] = exact(f)
    size = lambda f: sum(len(b) for b, _ in out[f][1]); order = sorted(out, key=lambda f: -size(f)); bins = []
    for f in order: print("%-26s %-5s %7.2f -> %6.2f MB" % (f, out[f][0]["kind"] + ("*" if len(out[f][0].get("go", [])) and f in ("x",) else ""), os.path.getsize(D + f) / 1e6, size(f) / 1e6)) if size(f) > 2e5 else None
    for f in order:
        for b in bins:
            if b[0] + size(f) < 32e6: b[0] += size(f); b[1].append(f); break
        else: bins.append([size(f), [f]])
    for x in os.listdir(O): os.remove(O + x) if x.startswith("film_") and x.endswith(".pack") else None
    for i, (n, fs) in enumerate(bins):
        at = 0; d = {}; body = []
        for f in fs: e = dict(out[f][0]); e["n"] = [len(b) for b, _ in out[f][1]]; e["raw"] = [r for _, r in out[f][1]]; e["at"] = [at + sum(e["n"][:j]) for j in range(len(e["n"]))]; at += sum(e["n"]); d[f] = e; body += [b for b, _ in out[f][1]]
        h = json.dumps(d, separators=(",", ":")).encode(); open(O + "film_%d.pack" % (i + 1), "wb").write(b"FPAK" + struct.pack("<I", len(h)) + h + b"".join(body)); print("film_%d.pack" % (i + 1), len(fs), "files", round(os.path.getsize(O + "film_%d.pack" % (i + 1)) / 1e6, 1), "MB")

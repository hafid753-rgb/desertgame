"""The film takouba: three real fullers, rounded point, crescent-moon marks and
seven brass stars let into the blade, cross guard, bound grip, domed pommel.
Grip centre at the origin, +Z to the tip, edges along X. Metres."""
import sys, numpy as np, bpy
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import head_bl as H
from PIL import Image, ImageDraw, ImageFilter
Z0, ZT = .058, .90
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


def half_width(z):
    t = (z - Z0) / (ZT - Z0); w = .0245 - .0048 * t; r = .0200; zc = ZT - r; return np.where(z > zc, np.sqrt(np.clip(r * r - (z - zc) ** 2, 1e-10, None)) * (w / r), w)


def blade():
    nz, nu = 420, 57; t = np.linspace(0, 1, nz); z = Z0 - .004 + (ZT - Z0 + .004) * (1 - (1 - t) ** 1.12); u = np.sin(np.linspace(-np.pi / 2, np.pi / 2, nu)) * .55 + np.linspace(-1, 1, nu) * .45; w = np.maximum(half_width(np.maximum(z, Z0)), 1e-5); rng = np.random.default_rng(4)
    nick = np.zeros(nz); [nick.__iadd__(-a * np.exp(-((z - c) / s) ** 2)) for c, a, s in zip(rng.uniform(.15, .8, 9), rng.uniform(.0002, .0007, 9), rng.uniform(.001, .003, 9))]; w2 = w + nick * (w > .01)
    Zg, U = np.meshgrid(z, u, indexing="ij"); X = U * w2[:, None]; tt = (Zg - Z0) / (ZT - Z0); th = (.0027 - .0011 * tt); body = th * (1 - np.abs(U) ** 2.2) ** .75 + .00012 * (1 - U ** 2)
    def groove(c, hw, end): return np.exp(-((X - c) / hw) ** 4) * ss(end, end - .05, tt) * ss(-.02, .02, tt)
    dep = .00105 * groove(0, .0030, .68) + .0007 * (groove(.0098, .0020, .42) + groove(-.0098, .0020, .42)); y = np.maximum(body - dep * np.minimum(1, body / .0012), .00006); V, F, UV = [], [], []
    for sg in (1, -1): V.append(np.stack([X, sg * y, Zg], -1).reshape(-1, 3))
    n = nz * nu; ids = np.arange(n).reshape(nz, nu); a, b, c, d = ids[:-1, :-1].ravel(), ids[:-1, 1:].ravel(), ids[1:, 1:].ravel(), ids[1:, :-1].ravel(); F = np.concatenate([np.stack([d, c, b, a], 1), np.stack([a, b, c, d], 1) + n]); uv = np.stack([U.ravel() * .5 + .5, tt.ravel()], 1); uv = np.concatenate([uv, uv]); return np.concatenate(V), F, uv


def lathe(prof, n, sx=1., sy=1., bump=None):
    """prof: (r, z) list; superellipse section sx, sy"""
    a = np.arange(n) / n * 2 * np.pi; P = []
    for r, z in prof: rr = r * (1 + (bump(a, z) if bump else 0)); P.append(np.stack([rr * np.cos(a) * sx, rr * np.sin(a) * sy, np.full(n, z)], 1))
    m = len(prof); V = np.concatenate(P); ids = np.arange(m * n).reshape(m, n); j = np.roll(ids, -1, 1); F = np.stack([ids[:-1], j[:-1], j[1:], ids[1:]], -1).reshape(-1, 4); F = [tuple(map(int, f)) for f in F] + [tuple(int(i) for i in ids[0][::-1]), tuple(int(i) for i in ids[-1])]; return V, F


def marks(path, W=512, HH=9000):
    """R: engraving depth, G: brass inlay"""
    e, g = Image.new("L", (W, HH), 0), Image.new("L", (W, HH), 0); de, dg = ImageDraw.Draw(e), ImageDraw.Draw(g); mm = HH / ((ZT - Z0) * 1000); px = W / 49.
    def pt(x, z): return (W / 2 + x * px, z * mm)
    for z, s in ((34, 1), (52, -1)):                                                          # paired crescent moons
        for k in range(1): c = pt(0, z); r = 5.6; de.ellipse([c[0] - r * px, c[1] - r * mm, c[0] + r * px, c[1] + r * mm], outline=0, fill=255); c2 = pt(0, z + s * 2.7); r2 = 4.6; de.ellipse([c2[0] - r2 * px, c2[1] - r2 * mm, c2[0] + r2 * px, c2[1] + r2 * mm], fill=0)
    dip = [(2.4, 92), (-1.6, 112), (.8, 134), (-.6, 158), (-3.0, 184), (2.6, 196), (3.2, 170)]
    for x, z in dip: c = pt(x, z); r = 1.55; dg.ellipse([c[0] - r * px, c[1] - r * mm, c[0] + r * px, c[1] + r * mm], fill=255); de.ellipse([c[0] - 2 * px, c[1] - 2 * mm, c[0] + 2 * px, c[1] + 2 * mm], outline=200, width=3)
    b = Image.new("L", (W, HH), 0); Image.merge("RGB", (e.filter(ImageFilter.GaussianBlur(2)), g.filter(ImageFilter.GaussianBlur(1.2)), b)).transpose(Image.FLIP_TOP_BOTTOM).save(path)


def steel(path):
    t = H.NT("steel"); im = t.t.nodes.new("ShaderNodeTexImage"); im.image = bpy.data.images.load(path); im.image.colorspace_settings.name = "Non-Color"; im.extension = "EXTEND"; s = t.n("SeparateColor"); t.t.links.new(im.outputs[0], s.inputs[0]); tc = t.n("TexCoord"); mp = t.n("Mapping"); mp.inputs["Scale"].default_value = (900, 900, 16); t.t.links.new(tc.outputs["Object"], mp.inputs[0]); n1 = t.n("TexNoise", {"Scale": 1., "Detail": 3.}); t.t.links.new(mp.outputs[0], n1.inputs["Vector"]); n2 = t.n("TexNoise", {"Scale": 38., "Detail": 6., "Roughness": .62}); t.t.links.new(tc.outputs["Object"], n2.inputs["Vector"])
    pat = t.ramp(n2.outputs[0], [(.40, (0, 0, 0)), (.72, (1, 1, 1))]); pat = pat if not hasattr(pat, "outputs") else pat.outputs[0]; base = t.mixc(pat, (.56, .57, .58, 1), (.45, .445, .44, 1)); base = t.mixc(s.outputs[0], base, (.16, .15, .14, 1)); base = t.mixc(s.outputs[1], base, (.80, .55, .22, 1)); r = t.math("ADD", t.math("MULTIPLY", n1.outputs[0], .16), t.math("MULTIPLY", n2.outputs[0], .16)); r = t.math("ADD", r, .10)
    bp = t.n("Bump", {"Strength": .5, "Distance": .0004}); t.set(bp.inputs["Height"], t.math("SUBTRACT", t.math("MULTIPLY", s.outputs[1], .6), s.outputs[0])); bs = t.n("BsdfPrincipled", {"Metallic": 1.}); t.set(bs.inputs["Base Color"], base); t.set(bs.inputs["Roughness"], r); t.t.links.new(bp.outputs[0], bs.inputs["Normal"]); return t.surf(bs.outputs[0])


def brass():
    t = H.NT("brass"); n = t.n("TexNoise", {"Scale": 160., "Detail": 5.}); tc = t.n("TexCoord"); t.t.links.new(tc.outputs["Object"], n.inputs["Vector"]); c = t.mixc(n.outputs[0], (.62, .40, .15, 1), (.36, .21, .075, 1)); bs = t.n("BsdfPrincipled", {"Metallic": 1.}); t.set(bs.inputs["Base Color"], c); t.set(bs.inputs["Roughness"], t.math("ADD", t.math("MULTIPLY", n.outputs[0], .3), .13)); wv = t.n("TexWave", {"Scale": 170., "Distortion": 1.5, "Detail": 2.}); t.t.links.new(tc.outputs["Object"], wv.inputs["Vector"]); bp = t.n("Bump", {"Strength": .16, "Distance": .0006}); t.t.links.new(wv.outputs[0], bp.inputs["Height"]); t.t.links.new(bp.outputs[0], bs.inputs["Normal"]); return t.surf(bs.outputs[0])


def build():
    root = bpy.data.objects.new("TAKOUBA", None); bpy.context.scene.collection.objects.link(root); path = H.ROOT + "/cache/blade_marks.png"; marks(path); V, F, uv = blade(); loop_uv = uv[F.ravel()]; b = H.new_mesh("blade", V, [tuple(map(int, f)) for f in F], [steel(path)], uv=loop_uv); br = brass(); parts = [b]
    # guard: a short broad cross, the ends a little flared and stepped
    xs = np.array([-.0440, -.0425, -.0360, -.0345, -.0120, .0120, .0345, .0360, .0425, .0440]); hz = np.array([.0095, .0118, .0118, .0082, .0100, .0100, .0082, .0118, .0118, .0095]); hy = np.array([.0062, .0082, .0082, .0066, .0098, .0098, .0066, .0082, .0082, .0062]); c = .0515; n = 28; a = np.arange(n) / n * 2 * np.pi; e = lambda q: np.sign(q) * np.abs(q) ** .42; P = np.concatenate([np.stack([np.full(n, x), e(np.cos(a)) * y, c + e(np.sin(a)) * z], 1) for x, y, z in zip(xs, hy, hz)]); ids = np.arange(len(xs) * n).reshape(-1, n); j = np.roll(ids, -1, 1); Fg = [tuple(map(int, f)) for f in np.stack([ids[:-1], j[:-1], j[1:], ids[1:]], -1).reshape(-1, 4)] + [tuple(int(i) for i in ids[0][::-1]), tuple(int(i) for i in ids[-1])]; g = H.new_mesh("guard", P, Fg, [br]); parts.append(g)
    # grip: dark leather cord over wood, three brass bands
    zz = np.linspace(-.054, .042, 220); cord = lambda q: .0009 * np.abs(np.sin(q * np.pi / .0046)); prof = [(.0118 + .0012 * np.sin((q + .054) / .096 * np.pi) + cord(q), q) for q in zz]; V, F2 = lathe(prof, 48, 1.12, .92); lt = H.NT("leather"); n1 = lt.n("TexNoise", {"Scale": 420., "Detail": 4.}); tc = lt.n("TexCoord"); lt.t.links.new(tc.outputs["Object"], n1.inputs["Vector"]); bs = lt.n("BsdfPrincipled", {"Roughness": .52, "Specular IOR Level": .4}); lt.set(bs.inputs["Base Color"], lt.mixc(n1.outputs[0], (.050, .020, .012, 1), (.020, .009, .007, 1))); bp = lt.n("Bump", {"Strength": .4, "Distance": .0005}); lt.t.links.new(n1.outputs[0], bp.inputs["Height"]); lt.t.links.new(bp.outputs[0], bs.inputs["Normal"]); parts.append(H.new_mesh("grip", V, F2, [lt.surf(bs.outputs[0])]))
    for z in (-.0475, -.006, .0360): q = np.linspace(-1, 1, 9); V, F2 = lathe([(.0131 + .0013 * np.sqrt(max(0, 1 - k * k)) + .0008 * np.sin((z + .054) / .096 * np.pi), z + k * .0030) for k in q], 48, 1.12, .92); parts.append(H.new_mesh("band", V, F2, [br]))
    # pommel: neck, stepped plate, flattened dome, button
    pr = [(.0095, -.050), (.0115, -.0545), (.0195, -.0565), (.0212, -.0585), (.0212, -.0610), (.0190, -.0622), (.0205, -.0650), (.0222, -.0695), (.0218, -.0750), (.0190, -.0800), (.0145, -.0835), (.0085, -.0856), (.0070, -.0866), (.0072, -.0888), (.0062, -.0908), (.0030, -.0920), (.0004, -.0922)][::-1]
    d = np.array(pr); s = np.r_[0, np.cumsum(np.hypot(*np.diff(d, axis=0).T))]; q = np.linspace(0, s[-1], 90); V, F2 = lathe([(np.interp(k, s, d[:, 0]), np.interp(k, s, d[:, 1])) for k in q], 64, 1.0, .72, bump=lambda a, z: .018 * np.cos(a * 12) * np.exp(-((z + .0715) / .006) ** 2)); parts.append(H.new_mesh("pommel", V, F2, [br]))
    for o in parts: o.parent = root
    return root, parts

"""What he wears on his skin, read off the owner's reference: a pearl film
(cheekbones, under the eyes, lids, bridge and sides of the nose, brow tails),
and over it a few stars, laid out as they stand in the sky."""
import numpy as np
import kidgeo as K
from kidgeo import ss, unit
from starmap import SETS


def zones(p, kid):
    """p (n,3) rest cm -> film 0..1, complement tint 0..1, glitter density 0..1"""
    x, y = np.abs(p[:, 0]), p[:, 1]; ex, ey = kid.eyeL[0], kid.eyeL[1]; fr = ss(4.0, 6.0, p[:, 2]); G = lambda cx, cy, rx, ry, k=1.: np.exp(-((((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2) ** k)); L = kid.lm
    ell = ((x - ex) / 1.42) ** 2 + ((y - ey) / .62) ** 2; out = ss(.92, 1.10, ell); ring = np.exp(-((ell - 1.35) / .55) ** 2)
    cheek = np.maximum(G(ex + 1.05, ey - 2.10, 1.05, 1.30, 1.1), .62 * G(ex + .60, ey - 2.45, 1.75, 1.40, 1.35)); tr = G(ex - .55, ey - 1.25, .95, .55); lid = ring * ss(-.5, .2, y - ey) * .95 + ring * ss(.4, -.2, y - ey) * .75; bt = G(ex + 1.75, ey + 2.05, 1.15, .62); br = np.exp(-(x / .34) ** 2) * ss(ey - 3.0, ey - 1.7, y) * ss(ey + 1.9, ey + .8, y); ns = np.exp(-((x - 1.02) / .26) ** 2) * ss(ey - 2.9, ey - 2.0, y) * ss(ey + .4, ey - .5, y); cup = np.exp(-((x - .42) / .22) ** 2 - ((y - L[51][1] - .10) / .14) ** 2)
    fold = 1 - .85 * G(1.75, ey - 3.05, .55, .75); film = fold * np.clip(np.maximum.reduce([cheek, .85 * tr, lid, .22 * bt, .80 * br, .60 * ns, .30 * cup]), 0, 1) * out * fr; film = np.clip(film - .035, 0, 1) / .965
    comp = np.clip(G(ex, ey + .1, 2.5, 1.8) + .5 * np.exp(-(x / 1.0) ** 2) * ss(ey - 3., ey, y) * ss(ey + 2, ey + .5, y), 0, 1) * out * fr * (1 - .85 * cheek)
    band = G(ex + .40, ey - 1.95, 2.15, 1.50, 1.4); bridge = np.exp(-((y - ey + .25) / .62) ** 2) * ss(1.9, .8, x) * .55; tail = G(ex + 1.35, ey + 2.05, 1.45, .62) * .75; far = .035 * ss(ey - 5.6, ey - 3.5, y) * ss(ey + 5.2, ey + 3.2, y) * ss(6.4, 5.4, x)
    dens = np.clip(np.maximum.reduce([band, bridge, tail]) + far, 0, 1) * ss(1.02, 1.18, ell) * fr * ss(6.6, 5.6, x); return film, comp, dens


class Film:
    """a clear coat laid just over the skin. It has its own lamps, so it is
    dark until one of them catches it."""
    W = (.085, .034, .040)                                                     # satin haze, hot streak, mica shimmer

    def __init__(s, head, amount, maps):
        import head_bl as H
        s.H, s.h = H, head; k = head.k; F = k.Ff; sel = np.where(amount[F].max(1) > .001)[0]; s.used = np.unique(F[sel]); rm = np.full(len(k.R0), -1); rm[s.used] = np.arange(len(s.used)); tag = lambda n: s.mat(n, maps); s.o = H.new_mesh("film", H.B(k.R0[s.used]), [tuple(int(i) for i in f) for f in rm[F[sel]]], [tag("face"), tag("head")], k.mif[sel], k.uvf[sel].reshape(-1, 2)); s.o.parent = head.root; H.fattr(s.o.data, "film", amount[s.used]); s.o.visible_shadow = False; from scipy.sparse import coo_matrix, diags; f = rm[F[sel]]; a = np.concatenate([f[:, i] for i in range(4)] + [f[:, (i + 1) % 4] for i in range(4)]); b = np.concatenate([f[:, (i + 1) % 4] for i in range(4)] + [f[:, i] for i in range(4)]); n = len(s.used); A = coo_matrix((np.ones(len(a)), (a, b)), (n, n)).tocsr(); A.data[:] = 1; s.avg = diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1)) @ A

    def mat(s, tag, maps):
        H = s.H; t = H.NT("film_" + tag); uv = t.n("UVMap", uv_map="uv").outputs[0]; he = t.img((maps or H.ROOT + "/cache/skin") + "/%s_height.png" % tag, "Non-Color", vec=uv); A, Bc, Kf = t.n("RGB"), t.n("RGB"), t.n("Value"); A.name, Bc.name, Kf.name = "FILM_A", "FILM_B", "FILM_K"; Kf.outputs[0].default_value = 1.; fk = t.math("MULTIPLY", t.attr("film"), Kf.outputs[0])
        ns = t.n("TexNoise", {"Scale": 14., "Detail": 2.}); t.set(ns.inputs["Vector"], uv); hue = t.ramp(ns.outputs[0], [(.36, (0, 0, 0)), (.64, (1, 1, 1))]); ca = t.mixc(t.math("MULTIPLY", hue, .40), A.outputs[0], Bc.outputs[0]); vt = t.t.nodes.new("ShaderNodeVectorTransform"); vt.vector_type = "NORMAL"; vt.convert_from = "OBJECT"; vt.convert_to = "WORLD"; t.set(vt.inputs["Vector"], t.attr("nrm", "Vector")); g0 = t.n("VectorMath", operation="NORMALIZE"); t.set(g0.inputs[0], vt.outputs["Vector"]); vo = t.n("TexVoronoi", {"Scale": 1500.}, voronoi_dimensions="2D"); t.set(vo.inputs["Vector"], uv)
        sb = t.n("VectorMath", operation="SUBTRACT"); t.set(sb.inputs[0], vo.outputs["Color"]); sb.inputs[1].default_value = (.5, .5, .5); sc = t.n("VectorMath", operation="SCALE"); t.set(sc.inputs[0], sb.outputs[0]); sc.inputs["Scale"].default_value = 1.05; ad = t.n("VectorMath", operation="ADD"); t.set(ad.inputs[0], g0.outputs[0]); t.set(ad.inputs[1], sc.outputs[0]); nz = t.n("VectorMath", operation="NORMALIZE"); t.set(nz.inputs[0], ad.outputs[0]); bp = t.n("Bump", {"Height": he, "Distance": .0004, "Strength": .14, "Normal": g0.outputs[0]}).outputs[0]
        lobes = (t.n("BsdfAnisotropic", {"Color": ca, "Roughness": .37, "Normal": bp}), t.n("BsdfAnisotropic", {"Color": Bc.outputs[0], "Roughness": .19, "Normal": bp}), t.n("BsdfAnisotropic", {"Color": ca, "Roughness": .17, "Normal": nz.outputs[0]})); bk = t.n("BsdfTransparent", {"Color": (0, 0, 0, 1)}); out = t.n("BsdfTransparent").outputs[0]
        for l, k in zip(lobes, s.W): z = t.mixs(t.math("MULTIPLY", fk, k), bk.outputs[0], l.outputs[0]); a = t.n("AddShader"); t.t.links.new(out, a.inputs[0]); t.t.links.new(z, a.inputs[1]); out = a.outputs[0]
        return t.surf(out)

    def update(s):
        """the sheen follows the broad form of the face, not every little fold"""
        n = s.h.vn[s.used]; V = s.h.V[s.used] + .0028 * n
        for _ in range(45): n = .4 * n + .6 * (s.avg @ n)
        s.H.set_verts(s.o, s.H.B(V)); s.H.fattr(s.o.data, "nrm", s.H.dirB(unit(n)), typ="FLOAT_VECTOR")

    def tint(s, A, B, k=1.):
        for m in s.o.data.materials: n = m.node_tree.nodes; n["FILM_A"].outputs[0].default_value = (*A, 1); n["FILM_B"].outputs[0].default_value = (*B, 1); n["FILM_K"].outputs[0].default_value = k


class StarMap:
    """The sky he carries just under his skin: pinpricks of hard light, each a
    crisp white point a fraction of a millimetre across, so close under the
    surface that only a hairline of warm glow is left round it (red travels
    farthest in skin). The stars of the figures are twice the size of the rest.
    A light passing over wakes them; then they sink back to an ember."""
    RING = np.array([.30, .60, .80, .95, 1.10, 1.30, 1.65, 2.2, 3.2, 4.6, 6.5]); SEG = 28                         # in radii of the point

    def __init__(s, head):
        import head_bl as H, starmap
        from mathutils.bvhtree import BVHTree
        s.H, s.h = H, head; k = head.k; c = starmap.on_face(k); t, w = hit(k, c["xy"]); m = t >= 0; assert m[c["i"] >= 0].all(); s.t, s.w = t[m], w[m]; s.c = c = {q: v[m] for q, v in c.items()}; s.n = n = len(c["d"]); s.big = c["i"] >= 0; rng = np.random.default_rng(12); print("stars under his skin:", n, "of which", int(s.big.sum()), "named", flush=True)
        s.ph = rng.uniform(0, 6.28, n); s.rnd = rng.random(n); depth = s.a = np.where(s.big, .0085 + .0300 * c["d"] / .85, .0070 + .0300 * c["d"] / .85); p, tx, ty, nn = k.frame(k.R0, s.t, s.w, k.vn); a = np.arange(s.SEG) * 2 * np.pi / s.SEG; R_ = depth[:, None] * s.RING[None]
        loc = np.concatenate([np.zeros((n, 1, 2)), (R_[:, :, None, None] * np.stack([np.cos(a), np.sin(a)], 1)[None, None]).reshape(n, -1, 2)], 1); q = p[:, None] + tx[:, None] * loc[..., :1] + ty[:, None] * loc[..., 1:]; nv = loc.shape[1]; q = q.reshape(-1, 3); s.own = np.repeat(np.arange(n), nv)
        near = K.cKDTree(p).query(k.cen, distance_upper_bound=1.1)[0] < 1.1; ix = np.where(near & (k.tn[:, 2] > -.2))[0]; tr = BVHTree.FromPolygons(k.R0.tolist(), k.T[ix].tolist()); f = np.empty(len(q), int); P = np.empty_like(q)
        for i, x in enumerate(q.tolist()): lo, _, j, _ = tr.find_nearest(x); f[i] = ix[j]; P[i] = lo
        A, Bb, Cc = (k.R0[k.T[f, i]] for i in range(3)); e0, e1, e2 = Bb - A, Cc - A, P - A; d = lambda u, v: np.einsum("ij,ij->i", u, v); den = d(e0, e0) * d(e1, e1) - d(e0, e1) ** 2; v_ = (d(e1, e1) * d(e2, e0) - d(e0, e1) * d(e2, e1)) / den; w_ = (d(e0, e0) * d(e2, e1) - d(e0, e1) * d(e2, e0)) / den; s.f, s.b = f, np.stack([1 - v_ - w_, v_, w_], 1); r = np.linalg.norm(P - p[s.own], axis=1); s.lift = .0045 + .018 * r
        nF = len(k.Ff); fi, half = f % nF, f // nF; cor = np.where(half[:, None] == 0, np.array([[0, 1, 2]]), np.array([[0, 2, 3]])); uv = np.einsum("nk,nkj->nj", s.b, k.uvf[fi[:, None], cor]); S = s.SEG; F = []
        for o in range(n):
            z = o * nv; F += [(z, z + 1 + j, z + 1 + (j + 1) % S) for j in range(S)]
            for g in range(len(s.RING) - 1): F += [(z + 1 + g * S + j, z + 1 + (g + 1) * S + j, z + 1 + (g + 1) * S + (j + 1) % S, z + 1 + g * S + (j + 1) % S) for j in range(S)]
        s.o = H.new_mesh("stars", np.zeros((len(q), 3)), F, [star_mat("star")], uv=np.concatenate([uv[list(x)] for x in F]), smooth=False); s.o.parent = head.root; H.fattr(s.o.data, "r", r); H.fattr(s.o.data, "dep", depth[s.own]); H.fattr(s.o.data, "rim", (6.5 * depth)[s.own])
        for a_ in ("visible_diffuse", "visible_glossy", "visible_transmission", "visible_shadow", "visible_volume_scatter"): setattr(s.o, a_, False)
        bv = np.clip(c["bv"], -.2, 1.6)[:, None]; s.tint = 1 + (bv - .4) * np.array([.14, .0, -.18]); s.rad = np.zeros((n, 3))

    def update(s, lamps=(), eye=(0, 0, 60.), glow=0., gain=1., t=0., expo=None, px=70.):
        """lamps: [(direction in head space, rgb W/m2, spread rad)], eye: camera in head space (cm), glow: ember 0..1, px: pixels to a centimetre of him (a point never gets thinner than the picture can hold)"""
        from mathutils.bvhtree import BVHTree
        k = s.h.k; H = s.H; V, vn = s.h.V, s.h.vn; p, tx, ty, n = k.frame(V, s.t, s.w, vn); v = unit(np.asarray(eye, float) - p); L = np.zeros((s.n, 3)); face = None
        for d, rgb, sp in lamps:
            d = unit(np.asarray(d, float)); e = np.asarray(rgb, float)
            if e.max() < 1e-3: continue
            if face is None: face = BVHTree.FromPolygons(s.h.Vc[:11248].tolist(), [tuple(int(i) for i in f if i >= 0) for f in k.F[(k.F.max(1) < 11248)]])
            h = unit(d + v); a = np.arccos(np.clip(np.einsum("ij,ij->i", h, n), -1, 1)); f = (.35 + .65 * np.exp(-.5 * (a / .62) ** 2)) * ss(-.05, .35, n @ d); sh = np.array([1. if f[i] < 1e-3 or face.ray_cast((p[i] + n[i] * .12).tolist(), d.tolist(), 30.)[0] is None else .0 for i in range(s.n)]); L += (f * sh)[:, None] * (.35 * e + .65 * e.max())
        lum = L.max(1, keepdims=True); L = L / np.maximum(lum, 1e-6) * (lum / (1 + .28 * lum)); tw = 1 + np.where(s.big, .13, .30) * np.sin(s.ph + t * (5 + 6 * s.rnd)); L = L * np.where(s.big, 1.25, 1.05)[:, None] * tw[:, None] * s.tint; g = np.where(s.big, 1., .45) * (.76 + .42 * s.rnd) * (1 + .14 * np.sin(s.ph + t * 1.7)); s.p, s.nrm, s.lit, s.emb = p, n, L * np.array([.94, 1., 1.16]), g[:, None] * np.array([.86, 1., 1.24]) * s.tint; s.rad = L = s.lit * gain + s.emb * glow
        q = np.einsum("nk,nkj->nj", s.b, V[k.T[s.f]]); nq = unit(np.einsum("nk,nkj->nj", s.b, vn[k.T[s.f]])); H.set_verts(s.o, H.B(q + nq * s.lift[:, None])); me = s.o.data; H.fattr(me, "dep", np.minimum(np.hypot(s.a, .62 / px), 1.6 * s.a)[s.own]); A = me.attributes.get("rad") or me.attributes.new("rad", "FLOAT_COLOR", "POINT"); A.data.foreach_set("color", np.concatenate([L[s.own], np.ones((len(s.own), 1))], 1).astype(np.float32).ravel()); me.update()


def hit(k, XY):
    """the frontmost skin at (x, y)"""
    A = k.R0[k.T]; ax, ay = A[:, :, 0], A[:, :, 1]; T, W = [], []; v0x, v0y, v1x, v1y = ax[:, 1] - ax[:, 0], ay[:, 1] - ay[:, 0], ax[:, 2] - ax[:, 0], ay[:, 2] - ay[:, 0]; den = v0x * v1y - v1x * v0y; den = np.where(np.abs(den) < 1e-9, 1e-9, den)
    for x, y in XY:
        qx, qy = x - ax[:, 0], y - ay[:, 0]; u = (qx * v1y - v1x * qy) / den; v = (v0x * qy - qx * v0y) / den; m = np.where((u >= -1e-4) & (v >= -1e-4) & (u + v <= 1.0001))[0]
        if not len(m): T.append(-1); W.append([0, 0, 0]); continue
        z = A[m, 0, 2] + u[m] * (A[m, 1, 2] - A[m, 0, 2]) + v[m] * (A[m, 2, 2] - A[m, 0, 2]); i = m[np.argmax(z)]; T.append(i); W.append([1 - u[i] - v[i], u[i], v[i]])
    return np.array(T), np.array(W)


def star_mat(name, warm=(.200, .092, .046), p=(2.6, 3.3, 3.9)):
    """a point of light with a clean edge, and the little that the skin over it spreads: buried-source falloff, red widest"""
    import head_bl as H
    t = H.NT(name); r, d = t.attr("r"), t.attr("dep"); uv = t.n("UVMap", uv_map="uv").outputs[0]; x = t.math("DIVIDE", r, d); rho = t.math("SQRT", t.math("ADD", t.math("MULTIPLY", x, x), .81)); core = t.n("MapRange", {"Value": x, "From Min": 1.16, "From Max": .74, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0]; ch = []
    al = t.n("RGBToBW"); t.set(al.inputs[0], t.img(H.ROOT + "/cache/skin/face_albedo.png", vec=uv)); he = t.img(H.ROOT + "/cache/skin/face_height.png", "Non-Color", vec=uv)
    pig = t.math("MULTIPLY", t.math("POWER", t.math("DIVIDE", al.outputs[0], .118), .55), t.math("ADD", 1., t.math("MULTIPLY", t.math("SUBTRACT", he, .576), 5.0)), clamp=False); pig = t.math("MINIMUM", t.math("MAXIMUM", pig, .45), 1.55)          # the skin's own pigment and pores lie over the glow, not over the point
    edge = t.n("MapRange", {"Value": t.math("DIVIDE", r, t.attr("rim")), "From Min": .55, "From Max": .98, "To Min": 1., "To Max": 0.}, interpolation_type="SMOOTHSTEP").outputs[0]
    for w, pw in zip(warm, p): ch.append(t.math("ADD", core, t.math("MULTIPLY", t.math("MULTIPLY", t.math("POWER", t.math("DIVIDE", .9, rho), pw), w), t.math("MULTIPLY", pig, edge)), clamp=False))
    cc = t.n("CombineColor"); [t.set(cc.inputs[i], q) for i, q in enumerate(ch)]
    em = t.n("Emission"); at = t.t.nodes.new("ShaderNodeAttribute"); at.attribute_name = "rad"; t.set(em.inputs[0], t.mixc(1., at.outputs["Color"], cc.outputs[0], "MULTIPLY")); em.inputs[1].default_value = 1.; a = t.n("AddShader"); t.t.links.new(t.n("BsdfTransparent").outputs[0], a.inputs[0]); t.t.links.new(em.outputs[0], a.inputs[1]); t.m.cycles.emission_sampling = "NONE"; return t.surf(a.outputs[0])

"""The boy's head in Blender, driven per frame from numpy (kidgeo)."""
import bpy, math, numpy as np
from mathutils import Matrix, Vector
import kidgeo as K
from kidgeo import ss, unit

CM = .01
SSS = "RANDOM_WALK_SKIN"
ROOT = __file__.rsplit("/", 2)[0]
LOWER = .075                                                                        # cm the lower lids are let down


def B(p):
    """kid cm (x, y up, z front) -> Blender metres (x, -z, y)"""
    p = np.asarray(p, float); return np.stack([p[..., 0], -p[..., 2], p[..., 1]], -1) * CM


# ------------------------------------------------------------ node helpers
class NT:
    def __init__(s, name, kind="mat"):
        s.m = bpy.data.materials.new(name); s.m.use_nodes = True; s.t = s.m.node_tree; s.t.nodes.clear()
        s.out = s.t.nodes.new("ShaderNodeOutputMaterial")

    def n(s, typ, inp=None, **kw):
        x = s.t.nodes.new("ShaderNode" + typ)
        for k, v in kw.items(): setattr(x, k, v)
        for k, v in (inp or {}).items(): s.set(x.inputs[k], v)
        return x

    def set(s, sock, v):
        if isinstance(v, bpy.types.NodeSocket): s.t.links.new(v, sock)
        elif isinstance(v, bpy.types.Node): s.t.links.new(v.outputs[0], sock)
        else: sock.default_value = v

    def math(s, op, a, b=0., c=0., clamp=False):
        x = s.t.nodes.new("ShaderNodeMath"); x.operation = op; x.use_clamp = clamp
        for i, v in enumerate((a, b, c)): s.set(x.inputs[i], v)
        return x.outputs[0]

    def vmath(s, op, a, b=(0, 0, 0)):
        x = s.t.nodes.new("ShaderNodeVectorMath"); x.operation = op; s.set(x.inputs[0], a); s.set(x.inputs[1], b)
        return x.outputs["Value"] if op in ("DOT_PRODUCT", "LENGTH", "DISTANCE") else x.outputs[0]

    def mixc(s, f, a, b, mode="MIX"):
        x = s.t.nodes.new("ShaderNodeMix"); x.data_type = "RGBA"; x.blend_type = mode; s.set(x.inputs[0], f); s.set(x.inputs[6], a); s.set(x.inputs[7], b); return x.outputs[2]

    def mixs(s, f, a, b):
        x = s.t.nodes.new("ShaderNodeMixShader"); s.set(x.inputs[0], f); s.t.links.new(a, x.inputs[1]); s.t.links.new(b, x.inputs[2]); return x.outputs[0]

    def img(s, path, cs="sRGB", ext="EXTEND", vec=None, interp="Linear"):
        x = s.t.nodes.new("ShaderNodeTexImage"); x.image = bpy.data.images.load(path, check_existing=True); x.image.colorspace_settings.name = cs
        x.extension = ext; x.interpolation = interp
        if vec is not None: s.set(x.inputs[0], vec)
        return x.outputs[0]

    def ramp(s, f, stops, interp="LINEAR"):
        x = s.t.nodes.new("ShaderNodeValToRGB"); s.set(x.inputs[0], f); r = x.color_ramp; r.interpolation = interp
        while len(r.elements) > 1: r.elements.remove(r.elements[-1])
        for i, (p, c) in enumerate(stops):
            e = r.elements[0] if i == 0 else r.elements.new(p); e.position = p; e.color = (*c, 1) if len(c) == 3 else c
        return x.outputs[0]

    def attr(s, name, out="Fac", typ="GEOMETRY"):
        x = s.t.nodes.new("ShaderNodeAttribute"); x.attribute_name = name; x.attribute_type = typ; return x.outputs[out]

    def surf(s, sh): s.t.links.new(sh, s.out.inputs["Surface"]); return s.m


def skin_mat(tag, maps=None):
    """melanin-rich skin: painted albedo, random-walk SSS, pores as bump, an oily second lobe"""
    maps = maps or ROOT + "/cache/skin"; t = NT("skin_" + tag); uv = t.n("UVMap", uv_map="uv").outputs[0]
    al = t.img(maps + "/%s_albedo.png" % tag, vec=uv); ro = t.img(maps + "/%s_rough.png" % tag, "Non-Color", vec=uv); he = t.img(maps + "/%s_height.png" % tag, "Non-Color", vec=uv)
    li = t.img(maps + "/%s_lips.png" % tag, "Non-Color", vec=uv); flush = t.attr("flush"); wet = t.attr("wet")
    al = t.mixc(t.math("MULTIPLY", flush, 1.), al, t.mixc(1., al, (1.10, .72, .72, 1), "MULTIPLY")); al = t.mixc(t.math("MULTIPLY", t.attr("comp"), .60), al, t.mixc(1., al, (.90, 1.03, .78, 1), "MULTIPLY"))
    def spots(scale, lo, hi, seed):                                              # freckles: here and there a cell carries one, each its own size
        m = t.n("Mapping"); t.set(m.inputs[0], uv); m.inputs["Location"].default_value = (seed, seed * .7, 0); w = t.n("TexNoise", {"Scale": scale * 2.2, "Detail": 2.}); t.set(w.inputs["Vector"], uv); q = t.vmath("ADD", m.outputs[0], t.vmath("SCALE", w.outputs["Color"], (0, 0, 0))); q.node.inputs[1].links[0].from_node.inputs["Scale"].default_value = .55 / scale; v = t.n("TexVoronoi", {"Scale": scale, "Randomness": .9}, voronoi_dimensions="2D"); t.set(v.inputs["Vector"], q); c = t.n("SeparateColor"); t.set(c.inputs[0], v.outputs["Color"]); r = t.math("MULTIPLY", t.math("SUBTRACT", c.outputs[0], 1 - hi), lo / hi)
        return t.math("MULTIPLY", t.n("MapRange", {"Value": t.math("SUBTRACT", v.outputs["Distance"], r), "From Min": .035, "From Max": -.05, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0], t.math("GREATER_THAN", r, 0.))
    cav = t.math("MINIMUM", t.math("MAXIMUM", t.math("ADD", 1., t.math("MULTIPLY", t.math("SUBTRACT", he, .5756), 2.3)), .80), 1.10); mo = t.n("TexNoise", {"Scale": 38., "Detail": 5., "Roughness": .62}); t.set(mo.inputs["Vector"], uv); mo2 = t.n("TexNoise", {"Scale": 13., "Detail": 3.}); t.set(mo2.inputs["Vector"], t.vmath("ADD", uv, (3.1, 1.7, 0)))
    al = t.mixc(t.n("MapRange", {"Value": mo.outputs[0], "From Min": .42, "From Max": .74, "To Min": 0., "To Max": .15}).outputs[0], al, t.mixc(1., al, (.74, .66, .60, 1), "MULTIPLY")); al = t.mixc(t.n("MapRange", {"Value": mo2.outputs[0], "From Min": .46, "From Max": .76, "To Min": 0., "To Max": .28}).outputs[0], al, t.mixc(1., al, (1.06, .84, .82, 1), "MULTIPLY"))
    if tag == "face": al = t.mixc(t.math("MULTIPLY", t.math("MAXIMUM", spots(104., .30, .20, 1.3), spots(170., .30, .22, 4.1)), .13), al, t.mixc(1., al, (.52, .40, .33, 1), "MULTIPLY"))
    al = t.mixc(1., al, t.n("CombineColor", {0: cav, 1: cav, 2: cav}).outputs[0], "MULTIPLY"); hs = t.n("HueSaturation", {"Saturation": .90, "Value": 1.02}); t.set(hs.inputs["Color"], al); al = hs.outputs[0]
    bmp = t.n("Bump", {"Height": he, "Distance": .0004, "Strength": .95}).outputs[0]
    mg = t.attr("margin"); un = t.attr("under"); al = t.mixc(t.math("MULTIPLY", mg, .55), al, (.150, .058, .040, 1)); ct = t.attr("canth"); al = t.mixc(t.math("MULTIPLY", ct, .82), al, (.235, .062, .044, 1)); al = t.mixc(t.math("MULTIPLY", t.attr("lashline"), .95), al, (.0085, .0055, .0050, 1)); mt = t.attr("matte"); rough = t.math("SUBTRACT", t.math("ADD", ro, t.math("ADD", t.math("MULTIPLY", un, .10), t.math("MULTIPLY", mt, .13))), t.math("ADD", t.math("MULTIPLY", wet, .16), t.math("MULTIPLY", mg, .20)))
    p = t.n("BsdfPrincipled", {"Base Color": al, "Roughness": rough, "Normal": bmp, "IOR": 1.42, "Specular IOR Level": .46, "Subsurface Weight": 1.,
                               "Subsurface Radius": (1., .36, .20), "Subsurface Scale": .0030, "Subsurface IOR": 1.4, "Subsurface Anisotropy": .75,
                               "Coat Roughness": .24, "Coat IOR": 1.44, "Coat Normal": bmp}, subsurface_method=SSS)
    t.set(p.inputs["Specular IOR Level"], t.math("MULTIPLY", .46, t.math("SUBTRACT", 1., t.math("MAXIMUM", t.math("MULTIPLY", t.math("MAXIMUM", ct, t.attr("lashline")), .62), t.math("MULTIPLY", mt, .72))))); t.set(p.inputs["Coat Weight"], t.math("ADD", t.math("ADD", t.math("MULTIPLY", .07, t.math("SUBTRACT", 1., t.math("MULTIPLY", mt, .85))), t.math("MULTIPLY", li, .07)), t.math("ADD", t.math("MULTIPLY", wet, .5), t.math("MULTIPLY", mg, .35))))
    return t.surf(p.outputs[0])


def flesh_mat():
    """the little pink cushion in the inner corner"""
    t = NT("caruncle"); o = t.n("TexCoord").outputs["Object"]; n = t.n("TexNoise", {"Scale": 3.2, "Detail": 3.}); t.set(n.inputs["Vector"], o); b = t.n("Bump", {"Height": n.outputs[0], "Distance": .0006, "Strength": .8}).outputs[0]; c = t.mixc(n.outputs[0], (.300, .066, .048, 1), (.46, .150, .112, 1))
    return t.surf(t.n("BsdfPrincipled", {"Base Color": c, "Roughness": .42, "Normal": b, "Subsurface Weight": 1., "Subsurface Radius": (1., .36, .20), "Subsurface Scale": .0018, "Specular IOR Level": .10, "Coat Weight": .22, "Coat Roughness": .10, "Coat IOR": 1.33, "Coat Normal": b}).outputs[0])


def plain(name, col, rough=.4, **kw):
    t = NT(name); inp = {"Base Color": (*col, 1), "Roughness": rough}; inp.update(kw.pop("inp", {})); p = t.n("BsdfPrincipled", inp, **kw); return t.surf(p.outputs[0])


def clear_mat(name, ior=1.376, tint=(1, 1, 1, 1), rough=0.):
    """refracts for the camera, lets light straight in (no caustic noise)"""
    t = NT(name); lp = t.n("LightPath"); g = t.n("BsdfGlass", {"Color": tint, "IOR": ior, "Roughness": rough}); tr = t.n("BsdfTransparent", {"Color": tint})
    f = t.math("MAXIMUM", lp.outputs["Is Shadow Ray"], lp.outputs["Is Diffuse Ray"]); return t, t.mixs(f, g.outputs[0], tr.outputs[0])


def hair_mat(name, melanin=.96, red=.55, rough=.26, rrough=.32, coat=0., rnd=.35, tint=None):
    t = NT(name); h = t.n("BsdfHairPrincipled", model="CHIANG", parametrization="MELANIN")
    for k, v in {"Melanin": melanin, "Melanin Redness": red, "Roughness": rough, "Radial Roughness": rrough, "Coat": coat, "Random Color": rnd, "Random Roughness": .25, "IOR": 1.48, "Offset": .035}.items():
        if k in h.inputs: h.inputs[k].default_value = v
    hi = t.n("HairInfo"); t.set(h.inputs["Random"], hi.outputs["Random"]); return t.surf(h.outputs[0])


# ------------------------------------------------------------- mesh helpers
def new_mesh(name, V, F, mats, midx=None, uv=None, smooth=True):
    """V (n,3) Blender metres, F list of index tuples, uv per loop"""
    me = bpy.data.meshes.new(name); me.from_pydata(np.asarray(V).tolist(), [], F); [me.materials.append(m) for m in mats]
    if midx is not None: me.polygons.foreach_set("material_index", np.asarray(midx, np.int32))
    if uv is not None:
        l = me.uv_layers.new(name="uv"); l.data.foreach_set("uv", np.asarray(uv, np.float32).ravel())
    me.polygons.foreach_set("use_smooth", np.full(len(me.polygons), smooth)); me.update()
    o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); return o


def set_verts(o, V):
    o.data.vertices.foreach_set("co", np.asarray(V, np.float32).ravel()); o.data.update()


def fattr(me, name, vals, dom="POINT", typ="FLOAT"):
    a = me.attributes.get(name) or me.attributes.new(name, typ, dom)
    a.data.foreach_set("value" if typ == "FLOAT" else "vector" if typ == "FLOAT_VECTOR" else "color", np.asarray(vals, np.float32).ravel())


def curves(name, P, R, mat):
    n, k = P.shape[:2]; c = bpy.data.hair_curves.new(name); c.add_curves([k] * n); c.materials.append(mat)
    o = bpy.data.objects.new(name, c); bpy.context.scene.collection.objects.link(o); set_curves(o, P, R); return o


def set_curves(o, P, R=None, vel=None):
    c = o.data; c.position_data.foreach_set("vector", np.asarray(P, np.float32).ravel())
    if R is not None: fattr(c, "radius", np.broadcast_to(R, P.shape[:2]))
    if vel is not None: fattr(c, "velocity", vel, typ="FLOAT_VECTOR")
    c.update_tag()


# ------------------------------------------------------------------- the eye
class Eye:
    """outer coat (sclera + bulging cornea) and an iris bowl, optical axis +z in
    kid space at rest; gaze rotates the empties"""
    LIMB, RC = .575, .800

    def __init__(s, c, parent, side, seg=160):
        s.c, s.R = c[:3], c[3]; R, L, RC = s.R, s.LIMB, s.RC; s.cc = math.sqrt(R * R - L * L) - math.sqrt(RC * RC - L * L); s.phiL = math.asin(L / R); s.zl = math.sqrt(R * R - L * L)
        s.piv = bpy.data.objects.new("eye_" + side, None); bpy.context.scene.collection.objects.link(s.piv); s.piv.parent = parent; s.piv.location = B(s.c)
        ph = np.concatenate([np.linspace(0, s.phiL * .86, 34)[1:], np.linspace(s.phiL * .86, s.phiL * 1.25, 34)[1:], np.linspace(s.phiL * 1.25, math.radians(150), 60)[1:]])
        rho = s.rho(ph); th = np.linspace(0, 2 * np.pi, seg, endpoint=False)
        V = [[0, 0, s.rho(np.zeros(1))[0]]]; V += [[r * math.sin(p) * math.cos(a), r * math.sin(p) * math.sin(a), r * math.cos(p)] for p, r in zip(ph, rho) for a in th]
        V = np.array(V); ext = math.radians(115); uvv = np.concatenate([[[0, 0]], np.stack([np.outer(ph, np.cos(th)).ravel(), np.outer(ph, np.sin(th)).ravel()], 1)]) / ext * .5 + .5
        phi = np.concatenate([[0], np.repeat(ph, seg)]); F = [(0, 1 + j, 1 + (j + 1) % seg) for j in range(seg)]
        for i in range(len(ph) - 1):
            a, b = 1 + i * seg, 1 + (i + 1) * seg; F += [(a + j, b + j, b + (j + 1) % seg, a + (j + 1) % seg) for j in range(seg)]
        uv = np.concatenate([uvv[list(f)] for f in F]); s.coat = new_mesh("eyecoat_" + side, B(V), F, [coat_mat()], uv=uv); s.coat.parent = s.piv
        fattr(s.coat.data, "phi", phi / s.phiL); s.coatV = V; s.coatB = B(V); sb = s.coat.modifiers.new("s", "SUBSURF"); sb.levels = 0; sb.render_levels = 1
        # iris bowl
        s.nr, s.ns = 44, 512; h = np.load(ROOT + "/cache/eye/iris_h.npy")[::-1]; jj = (np.arange(s.ns) * h.shape[1] // s.ns); s.t = np.linspace(0, 1, s.nr); ii = np.clip((s.t * (h.shape[0] - 1)).astype(int), 0, h.shape[0] - 1)
        s.h = h[::-1][ii][:, jj]; F = []; uv = []
        for i in range(s.nr - 1):
            for j in range(s.ns):
                q = (i * s.ns + j, (i + 1) * s.ns + j, (i + 1) * s.ns + (j + 1) % s.ns, i * s.ns + (j + 1) % s.ns); F.append(q)
                uv += [(j / s.ns, s.t[i]), (j / s.ns, s.t[i + 1]), ((j + 1) / s.ns, s.t[i + 1]), ((j + 1) / s.ns, s.t[i])]
        a0 = (s.nr - 1) * s.ns
        for g in range(3):
            for j in range(s.ns): F.append((a0 + g * s.ns + j, a0 + (g + 1) * s.ns + j, a0 + (g + 1) * s.ns + (j + 1) % s.ns, a0 + g * s.ns + (j + 1) % s.ns)); uv += [(j / s.ns, .999)] * 4
        s.iris = new_mesh("iris_" + side, B(s.iris_v(.20)), F, [iris_mat()], uv=uv); s.iris.parent = s.piv
        zb = s.zl - .22; nr, na = 26, 72; q = np.linspace(0, 1, nr)[1:] ** .8 * .92 * L; th2 = np.arange(na) * 2 * np.pi / na; D = np.concatenate([[[0, 0, zb]], np.stack([np.outer(q, np.cos(th2)).ravel(), np.outer(q, np.sin(th2)).ravel(), np.full(len(q) * na, zb)], 1)]); F = [(0, 1 + j, 1 + (j + 1) % na) for j in range(na)] + [(1 + g * na + j, 1 + (g + 1) * na + j, 1 + (g + 1) * na + (j + 1) % na, 1 + g * na + (j + 1) % na) for g in range(nr - 2) for j in range(na)]; s.backV = D; s.back = new_mesh("pupil_" + side, B(D), F, [glow_mat("pupil")], smooth=False); s.back.parent = s.piv
        # the lamps' reflections: up to eight small discs that ride on the wet surface
        ng, a3 = 8, np.arange(20) * 2 * np.pi / 20; s.gu = np.concatenate([[[0, 0]]] + [np.stack([k * np.cos(a3), k * np.sin(a3)], 1) for k in (.50, .92, 1.45)]); s.gw = np.concatenate([[1.], np.full(20, .90), np.full(20, .34), np.zeros(20)]); F = []
        for g in range(ng): z0 = g * 61; F += [(z0, z0 + 1 + j, z0 + 1 + (j + 1) % 20) for j in range(20)] + [(z0 + 1 + k * 20 + j, z0 + 21 + k * 20 + j, z0 + 21 + k * 20 + (j + 1) % 20, z0 + 1 + k * 20 + (j + 1) % 20) for k in (0, 1) for j in range(20)]
        s.gl = new_mesh("glint_" + side, np.zeros((ng * 61, 3)), F, [glint_mat()], smooth=False); s.gl.parent = parent; s.ng = ng
        for a_ in ("visible_diffuse", "visible_glossy", "visible_transmission", "visible_shadow", "visible_volume_scatter"): setattr(s.gl, a_, False)
        for o in (s.back, s.iris): o.visible_diffuse = False; o.visible_glossy = False
        s.rot = (0., 0.)

    def rho(s, ph):
        """radius of the coat at polar angle ph from the optical axis"""
        ph = np.asarray(ph, float); q = np.clip(s.RC ** 2 - (s.cc * np.sin(ph)) ** 2, 0, None); rc = s.cc * np.cos(ph) + np.sqrt(q); k = .0055
        return s.R + k * np.logaddexp(0, np.clip((rc - s.R) / k, -60, 60)) - .0015 * np.exp(-((ph - s.phiL) / .05) ** 2)

    def iris_v(s, rp):
        r0 = .96 * s.LIMB; r = rp + (r0 - rp) * s.t; z = s.zl - .070 - .050 * (1 - (r / r0) ** 2) + .012 * np.exp(-((r - rp) / .02) ** 2); th = np.arange(s.ns) / s.ns * 2 * np.pi
        zz = z[:, None] + .010 * (s.h - .35); V = np.stack([np.outer(r, np.cos(th)), np.outer(r, np.sin(th)), zz], -1).reshape(-1, 3); q = s.LIMB * np.array([1.0, 1.07, 1.16]); return np.concatenate([V, np.stack([np.outer(q, np.cos(th)), np.outer(q, np.sin(th)), np.outer(np.sqrt(s.R ** 2 - q ** 2) - np.array([.045, .022, .018]), np.ones(s.ns))], -1).reshape(-1, 3)])

    def pose(s, yaw, pitch, rp=None):
        """yaw + to his left (x+), pitch + up, radians"""
        s.rot = (yaw, pitch); s.piv.rotation_euler = (Matrix.Rotation(yaw, 3, "Z") @ Matrix.Rotation(-pitch, 3, "X")).to_euler()
        if rp is not None: s.rp = rp; s.irisV = s.iris_v(rp); set_verts(s.iris, B(s.irisV))

    def rot3(s): y, p = s.rot; return np.array(Matrix.Rotation(y, 3, "Z") @ Matrix.Rotation(-p, 3, "X"))

    def to_head(s, v):
        """eye-local points (kid axes, cm) -> head space"""
        P = B(v) @ s.rot3().T; return np.stack([P[:, 0], P[:, 2], -P[:, 1]], 1) / CM + s.c

    def set_glints(s, cam, gl, up=(0., 1., 0.)):
        """gl: [(x, y, radius, rgb)] in iris radii round the iris as the lens (cam, head space) sees it"""
        ax = s.axis(); c0 = s.c + ax * (s.zl - .05); w = unit(np.asarray(cam, float) - c0); r = unit(np.cross(up, w)); u = np.cross(w, r); V = np.zeros((s.ng * 61, 3)) + s.c; C = np.zeros((s.ng * 61, 3)); q = np.linspace(1.6, -.6, 240)
        for i, (x, y, rad, rgb) in enumerate(gl[:s.ng]):
            P = c0 + s.LIMB * (x * r + y * u) + q[:, None] * w; d = P - s.c; l = np.linalg.norm(d, axis=1); f = l - s.rho(np.arccos(np.clip(d @ ax / l, -1, 1))); k = np.where(f < 0)[0]
            if not len(k) or k[0] == 0: continue
            k = k[0]; a = f[k - 1] / (f[k - 1] - f[k]); p = P[k - 1] + (P[k] - P[k - 1]) * a + w * (.006 + s.LIMB * rad * 1.25 * np.sqrt(max(1 - (unit(P[k] - s.c) @ w) ** 2, 0)) + .012); V[i * 61:i * 61 + 61] = p + s.LIMB * rad * (s.gu[:, :1] * r + s.gu[:, 1:] * u); C[i * 61:i * 61 + 61] = s.gw[:, None] * rgb
        set_verts(s.gl, B(V)); vcol(s.gl.data, C)

    def axis(s):
        y, p = s.rot; return np.array([math.sin(y) * math.cos(p), math.sin(p), math.cos(y) * math.cos(p)])

    def bulge(s, V, idx):
        """the cornea pushes the lids out as it passes under them"""
        d = V[idx] - s.c; r = np.linalg.norm(d, axis=1); ph = np.arccos(np.clip(d @ s.axis() / r, -1, 1)); f = 1 - ss(s.R + .10, s.R + .65, r)
        V[idx] += (d / r[:, None]) * ((s.rho(ph) - s.R) * f)[:, None]
        r2 = np.linalg.norm(V[idx] - s.c, axis=1); lim = s.rho(ph) + .012; k = r2 < lim; V[idx[k]] += (d[k] / r[k, None]) * (lim[k] - r2[k])[:, None]


def glow_mat(name, det=None, coat=False):
    """carries its own light: vertex colour "em" (eyelook.py), times a breath of texture"""
    if name in bpy.data.materials: return bpy.data.materials[name]
    t = NT(name); c = t.attr("em", "Color")
    if det: c = t.mixc(1., c, t.img(ROOT + "/cache/eye/" + det, "Non-Color", "REPEAT", t.n("UVMap", uv_map="uv").outputs[0]), "MULTIPLY")
    em = t.n("Emission", {"Strength": 2. if det else 1.}); t.set(em.inputs[0], c); t.m.cycles.emission_sampling = "NONE"; return t.surf(em.outputs[0])


def lit(t, det, name="alb"):
    """(albedo, glow) sockets: vertex colours "alb" and "em" times the detail map (.5 = untouched)"""
    k = t.mixc(1., det, (2., 2., 2., 1), "MULTIPLY"); return t.mixc(1., t.attr("alb", "Color"), k, "MULTIPLY"), t.mixc(1., t.attr("em", "Color"), k, "MULTIPLY")


def iris_mat():
    if "iris" in bpy.data.materials: return bpy.data.materials["iris"]
    t = NT("iris"); uv = t.n("UVMap", uv_map="uv").outputs[0]; al, em = lit(t, t.img(ROOT + "/cache/eye/iris_det.png", "Non-Color", "REPEAT", uv)); h = t.img(ROOT + "/cache/eye/iris_h.png", "Non-Color", "REPEAT", uv); d = t.n("BsdfDiffuse", {"Roughness": .6, "Normal": t.n("Bump", {"Height": h, "Distance": .00020, "Strength": .55}).outputs[0]}); t.set(d.inputs[0], al); e = t.n("Emission"); t.set(e.inputs[0], em); a = t.n("AddShader"); t.t.links.new(d.outputs[0], a.inputs[0]); t.t.links.new(e.outputs[0], a.inputs[1]); t.m.cycles.emission_sampling = "NONE"; return t.surf(a.outputs[0])


def coat_mat():
    """clear cornea in front (no bending of light at its very rim, where it melts into the white); the white is wet flesh, lit by the scene"""
    if "eyecoat" in bpy.data.materials: return bpy.data.materials["eyecoat"]
    t, glass = clear_mat("eyecoat", 1.376); ph = t.attr("phi"); rim = t.n("MapRange", {"Value": ph, "From Min": .74, "From Max": .93, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0]; clear = t.mixs(rim, glass, t.n("BsdfTransparent").outputs[0]); uv = t.n("UVMap", uv_map="uv").outputs[0]; al, em = lit(t, t.img(ROOT + "/cache/eye/sclera_det.png", "Non-Color", vec=uv)); h = t.img(ROOT + "/cache/eye/sclera_h.png", "Non-Color", vec=uv)
    b = t.n("Bump", {"Height": h, "Distance": .00012, "Strength": .5}).outputs[0]; nz = t.n("TexNoise", {"Scale": 700., "Detail": 2.}); b2 = t.n("Bump", {"Height": nz.outputs[0], "Distance": .000025, "Strength": .5}).outputs[0]
    p = t.n("BsdfPrincipled", {"Roughness": .42, "Normal": b, "Subsurface Weight": 1., "Subsurface Radius": (1., .50, .36), "Subsurface Scale": .0026, "Specular IOR Level": .2, "Coat Weight": 1., "Coat Roughness": .07, "Coat IOR": 1.34, "Coat Normal": b2}); t.set(p.inputs["Base Color"], al); t.set(p.inputs["Emission Color"], em); p.inputs["Emission Strength"].default_value = 1.; t.m.cycles.emission_sampling = "NONE"
    f = t.n("MapRange", {"Value": ph, "From Min": .86, "From Max": 1.10, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0]; add = t.n("AddShader"); t.t.links.new(t.mixs(f, clear, p.outputs[0]), add.inputs[0]); t.t.links.new(wet_env(t), add.inputs[1]); return t.surf(add.outputs[0])


NW = 5
def wet_env(t):
    """the big soft lamps mirrored in the wet surface, worked out from the reflected ray, so without a grain of noise. The upper lid cuts them off and the lashes comb them.
    Vertex data: dl cm below the lid's edge, lx cm along it"""
    R = t.n("TexCoord").outputs["Reflection"]; dl, lx = t.attr("dl"), t.attr("lx"); tot = None
    for i in range(NW):
        D = t.n("CombineXYZ"); D.name = "W%d_D" % i; C = t.n("RGB"); C.name = "W%d_C" % i; C.outputs[0].default_value = (0, 0, 0, 1); A = t.n("Value"); A.name = "W%d_A" % i; A.outputs[0].default_value = .3
        x = t.math("DIVIDE", t.math("ARCCOSINE", t.math("MINIMUM", t.vmath("DOT_PRODUCT", R, D.outputs[0]), .99999)), A.outputs[0]); f = t.n("MapRange", {"Value": x, "From Min": 1.30, "From Max": .45, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0]; c = t.vmath("MULTIPLY", C.outputs[0], t.n("CombineXYZ", {"X": f, "Y": f, "Z": f}).outputs[0]); tot = c if tot is None else t.vmath("ADD", tot, c)
    def n1(k, seed, lo, hi): z = t.n("TexNoise", {"Scale": 1., "Detail": 1.5, "Roughness": .5}, noise_dimensions="1D"); t.set(z.inputs["W"], t.math("ADD", t.math("MULTIPLY", lx, k), seed)); return t.n("MapRange", {"Value": z.outputs[0], "From Min": lo, "From Max": hi, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0]
    reach = t.math("ADD", .07, t.math("MULTIPLY", n1(9., 3., .30, .70), .17)); lash = t.math("MULTIPLY", n1(24., 11., .44, .60), t.n("MapRange", {"Value": t.math("DIVIDE", dl, reach), "From Min": 1.15, "From Max": .55, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0])
    occ = t.math("MULTIPLY", t.n("MapRange", {"Value": dl, "From Min": .025, "From Max": .105, "To Min": 0., "To Max": 1.}, interpolation_type="SMOOTHSTEP").outputs[0], t.math("SUBTRACT", 1., t.math("MULTIPLY", lash, .82))); e = t.n("Emission"); t.set(e.inputs[0], tot); t.set(e.inputs[1], occ); return e.outputs[0]


def set_env(env):
    """env: [(direction in the world, rgb already as mirrored, half angle)]"""
    N = bpy.data.materials["eyecoat"].node_tree.nodes
    for i in range(NW):
        d, c, a = env[i] if i < len(env) else ((0, 0, 1), (0, 0, 0), .3)
        for j in range(3): N["W%d_D" % i].inputs[j].default_value = float(d[j])
        N["W%d_C" % i].outputs[0].default_value = (*[float(q) for q in c], 1); N["W%d_A" % i].outputs[0].default_value = float(a)


def glint_mat():
    if "glint" in bpy.data.materials: return bpy.data.materials["glint"]
    t = NT("glint"); em = t.n("Emission"); t.set(em.inputs[0], t.attr("em", "Color")); a = t.n("AddShader"); t.t.links.new(em.outputs[0], a.inputs[0]); t.t.links.new(t.n("BsdfTransparent").outputs[0], a.inputs[1]); t.m.cycles.emission_sampling = "NONE"; return t.surf(a.outputs[0])


def vcol(me, c, name="em"):
    A = me.attributes.get(name) or me.attributes.new(name, "FLOAT_COLOR", "POINT"); A.data.foreach_set("color", np.concatenate([np.maximum(c, 0), np.ones((len(c), 1))], 1).astype(np.float32).ravel()); me.update()


# ------------------------------------------------------------------ the head
def catmull_(p, n): return K.catmull(p, np.linspace(0, len(p) - 1, n))


class Head:
    def __init__(s, seed=3, hair=True, n_hair=42000, n_fuzz=26000, subd=1, stars=True, maps=None, kid=None):
        s.k = k = K.Kid(kid or ROOT + "/cache/kid.npz"); s.rng = rng = np.random.default_rng(seed); sc = bpy.context.scene
        s.root = bpy.data.objects.new("HEAD", None); sc.collection.objects.link(s.root); mi = lambda n: k.mats.index(n)
        fm = k.F.max(1); bh = k.mat == mi("M_BackHead"); fsel = (k.mat == mi("M_Face")) | (bh & (fm < 11248)); s.skin = new_mesh("skin", B(k.R0), [tuple(int(i) for i in f) for f in k.Ff], [skin_mat("face", maps), skin_mat("head", maps)], k.mif, k.uvf.reshape(-1, 2)); s.skin.parent = s.root; fattr(s.skin.data, "margin", k.margin); fattr(s.skin.data, "under", k.under); L_ = k.lm; X_, Y_, fr_ = k.R0[:, 0], k.R0[:, 1], np.clip((k.R0[:, 2] - 4.) / 3., 0, 1); fattr(s.skin.data, "matte", fr_ * np.clip(np.maximum(1. * np.exp(-(((X_ / 1.25) ** 2 + ((Y_ - (L_[33][1] + L_[51][1]) / 2) / .72) ** 2) ** 1.6)), .60 * np.exp(-(((X_ / 2.6) ** 2 + ((Y_ - 7.0) / 2.3) ** 2) ** 1.3))), 0, 1)); fattr(s.skin.data, "canth", np.maximum.reduce([np.exp(-(np.linalg.norm((k.R0 - (k.lm[i] + [sg * .06, 0, 0])) / [1.35, .9, 1.2], axis=1) / .135) ** 2) for i, sg in ((39, -1), (42, 1))]))
        gum = plain("gums", (.36, .10, .085), .28, inp={"Subsurface Weight": 1., "Subsurface Scale": .003, "Coat Weight": .7, "Coat Roughness": .12})
        teeth = plain("teeth", (.74, .66, .54), .22, inp={"Subsurface Weight": 1., "Subsurface Scale": .0015, "Subsurface Radius": (1, .8, .6), "Coat Weight": .6, "Coat Roughness": .08})
        s.parts = []
        for n, sel, m in (("mouth", bh & (fm >= 11248) & (fm < 13294), gum), ("gumtongue", k.mat == mi("M_GumsTongue"), gum), ("teeth", k.mat == mi("M_Teeth"), teeth),
                          ("sockets", bh & (fm >= 13294), plain("socket", (.30, .11, .08), .3, inp={"Coat Weight": .6, "Coat Roughness": .1}))): s.parts.append(s._sub(n, sel, [m], None, 1))
        s.eyes = {"L": Eye(k.eyeL, s.root, "L"), "R": Eye(k.eyeR, s.root, "R")}
        s.near = {e: np.where((np.linalg.norm(k.N - s.eyes[e].c, axis=1) < s.eyes[e].R + .66) & ((np.arange(len(k.N)) < 21451) | (np.arange(len(k.N)) > 24590)))[0] for e in "LR"}
        s.nearf = {e: np.where(np.linalg.norm(k.R0 - s.eyes[e].c, axis=1) < s.eyes[e].R + .66)[0] for e in "LR"}
        s._calibrate(); s._lowlid(); t = NT("tear"); tm = t.surf(t.mixs(t.n("Fresnel", {"IOR": 1.38}).outputs[0], t.n("BsdfTransparent").outputs[0], t.n("BsdfAnisotropic", {"Color": (1, 1, 1, 1), "Roughness": .20}).outputs[0])); s.tears = {e: new_mesh("tear_" + e, np.zeros((60 * 7, 3)), [(i * 7 + j, i * 7 + j + 1, i * 7 + 8 + j, i * 7 + 7 + j) for i in range(59) for j in range(6)], [tm]) for e in "LR"}
        for o in s.tears.values(): o.parent = s.root
        cm = flesh_mat(); s.car = {}
        for e, sg in (("L", 1), ("R", -1)):
            i0 = k.lmi[42 if e == "L" else 39]; bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=14, radius=1); o = bpy.context.object; o.name = "caruncle_" + e; o.data.materials.append(cm); o.data.polygons.foreach_set("use_smooth", [True] * len(o.data.polygons)); o.parent = s.root
            o.scale = (.150 * CM, .095 * CM, .088 * CM); o.location = B(k.N[i0] + [sg * .115, .026, -.108]); o.rotation_euler = (0, sg * -.22, 0); s.car[e] = o
        s.Vc, V, vn = s.eval({})
        # hairs
        dark = plain("lash", (.0045, .0035, .0030), .34, inp={"Specular IOR Level": .45}); browm = hair_mat("brow", .993, .32, .30, .36, rnd=.20)
        s.lash = K.Lashes(k, rng); s.lash_o = []
        for P, band in s.lash.eval(s.Vc, V):
            u = np.linspace(0, 1, P.shape[1]); r = (.0056 if band == "up" else .0031) * (1 - .90 * u ** 1.5); s.lash_o.append(curves("lash_" + band, B(P), r[None] * CM, dark))
        ll = np.zeros(len(k.R0))                                                  # skin darkened where the lashes root, and a breath of kohl along the edge
        for r, band in s.lash.roots(k.R0): q = K.cKDTree(r).query(k.R0)[0]; ll = np.maximum(ll, (1. if band == "up" else .42) * np.exp(-(q / (.150 if band == "up" else .040)) ** (2.4 if band == "up" else 2)))
        fattr(s.skin.data, "lashline", ll)
        s.brow = K.brows(k, rng); s.brow_o = [curves("brow", B(b.eval(V, vn)), (b.rad * (1 - .85 * np.linspace(0, 1, b.pts) ** 1.8))[None] * CM, browm) for b in s.brow]
        s.fuzz = K.fuzz(k, rng, n_fuzz) if n_fuzz else None
        if s.fuzz: s.fuzz_o = curves("fuzz", B(s.fuzz.eval(V, vn)), (s.fuzz.rad * (1 - .8 * np.linspace(0, 1, s.fuzz.pts)))[None] * CM, hair_mat("fuzz", .32, .6, .35, .4, rnd=.4))
        s.hair = None
        if hair:
            import head_guides; s.hair = head_guides.make(k, n_hair); u = s.hair.u; r = .0042 * (1 - .60 * u ** 2.6); s.hr = r[None] * CM
            s.hair_o = curves("hair", B(s.hair.strands()), s.hr, hair_mat("hair", .994, .30, .23, .34, rnd=.18))
        for o in s.lash_o + s.brow_o + ([s.fuzz_o] if s.fuzz else []) + ([s.hair_o] if hair else []): o.parent = s.root
        import pearl; fz_, cz_, _ = pearl.zones(k.R0, k); fattr(s.skin.data, "comp", cz_)
        s.V, s.vn = V, vn; s.stars = pearl.StarMap(s) if stars else None; s.film = pearl.Film(s, fz_, maps); s.film.update(); s.meniscus()

    def light(s, A, B, k=1.):
        """what the film makes of the light now on it"""
        s.film.tint(A, B, k)

    def below(s, e, P):
        """points P (head space) of an eye: cm below the upper lid's edge, cm above the lower one's, place along the opening 0..1"""
        q = s.V[s.k.fine_of[s.k.loop[e + "up"]]]; q2 = s.V[s.k.fine_of[s.k.loop[e + "lo"]]]; o = np.argsort(q[:, 0]); o2 = np.argsort(q2[:, 0]); return np.interp(P[:, 0], q[o, 0], q[o, 1]) - P[:, 1], P[:, 1] - np.interp(P[:, 0], q2[o2, 0], q2[o2, 1]), (P[:, 0] - q[:, 0].min()) / np.ptp(q[:, 0])

    def look(s, w, p, t, ember, macro, cam, E, env=(), key=None):
        """w: lights now on him (eyelook.weights), p: pupil / iris, ember: red left in the dark, macro 0..1, cam: lens in head space, E: light falling on the eyes (W/m2, rgb),
        env: soft lamps to mirror (set_env), key: main light's direction in head space, its length how much it rules.
        Iris and white get the reflectance that turns this light into the clip's colour; a small part glows by itself so the shadows keep it"""
        import eyelook as EL
        EL.MACRO = macro; E = np.maximum(np.asarray(E, float), 1e-3); AMB = .22; set_env(env); kh = np.zeros(3) if key is None else np.asarray(key, float)
        def put(o, T): al = np.clip(np.pi * (1 - AMB) * T / E, 0, .88); vcol(o.data, al, "alb"); vcol(o.data, np.maximum(T - al * E / np.pi, 0))
        for e, side in (("R", "near"), ("L", "far")):
            O = s.eyes[e]; r = O.LIMB; I, C, D = O.irisV, O.coatV, O.backV; kb = np.array([kh[0], -kh[2], kh[1]]) @ O.rot3(); kx, ky = kb[0], kb[2]
            d, _, _ = s.below(e, O.to_head(I)); rr = np.hypot(I[:, 0], I[:, 1]) / r; f = EL.lidshade(d) * (1 - .42 * ss(.25, .95, rr) * (I[:, 0] * kx + I[:, 1] * ky) / r); put(O.iris, EL.iris(w, side, I[:, 0] / r, I[:, 1] / r, p) * f[:, None])            # the lid's shadow above; the cornea gathers the light on the far side of the iris
            d, d2, u = s.below(e, O.to_head(C)); f = EL.lidshade(d, .70, .15) * (1 - .42 * np.exp(-np.clip(d2, 0, None) / .045)) * (1 - .34 * ss(.55, 1., np.abs(2 * u - 1))); put(O.coat, EL.white(w, side, C[:, 0] / r, C[:, 1] / r) * f[:, None]); fattr(O.coat.data, "dl", np.clip(d, -.1, 2.)); fattr(O.coat.data, "lx", u * 3.)
            d, _, _ = s.below(e, O.to_head(D)); vcol(O.back.data, EL.pupil(w, side, D[:, 0] / r, D[:, 1] / r, p, t, ember) * EL.lidshade(d, .40)[:, None]); O.set_glints(cam, EL.glints(w, side, macro))

    def _sub(s, name, sel, mats, midx, subd):
        k = s.k; F, FT = k.F[sel], k.FT[sel]; used = np.unique(F[F >= 0]); rm = np.full(len(k.N), -1); rm[used] = np.arange(len(used)); fl = [tuple(int(rm[i]) for i in f if i >= 0) for f in F]
        uv = np.concatenate([k.VT[[t for t in ft if t >= 0]] - np.floor(k.VT[[t for t in ft if t >= 0]].mean(0)) for ft in FT]); o = new_mesh(name, B(k.N[used]), fl, mats, midx, uv); o["n"] = len(used); s.__dict__.setdefault("used", {})[name] = used
        if subd: m = o.modifiers.new("s", "SUBSURF"); m.levels = 0; m.render_levels = subd; m.boundary_smooth = "PRESERVE_CORNERS"
        o.parent = s.root; return o

    def _calibrate(s):
        """gaze angle that the eyeLook shapes stand for at weight 1: the upper lid rides with the cornea (R 1.2 cm), so its travel tells the angle"""
        s.gz = {d + e: g for e in "LR" for d, g in (("Up", .40), ("Down", .47), ("In", .60), ("Out", .60))}

    def _lowlid(s):
        """how much each vertex follows when the lower lid is let down"""
        k = s.k; s.lowlid = {}
        for e in "LR":
            c = k.catmull_lo = K.catmull(k.N[k.loop[e + "lo"]], np.linspace(0, len(k.loop[e + "lo"]) - 1, 300)); near = np.where((np.linalg.norm(k.N - s.eyes[e].c, axis=1) < 2.4) & ((np.arange(len(k.N)) < 21451) | (np.arange(len(k.N)) > 24590)))[0]; d, i = K.cKDTree(c).query(k.N[near]); u = i / 299.; top = K.catmull(k.N[k.loop[e + "up"]], np.linspace(0, len(k.loop[e + "up"]) - 1, 300)); d2 = K.cKDTree(top).query(k.N[near])[0]
            m = np.exp(-(d / .42) ** 2) * np.sin(np.pi * np.clip(u, 0, 1)) ** .8 * ss(-.02, .10, d2 - d); s.lowlid[e] = (near, m)

    def eval(s, w, gaze=(0., 0.), verge=0., neck=None):
        """w: expression weights; gaze (yaw + left, pitch + up) rad; verge: extra inward yaw per eye"""
        w = dict(w); yaw, pitch = gaze
        for e, sg in (("L", 1), ("R", -1)):
            y = yaw - sg * verge; out = y * sg                                  # outward for this eye
            key = "Out" if out > 0 else "In"; w["eyeLook%s_%s" % (key, e)] = min(1.2, abs(out) / s.gz[key + e]); key = "Up" if pitch > 0 else "Down"; w["eyeLook%s_%s" % (key, e)] = min(1.2, abs(pitch) / s.gz[key + e]); s.eyes[e].pose(y, pitch)
        V = s.k.verts(w)
        for e in "LR":
            i, m = s.lowlid[e]; b = float(w.get("eyeBlink_" + e, w.get("eyeBlink", 0))); V[i, 1] -= LOWER * m * (1 - float(ss(.15, .9, b)))
        if neck is not None: V = neck(V)
        Vf = s.k.fine(V)
        for e in "LR": s.eyes[e].bulge(V, s.near[e]); s.eyes[e].bulge(Vf, s.nearf[e]); s.k.close(V, Vf, e, float(ss(.80, 1., w.get("eyeBlink_" + e, w.get("eyeBlink", 0)))))
        return V, Vf, s.k.normals(Vf)

    def meniscus(s, h=.030):
        """the thin line of tears where the lower lid meets the eye"""
        for e in "LR":
            E = s.eyes[e]; lp = s.V[s.k.fine_of[s.k.loop[e + "lo"]]]; q = catmull_(lp, 60); d = q - E.c; ph = np.arccos(np.clip(unit(d) @ E.axis(), -1, 1)); t = unit(np.gradient(q, axis=0)); n = unit(d); up = unit(np.cross(t, n)); up = np.where((up[:, 1] < 0)[:, None], -up, up)
            c = E.c + n * (E.rho(ph) + .004)[:, None]; a = np.linspace(0, 1, 7); hh = h * np.sin(np.pi * np.linspace(.02, .98, 60)) ** .35; prof = np.stack([(1 - a) ** 2.2, a], 1)                       # concave wedge: thick at the lid, nothing up the eye
            P = c[:, None] + n[:, None] * (prof[None, :, :1] * hh[:, None, None] * 1.1) + up[:, None] * ((prof[None, :, 1:] - .15) * hh[:, None, None] * 1.5); set_verts(s.tears[e], B(P.reshape(-1, 3)))

    def update(s, w, gaze=(0., 0.), verge=0., pupil=.2, neck=None, flush=0., wet=0., wind=None, dt=1 / 24.):
        Vc, V, vn = s.eval(w, gaze, verge, neck); s.Vc, s.V, s.vn = Vc, V, vn; set_verts(s.skin, B(V)); s.film.update(); s.meniscus()
        for e in "LR": s.eyes[e].pose(*s.eyes[e].rot, pupil)
        for o in s.parts:
            n = o.name.split(".")[0]; set_verts(o, B(Vc[s.used[n]]))
        for o, (P, b) in zip(s.lash_o, s.lash.eval(Vc, V)): set_curves(o, B(P))
        for o, b in zip(s.brow_o, s.brow): set_curves(o, B(b.eval(V, vn)))
        if s.fuzz: set_curves(s.fuzz_o, B(s.fuzz.eval(V, vn)))
        if s.hair and wind is not None: s.hair.step(dt, wind); set_curves(s.hair_o, B(s.hair.strands()))
        return V


def dirB(v): return np.stack([v[..., 0], -v[..., 2], v[..., 1]], -1)

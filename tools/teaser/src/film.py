"""The film scene. Film(shot, W, ...) builds it, .frame(f) poses it, .render(f, path)
writes a multilayer EXR (Combined, Depth). Film frames are 24 fps, 0..612."""
import sys, os, math, time, numpy as np, bpy
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import head_bl as H, takouba, cams, hair_sim, light; from mathutils import Matrix, Vector
C = H.ROOT + "/cache/"; NT = H.NT


def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


FALL = ((0, 1.), (2.5, 1.), (5, .84), (9, .66), (16, .50), (30, .37), (60, .27), (150, .165), (400, .095), (1500, .055), (5000, .035))       # how much of the light the sand still gives back, by distance from him (m)
FALL_FACE = ((0, 1.), (1.2, .98), (3, .80), (6, .62), (12, .42), (30, .22), (100, .145), (400, .085), (1500, .048), (5000, .03))      # seen from the front the light is his: the dune sinks away on both sides
HAZE = (.0016, .0027, .0050)                                                                    # the horizon's own colour, so far dunes melt into it


# ------------------------------------------------------------------ materials
def cloth_mat(name, col, col2=None, tex=None, dims=None, rough=.74, sheen=.30, trans=.16, crease=.0011, crumple=.0030, weave=None, pleat=0., hmap=None, fringe=None, iron=None):
    """uv is in metres on the flat pattern"""
    t = NT(name); uv = t.n("UVMap", uv_map="uv").outputs[0]; base = (*col, 1); geo = t.n("NewGeometry")
    mp = t.n("Mapping"); t.set(mp.inputs[0], uv); mp.inputs["Scale"].default_value = (1, 1, 1); n1 = t.n("TexNoise", {"Scale": 9., "Detail": 4., "Roughness": .55, "Distortion": .6}); t.set(n1.inputs["Vector"], uv); n2 = t.n("TexNoise", {"Scale": 38., "Detail": 5., "Roughness": .6, "Distortion": 1.1}); t.set(n2.inputs["Vector"], uv); rd = t.n("TexNoise", {"Scale": 7.5, "Detail": 3., "Roughness": .45, "Distortion": 1.6}, noise_type="RIDGED_MULTIFRACTAL"); t.set(rd.inputs["Vector"], uv)
    h = t.math("ADD", t.math("MULTIPLY", n1.outputs[0], crumple), t.math("MULTIPLY", n2.outputs[0], crumple * .28)); h = t.math("ADD", h, t.math("MULTIPLY", rd.outputs[0], crease))
    if pleat:                                                                                  # gauze gathered along its length
        m2 = t.n("Mapping"); t.set(m2.inputs[0], uv); m2.inputs["Scale"].default_value = (3.2, 62., 1.); n3 = t.n("TexNoise", {"Scale": 1., "Detail": 3., "Roughness": .5, "Distortion": .5}); t.set(n3.inputs["Vector"], m2.outputs[0]); h = t.math("ADD", h, t.math("MULTIPLY", n3.outputs[0], pleat))
    hm = None
    if hmap:                                                                                   # (file, length, width, height): what the mesh is too coarse for
        m3 = t.n("Mapping"); t.set(m3.inputs[0], uv); m3.inputs["Scale"].default_value = (1 / hmap[1], 1 / hmap[2], 1.); hm = t.img(hmap[0], "Non-Color", vec=m3.outputs[0]); h = t.math("ADD", h, t.math("MULTIPLY", hm, hmap[3]))
    if iron:                                                                                   # (file, half width, half length, height): the grid it was ironed into, and its starch (bazin.py)
        m4 = t.n("Mapping"); t.set(m4.inputs[0], uv); m4.inputs["Location"].default_value = (.5, .5, 0); m4.inputs["Scale"].default_value = (1 / (2 * iron[1]), 1 / (2 * iron[2]), 1); im_ = t.img(iron[0], "Non-Color", vec=m4.outputs[0], interp="Cubic"); h = t.math("ADD", h, t.math("MULTIPLY", im_, iron[3]))
    rg_ = rough; col_ = base; metal = 0.; emb = None
    if col2 is not None: col_ = t.mixc(t.math("MULTIPLY", n1.outputs[0], .8), base, (*col2, 1))
    if hm is not None: col_ = t.mixc(t.math("SUBTRACT", 1., hm, clamp=True), col_, tuple(c * .52 for c in col) + (1,))
    if tex:
        hw, L = dims; mt = t.n("Mapping"); t.set(mt.inputs[0], uv); mt.inputs["Location"].default_value = (.5, .5, 0); mt.inputs["Scale"].default_value = (1 / (2 * hw), 1 / (2 * L), 1); im = t.img(tex, "Non-Color", vec=mt.outputs[0]); sp = t.n("SeparateColor"); t.set(sp.inputs[0], im); emb, hem = sp.outputs[0], sp.outputs[1]; jac = t.math("MULTIPLY", sp.outputs[2], t.n("MapRange", {"Value": t.n("CameraData").outputs["View Distance"], "From Min": .9, "From Max": 3.2, "To Min": 1., "To Max": 0.}).outputs[0])
        col_ = t.mixc(t.math("MULTIPLY", jac, .13), col_, tuple(min(1, c * 1.42 + .012) for c in col) + (1,)); col_ = t.mixc(t.math("MULTIPLY", hem, .35), col_, tuple(c * .55 for c in col) + (1,)); rg_ = t.math("SUBTRACT", rough, t.math("MULTIPLY", jac, .10)); st = t.n("TexWave", {"Scale": 420., "Distortion": .4, "Detail": 1.}); t.set(st.inputs["Vector"], uv); col_ = t.mixc(emb, col_, t.mixc(st.outputs[1], (.46, .27, .070, 1), (.86, .58, .18, 1))); metal = t.math("MULTIPLY", emb, .55); rg_ = t.math("SUBTRACT", rg_, t.math("MULTIPLY", emb, .26)); h = t.math("ADD", h, t.math("MULTIPLY", emb, t.math("ADD", .0011, t.math("MULTIPLY", st.outputs[1], .0005)))); h = t.math("SUBTRACT", h, t.math("MULTIPLY", hem, .0007)); h = t.math("ADD", h, t.math("MULTIPLY", jac, .00014))
    if weave: wv = t.n("TexWave", {"Scale": weave, "Distortion": 0.}); t.set(wv.inputs["Vector"], uv); w2 = t.n("TexWave", {"Scale": weave}, bands_direction="Y"); t.set(w2.inputs["Vector"], uv); h = t.math("ADD", h, t.math("MULTIPLY", t.math("MULTIPLY", wv.outputs[1], w2.outputs[1]), .00022))
    bp = t.n("Bump", {"Strength": 1., "Distance": 1.}); t.set(bp.inputs["Height"], h)
    b = t.n("BsdfPrincipled", {"Sheen Weight": sheen, "Sheen Roughness": .42, "Specular IOR Level": .32, "Diffuse Roughness": .6}); t.set(b.inputs["Base Color"], col_); t.set(b.inputs["Roughness"], rg_); t.set(b.inputs["Metallic"], metal); b.inputs["Sheen Tint"].default_value = (*[min(1, c * .6 + .4) for c in col], 1); t.t.links.new(bp.outputs[0], b.inputs["Normal"])
    if not trans: return t.surf(b.outputs[0])
    tr = t.n("BsdfTranslucent"); t.set(tr.inputs[0], t.mixc(1., col_, (1.25, 1.18, 1.05, 1), "MULTIPLY")); t.t.links.new(bp.outputs[0], tr.inputs["Normal"]); f = trans if emb is None else t.math("MULTIPLY", trans, t.math("SUBTRACT", 1., emb)); out = t.mixs(f, b.outputs[0], tr.outputs[0])
    if fringe:                                                                                 # (end of the cloth, thread length, pitch): knotted threads, each its own length
        Le, fl, p = fringe; su = t.n("SeparateXYZ"); t.set(su.inputs[0], uv); d = t.math("DIVIDE", t.math("SUBTRACT", Le, su.outputs[0]), fl); wob = t.n("TexNoise", {"Scale": 55., "Detail": 2.}); t.set(wob.inputs["Vector"], uv); v = t.math("ADD", t.math("DIVIDE", su.outputs[1], p), t.math("MULTIPLY", t.math("SUBTRACT", wob.outputs[0], .5), t.math("MULTIPLY", t.math("SUBTRACT", 1., d, clamp=True), 1.5))); i = t.math("FLOOR", v); fr_ = t.math("ABSOLUTE", t.math("SUBTRACT", t.math("SUBTRACT", v, i), .5)); wn = t.n("TexWhiteNoise", noise_dimensions="1D"); t.set(wn.inputs["W"], i)
        cu = t.t.nodes.new("ShaderNodeFloatCurve"); t.set(cu.inputs["Value"], d); c_ = cu.mapping.curves[0]; pts = ((0, .34), (.45, .30), (.66, .17), (.80, .24), (1., .52)); [c_.points.new(.5, .5) for _ in range(len(pts) - 2)]
        for q, xy in zip(c_.points, pts): q.location = xy
        cu.mapping.update(); on = t.math("LESS_THAN", fr_, cu.outputs[0]); on = t.math("MULTIPLY", on, t.math("GREATER_THAN", d, t.math("MULTIPLY", wn.outputs[0], .42))); on = t.math("MAXIMUM", on, t.math("GREATER_THAN", d, 1.)); tp = t.n("BsdfTransparent"); out = t.mixs(on, tp.outputs[0], out)
    return t.surf(out)


def body_mat():
    t = NT("bodyskin"); o = t.n("TexCoord").outputs["Object"]; n = t.n("TexNoise", {"Scale": 26., "Detail": 5.}); t.set(n.inputs["Vector"], o); n2 = t.n("TexVoronoi", {"Scale": 620.}); t.set(n2.inputs["Vector"], o); c = t.mixc(n.outputs[0], (.225, .100, .054, 1), (.310, .150, .084, 1)); fi = t.attr("fing"); c = t.mixc(t.math("MULTIPLY", fi, .35), c, (.20, .078, .046, 1)); bp = t.n("Bump", {"Strength": .30, "Distance": .0006}); t.set(bp.inputs["Height"], n2.outputs[0]); b = t.n("BsdfPrincipled", {"Roughness": .50, "Specular IOR Level": .42, "Subsurface Weight": .35, "Subsurface Radius": (1., .36, .2), "Subsurface Scale": .004}, subsurface_method="BURLEY"); t.set(b.inputs["Base Color"], c); t.t.links.new(bp.outputs[0], b.inputs["Normal"]); return t.surf(b.outputs[0])


def sand_mat(FALL=FALL):
    t = NT("sand"); g = t.n("NewGeometry"); P = g.outputs["Position"]; n1 = t.n("TexNoise", {"Scale": .9, "Detail": 6., "Roughness": .55}); t.set(n1.inputs["Vector"], P); n2 = t.n("TexNoise", {"Scale": 17., "Detail": 5., "Roughness": .62}); t.set(n2.inputs["Vector"], P); far = t.n("TexNoise", {"Scale": .011, "Detail": 5.}); t.set(far.inputs["Vector"], P)
    c = t.mixc(n1.outputs[0], (.36, .200, .096, 1), (.48, .300, .165, 1)); c = t.mixc(t.math("MULTIPLY", n2.outputs[0], .5), c, (.42, .245, .130, 1)); c = t.mixc(t.math("MULTIPLY", far.outputs[0], .5), c, (.40, .21, .10, 1))
    gr = t.n("TexVoronoi", {"Scale": 1150.}); t.set(gr.inputs["Vector"], P); sp = t.n("SeparateColor"); t.t.links.new(gr.outputs["Color"], sp.inputs[0]); c = t.mixc(.30, c, t.mixc(sp.outputs[0], (.17, .088, .042, 1), (.66, .48, .31, 1)))
    cd = t.n("CameraData").outputs["View Distance"]; near = t.math("DIVIDE", 1., t.math("ADD", 1., t.math("POWER", t.math("DIVIDE", cd, 2.4), 2.))); h = t.math("MULTIPLY", t.math("ADD", t.math("MULTIPLY", gr.outputs[0], .55), n2.outputs[0]), .0016); bp = t.n("Bump", {"Distance": 1.}); t.set(bp.inputs["Strength"], t.math("ADD", .12, t.math("MULTIPLY", near, .75))); t.set(bp.inputs["Height"], h)
    ln = t.n("VectorMath", operation="LENGTH"); t.set(ln.inputs[0], P); rr = t.t.nodes.new("ShaderNodeFloatCurve"); lg = t.math("DIVIDE", t.math("LOGARITHM", t.math("ADD", ln.outputs["Value"], 1.), 10.), 3.7); t.set(rr.inputs["Value"], lg); cu = rr.mapping.curves[0]; pts = FALL; [cu.points.new(.5, .5) for _ in range(len(pts) - 2)]
    for q, (r_, v_) in zip(cu.points, pts): q.location = (math.log10(r_ + 1) / 3.7, v_)
    rr.mapping.update(); fall = rr.outputs[0]; c = t.mixc(1., (0, 0, 0, 1), c); vs = t.n("VectorMath", operation="SCALE"); t.set(vs.inputs[0], c); t.set(vs.inputs["Scale"], fall); c = vs.outputs[0]
    b = t.n("BsdfPrincipled", {"Roughness": .82, "Specular IOR Level": .22, "Diffuse Roughness": .85, "Sheen Weight": .10, "Sheen Roughness": .6}); t.set(b.inputs["Base Color"], c); t.set(b.inputs["Specular IOR Level"], t.math("MULTIPLY", fall, .22)); t.set(b.inputs["Sheen Weight"], t.math("MULTIPLY", fall, .10)); t.t.links.new(bp.outputs[0], b.inputs["Normal"]); em = t.n("Emission"); em.name = "AIR"; em.inputs[0].default_value = (*HAZE, 1); em.inputs[1].default_value = 1.; far_ = t.math("SUBTRACT", 1., t.math("EXPONENT", t.math("MULTIPLY", t.math("MAXIMUM", t.math("SUBTRACT", cd, 25.), 0.), -1 / 720.))); lp = t.n("LightPath").outputs["Is Camera Ray"]; return t.surf(t.mixs(t.math("MULTIPLY", far_, lp), b.outputs[0], em.outputs[0]))


def bulk_mesh(name, V, F, mat):
    me = bpy.data.meshes.new(name); n = len(F); me.vertices.add(len(V)); me.vertices.foreach_set("co", V.astype(np.float32).ravel()); me.loops.add(n * 4); me.loops.foreach_set("vertex_index", F.astype(np.int32).ravel()); me.polygons.add(n); me.polygons.foreach_set("loop_start", np.arange(n, dtype=np.int32) * 4); me.polygons.foreach_set("use_smooth", np.ones(n, bool)); me.update(calc_edges=True); o = bpy.data.objects.new(name, me); bpy.context.scene.collection.objects.link(o); me.materials.append(mat); return o


def cached(name, F, V0, mats, uv=None, sub=1):
    import pc2
    o = H.new_mesh(name, V0, [tuple(int(i) for i in f if i >= 0) for f in F], mats, uv=uv); pc2.play(o, C + name + ".pc2", -120)
    if sub: m = o.modifiers.new("s", "SUBSURF"); m.levels = 0; m.render_levels = sub; m.use_limit_surface = False
    return o


def M4(R, t, s=1.): M = np.eye(4); M[:3, :3] = np.asarray(R) * s; M[:3, 3] = t; return Matrix(M.tolist())


STAR = (.040, .150, 3.6)                                                                  # the stars under his skin: ember in the light, ember in the dark, gain when a light finds them


class Film:
    def __init__(s, shot="back", W=1440, spp=16, hair=26000, mblur=True, head_subd=0, terrain=True, cloth_sub=2, fuzz=0, denoise=True, clay=False, parts=False):
        bpy.ops.wm.read_factory_settings(use_empty=True); s.shot = shot; sc = s.sc = bpy.context.scene; bpy.context.preferences.edit.keyframe_new_interpolation_type = "LINEAR"; t0 = time.time()
        sc.render.engine = "CYCLES"; c = sc.cycles; c.samples = spp; c.use_adaptive_sampling = True; c.adaptive_threshold = .02; c.adaptive_min_samples = max(4, spp // 2); c.use_denoising = denoise; c.denoiser = "OPENIMAGEDENOISE"; c.denoising_prefilter = "FAST"; c.denoising_input_passes = "RGB_ALBEDO_NORMAL"; c.use_light_tree = True
        c.max_bounces = 6; c.transparent_max_bounces = 10; c.transmission_bounces = 5; c.diffuse_bounces = 2; c.glossy_bounces = 2; c.caustics_reflective = False; c.caustics_refractive = False; c.sample_clamp_indirect = 3; c.blur_glossy = .5
        r = sc.render; r.resolution_x = W; r.resolution_y = int(round(W / 2.384 / 2)) * 2; r.film_transparent = False; r.use_persistent_data = True; r.fps = 24; sc.cycles_curves.shape = "RIBBONS"; sc.cycles_curves.subdivisions = 2; r.use_motion_blur = mblur; r.motion_blur_shutter = .5; r.motion_blur_position = "CENTER"; sc.frame_start, sc.frame_end = 0, 612; vl = bpy.context.view_layer; vl.use_pass_z = True; vl.use_pass_environment = True; i = r.image_settings; i.media_type = "MULTI_LAYER_IMAGE"; i.color_depth = "16"; i.exr_codec = "ZIP"; sc.view_settings.view_transform = "Raw"
        z = s.z = np.load(C + "anim.npz"); s.f0 = int(z["fr"][0])
        q = np.load(C + "body_mesh.npz"); s.body = cached("body", q["F"], q["V0"], [body_mat()], sub=1); H.fattr(s.body.data, "fing", q["fing"]); q = np.load(C + "serwal_mesh.npz"); s.serwal = cached("serwal", q["F"], q["V0"], [cloth_mat("serwal", (.030, .036, .062), rough=.85, trans=0., crumple=.004)], sub=2, uv=None); uvs = q["rest"][q["F"][q["F"] >= 0]][:, [0, 2]]; l = s.serwal.data.uv_layers.new(name="uv"); l.uv.foreach_set("vector", uvs.astype(np.float32).ravel())
        q = np.load(C + "daraa_mesh.npz"); s.daraa = cached("daraa", q["F"], q["V0"], [cloth_mat("daraa", (.056, .128, .250), (.040, .097, .204), C + "daraa_tex.png", (float(q["half_w"]), float(q["length"])), rough=.74, sheen=.26, trans=.06, crease=.0008, crumple=.0018, iron=(C + "bazin_h.png", *[float(v) for v in np.load(C + "bazin_h.npy")]))], uv=q["uv"].reshape(-1, 2), sub=cloth_sub); q = np.load(C + "hawli_mesh.npz"); s.hawli = cached("hawli", q["F"], q["V0"], [cloth_mat("hawli", (.58, .50, .37), (.49, .41, .29), rough=.88, sheen=.16, trans=.22, crease=.0004, crumple=.0006, hmap=(C + "hawli_h.png", 2.0, .28, .0022), fringe=(float(q["uv"][..., 0].max()), .062, .0095))], uv=q["uv"].reshape(-1, 2), sub=cloth_sub + (shot == "face")); s.crinkle(s.hawli, C + "hawli_h.png", 2.0, .28, .0062)
        if shot == "face": s.no_tail(q)
        s.sword, s.sparts = takouba.build(); s.sword.rotation_mode = "QUATERNION"; q0 = None
        for k, f in enumerate(z["fr"]):
            if f < -1: continue
            M = M4(z["swR"][k], z["swP"][k]); qn = M.to_quaternion(); qn = qn if q0 is None or qn.dot(q0) >= 0 else -qn; q0 = qn; s.sword.location = M.translation; s.sword.rotation_quaternion = qn; s.sword.keyframe_insert("location", frame=int(f)); s.sword.keyframe_insert("rotation_quaternion", frame=int(f))
        if terrain:
            sm = sand_mat(FALL_FACE if shot == "face" else FALL)
            for n in ("near", "far"): q = np.load(C + "terr_%s.npz" % (n + ("_b" if n == "far" and shot == "back" else "_f" if shot == "face" else ""))); bulk_mesh("terr_" + n, q["V"], q["F"], sm)
        s.head = H.Head(n_hair=hair, n_fuzz=fuzz, hair=hair > 0, subd=head_subd, maps=C + "skin"); S_, T_, hb = hair_sim.anchor(); s.S_, s.T_, s.hb = S_, T_, hb; s.hg = np.load(C + "hair_guides.npy", mmap_mode="r") if hair else None; hr = s.head.root; hr.rotation_mode = "QUATERNION"; hr.scale = (S_ / .01,) * 3; s.HD, s.HX = s.smooth_head(z); q0 = None
        for k, f in enumerate(z["fr"]):
            if f < -1: continue
            R, X = s.HD[k], s.HX[k]; M = M4(R, X + R @ (T_ - hb)); qn = M.to_quaternion(); qn = qn if q0 is None or qn.dot(q0) >= 0 else -qn; q0 = qn; hr.location = M.translation; hr.rotation_quaternion = qn; hr.keyframe_insert("location", frame=int(f)); hr.keyframe_insert("rotation_quaternion", frame=int(f))
        s.neck_weights()
        w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = s.bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND"); en = w.node_tree.nodes.new("ShaderNodeTexEnvironment"); en.image = bpy.data.images.load(C + "sky_world.hdr"); w.node_tree.links.new(en.outputs[0], bg.inputs[0]); bg.inputs[1].default_value = 1.; nt = w.node_tree; e2 = nt.nodes.new('ShaderNodeTexEnvironment'); e2.image = bpy.data.images.load(C + 'sky_cam_%s.hdr' % shot); e2.interpolation = 'Cubic'; b2 = nt.nodes.new('ShaderNodeBackground'); nt.links.new(e2.outputs[0], b2.inputs[0]); lp = nt.nodes.new('ShaderNodeLightPath'); mx = nt.nodes.new('ShaderNodeMixShader');
        if shot == "face":                                                                       # Blender reads an equirect half a turn round from sky.uv(); behind him that hid the Milky Way's heart
            tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Rotation'].default_value = (0, 0, math.pi); nt.links.new(tc.outputs['Generated'], mp.inputs['Vector']); [nt.links.new(mp.outputs[0], q_.inputs['Vector']) for q_ in (en, e2)]
        nt.links.new(lp.outputs['Is Camera Ray'], mx.inputs[0]); nt.links.new(bg.outputs[0], mx.inputs[1]); nt.links.new(b2.outputs[0], mx.inputs[2]); ow = next(n for n in nt.nodes if n.type == 'OUTPUT_WORLD'); nt.links.new(mx.outputs[0], ow.inputs[0]); w.cycles.sampling_method = "MANUAL"; w.cycles.sample_map_resolution = 256
        for o in sc.objects: n = o.name; o.pass_index = 2 if n.startswith(("hair", "brow", "lash")) else 3 if n.startswith(("daraa", "hawli", "serwal")) else 4 if n.startswith("terr") else 6 if n.startswith("body") else 7 if n.startswith(("eyecoat", "tear", "iris", "pupil")) else 1       # kinds of surface, see passes.KEEP
        for o in s.sparts: o.pass_index = 5
        cam = s.cam = bpy.data.cameras.new("c"); s.co = bpy.data.objects.new("c", cam); sc.collection.objects.link(s.co); sc.camera = s.co; cam.sensor_width = cams.SENSOR; cam.clip_start = .01; cam.clip_end = 9000; cam.dof.use_dof = True; s.co.rotation_mode = "QUATERNION"; s.lamps = light.Rig(s, shot); s.acting = None; s.parts = None
        if parts: import passes; os.makedirs(H.ROOT + "/out/parts", exist_ok=True); s.parts = passes.setup(sc, H.ROOT + "/out/parts/")
        print("scene built in %.1f s" % (time.time() - t0), flush=True)

    @staticmethod
    def crinkle(o, img, L, W, amt):
        """gathers the gauze for real: displaces the refined mesh by the height map"""
        im = bpy.data.images.load(img); im.colorspace_settings.name = "Non-Color"; tx = bpy.data.textures.new("crinkle", "IMAGE"); tx.image = im; tx.extension = "REPEAT"; me = o.data; uv = me.uv_layers["uv"]; q = np.empty(len(me.loops) * 2, np.float32); uv.uv.foreach_get("vector", q); q = q.reshape(-1, 2) / np.array([L, W], np.float32); l = me.uv_layers.new(name="uvh"); l.uv.foreach_set("vector", q.astype(np.float32).ravel()); m = o.modifiers.new("crinkle", "DISPLACE"); m.texture = tx; m.texture_coords = "UV"; m.uv_layer = "uvh"; m.strength = amt; m.mid_level = .42; me.uv_layers["uv"].active = True

    @staticmethod
    def smooth_head(z):
        from scipy.ndimage import gaussian_filter1d
        D = gaussian_filter1d(z["headR"].astype(float), 1., axis=0); U, _, Vt = np.linalg.svd(D); return U @ Vt, gaussian_filter1d(z["headX"].astype(float), 1., axis=0)

    # ---- the neck follows the chest: linear blend skinning in head space
    def neck_weights(s):
        b = np.load(C + "body.npz"); nm = [str(q) for q in b["bones"]]; s.nb = [nm.index(n) for n in ("spine01", "neck01", "neck02", "neck03", "head")]; s.rest_h = b["head"]
        V = s.head.k.N; h = V[:, 1] - (-6.9 - .20 * (V[:, 2] - 6.)); u = np.clip(1 + h / 9.0, 0, 1) * 4; w = np.zeros((len(V), 5)); lo = np.minimum(np.floor(u).astype(int), 3); fr = u - lo; fr = fr * fr * (3 - 2 * fr); w[np.arange(len(V)), lo] = 1 - fr; w[np.arange(len(V)), lo + 1] = fr; s.nw = w; s.nmask = np.where(w[:, 4] < .9999)[0]

    def neck(s, k):
        D, X = s.z["D"][k][s.nb].astype(float), s.z["X"][k][s.nb].astype(float); h = s.rest_h[s.nb]; Rh, Xh = s.HD[k], s.HX[k]; W = s.nw[s.nmask]; A = np.array([[1., 0, 0], [0, 0, -1], [0, 1, 0]])
        def f(V):
            V = V.copy(); P = V[s.nmask] @ A.T * s.S_ + s.T_; out = sum(W[:, i:i + 1] * ((P - h[i]) @ D[i].T + X[i]) for i in range(4)) + W[:, 4:] * ((P - s.hb) @ Rh.T + Xh); loc = (out - Xh) @ Rh + s.hb; V[s.nmask] = ((loc - s.T_) / s.S_) @ A; return V
        return f

    def camera(s, f):
        fn = cams.back if s.shot == "back" else cams.face
        for g in (f - 1, f, f + 1):
            c = fn(g / 24.); M = M4(c["R"], c["c"]); s.co.location = M.translation; s.co.rotation_quaternion = M.to_quaternion(); s.co.keyframe_insert("location", frame=g); s.co.keyframe_insert("rotation_quaternion", frame=g)
        c = fn(f / 24.); s.cam.lens = c["lens"]; s.cam.dof.focus_distance = c["focus"]; s.cam.dof.aperture_fstop = c["fstop"]; return c

    def head_space(s, p, f):
        """world point -> head space (cm)"""
        R, X = s.HD[f - s.f0], s.HX[f - s.f0]; q = R.T @ (np.asarray(p, float) - X) + s.hb - s.T_; q = q / s.S_; return np.array([q[0], q[2], -q[1]])

    def no_tail(s, q):
        """close up, the loose end of the scarf would blow past out of focus and cut off from the rest: a smudge. It waits out of sight until the camera is far enough to see whose it is"""
        o = s.hawli; u = np.zeros(len(q["V0"])); u[q["F"].ravel()] = q["uv"][..., 0].ravel(); g = o.vertex_groups.new(name="tail"); g.add([int(i) for i in np.where(u > float(q["wrap"]) + .04)[0]], 1., "REPLACE"); m = o.modifiers.new("no_tail", "MASK"); m.vertex_group = "tail"; m.invert_vertex_group = True; m.show_render = False; o.modifiers.move(len(o.modifiers) - 1, 1)

    def frame(s, f, act=None, relight=False):
        if s.shot == "face": s.hawli.modifiers["no_tail"].show_render = f < 216
        import face, eyelook as EL
        t = f / 24.; s.sc.frame_set(f); cv = s.camview = s.camera(f); k = f - s.f0; h = s.head; c = s.head_space(cv["c"], f); m2 = (h.k.eyeL[:3] + h.k.eyeR[:3]) / 2; a = act or face.acting(t, c - m2 if s.shot == "face" else None); Rt = s.HD[k].T; face_ = s.shot == "face"
        def loc(d): b = Rt @ np.asarray(d, float); return (b[0], b[2], -b[1])
        if face_: W = EL.weights(t); pu, ember = EL.dynamics(t); m = light.face(t); lamps = [(loc(light.dirn(az, alt)), np.array(c_) * e * (1. if kd == "acc" else .45), an) for az, alt, c_, e, an, kd, st in m["full"] if kd in ("key", "acc")]; A, B_ = m["A"], m["B"]; glow = STAR[0] + STAR[1] * ember
        else: W, pu, ember = {"dark": 1.}, .55, 0.; lamps = [(loc(light.path(e, light.prog(e, t))), light.colour(e, t) * e["p"] * float(light.power(e, t)) * .45, .2) for e in light.active(t)]; A, B_, glow = (.5, .6, 1.), (.9, .92, 1.), .05
        if not relight:
            if s.hg is not None: h.hair.x = s.hg[min(f, 612)].astype(float); H.set_curves(h.hair_o, H.B(h.hair.strands()))
            h.update(a["w"], a["gaze"], a["verge"], pu * .575, neck=s.neck(k))
        env, key = light.mirrored(m) if face_ else ((), None); eL = np.array(cv["c"]) - (s.HD[k] @ (s.S_ * np.array([m2[0], -m2[2], m2[1]]) + s.T_ - s.hb) + s.HX[k]); h.look(W, pu, t, ember, 1 - float(ss(3.3, 4.4, t)), c, light.on_eyes(m, eL / np.linalg.norm(eL)) if face_ else np.ones(3), env, None if key is None else np.array(loc(key))); h.stars.update(lamps, c, glow, STAR[2], t, px=cv["lens"] / 36. * 1440. / np.linalg.norm(c - m2)); h.stars.o.hide_render = True; h.light(A, B_, 1.); s.lamps.set(f); s.sc.frame_set(f); return a

    def air(s, glow):
        """dust between him and the far dunes takes the colour of each flash"""
        for m in bpy.data.materials:
            if m.name.startswith('sand') and 'AIR' in m.node_tree.nodes: m.node_tree.nodes['AIR'].inputs[0].default_value = (*(np.array(HAZE) + glow), 1)

    def render(s, f, path):
        """parts: the light passes go to path (see passes.py), else one denoised picture"""
        if s.parts: s.parts.directory, s.parts.file_name = os.path.dirname(os.path.abspath(path)) + "/", os.path.basename(path)[:-4]; bpy.ops.render.render(write_still=False)
        else: s.sc.render.filepath = path; bpy.ops.render.render(write_still=True)

"""the film's cloth materials laid flat and photographed: height (metres), colour, roughness, metal, alpha. uv = metres on the pattern"""
import sys, os, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; sys.path.insert(0, S + "/tz/src")
import bpy, film, OpenEXR; C = film.C; O = S + "/gm/data/"
q = np.load(C + "daraa_mesh.npz"); hw, L = float(q["half_w"]), float(q["length"]); h = np.load(C + "hawli_mesh.npz"); Lh, Wh = float(h["uv"][..., 0].max()), .26


def bake(name, m, x0, x1, y0, y1, W):
    global sc
    H = int(round(W * (y1 - y0) / (x1 - x0))); sc = bpy.context.scene; [bpy.data.objects.remove(o) for o in list(bpy.data.objects)]; sc.render.engine = "CYCLES"; c = sc.cycles; c.samples = 9; c.use_adaptive_sampling = False; c.use_denoising = False; c.pixel_filter_type = "BOX"; c.filter_width = 1.; r = sc.render; r.resolution_x, r.resolution_y = W, H; r.resolution_percentage = 100; sc.view_settings.view_transform = "Raw"; r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_depth = "32"; r.image_settings.color_mode = "RGB"
    P = [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]; me = bpy.data.meshes.new("s"); me.from_pydata([(*p, 0) for p in P], [], [(0, 1, 2, 3)]); u = me.uv_layers.new(name="uv"); u.uv.foreach_set("vector", np.array(P, np.float32).ravel()); me.materials.append(m); o = bpy.data.objects.new("s", me); sc.collection.objects.link(o); cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = max(x1 - x0, y1 - y0); co = bpy.data.objects.new("c", cam); co.location = ((x0 + x1) / 2, (y0 + y1) / 2, 5); sc.collection.objects.link(co); sc.camera = co
    nt = m.node_tree; N = nt.nodes; out = next(n for n in N if n.type == "OUTPUT_MATERIAL"); last = out.inputs[0].links[0].from_node; bmp = next(n for n in N if n.type == "BUMP"); pr = next(n for n in N if n.type == "BSDF_PRINCIPLED"); em = N.new("ShaderNodeEmission"); s = {"height": bmp.inputs["Height"], "colour": pr.inputs["Base Color"], "rough": pr.inputs["Roughness"], "metal": pr.inputs["Metallic"]}
    if last.type == "MIX_SHADER" and any(i.is_linked and i.links[0].from_node.type == "BSDF_TRANSPARENT" for i in last.inputs): s["alpha"] = last.inputs[0]
    nt.links.new(em.outputs[0], out.inputs[0])
    for k, sock in s.items():
        for l in list(em.inputs[0].links): nt.links.remove(l)
        if sock.is_linked: nt.links.new(sock.links[0].from_socket, em.inputs[0])
        else:
            v = sock.default_value; v = tuple(v)[:3] if hasattr(v, "__len__") else (v,) * 3; em.inputs[0].default_value = (*v, 1); print(name, k, "constant", v); np.save(O + "bake_%s_%s.npy" % (name, k), np.array(v, np.float32)); continue
        p = "/tmp/film_bake_%s.exr" % name; r.filepath = p; bpy.ops.render.render(write_still=True); f = OpenEXR.File(p); a = f.channels(); a = (a["RGB"].pixels if "RGB" in a else np.stack([a[c_].pixels for c_ in "RGB"], -1)).astype(np.float32); np.save(O + "bake_%s_%s.npy" % (name, k), a if k == "colour" else a[..., 0]); print(name, k, a.shape, a.min(), a.max(), flush=True)


bpy.ops.wm.read_factory_settings(use_empty=True)
bake("daraa", film.cloth_mat("daraa", (.056, .128, .250), (.040, .097, .204), C + "daraa_tex.png", (hw, L), rough=.74, sheen=.26, trans=.06, crease=.0008, crumple=.0018, iron=(C + "bazin_h.png", *[float(v) for v in np.load(C + "bazin_h.npy")])), -hw - .005, hw + .005, -L - .005, L + .005, 2048)
bake("hawli", film.cloth_mat("hawli", (.58, .50, .37), (.49, .41, .29), rough=.88, sheen=.16, trans=.22, crease=.0004, crumple=.0006, hmap=(C + "hawli_h.png", 2.0, .28, .0022), fringe=(Lh, .062, .0095)), 0., Lh, 0., Wh, 4096)
bake("serwal", film.cloth_mat("serwal", (.030, .036, .062), rough=.85, trans=0., crumple=.004), -.25, .25, .15, .75, 768)
print(hw, L, Lh, Wh)

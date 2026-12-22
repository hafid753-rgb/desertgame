"""the film's two skins on plain balls of different sizes under one lamp from the side: light by how it faces the lamp.  -> data/skin_ball.npz     skin_ball.py [spp [head,body]]"""
import sys, os, numpy as np, bpy
S = __import__("os").environ["FILM_WORK"] + ""; spp = int(sys.argv[1]) if len(sys.argv) > 1 else 400; out = {}
R = (.35, .6, 1., 1.8, 3.5, 8.) if len(sys.argv) < 4 else (3.5,); W = 128 if len(sys.argv) < 4 else 256
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; c = sc.cycles; c.device = "CPU"; c.samples = spp; c.use_adaptive_sampling = False; c.use_denoising = False; c.max_bounces = 6; c.glossy_bounces = 2; c.diffuse_bounces = 2; c.transmission_bounces = 5; c.sample_clamp_indirect = 3; sc.render.threads_mode = "FIXED"; sc.render.threads = 2
sc.world = bpy.data.worlds.new("w"); sc.world.use_nodes = True; sc.world.node_tree.nodes["Background"].inputs[1].default_value = 0
sc.render.resolution_x = W * len(R); sc.render.resolution_y = W; v = sc.view_layers[0]; v.use_pass_diffuse_direct = v.use_pass_diffuse_indirect = v.use_pass_diffuse_color = v.use_pass_subsurface_direct = True
def mat(tag):
    m = bpy.data.materials.new(tag); m.use_nodes = True; b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED"); b.subsurface_method = "RANDOM_WALK_SKIN" if tag == "head" else "BURLEY"; k = b.inputs
    if tag == "head":
        k["Base Color"].default_value = (.22, .108, .062, 1); k["Roughness"].default_value = .5; k["Specular IOR Level"].default_value = .46; k["Subsurface Weight"].default_value = 1; k["Subsurface Scale"].default_value = .0030; k["Subsurface IOR"].default_value = 1.4; k["Subsurface Anisotropy"].default_value = .75; k["Coat Weight"].default_value = .07; k["Coat Roughness"].default_value = .24; k["Coat IOR"].default_value = 1.44; k["IOR"].default_value = 1.42
    else:
        k["Base Color"].default_value = (.265, .124, .068, 1); k["Roughness"].default_value = .5; k["Specular IOR Level"].default_value = .42; k["Subsurface Weight"].default_value = .35; k["Subsurface Scale"].default_value = .004
    k["Subsurface Radius"].default_value = (1, .36, .2); return m
su = bpy.data.lights.new("s", "SUN"); su.energy = np.pi; su.angle = .03; so = bpy.data.objects.new("s", su); sc.collection.objects.link(so); so.rotation_euler = (0, 0, 0)                 # from above (+z), strength so that a facing white sheet gives 1
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; co.rotation_euler = (np.pi / 2, 0, 0); co.location = (0, -5, 0)
obs = []; old = dict(np.load(S + "/gm/data/skin_ball.npz")) if len(sys.argv) > 2 else {}
for tag in sys.argv[2].split(",") if len(sys.argv) > 2 else ("head", "body"):
    m = mat(tag)
    # balls side by side, each drawn as big as its tile: one picture a size (the camera moves in)
    for r in R:
        for o in obs: bpy.data.objects.remove(o)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=128, ring_count=64, radius=r * .01); o = bpy.context.object; o.data.materials.append(m); bpy.ops.object.shade_smooth(); obs = [o]; cam.ortho_scale = 2.1 * r * .01; cam.clip_start = .001; sc.render.resolution_x = W
        sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"; sc.render.image_settings.file_format = "OPEN_EXR_MULTILAYER"; sc.render.filepath = "/tmp/film_ball.exr"; bpy.ops.render.render(write_still=True)
        import OpenEXR; g = {n.replace(".RGBA", "").replace(".RGB", ""): np.array(c_.pixels, np.float32) for q_ in OpenEXR.File("/tmp/film_ball.exr").parts for n, c_ in q_.channels.items()}
        if r == R[0] and tag == "head": print(list(g))
        f = lambda n: g[next(k for k in g if k.replace("ViewLayer.", "") in n)][..., :3]
        L = f(("Diffuse Direct", "DiffDir")) + f(("Diffuse Indirect", "DiffInd")); C = f(("Diffuse Color", "DiffCol")); y, x = np.mgrid[0:W, 0:W]; u = ((x + .5) / W - .5) * 2.1; z = (.5 - (y + .5) / W) * 2.1; q = u * u + z * z < .93 ** 2; b = np.clip(((z[q] + 1) / 2 * 40).astype(int), 0, 39); n = np.bincount(b, minlength=40); P = np.stack([np.bincount(b, L[q][:, i], 40) / np.maximum(n, 1) for i in range(3)], 1); K = np.stack([np.bincount(b, C[q][:, i], 40) / np.maximum(n, 1) for i in range(3)], 1); out["%s_%.2f" % (tag, r)] = P; out["%s_%.2f_c" % (tag, r)] = K; nv_ = np.sqrt(np.clip(1 - u * u - z * z, 0, 1)); base_ = np.array((.22, .108, .062) if tag == "head" else (.265, .124, .068)); vb = np.clip((nv_ * 40).astype(int), 0, 39); ok_ = u * u + z * z < .995; out["%s_%.2f_nv" % (tag, r)] = np.bincount(vb[ok_], (C / base_).mean(-1)[ok_], 40) / np.maximum(np.bincount(vb[ok_], minlength=40), 1); print(tag, r, "colour", C[W // 2 - 4:W // 2 + 4, W // 2 - 4:W // 2 + 4].mean((0, 1)).round(4), flush=True)
out = {**{k: v for k, v in old.items() if k not in ("R", "nl")}, **out}; np.savez(S + "/gm/data/skin_ball.npz", R=np.array((.35, .6, 1., 1.8, 3.5, 8.)), nl=(np.arange(40) + .5) / 20 - 1, **out); np.set_printoptions(linewidth=200, precision=3, suppress=True); nl = (np.arange(40) + .5) / 20 - 1
for tag in ("head", "body") if len(sys.argv) < 4 else ():
    print("==", tag, "light over white sheet: rows angle, columns ball radius cm, red | green | blue")
    for i in range(8, 39, 2): print("%5.2f " % nl[i], np.array([out["%s_%.2f" % (tag, r)][i, 0] for r in R]), np.array([out["%s_%.2f" % (tag, r)][i, 1] for r in R]), np.array([out["%s_%.2f" % (tag, r)][i, 2] for r in R]))

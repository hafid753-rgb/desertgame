"""A goniometer: the film's own materials on a flat sheet, lit by one lamp, seen from many angles.
usage: gonio.py sand|daraa|hawli|body out.npz"""
import sys, os, time, numpy as np
T = __import__("os").environ["FILM_WORK"] + "/tz"; sys.path.insert(0, T + "/src")
import bpy, film; from mathutils import Matrix, Vector
which, out = sys.argv[1:3]; C = film.C
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; c = sc.cycles; c.samples = 48; c.use_adaptive_sampling = False; c.use_denoising = False; c.max_bounces = 6; c.diffuse_bounces = 2; c.sample_clamp_indirect = 0
sc.render.resolution_x = 40; sc.render.resolution_y = 40; sc.render.use_persistent_data = True; sc.view_settings.view_transform = "Raw"; sc.render.image_settings.file_format = "OPEN_EXR"; sc.render.image_settings.color_depth = "32"; vl = bpy.context.view_layer
for k in ("diffuse_direct", "diffuse_color", "glossy_direct", "glossy_color"): setattr(vl, "use_pass_" + k, True)
sc.render.image_settings.media_type = "MULTI_LAYER_IMAGE"
if which == "sand": m = film.sand_mat(); Ds = (1., 2.4, 6., 30.)
elif which == "daraa": q = np.load(C + "daraa_mesh.npz"); m = film.cloth_mat("daraa", (.056, .128, .250), (.040, .097, .204), rough=.74, sheen=.26, trans=.06, crease=0., crumple=0.); Ds = (3.,)
elif which == "hawli": m = film.cloth_mat("hawli", (.58, .50, .37), (.49, .41, .29), rough=.88, sheen=.16, trans=.22, crease=0., crumple=0.); Ds = (3.,)
elif which == "body": m = film.body_mat(); Ds = (3.,)
h = 3.; me = bpy.data.meshes.new("s"); me.from_pydata([(-h, -h, 0), (h, -h, 0), (h, h, 0), (-h, h, 0)], [], [(0, 1, 2, 3)]); u = me.uv_layers.new(name="uv"); u.uv.foreach_set("vector", np.array([(-h, -h), (h, -h), (h, h), (-h, h)], np.float32).ravel() * .2); me.materials.append(m); o = bpy.data.objects.new("s", me); sc.collection.objects.link(o)
cam = bpy.data.cameras.new("c"); cam.type = "ORTHO"; cam.ortho_scale = .30; cam.clip_end = 100; co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; co.rotation_mode = "QUATERNION"
l = bpy.data.lights.new("l", "SUN"); l.energy = 1.; l.angle = .03; lo = bpy.data.objects.new("l", l); sc.collection.objects.link(lo); lo.rotation_mode = "QUATERNION"
import OpenEXR
VE = [4, 8, 14, 22, 35, 55, 82]; LE = [4, 8, 14, 20, 27, 40, 60, 86] + ([-8, -20, -40, -70] if which in ("daraa", "hawli") else []); PH = [0, 30, 60, 90, 120, 150, 180]; R = np.zeros((len(Ds), len(VE), len(LE), len(PH), 3, 3)); t0 = time.time(); p = "/tmp/film_gonio_%s.exr" % which; d = lambda e, a: Vector((np.cos(np.radians(e)) * np.cos(np.radians(a)), np.cos(np.radians(e)) * np.sin(np.radians(a)), np.sin(np.radians(e))))
for i, D in enumerate(Ds):
    for j, ve in enumerate(VE):
        v = d(ve, 0); co.location = v * D; co.rotation_quaternion = v.to_track_quat("Z", "Y")
        for k, le in enumerate(LE):
            for n, ph in enumerate(PH):
                lo.rotation_quaternion = d(le, ph).to_track_quat("Z", "Y"); sc.render.filepath = p; bpy.ops.render.render(write_still=True); f = OpenEXR.File(p); q = {}
                for part in f.parts:
                    for kk, vv in part.channels.items(): q[kk.split(".", 1)[-1] if kk.startswith("ViewLayer") else kk] = vv.pixels[..., :3].reshape(-1, 3).mean(0) if vv.pixels.ndim == 3 else 0
                g = lambda *s: next((q[x] for x in q for y in s if y in x), np.zeros(3))
                if i == j == k == n == 0: print(list(q)[:12], flush=True)
                dc = g("DiffCol", "Diffuse Color"); dd = g("DiffDir", "Diffuse Direct"); R[i, j, k, n] = dc * dd, dc, g("GlossDir", "Glossy Direct") * g("GlossCol", "Glossy Color")
    print(which, D, round(time.time() - t0, 1), flush=True)
np.savez(out, R=R, D=Ds, VE=VE, LE=LE, PH=PH)

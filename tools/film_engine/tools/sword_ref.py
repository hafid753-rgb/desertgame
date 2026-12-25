"""the film's sword alone under one lamp, nothing else in the world: sword_ref.py frame W out.exr [spp]  (to test the game's metal by itself)"""
import sys, os
T = __file__.rsplit("/gm/", 1)[0] + "/tz"; sys.path.insert(0, T + "/src"); os.chdir(T)
import numpy as np, bpy, takouba, cams, light, head_bl as H; from mathutils import Matrix, Vector
f, W, out = int(sys.argv[1]), int(sys.argv[2]), sys.argv[3]; spp = int(sys.argv[4]) if len(sys.argv) > 4 else 128
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; c = sc.cycles; c.samples = spp; c.use_adaptive_sampling = False; c.use_denoising = False; r = sc.render; r.resolution_x = W; r.resolution_y = int(round(W / 2.384 / 2)) * 2; r.film_transparent = True; r.use_motion_blur = False; r.threads_mode = "FIXED"; r.threads = 2; i = r.image_settings; i.file_format = "OPEN_EXR"; i.color_depth = "32"; sc.view_settings.view_transform = "Raw"
z = np.load("cache/anim.npz"); k = f - int(z["fr"][0]); M4 = lambda R, t: Matrix(np.vstack([np.c_[np.asarray(R), np.asarray(t)], [0, 0, 0, 1]]).tolist())
root, parts = takouba.build(); root.matrix_world = M4(z["swR"][k], z["swP"][k]); w = bpy.data.worlds.new("w"); sc.world = w; w.use_nodes = True; bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND") if any(n.type == "BACKGROUND" for n in w.node_tree.nodes) else None
if bg: bg.inputs[1].default_value = 0.
l = bpy.data.lights.new("m", "SUN"); l.energy = .72; l.color = light.MOONC; l.angle = .03; o = bpy.data.objects.new("m", l); sc.collection.objects.link(o); o.rotation_mode = "QUATERNION"; o.rotation_quaternion = Vector(light.MOON).to_track_quat("Z", "Y")
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; q = cams.back(f / 24.); cam.sensor_width = cams.SENSOR; cam.clip_start = .01; cam.lens = q["lens"]; co.matrix_world = M4(q["R"], q["c"])
p = z["swR"][k] @ np.array([[0, 0, .92], [0, 0, -.1]]).T + np.asarray(z["swP"][k])[:, None]; p = (np.asarray(q["R"]).T @ (p - np.asarray(q["c"])[:, None])).T; u = p[:, 0] / -p[:, 2] * q["lens"] / 36 + .5; v = p[:, 1] / -p[:, 2] * q["lens"] / 36 * W / r.resolution_y + .5
r.use_border = True; r.use_crop_to_border = False; r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = max(u.min() - .02, 0), min(u.max() + .02, 1), max(v.min() - .03, 0), min(v.max() + .03, 1)
sc.render.filepath = out; bpy.ops.render.render(write_still=True); print("done", out)

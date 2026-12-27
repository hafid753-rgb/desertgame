"""quick clay movie of the back shot. usage: playblast.py out_dir t0 t1 step w"""
import sys, os, math, numpy as np, bpy
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import head_bl as H, dune, cams; from mathutils import Vector, Matrix
out, t0, t1, step, w = sys.argv[1], float(sys.argv[2]), float(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]); os.makedirs(out, exist_ok=True); C = H.ROOT + "/cache/"; z = np.load(C + "anim.npz"); b = np.load(C + "body.npz"); fr = z["fr"]; vid = z["vid"]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 5; sc.cycles.use_denoising = True; sc.render.resolution_x = w; sc.render.resolution_y = int(w / 2.388) // 2 * 2; sc.render.use_persistent_data = True; sc.view_settings.view_transform = "AgX"; sc.cycles.max_bounces = 2; sc.render.threads_mode = "FIXED"; sc.render.threads = int(os.environ.get("THREADS", 2))
F = b["F"][b["grp"] == "body"]; rm = np.full(len(b["P"]), -1); rm[vid] = np.arange(len(vid)); o = H.new_mesh("body", z["V"][0], [tuple(int(rm[i]) for i in f if i >= 0) for f in F], [H.plain("c", (.20, .11, .07), .5)])
g = np.concatenate([-np.geomspace(1.5, 12, 30)[::-1], np.linspace(-1.45, 1.45, 90), np.geomspace(1.5, 12, 30)]); GX, GY = np.meshgrid(g, g); GZ = dune.crest(GX, GY) - dune.dent(GX, GY); n = len(g); H.new_mesh("g", np.stack([GX, GY, GZ], -1).reshape(-1, 3), [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(n - 1) for j in range(n - 1)], [H.plain("s", (.50, .38, .26), .8)])
cl = []; cols = {"daraa": (.10, .30, .58), "hawli": (.66, .58, .44)}
for nm in cols: q = np.load(C + nm + "_sim.npz"); ob = H.new_mesh(nm, q["V"][0], [tuple(int(i) for i in f) for f in q["F"]], [H.plain(nm, cols[nm], .8)]); m = ob.modifiers.new("s", "SUBSURF"); m.levels = m.render_levels = 1; cl.append((ob, q["V"]))
def box(x0, x1, y0, y1, z0, z1): V = [(x, y, q) for x in (x0, x1) for y in (y0, y1) for q in (z0, z1)]; return V, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
V, Fs = [], []
for bx in ((-.024, .024, -.003, .003, .055, .90), (-.05, .05, -.010, .010, .043, .062), (-.013, .013, -.011, .011, -.055, .045), (-.022, .022, -.018, .018, -.085, -.050)): a, f = box(*bx); Fs += [tuple(i + len(V) for i in q) for q in f]; V += a
sw = H.new_mesh("sw", np.array(V), Fs, [H.plain("m", (.6, .6, .65), .3, inp={"Metallic": 1.})], smooth=False)
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True; bg = next(q for q in wd.node_tree.nodes if q.type == "BACKGROUND"); bg.inputs[0].default_value = (.10, .16, .34, 1); bg.inputs[1].default_value = .8
l = bpy.data.lights.new("l", "SUN"); l.energy = 3; l.angle = .03; lo = bpy.data.objects.new("l", l); sc.collection.objects.link(lo); lo.rotation_mode = "QUATERNION"; lo.rotation_quaternion = Vector((-.62, -.62, .46)).to_track_quat("Z", "Y")
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.sensor_width = cams.SENSOR; cam.clip_start = .02
for i, f in enumerate(range(round(t0 * 24), round(t1 * 24), step)):
    p = "%s/%04d.png" % (out, i)
    if os.path.exists(p): continue
    k = f - fr[0]; H.set_verts(o, z["V"][k]); [H.set_verts(ob, Vs[k]) for ob, Vs in cl]; M = np.eye(4); M[:3, :3] = z["swR"][k]; M[:3, 3] = z["swP"][k]; sw.matrix_world = Matrix(M.tolist()); c = cams.back(f / 24); M = np.eye(4); M[:3, :3] = c["R"]; M[:3, 3] = c["c"]; co.matrix_world = Matrix(M.tolist()); cam.lens = c["lens"]; sc.render.filepath = p; bpy.ops.render.render(write_still=True)

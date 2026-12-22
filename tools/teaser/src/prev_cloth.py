"""clay sheet of body + simulated clothes. usage: prev_cloth.py out.jpg view names t t t ..."""
import sys, math, numpy as np, bpy
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import head_bl as H, dune; from mathutils import Vector, Matrix; from PIL import Image
TAG = ([a[4:] for a in sys.argv if a.startswith("tag=")] + [""])[0]; out, view, names, ts = sys.argv[1], sys.argv[2], sys.argv[3].split(","), [float(x) for x in sys.argv[4:] if not x.startswith("tag=")]; C = H.ROOT + "/cache/"; z = np.load(C + "anim.npz"); b = np.load(C + "body.npz"); fr = z["fr"]; vid = z["vid"]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 8; sc.cycles.use_denoising = True; RES = 420 if len(ts) > 3 else 760; sc.render.resolution_x = sc.render.resolution_y = RES; sc.render.use_persistent_data = True; sc.view_settings.view_transform = "AgX"
F = b["F"][b["grp"] == "body"]; rm = np.full(len(b["P"]), -1); rm[vid] = np.arange(len(vid)); o = H.new_mesh("body", z["V"][0], [tuple(int(rm[i]) for i in f if i >= 0) for f in F], [H.plain("c", (.30, .17, .11), .5)])
import pc2
if hasattr(pc2, "read"):
    try: SV = pc2.read(C + "serwal.pc2")[0]; SQ = np.load(C + "serwal_mesh.npz"); so = H.new_mesh("serwal", SV[0], [tuple(int(i) for i in f if i >= 0) for f in SQ["F"]], [H.plain("sw", (.04, .045, .07), .8)])
    except Exception as e: print(e); SV = None
else: SV = None
g = np.linspace(-2, 2, 161); GX, GY = np.meshgrid(g, g); GZ = dune.crest(GX, GY) - dune.dent(GX, GY); n = 161; H.new_mesh("g", np.stack([GX, GY, GZ], -1).reshape(-1, 3), [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(n - 1) for j in range(n - 1)], [H.plain("s", (.55, .40, .25), .8)])
cl = []; cols = {"daraa": (.16, .38, .62), "hawli": (.62, .50, .30)}
for nm in names:
    q = np.load(C + nm + TAG + "_sim.npz"); ob = H.new_mesh(nm, q["V"][0], [tuple(int(i) for i in f) for f in q["F"]], [H.plain(nm, cols.get(nm, (.5, .5, .5)), .8)]); m = ob.modifiers.new("s", "SUBSURF"); m.levels = m.render_levels = 1; cl.append((ob, q["V"]))
def box(x0, x1, y0, y1, z0, z1): V = [(x, y, q) for x in (x0, x1) for y in (y0, y1) for q in (z0, z1)]; return V, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
V, Fs = [], []
for bx in ((-.024, .024, -.003, .003, .055, .90), (-.05, .05, -.010, .010, .043, .062), (-.013, .013, -.011, .011, -.055, .045), (-.022, .022, -.018, .018, -.085, -.050)): a, f = box(*bx); Fs += [tuple(i + len(V) for i in q) for q in f]; V += a
sw = H.new_mesh("sw", np.array(V), Fs, [H.plain("m", (.6, .6, .65), .3, inp={"Metallic": 1.})], smooth=False)
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True; bg = next(q for q in wd.node_tree.nodes if q.type == "BACKGROUND"); bg.inputs[0].default_value = (.5, .6, .8, 1); bg.inputs[1].default_value = .4
l = bpy.data.lights.new("l", "SUN"); l.energy = 3; l.angle = .1; lo = bpy.data.objects.new("l", l); sc.collection.objects.link(lo); lo.rotation_euler = (math.radians(50), 0, math.radians(35))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 50
VW = {"back": ((-.7, 2.6, 1.0), (-.05, -.15, .55)), "side": ((-2.8, -.2, .75), (0, -.15, .55)), "front": ((.35, -2.8, .7), (-.05, -.1, .45)), "left": ((2.8, -.2, .75), (0, -.15, .55)), "close": ((-.5, 1.4, .8), (-.1, -.15, .45)), "fclose": ((.25, -1.7, .75), (0., -.1, .45))}
c, T = VW[view]; co.location = c; co.rotation_euler = (Vector(T) - Vector(c)).to_track_quat("-Z", "Y").to_euler(); ims = []
for t in ts:
    i = int(np.argmin(abs(fr / 24 - t))); H.set_verts(o, z["V"][i]); SV is not None and H.set_verts(so, SV[i]); [H.set_verts(ob, Vs[min(i, len(Vs) - 1)]) for ob, Vs in cl]; M = np.eye(4); M[:3, :3] = z["swR"][i]; M[:3, 3] = z["swP"][i]; sw.matrix_world = Matrix(M.tolist()); sc.render.filepath = out + "_t.png"; bpy.ops.render.render(write_still=True); ims.append(Image.open(out + "_t.png").convert("RGB"))
k = min(6 if RES < 500 else 3, len(ims)); W = Image.new("RGB", (RES * k, RES * ((len(ims) + k - 1) // k))); [W.paste(im, (RES * (i % k), RES * (i // k))) for i, im in enumerate(ims)]; W.save(out, quality=88)

"""contact sheet of the performance (clay). usage: prev_anim.py out.jpg view t t t ..."""
import sys, math, numpy as np, bpy
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import head_bl as H, dune; from mathutils import Vector, Matrix; from PIL import Image
out, view, ts = sys.argv[1], sys.argv[2], [float(x) for x in sys.argv[3:]]; z = np.load(H.ROOT + "/cache/anim.npz"); b = np.load(H.ROOT + "/cache/body.npz"); fr = z["fr"]; vid = z["vid"]
bpy.ops.wm.read_factory_settings(use_empty=True); sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.samples = 8; sc.cycles.use_denoising = True; sc.render.resolution_x = 420; sc.render.resolution_y = 420; sc.render.use_persistent_data = True; sc.view_settings.view_transform = "AgX"
F = b["F"][b["grp"] == "body"]; rm = np.full(len(b["P"]), -1); rm[vid] = np.arange(len(vid)); o = H.new_mesh("body", z["V"][0], [tuple(int(rm[i]) for i in f if i >= 0) for f in F], [H.plain("c", (.45, .28, .2), .5)])
g = np.linspace(-2, 2, 81); GX, GY = np.meshgrid(g, g); GZ = dune.crest(GX, GY); n = 81; gm = H.new_mesh("g", np.stack([GX, GY, GZ], -1).reshape(-1, 3), [(i * n + j, i * n + j + 1, (i + 1) * n + j + 1, (i + 1) * n + j) for i in range(n - 1) for j in range(n - 1)], [H.plain("s", (.55, .40, .25), .8)])
def box(x0, x1, y0, y1, z0, z1): V = [(x, y, q) for x in (x0, x1) for y in (y0, y1) for q in (z0, z1)]; return V, [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)]
V, Fs = [], []
for bx in ((-.024, .024, -.003, .003, .055, .90), (-.085, .085, -.012, .012, .043, .060), (-.013, .013, -.011, .011, -.055, .045), (-.028, .028, -.024, .024, -.095, -.055)): a, f = box(*bx); Fs += [tuple(i + len(V) for i in q) for q in f]; V += a
sw = H.new_mesh("sw", np.array(V), Fs, [H.plain("m", (.6, .6, .65), .3, inp={"Metallic": 1.})], smooth=False)
wd = bpy.data.worlds.new("w"); sc.world = wd; wd.use_nodes = True; bg = next(q for q in wd.node_tree.nodes if q.type == "BACKGROUND"); bg.inputs[0].default_value = (.5, .6, .8, 1); bg.inputs[1].default_value = .5
l = bpy.data.lights.new("l", "SUN"); l.energy = 3; l.angle = .1; lo = bpy.data.objects.new("l", l); sc.collection.objects.link(lo); lo.rotation_euler = (math.radians(50), 0, math.radians(35))
cam = bpy.data.cameras.new("c"); co = bpy.data.objects.new("c", cam); sc.collection.objects.link(co); sc.camera = co; cam.lens = 50
VW = {"back": ((-.7, 2.6, 1.0), (-.05, -.15, .55)), "side": ((-2.8, -.2, .75), (0, -.15, .55)), "front": ((.35, -2.8, .7), (-.05, -.1, .45)), "left": ((2.8, -.2, .75), (0, -.15, .55)), "hand": ((-1.0, .75, .95), (-.36, -.10, .62)), "close": ((-.5, 1.4, .8), (-.1, -.15, .45))}
c, T = VW[view]; co.location = c; co.rotation_euler = (Vector(T) - Vector(c)).to_track_quat("-Z", "Y").to_euler(); ims = []
for t in ts:
    i = int(np.argmin(abs(fr / 24 - t))); H.set_verts(o, z["V"][i]); M = np.eye(4); M[:3, :3] = z["swR"][i]; M[:3, 3] = z["swP"][i]; sw.matrix_world = Matrix(M.tolist()); sc.render.filepath = out + "_t.png"; bpy.ops.render.render(write_still=True); ims.append(Image.open(out + "_t.png").convert("RGB"))
k = min(6, len(ims)); W = Image.new("RGB", (420 * k, 420 * ((len(ims) + k - 1) // k))); [W.paste(im, (420 * (i % k), 420 * (i // k))) for i, im in enumerate(ims)]; W.save(out, quality=88)

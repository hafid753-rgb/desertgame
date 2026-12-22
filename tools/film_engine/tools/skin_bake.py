"""the colour of his head's skin exactly as the film's material makes it (paint, freckles, blotches, hollows), into the pictures the game reads
-> proj/game/film/data/skin_face.tex, skin_head.tex, rough_...   skin_bake.py [size]"""
import sys, os, struct, time, numpy as np
S = __import__("os").environ["FILM_WORK"] + ""; T = S + "/tz"; D = S + "/gm/proj/game/film/data/"; W = int(sys.argv[1]) if len(sys.argv) > 1 else 1024
sys.path.insert(0, T + "/src"); import bpy, film; os.chdir(T); t0 = time.time()
F = film.Film("back", 480, 1, hair=60, parts=True, denoise=False); F.frame(477); sc = bpy.context.scene
sk = bpy.data.objects["skin"]; imgs = {}; was = {}
for m in sk.data.materials:
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"); e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(b.inputs["Base Color"].links[0].from_socket, e.inputs[0]); was[m.name] = (nt, b, out, e)
    im = bpy.data.images.new("bake_" + m.name, 2048, 2048, float_buffer=True); im.colorspace_settings.name = "Non-Color"; tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = im; nt.nodes.active = tn; imgs[m.name] = im
for o in bpy.data.objects: o.select_set(False)
sk.select_set(True); bpy.context.view_layer.objects.active = sk; print("uv maps", [u.name for u in sk.data.uv_layers]); sk.data.uv_layers.active = sk.data.uv_layers["uv"] if "uv" in sk.data.uv_layers else sk.data.uv_layers.active; sc.cycles.samples = 16; sc.cycles.use_denoising = False
for m in [q for q in sk.modifiers]: print("modifier", m.name, m.type)
def bake(tag):
    bpy.ops.object.bake(type="EMIT", margin=12, use_clear=True); o = {}
    for n, im in imgs.items(): a = np.empty(2048 * 2048 * 4, np.float32); im.pixels.foreach_get(a); o[n] = a.reshape(2048, 2048, 4)[::-1, :, :3].copy(); print(tag, n, "mean where painted", o[n][o[n].sum(-1) > 0].mean(0).round(4), round(time.time() - t0), "s", flush=True)
    return o
for nt, b, out, e in was.values(): nt.links.new(e.outputs[0], out.inputs["Surface"])
col = bake("colour")
for nt, b, out, e in was.values():
    q = nt.nodes.new("ShaderNodeCombineXYZ")
    for i, n in enumerate(("Roughness", "Specular IOR Level", "Coat Weight")):
        s_ = b.inputs[n]
        if s_.links: nt.links.new(s_.links[0].from_socket, q.inputs[i])
        else: q.inputs[i].default_value = s_.default_value
    nt.links.new(q.outputs[0], e.inputs[0])
rou = bake("rough, spec, coat"); np.savez(S + "/gm/data/skin_bake.npz", **{k: v.astype(np.float16) for k, v in col.items()}, **{k + "_r": v.astype(np.float16) for k, v in rou.items()})
import cv2
def tex(name, a): a = np.asarray(a, np.float32); h, w, c = a.shape; b = open(D + name + ".tex", "wb"); b.write(struct.pack("<III", w, h, c)); a.astype(np.float16).tofile(b); b.close(); print(name, a.shape)
for n in col:
    old = np.fromfile(D + n + ".tex", np.float16, offset=12).reshape(1024, 1024, 3).astype(np.float32); a = cv2.resize(col[n], (1024, 1024), interpolation=cv2.INTER_AREA); m = a.sum(-1) > .02; print(n, "old", old[m].mean(0).round(4), "new", a[m].mean(0).round(4)); cv2.imwrite("/tmp/film_bake_%s.png" % n, np.clip(np.concatenate([old, a], 1) * 2, 0, 1)[..., ::-1] ** (1 / 2.2) * 255); tex(n, cv2.resize(col[n], (W, W), interpolation=cv2.INTER_AREA) if W != 2048 else col[n])

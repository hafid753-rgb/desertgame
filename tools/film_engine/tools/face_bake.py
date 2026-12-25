"""his skin as fine as the close-up shows it: colour, roughness, shine and coat exactly as the film's material makes them for the face shot
face_bake.py [size]  -> data/face/bake.npz   (bpyenv)"""
import sys, os, time, numpy as np
S = os.environ["FILM_WORK"]; T = S + "/tz"; W = int(sys.argv[1]) if len(sys.argv) > 1 else 4096
sys.path.insert(0, T + "/src"); import bpy, film; os.chdir(T); t0 = time.time()
F = film.Film("face", 480, 1, hair=60, parts=True, denoise=False); F.frame(120); sc = bpy.context.scene; print("ready %.0f s" % (time.time() - t0), flush=True)
sk = bpy.data.objects["skin"]; imgs, was = {}, {}
for m in sk.data.materials:
    nt = m.node_tree; b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED"); out = next(n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"); e = nt.nodes.new("ShaderNodeEmission"); nt.links.new(b.inputs["Base Color"].links[0].from_socket, e.inputs[0]); w = W if "face" in m.name else 1024
    im = bpy.data.images.new("bake_" + m.name, w, w, float_buffer=True); im.colorspace_settings.name = "Non-Color"; tn = nt.nodes.new("ShaderNodeTexImage"); tn.image = im; nt.nodes.active = tn; imgs[m.name] = im; was[m.name] = (nt, b, out, e)
for o in bpy.data.objects: o.select_set(False)
sk.select_set(True); bpy.context.view_layer.objects.active = sk; sk.data.uv_layers.active = sk.data.uv_layers["uv"]; sc.cycles.use_denoising = False
def bake(tag, n):
    sc.cycles.samples = n; bpy.ops.object.bake(type="EMIT", margin=16, use_clear=True); o = {}
    for k, im in imgs.items(): w = im.size[0]; a = np.empty(w * w * 4, np.float32); im.pixels.foreach_get(a); o[k] = a.reshape(w, w, 4)[::-1, :, :3].astype(np.float16); print(tag, k, w, o[k][o[k].sum(-1) > 0].astype(np.float32).mean(0).round(4), "%.0f s" % (time.time() - t0), flush=True)
    return o
for nt, b, out, e in was.values(): nt.links.new(e.outputs[0], out.inputs["Surface"])
col = bake("colour", 4)
for nt, b, out, e in was.values():
    q = nt.nodes.new("ShaderNodeCombineXYZ")
    for i, n in enumerate(("Roughness", "Specular IOR Level", "Coat Weight")):
        s_ = b.inputs[n]
        if s_.links: nt.links.new(s_.links[0].from_socket, q.inputs[i])
        else: q.inputs[i].default_value = s_.default_value
    nt.links.new(q.outputs[0], e.inputs[0])
rou = bake("rough, shine, coat", 4); np.savez(S + "/gm/data/face/bake.npz", **col, **{k + "_r": v for k, v in rou.items()})
me = sk.data; print({a.name: (a.domain, a.data_type) for a in me.attributes})
at = {}
for n in ("film", "margin", "under", "canth", "lashline", "matte", "wet", "flush", "comp"):
    a = me.attributes.get(n)
    if a and a.domain == "POINT" and a.data_type == "FLOAT": v = np.empty(len(a.data), np.float32); a.data.foreach_get("value", v); at[n] = v; print(n, v.min(), v.max())
fo = bpy.data.objects["film"]; a = fo.data.attributes["film"]; v = np.empty(len(a.data), np.float32); a.data.foreach_get("value", v); nr = np.empty(len(a.data) * 3, np.float32); fo.data.attributes["nrm"].data.foreach_get("vector", nr); at["film"] = v; at["film_n"] = nr.reshape(-1, 3); at["film_used"] = F.head.film.used; np.savez(S + "/gm/data/face/attr.npz", **at); print("film", v.shape, v.max(), {o.name: len(o.data.vertices) if o.type == "MESH" else o.type for o in bpy.data.objects if o.type in ("MESH", "CURVES")})

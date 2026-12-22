"""One film frame taken out of the film's own scene: every mesh as Cycles sees it
(refined, displaced, posed), in world space, plus the hair strands and the camera.
usage: export_frame.py OUTDIR frame [frame ...]   (hair=60000 sub=1)"""
import sys, os, time, numpy as np
T = __import__("os").environ["FILM_WORK"] + "/tz"
sys.path.insert(0, T + "/src"); import bpy, film, cams, light
out = sys.argv[1]; fr = [int(a) for a in sys.argv[2:] if "=" not in a]; kw = {k: int(v) for k, v in (a.split("=") for a in sys.argv[2:] if "=" in a)}
os.makedirs(out, exist_ok=True); t0 = time.time()
F = film.Film("back", W=1920, spp=1, hair=kw.get("hair", 60000), terrain=False, parts=False, denoise=False); print("built", round(time.time() - t0, 1), flush=True)
for o in bpy.data.objects:
    for m in o.modifiers:
        if m.type == "SUBSURF": m.levels = m.render_levels if kw.get("sub", 1) else 0


def grab(o, dg):
    ev = o.evaluated_get(dg); me = ev.to_mesh(); n = len(me.vertices)
    if n == 0: ev.to_mesh_clear(); return None
    M = np.array(ev.matrix_world); V = np.empty(n * 3, np.float32); me.vertices.foreach_get("co", V); V = V.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]
    L = len(me.loops); vi = np.empty(L, np.int32); me.loops.foreach_get("vertex_index", vi); N = np.empty(L * 3, np.float32); me.corner_normals.foreach_get("vector", N); N = N.reshape(-1, 3) @ np.linalg.inv(M[:3, :3]); N /= np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-9)
    me.calc_loop_triangles(); t = len(me.loop_triangles); tl = np.empty(t * 3, np.int32); me.loop_triangles.foreach_get("loops", tl); tp = np.empty(t, np.int32); me.loop_triangles.foreach_get("polygon_index", tp); mi = np.empty(len(me.polygons), np.int32); me.polygons.foreach_get("material_index", mi)
    d = dict(V=V.astype(np.float32), loop=vi, N=N.astype(np.float32), tri=tl.reshape(-1, 3), mat=mi[tp], mats=np.array([m.name if m else "" for m in me.materials]))
    if me.uv_layers: u = np.empty(L * 2, np.float32); (me.uv_layers.get("uv") or me.uv_layers[0]).uv.foreach_get("vector", u); d["uv"] = u.reshape(-1, 2)
    for a in ("fing", "phi", "matte", "margin", "canth", "comp", "lashline", "flush"):
        q = me.attributes.get(a)
        if q and q.domain == "POINT" and q.data_type == "FLOAT": v = np.empty(n, np.float32); q.data.foreach_get("value", v); d["a_" + a] = v
    ev.to_mesh_clear(); return d


for f in fr:
    F.frame(f); dg = bpy.context.evaluated_depsgraph_get(); dg.update(); res = {}
    for o in bpy.context.scene.objects:
        if o.type == "MESH" and not o.hide_render and not o.name.startswith(("streak", "terr")):
            d = grab(o, dg)
            if d: [res.__setitem__(o.name + "|" + k, v) for k, v in d.items()]
        elif o.type == "CURVES":
            c = o.data; P = np.empty(len(c.position_data) * 3, np.float32); c.position_data.foreach_get("vector", P); M = np.array(o.evaluated_get(dg).matrix_world); k = len(P) // 3 // len(c.curves); P = P.reshape(-1, 3) @ M[:3, :3].T + M[:3, 3]; R = np.empty(len(P), np.float32); c.attributes["radius"].data.foreach_get("value", R); s = np.linalg.norm(M[:3, 0]); res[o.name + "|P"] = P.reshape(-1, k, 3).astype(np.float32); res[o.name + "|R"] = (R.reshape(-1, k) * s).astype(np.float32); res[o.name + "|mat"] = np.array(c.materials[0].name)
    c = cams.back(f / 24.); res["cam|c"], res["cam|R"], res["cam|k"] = c["c"], c["R"], np.array([c["lens"], c["focus"], c["fstop"]]); np.savez(out + "/f%04d.npz" % f, **res); print(f, round(time.time() - t0, 1), sorted({k.split("|")[0]: 1 for k in res}), flush=True)

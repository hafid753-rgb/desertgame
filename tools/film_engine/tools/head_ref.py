"""the film's own frame, a part of it, lit by one lamp at a time, with all of his hair
usage: head_ref.py frame W spp x0 x1 y0 y1 name [lamps] -> ref/<name>_<lamp>.exr (full-size picture, black outside the part)"""
import sys, os, time
T = __import__("os").environ["FILM_WORK"] + "/tz"; O = T + "/../gm/ref/"
sys.path.insert(0, T + "/src"); import bpy, film, light
os.chdir(T); f, W, SPP, x0, x1, y0, y1 = map(int, sys.argv[1:8]); name = sys.argv[8]; want = sys.argv[9].split(",") if len(sys.argv) > 9 else ["all", "sky", "moon", "fill", "fire"]
F = film.Film("back", W, SPP, hair=60000, parts=True, denoise=False); R = F.lamps; r = bpy.context.scene.render; H = r.resolution_y * r.resolution_percentage // 100; t0 = time.time()
F.frame(f); r.use_border = True; r.use_crop_to_border = False; r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0 / W, x1 / W, 1 - y1 / H, 1 - y0 / H; print("size", W, H, "part", x0, x1, y0, y1, flush=True)
bg, moon, fill, fire = F.bg.inputs[1].default_value, R.moon.data.energy, R.fill.data.energy, [(o.data.energy, o.hide_render) for o in R.fl]
for k in want:
    al = k == "all"; F.bg.inputs[1].default_value = bg if k in ("all", "sky") else 0.; R.moon.data.energy = moon if k in ("all", "moon") else 0.; R.moon.hide_render = k not in ("all", "moon"); R.fill.data.energy = fill if k in ("all", "fill") else 0.; R.fill.hide_render = k not in ("all", "fill")
    for o, (e, h) in zip(R.fl, fire): o.data.energy = e if k in ("all", "fire") else 0.; o.hide_render = h or k not in ("all", "fire")
    F.render(f, O + "%s_%s.exr" % (name, k)); print(k, round(time.time() - t0), "s", flush=True)

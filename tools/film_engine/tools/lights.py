"""the film's own frame lit by one lamp at a time, to match them one by one in the engine
usage: lights.py W SPP frame [frame ...] -> ref/l0440_sky.exr, _moon, _fill, _fire"""
import sys, os, time
T = __import__("os").environ["FILM_WORK"] + "/tz"; O = T + "/../gm/ref/"
sys.path.insert(0, T + "/src"); import bpy, film, light
os.chdir(T); W, SPP = int(sys.argv[1]), int(sys.argv[2]); F = film.Film("back", W, SPP, hair=6000, parts=True, denoise=False); R = F.lamps; t0 = time.time()
for f in map(int, sys.argv[3:]):
    F.frame(f); keep = dict(bg=F.bg.inputs[1].default_value, moon=R.moon.data.energy, fill=R.fill.data.energy, fire=[(o.data.energy, o.hide_render) for o in R.fl])
    for k in ("sky", "moon", "fill", "fire"):
        p = O + "l%04d_%s.exr" % (f, k)
        if os.path.exists(p) or (k == "fire" and max(e for e, h in keep["fire"]) <= 0): continue
        F.bg.inputs[1].default_value = keep["bg"] if k == "sky" else 0.; R.moon.data.energy = keep["moon"] if k == "moon" else 0.; R.moon.hide_render = k != "moon"; R.fill.data.energy = keep["fill"] if k == "fill" else 0.; R.fill.hide_render = k != "fill"
        for o, (e, h) in zip(R.fl, keep["fire"]): o.data.energy = e if k == "fire" else 0.; o.hide_render = h or k != "fire"
        F.render(f, p); print(f, k, round(time.time() - t0), flush=True)
    F.bg.inputs[1].default_value = keep["bg"]; R.moon.data.energy = keep["moon"]; R.moon.hide_render = False; R.fill.data.energy = keep["fill"]; R.fill.hide_render = False
    for o, (e, h) in zip(R.fl, keep["fire"]): o.data.energy, o.hide_render = e, h

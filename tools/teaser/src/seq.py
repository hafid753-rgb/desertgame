"""renders a run of frames to EXR, skipping the ones already there (safe to stop and start again).
usage: seq.py outdir shot first last step W SPP [key=value ...]"""
import sys, time, os
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import film
out, shot, a, b, st, W, SPP = sys.argv[1], sys.argv[2], *[int(x) for x in sys.argv[3:8]]; ex = {k: eval(v) for k, v in (q.split("=") for q in sys.argv[8:])}; os.makedirs(out, exist_ok=True); P = out + "/%s_%04d.exr"
todo = [f for f in range(a, b + 1, st) if not os.path.exists(P % (shot[0], f))]; print("to do", len(todo), flush=True)
if todo:
    F = film.Film(shot, W, SPP, **ex); T = time.time()
    for i, f in enumerate(todo):
        if os.path.exists(P % (shot[0], f)): continue
        F.frame(f); tmp = out + "/.%s_%04d_%d.exr" % (shot[0], f, os.getpid()); F.render(f, tmp); os.replace(tmp, P % (shot[0], f)); print("frame", f, "%.1f s, mean %.1f" % (time.time() - T, (time.time() - T) / (i + 1)), flush=True)
print("done", flush=True)

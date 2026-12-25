"""usage: still.py out.exr shot frame[,frame] W SPP [key=value ...]"""
import sys, time
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import film
out, shot, frs, W, SPP = sys.argv[1], sys.argv[2], [int(round(float(x))) for x in sys.argv[3].split(",")], int(sys.argv[4]), int(sys.argv[5]); ex = {k: eval(v) for k, v in (a.split("=") for a in sys.argv[6:])}
F = film.Film(shot, W, SPP, **ex)
for f in frs:
    t = time.time(); F.frame(f); t1 = time.time(); F.render(f, out % f if "%" in out else out); print("frame", f, "pose %.1f s render %.1f s" % (t1 - t, time.time() - t1), flush=True)

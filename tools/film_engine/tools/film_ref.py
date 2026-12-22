"""the film's own picture taken apart, to lay the engine's beside: film_ref.py frame W -> ref/look_FFFF_W.npz (geo + sky, with air and fire, finished), no grain"""
import sys, numpy as np, cv2
S = __import__("os").environ["FILM_WORK"] + ""; sys.path.insert(0, S + "/tz/src"); import comp, fx
f, W = int(sys.argv[1]), int(sys.argv[2]); H = int(round(W / 2.384 / 2)) * 2; H = 806 if W == 1920 else H; comp.OUT = (W, H); p = S + "/tz/fin19/b_%04d.exr" % f; t = f / 24.
rgb, z, m = comp.fetch(p, "back", t); m1 = m[..., None]; st = comp.stars("back", t, W, H, 4.2) * m1; dp = comp.deep("back", t, W, H) * m1; base = rgb + st + dp; full = comp.air_and_fire(np.clip(base, 0, None), z, m1, "back", t); fin = comp.print_back(full * 6., t)
np.savez(S + "/gm/ref/look_%04d_%d.npz" % (f, W), **{k: np.asarray(v, np.float32) for k, v in dict(rgb=rgb, z=np.minimum(z, 1e6), m=m, stars=st, deep=dp, full=full, fin=fin, T=comp._air[0]).items()}); cv2.imwrite(S + "/gm/ref/look_%04d_%d.png" % (f, W), (np.clip(fin, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1]); print(f, W, H, "rgb", rgb.mean((0, 1)), "full", full.mean((0, 1)), "fin", fin.mean((0, 1)))

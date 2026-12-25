"""adds the share of the wide lamp (part|F) to a traced frame without tracing the rest again: lampshare.py f"""
import sys; sys.path.insert(0, __file__.rsplit("/", 1)[0]); from transfer3 import *
for f in sys.argv[1].split(","):
    z = np.load(D + "f%04d.npz" % int(f)); d = parts(z, BODY); sc, col = scene_of(d); u = dict(np.load(D + "u%04d.npz" % int(f)))
    for a in ("daraa", "hawli", "serwal", "body", "skin"):
        N = vnormal(d[a])
        for side, s in (("", 1),) + ((("_b", -1),) if a in ("daraa", "hawli") else ()): u[a + side + "|F"] = lamp(sc, d[a]["V"], N * s).astype(np.float32); print(f, a + side, u[a + side + "|F"].mean().round(3), flush=True)
    np.savez(D + "u%04d.npz" % int(f), **u)

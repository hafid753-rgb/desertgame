"""EXRs -> finished pictures. usage: post.py indir outdir first last step W H procs [face|back]"""
import sys, os, time, numpy as np, cv2
sys.path.insert(0, __file__.rsplit("/", 1)[0])
import light; CUTF, END = light.CUTF, 612                                                                              # past END nothing is rendered in 3D: the desert is dark, only his stars are left (to 628)


def one(a):
    src, dst, f, W, H = a; import comp; cv2.setNumThreads(1); comp.OUT = (W, H); sh = "face" if f < CUTF else "back"; p = "%s/%s_%04d.exr" % (src, sh[0], f); o = "%s/%04d.png" % (dst, f)
    if f <= END:
        if not os.path.exists(p): return f, "missing"
        if os.path.exists(o) and os.path.getmtime(o) > os.path.getmtime(p): return f, "kept"
    img = comp.finish_tail(f) if f > END else comp.finish_face(p, f) if sh == "face" else comp.finish_back(p, f); t = f / 24.; ss = comp.ss; k = float(ss(0., .55, t)); out = 1 - float(ss(25.95, 26.18, t)); img = comp.grain(np.nan_to_num(img) * k, f) * out; cv2.imwrite(o, (np.clip(img, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1], [cv2.IMWRITE_PNG_COMPRESSION, 2]); return f, "ok"


if __name__ == "__main__":
    import multiprocessing as mp
    src, dst, a, b, st, W, H, n = sys.argv[1], sys.argv[2], *[int(x) for x in sys.argv[3:9]]; os.makedirs(dst, exist_ok=True); T = time.time(); r = {}
    with mp.get_context("spawn").Pool(n) as P:
        for i, (f, s) in enumerate(P.imap_unordered(one, [(src, dst, f, W, H) for f in range(a, b + 1, st)])):
            r[s] = r.get(s, 0) + 1
            if i % 25 == 24: print(i + 1, "%.0f s" % (time.time() - T), flush=True)
    print(r, "%.0f s" % (time.time() - T))

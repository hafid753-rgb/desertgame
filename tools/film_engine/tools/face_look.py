"""The engine's finished close-up beside the finished film: face_look.py PREFIX out.jpg frame ... [crop=x0,y0,x1,y1] [w=960]   (bpyenv; film above, engine below)"""
import sys, os, numpy as np, cv2
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/gm/tools"); from cmp import raw
K = dict(a.split("=") for a in sys.argv[3:] if "=" in a); F = [int(a) for a in sys.argv[3:] if a.isdigit()]; W = int(K.get("w", 960)); out = []; srgb = lambda x: np.where(x <= .0031308, 12.92 * x, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)
for f in F:
    p = sys.argv[1] + "_%04d" % f; a = raw(p if os.path.exists(p + ".raw") else sys.argv[1])[..., :3]; a = srgb(np.clip(a, 0, 1)) * 255; b = cv2.imread(S + "/gm/ref/face/%04d.png" % f)[..., ::-1].astype(np.float32); H = round(806 * W / 1920); s = lambda q: cv2.resize(q.astype(np.float32), (W, H), interpolation=cv2.INTER_AREA) if q.shape[1] != W or q.shape[0] != H else q.astype(np.float32); a, b = s(a), s(b); l = lambda q: q @ [.2126, .7152, .0722]; g = lambda q: cv2.GaussianBlur(q, (0, 0), 6 * W / 960.)
    if "crop" in K: x0, y0, x1, y1 = [float(v) for v in K["crop"].split(",")]; c = lambda q: q[int(y0 * H):int(y1 * H), int(x0 * W):int(x1 * W)]
    else: c = lambda q: q
    k_ = S + "/gm/ref/face/ix_%04d.npy" % f
    if not os.path.exists(k_):                                       # what every pixel of the film shows (1 skin, 2 hair, 3 cloth, 4 sand, 5 sword, 6 hands and feet, 7 eyes)
        import OpenEXR
        for q in OpenEXR.File(S + "/tz/fin19/f_%04d.exr" % f).parts:
            if "ix" in q.header.get("name", "") or any(n.startswith("ix") for n in q.channels): np.save(k_, np.asarray(next(v for n, v in q.channels.items() if n.endswith("V") or n.startswith("ix")).pixels, np.float32))
    z = np.load(k_); ix = c(cv2.resize(z, (W, H), interpolation=cv2.INTER_NEAREST)); a, b = c(a), c(b); print("-- %d  whole picture engine %s film %s  gap %.1f of 255 (soft %.1f)  like %.3f" % (f, a.mean((0, 1)).round(1), b.mean((0, 1)).round(1), np.abs(a - b).mean(), np.abs(g(a) - g(b)).mean(), np.corrcoef(l(a).ravel(), l(b).ravel())[0, 1]))
    for n, m in (("skin", abs(ix - 1) < .01), ("eyes", abs(ix - 7) < .01), ("hair", abs(ix - 2) < .01), ("cloth", abs(ix - 3) < .01), ("sand", abs(ix - 4) < .01), ("sword", abs(ix - 5) < .01), ("body", abs(ix - 6) < .01), ("behind", ix < .5)):
        if m.sum() > 50: print("   %-6s %7d px engine %s film %s gap %.1f" % (n, m.sum(), a[m].mean(0).round(1), b[m].mean(0).round(1), np.abs(a - b)[m].mean()))
    q = np.concatenate([b, a], 0)
    out.append(q)
cv2.imwrite(sys.argv[2], np.concatenate(out, 1).clip(0, 255).astype(np.uint8)[..., ::-1], [1, 94])

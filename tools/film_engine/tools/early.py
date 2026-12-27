"""His sitting still, before the cut: the same lists of points as take.py made for the sword shot, for frames 0-305 of the film.   early.py   (bpyenv)  ->  proj/game/film/data/early/
What the lens cannot see is let glide instead of flutter: nobody sees it, and it costs nothing to keep."""
import sys, os, json, numpy as np
S = os.environ["FILM_WORK"]; C = S + "/tz/cache/"; D = S + "/gm/proj/game/film/data/"; O = D + "early/"; sys.path[:0] = [S + "/gm/tools", S + "/tz/src"]; os.makedirs(O, exist_ok=True)
import pc2
from scipy.ndimage import gaussian_filter1d, minimum_filter1d
F0, F1 = 0, 305; man = json.load(open(D + "boy/boy.json")); rows = {r["f"]: r for r in json.load(open(S + "/gm/data/face/frames.json"))}; put = lambda n, a, t: np.asarray(a).astype(t).tofile(O + n + ".buf"); keys, boxes = [], []


def unseen(V, more=.18):                                           # frames x points: outside the picture, with some room, for ten frames round
    out = np.zeros(V.shape[:2], bool)
    for i in range(len(V)):
        c = rows[min(F0 + i, max(rows))]["cam"]; v = (V[i] - np.array(c["c"])) @ np.array(c["R"]).reshape(3, 3); fo = c["lens"] / 36.; z = np.maximum(-v[:, 2], 1e-3); m = .012 * fo / z; x, y = v[:, 0] / z * fo, v[:, 1] / z * fo; out[i] = (v[:, 2] > -.02) | (abs(x) > .5 + more * .5 + m) | (abs(y) > .21 + more * .5 + m)
    return minimum_filter1d(out.astype(np.uint8), 11, axis=0).astype(bool)


def glide(V):                                                      # over a run of frames in which a point is not seen it goes straight from where it was to where it will be
    out = unseen(V); n = 0
    for p in np.where(out.any(0))[0]:
        o = out[:, p].astype(int); e = np.diff(np.r_[0, o, 0]); a, b = np.where(e == 1)[0], np.where(e == -1)[0] - 1
        for i, j in zip(a, b):
            if j - i < 6: continue
            u = np.linspace(0, 1, j - i + 1)[:, None]; p0, p1 = V[i, p].copy(), V[j, p].copy(); p1 = V[j, p] if j < len(V) - 1 or not o[-1] else V[i:j + 1, p].mean(0); p0 = V[i, p] if i > 0 else (V[j, p] if j < len(V) - 1 else V[:, p].mean(0)); V[i:j + 1, p] = p0 + (p1 - p0) * u; n += j - i + 1
    return n / V.shape[0] / V.shape[1]


for j, n in enumerate(("daraa", "hawli", "serwal", "body")):
    V, s = pc2.read(C + n + ".pc2"); V = np.array(V[F0 - int(s):F1 + 1 - int(s)], np.float32); r = glide(V); assert V.shape[1] == man["parts"][n]["coarse"][1]; lo, hi = V.min((0, 1)), V.max((0, 1)); sz = np.maximum(hi - lo, 1e-6); k = np.rint((V - lo) / sz * 65535).astype(np.uint16); keys.append(np.concatenate([k, np.full(k.shape[:2] + (1,), j, np.uint16)], -1)); boxes.append(np.repeat(np.stack([lo, sz])[None], len(V), 0)); print(n, V.shape, "not seen: %.0f %%" % (r * 100), "one step %.4f mm" % (sz.max() / 65535 * 1e3), flush=True)
np.concatenate(keys, 1).tofile(O + "keys.buf"); put("boxes", np.stack(boxes, 1), np.float32); z = np.load(C + "anim.npz"); k0 = int(z["fr"][0]); kk = np.arange(F0, F1 + 1) - k0
g3 = gaussian_filter1d(z["headR"].astype(float), 1., axis=0); U_, _, Vt = np.linalg.svd(g3); HD = U_ @ Vt; HX = gaussian_filter1d(z["headX"].astype(float), 1., axis=0); hb = np.array(man["head_rest"]["hb"]); bz = np.load(C + "body.npz"); nm = [str(q) for q in bz["bones"]]; nb = [nm.index(n) for n in ("spine01", "neck01", "neck02", "neck03", "head")]; hj = bz["head"][nb]
B = np.zeros((len(kk), 5, 3, 4)); Dn, Xn = z["D"][kk][:, nb].astype(float), z["X"][kk][:, nb].astype(float); B[:, :, :, :3] = Dn; B[:, :, :, 3] = Xn - np.einsum("fbij,bj->fbi", Dn, hj); B[:, 4, :, :3] = HD[kk]; B[:, 4, :, 3] = HX[kk] - np.einsum("fij,j->fi", HD[kk], hb); put("bones", B, np.float32)
put("sword", np.concatenate([z["swR"][kk].reshape(-1, 9), z["swP"][kk]], 1), np.float32); put("head", np.concatenate([HD[kk].reshape(-1, 9), HX[kk]], 1), np.float32); print("sword moves by", np.ptp(z["swP"][kk], axis=0), "head by", np.ptp(HX[kk], axis=0))
import kidgeo, head_guides
kid = kidgeo.Kid(C + "kid.npz"); h = head_guides.make(kid); g = np.load(C + "hair_guides.npy", mmap_mode="r"); L = (np.asarray(g[F0:F1 + 1]) - h.rest[None]).astype(np.float32); s = np.abs(L).max((1, 2, 3)); q = np.rint(L / s[:, None, None, None] * 32767).astype(np.int16); np.concatenate([q, np.zeros(q.shape[:-1] + (1,), np.int16)], -1).tofile(O + "guides.buf"); put("guides_s", s, np.float32); print("locks", L.shape, "lean up to cm", s.max().round(2))
hm = np.load(C + "hawli_mesh.npz"); json.dump(dict(first=F0, last=F1, tail=float(hm["wrap"]) + .04, tail_from=216), open(O + "early.json", "w")); print(open(O + "early.json").read(), {f: round(os.path.getsize(O + f) / 1e6, 1) for f in sorted(os.listdir(O))})

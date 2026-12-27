"""one eye very large. usage: closeup.py out.png frame W SPP [R|L] [key=value ...]"""
import sys, numpy as np, cv2, time
sys.path.insert(0, __file__.rsplit("/", 1)[0]); D = __file__.rsplit("/", 2)[0]
import film, comp, mathutils, head_bl as H
out, f, W, SPP, e = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), sys.argv[5]; ex = {k: eval(v) for k, v in (q.split("=") for q in sys.argv[6:])}; wide = ex.pop("wide", 3.3)
F = film.Film("face", W, SPP, hair=ex.pop("hair", 8000), fuzz=0, mblur=False, **ex); sc = F.sc; r = sc.render; H_ = r.resolution_y; sc.cycles.adaptive_threshold = .01
def box(e, wide):
    cv = F.camview; E = F.head.eyes[e]; m = sc.objects["HEAD"].matrix_world; q = E.c + E.axis() * (E.zl - .05); w = np.array(m @ mathutils.Vector(H.B(q).tolist())); v = cv["R"].T @ (w - cv["c"]); fo = cv["lens"] / 36 * W; x, y, R = -v[0] / v[2] * fo + W / 2, v[1] / v[2] * fo + H_ / 2, .00575 * F.S_ / .01 / -v[2] * fo; return max(x - wide * R, 0), max(y - .72 * wide * R, 0), min(x + wide * R, W), min(y + .72 * wide * R, H_)
if __name__ == "__main__":
    F.frame(f); x0, y0, x1, y1 = box(e, wide); r.use_border = True; r.use_crop_to_border = False; r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = x0 / W, x1 / W, 1 - y1 / H_, 1 - y0 / H_; t = time.time(); F.render(f, D + "/out/c.exr"); img = np.clip(comp.finish_face(D + "/out/c.exr", f), 0, 1) * 255; cv2.imwrite(out, img[int(y0):int(y1), int(x0):int(x1)].astype(np.uint8)[..., ::-1]); print("render %.1f s" % (time.time() - t), int(x1 - x0), int(y1 - y0))

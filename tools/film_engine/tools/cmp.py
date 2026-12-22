"""engine frame beside the film's: cmp.py raw frame kind(diff|col|light|gloss|emit) out.jpg [exposure]"""
import sys, numpy as np, cv2, OpenEXR
S = __import__("os").environ["FILM_WORK"] + ""


def raw(p):
    b = open(p + ".raw", "rb").read(); w, h, f = np.frombuffer(b[:12], np.int32); a = np.frombuffer(b[12:], np.float16 if f == 15 else np.uint8).reshape(h, w, 4).astype(np.float32); return a if f == 15 else a / 255.


def film(f, d="fin19", lamp=None):
    e = OpenEXR.File(S + "/gm/ref/l%04d_%s.exr" % (f, lamp) if lamp else S + "/tz/%s/b_%04d.exr" % (d, f)); o = {}
    for q in e.parts:
        for k, v in q.channels.items(): o[k] = np.nan_to_num(v.pixels.astype(np.float32), posinf=1e10)
    return o


def fit(a, W, H): return cv2.resize(a, (W, H), interpolation=cv2.INTER_AREA) if a.shape[1] != W else a


if __name__ == "__main__":
    a = raw(sys.argv[1]); f = int(sys.argv[2]); kind = sys.argv[3]; out = sys.argv[4]; ex = float(sys.argv[5]) if len(sys.argv) > 5 else 6.; o = film(f, lamp=sys.argv[6] if len(sys.argv) > 6 else None); c = lambda k: o[k][..., :3]
    c_ = None
    T = dict(diff=lambda: c("dcol") * c("dlight"), col=lambda: c("dcol"), light=lambda: c("dlight"), gloss=lambda: c("glossd"), emit=lambda: c("emit"), all=lambda: c("dcol") * c("dlight") + c("glossd") + c("emit"))[kind](); H, W = a.shape[:2]
    if W > 1920: a = cv2.resize(a, (1920, 806), interpolation=cv2.INTER_AREA); H, W = a.shape[:2]
    T = fit(T, W, H); ix = cv2.resize(o["ix.V"], (W, H), interpolation=cv2.INTER_NEAREST); z = cv2.resize(o["z.V"], (W, H), interpolation=cv2.INTER_NEAREST); ix = np.where(np.abs(ix - np.rint(ix)) < .01, np.rint(ix), -1)
    c_ = fit(c("dcol"), W, H)
    for n, m in (("sand <3m", (ix == 4) & (z < 3)), ("sand 3-10", (ix == 4) & (z >= 3) & (z < 10)), ("sand 10-60", (ix == 4) & (z >= 10) & (z < 60)), ("sand 60-400", (ix == 4) & (z >= 60) & (z < 400)), ("sand >400", (ix == 4) & (z >= 400) & (z < 1e6)), ("robe", (ix == 3) & (c_[..., 2] > c_[..., 0] * 1.3)), ("scarf", (ix == 3) & (c_[..., 2] < c_[..., 0])), ("skin,hands", (ix == 1) | (ix == 6)), ("hair", ix == 2), ("sword", ix == 5)):
        if m.sum() > 20: A, B = a[m][:, :3], T[m]; k = B.sum(1) > np.percentile(B.sum(1), 70); d = B.sum(1) < np.percentile(B.sum(1), 30); print("%-12s %6d px  engine %s film %s  ratio %s | bright %s dark %s" % (n, m.sum(), A.mean(0).round(4), B.mean(0).round(4), (A.mean(0) / np.maximum(B.mean(0), 1e-6)).round(3), (A[k].mean(0) / np.maximum(B[k].mean(0), 1e-6)).round(2), (A[d].mean(0) / np.maximum(B[d].mean(0), 1e-6)).round(2)))
    tm = lambda x: (np.clip(x * ex, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8)[..., ::-1]; pic = np.concatenate([tm(T), tm(a[..., :3])], 0); cv2.imwrite(out, pic, [1, 92])

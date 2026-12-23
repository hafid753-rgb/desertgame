"""everything the film's finish needs, in small files the graphics card reads: stars, sky, meteor light curves, noise, mica, sand off the blade, wind"""
import os, sys, struct, json, numpy as np
S = os.environ["FILM_WORK"]; O = S + "/gm/proj/game/film/data/"; sys.path.insert(0, S + "/tz/src")
import cams, light as LT, sky as SK, fx, comp, terrain as TR
what = sys.argv[1:] or ["stars", "events", "mica", "pour", "wind", "chart", "cams", "sky"]; man = {}
def buf(name, a): a = np.ascontiguousarray(np.asarray(a, np.float32)); a.tofile(O + name + ".buf"); print(name, a.shape, round(a.nbytes / 1e6, 2), "MB", flush=True)
def tex(name, a): a = np.asarray(a, np.float32); a = a[..., None] if a.ndim == 2 else a; h, w, c = a.shape; b = open(O + name + ".tex", "wb"); b.write(struct.pack("<III", w, h, c)); a.astype(np.float16).tofile(b); b.close(); print(name, a.shape, flush=True)


if "stars" in what:                                                       # in the view's own axes, so nothing is turned while drawing
    s = SK.Sky(); k = s.mag <= 7.9; d = s.d[k] @ SK.tilt("back"); k2 = d[:, 2] > -.01; mg, c = s.mag[k][k2], s.col[k][k2]; f = .45 * comp.ss(3.5, 5.5, mg)[:, None]; c = c * (1 - f) + c.mean(1, keepdims=True) * f; fl = 1.7 * 10 ** (-.37 * (mg - 2.)) * (1 + 1.3 * comp.ss(3.0, 1.2, mg)) * (.45 + .55 * comp.ss(6.8, 4.6, mg)) * np.exp(-.10 / np.clip(d[k2][:, 2] + .02, .02, 1)); sg = np.clip(.62 + .12 * (3 - mg), .60, 1.3); buf("stars", np.concatenate([d[k2], s.ph[k][k2][:, None], c * fl[:, None], (sg * np.where(mg < 6, 1, -1))[:, None]], 1))
if "events" in what:                                                      # light curve and colour of each meteor, 240 a second; the noises that ruffle its train; the sparks of the great one
    E = fx.STORM; N = 1024; t = lambda e: e["t"] - .1 + np.arange(N) / 240.; P = np.stack([LT.power(e, t(e)) for e in E]); C = np.stack([np.array([LT.colour(e, q) for q in t(e)]) for e in E]); buf("ev_curve", np.concatenate([C, P[..., None]], -1)); T = [np.random.default_rng(q).normal(0, 1, 4096) for q in [7, 8, 9, 0]] + [np.random.default_rng(int(e["t"] * 10) + q).normal(0, 1, 4096) for e in E for q in (1, 2, 5, 3)]; buf("noise", np.stack(T))
    r = np.random.default_rng(77); o = []
    for tf, n in ((.62, 16), (1.42, 38), (1.72, 12), (2.05, 16)):
        for i in range(n): t0 = E[-1]["t"] + tf + r.uniform(-.02, .09); amp = r.uniform(.12, 1.) ** 2.4; fade = r.uniform(.10, .30) + .42 * amp * r.random(); v0 = r.uniform(.45, .97); td = r.uniform(.22, .9); lat = r.normal(0, .0085); drop = r.uniform(.002, .020); hot = r.random(); ph = r.uniform(0, 6.28); o.append([t0, amp, fade, v0, td, lat, drop, ph, 1., .50 + .34 * hot, .14 + .5 * hot, 0.])
    buf("sparks", o); man["events"] = [dict(t=e["t"], d=e["d"], a=list(e["a"]), b=list(e["b"]), via=list(e["via"]) if "via" in e else None, p=e["p"], great=bool(e.get("great"))) for e in E]
if "mica" in what:
    c = cams.back(12.); fx.mica("back", 12., c, np.full((604, 1440), 1e3)); m = fx._m; near = np.hypot(m["P"][:, 0], m["P"][:, 1]) < 11; buf("mica", np.concatenate([m["P"], m["s"][:, None], m["N"], np.zeros((len(m["P"]), 1))], 1)[near])
if "pour" in what:
    t = 20.; fx.pour(t, cams.back(t), np.full((604, 1440), 1e3)); b = fx._b; buf("pour", np.concatenate([b["x0"], b["te"][:, None], b["v0"], b["td"][:, None], np.stack([b["a"], b["ph"], b["soft"], b["a"] * 0], 1)], 1)); print("lets go", np.percentile(b["te"], (0, 50, 95, 100)).round(2))
if "wind" in what: H, T = fx.ground(); tex("wind_h", H); tex("wind_n", np.stack(T, -1)); print("grid", H.shape)
if "chart" in what:
    q = SK.chart(); r = []
    for m, n in enumerate(("dipper", "umi", "cass")):
        d, mag = q[n]
        for i in range(len(d)): r.append([*d[i], 23.55 + .16 * m + .105 * i, 10 ** (-.30 * (1.8 - np.log10(mag[i] / .84) / .095 - 2.)), i * 2.1, 0, 0])
    buf("chart", r)
if "cams" in what:                                                        # the sword shot's camera, 24 a second
    k = np.arange(300, 632); c = [cams.back(f / 24.) for f in k]; buf("cam_back", [[*q["c"], q["lens"], *q["R"][:, 0], q["focus"], *q["R"][:, 1], q["fstop"], *q["R"][:, 2], f] for q, f in zip(c, k)])
def rgbe(out):
    m = np.clip(out, 0, 6e4); ex = np.clip(np.ceil(np.log2(np.maximum(m.max(-1), 1e-9)) + 1e-6), -15, 16); sc = 2. ** (ex - 9); q = np.clip(np.rint(m / sc[..., None]), 0, 511).astype(np.uint32); return (q[..., 0] | q[..., 1] << 9 | q[..., 2] << 18 | (ex + 15).astype(np.uint32) << 27).astype("<u4")
def night(shot, az0, az, el1, el, W, H0, band=128):                         # airglow and Milky Way by direction, finished as in the film (comp.deep): azimuth from az0 over az, height from el1 down over el (degrees)
    import deepsky as DS
    out = np.zeros((H0, W, 3), np.float32); G0 = SK.E2G @ SK.E2W.T @ SK.tilt(shot); P = comp.DEEP[shot]; sb = 2
    for y in range(0, H0, band):
        n = min(band, H0 - y); e = np.radians(el1 - (np.arange(y * sb, (y + n) * sb) + .5) / (H0 * sb) * el); a = np.radians(az0 + (np.arange(W * sb) + .5) / (W * sb) * az); A, E_ = np.meshgrid(a, e); d = np.stack([np.cos(E_) * np.cos(A), np.cos(E_) * np.sin(A), np.sin(E_)], -1).astype(np.float32); q = d @ G0.T.astype(np.float32); g, s_ = (DS.look(q, k).reshape(n, sb, W, sb, 3).mean((1, 3)) for k in "gs"); d = d.reshape(n, sb, W, sb, 3).mean((1, 3)); d /= np.linalg.norm(d, axis=-1, keepdims=True); z = np.clip(d[..., 2:], -.02, 1)
        s_ = np.maximum(s_, 0); s_ = s_ * s_.max(-1, keepdims=True) ** .85; l = g.mean(-1, keepdims=True); g = np.clip(l + (g - l) * P["sat"], 0, None); q = np.clip(l, 1e-4, None); w = comp.ss(.10, .55, l); g = g * (q / .42) ** (P["p"] - 1) * ((1 - w) * np.array([.72, .90, 1.22]) + w * np.array([1.04, .98, .93])); ext = np.exp(-.055 / np.clip(z + .012, .012, 1)) ** np.array([.8, 1., 1.3])
        out[y:y + n] = (g * P["g"] + s_ * P["s"]) * ext + (SK.smooth(d, "face", comp.BASE["face"], 0.) if shot == "face" else SK.smooth(d * [-1, -1, 1], "back", .29, 0.))
    print("sky", shot, out.shape, out.mean((0, 1)), "max", out.max()); return out
if "sky" in what: rgbe(night("back", 0, 360, 90, 94, 8192, 2176)).tofile(O + "sky.rgbe")              # all round, 8192 wide
if "sky_face" in what:                                                    # what the close-up's lens sees, with smaller and smaller copies for when it is far out of focus: width, height, how many copies, then where it lies
    o = night("face", 38, 71, 14, 18, 4096, 1040); f = open(O + "sky_face.rgbe", "wb"); f.write(struct.pack("<IIIffff", 4096, 1040, 6, 38, 71, 14, 18))
    for i in range(6): f.write(rgbe(o).tobytes()); h, w = o.shape[0] // 2 * 2, o.shape[1] // 2 * 2; o = o[:h, :w].reshape(h // 2, 2, w // 2, 2, 3).mean((1, 3))
    s = SK.Sky(); k = s.mag <= 7.9; k &= s.d[:, 2] > -.01; d = s.d[k] @ SK.tilt("face"); mg, c = s.mag[k], s.col[k]; f = .45 * comp.ss(3.5, 5.5, mg)[:, None]; c = c * (1 - f) + c.mean(1, keepdims=True) * f; fl = 1.7 * 10 ** (-.37 * (mg - 2.)) * (1 + 1.3 * comp.ss(3.0, 1.2, mg)) * (.45 + .55 * comp.ss(6.8, 4.6, mg)) * np.exp(-.10 / np.clip(s.d[k][:, 2] + .02, .02, 1)); sg = np.clip(.62 + .12 * (3 - mg), .60, 1.3); az = np.degrees(np.arctan2(d[:, 1], d[:, 0])); el = np.degrees(np.arcsin(d[:, 2])); k2 = (az > 36) & (az < 111) & (el > -11) & (el < 15)
    buf("stars_face", np.concatenate([d, s.ph[k][:, None], c * fl[:, None], (sg * np.where(mg < 6, 1, -1))[:, None]], 1)[k2])
if "grain" in what:
    import cv2
    r = np.random.default_rng(9000); g = [cv2.GaussianBlur(np.tile(r.normal(0, 1, (512, 512)).astype(np.float32), (3, 3)), (0, 0), s)[512:1024, 512:1024] for s in (.62, .8, .8, .8)]; tex("grain", np.stack([q / q.std() for q in g], -1))
if man: json.dump(man, open(O + "look.json", "w"))

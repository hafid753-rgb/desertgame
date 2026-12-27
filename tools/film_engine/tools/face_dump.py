"""The film's close-up, frame by frame, as numbers: where every point of his face, lids, lashes, brows and tears is, how he holds his eyes, which lamps burn, what the lens does.
face_dump.py [first last]  -> data/face/{shape.npz, hairs.npz, frames.json}   (run with bpyenv; needs no picture, only the film's own code)"""
import sys, os, json, time, numpy as np
S = os.environ["FILM_WORK"]; sys.path.insert(0, S + "/tz/src"); O = S + "/gm/data/face/"; os.makedirs(O, exist_ok=True)
import bpy, film, light, eyelook as EL, head_bl as H, face, cams, hair_sim, states; C = film.C
a0, a1 = (int(sys.argv[1]), int(sys.argv[2])) if len(sys.argv) > 2 else (-1, 306); FR = list(range(a0, a1 + 1)); T0 = time.time()
bpy.ops.wm.read_factory_settings(use_empty=True)
F = film.Film.__new__(film.Film); F.shot = "face"; F.z = np.load(C + "anim.npz"); F.f0 = int(F.z["fr"][0]); F.S_, F.T_, F.hb = hair_sim.anchor(); F.HD, F.HX = film.Film.smooth_head(F.z); F.head = h = H.Head(hair=False, n_fuzz=0, subd=0, maps=C + "skin"); F.neck_weights(); print("head %.0f s" % (time.time() - T0), flush=True)
k = h.k; R0 = k.R0.astype(np.float32); m2 = (k.eyeL[:3] + k.eyeR[:3]) / 2; keep = {}; H.set_verts = lambda o, V: keep.__setitem__(o.name, np.array(V, np.float32)); H.set_curves = lambda o, P, R=None, vel=None: keep.__setitem__(o.name, np.array(P, np.float32)); H.fattr = lambda *q, **w: None; H.vcol = lambda *q, **w: None
unB = lambda P: np.stack([P[..., 0], P[..., 2], -P[..., 1]], -1) / H.CM                               # Blender metres in the head's frame -> the head's own centimetres
D = np.zeros((len(FR), len(R0), 3), np.float16); hairs = {}; rows = []; film_v = None
for j, f in enumerate(FR):
    t = f / 24.; cv = cams.face(t); i = f - F.f0; c = F.head_space(cv["c"], f); a = face.acting(t, c - m2); Rt = F.HD[i].T; loc = lambda d: (lambda b: [float(b[0]), float(b[2]), float(-b[1])])(Rt @ np.asarray(d, float))
    W = EL.weights(t); pu, ember = EL.dynamics(t); m = light.face(t); w = dict(a["w"]); keep.clear(); h.update(w, a["gaze"], a["verge"], pu * .575, neck=F.neck(i)); D[j] = h.V - R0
    for o, (P, b) in zip(h.lash_o, h.lash.eval(h.Vc, h.V)): hairs.setdefault("lash|" + o.name + "|" + b, []).append(P.astype(np.float32))
    for n, (o, b) in enumerate(zip(h.brow_o, h.brow)): hairs.setdefault("brow|%d" % n, []).append(b.eval(h.V, h.vn).astype(np.float32))
    for e in "LR": hairs.setdefault("tear|" + e, []).append(unB(keep["tear_" + e]).astype(np.float32))
    lid = {}
    for e in "LR":
        q = h.V[k.fine_of[k.loop[e + "up"]]]; q2 = h.V[k.fine_of[k.loop[e + "lo"]]]; o1 = np.argsort(q[:, 0]); o2 = np.argsort(q2[:, 0]); x = np.linspace(q[:, 0].min(), q[:, 0].max(), 24); lid[e] = dict(x0=float(x[0]), x1=float(x[-1]), up=np.interp(x, q[o1, 0], q[o1, 1]).round(5).tolist(), lo=np.interp(x, q2[o2, 0], q2[o2, 1]).round(5).tolist())
    eL = np.array(cv["c"]) - (F.HD[i] @ (F.S_ * np.array([m2[0], -m2[2], m2[1]]) + F.T_ - F.hb) + F.HX[i]); macro = 1 - float(EL.ss(3.3, 4.4, t)); EL.MACRO = macro; env, key = light.mirrored(m); E = light.on_eyes(m, eL / np.linalg.norm(eL)); s = states.air(W)
    rows.append(dict(f=f, cam=dict(c=np.asarray(cv["c"]).tolist(), R=np.asarray(cv["R"]).ravel().tolist(), lens=cv["lens"], focus=cv["focus"], fstop=cv["fstop"]), head=dict(R=F.HD[i].ravel().tolist(), X=F.HX[i].tolist()), cam_head=c.tolist(), acting={q: float(v) for q, v in a["w"].items()}, gaze=a["gaze"], verge=a["verge"], rot={e: [float(v) for v in h.eyes[e].rot] for e in "LR"}, pupil=pu, ember=ember, macro=macro, W={q: float(v) for q, v in W.items() if v > 1e-5}, red=EL.red(t), E=E.tolist(),
                     lamps=[dict(az=float(az), alt=float(alt), c=[float(v) for v in col], e=float(e_), an=float(an), kind=kd, st=st) for az, alt, col, e_, an, kd, st in m["lamps"]], glow=np.asarray(m["glow"]).tolist(), A=np.asarray(m["A"]).tolist(), B=np.asarray(m["B"]).tolist(), env=[dict(d=np.asarray(d).tolist(), c=np.asarray(q).tolist(), a=float(an)) for d, q, an in env], key=loc(key), glints={e: [dict(x=float(x), y=float(y), r=float(r), c=np.asarray(q).tolist()) for x, y, r, q in EL.glints(W, sd, macro)] for e, sd in (("R", "near"), ("L", "far"))}, lid=lid, wall=np.asarray(s).tolist()))
    if j % 40 == 0: print(f, "%.0f s" % (time.time() - T0), flush=True)
np.savez(O + "shape.npz", R0=R0, D=D, Ff=k.Ff.astype(np.int32), mif=k.mif.astype(np.int8), uvf=k.uvf.astype(np.float32), margin=k.margin.astype(np.float32), under=k.under.astype(np.float32), fr=np.array(FR), vn=k.vn.astype(np.float32), T=k.T.astype(np.int32))
np.savez(O + "hairs.npz", **{q: np.array(v) for q, v in hairs.items()}); json.dump(rows, open(O + "frames.json", "w")); print({q: np.array(v).shape for q, v in hairs.items()}, D.shape, "largest move cm", float(np.abs(D).max()), "%.0f s" % (time.time() - T0))
at = {o.name: o for o in bpy.data.objects}; print(sorted(at))
np.savez(O + "eye.npz", **{e + q: getattr(h.eyes[e], q) for e in "LR" for q in ("coatV", "backV", "c", "R", "zl", "cc", "phiL")}, irisV=h.eyes["R"].iris_v(.3), h=h.eyes["R"].h, tt=h.eyes["R"].t)

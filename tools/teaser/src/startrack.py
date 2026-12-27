"""Follows every light under his skin through the close-up, so that comp.face_stars can set them over the render, hard and noiseless at full size,
and so that their size and strength stay open until the very end. usage: startrack.py face|back  -> cache/startrack_<shot>.npz"""
import sys, time, numpy as np
sys.path.insert(0, __file__.rsplit("/", 1)[0]); import film, light, eyelook as EL, head_bl as H
shot = sys.argv[1]; F = film.Film(shot, 320, 1, hair=0, fuzz=0, terrain=False); h = F.head; st = h.stars; fr = np.arange(-1, light.CUTF + 1) if shot == "face" else np.arange(294, 352); o = {k: [] for k in ("P", "N", "lit", "emb", "ember")}; T = time.time()
for f in fr:
    F.frame(int(f)); k = int(f) - F.f0; R, X = F.HD[k], F.HX[k]; w = lambda q: np.stack([q[:, 0], -q[:, 2], q[:, 1]], 1)
    o["P"].append((F.S_ * w(st.p) + F.T_ - F.hb) @ R.T + X); o["N"].append(w(st.nrm) @ R.T); o["lit"].append(st.lit); o["emb"].append(st.emb); o["ember"].append(EL.dynamics(f / 24.)[1])
    if f % 50 == 0: print(f, "%.0f s" % (time.time() - T), flush=True)
np.savez(H.ROOT + "/cache/startrack_%s.npz" % shot, fr=fr, a=st.a * F.S_, big=st.big, d=st.c["d"], **{k: np.array(v) for k, v in o.items()}); print("tracked", st.n, "lights over", len(fr), "frames")

"""his front as the film itself would show it, in the light of the back shot: the picture the game's front view is held against
front_ref.py FRAME VIEW OUT [W] [SPP]      VIEW = az,up,metres,millimetres[,height]  (the same numbers as view= in tests/match.gd)   -> OUT.npz (linear light), OUT.jpg (printed)"""
import sys, os, time, numpy as np
S = os.environ["FILM_WORK"]; T = S + "/tz"; sys.path.insert(0, T + "/src"); f = int(sys.argv[1]); v = [float(q) for q in sys.argv[2].split(",")]; out = os.path.realpath(sys.argv[3]); W = int(sys.argv[4]) if len(sys.argv) > 4 else 960; spp = int(sys.argv[5]) if len(sys.argv) > 5 else 24
import bpy, film, cams, tone, cv2; from hair_sim import anchor
os.chdir(T); S_, T_, hb = anchor(); hd = np.fromfile(S + "/gm/proj/game/film/data/boy/head.buf", np.float32).reshape(-1, 12)[f - 304].astype(float); Rk, X = hd[:9].reshape(3, 3), hd[9:]
eng = lambda w: np.array([w[0], w[2], -w[1]]); fil = lambda e: np.array([e[0], -e[2], e[1]]); kid = lambda q: X + Rk @ (S_ * np.array([q[0], -q[2], q[1]]) + T_ - hb)
at = eng(kid([0, v[4] if len(v) > 4 else 1., 3.])); fw = eng(kid([0, 0, 1.])) - eng(kid([0, 0, 0.])); fw /= np.linalg.norm(fw); a = np.arctan2(fw[0], fw[2]) + np.radians(v[0]); u = np.radians(v[1]); back = np.array([np.sin(a) * np.cos(u), np.sin(u), np.cos(a) * np.cos(u)]); right = np.cross([0, 1., 0], back); right /= np.linalg.norm(right); up = np.cross(back, right); c = at + back * v[2]
print("lens at", fil(c).round(4), "right", fil(right).round(4), "up", fil(up).round(4), "back", fil(back).round(4))
cams.back = lambda t: dict(c=fil(c), R=np.stack([fil(right), fil(up), fil(back)], 1), lens=v[3], focus=v[2] - .05, fstop=8.)
t0 = time.time(); F = film.Film("back", W, spp, hair=60000, mblur=False, denoise=True); im = F.frame(f); print("result", None if im is None else np.shape(im), round(time.time() - t0), "s")
sc = bpy.context.scene; r = sc.render; r.filepath = out + ".exr"; r.image_settings.media_type = "IMAGE"; r.image_settings.file_format = "OPEN_EXR"; r.image_settings.color_depth = "16"; r.image_settings.color_mode = "RGB"; r.image_settings.exr_codec = "ZIP"; bpy.ops.render.render(write_still=True); print("drawn", round(time.time() - t0), "s")
import OpenEXR
q = OpenEXR.File(out + ".exr").parts[0].channels; a = q["RGB"].pixels if "RGB" in q else np.stack([q[k].pixels for k in "RGB"], -1); a = np.asarray(a, np.float32)[..., :3]; np.savez_compressed(out + ".npz", rgb=a.astype(np.float16)); p = tone.face(a.astype(float)); cv2.imwrite(out + ".jpg", (np.clip(p, 0, 1) * 255 + .5).astype(np.uint8)[..., ::-1], [1, 95]); print(a.shape, a.mean((0, 1)))

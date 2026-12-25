"""film above, game below, moving: clip.py out.mp4 first last [game prefix] [crf] [width]"""
import sys, os, subprocess as sp, numpy as np, cv2
S = os.environ["FILM_WORK"]; out, a, b = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); g = sys.argv[4] if len(sys.argv) > 4 else S + "/gm/out/shot/s"; crf = sys.argv[5] if len(sys.argv) > 5 else "17"; W = int(sys.argv[6]) if len(sys.argv) > 6 else 1920; cv2.setNumThreads(1)
def named(q, n): s = q.shape[1] / 1920.; cv2.putText(q, n, (int(28 * s), int(52 * s)), cv2.FONT_HERSHEY_DUPLEX, 1.05 * s, (215, 215, 215), max(1, int(1.6 * s)), cv2.LINE_AA); return q
p = None
for f in range(a, b + 1):
    x = [cv2.imread("%s/tz/fin_back/%04d.png" % (S, f)), cv2.imread("%s_%04d.png" % (g, f))]; h, w = x[0].shape[:2]
    if x[1].shape != x[0].shape: x[1] = cv2.resize(x[1], (w, h))
    im = np.concatenate([named(x[0], "FILM (Blender)"), np.full((6, w, 3), 90, np.uint8), named(x[1], "GAME (Godot engine)")])
    if W != w: im = cv2.resize(im, (W, int(round(im.shape[0] * W / w / 2)) * 2), interpolation=cv2.INTER_AREA)
    if p is None: H, w = im.shape[:2]; p = sp.Popen(["ffmpeg", "-v", "error", "-y", "-f", "rawvideo", "-pix_fmt", "bgr24", "-s", "%dx%d" % (w, H), "-r", "24", "-i", "-", "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709", "-c:v", "libx264", "-preset", "slow", "-crf", crf, "-tune", "grain" if float(crf) < 18 else "film", "-movflags", "+faststart", out], stdin=sp.PIPE)
    p.stdin.write(im.tobytes())
p.stdin.close(); p.wait(); print(out, os.path.getsize(out) // 1000, "kB")

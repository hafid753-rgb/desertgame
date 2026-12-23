"""The flags before the hotel: Mauritania's, as a tall banner, faded and frayed.
python3 tools/zeina/flag.py -> game/shooter/zeina/flag.png (drawn here, no source picture)"""
import math, os
import cairocffi as cairo, numpy as np, cv2
W, H = 512, 1408; here = os.path.dirname(os.path.abspath(__file__)); out = os.path.join(here, '../../game/shooter/zeina/flag.png')
s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, H); c = cairo.Context(s)
def rgb(h): c.set_source_rgb(*[int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)])
rgb('0f7a4a'); c.paint(); rgb('b3242a')                                      # green field, the two red bands
band = H * .135; c.rectangle(0, 0, W, band); c.rectangle(0, H - band, W, band); c.fill()
rgb('e3b32e'); cx, cy, R = W / 2, H * .505, W * .37                            # the crescent, horns up, and the star between them
c.push_group(); c.arc(cx, cy, R, 0, 2 * math.pi); c.fill(); c.set_operator(cairo.OPERATOR_CLEAR); c.arc(cx, cy - R * .36, R * .90, 0, 2 * math.pi); c.fill(); c.set_operator(cairo.OPERATOR_OVER); c.pop_group_to_source(); c.paint()
rgb('e3b32e'); sx, sy, r = cx, cy - R * .52, R * .40
for k in range(10): a = -math.pi / 2 + k * math.pi / 5; q = r if k % 2 == 0 else r * .382; (c.move_to if k == 0 else c.line_to)(sx + q * math.cos(a), sy + q * math.sin(a))
c.close_path(); c.fill(); s.flush()
im = np.frombuffer(bytes(s.get_data()), np.uint8).reshape(H, W, 4)[..., :3].astype(np.float32) / 255      # BGR
rng = np.random.default_rng(7)
def noise(w, h, amp=1.0):                                                       # smooth noise, -1..1
    n = cv2.resize(rng.random((h, w)).astype(np.float32), (W, H), interpolation=cv2.INTER_CUBIC); return (n * 2 - 1) * amp
u = np.linspace(0, 1, W)[None, :]; v = np.linspace(0, 1, H)[:, None]
dust = np.array([.55, .70, .80], np.float32); fade = np.clip(.16 + .16 * u + noise(5, 9, .08) + noise(24, 60, .05), 0, .5)[..., None]      # sun and sand
im = im * (1 - fade) + dust * fade; im *= (1 + noise(60, 7, .05) + noise(18, 50, .04))[..., None]
im *= (1 + .035 * np.sin(np.arange(W) * math.pi / 2)[None, :, None]) * (1 + .035 * np.sin(np.arange(H) * math.pi / 2)[:, None, None])      # the weave
hem = np.minimum(np.minimum(u * W, 9e9), np.minimum(v, 1 - v) * H); im *= np.where(np.abs(hem - 12) < 1.6, .72, 1.0)[..., None]                # seams
d = (1 - u) * W - 6 - np.maximum(noise(3, 26, 26) + noise(4, 90, 14) + noise(8, 300, 7), -4) - np.maximum(0, (v - .93) * 700)                 # the frayed fly
a = np.clip(d / 2.5 + .5, 0, 1); a *= np.clip(((1 - v) * H - 3 - np.maximum(noise(40, 3, 9), 0)) / 2.5 + .5, 0, 1)
cv2.imwrite(out, np.dstack([np.clip(im, 0, 1) * 255, np.broadcast_to(a * 255, (H, W))]).round().astype(np.uint8)); print(os.path.getsize(out) // 1024, 'KB')

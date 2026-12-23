"""The district's ground: where the road runs, where the wind has laid sand,
where wheels have cleared it, what is stained. Reads zeina_map.json (OSM) and
zeina/plan.json (drifts and things standing on the street, tools/zeina/plan.py)
and writes
  game/shooter/zeina/near_mask.png  192 x 96 m round the hotel, 9.4 cm a pixel
  game/shooter/zeina/far_mask.png   the whole 1024 m, 0.5 m a pixel
R: signed distance to the road's edge (0.5 = the edge, more = on the road),
G: sand, B: dirt (near) / closeness of a wall (far).
With `textures <cc0 folder>` it also packs the scanned layers (Poly Haven,
ambientCG, CC0): <layer>_diff.jpg and <layer>_nh.jpg (normal x, y and height)."""
import json, math, os, sys
import cv2
import numpy as np
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.normpath(os.path.join(here, '../..'))
OUT = root + '/game/shooter/zeina/'
rng = np.random.default_rng(8)


def fbm(h, w, cell, octaves=4, gain=0.55):
    """Smooth noise in 0..1, `cell` pixels a feature."""
    out = np.zeros((h, w), np.float32); a, t = 1.0, 0.0
    for _ in range(octaves):
        gh, gw = int(h / cell) + 3, int(w / cell) + 3
        g = rng.random((gh, gw), np.float32); big = cv2.resize(g, (int(gw * cell) + 1, int(gh * cell) + 1), interpolation=cv2.INTER_CUBIC)
        out += big[int(cell * 0.5):, int(cell * 0.5):][:h, :w] * a; t += a; a *= gain; cell = max(cell / 2.03, 1.0)
    out /= t; lo, hi = np.percentile(out, [1, 99]); return np.clip((out - lo) / (hi - lo), 0, 1)


def sdf(mask, px, reach):
    d = cv2.distanceTransform(mask, cv2.DIST_L2, 5) - cv2.distanceTransform(255 - mask, cv2.DIST_L2, 5)
    return np.clip(d / px / (2 * reach) + 0.5, 0, 1)


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)


g = json.load(open(root + '/game/shooter/zeina_map.json')); g = g.get('data', g)
plan = json.load(open(OUT + 'plan.json'))
tris = np.array(g['asphalt'], np.float64)


def road(x0, z0, w, h, px, ss):
    m = np.zeros((h * ss, w * ss), np.uint8)
    q = np.round((tris - [x0, z0]) * px * ss * 16).astype(np.int64)
    keep = (q[:, :, 0].max(1) > 0) & (q[:, :, 0].min(1) < w * ss * 16) & (q[:, :, 1].max(1) > 0) & (q[:, :, 1].min(1) < h * ss * 16)
    for t in q[keep]:
        cv2.fillConvexPoly(m, t.astype(np.int32), 255, cv2.LINE_8, 4)
    return cv2.morphologyEx(m, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))


# --- near ----------------------------------------------------------------------------
X0, Z0, W, H = -96.0, -62.0, 2048, 1024; PX = W / 192.0
R = cv2.resize(sdf(road(X0, Z0, W, H, PX, 2), PX * 2, 2.0), (W, H), interpolation=cv2.INTER_AREA)
zz, xx = np.mgrid[0:H, 0:W].astype(np.float32); xx = xx / PX + X0; zz = zz / PX + Z0
d_in = (R - 0.5) * 4.0                                           # metres inside the road (to 2)
n1, n2, n3 = fbm(H, W, 90), fbm(H, W, 26), fbm(H, W, 300, 3)
wind = cv2.resize(fbm(H // 2, W, 40, 3), (W, H))                 # veils drawn out across the wind
G = 0.10 + 0.30 * n1 * n3 + 0.16 * smooth(0.55, 0.95, wind)
# along the kerbs, on both sides of them
on = d_in > 0
full = cv2.distanceTransform((on * 255).astype(np.uint8), cv2.DIST_L2, 5) / PX; out = cv2.distanceTransform(((~on) * 255).astype(np.uint8), cv2.DIST_L2, 5) / PX
G += on * np.exp(-full / (0.55 + 0.9 * n1)) * (0.35 + 0.85 * n2) * 0.95
paved = (np.abs(xx) < 45) & (zz > -12.95) & (zz < 34)
G += paved * np.exp(-np.abs(zz + 12.95) / (0.5 + 0.8 * n2)) * 0.8 * n1
G += paved * np.exp(-np.abs(zz - 3.6) / (0.35 + 0.5 * n2)) * 0.55 * smooth(0.25, 0.8, n1)
# wheels keep four lanes' tracks clear
for lane in (-21 - 5.55, -21 - 1.85, -21 + 1.85, -21 + 5.55):
    for s in (-0.76, 0.76):
        wob = 0.10 * np.sin(xx * 0.11 + lane) + 0.05 * np.sin(xx * 0.37 + s)
        t = np.exp(-((zz - lane - s + wob) / 0.24) ** 2); G -= on * t * (0.30 + 0.45 * n1) * np.where(np.abs(lane + 21) > 4, 0.55, 1.0)
# what stands in the wind: scoured in front, a tail behind (it blows from -x -z)
B = np.zeros((H, W), np.float32); wd = np.array([0.80, 0.60])
for o in plan['obstacles']:
    x, z, r = o[:3]; dx, dz = xx - x, zz - z; a = dx * wd[0] + dz * wd[1]; c = -dx * wd[1] + dz * wd[0]
    tail = np.exp(-(c / (r * (0.72 + 0.10 * np.clip(a, 0, 9)))) ** 2) * smooth(-0.4 * r, 0.5 * r, a) * np.exp(-np.clip(a, 0, None) / (r * 2.6))
    foot = np.exp(-np.clip(np.hypot(dx, dz) - r * 0.8, 0, None) / 0.4)
    G += tail * 0.95 + foot * 0.45 * (0.4 + n2)
for d in plan['drifts']:
    x, z, rx, rz, h, yaw = d; cy, sy = math.cos(yaw), math.sin(yaw); dx, dz = xx - x, zz - z
    u, v = (dx * cy - dz * sy) / rx, (dx * sy + dz * cy) / rz; q = np.sqrt(u * u + v * v) + (n2 - 0.5) * 0.30 + (n1 - 0.5) * 0.22
    G = np.maximum(G, 1.02 * (1 - smooth(0.82, 1.22, q)))
for s in plan['stains']:
    x, z, r, k = s; q = np.hypot(xx - x, (zz - z) * 1.15) / r + (n2 - 0.5) * 0.7 + (n1 - 0.5) * 0.5; B = np.maximum(B, k * (1 - smooth(0.35, 1.05, q)))
B = np.maximum(B, 0.30 * on * smooth(0.62, 0.95, n2 * 0.6 + n3 * 0.4))
cv2.imwrite(OUT + 'near_mask.png', (np.clip(np.dstack([B, G, R]), 0, 1) * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])

# --- far -----------------------------------------------------------------------------
W = H = 2048; PX = 2.0
R = sdf(road(-512, -512, W, H, PX, 1), PX, 8.0)
wall = np.zeros((H, W), np.uint8)
for b in g['buildings']:
    cv2.fillPoly(wall, [np.round((np.array(b[1]) + 512) * PX * 16).astype(np.int32)], 255, cv2.LINE_8, 4)
for w in g['walls']:
    cv2.polylines(wall, [np.round((np.array(w) + 512) * PX * 16).astype(np.int32)], False, 255, 2, cv2.LINE_8, 4)
near = np.exp(-cv2.distanceTransform(255 - wall, cv2.DIST_L2, 5) / PX / 2.2)
n1, n3 = fbm(H, W, 34), fbm(H, W, 160, 3); d_in = (R - 0.5) * 16
G = 0.10 + 0.42 * n1 * n3 + (d_in > 0) * np.exp(-np.abs(d_in) / 1.1) * 0.7 * (0.3 + n1)
cv2.imwrite(OUT + 'far_mask.png', (np.clip(np.dstack([near, G, R]), 0, 1) * 255 + 0.5).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
print('masks', [(f, os.path.getsize(OUT + f) // 1024) for f in ('near_mask.png', 'far_mask.png')], 'KB')

# --- the layers ------------------------------------------------------------------------
if len(sys.argv) > 2 and sys.argv[1] == 'textures':
    import glob
    S = sys.argv[2]; D = root + '/game/art/third_party/polyhaven/ground/'

    def pick(pat):
        f = glob.glob(S + '/' + pat); assert f, pat; return cv2.imread(f[0])
    layers = {'asphalt': ('polyhaven-textures-asphalt-and-bitumen/asphalt_02/2k/asphalt_02_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'shells': ('polyhaven-textures-ground-and-terrain*/shell_floor_01/2k/shell_floor_01_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'paving': ('ambientcg-materials-paving-stones*/PavingStones099/2K-JPG/PavingStones099_2K-JPG_%s.jpg', 'Color', 'NormalGL', 'Displacement', 2048),
              'plaster': ('polyhaven-textures-concrete*/white_plaster_02/2k/white_plaster_02_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'peeling': ('polyhaven-textures-concrete*/cracked_concrete_wall/2k/cracked_concrete_wall_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'stained': ('polyhaven-textures-concrete*/concrete_wall_003/2k/concrete_wall_003_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'cast': ('polyhaven-textures-concrete*/concrete_wall_008/2k/concrete_wall_008_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048),
              'rubble': ('polyhaven-textures-concrete*/concrete_debris/2k/concrete_debris_%s_2k.jpg', 'diff', 'nor_gl', 'disp', 2048)}
    for k, (p, a, b, c, s) in layers.items():
        col, n, h = pick(p % a), pick(p % b), pick(p % c)[:, :, 0].astype(np.float32)
        lo, hi = np.percentile(h, [0.5, 99.5]); h = np.clip((h - lo) / max(hi - lo, 1) * 255, 0, 255).astype(np.uint8)
        h = cv2.resize(h, (n.shape[1], n.shape[0]))
        cv2.imwrite(D + k + '_diff.jpg', cv2.resize(col, (s, s), interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 88])
        cv2.imwrite(D + k + '_nh.jpg', cv2.resize(np.dstack([h, n[:, :, 1], n[:, :, 2]]), (s, s), interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 92])
        print(k, [os.path.getsize(D + k + x) // 1024 for x in ('_diff.jpg', '_nh.jpg')], 'KB, mean colour', cv2.resize(col, (1, 1), interpolation=cv2.INTER_AREA)[0, 0][::-1])

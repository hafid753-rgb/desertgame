"""Where everything on the street stands: writes game/shooter/zeina/plan.json,
which zeina_dress.gd places and ground.py bakes the sand round. Local metres:
x along the avenue, z towards the hotel (its front at z = 0, the avenue's
middle at z = -21, its kerbs at -28.4 and -13.6). Seeded: same street every time."""
import json, math, os
import numpy as np
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.normpath(os.path.join(here, '../..'))
rng = np.random.default_rng(4771)
P = {'props': {}, 'trees': [], 'cars': [], 'obstacles': [], 'drifts': [], 'stains': [], 'pieces': []}
KEEP_CLEAR = [(-1.3, 1.3, -10, 3), (-3.0, 4.5, -33.5, -28.6)]      # the way in, and where he starts


def prop(name, x, z, yaw=None, s=1.0, y=0.0, pitch=0.0, roll=0.0, tint=None):
    a = [round(float(v), 3) for v in (x, y, z, rng.uniform(0, 2 * math.pi) if yaw is None else yaw, s, pitch, roll)]
    P['props'].setdefault(name, []).append(a + ([tint] if tint else []))


def free(x, z, r=0.0):
    return not any(a - r < x < b + r and c - r < z < d + r for a, b, c, d in KEEP_CLEAR) and all(math.hypot(x - o[0], z - o[1]) > o[2] + r for o in P['obstacles'])


def spread(n, x0, x1, z0, z1, r=0.0, tries=30):
    out = []
    for _ in range(n):
        for _ in range(tries):
            x, z = rng.uniform(x0, x1), rng.uniform(z0, z1)
            if free(x, z, r):
                out.append((x, z)); break
    return out


# --- cars: [kind, paint, x, z, yaw, state] ---------------------------------------------
P['cars'] = [
    ['sedan', 'burnt', -22, -17, 0.35, 'wreck'], ['sedan', 'green', 12, -24, -0.44, 'stripped'], ['pickup', 'white', 29, -20, 0.8, 'dusty'],
    ['sedan', 'blue', -6, -33, 0.19, 'dusty'], ['sedan', 'cream', -36, -24, 0.1, 'dusty'], ['pickup', 'burnt', -7, -22.5, -0.33, 'wreck'],
    ['sedan', 'taxi', 41.5, -26.8, 0.03, 'dusty'], ['sedan', 'white', -52, -15.2, 3.10, 'dusty'], ['pickup', 'sand', 62, -15.4, 3.16, 'dusty'],
    ['sedan', 'red', 20.5, -31.4, 1.45, 'dusty'],
    ['sedan', 'white', -9, -94, math.pi / 2 + 0.06, 'dusty'], ['sedan', 'taxi', 14, -80, math.pi / 2 - 0.12, 'dusty'], ['pickup', 'white', 39, -92, math.pi / 2 + 0.18, 'dusty'],
    ['sedan', 'blue', 53, -68, math.pi / 2 - 0.32, 'stripped'], ['sedan', 'cream', 22, -93, math.pi / 2, 'dusty'], ['sedan', 'green', 31, -70, math.pi / 2 + 0.05, 'dusty'],
]
for k, paint, x, z, yaw, st in P['cars']:
    for s in (-1.15, 0, 1.15):
        P['obstacles'].append([round(x + math.cos(yaw) * s, 2), round(z - math.sin(yaw) * s, 2), 0.95])
    P['stains'].append([x + 0.4, z + 0.2, 1.5 if st != 'wreck' else 3.0, 0.45 if st != 'wreck' else 0.95])

# --- the things already standing there ---------------------------------------------------
for x in (-28, -9, 7, 21, 34):
    for s in (-1.4, 0, 1.4):
        P['obstacles'].append([x + s, -11, 0.7])
for x in (-16, 17, 23):
    for s in (-1.2, 0, 1.2):
        P['obstacles'].append([x + s, -19.3, 0.5])
P['obstacles'] += [[4, -5.25, 1.7], [-5.6, -3.9, 0.9], [6.6, -3.6, 0.3], [-6.6, -3.6, 0.3]]

# --- set pieces: [kind, x, z, yaw] ---------------------------------------------------------
P['pieces'] = [['container', -17.5, -39.5, 0.06], ['stall', 7.0, -38.2, 0.05], ['stall_b', 13.4, -38.6, -0.08], ['khaima', -33.0, -43.0, 0.35], ['cart', -11.6, -31.6, 0.25],
               ['kiosk', 27.5, -38.0, -0.1], ['sandbags', -16.0, -18.55, 0.0], ['sandbags', 20.0, -18.5, 0.0], ['burn_barrel', 1.9, -36.2, 0.0], ['lamp_down', 44.0, -30.6, -0.35], ['slab_pile', -14.2, -2.6, 0.0]]
P['obstacles'] += [[-20, -39.5, 1.6], [-17.5, -39.5, 1.6], [-15, -39.5, 1.6], [7, -38.2, 1.7], [13.4, -38.6, 1.7], [-33, -43, 3.2], [-11.6, -31.6, 1.2], [27.5, -38, 1.4], [-16, -18.3, 1.4], [20, -18.3, 1.4], [-14.2, -2.6, 2.6]]

# --- drifts: [x, z, half length, half width, height, yaw]: banked on the kerbs and behind things -------------
for x, z, rx, rz, h, yaw in [(-41, -13.7, 5.2, 1.9, 0.52, 0.05), (-29.5, -13.4, 4.4, 1.6, 0.40, -0.04), (-18.8, -12.6, 3.6, 1.7, 0.42, 0.1), (17.2, -13.2, 4.6, 1.6, 0.44, 0.02), (27.0, -12.9, 3.8, 1.7, 0.50, -0.08),
                             (39.5, -13.6, 5.6, 2.1, 0.58, 0.04), (52.0, -13.4, 4.4, 1.9, 0.46, 0.0), (-47, -28.7, 6.0, 1.8, 0.44, 0.03), (-26.5, -28.9, 5.2, 1.5, 0.36, 0.0), (15.0, -28.8, 5.0, 1.6, 0.40, -0.03),
                             (35.0, -28.8, 6.2, 1.9, 0.50, 0.04), (55.0, -28.6, 5.4, 1.7, 0.42, -0.02), (-3.4, -20.4, 3.0, 1.25, 0.34, -0.45), (31.6, -17.7, 2.9, 1.3, 0.38, 0.35), (-19.6, -15.4, 2.6, 1.1, 0.30, 0.2),
                             (-15.0, -36.6, 3.6, 1.1, 0.34, 0.06), (-29.0, -39.8, 4.2, 1.6, 0.46, 0.4), (46.0, -44.0, 9.0, 4.2, 0.95, 0.5), (-52.0, -47.0, 10.0, 4.6, 1.05, 0.35), (4.0, -55.0, 11.0, 4.0, 0.85, 0.2), (72.0, -40.0, 9.0, 3.6, 0.80, 0.1)]:
    P['drifts'].append([x, z, rx, rz, h, yaw])
P['stains'] += [[-14, -1.5, 7.5, 1.0], [4, -9.0, 1.8, 0.5], [16, -22.5, 2.2, 0.55], [-1.5, -16.2, 1.4, 0.45], [33, -26.0, 1.9, 0.5], [1.9, -36.2, 1.3, 0.9]]

# --- trees: [kind, x, z, yaw, scale] ----------------------------------------------------------
for i, x in enumerate([-43, -28, -19, 16, 25, 38, 50]):      # (their trunks' collision is in tevragh_zeina.gd)
    P['trees'].append([['palm_a', 'palm_b', 'palm_c'][i % 3], x, -10.7, rng.uniform(0, 6.28), round(rng.uniform(0.92, 1.12), 3)])
for x in (-40, 42):
    for z in (1, 13, 24):
        P['trees'].append([rng.choice(['palm_a', 'palm_b', 'palm_c']), x, z, rng.uniform(0, 6.28), round(rng.uniform(0.9, 1.1), 3)])
for i in range(29):
    x = -56 + i * 7.6
    for z in (-50.0, -58.5):
        if 88 < x < 120 or rng.random() < 0.20:
            continue
        P['trees'].append(['street_tree', x + rng.uniform(-1.4, 1.4), z + rng.uniform(-1.2, 1.2), rng.uniform(0, 6.28), round(rng.uniform(1.05, 1.75), 3)])
for x, z, s in [(-24.5, -33.2, 1.25), (-3.2, -40.5, 1.55), (19.8, -36.6, 1.4), (34.5, -34.0, 1.3), (48.0, -33.5, 1.5), (60.0, -34.0, 1.3), (-41.0, -33.6, 1.4), (-55.0, -34.5, 1.35), (-33.5, -7.0, 1.1), (30.5, -6.0, 1.15), (57.0, -8.0, 1.4), (-52.0, -8.0, 1.35)]:
    P['trees'].append(['street_tree', x, z, rng.uniform(0, 6.28), s])
for i in range(40):
    P['trees'].append(['street_tree', rng.uniform(37, 81), rng.uniform(-134, -101), rng.uniform(0, 6.28), round(rng.uniform(1.0, 1.8), 3)])
for i in range(21):
    t = i / 20.0
    for s in (-1, 1):
        P['trees'].append(['palm_b' if i % 2 else 'palm_a', 109 + s * 11 + 30 * t, -39 - 168 * t, rng.uniform(0, 6.28), round(rng.uniform(0.9, 1.15), 3)])
P['trees'] = [[t[0]] + [round(float(v), 3) for v in t[1:]] for t in P['trees']]

# --- small things ------------------------------------------------------------------------------
STONES, ROCKS = ['stone_a', 'stone_b', 'stone_c', 'stone_d'], ['rock_a', 'rock_b', 'rock_c', 'rock_d']
for x, z in spread(420, -70, 75, -60, -28.6):
    prop(rng.choice(STONES), x, z, s=rng.uniform(0.6, 2.2), y=-0.012)
for x, z in spread(150, -70, 75, -28.4, -13.7) + spread(90, -44, 44, -12.9, 2.5):
    prop(rng.choice(STONES), x, z, s=rng.uniform(0.4, 1.3), y=-0.004)
for side in (-28.15, -13.85, -12.75, -28.75):                         # what the wind and the wheels push to the kerb
    for x, z in spread(70, -70, 75, side - 0.25, side + 0.25):
        prop(rng.choice(STONES), x, z, s=rng.uniform(0.5, 1.5), y=-0.006)
for x, z in spread(95, -70, 75, -60, -30):
    prop(rng.choice(ROCKS), x, z, s=rng.uniform(0.5, 1.6), y=-0.03)
for x, z in [(-46, -37), (22, -47), (58, -52), (-8, -49), (38, -58)]:
    prop('sand_rocks', x, z, s=rng.uniform(0.7, 1.05), y=-0.09)
# green and dry growth: by the kerbs, at the feet of walls and planters, out on the sand
for x, z in spread(150, -70, 75, -60, -31, 0.1):
    prop(rng.choice(['grass_b', 'grass_c', 'grass_d', 'grass_e', 'grass_e']), x, z, s=rng.uniform(0.7, 1.5), y=-0.01)
for x, z in spread(46, -70, 75, -60, -32, 0.6):
    prop(rng.choice(['shrub_dry_a', 'shrub_dry_b', 'shrub_dry_c', 'shrub_dry_d']), x, z, s=rng.uniform(0.35, 0.85), y=-0.02)
for x, z in spread(30, -70, 75, -60, -33, 0.7):
    prop(rng.choice(['bush_green_a', 'bush_green_b', 'bush_green_c', 'bush_green_c']), x, z, s=rng.uniform(0.6, 1.1), y=-0.03)
for x, z in spread(40, -70, 75, -29.5, -28.7) + spread(34, -44, 60, -13.3, -12.8) + spread(24, -44, 44, 2.6, 3.4):
    prop(rng.choice(['weed_a', 'weed_b', 'weed_c', 'grass_c', 'grass_d', 'plant_a', 'plant_b']), x, z, s=rng.uniform(0.7, 1.4), y=-0.01)
for x in (-28, -9, 7, 21, 34):                                     # the planters: half of it dead
    for k in range(13):
        prop(rng.choice(['bush_green_c', 'bush_c', 'bush_d', 'grass_e', 'grass_d', 'weed_a', 'shrub_dry_d']), x + rng.uniform(-1.85, 1.85), -11 + rng.uniform(-0.24, 0.24), s=rng.uniform(0.45, 0.95), y=1.06)
# rubble under the burnt floors, thinning out over the forecourt and the road
CH = ['chunk_%s' % c for c in 'abcdefgh']
for i in range(230):
    r = abs(rng.normal(0, 1.0)); a = rng.uniform(0, 2 * math.pi); x, z = -14 + math.cos(a) * r * 3.4, -2.2 + math.sin(a) * r * 1.9
    if z > 3.2 or not (abs(x) > 1.6):
        continue
    s = float(np.clip(rng.lognormal(-0.75, 0.62), 0.12, 1.5)); prop(rng.choice(CH), x, z, s=s, y=0.0 + max(0, 0.42 - r * 0.32) * rng.random(), pitch=rng.uniform(-0.6, 0.6), roll=rng.uniform(-0.6, 0.6))
for x, z in spread(90, -34, 6, -19, 1.5):
    prop(rng.choice(CH), x, z, s=float(np.clip(rng.lognormal(-1.75, 0.55), 0.06, 0.6)), pitch=rng.uniform(-3, 3), roll=rng.uniform(-3, 3))
for x, z in spread(46, -60, 64, -60, -14):
    prop(rng.choice(CH), x, z, s=float(np.clip(rng.lognormal(-1.6, 0.5), 0.08, 0.7)), pitch=rng.uniform(-3, 3), roll=rng.uniform(-3, 3))
for x, z in [(-12.3, -4.4), (-15.4, -4.8), (-17.0, -1.0), (-11.2, -1.8), (-14.6, -3.6)]:
    prop('rebar', x, z, y=0.25, s=rng.uniform(0.8, 1.2), pitch=rng.uniform(-0.2, 0.2))
# what people left: at the stalls, along the kerb, by the hotel's door
for x, z, n in [(10.2, -36.6, 26), (-13.4, -37.6, 18), (24.8, -36.0, 14), (-29.0, -38.4, 10), (43.0, -31.5, 12), (-7.4, -6.6, 9), (12.2, 1.6, 12), (-24.5, 1.8, 10)]:
    for _ in range(n):
        q = (x + rng.normal(0, 1.5), z + rng.normal(0, 0.8))
        if free(*q, 0.1):
            k = rng.choice(['bottle', 'tin', 'cardboard', 'trash_bag', 'crate_red', 'crate_yellow', 'jerrycan_plastic', 'oil_tin', 'sack'], p=[.26, .17, .19, .12, .06, .06, .05, .04, .05])
            lying = k in ('bottle', 'tin', 'oil_tin') and rng.random() < 0.75
            prop(k, *q, s=rng.uniform(0.9, 1.1), y=0.055 if lying else 0.0, roll=math.pi / 2 if lying else 0.0)
for x, z in spread(60, -66, 70, -29.4, -27.4) + spread(40, -44, 60, -14.6, -12.7):
    prop(rng.choice(['bottle', 'tin', 'tin', 'branch_a', 'branch_b', 'branch_c', 'cardboard']), x, z, s=rng.uniform(0.7, 1.1), y=0.05, roll=math.pi / 2 if rng.random() < 0.7 else 0)
for x, z, y, lie in [(25.1, -31.0, 0, 1), (25.6, -30.6, 0, 1), (25.3, -30.8, 0.16, 1), (-20.6, -14.9, 0, 1), (9.4, -26.6, 0, 1), (46.4, -29.6, 0, 1), (-39.0, -29.6, 0, 1), (30.5, -36.8, 0, 1), (30.6, -36.7, 0.165, 1), (30.45, -36.8, 0.33, 1), (31.3, -36.5, 0, 1)]:
    prop('tyre', x, z, y=y + 0.082, pitch=math.pi / 2)
for x, z in [(-1.6, -16.9), (34.0, -25.6), (-30.4, -26.0)]:
    prop('manhole', x, z, y=-0.045)
P['props'] = {k: P['props'][k] for k in sorted(P['props'])}
P['obstacles'] = [[round(float(v), 2) for v in o] for o in P['obstacles']]; P['stains'] = [[round(float(v), 2) for v in o] for o in P['stains']]
os.makedirs(root + '/game/shooter/zeina', exist_ok=True)
json.dump(P, open(root + '/game/shooter/zeina/plan.json', 'w'), separators=(',', ':'))
print({k: len(v) for k, v in P.items()}, sum(len(v) for v in P['props'].values()), 'props of', len(P['props']), 'kinds')

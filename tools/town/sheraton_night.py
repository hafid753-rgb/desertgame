"""The Sheraton at night: which of its lamps burn, and their light on its walls and
its land (tools/town/night.py works it out; sheraton.py calls this).

What burns was read off a photograph the game's owner took from the street one
night and off the hotel's own two night pictures: thin white strips at the foot
of every crest, along the balconies and the bays, warm lamps under the towers'
wide eaves, narrow beams up the towers, the porches and arcades from within. The
great tower's letters are dark on the lit wall (sheraton_plan.py: NAME_LIT)."""
import os
import sys

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
import night  # noqa: E402
from night import GIVES, WIDE, Lamps, Places, Sheet  # noqa: E402
from sheraton_plan import SITE, UP  # noqa: E402
from sheraton_site import H  # noqa: E402

PLAN = 0.6                                       # metres from place to place on the land, seen from above
CELL, TALL = 1.5, 9                              # the open air's cells, how many one over the other
# where the lamp of a thing sits, and which way it shines; a fallen one is dark
HEADS = {'bollard': ((0, 0.74, 0), (0, 1, 0)), 'garden_lamp': ((0, 3.42, 0), (0, 1, 0)), 'mast': ((0, 7.88, 0.44), (0, -1, 0.10)), 'spot_low': ((0, 0.23, 0.10), (0, 0.9, 0.55))}


def turned(p):
    """The turn of a thing on the land, as the game makes it (ruin_block.gd)."""
    y, x, z = p[2], p[5], p[6]
    cy, sy, cx, sx, cz, sz = np.cos(y), np.sin(y), np.cos(x), np.sin(x), np.cos(z), np.sin(z)
    Y = np.array([[cy, 0, sy], [0, 1, 0], [-sy, 0, cy]])
    X = np.array([[1, 0, 0], [0, cx, -sx], [0, sx, cx]])
    Z = np.array([[cz, -sz, 0], [sz, cz, 0], [0, 0, 1]])
    return Y @ X @ Z


def sources(h):
    """All lines and single lamps of the house and of its land."""
    lines, spots = [], []
    for o in (*h.near.values(), h.land):
        lines += getattr(o, 'lines', [])
        spots += getattr(o, 'spots', [])
    r = np.random.default_rng(17)
    for p in h.props:
        if p[0] in HEADS:
            if abs(p[5]) + abs(p[6]) > 0.15 or r.random() < 0.06:
                continue                                       # it has fallen over, or its bulb is gone
            at, way = HEADS[p[0]]
            R = turned(p)
            spots.append((p[0], np.array(p[1]) + R @ at, R @ way / np.linalg.norm(way)))
        elif p[0].startswith('fanpalm') and r.random() < 0.45 and not isinstance(p[3], list) and p[3] > 0.8:
            a = r.uniform(0, 6.28)                             # a small lamp at its foot
            d = np.array([np.cos(a), 0, np.sin(a)])
            spots.append(('palm', np.array(p[1]) + d * 0.7 + UP * 0.25, UP - d * 0.25))
    return lines, spots


def triangles(outs, table):
    """All that stops light and throws it on: corners, their places on the sheet, how much of the light it gives back."""
    T, X, G = [], [], []
    for o in outs:
        for name, s in o.surf.items():
            if name in ('Lattice', 'Pane'):
                continue
            n = 0
            for i, P in enumerate(s['P']):
                t = s['T'][i] - n
                n += len(P)
                T.append(np.asarray(P)[t])
                X.append(table[id(o)][(name, i)][t])
                g = np.full(3, GIVES[name]) if name in GIVES else night.linear(np.asarray(s['C'][i], float)[0, :3]) * 0.8
                G.append(np.broadcast_to(g, (len(t), 3)))
    return np.concatenate(T), np.concatenate(X), np.concatenate(G)


def borrow(places, scene, tex, L, reach=1.0, rays=9):
    """The far drawing's light: that of the near one's walls behind (or a little before) each of its places."""
    rng = np.random.default_rng(3)
    n = len(places.P)
    k = np.where(np.abs(places.N[:, 1:2]) < 0.9, [[0.0, 1.0, 0.0]], [[1.0, 0.0, 0.0]])
    t = np.cross(k, places.N)
    t /= np.maximum(np.linalg.norm(t, axis=1, keepdims=True), 1e-9)
    b = np.cross(places.N, t)
    got, w = np.zeros((n, L.shape[2])), np.zeros(n)
    for i in range(rays):
        j = rng.uniform(-0.3, 0.3, (n, 2)) if i else np.zeros((n, 2))
        o = places.P + places.N * reach + t * j[:, :1] + b * j[:, 1:]
        hit = scene.run(o.astype(np.float32), (-places.N).astype(np.float32), np.full(n, reach * 1.7, np.float32), query='INTERSECT', output=1)
        prim = hit['primID']
        ok = (prim >= 0)
        ok[ok] = (hit['Ng'][ok] * -places.N[ok]).sum(1) >= 0
        g = np.nonzero(ok)[0]
        q, u, v = prim[g], hit['u'][g, None], hit['v'][g, None]
        x = np.round(tex[q, 0] * (1 - u - v) + tex[q, 1] * u + tex[q, 2] * v).astype(int)
        got[g] += L[x[:, 1], x[:, 0]]
        w[g] += 1
    return got / np.maximum(w, 1)[:, None], w > 0


def air(box):
    """The middles of the open air's cells over the land, and whether each is over the ground."""
    x, y, z = (np.arange(n) * CELL + a + CELL / 2 for n, a in zip(box[1], box[0]))
    Z, Y, X = np.meshgrid(z, y, x, indexing='ij')
    return np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)


def bake(h, folder):
    """Writes night.bin; gives every corner of the drawings its place on the sheet. Returns what blocks.write needs for it."""
    from scipy.spatial import cKDTree
    lines, spots = sources(h)
    lamps = Lamps()
    for kind, a, b, way, _ in lines:
        lamps.line(kind, a, b, way)
    for kind, p, way in spots:
        lamps.one(kind, p, way)
    lamps.done()

    sheet, near, far = Sheet(), Places(), Places()
    Q = np.concatenate([SITE.back(P) for n in ('Grounds', 'Basin') for P in h.land.surf[n]['P']])
    lo, hi = Q.min(0), Q.max(0)
    size = np.ceil((hi - lo) / PLAN).astype(int) + 1
    plan = sheet.add(*size)
    U, V = np.meshgrid(lo[0] + np.arange(size[0]) * PLAN, lo[1] + np.arange(size[1]) * PLAN)
    q = np.stack([U.ravel(), V.ravel()], 1)
    y = H(q)
    near.add(np.stack([SITE.at(p, t + 0.05) for p, t in zip(q, y)]), UP, plan, np.arange(len(q)))
    on = (plan, lambda P: (SITE.back(P) - lo) / PLAN)
    todo = {}
    for o, which, places in [(o, 0, near) for o in h.near.values()] + [(h.land, 2, near)] + [(o, 1, far) for o in h.fars.values() if o.surf]:
        todo[id(o)] = night.spread(o, which, sheet, places, on)
    sheet.pack()
    if os.environ.get('NIGHT_LOOK'):                           # where the places go
        use = {}
        for o in todo:
            for name, i, c, x in todo[o]:
                use.setdefault((o, name), {})[c] = sheet.w[c] * sheet.h[c]
        who = {id(o): 'near ' + k for k, o in h.near.items()} | {id(o): 'far ' + k for k, o in h.fars.items()} | {id(h.land): 'land'}
        print('  ' + ', '.join('%s %s %dk' % (who[o], n, sum(v.values()) / 1000) for (o, n), v in sorted(use.items(), key=lambda q: -sum(q[1].values()))[:26]))
    print('  sheet %d x %d, %.0f%% used, %d pieces' % (WIDE, sheet.high, 100 * sheet.n / WIDE / sheet.high, len(sheet.w)))
    outs = [*h.near.values(), h.land, *[o for o in h.fars.values() if o.surf]]
    table = {}
    for o in outs:
        t = table[id(o)] = {}
        for name, i, c, x in todo[id(o)]:
            t[(name, i)] = sheet.at[c] + x
            o.surf[name]['U2'][i] = t[(name, i)] + 0.5
            o.surf[name]['K'][i] = np.zeros(len(x), int)

    # the open air: a box of cells, square to the world
    W = np.stack([SITE.at(p) for p in ((lo[0], lo[1]), (hi[0], lo[1]), (lo[0], hi[1]), (hi[0], hi[1]))])
    base = np.array([W[:, 0].min(), SITE.o[1] - 2.8, W[:, 2].min()])
    box = (np.floor(base), np.array([int(np.ceil((W[:, 0].max() - base[0]) / CELL)) + 1, TALL, int(np.ceil((W[:, 2].max() - base[2]) / CELL)) + 1]))
    cells = air(box)
    near.add(cells, 0.0, -1, np.zeros(len(cells), int))
    near.done(sheet)
    far.done(sheet)

    T, X, G = triangles([*h.near.values(), h.land], table)
    E, B, back, free, lay = night.light(near, sheet, T, X, G, lamps)
    m = near.C >= 0
    zero = np.zeros((len(E), 1))
    L = night.smooth(sheet, lay(np.hstack([E, zero])), lay(np.hstack([B, free[:, None]])), lay(back[:, None])[:, 0] > 0.35)
    scene = night._scene_of(T)
    F, ok = borrow(far, scene[0], X, L)
    if not ok.all():                                           # nothing of the near drawing close by: its nearest wall that looks the same way
        c = np.nonzero(m)[0]
        d, j = cKDTree(np.concatenate([near.P[c], near.N[c] * 1.5], 1)).query(np.concatenate([far.P[~ok], far.N[~ok] * 1.5], 1), distance_upper_bound=4.0)
        g = np.isfinite(d)
        S = np.zeros((len(d), 4))
        S[g] = L[near.T[c[j[g]]] // WIDE, near.T[c[j[g]]] % WIDE]
        F[~ok] = S
        print('  far: %d places, %d of them without a wall behind, %d without any near' % (len(ok), (~ok).sum(), (~g).sum()))
    n = np.bincount(far.T, minlength=sheet.high * WIDE)
    F = np.stack([np.bincount(far.T, F[:, c], sheet.high * WIDE) for c in range(4)], 1) / np.maximum(n, 1)[:, None]
    L = np.where((n > 0)[:, None], F, L.reshape(-1, 4)).reshape(sheet.high, WIDE, 4)

    # how open a place is; of panes and letters: whether they are lit from within
    A = np.round(np.clip(L[..., 3], 0, 1) * 255 * night.OPEN).astype(np.uint8)
    rgb = night.coded(L[..., :3])
    for o in outs:
        for name in ('Vitre', 'Facade'):
            for i in range(len(o.surf[name]['P']) if name in o.surf else 0):
                x = np.round(table[id(o)][(name, i)][0]).astype(int)
                A[x[1], x[0]] = 0
        for (name, i), v in getattr(o, 'on', {}).items():
            x = np.round(table[id(o)][(name, i)]).astype(int)
            (x0, y0), (x1, y1) = x.min(0), x.max(0)
            A[y0:y1 + 1, x0:x1 + 1] = int(round(255 * min(v, 1.0)))

    # the air: cells inside the house take their neighbours'
    from scipy import ndimage
    a = ~m
    air_, bad = (E[a] + B[a] * 1.25).reshape(*box[1][::-1], 3), (back[a] > 0.45).reshape(box[1][::-1])
    if bad.any() and not bad.all():
        i = ndimage.distance_transform_edt(bad, return_distances=False, return_indices=True)
        air_ = air_[tuple(i)]
    Lr = night.coded(air_)
    P, D, U, V, C, I = night.glow(lines, spots)
    head = dict(most=night.MOST, sheet_size=[WIDE, sheet.high], air_box=[*box[0].tolist(), CELL], air_size=[int(v) for v in box[1]], open=night.OPEN, glow_corners=len(P), glow_triangles=len(I) // 3, lamps=len(lamps.p), metres=round(float(sum(np.linalg.norm(q[2] - q[1]) for q in lines)), 1))
    parts = dict(sheet=np.dstack([rgb, A]), air=np.concatenate([Lr, np.full((*Lr.shape[:3], 1), 255, np.uint8)], -1), glow_at=P, glow_way=D, glow_uv=U, glow_long=V, glow_col=C, glow_tri=I, light=night.for_people(spots))
    size = night.write(os.path.join(folder, 'night.bin'), head, parts)
    print('night: %d lamps and %.0f m of strips (%d sources), air %s, glow %d triangles, %.2f MB' % (len(spots), head['metres'], len(lamps.p), 'x'.join(map(str, head['air_size'])), len(I) // 3, size / 1e6))
    if os.environ.get('NIGHT_LOOK'):                           # the sheet as a picture, to look at
        import cv2
        cv2.imwrite(os.environ['NIGHT_LOOK'], np.vstack([rgb[..., ::-1], np.repeat(A[..., None], 3, 2)]))
    return np.zeros((1, 2)), np.array([WIDE, sheet.high], float)

"""The district's trees: the street tree from Poly Haven's tree_small_02 (CC0,
2 million triangles: every leaf becomes one card of its own texture, fewer and
larger), bushes from searsia_lucida, and date palms built frond by frond.
Each has a near and a far mesh; zeina_props.gd swaps them by distance.
Usage: python3 trees.py <folder with the polyhaven-models-* clones>"""
import glob, json, math, os, sys
import bpy, cv2
import numpy as np
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here); sys.path.insert(0, os.path.join(here, '../agls'))
from to_gltf import Glb
SRC = sys.argv[1]
sys.argv = [sys.argv[0], SRC, '__none__']      # (slim.py's main would run: only its helpers are wanted)
_src = open(os.path.join(here, 'slim.py')).read().rsplit('\nmain()', 1)[0]
exec(compile(_src, 'slim', 'exec'))
OUT = os.path.join(here, '../../game/art/third_party/polyhaven')
G = Glb(); MATS, MESHES, NODES = [], [], []


def put(name, parts):
    """parts: [(material, positions, normals, uvs, triangles, colours or None)]"""
    prims = []
    for mat, p, n, u, t, c in parts:
        if mat not in MATS:
            MATS.append(mat)
        a = {'POSITION': G.add(np.asarray(p, np.float32), 'VEC3', minmax=True, target=34962), 'NORMAL': G.add(np.asarray(n, np.float32), 'VEC3', target=34962), 'TEXCOORD_0': G.add(np.asarray(u, np.float32), 'VEC2', target=34962)}
        if c is not None:
            a['COLOR_0'] = G.add(np.asarray(c, np.float32), 'VEC4', target=34962)
        prims.append({'attributes': a, 'indices': G.add(np.asarray(t, np.uint32).reshape(-1), 'SCALAR', comp=5125, target=34963), 'material': MATS.index(mat)})
    MESHES.append({'name': name, 'primitives': prims}); NODES.append({'name': name, 'mesh': len(MESHES) - 1})
    print('%-18s %6d tris' % (name, sum(len(np.asarray(x[4]).reshape(-1, 3)) for x in parts)))


def gltf(model):
    g = glob.glob('%s/polyhaven-models-*/%s/1k/*.gltf' % (SRC, model))[0]
    j = json.load(open(g)); b = open(os.path.join(os.path.dirname(g), j['buffers'][0]['uri']), 'rb').read()

    def acc(i):
        a = j['accessors'][i]; v = j['bufferViews'][a['bufferView']]; o = v.get('byteOffset', 0) + a.get('byteOffset', 0)
        c = {'SCALAR': 1, 'VEC2': 2, 'VEC3': 3, 'VEC4': 4}[a['type']]
        return np.frombuffer(b, {5126: '<f4', 5123: '<u2', 5125: '<u4', 5121: 'u1'}[a['componentType']], a['count'] * c, o).reshape(-1, c)
    out = []
    for n in j['nodes']:
        if 'mesh' in n:
            for p in j['meshes'][n['mesh']]['primitives']:
                A = p['attributes']
                out.append((n['name'], j['materials'][p['material']]['name'], acc(A['POSITION']), acc(A['NORMAL']), acc(A['TEXCOORD_0']), acc(p['indices']).reshape(-1, 3)))
    return os.path.dirname(g), out


def cutout(folder, src, dst, uv, tri, size=1024):
    """The leaf texture with the alpha its mesh had cut out, colours bled past the edge."""
    im = cv2.imread(os.path.join(folder, 'textures', src)); s = im.shape[0]
    m = np.zeros((s, s), np.uint8)
    q = np.round((uv % 1.0)[tri] * s * 16).astype(np.int32)
    flat = np.ptp(q, axis=1).max(1) < s * 8
    for k in q[flat]:
        cv2.fillConvexPoly(m, k, 255, cv2.LINE_AA, 4)
    inside = m > 200
    _, lab = cv2.distanceTransformWithLabels((~inside).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    ys, xs = np.nonzero(inside); order = np.zeros(lab.max() + 1, np.int64); order[lab[ys, xs]] = np.arange(len(ys))
    pick = order[lab]; im = im[ys[pick], xs[pick]]
    cv2.imwrite(os.path.join(OUT, 'tex', dst), np.dstack([im, m]), [cv2.IMWRITE_PNG_COMPRESSION, 9])
    return m


def wood(p, n, u, t, want):
    me = bpy.data.meshes.new('w'); me.from_pydata((p[:, [0, 2, 1]] * [1, -1, 1]).tolist(), [], t.tolist())
    l = me.uv_layers.new(); vi = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', vi)
    uv = u[vi].copy(); uv[:, 1] = 1 - uv[:, 1]; l.data.foreach_set('uv', uv.reshape(-1))
    ob = bpy.data.objects.new('w', me); bpy.context.collection.objects.link(ob)
    slim(ob, want); A = arrays(ob); bpy.data.objects.remove(ob)
    return list(A.values())[0]


def leaves(p, u, t, count, grow, seed, centre):
    """One card per leaf: the plane its own uv map lies in, grown so that fewer cover as much."""
    e = np.vstack([t[:, [0, 1]], t[:, [1, 2]]]); k, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), shape=(len(p), len(p))), directed=False)
    order = np.argsort(lab, kind='stable'); cut = np.searchsorted(lab[order], np.arange(k + 1))
    rng = np.random.default_rng(seed); ids = rng.permutation(k)
    P, N, U, T, C = [], [], [], [], []
    for i in ids:
        if len(P) >= count:
            break
        v = order[cut[i]:cut[i + 1]]
        if len(v) < 4:
            continue
        q, w = p[v], u[v]
        A = np.hstack([w, np.ones((len(w), 1))]); M, _, rk, _ = np.linalg.lstsq(A, q, rcond=None)
        if rk < 3:
            continue
        lo, hi = w.min(0), w.max(0)
        if (hi - lo).max() > 0.6 or (hi - lo).min() < 0.004:
            continue
        c = np.array([[lo[0], lo[1]], [hi[0], lo[1]], [hi[0], hi[1]], [lo[0], hi[1]]])
        X = np.hstack([c, np.ones((4, 1))]) @ M; mid = X.mean(0); X = mid + (X - mid) * grow
        n = np.cross(X[1] - X[0], X[3] - X[0]); n /= max(np.linalg.norm(n), 1e-9)
        out = mid - centre; out = out / max(np.linalg.norm(out), 1e-9)
        if n @ out < 0:
            n = -n
        n = n * 0.45 + out * 0.8; n /= np.linalg.norm(n)
        b = 4 * len(P); P.append(X); N.append(np.repeat(n[None], 4, 0)); U.append(c); T.append([[b, b + 1, b + 2], [b, b + 2, b + 3]])
        dep = np.clip(np.linalg.norm((mid - centre) / [1.0, 1.0, 1.0]) / 2.0, 0, 1)      # darker inside the crown
        C.append(np.repeat([[0.55 + 0.45 * dep, rng.random(), 0, 1]], 4, 0))
    return np.vstack(P), np.vstack(N), np.vstack(U), np.vstack(T), np.vstack(C)


def big(p, n, u, t, least):
    """The islands of a mesh longer than `least` metres."""
    e = np.vstack([t[:, [0, 1]], t[:, [1, 2]]]); k, lab = connected_components(coo_matrix((np.ones(len(e), np.int8), (e[:, 0], e[:, 1])), shape=(len(p), len(p))), directed=False)
    lo = np.full((k, 3), 1e9); hi = -lo; np.minimum.at(lo, lab, p); np.maximum.at(hi, lab, p)
    ok = (hi - lo).max(1) > least; t = t[ok[lab[t[:, 0]]]]; v, inv = np.unique(t, return_inverse=True)
    return p[v], n[v], u[v], inv.reshape(-1, 3)


def street_tree():
    folder, prims = gltf('tree_small_02')
    P = {m: (p, n, u, t) for _, m, p, n, u, t in prims}
    lp, ln, lu, lt = P['tree_small_02_leaves']
    cutout(folder, 'tree_small_02_leaves_diff_1k.jpg', 'street_tree_leaves_diff.png', lu, lt)
    for a, b in (('tree_small_02_diff_1k.jpg', 'street_tree_bark_diff.jpg'), ('tree_small_02_nor_gl_1k.jpg', 'street_tree_bark_nor.jpg')):
        cv2.imwrite(os.path.join(OUT, 'tex', b), cv2.resize(cv2.imread(os.path.join(folder, 'textures', a)), (512, 512), interpolation=cv2.INTER_AREA), [cv2.IMWRITE_JPEG_QUALITY, 88])
    bp, bn, bu, bt = P['tree_small_02_branches']; tp, tn, tu, tt = P['tree_small_02_trunk']
    base = np.array([tp[tp[:, 1] < tp[:, 1].min() + 0.1][:, 0].mean(), tp[:, 1].min(), tp[tp[:, 1] < tp[:, 1].min() + 0.1][:, 2].mean()])
    crown = lp.mean(0)
    for tag, nl, grow, w1, w2 in (('near', 7600, 2.15, 2200, 3200), ('far', 1300, 5.0, 420, 380)):
        parts = []
        for q, want in (((tp, tn, tu, tt), w1), (big(bp, bn, bu, bt, 0.22 if tag == 'near' else 0.8), w2)):
            a = wood(*q, want); parts.append(('street_tree_bark', a[0] - base, a[1], a[2], a[3], None))
        for s in range(1 if tag == 'far' else 1):
            x = leaves(lp, lu, lt, nl, grow, 3 + s, crown); parts.append(('street_tree_leaves', x[0] - base, x[1], x[2], x[3], x[4]))
        put('street_tree_' + tag, parts)


def bushes():
    folder, prims = gltf('searsia_lucida')
    lv = [x for x in prims if x[1].endswith('leaves') or 'leaf' in x[1]] or [x for x in prims]
    print(sorted({(x[0], x[1], len(x[5])) for x in prims}))
    allu = np.vstack([x[4] for x in lv]); off = 0; allt = []
    for x in lv:
        allt.append(x[5].astype(np.int64) + off); off += len(x[4])
    cutout(folder, 'searsia_lucida_diff_1k.jpg', 'bush_leaves_diff.png', allu, np.vstack(allt))
    for tag, node in (('a', 'searsia_lucida_a_LOD0'), ('b', 'searsia_lucida_c_LOD0'), ('c', 'searsia_lucida_e_LOD0')):
        me = [x for x in prims if x[0] == node]
        allp = np.vstack([x[2] for x in me]); base = np.array([allp[:, 0].mean(), allp[:, 1].min(), allp[:, 2].mean()]); c = np.array([allp[:, 0].mean(), allp[:, 1].min() + np.ptp(allp[:, 1]) * 0.45, allp[:, 2].mean()])
        parts = []
        for _, m, p, n, u, t in me:
            if m.endswith('leaves'):
                x = leaves(p, u, t, {'a': 2400, 'b': 1700, 'c': 800}[tag], 1.8, 5, c); parts.append(('bush_leaves', x[0] - base, x[1], x[2], x[3], x[4]))
            else:
                q = big(p, n, u, t, 0.12 if m.endswith('twigs') else 0.05); a = wood(*q, 900); parts.append(('bush_leaves', a[0] - base, a[1], a[2], a[3], np.repeat([[0.9, 0.5, 1, 1]], len(a[0]), 0)))
        put('bush_green_' + tag, parts)


# --- date palms ------------------------------------------------------------------------

def frame(d):
    s = np.cross(d, [0, 1, 0]); s = s / max(np.linalg.norm(s), 1e-6); return s, np.cross(s, d)


def frond_curve(rng, yaw, tilt, length, sag, k=12):
    """Points and directions along one frond's stem: it leaves the crown at `tilt` from upright and bends under its weight."""
    p = np.zeros(3); a = tilt; out = [p.copy()]; ds = []; step = length / k; roll = rng.normal(0, 0.10)
    for i in range(k):
        d = np.array([math.sin(a) * math.cos(yaw), math.cos(a), math.sin(a) * math.sin(yaw)]); ds.append(d)
        p = p + d * step; out.append(p.copy()); a = min(a + sag * step * (0.35 + 1.1 * i / k), 3.05); yaw += roll * step * 0.25
    ds.append(ds[-1]); return np.array(out), np.array(ds)


def palm(name, seed, height, live, dead, lean):
    rng = np.random.default_rng(seed)
    # the trunk: a gently bent axis, clothed in the stubs of cut fronds
    n = 26; ax = np.array([[lean[0] * (t ** 2), height * t, lean[1] * (t ** 2)] for t in np.linspace(0, 1, n)])
    rad = lambda t: 0.205 + 0.13 * math.exp(-t * 14) - 0.03 * t + 0.05 * math.exp(-(1 - t) * 16)
    P, N, U, T = [], [], [], []
    sides = 14
    for i, t in enumerate(np.linspace(0, 1, n)):
        d = ax[min(i + 1, n - 1)] - ax[max(i - 1, 0)]; d /= np.linalg.norm(d); s, u = frame(np.array([1.0, 0, 0]) if abs(d[1]) > 0.999 else d); s = np.cross(d, [0, 0, 1.0]); s /= np.linalg.norm(s); u = np.cross(s, d)
        for k in range(sides + 1):
            a = 2 * math.pi * k / sides; o = s * math.cos(a) + u * math.sin(a); r = rad(t) * (0.93 + 0.03 * math.sin(k * 5 + i))
            P.append(ax[i] + o * r); N.append(o); U.append([k / sides * 2, t * height / 0.75])
    for i in range(n - 1):
        for k in range(sides):
            a = i * (sides + 1) + k; b = a + sides + 1; T += [[a, a + 1, b + 1], [a, b + 1, b]]
    m0 = len(P); core = (np.array(P), np.array(N), np.array(U), np.array(T))
    BP, BN, BU, BT = [], [], [], []
    rows = int(height / 0.062)
    for i in range(rows):
        t = (i + 0.5) / rows; c = np.array([np.interp(t, np.linspace(0, 1, n), ax[:, j]) for j in range(3)]); a = i * 2.399963 * 1.0
        for q in range(4):
            aa = a + q * math.pi / 2 + rng.normal(0, 0.06); o = np.array([math.cos(aa), 0, math.sin(aa)]); sd = np.array([-math.sin(aa), 0, math.cos(aa)])
            r = rad(t); w = rng.uniform(0.055, 0.080); h = rng.uniform(0.085, 0.125); jut = rng.uniform(0.022, 0.05) * (1 + 1.6 * math.exp(-(1 - t) * 9)); up = np.array([0, 1.0, 0])
            a0 = c + o * r * 0.94 - up * h * 0.5; b0 = c + o * (r * 0.95) + up * h * 0.5
            v = [a0 - sd * w, a0 + sd * w, b0 + o * jut + sd * w * 0.62, b0 + o * jut - sd * w * 0.62, b0 + up * h * 0.12 + sd * w * 0.5 - o * 0.02, b0 + up * h * 0.12 - sd * w * 0.5 - o * 0.02]
            f = [[0, 1, 2], [0, 2, 3], [3, 2, 4], [3, 4, 5]]
            for tri in f:
                x = np.array([v[z] for z in tri]); nn = np.cross(x[1] - x[0], x[2] - x[0]); nn /= max(np.linalg.norm(nn), 1e-9)
                if nn @ (o + up * 0.2) < 0:
                    x = x[::-1]; nn = -nn
                b = len(BP); BP += list(x); BN += [nn] * 3; BT.append([b, b + 1, b + 2])
                BU += [[(aa / (2 * math.pi) * 2 + (y - c) @ sd * 1.4) % 8, (t * height + (y - c)[1]) / 0.75] for y in x]
    # (Godot's triangles face the other way round from numpy's cross: checked in the sheet)
    trunk = ('palm_trunk', np.vstack([core[0], BP]), np.vstack([core[1], BN]), np.vstack([core[2], BU]), np.vstack([core[3], np.array(BT) + m0]), None)
    # the crown
    top = ax[-1]; LP, LN, LU, LT, LC = [], [], [], [], []; FP, FN, FU, FT, FC = [], [], [], [], []
    total = live + dead
    for i in range(total):
        isdead = i >= live; age = (i / live) if not isdead else 1.0
        yaw = i * 2.399963 + rng.normal(0, 0.12)
        tilt = (0.10 + 1.25 * age ** 0.8 + rng.normal(0, 0.07)) if not isdead else rng.uniform(1.9, 2.5)
        ln = rng.uniform(3.0, 3.8) * (0.72 + 0.28 * math.sin(min(age * 2.2 + 0.4, 1.57))) if not isdead else rng.uniform(2.0, 2.9)
        sag = rng.uniform(0.17, 0.27) + 0.05 * age if not isdead else rng.uniform(0.5, 0.8)
        pts, ds = frond_curve(rng, yaw, tilt, ln, sag)
        foot = top + np.array([math.cos(yaw), 0, math.sin(yaw)]) * 0.10 + np.array([0, -0.32 * age - (rng.uniform(0.05, 0.4) if isdead else 0), 0]); pts = pts + foot
        base = np.array([0.26, 0.33, 0.13]) * rng.uniform(0.78, 1.15); base = base * (1 - 0.35 * age) + np.array([0.40, 0.36, 0.17]) * 0.35 * age
        if isdead:
            base = np.array([0.46, 0.34, 0.20]) * rng.uniform(0.7, 1.1)
        # stem: three-sided, flattened at its foot
        for k in range(len(pts)):
            s, u = frame(ds[k]); w = 0.045 * (1 - k / len(pts)) ** 1.3 + 0.006
            b = len(LP) if k == 0 else b
            for v, nn in ((s * w, s), (u * w * 0.55, u), (-s * w, -s)):
                LP.append(pts[k] + v); LN.append(nn); LU.append([0, 0]); LC.append([*(base * 1.25 + [0.05, 0.03, 0.0]), k / len(pts)])
            if k:
                z = len(LP) - 6
                for e in ((0, 1), (1, 2), (2, 0)):
                    LT += [[z + e[0], z + e[1], z + 3 + e[1]], [z + e[0], z + 3 + e[1], z + 3 + e[0]]]
        cnt = 46 if not isdead else 26
        for k in range(cnt):
            t = 0.16 + 0.84 * (k + rng.random() * 0.6) / cnt; f = t * (len(pts) - 1); a = int(min(f, len(pts) - 2)); p = pts[a] + (pts[a + 1] - pts[a]) * (f - a); d = ds[a]
            s, u = frame(d); L = (0.16 + 0.36 * math.sin(min(max((t - 0.1) / 0.9, 0) ** 0.7 * math.pi, math.pi)) ** 0.8) * rng.uniform(0.85, 1.12)
            for sg in (-1, 1):
                if isdead and rng.random() < 0.3:
                    continue
                rank = rng.choice([0.12, 0.42, 0.7]) if not isdead else rng.uniform(-0.5, 0.3)
                dr = s * sg * 0.80 + u * rank + d * (0.62 + 0.5 * t); dr /= np.linalg.norm(dr)
                wd = np.cross(dr, u); wd = wd / max(np.linalg.norm(wd), 1e-6) * 0.0165 * (1.25 if L > 0.35 else 0.9)
                mid = p + dr * L * 0.42; tip = p + dr * L + np.array([0, -L * (0.10 if not isdead else 0.45), 0])
                nn = np.cross(wd, dr); nn /= max(np.linalg.norm(nn), 1e-9); nn = nn if nn[1] > 0 else -nn
                b = len(LP); LP += [p, mid - wd, mid + wd, tip]; LN += [nn] * 4; LU += [[0, 0]] * 4
                c = base * rng.uniform(0.8, 1.2); ti = c * 0.75 + np.array([0.42, 0.36, 0.18]) * 0.25
                LC += [[*(c * 0.8), t], [*c, t], [*c, t], [*ti, t]]; LT += [[b, b + 1, b + 3], [b, b + 3, b + 2]]
        # the same frond as one bent card, for the distance
        idx = [0, 3, 6, 9, 12]; bb = len(FP)
        for q, k in enumerate(idx):
            s, u = frame(ds[k]); wv = 0.46
            for sg, uu in ((-1, 0.0), (0, 0.5), (1, 1.0)):
                FP.append(pts[k] + s * sg * wv * 0.86 + u * (0.17 if sg else 0.0)); nn = u + np.array([0, 0.6, 0]); FN.append(nn / np.linalg.norm(nn)); FU.append([uu, 1 - k / 12]); FC.append([*(base * 1.05), k / 12])
            if q:
                for e in (0, 1):
                    z = bb + (q - 1) * 3 + e; FT += [[z, z + 1, z + 4], [z, z + 4, z + 3]]
    # date stalks under the crown
    for i in range(4 if live > 30 else 0):
        yaw = rng.uniform(0, 6.28); pts, ds = frond_curve(rng, yaw, 1.0, 1.0, 1.7, 6); pts = pts + top + [0, -0.15, 0]
        for k in range(1, len(pts)):
            s, u = frame(ds[k]); z = len(LP)
            for q in (pts[k - 1], pts[k]):
                LP += [q - s * 0.014, q + s * 0.014]; LN += [u, u]; LU += [[0, 0]] * 2; LC += [[0.62, 0.36, 0.10, 0.3]] * 2
            LT += [[z, z + 1, z + 3], [z, z + 3, z + 2]]
        for k in range(26):
            e = pts[-1] + rng.normal(0, 0.055, 3) + [0, -rng.uniform(0, 0.36), 0]; z = len(LP)
            for v in ([0, 0.02, 0], [0.013, 0, 0], [0, 0, 0.013], [-0.013, 0, -0.007], [0, -0.02, 0]):
                LP.append(e + v); nn = np.array(v) + 1e-6; LN.append(nn / np.linalg.norm(nn)); LU.append([0, 0]); LC.append([0.44, 0.21, 0.07, 0.3])
            LT += [[z, z + 1, z + 2], [z, z + 2, z + 3], [z, z + 3, z + 1], [z + 4, z + 2, z + 1], [z + 4, z + 3, z + 2], [z + 4, z + 1, z + 3]]
    put(name + '_near', [trunk, ('palm_leaf', LP, LN, LU, LT, LC)])
    keep = np.arange(0, len(core[3])); put(name + '_far', [('palm_trunk', core[0], core[1], core[2], core[3], None), ('palm_card', FP, FN, FU, FT, FC)])


def frond_card():
    """One frond seen from above, white on clear: the far palms' texture (the card's colour comes from its vertices)."""
    W, H = 256, 1024; S = 4; im = np.zeros((H * S // 2, W * S // 2), np.uint8); h, w = im.shape; rng = np.random.default_rng(1)
    cv2.line(im, (w // 2, h), (w // 2, int(h * 0.02)), 255, 7)
    for k in range(84):
        t = 0.14 + 0.86 * k / 84; L = (0.30 + 0.70 * math.sin(min(max((t - 0.1) / 0.9, 0) ** 0.7 * math.pi, math.pi)) ** 0.8) * w * 0.52
        for sg in (-1, 1):
            a = 0.92 - 0.35 * t + rng.normal(0, 0.05); x0, y0 = w / 2, h * (1 - t); d = np.array([sg * math.sin(a), -math.cos(a)]); LL = L * rng.uniform(0.8, 1.05); nrm = np.array([-d[1], d[0]]) * 2.6
            q = np.array([[x0, y0], [x0, y0] + d * LL * 0.42 + nrm, [x0, y0] + d * LL, [x0, y0] + d * LL * 0.42 - nrm]); cv2.fillConvexPoly(im, np.round(q * 8).astype(np.int32), 255, cv2.LINE_AA, 3)
    a = cv2.resize(im, (W, H), interpolation=cv2.INTER_AREA); cv2.imwrite(os.path.join(OUT, 'tex', 'palm_card_diff.png'), np.dstack([np.full((H, W, 3), 235, np.uint8), a]))


street_tree(); bushes(); frond_card()
palm('palm_a', 11, 6.4, 44, 12, (0.55, 0.2)); palm('palm_b', 23, 8.6, 48, 16, (-0.7, 0.35)); palm('palm_c', 37, 4.4, 36, 8, (0.15, -0.25))
doc = {'asset': {'version': '2.0', 'generator': 'trees.py'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(NODES)))}], 'nodes': NODES, 'meshes': MESHES, 'materials': [{'name': m, 'doubleSided': True} for m in MATS]}
save(G, os.path.join(OUT, 'trees.glb'), doc); print('trees.glb %.1f MB' % (os.path.getsize(os.path.join(OUT, 'trees.glb')) / 1e6))

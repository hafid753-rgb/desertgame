"""Bakes the detailed parts onto the game mesh and paints them.
python3 bake.py <coat|cloth|gear> [size] -> work/tx_<set>_c.png (colour), _n.png (OpenGL normal), _r.png (occlusion, roughness, metal)
Others use it too (tools/people): LOW, HIGH and BODY name their files in work/, PAINT the module with their recipes."""
import sys, time, os, importlib
ENV = os.environ.get
import numpy as np
from types import SimpleNamespace as NS
from numba import njit, prange
from scipy.spatial import cKDTree
from embreex import rtcore_scene as rtcs
from embreex.mesh_construction import TriangleMesh
from PIL import Image
import noise3 as nz; paint = importlib.import_module(ENV('PAINT', 'paint'))
from normals import corner_normals
ST = sys.argv[1]; RES = int(sys.argv[2]) if len(sys.argv) > 2 else 4096; ONLY = sys.argv[3].split(',') if len(sys.argv) > 3 else None; t0 = time.time(); log = lambda *a: print('>>', *a, round(time.time() - t0, 1), 's', flush=True)
low = np.load('work/%s.npy' % ENV('LOW', 'low'), allow_pickle=True); hi = np.load('work/%s.npy' % ENV('HIGH', 'high'), allow_pickle=True).item(); HATTR = 'work/hattr.npy' if ENV('LOW', 'low') == 'low' else 'work/hattr_%s.npy' % ENV('LOW'); SOFT = ('daraa', 'wrap', 'veil', 'robe'); HP, DE = hi['parts'], hi['decals']; nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
AC = os.path.exists(HATTR) and np.load(HATTR, allow_pickle=True).item()


def curvature(V, F, N, rings=1):
    """Per vertex, 1/m: ridges above zero, hollows below."""
    e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); d = V[e[:, 1]] - V[e[:, 0]]; l = np.linalg.norm(d, axis=1) + 1e-7; c = ((N[e[:, 1]] - N[e[:, 0]]) * d).sum(1) / l ** 2; s = np.zeros(len(V)); w = np.zeros(len(V))
    for k in (0, 1): np.add.at(s, e[:, k], c); np.add.at(w, e[:, k], 1)
    s /= np.maximum(w, 1)
    for _ in range(rings): t = s.copy() * w; np.add.at(t, e[:, 0], s[e[:, 1]]); np.add.at(t, e[:, 1], s[e[:, 0]]); s = t / np.maximum(2 * w, 1)
    return s


ANG = lambda m, name: -1.1 if name in ('coat', 'shirt', 'pants', 'scarf', 'bag', 'lid') + SOFT or m in ('Glove', 'Boot', 'Tape', 'Rag', 'Rag2', 'Blanket', 'Rope', 'Cord', 'Lens', 'Flask', 'Felt') else .5
def attr(q, name):
    V, F = np.asarray(q['V'], float), np.asarray(q['F'], int); N = np.zeros_like(V); n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); [np.add.at(N, F[:, k], n) for k in range(3)]; N = nrm(N); q['N'] = N; q['CN'] = corner_normals(V, F, ANG(q['mat'], name)); q['curv'] = curvature(V, F, N, 2 if name in ('coat', 'shirt', 'pants', 'scarf') + SOFT else 1)


for q in HP: attr(q, q['name'])
for q in DE: attr(q, q['part'])
log('normals and curvature')
# ------------------------------------------------------------------ open sky at every detailed vertex, among everything he wears
if not AC or AC['n'] != sum(len(q['V']) for q in HP) + sum(len(q['V']) for q in DE):
    f = np.load('work/%s.npy' % ENV('BODY', 'fit'), allow_pickle=True).item(); R = np.load('work/reom.npy', allow_pickle=True).item(); bF = np.array([[p[0], p[i], p[i + 1]] for p, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6) for i in range(1, len(p) - 1)]); sc = rtcs.EmbreeScene(); keep = [TriangleMesh(sc, np.asarray(q['V'], np.float32), np.asarray(q['F'], np.int32)) for q in HP] + [TriangleMesh(sc, f['V'].astype(np.float32), bF.astype(np.int32))]
    K = 160; i_ = np.arange(K) + .5; z = np.sqrt(1 - i_ / K); r = np.sqrt(i_ / K); a = i_ * 2.399963; hemi = np.stack([r * np.cos(a), r * np.sin(a), z], 1); ao = []; rng = np.random.default_rng(0)
    for q in HP + DE:
        V, N = np.asarray(q['V'], float), q['N']; x = nrm(np.cross(N, np.where(np.abs(N[:, 2:3]) < .9, [[0, 0, 1.]], [[1., 0, 0]]))); y = np.cross(N, x); ph = rng.uniform(0, 6.283, len(V)); x, y = x * np.cos(ph)[:, None] + y * np.sin(ph)[:, None], y * np.cos(ph)[:, None] - x * np.sin(ph)[:, None]; o = np.zeros((len(V), 2))
        for s in range(0, len(V), 8000):
            v = slice(s, s + 8000); D = (hemi[None, :, :1] * x[v][:, None] + hemi[None, :, 1:2] * y[v][:, None] + hemi[None, :, 2:] * N[v][:, None]).reshape(-1, 3).astype(np.float32); O = np.repeat(V[v] + N[v] * .0012, K, 0).astype(np.float32); t = sc.run(O, D, dists=np.full(len(O), .25, np.float32), query='DISTANCE').reshape(-1, K); o[v, 0] = (np.minimum(t, .25) / .25).mean(1) ** 1.0; o[v, 1] = (np.minimum(t, .03) / .03).mean(1)
        ao.append(o.astype(np.float32))
    AC = dict(n=sum(len(q['V']) for q in HP) + sum(len(q['V']) for q in DE), ao=ao); np.save(HATTR, AC, allow_pickle=True); log('open sky')
def clear_specks(q, o):
    """Points that some layer beneath pokes through are pitch dark for no reason: small dark islands take their neighbours' light."""
    F, n = np.asarray(q['F'], int), len(q['V']); dark = o[:, 0] < .10; k = dark[F[:, [0, 1, 2]]] & dark[F[:, [1, 2, 0]]]
    if not dark.any() or dark.all(): return o
    a, b = np.concatenate([F[:, 0][k[:, 0]], F[:, 1][k[:, 1]], F[:, 2][k[:, 2]]]), np.concatenate([F[:, 1][k[:, 0]], F[:, 2][k[:, 1]], F[:, 0][k[:, 2]]]); lab = connected_components(coo_matrix((np.ones(len(a)), (a, b)), (n, n)), directed=False)[1]; big = np.bincount(lab[dark], minlength=lab.max() + 1); size = np.linalg.norm(np.asarray(q['V'])[F[:, 0]] - np.asarray(q['V'])[F[:, 1]], axis=1).mean(); bad = dark & (big[lab] * size ** 2 < 2.5e-4)          # up to 2.5 cm2
    if not bad.any(): return o
    o = o.copy(); e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); known = ~bad
    for _ in range(40):
        s = np.zeros((n, 2)); w = np.zeros(n)
        for i, j in ((0, 1), (1, 0)): m = known[e[:, j]]; np.add.at(s, e[m, i], o[e[m, j]]); np.add.at(w, e[m, i], 1)
        new = bad & ~known & (w > 0); o[new] = s[new] / w[new][:, None]; known |= new
        if known[bad].all(): break
    for _ in range(6):
        s = np.zeros((n, 2)); w = np.zeros(n)
        for i, j in ((0, 1), (1, 0)): np.add.at(s, e[:, i], o[e[:, j]]); np.add.at(w, e[:, i], 1)
        o[bad] = (s[bad] / np.maximum(w[bad], 1)[:, None])
    q['specks'] = int(bad.sum()); return o


from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components
for q, o in zip(HP + DE, AC['ao']):
    q['ao'] = clear_specks(q, o)
    if q.get('name', '').startswith(('tape_', 'arm_wrap', 'leg_wrap')): q['ao'] = .55 + .45 * q['ao']          # turns of one strip lie on each other: the ones below are not black
log('dark specks cleared', [(q.get('name', q.get('part')), q['specks']) for q in HP + DE if q.get('specks')][:30])
# ------------------------------------------------------------------ the sheet
@njit(cache=True)
def raster(T, RES, tri, b1, b2):
    for i in range(len(T)):
        x0, y0, x1, y1, x2, y2 = T[i, 0, 0], T[i, 0, 1], T[i, 1, 0], T[i, 1, 1], T[i, 2, 0], T[i, 2, 1]; d = (x1 - x0) * (y2 - y0) - (x2 - x0) * (y1 - y0)
        if abs(d) < 1e-9: continue
        for r in range(max(int(np.floor(min(y0, y1, y2) - .5)), 0), min(int(np.ceil(max(y0, y1, y2) + .5)), RES)):
            for c in range(max(int(np.floor(min(x0, x1, x2) - .5)), 0), min(int(np.ceil(max(x0, x1, x2) + .5)), RES)):
                px, py = c + .5, r + .5; u = ((px - x0) * (y2 - y0) - (x2 - x0) * (py - y0)) / d; v = ((x1 - x0) * (py - y0) - (px - x0) * (y1 - y0)) / d
                if u >= -1e-5 and v >= -1e-5 and u + v <= 1.00001: tri[r, c] = i; b1[r, c] = u; b2[r, c] = v


L = [(i, q) for i, q in enumerate(low) if q['set'] == ST and (ONLY is None or q['name'] in ONLY)]; TV, TN, TT, TB, UV, TF, PART, PPM = [], [], [], [], [], [], [], []; k0 = 0
for j, (i, q) in enumerate(L):
    lv, lf, vm, uf, uv = q['lv'], q['lf'], q['vm'], q['uf'], q['uv']; N = q['vn']; V = lv[vm]
    # tangents as MikkTSpace has them: per chart vertex, weighted by the corner's angle
    p, w = V[uf], uv[uf]; e1, e2 = p[:, 1] - p[:, 0], p[:, 2] - p[:, 0]; d1, d2 = w[:, 1] - w[:, 0], w[:, 2] - w[:, 0]; det = d1[:, 0] * d2[:, 1] - d1[:, 1] * d2[:, 0]; sg = np.where(det < 0, -1.0, 1.0); t = nrm((e1 * d2[:, 1:] - e2 * d1[:, 1:]) * sg[:, None]); T = np.zeros_like(V); S = np.zeros(len(V))
    for k in range(3): a, b = nrm(p[:, (k + 1) % 3] - p[:, k]), nrm(p[:, (k + 2) % 3] - p[:, k]); an = np.arccos(np.clip((a * b).sum(1), -1, 1)); nv = N[uf[:, k]]; tp = nrm(t - nv * (t * nv).sum(1)[:, None]); np.add.at(T, uf[:, k], tp * an[:, None]); np.add.at(S, uf[:, k], sg * an)
    T = nrm(T - N * (T * N).sum(1)[:, None]); S = np.where(S < 0, -1.0, 1.0); q['N'], q['T'], q['S'] = N, T, S; TV.append(V); TN.append(N); TT.append(T); TB.append(np.cross(N, T) * S[:, None]); UV.append(uv); TF.append(uf + k0); PART.append(np.full(len(uf), j)); PPM.append(q['ppm'] * RES / 4096); k0 += len(V)
np.save('work/tan_%s.npy' % ST, {i: (q['N'], q['T'], q['S']) for i, q in L}, allow_pickle=True)
TV, TN, TT, TB, UV, TF, PART = (np.concatenate(a) for a in (TV, TN, TT, TB, UV, TF, PART)); px = UV * [RES, -RES] + [0, RES]; tri = np.full((RES, RES), -1, np.int32); b1, b2 = np.zeros((RES, RES), np.float32), np.zeros((RES, RES), np.float32); raster(px[TF].astype(np.float64), RES, tri, b1, b2); log('sheet', RES, 'covered', round(float((tri >= 0).mean()), 3))
C8 = np.zeros((RES, RES, 3), np.uint8); R8 = np.zeros((RES, RES, 3), np.uint8); WV = np.zeros((RES, RES, 3), np.uint8); H = np.zeros((RES, RES), np.float32); NB = np.zeros((RES, RES, 3), np.float16); NB[..., 2] = 1
sel = np.nonzero(tri.ravel() >= 0)[0]; pid = PART[tri.ravel()[sel]]; order = np.argsort(pid, kind='stable'); sel, pid = sel[order], pid[order]; cut = np.searchsorted(pid, np.arange(len(L) + 1)); srgb = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055)


def target(name, src_set):
    """What is painted onto this part besides itself."""
    m = []
    for q in DE:
        b = q['part'].replace('_thread', '')
        if q['src'] == 'gear3': t = 'pants' if b == 'knee_patch' else 'coat'
        else: t = {'lid_hole': 'lid_strap', 'belt_eye': 'belt'}.get(q['part'], b)
        if t == name: m.append(q)
    return m


for j, (i, q) in enumerate(L):
    ix = sel[cut[j]:cut[j + 1]]
    if not len(ix): continue
    hp = HP[i]; ov = target(q['name'], ST); G = [hp] + ov; sc = rtcs.EmbreeScene(); kp = [TriangleMesh(sc, np.asarray(g['V'], np.float32), np.asarray(g['F'], np.int32)) for g in G]; off = .012 if q['name'] == 'coat' else .009 if q['name'] in ('pants', 'shirt', 'scarf', 'bag', 'lid') + SOFT else .0022 if q['mat'] in ('Rope', 'Cord', 'Steel', 'Brass') else .0045; aux = paint.prepare(hp, q['name'])
    for s in range(0, len(ix), 1500000):
        ii = ix[s:s + 1500000]; r, c = ii // RES, ii % RES; ti = tri[r, c]; u, v = b1[r, c], b2[r, c]; w = np.stack([1 - u - v, u, v], 1)[..., None]; f = TF[ti]; P = (TV[f] * w).sum(1); N = nrm((TN[f] * w).sum(1)); T = nrm((TT[f] * w).sum(1)); B = nrm((TB[f] * w).sum(1)); m = len(P)
        D = -N; O = P + N * off; res = sc.run(O.astype(np.float32), D.astype(np.float32), output=1); g, pr, uu, vv = res['geomID'].copy(), res['primID'].copy(), res['u'].copy(), res['v'].copy(); bad = (pr < 0) | (res['tfar'] > 2.4 * off)
        good = ~bad; ng = res['Ng']; ng = ng / np.maximum(np.linalg.norm(ng, axis=1, keepdims=True), 1e-20)
        if bad.any():                                                        # nothing straight in front: the nearest point there is
            t_ = cKDTree(np.concatenate([x['V'] for x in G])); st0 = np.cumsum([0] + [len(x['V']) for x in G]); k = t_.query(P[bad])[1]; gi = np.searchsorted(st0, k, 'right') - 1
        nH = np.empty((m, 3), np.float32); at = {k: np.zeros(m, np.float32) for k in ('ao', 'nook', 'curv', 'sx', 'sy', 'wid', 'lx', 'ly', 'lz')}; mat = np.zeros(m, np.int16); names = []
        for gk, x in enumerate(G):
            names.append(x['mat']); a = good & (g == gk)
            def put(where, fi, bw, cn):
                fv = np.asarray(x['F'])[fi]; nH[where] = (x['CN'][fi] * bw[..., None]).sum(1) if cn else x['N'][fv[:, 0]]; at['ao'][where] = (x['ao'][:, 0][fv] * bw).sum(1); at['nook'][where] = (x['ao'][:, 1][fv] * bw).sum(1); at['curv'][where] = (x['curv'][fv] * bw).sum(1); mat[where] = gk
                if x.get('st') is not None: at['sx'][where] = (np.asarray(x['st'])[:, 0][fv] * bw).sum(1); at['sy'][where] = (np.asarray(x['st'])[:, 1][fv] * bw).sum(1)
                if x.get('wid') is not None: at['wid'][where] = (np.asarray(x['wid'])[fv] * bw).sum(1)
                if x.get('loc') is not None: lc = np.asarray(x['loc'], float); [at[k_].__setitem__(where, (lc[:, n_][fv] * bw).sum(1)) for n_, k_ in enumerate(('lx', 'ly', 'lz'))]
            if a.any(): put(a, pr[a], np.stack([1 - uu[a] - vv[a], uu[a], vv[a]], 1), True)
            if bad.any():
                bb = np.nonzero(bad)[0][gi == gk]
                if len(bb):
                    if 'v2f' not in x: x['v2f'] = np.zeros(len(x['V']), int); x['v2f'][np.asarray(x['F'])[:, 0]] = np.arange(len(x['F'])); x['v2f'][np.asarray(x['F'])[:, 1]] = np.arange(len(x['F'])); x['v2f'][np.asarray(x['F'])[:, 2]] = np.arange(len(x['F']))
                    vi = k[gi == gk] - st0[gk]; fi = x['v2f'][vi]; fv = np.asarray(x['F'])[fi]; bw = (fv == vi[:, None]).astype(float); bw /= np.maximum(bw.sum(1, keepdims=True), 1); put(bb, fi, bw, True)
        flip = (nH * N).sum(1) < .05; nH[flip] = N[flip]; nH = nrm(nH)
        cx = NS(P=P, N=nH, L=N, n=m, name=q['name'], names=names, mat=mat, px=ii, dim=q.get('dim'), side=q.get('side'), aux=aux, seed=i, ppm=PPM[j], **at); col, ro, me, h = paint.paint(cx)
        dn = nz.white(ii, 3)[:, None] - .5; C8[r, c] = np.clip(srgb(np.clip(col, 0, 1)) * 255 + .5 + dn, 0, 255).astype(np.uint8); R8[r, c] = np.clip(np.stack([np.clip(at['ao'] * 1.15, 0, 1) ** 1.15, ro, me], 1) * 255 + .5, 0, 255).astype(np.uint8); WV[r, c, 0] = np.array([paint.WEAVE.get(k_, 0) * 255 for k_ in names], np.float32)[mat]; H[r, c] = h * PPM[j]; NB[r, c] = np.stack([(nH * T).sum(1), (nH * B).sum(1), (nH * N).sum(1)], 1)
    if len(ix) > 200000: log(q['name'], len(ix) // 1000, 'k texels')


@njit(parallel=True, cache=True)
def slopes(H, tri, chart, out):
    n, m = H.shape
    for r in prange(n):
        for c in range(m):
            t = tri[r, c]
            if t < 0: continue
            k = chart[t]; a = H[r, c]; g = [0.0, 0.0]
            for ax in range(2):
                dr, dc = (0, 1) if ax == 0 else (1, 0); s = 0.0; w = 0
                if 0 <= r + dr < n and 0 <= c + dc < m and tri[r + dr, c + dc] >= 0 and chart[tri[r + dr, c + dc]] == k: s += H[r + dr, c + dc] - a; w += 1
                if 0 <= r - dr < n and 0 <= c - dc < m and tri[r - dr, c - dc] >= 0 and chart[tri[r - dr, c - dc]] == k: s += a - H[r - dr, c - dc]; w += 1
                g[ax] = s / w if w else 0.0
            x = out[r, c, 0] - g[0]; y = out[r, c, 1] + g[1]; z = max(out[r, c, 2], .06); l = (x * x + y * y + z * z) ** .5; out[r, c, 0] = x / l; out[r, c, 1] = y / l; out[r, c, 2] = z / l


@njit(cache=True)
def pad(A, m, it):
    n, w, k = A.shape
    for _ in range(it):
        nm = m.copy()
        for r in range(n):
            for c in range(w):
                if m[r, c]: continue
                s = [0.0, 0.0, 0.0]; q = 0
                for dr in (-1, 0, 1):
                    for dc in (-1, 0, 1):
                        y, x = r + dr, c + dc
                        if 0 <= y < n and 0 <= x < w and m[y, x]:
                            for j in range(3): s[j] += A[y, x, j]
                            q += 1
                if q:
                    for j in range(3): A[r, c, j] = s[j] / q
                    nm[r, c] = True
        m[:] = nm


e = np.concatenate([TF[:, [0, 1]], TF[:, [1, 2]]]); lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(TV),) * 2), directed=False)[1]; chart = lab[TF[:, 0]].astype(np.int64)
NB = NB.astype(np.float32); slopes(H, tri, chart, NB); N8 = np.clip((NB * .5 + .5) * 255 + .5, 0, 255).astype(np.uint8); N8[tri < 0] = (128, 128, 255); mk = tri >= 0
for A, k in ((C8, 'c'), (N8, 'n'), (R8, 'r')):
    m = mk.copy(); pad(A, m, 6); av = A[mk].reshape(-1, 3)[::97].mean(0).astype(np.uint8)
    A[~m] = av if k != 'n' else (128, 128, 255); Image.fromarray(A).save('work/tx_%s_%s.png' % (ST, k), compress_level=1)
m = mk.copy(); pad(WV, m, 6); Image.fromarray(WV[..., 0]).resize((1024, 1024), Image.BOX).save('work/tx_%s_w.png' % ST)
log('DONE bake', ST)

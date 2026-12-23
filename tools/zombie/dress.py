"""The zombies dressed: the scavenger's shirt and trousers fall from the new bodies, are torn, thinned and opened
flat; skin under them is drawn in. python3 dress.py <scavenger pipeline dir> [worker|guard|elder|merchant|herder] (the last three wear tools/people's wardrobe)
-> <dir>/work/zd_<name>.npy  {parts: [{name, V, F, vm, uf, uv, vn, W}], ...}"""
import os, sys, time
HERE = os.path.dirname(os.path.abspath(__file__)); MAN = os.path.abspath(sys.argv[1]); sys.path[:0] = [MAN, HERE]; os.chdir(MAN)
import numpy as np, bpy, xatlas, pymeshlab as ml, normals
from mathutils.bvhtree import BVHTree
from scipy.spatial import cKDTree
from scipy.sparse import coo_matrix
from lib import joints
import pattern as PT, tatter as TT
import importlib.util as _iu; _s = _iu.spec_from_file_location('skirt', os.path.join(HERE, '../people/skirt.py')); SKIRT = _iu.module_from_spec(_s); _s.loader.exec_module(SKIRT)
from pattern import tris, vnorm, nrm
t0 = time.time(); log = lambda *a: print('>>', *a, round(time.time() - t0, 1), 's', flush=True); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); ss = TT.ss
R, OLD, low = ld('reom').item(), ld('fit').item(), ld('low'); Vs, A = OLD['V'], OLD['A']; mi = np.asarray(R['mi']); SK = np.array(sorted({i for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6) for i in f})); bF = tris([f for f, m in zip(R['F'], mi) if m in (3, 4, 5, 6)]); names = list(OLD['B']); BW = np.stack([OLD['B'][k] for k in names], 1); tree = cKDTree(Vs[SK])


def graph(F, n): e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); a = coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (n, n)); a = (a + a.T).tocsr(); return a, np.maximum(np.asarray(a.sum(1)).ravel(), 1)[:, None]
def base(P, k=10, eps=.012, G=None, it=0):
    d, i = tree.query(P, k=k); w = 1 / (d + eps) ** 2; w /= w.sum(1, keepdims=True); M = (BW[SK][i] * w[..., None]).sum(1)
    for _ in range(it): M = .5 * M + .5 * (G[0] @ M) / G[1]
    return M
def near(bvh, P, reach=.12):
    q = [bvh.find_nearest(p, reach) for p in P.tolist()]; ok = np.array([x[0] is not None for x in q]); loc = np.array([tuple(x[0]) if x[0] is not None else p for x, p in zip(q, P)]); no = np.array([tuple(x[1]) if x[0] is not None else (0, 0, 0) for x in q]); return loc, no, ok


def fall(P, F, kin, new, gap, pin):
    """The garment on the new body: along the skin it goes with it, inwards only by `kin` of the way (it hangs looser on a thinner man), outwards all of it."""
    G = graph(F, len(P)); d, i = tree.query(P, k=12); w = 1 / (d + .012) ** 2; w /= w.sum(1, keepdims=True); D = ((new - Vs)[SK][i] * w[..., None]).sum(1); N = vnorm(P, F); N = N * np.sign(((P - Vs[SK][i[:, 0]]) * N).sum(1).sum()); dn = (D * N).sum(1); D = D - N * (dn * (dn < 0) * (1 - kin))[:, None]
    for _ in range(500): D = .3 * D + .7 * (G[0] @ D) / G[1]                          # only the big shape: cloth doesn't show each muscle
    Q = P + D; bvh = BVHTree.FromPolygons(new.tolist(), bF.tolist())
    for it in range(7):
        loc, no, ok = near(bvh, Q); s = ((Q - loc) * no).sum(1); need = np.where(ok & (np.abs(s) < .05), np.clip(gap - s, 0, .03), 0); push = no * need[:, None]
        for _ in range(40 if it < 4 else 3): push = .4 * push + .6 * (G[0] @ push) / G[1] if it < 5 else push
        Q = Q + push
    return Q, N, float((need > .001).mean())


def thin(V, F, n):
    ms = ml.MeshSet(); ms.add_mesh(ml.Mesh(V, F)); ms.meshing_merge_close_vertices(threshold=ml.PureValue(1e-6)); ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(n), qualitythr=.35, preserveboundary=True, boundaryweight=2.0, preservenormal=True, preservetopology=True, optimalplacement=True, planarquadric=True, planarweight=.002); m = ms.current_mesh(); return m.vertex_matrix(), m.face_matrix()


def full(P, M, legs=True):
    """AGLS's spine by height, twist bones along the limbs, half-way bones at the joints: rig.py's rule."""
    n = len(P); z0 = lambda: np.zeros(n); W = {k: M[:, j].copy() for j, k in enumerate(names)}; bones = OLD_BONES
    if not legs:
        for s in 'lr': W['trunk'] = W['trunk'] + W.pop('thigh_' + s, z0()) + W.pop('calf_' + s, z0())
    t = W.pop('trunk'); cs = [1.00, 1.17, 1.33, 1.46]
    for j, k in enumerate(('pelvis', 'spine_01', 'spine_02', 'spine_03')): W[k] = t * np.interp(P[:, 2], cs, [1. if q == j else 0. for q in range(4)])
    def spread(b, stops):
        a, c = bones[b]; ax = c - a; u = (P - a) @ ax / (ax @ ax); src = W[b]; W[b] = z0(); ts = [q[0] for q in stops]
        for j, (_, k) in enumerate(stops): W[k] = W.get(k, z0()) + src * np.interp(u, ts, [1. if q == j else 0. for q in range(len(ts))])
    for s in 'lr':
        for b, st in (('upperarm_', ((.12, 'upperarm_twist_01_'), (.5, 'upperarm_twist_02_'), (.88, 'upperarm_'))), ('lowerarm_', ((.15, 'lowerarm_'), (.52, 'lowerarm_twist_01_'), (.88, 'lowerarm_twist_02_'))), ('thigh_', ((.12, 'thigh_twist_02_'), (.5, 'thigh_twist_01_'), (.88, 'thigh_'))), ('calf_', ((.15, 'calf_'), (.5, 'calf_twist_01_'), (.88, 'calf_twist_02_')))):
            if b + s in W: spread(b + s, [(q, k + s) for q, k in st])
    G = lambda k: W.get(k, z0())
    for s in 'lr':
        for j, X, Y in (('shoulder', ['clavicle_' + s, 'spine_03'], ['upperarm_twist_01_' + s, 'upperarm_twist_02_' + s]), ('elbow', ['upperarm_' + s, 'upperarm_twist_02_' + s], ['lowerarm_' + s, 'lowerarm_twist_01_' + s]), ('wrist', ['lowerarm_twist_02_' + s], ['hand_' + s]), ('hip', ['pelvis', 'spine_01'], ['thigh_twist_02_' + s, 'thigh_twist_01_' + s]), ('knee', ['thigh_' + s, 'thigh_twist_01_' + s], ['calf_' + s, 'calf_twist_01_' + s]), ('ankle', ['calf_twist_02_' + s, 'calf_twist_01_' + s], ['foot_' + s])):
            a, b = sum(G(x) for x in X), sum(G(x) for x in Y); m = np.minimum(a, b) * .8
            for grp, tot in ((X, a), (Y, b)):
                for x in grp:
                    if x in W: W[x] = W[x] * (1 - m / np.maximum(tot, 1e-9))
            W['%s_half_%s' % (j, s)] = 2 * m
    return W


OLD_BONES = {k: (np.asarray(v[0]), np.asarray(v[1])) for k, v in np.load('work/rig.npy', allow_pickle=True).item().items()}
SET = {'worker': dict(kin=.30, faces=(13000, 9500), gap=.0045), 'guard': dict(kin=.6, faces=(13000, 9500), gap=.0050),
       'elder': dict(kin=.35, gap=.0050, parts=(('pants', 'pants2', 5000), ('robe', 'w_robe', 11500))), 'merchant': dict(kin=.75, gap=.0050, parts=(('pants', 'w_seroual', 7000), ('daraa', 'w_daraa_mechanic', 11000))),
       'herder': dict(kin=.45, gap=.0050, parts=(('pants', 'w_seroual', 7000), ('daraa', 'w_daraa_driver', 10500)))}
TOP = ('shirt', 'robe', 'daraa')
for name in ([a for a in sys.argv[2:] if a in SET] or list(SET)) if __name__ == '__main__' else []:
    c, Z = SET[name], ld('z_' + name).item(); body = Z['V'].copy(); parts = []; J = joints(body)
    if name != 'guard':                                        # barefoot: the AGLS foot stands on a 3 cm sole, his comes down to the ground
        ank = A['foot_l'][2]; m = body[:, 2] < ank; body[m, 2] = ank - (ank - body[m, 2]) * (ank - .002) / (ank - body[m, 2].min()); Z['V'] = body
    for part, src, n in c.get('parts') or (('shirt', 'shirt2', c['faces'][0]), ('pants', 'pants2', c['faces'][1])):
        g = ld(src).item(); P, F = np.asarray(g['V'], float), np.asarray(g['F'], int); z = P[:, 2]; pin = 0
        kin = c['kin'] + (1 - c['kin']) * (np.maximum(ss(z, 1.43, 1.49), ss(np.abs(P[:, 0]), .30, .40) * (z > .95)) if part in TOP else ss(z, .98, 1.04)); Q, N, bad = fall(P, F, kin, body, c['gap'] + (.004 if part == 'pants' else .0065), pin); W = None
        if name == 'guard' and part == 'pants': k = Q[:, 2] < .40; ex = np.clip((.40 - Q[k, 2]) / .10, 0, 1); ax = np.where((Q[k, 0] > 0)[:, None], A['calf_l'] + (A['foot_l'] - A['calf_l']) * .8, A['calf_r'] + (A['foot_r'] - A['calf_r']) * .8); o = Q[k, :2] - ax[:, :2]; Q[k, :2] += nrm(o) * (.016 * np.sin(np.pi * np.clip(ex, 0, 1) * .85))[:, None]; Q[k, 2] = .40 - (.40 - Q[k, 2]) * 1.42      # bloused over the boots
        lf = TT.left(name, part, Q, A); keep = (lf[F] > -.014).any(1); F2 = F[keep]; used = np.unique(F2); mp = -np.ones(len(Q), int); mp[used] = np.arange(len(used)); hiV, hiF = Q[used], mp[F2]; lv, lfc = thin(hiV, hiF, n * keep.mean())
        gone = TT.left(name, part, lv, A); d_, i_ = cKDTree(hiV).query(lv); orig = P[used][i_]                                            # weights: from where that cloth lay on the scavenger
        G = graph(lfc, len(lv))
        if part in ('robe', 'daraa'):                          # below the belt it hangs on bones of its own
            ZJ, hem, chain = SKIRT.chains(lv); M_ = base(orig, G=G, it=16); W = full(lv, M_, legs=False); arm = sum(M_[:, names.index(k)] for k in names if k.startswith(('upperarm', 'lowerarm', 'hand'))); s_ = (1 - ss(lv[:, 2], .985, 1.045)) * (1 - ss(arm, .15, .5)) * (np.abs(lv[:, 0]) < .38); K_ = SKIRT.weights(lv, lfc, ZJ); W = {k: W.get(k, 0) * (1 - s_) + K_.get(k, 0) * s_ for k in set(W) | set(K_)}; Z['chain'] = chain
        else: W = full(lv, base(orig, G=G, it=6), legs=part != 'shirt')
        parts.append(dict(name=part, set='cloth', V=lv, F=lfc, hiV=hiV, hiF=hiF, W=W)); log(name, part, 'still under the skin', round(bad, 4), 'faces', len(lfc), 'of', len(hiF))
    # the haouli he still has on (tools/people/haouli.py who=z_<name>)
    for part, n in (('wrap', 5200), ('veil', 2800)):
        f_ = 'work/w_%s_z_%s.npy' % (part, name)
        if os.path.exists(f_):
            g = np.load(f_, allow_pickle=True).item(); hiV, hiF = thin(g['V'], g['F'], 120000); hiF = hiF if (np.cross(hiV[hiF[:, 1]] - hiV[hiF[:, 0]], hiV[hiF[:, 2]] - hiV[hiF[:, 0]]) * (hiV[hiF[:, 0]] - [0, .05, 1.66])).sum() > 0 else hiF[:, ::-1]; keep = (TT.left(name, part, hiV, A)[hiF] > -.010).any(1); hiF = hiF[keep]; u_ = np.unique(hiF); m_ = -np.ones(len(hiV), int); m_[u_] = np.arange(len(u_)); hiV, hiF = hiV[u_], m_[hiF]; lv, lfc = thin(hiV, hiF, n); t_ = ss(lv[:, 2], 1.535, 1.625) if part == 'veil' else np.ones(len(lv)); parts.append(dict(name=part, set='cloth', V=lv, F=lfc, hiV=hiV, hiF=hiF, W={'head': t_, 'neck_01': (1 - t_) * .7, 'spine_03': (1 - t_) * .3})); log(name, part, len(lfc))
    # the pattern: opened, laid out at one scale, packed on one sheet
    at = []
    for q in parts:
        q['lv'], q['lf'], q['share'] = q['V'], q['F'], 1.0; nm = q['name']
        if nm in ('wrap', 'veil'): x_ = xatlas.Atlas(); x_.add_mesh(q['V'].astype(np.float32), q['F'].astype(np.uint32), vnorm(q['V'], q['F']).astype(np.float32)); co = xatlas.ChartOptions(); co.max_cost = 4.0; pk_ = xatlas.PackOptions(); pk_.create_image = False; x_.generate(co, pk_); vm, f, uv = x_.get_mesh(0); vm, f, uv = vm.astype(int), f.astype(int), uv.astype(float) * [x_.width, x_.height]
        else: q['name'] = 'shirt' if nm in TOP else nm; vm, f, uv = PT.unwrap(q); q['name'] = nm
        U2, nc = PT.flat(q, vm, f, uv); at.append((vm, f, U2)); log(q['name'], 'charts', nc)
    area = sum(np.linalg.norm(np.cross(q['V'][q['F'][:, 1]] - q['V'][q['F'][:, 0]], q['V'][q['F'][:, 2]] - q['V'][q['F'][:, 0]]), axis=1).sum() / 2 for q in parts); guess = np.sqrt(2048 ** 2 * .86 / area)
    for tpu in guess * np.arange(1.0, .4, -.02):
        a2 = xatlas.Atlas(); [a2.add_uv_mesh(U2.astype(np.float32), f.astype(np.uint32)) for vm, f, U2 in at]; po = xatlas.PackOptions(); po.create_image = False; po.resolution = 2048; po.padding = 4; po.rotate_charts = True; po.rotate_charts_to_axis = False; po.bilinear = True; po.max_chart_size = 2044; po.texels_per_unit = float(tpu); a2.generate(xatlas.ChartOptions(), po)
        if a2.atlas_count == 1 and max(a2.width, a2.height) <= 2048: break
    log(name, 'sheet', a2.width, a2.height, 'px per mm', round(a2.texels_per_unit / 1000, 2), 'sheets', a2.atlas_count)
    from scipy.sparse.csgraph import connected_components
    for k, q in enumerate(parts):
        vm0, f0, U2 = at[k]; vm, f, uv = a2.get_mesh(k); vm = vm.astype(int); px = uv.astype(float) * [a2.width, a2.height]; e = np.concatenate([f0[:, [0, 1]], f0[:, [1, 2]]]); nc, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(vm0),) * 2), directed=False); out = np.zeros((len(vm0), 2)); l_ = lab[vm]; ok = np.asarray(a2.get_mesh_vertex_assignment(k)[0]).astype(np.int64) < 1000; worst = 0
        for h in range(nc):
            m = ok & (l_ == h); me_ = lab == h
            if m.sum() < 3: out[me_] = px[m].mean(0) if m.any() else 0; continue
            X, Y = U2[vm[m]], px[m]; sol, *_ = np.linalg.lstsq(np.c_[X, np.ones(len(X))], Y, rcond=None); worst = max(worst, np.abs(np.c_[X, np.ones(len(X))] @ sol - Y).max()); out[me_] = np.c_[U2[me_], np.ones(me_.sum())] @ sol
        q['vm'], q['uf'], q['uv'], q['vn'] = normals.split(q['V'], vm0, f0, out / 2048, -.2); log(q['name'], 'placed, off by', round(float(worst), 2), 'px')
        q['W'] = {b: v for b, v in q['W'].items()}; [q.pop(k_) for k_ in ('lv', 'lf', 'share')]
    # skin under cloth drawn in, but not by the tears
    ch = [(q['V'], q['F']) for q in parts]; o_ = np.cumsum([0] + [len(v) for v, _ in ch]); cv, cf = np.concatenate([v for v, _ in ch]), np.concatenate([f + k for (_, f), k in zip(ch, o_)]); hide = BVHTree.FromPolygons(cv.tolist(), cf.tolist()); BN = vnorm(body, bF); BN = BN * np.sign((BN * (body - np.array([0, .03, 1.2]))).sum(1)[np.abs(body[:, 0]) < .1].sum()); far = np.zeros(len(body)); sink = np.zeros(len(body)); from mathutils import Vector
    for i in SK:
        h = hide.ray_cast(Vector(body[i] - BN[i] * .004), Vector(BN[i]), .10)
        if h[0] is not None: sink[i] = 1; far[i] = h[3]
    top_ = next(q['name'] for q in parts if q['name'] in TOP); openly = np.maximum(np.where(body[:, 2] > (.95 if top_ == 'shirt' else .50), TT.left(name, top_, body, A), -1), np.where((body[:, 2] < 1.04) & (np.abs(body[:, 0]) < .30), TT.left(name, 'pants', body, A), -1)); s = sink * ss(openly, .006, .045); G = graph(bF, len(body))
    for _ in range(3): s = np.minimum(s, .5 * s + .5 * (G[0] @ s) / G[1][:, 0])
    skin = body - BN * (s * .008)[:, None]; hand = np.abs(body[:, 0]) > .54; skin[hand] = body[hand]; log(name, 'skin covered', round(float((s[SK] > .5).mean()), 2))
    np.save('work/zd_%s.npy' % name, dict(parts=parts, body=body, skin=skin, cover=s, X=Z['X'], BN=BN, ppm=a2.texels_per_unit / 1000, chain=Z.get('chain')), allow_pickle=True); log('saved', name)

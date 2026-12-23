"""Texture space: garments opened along their seams like a tailor's pattern, the rest cut by xatlas; packed on three sheets.
python3 uvs.py -> work/low.npy, work/high.npy"""
import sys, time
import numpy as np, xatlas, normals
t0 = time.time(); log = lambda *a: print('>>', *a, round(time.time() - t0), 's', flush=True); G_ = np.load('work/geo.npy', allow_pickle=True).item(); P, dec = G_['P'], G_['dec']; A = np.load('work/fit.npy', allow_pickle=True).item()['A']; nrm = lambda a: a / np.maximum(np.linalg.norm(a, axis=-1, keepdims=True), 1e-12)
from pattern import tris, vnorm, panels, unwrap, flat
from scipy.sparse import coo_matrix; from scipy.sparse.csgraph import connected_components


for st_ in ('coat', 'cloth', 'gear'):
    L = [q for q in P if q['set'] == st_]; at = xatlas.Atlas(); rest = [q for q in L if q['name'] not in ('coat', 'shirt', 'pants', 'scarf')]; keep = {}
    for q in L:
        if q['name'] in ('coat', 'shirt', 'pants', 'scarf'): vm, f, uv = unwrap(q); U2, nc = flat(q, vm, f, uv); keep[id(q)] = (vm, f, U2); p3 = q['lv'][vm][f]; a3 = np.linalg.norm(np.cross(p3[:, 1] - p3[:, 0], p3[:, 2] - p3[:, 0]), axis=1); w = U2[f] / q['share']; a2_ = (w[:, 1, 0] - w[:, 0, 0]) * (w[:, 2, 1] - w[:, 0, 1]) - (w[:, 2, 0] - w[:, 0, 0]) * (w[:, 1, 1] - w[:, 0, 1]); rt = a2_ / np.maximum(a3, 1e-12); log(q['name'], 'panels', nc, 'flipped', int((rt <= 0).sum()), 'stretch 5 50 95 %', np.percentile(rt, [5, 50, 95]).round(2))
    for q in rest: at.add_mesh((q['lv'] * q['share']).astype(np.float32), q['lf'].astype(np.uint32), vnorm(q['lv'], q['lf']).astype(np.float32))
    co = xatlas.ChartOptions(); co.max_cost = 3.0; co.normal_deviation_weight = 1.4; co.roundness_weight = .01; co.straightness_weight = 4.0; po = xatlas.PackOptions(); po.create_image = False; po.resolution = 1024; at.generate(co, po)
    for i, q in enumerate(rest): vm, f, uv = at.get_mesh(i); vm, f = vm.astype(int), f.astype(int); U2, nc = flat(q, vm, f, uv.astype(float) * [at.width, at.height]); keep[id(q)] = (vm, f, U2)
    area = sum(np.linalg.norm(np.cross(q['lv'][q['lf'][:, 1]] - q['lv'][q['lf'][:, 0]], q['lv'][q['lf'][:, 2]] - q['lv'][q['lf'][:, 0]]), axis=1).sum() / 2 * q['share'] ** 2 for q in L); guess = np.sqrt(4096 ** 2 * (.76 if st_ == 'coat' else .84) / area)
    for tpu in guess * np.arange(1.04, .5, -.025):                          # the densest layout that still fits one sheet
        a2 = xatlas.Atlas()
        for q in L: vm, f, U2 = keep[id(q)]; a2.add_uv_mesh(U2.astype(np.float32), f.astype(np.uint32))
        po = xatlas.PackOptions(); po.create_image = False; po.resolution = 4096; po.padding = 5; po.rotate_charts = True; po.rotate_charts_to_axis = False; po.bilinear = True; po.bruteForce = False; po.max_chart_size = 4090; po.texels_per_unit = float(tpu); a2.generate(xatlas.ChartOptions(), po)
        if a2.atlas_count == 1 and max(a2.width, a2.height) <= 4096: break
    log(st_, 'sheet', a2.width, a2.height, 'sheets', a2.atlas_count, 'charts', a2.chart_count, 'px per mm', round(a2.texels_per_unit / 1000, 2), 'used', round(float(np.mean(a2.utilization)), 2), 'area', round(area, 2))
    lost = 0
    for i, q in enumerate(L):                                                # where each chart went; triangles too thin for the packer go along with their chart
        vm0, f0, U2 = keep[id(q)]; vm, f, uv = a2.get_mesh(i); vm = vm.astype(int); at_ = a2.get_mesh_vertex_assignment(i)[0]; ok = np.asarray(at_).astype(int) >= 0; ok &= np.asarray(at_).astype(np.int64) < 1000; px_ = uv.astype(float) * [a2.width, a2.height]; e = np.concatenate([f0[:, [0, 1]], f0[:, [1, 2]]]); nc, lab = connected_components(coo_matrix((np.ones(len(e)), (e[:, 0], e[:, 1])), (len(vm0),) * 2), directed=False); out = np.zeros((len(vm0), 2)); l_ = lab[vm]; split = False
        for k in range(nc):
            m = ok & (l_ == k); X = U2[vm[m]]; Y = px_[m]; me_ = lab == k
            if m.sum() < 3: lost += int(me_.sum()); out[me_] = Y.mean(0) if m.any() else 0; continue
            sol, *_ = np.linalg.lstsq(np.c_[X, np.ones(len(X))], Y, rcond=None); err = np.abs(np.c_[X, np.ones(len(X))] @ sol - Y).max()
            split |= err > 1.0
            out[me_] = np.c_[U2[me_], np.ones(me_.sum())] @ sol
        if split:                                                            # the packer cut this part again: its own pieces, thin leftovers folded away
            f = f.astype(int); bad = ~ok
            for _ in range(4):
                fb = bad[f]; m = fb.any(1) & ~fb.all(1)
                if not m.any(): break
                g = f[np.nonzero(m)[0]]; gb = bad[g]; src_ = g[np.arange(len(g)), np.argmin(gb, 1)]
                for k in range(3): w = gb[:, k]; px_[g[w, k]] = px_[src_[w]]; bad[g[w, k]] = False
            vm0, f0, out = vm0[vm], f, px_
        q['vm'], q['uf'], q['uv'] = vm0, f0, out / 4096; q['ppm'] = a2.texels_per_unit / 1000 * q['share']
    print('>> vertices without a place', lost)
    for q in L: q['vm'], q['uf'], q['uv'], q['vn'] = normals.split(q['lv'], q['vm'], q['uf'], q['uv'], .17 if q['name'] in ('coat', 'shirt', 'pants', 'scarf') else .62 if q['set'] == 'gear' else .45)
np.save('work/skinkeep.npy', G_['skin']); np.save('work/low.npy', [{k: v for k, v in q.items() if k not in ('V', 'F', 'st', 'wid', 'loc', 'rim')} for q in P], allow_pickle=True); np.save('work/high.npy', dict(parts=[{k: q.get(k) for k in ('name', 'V', 'F', 'mat', 'set', 'st', 'wid', 'loc', 'rim', 'dim')} for q in P], decals=[dict(part=q['part'], V=np.asarray(q['V'], float), F=tris(q['F']), mat=q['mat'], st=q.get('st'), src=s) for q, s in dec]), allow_pickle=True)
log('DONE uvs')

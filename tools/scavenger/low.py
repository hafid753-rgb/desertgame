"""The game mesh. Every part thinned out, what can never be seen dropped, laid out for three 4K texture sets.
python3 low.py -> work/low.npy, work/high.npy"""
import sys, time, json
import numpy as np, pymeshlab as ml, xatlas
from scipy.spatial import cKDTree
t0 = time.time(); ld = lambda n: np.load('work/%s.npy' % n, allow_pickle=True); log = lambda *a: print('>>', *a, round(time.time() - t0), 's', flush=True)
def tris(F): return np.array([[q[0], q[i], q[i + 1]] for q in F for i in range(1, len(q) - 1)], int) if not isinstance(F, np.ndarray) else F
def vnorm(V, F): n = np.cross(V[F[:, 1]] - V[F[:, 0]], V[F[:, 2]] - V[F[:, 0]]); N = np.zeros_like(V); [np.add.at(N, F[:, k], n) for k in range(3)]; return N / np.maximum(np.linalg.norm(N, axis=1, keepdims=True), 1e-12)


# ------------------------------------------------------------------ the list: name, geometry, material, texture set, triangles, texture share
P = []
def outward(V, F):
    """All faces the same way round, and that way out."""
    d = np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]])
    if len(np.unique(d, axis=0)) == len(d): return F
    F = F.copy(); at_ = {}
    for i, f in enumerate(F):
        for k in range(3): at_.setdefault((min(f[k], f[(k + 1) % 3]), max(f[k], f[(k + 1) % 3])), []).append(i)
    done = np.zeros(len(F), bool)
    for s in range(len(F)):
        if done[s]: continue
        done[s] = True; todo = [s]; grp = [s]
        while todo:
            i = todo.pop(); f = F[i]
            for k in range(3):
                a, b = f[k], f[(k + 1) % 3]
                for j in at_[(min(a, b), max(a, b))]:
                    if done[j]: continue
                    g = F[j]; same = any(g[m] == a and g[(m + 1) % 3] == b for m in range(3))
                    if same: F[j] = g[::-1]
                    done[j] = True; todo.append(j); grp.append(j)
        G = F[grp]; c = V[G].reshape(-1, 3).mean(0)
        if (((V[G[:, 0]] - c) * np.cross(V[G[:, 1]] - c, V[G[:, 2]] - c)).sum() < 0): F[grp] = G[:, ::-1]
    return F


def add(name, V, F, mat, st_, n, share=1.0, bone='skin', **kw): P.append(dict(name=name, V=np.asarray(V, float), F=outward(np.asarray(V, float), tris(F)), mat=mat, set=st_, n=n, share=share, bone=bone, **kw))
c, s, p, sc = ld('coat').item(), ld('shirt2').item(), ld('pants2').item(), ld('scarf').item(); cc = np.asarray(c['V'])[c['F']].mean(1); c['F'] = c['F'][~((cc[:, 2] > 1.44) & (np.hypot(cc[:, 0] / .092, (cc[:, 1] - .046) / .092) < 1.24) & (cc[:, 1] > -.045))]; u_ = np.unique(c['F']); m_ = -np.ones(len(c['V']), int); m_[u_] = np.arange(len(u_)); c['V'], c['F'] = np.asarray(c['V'])[u_], m_[c['F']]          # the raw neckline, which the scarf hides
add('coat', c['V'], c['F'], 'Coat', 'coat', 15500, 1.0); m = p['V'][p['F']][:, :, 2].max(1) < 1.02; add('pants', p['V'], p['F'][m], 'Pants', 'cloth', 8200, .92); add('shirt', s['V'], s['F'], 'Shirt', 'cloth', 7000, .85); add('scarf', sc['V'], sc['F'], 'Scarf', 'cloth', 17000, 1.25, 'scarf', st=np.asarray(sc['cs']), loc=np.c_[np.asarray(sc['st'])[:, 1], np.zeros((len(sc['V']), 2))])
RED = {'pocket': .55, 'pocket_flap': .5}; SETC = {'Coat2': 'coat', 'Patch': 'coat', 'Patch2': 'coat', 'Patch3': 'coat', 'Shirt': 'cloth', 'Rag': 'cloth', 'Rag2': 'cloth', 'Tape': 'cloth', 'Glove': 'cloth', 'Boot': 'cloth'}
DECAL = ('_thread', 'lid_hole', 'belt_eye'); FLAT = ('patch0', 'patch1', 'patch2', 'patch3', 'elbow', 'knee_patch')      # painted onto what they lie on
G = [(q, 'gear1') for q in ld('gear1')] + [(q, 'gear2') for q in ld('gear2')] + [(q, 'gear3') for q in ld('gear3')] + [(q, 'pack') for q in ld('pack').item()['parts']] + [(q, 'boots') for q in ld('boots')]; dec = []
for i, (q, src) in enumerate(G):
    if not len(q['F']): continue
    nm = q['part'] + ('_' + q['side'] if q.get('side') else '')
    if q['part'].endswith(DECAL) or (src == 'gear3' and q['part'] in FLAT): dec.append((q, src)); continue
    F = tris(q['F']); k = len(F); big = {'leg_wrap': .42, 'arm_wrap': .42, 'tape_palm': .40, 'tape_wrist': .40, 'tape_finger': .45, 'glove': .16, 'upper': .085, 'sole': .60, 'welt': .5, 'rope': .55, 'bag': .32, 'lid': .42, 'bedroll': .45, 'box': .30, 'gog_lens': 1.0, 'gog_cup': .8}; r = big.get(q['part'], .30 if q['part'].endswith('_box') else .52)
    n = max(int(k * r), min(k, 40)) if k > 60 else k; add(nm, q['V'], F, q['mat'], SETC.get(q['mat'], 'gear'), n, {'glove': 1.15, 'tape_palm': 1.15, 'pad_l': 1.1, 'pad_r': 1.1, 'gog_cup': 1.5, 'gog_lens': 1.6, 'gog_pad': 1.4, 'gog_strap': 1.3, 'arm0': 1.45, 'arm1': 1.3, 'arm2': 1.3, 'back_band': .5, 'sole': .7}.get(q['part'], 1.0), q.get('bone', 'skin'), st=q.get('st'), wid=q.get('wid'), loc=q.get('loc'), dim=q.get('dim'), side=q.get('side'), rim=q.get('rim'))
log(len(P), 'parts', sum(len(q['F']) for q in P), 'triangles high', len(dec), 'decals')


def thin(V, F, n):
    if n >= len(F): return V, F
    ms = ml.MeshSet(); ms.add_mesh(ml.Mesh(V, F)); ms.meshing_merge_close_vertices(threshold=ml.PureValue(1e-6)); ms.meshing_decimation_quadric_edge_collapse(targetfacenum=int(n), qualitythr=.35, preserveboundary=True, boundaryweight=3.0, preservenormal=True, preservetopology=True, optimalplacement=True, planarquadric=True, planarweight=.002); m = ms.current_mesh(); return m.vertex_matrix(), m.face_matrix()


for q in P: q['lv'], q['lf'] = thin(q['V'], q['F'], q['n'])
log('thinned to', sum(len(q['lf']) for q in P))
# ------------------------------------------------------------------ never seen: nothing but cloth or metal right in front of it
from trimesh import Trimesh; from trimesh.ray.ray_pyembree import RayMeshIntersector
fit = ld('fit').item(); R = ld('reom').item(); bF = tris([f for f, m in zip(R['F'], R['mi']) if m in (3, 4, 5, 6)])
def merge(L): o = np.cumsum([0] + [len(v) for v, _ in L]); return np.concatenate([v for v, _ in L]), np.concatenate([f + k for (_, f), k in zip(L, o)])
AV, AF = merge([(q['lv'], q['lf']) for q in P] + [(fit['V'], bF)]); RI = RayMeshIntersector(Trimesh(AV, AF, process=False)); rng = np.random.default_rng(1)
def seen(V, F, rays=40, both=False):
    a, b, c_ = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]; n = np.cross(b - a, c_ - a); n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12); vis = np.zeros(len(F)); d = rng.normal(size=(rays, 3)); d /= np.linalg.norm(d, axis=1, keepdims=True)
    for w in ((1 / 3, 1 / 3, 1 / 3), (.7, .15, .15), (.15, .7, .15), (.15, .15, .7)):
        o = a * w[0] + b * w[1] + c_ * w[2]
        for sg in ((1, -1) if both else (1,)):
            for k in range(0, rays, 10):
                dd = d[k:k + 10]; D = np.repeat(dd[None], len(F), 0); s_ = np.sign((D * n[:, None]).sum(-1, keepdims=True)); D = D * s_ * sg + n[:, None] * .15 * sg; O_ = np.repeat((o + n * .0009 * sg)[:, None], len(dd), 1); vis += (~RI.intersects_any(O_.reshape(-1, 3), D.reshape(-1, 3))).reshape(len(F), -1).sum(1)
    return vis
drop = 0
for q in P:
    if q['name'] in ('coat', 'scarf'): continue
    two = q['name'] in ('shirt', 'pants'); v = seen(q['lv'], q['lf'], 120, two); keep = v > 0
    if two:                                                                  # cloth moves: keep a wide margin round what shows
        c_ = q['lv'][q['lf']].mean(1); near = cKDTree(c_[v > 1]).query(c_)[0] < (.055 if q['name'] == 'shirt' else .09); keep |= near
        if q['name'] == 'pants': keep |= c_[:, 2] < .93
    elif q['name'] in ('glove_l', 'glove_r', 'leg_wrap', 'upper_l', 'upper_r'): keep |= cKDTree(q['lv'][q['lf']].mean(1)[v > 0]).query(q['lv'][q['lf']].mean(1))[0] < .012
    if q['name'].startswith(('leg_wrap', 'arm_wrap', 'tape_', 'sleeve_roll', 'gog_', 'button', 'glove', 'upper', 'arm_cord', 'leg_cord')):      # wound and small things: with every neighbour of what shows
        vs = np.zeros(len(q['lv']), bool); vs[q['lf'][keep]] = True; keep = keep | (vs[q['lf']].sum(1) >= 2)
    if q['name'].startswith(('pad_', 'canteen', 'knife', 'sheath', 'amulet', 'mag1', 'mag2', 'tool', 'hip', 'glove', 'tape_')): keep[:] = True          # the straps show inside the scarf when his head turns; the rest swings
    drop += (~keep).sum(); q['lf'] = q['lf'][keep]
    if len(q['lf']): u = np.unique(q['lf']); m = -np.ones(len(q['lv']), int); m[u] = np.arange(len(u)); q['lv'], q['lf'] = q['lv'][u], m[q['lf']]
print('>> heaviest', sorted(((len(q['lf']), q['name']) for q in P), reverse=True)[:44]); gone = [q['name'] for q in P if not len(q['lf'])]; P = [q for q in P if len(q['lf'])]; log('hidden', int(drop), 'faces dropped; left', sum(len(q['lf']) for q in P), 'gone', gone)
# ------------------------------------------------------------------ his own skin: only where it can show, with a margin
def sink(V, F, where, over, need=.0032, most=.007, reach=.012):
    """His skin, thinned where cloth lies on it: the simplified cloth cuts corners the skin would show through."""
    N = vnorm(V, F); gl = [(q['lv'], q['lf']) for q in P if q['name'].startswith(over)]; GV, GF = merge(gl); g = RayMeshIntersector(Trimesh(GV, GF, process=False)); u = np.unique(F); u = u[where[u]]; O_ = V[u] - N[u] * .006; loc, ri, _ = g.intersects_location(O_, N[u], multiple_hits=True); d = ((loc - O_[ri]) * N[u][ri]).sum(1); far = np.full(len(u), -1.0); near_ = np.full(len(u), 9.0); ok = d < .006 + reach; np.maximum.at(far, ri[ok], d[ok]); np.minimum.at(near_, ri[ok], d[ok]); push = np.zeros(len(V)); has = far > 0; push[u[has]] = np.clip(need - (near_[has] - .006), 0, most); e = np.unique(np.sort(np.concatenate([F[:, [0, 1]], F[:, [1, 2]], F[:, [2, 0]]]), 1), axis=0); cov = np.zeros(len(V), bool); cov[u[has]] = True
    for _ in range(3):
        s_, w_ = np.zeros(len(V)), np.zeros(len(V))
        for a_, b_ in ((0, 1), (1, 0)): np.add.at(s_, e[:, a_], push[e[:, b_]]); np.add.at(w_, e[:, a_], 1)
        push = np.where(cov, np.maximum(push, .8 * s_ / np.maximum(w_, 1)), .5 * s_ / np.maximum(w_, 1) * where)
    return N * -np.minimum(push, most)[:, None], int(has.sum()), push, cov


hv_ = np.abs(fit['V'][:, 0]) > .36; SK, n_c, pu, _ = sink(fit['V'], bF, hv_, ('glove', 'tape_', 'arm_wrap', 'sleeve_roll')); S2, n2, p2, under_ = sink(fit['V'], bF, ~hv_ & (fit['V'][:, 2] < 1.60) & (fit['V'][:, 2] > 1.15), ('shirt', 'coat'), .010, .010, .030); SK, pu, n_c = SK + S2, np.maximum(pu, p2), n_c + n2; np.save('work/sunk.npy', SK); log('skin under gloves, rags and collar', n_c, 'points, thinned', int((pu > .0005).sum()), 'by up to', round(float(pu.max() * 1000), 1), 'mm'); fit['V'] = fit['V'] + SK
AV, AF = merge([(q['lv'], q['lf']) for q in P] + [(fit['V'], bF)]); RI = RayMeshIntersector(Trimesh(AV, AF, process=False)); own = [(i, [f[0], f[k], f[k + 1]]) for i, (f, m) in enumerate(zip(R['F'], R['mi'])) if m in (3, 4, 5, 6) for k in range(1, len(f) - 1)]; pi = np.array([o[0] for o in own]); T_ = np.array([o[1] for o in own]); v = seen(fit['V'], T_, 120); c_ = fit['V'][T_].mean(1); hand = np.abs(c_[:, 0]) > .36; near = cKDTree(c_[v > 2]).query(c_)[0] < np.where(hand, .010, .030); skin = np.zeros(len(R['F']), bool); skin[pi[near]] = True; skin |= np.isin(R['mi'], (0, 1, 2)); open_ = ~under_; ring = np.zeros(len(open_), bool); [ring.__setitem__(list(f), True) for f in R['F'] if open_[list(f)].any()]; skin &= ~np.array([m == 3 and (not ring[list(f)].any() or (fit['V'][list(f), 2].mean() < 1.575 and np.abs(fit['V'][list(f), 0]).min() > .070)) for f, m in zip(R['F'], R['mi'])])          # under shirt and coat, more than one face in from the collar: gone
log('skin kept', int(skin.sum()), 'of', len(skin), 'faces')
np.save('work/geo.npy', dict(P=P, dec=dec, skin=skin), allow_pickle=True); log('DONE low', {k: sum(len(q['lf']) for q in P if q['set'] == k) for k in ('coat', 'cloth', 'gear')}, 'triangles')

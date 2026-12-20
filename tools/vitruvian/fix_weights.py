"""Mend vertices skinned to bones none of their neighbours use.

VitruvianGodot's body has one: a seam copy on the right ring fingertip
weighted wholly to the little finger's first bone, while its twin at the same
spot and every neighbour follow the ring finger. Whenever the fingers curled
it stretched out of the hand as a needle (3.8 cm hanging from a ledge).

A vertex whose weighted bones (> 5 %) share none with any neighbour's takes
the weights of its twin at the same position, or else of its neighbours'
mean (its four largest).

    python3 tools/vitruvian/fix_weights.py game/art/third_party/vitruvian/man_body.glb

build_man.py runs it on the body it writes.
"""
import os, sys
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glbio import GLB


def _bones(j, w):
    return {int(b) for b, x in zip(j, w) if x > 0.05}


def fix(path):
    g = GLB(path)
    mended = []
    for mi, m in enumerate(g.j['meshes']):
        for pi, p in enumerate(m['primitives']):
            at = p['attributes']
            if 'JOINTS_0' not in at or 'WEIGHTS_0' not in at or 'indices' not in p:
                continue
            P = g.acc(at['POSITION'])
            J = g.acc(at['JOINTS_0'])
            W = g.acc(at['WEIGHTS_0']).astype(np.float64)
            tri = g.acc(p['indices']).reshape(-1, 3).astype(int)
            nb = [set() for _ in range(len(P))]
            for a, b, c in tri:
                nb[a] |= {b, c}
                nb[b] |= {a, c}
                nb[c] |= {a, b}
            changed = False
            for i in range(len(P)):
                if not nb[i]:
                    continue
                mine = _bones(J[i], W[i])
                if any(mine & _bones(J[k], W[k]) for k in nb[i]):
                    continue
                twins = [k for k in np.flatnonzero(np.linalg.norm(P - P[i], axis=1) < 1e-4) if k != i and _bones(J[k], W[k]) - mine]
                if twins:
                    J[i], W[i] = J[twins[0]], W[twins[0]]
                else:
                    acc = {}
                    for k in nb[i]:
                        for b, x in zip(J[k], W[k]):
                            acc[int(b)] = acc.get(int(b), 0.0) + float(x)
                    top = sorted(acc.items(), key=lambda e: -e[1])[:4]
                    top += [(0, 0.0)] * (4 - len(top))
                    s = sum(x for _, x in top)
                    J[i] = [b for b, _ in top]
                    W[i] = [x / s for _, x in top]
                mended.append((mi, pi, i, sorted(mine), sorted(_bones(J[i], W[i]))))
                changed = True
            if changed:
                g.put(at['JOINTS_0'], J)
                g.put(at['WEIGHTS_0'], W)
    if mended:
        g.save(path)
    return mended


if __name__ == '__main__':
    for mi, pi, i, was, now in fix(sys.argv[1]):
        print('mesh %d prim %d vertex %d: joints %s -> %s' % (mi, pi, i, was, now))

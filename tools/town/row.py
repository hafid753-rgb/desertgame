"""A row of trial houses, one of each family of study.py, to look at before a
whole piece of the town is built (row.gd takes the pictures).
python3 tools/town/row.py <out folder> [state: open|shut|ruin|far|mix] [families, comma] [seed] [jobs]"""
import collections
import multiprocessing
import os
import sys
import time

import numpy as np

here = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [here, os.path.join(here, '../ruins')]
import blocks                                               # noqa: E402
import light                                                # noqa: E402
import study                                                # noqa: E402
from furnish import Home                                    # noqa: E402
from villa import Fitted                                    # noqa: E402

# width, depth, floors, yard (left, before, right, behind), shops
LOTS = [(11.5, 12.0, 2, (1.6, 4.6, 3.2, 1.8), False), (14.0, 11.0, 1, (1.8, 5.2, 2.4, 2.0), False), (12.0, 12.5, 2, (1.2, 4.0, 3.4, 1.5), False), (10.5, 11.0, 2, (1.5, 4.4, 2.2, 1.5), False), (10.0, 9.0, 1, (0, 0, 0, 0), False),
        (9.5, 10.5, 2, (0, 0, 0, 0), False), (13.0, 12.0, 2, (1.5, 5.0, 2.5, 2.0), False), (11.0, 12.0, 3, (1.4, 4.2, 2.6, 1.6), False), (10.0, 11.0, 2, (1.4, 3.6, 2.0, 1.2), False), (10.5, 11.5, 2, (0, 0, 0, 0), False),
        (15.0, 11.0, 3, (0, 0, 0, 0), True), (12.5, 10.0, 2, (0, 0, 0, 0), True)]
NAMES = list(study.FAMILIES) + ['yellow', 'cement']


def make(job):
    out, i, x, state, seed, name = job
    W, D, fl, yard, shops = LOTS[i % len(LOTS)]
    t = time.time()
    wear = study.wear(seed + i * 17, fl, W * D, shops=shops, yard=yard[1], family=name)
    h = Fitted((x, 0.0), (1.0, 0.0), (0.0, 1.0), W, D, fl, seed + i * 17, state, wear, 0.2, yard, shops)
    if state != 'far':
        Home(h)
    g, atlas, sheet, rooms = 200.0, None, None, []
    if h.out.charts:
        atlas, sheet, tr = light.bake(h.out, np.array([[[-g, 0, -g], [g, 0, -g], [g, 0, g]], [[-g, 0, -g], [g, 0, g], [-g, 0, g]]], float), 32)
        light.lamps(tr, [p for p in h.props if len(p[4]) < 4 or p[4][3] == 0.3])
        for m in h.rooms:
            u0, v0, u1, v1 = m.r
            rooms.append(dict(at=h.at((u0 + u1) / 2, m.lev * 3.2, (v0 + v1) / 2).round(2).tolist(), size=[round(m.w, 2), round(m.d, 2)], yaw=0.0, kind=m.kind, lev=m.lev))
    doors = [{k: (v.round(3).tolist() if hasattr(v, 'round') and hasattr(v, 'tolist') else v) for k, v in d.items()} for d in h.doors]
    size = blocks.write(os.path.join(out, '%02d_%s.ruin' % (i, state)), h.out, dict(props=h.props, doors=doors, loot=h.loot, rooms=rooms), atlas, sheet)
    n = {k: sum(len(q) for q in s['T']) for k, s in h.out.surf.items()}
    return i, x, '%02d %-10s %-4s %5d triangles %s, %d things, %d KB, %.0f s; %s' % (i, wear['family'], state, sum(n.values()), n, len(h.props), size // 1024, time.time() - t, {k: wear[k] for k in ('window', 'grille', 'shutters', 'door', 'gate', 'top', 'wall', 'portal', 'foot')} | {'front': h.front})


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    state = sys.argv[2] if len(sys.argv) > 2 else 'mix'
    names = sys.argv[3].split(',') if len(sys.argv) > 3 and sys.argv[3] else NAMES
    seed = int(sys.argv[4]) if len(sys.argv) > 4 else 7
    jobs, x = [], 0.0
    for i, n in enumerate(names):
        W, D, fl, yard, shops = LOTS[i % len(LOTS)]
        x += yard[0] + 0.3
        jobs.append((out, i, x, ['open', 'shut'][i % 2] if state == 'mix' else state, seed, n))
        x += W + yard[2] + 0.3
    with multiprocessing.get_context('fork').Pool(int(sys.argv[5]) if len(sys.argv) > 5 else 4) as pool:
        for i, x, line in pool.imap(make, jobs):
            print(line, flush=True)
    open(out + '/row.txt', 'w').write(' '.join('%.2f' % j[2] for j in jobs))

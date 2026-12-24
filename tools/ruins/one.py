"""One house by itself, to look at: python3 one.py <out.ruin> W D floors seed [dmg sand damp]"""
import sys
import time

import numpy as np

import blocks
import light
from furnish import Home
from house import House

a = sys.argv
h = House((0.0, 0.0), (1, 0), (0, 1), float(a[2]), float(a[3]), int(a[4]), int(a[5]), 0.2, *[float(x) for x in a[6:8]], damp=float(a[8]) if len(a) > 8 else 0.0)
Home(h)
for m in h.rooms:
    print(m.kind, m.lev, [round(float(x), 2) for x in m.r])
print('stair', h.stair, 'gone', h.gone and [round(float(x), 2) for x in h.gone[:3]], 'blasts', [[round(float(x), 1) for x in b[:4]] for b in h.blasts])
print(len(h.props), 'things', len(h.loot), 'places for loot', [(d['kind']) for d in h.doors if d['kind'] in ('wardrobe', 'trunk')])
print('entries', [(d['kind'], d['at'].round(2).tolist()) for d in h.doors if d['kind'] == 'street'])
t = time.time()
g = 200.0
atlas, sheet, tr = light.bake(h.out, np.array([[[-g, 0, -g], [g, 0, -g], [g, 0, g]], [[-g, 0, -g], [g, 0, g], [-g, 0, g]]], float))
light.lamps(tr, h.props)
print('light %.1f s, sheet %s, %d charts, sky %s' % (time.time() - t, sheet.shape, len(h.out.charts), light.sky().round(2)))
doors = [{k: (v.round(3).tolist() if hasattr(v, 'round') else v) for k, v in d.items()} for d in h.doors]
print(blocks.write(a[1], h.out, {'props': h.props, 'doors': doors, 'loot': h.loot}, atlas, sheet) // 1024, 'KB')

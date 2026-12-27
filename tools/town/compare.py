"""Cameras for looking at a landmark (tools/town/look_landmark.gd): those of the
photographs it was measured on, and free ones, all told in the building's own
plan (U, V, height). `tall`: how much taller than wide a photo's pixels are
(all four were stretched a little when they were straightened); such a picture
is taken square and has to be pulled to its size afterwards.    PYTHONPATH=... python3 tools/town/compare.py views.json"""
import json
import sys

import numpy as np

from sheraton import SITE, UP

W, H = 1336, 892


def cam(eye, fwd=None, at=None, f=1100.0, cx=0.0, cy=0.0, size=(W, H), high=H, up=None, tall=1.0, **k):
    e = SITE.at(eye[:2], eye[2])
    if fwd is not None:
        d = SITE.way(fwd[:2]) + UP * fwd[2]
    else:
        d = SITE.at(at[:2], at[2]) - e
    d = d / np.linalg.norm(d)
    u = UP if up is None else SITE.way(up[:2]) + UP * up[2]
    return dict(eye=list(map(float, e)), at=list(map(float, e + d * 50)), up=list(map(float, u)), f=f, cx=cx, cy=cy / tall, size=[size[0], int(round(size[1] / tall))], high=high / tall, **k)


VIEWS = {
    'E': cam((19.01, -104.95, 9.52), (0.01162, 0.99993, -0.00326), up=(0.00113, 0.00325, 0.99999), f=1384.4, tall=0.9532, cx=55.7, cy=145.1, sun=[-12, 62]),
    'C': cam((134.87, -84.22, 19.83), (-0.49238, 0.87036, -0.00588), up=(-0.00170, 0.00579, 0.99998), f=1109.3, tall=1.0627, cx=29.4, cy=-12.3, sun=[-12, 62]),
    'P': cam((-58.19, 110.06, 7.75), (0.76158, -0.64800, -0.00903), up=(0.00452, -0.00863, 0.99995), f=1098.9, tall=0.9709, cx=-74.6, cy=-4.1, sun=[-24, -112]),
    'G': cam((-43.76, 92.72, -1.05), (0.69428, -0.71967, 0.00698), up=(-0.00017, 0.00954, 0.99995), f=585.5, tall=1.0257, cx=27.9, cy=7.5, sun=[-24, -112]),
}
for k in 'ECPG':                                                # the same, twice as sharp
    VIEWS[k + '2'] = dict(VIEWS[k], size=[2 * v for v in VIEWS[k]['size']])
if __name__ == '__main__':
    json.dump(VIEWS, open(sys.argv[1], 'w'))

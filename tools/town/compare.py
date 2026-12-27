"""Cameras for looking at a landmark (tools/town/look_landmark.gd): those of the
photographs it was measured on, and free ones, all told in the building's own
plan (U, V, height).    PYTHONPATH=... python3 tools/town/compare.py views.json"""
import json
import sys

import numpy as np

from sheraton import SITE, UP

W, H = 1336, 892


def cam(eye, fwd=None, at=None, f=1100.0, cy=0.0, size=(W, H), high=H, **k):
    e = SITE.at(eye[:2], eye[2])
    if fwd is not None:
        d = SITE.way(fwd[:2]) + UP * fwd[2]
    else:
        d = SITE.at(at[:2], at[2]) - e
    d = d / np.linalg.norm(d)
    return dict(eye=list(map(float, e)), at=list(map(float, e + d * 50)), up=[0, 1, 0], f=f, cy=cy, size=list(size), high=high, **k)


VIEWS = {
    'E': cam((19.63, -95.75, 7.93), (-0.02621, 0.99966, 0.00029), f=1193.5, cy=159.2, sun=[-12, 62]),
    'C': cam((136.48, -74.69, 19.57), (-0.56345, 0.82605, 0.01286), f=1122.5, cy=-31.7, sun=[-12, 62]),
    'P': cam((-53.41, 94.92, 9.24), (0.75527, -0.65541, 0.00190), f=960.9, cy=-30.7, sun=[-24, -112]),
}
for k in 'ECP':                                                # the same, twice as sharp
    VIEWS[k + '2'] = dict(VIEWS[k], size=[2 * W, 2 * H])
if __name__ == '__main__':
    json.dump(VIEWS, open(sys.argv[1], 'w'))

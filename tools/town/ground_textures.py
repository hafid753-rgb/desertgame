"""Packs the ground textures of the landmarks (Poly Haven, CC0): <layer>_diff.jpg
and <layer>_nh.jpg (normal x, y and height), as tools/zeina/ground.py does it.
    python3 tools/town/ground_textures.py <folder with <name>_{diff,nor_gl,disp}_1k.jpg>
from https://dl.polyhaven.org/file/ph-assets/Textures/jpg/1k/<name>/"""
import os
import sys

import cv2
import numpy as np

root = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..'))
D = root + '/game/art/third_party/polyhaven/ground/'
LAYERS = {'flags': 'rock_tile_floor', 'slabs': 'stone_pavers', 'turf': 'withered_grass'}
for k, name in LAYERS.items():
    col, n, h = (cv2.imread(os.path.join(sys.argv[1], '%s_%s_1k.jpg' % (name, t))) for t in ('diff', 'nor_gl', 'disp'))
    h = h[:, :, 0].astype(np.float32)
    lo, hi = np.percentile(h, [0.5, 99.5])
    h = np.clip((h - lo) / max(hi - lo, 1) * 255, 0, 255).astype(np.uint8)
    cv2.imwrite(D + k + '_diff.jpg', col, [cv2.IMWRITE_JPEG_QUALITY, 88])
    cv2.imwrite(D + k + '_nh.jpg', np.dstack([h, n[:, :, 1], n[:, :, 2]]), [cv2.IMWRITE_JPEG_QUALITY, 92])
    m = (col.reshape(-1, 3).mean(0)[::-1] / 255)
    lin = np.where(m <= 0.04045, m / 12.92, ((m + 0.055) / 1.055) ** 2.4)
    print(k, col.shape, [os.path.getsize(D + k + x) // 1024 for x in ('_diff.jpg', '_nh.jpg')], 'KB, mean colour', m.round(3), 'linear light', round(float(lin @ [0.30, 0.59, 0.11]), 3))

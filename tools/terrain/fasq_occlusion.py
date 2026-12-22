"""Bake multi-scale contact shading for FASQ. See docs/TEVRAGH_ZEINA.md."""
from pathlib import Path
import sys
import numpy as np
from scipy.ndimage import gaussian_filter
from PIL import Image

# x, z, y in 31.25 cm cells, with a half-cell offset for texture samples.
dims = np.array([256, 192, 128])
tri = np.fromfile(sys.argv[1], '<f4').reshape(-1, 3, 3)[:, :, [0, 2, 1]]
tri = (tri + np.float32([40, 32, 2])) * 3.2
grid = np.zeros(tuple(dims), np.float32)
# Bisect along the longest edge until a centroid covers each sub-cell.
while len(tri):
    tri = tri[((tri.max(1) >= 0) & (tri.min(1) < dims)).all(1)]
    dist = ((tri - np.roll(tri, -1, axis=1))**2).sum(2)
    split = dist.max(1) > 0.46
    cells = np.floor(tri[~split].mean(1)).astype(int)
    cells = cells[((cells >= 0) & (cells < dims)).all(1)]
    grid[tuple(cells.T)] = 1
    edge = dist[split].argmax(1)
    a, b, c = tri[split][np.arange(len(edge))[:, None], (edge[:, None]+np.arange(3))%3].transpose(1,0,2)
    mid = (a+b)*0.5
    tri = np.concatenate([np.stack([a,mid,c],1), np.stack([mid,b,c],1)])
# Indirect light falls off at junctions, under ledges and beside furniture.
near = gaussian_filter(grid, 1.12, mode='constant')
wide = gaussian_filter(grid, 3.8, mode='constant')
visibility = np.exp(-2.45*near - 2.9*wide)
atlas = visibility.transpose(2,1,0).reshape(8,16,192,256).transpose(0,2,1,3).reshape(1536,4096)
Image.fromarray(np.uint8(atlas*255)).save(Path('game/shooter/fasq_ambient.png'))

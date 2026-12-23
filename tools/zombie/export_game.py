"""Puts the zombies into the game: work/Zombie_*.glb and their textures -> game/art/zombie (gitignored, private: AGLS joints),
with Godot's import settings beside them. python3 tools/zombie/export_game.py <scavenger pipeline dir> [plain] [jpg] [to=<folder>]
jpg: the sheets without alpha as jpg at 95 %, for the zip that goes to the owner
plain: the pictures uncompressed, for a machine that renders without a graphics card"""
import os, re, shutil, sys
import numpy as np
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, '../agls'))
import godot_import
arg = sys.argv[1:]; PLAIN = 'plain' in arg; to = [a[3:] for a in arg if a.startswith('to=')]; W = os.path.join(arg[0], 'work'); OUT = os.path.abspath(to[0] if to else os.path.join(HERE, '../../game/art/zombie')); os.makedirs(OUT, exist_ok=True)
TEMPLATE = re.search(r"IMPORT = '''(.*?)'''", open(os.path.join(HERE, '../scavenger/export_game.py')).read(), re.S).group(1).replace('res://game/art/survivor/Scavenger_tex/', 'res://game/art/zombie/')
for n in ('worker', 'guard', 'elder', 'merchant', 'herder'):
    if not os.path.exists(os.path.join(W, 'Zombie_%s.glb' % n)): continue
    glb = os.path.join(OUT, 'Zombie_%s.glb' % n); shutil.copy(os.path.join(W, 'Zombie_%s.glb' % n), glb)
    if os.path.exists(glb + '.import'): os.remove(glb + '.import')
    godot_import.write_import(glb); t = open(glb + '.import').read().replace('third_party/agls/Zombie_', 'zombie/Zombie_'); t = re.sub(r'"PATH:[^"]*"', '"PATH:Zombie_rig/Skeleton3D"', t, count=1).replace('"bone_map/Root":&"root"', '"bone_map/Root":&""'); open(glb + '.import', 'w').write(t)
# the eyes: clouded over, the whites yellow and shot with blood (from Reom's maps, CC-BY, as graded for the scavenger)
lin = lambda x: np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4); srgb = lambda x: np.where(x <= .0031308, x * 12.92, 1.055 * np.maximum(x, 1e-9) ** (1 / 2.4) - .055); rd = lambda p: np.asarray(Image.open(os.path.join(W, p))).astype(np.float32) / 255; wr = lambda a, p: Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(OUT, p), compress_level=3)
e = rd('sk_eye_c.png'); c = lin(e[..., :3]); red = np.clip((c[..., 0] - c[..., 1]) / np.maximum(c[..., 0], 1e-3) * 3.0 - .35, 0, 1)[..., None]; l = c.mean(-1, keepdims=True); c = l * 1.35 * np.array([1.0, .90, .62]); c = c + (np.array([.20, .012, .010]) - c) * red * .85; al = np.clip(e[..., 3:] + .42 * (1 - e[..., 3:]), 0, 1); mil = np.array([.42, .44, .40]); c = np.where(e[..., 3:] < .9, c * e[..., 3:] + mil * (1 - e[..., 3:]), c); wr(np.concatenate([srgb(c), al], -1), 'zombie_eye.png')
i = lin(rd('sk_iris_c.png')[..., :3]); l = i.mean(-1, keepdims=True); wr(srgb(np.clip(l * 2.2, 0, 1) * np.array([.80, .92, .85]) * .5 + np.array([.16, .18, .165]) * (l > .002)), 'zombie_iris.png')
import glob
for a, b in (('pores.png', 'pore_tile.png'), ('weave.png', 'canvas_tile.png'), ('hair_a.png', 'hair.png')): shutil.copy(os.path.join(W, a), os.path.join(OUT, b))
for p in glob.glob(os.path.join(W, 'zt_*.png')): shutil.copy(p, os.path.join(OUT, os.path.basename(p)[3:]))
if 'jpg' in arg:
    for p in glob.glob(os.path.join(OUT, '*_[cnr].png')):
        if not p.endswith('Cloth_c.png'): Image.open(p).convert('RGB').save(p[:-3] + 'jpg', quality=95, subsampling=0, optimize=True); os.remove(p)
for p in glob.glob(os.path.join(OUT, '*.png')) + glob.glob(os.path.join(OUT, '*.jpg')):
    f = os.path.basename(p); normal = f[:-4].endswith('_n')
    if not os.path.exists(p + '.import'): open(p + '.import', 'w').write(TEMPLATE % (f, 0 if PLAIN else 2, 'false' if PLAIN else 'true', 1 if normal else 0))
    else: t = open(p + '.import').read(); t = re.sub(r'compress/mode=\d', 'compress/mode=%d' % (0 if PLAIN else 2), t); t = re.sub(r'compress/high_quality=\w+', 'compress/high_quality=%s' % ('false' if PLAIN else 'true'), t); open(p + '.import', 'w').write(t)
print(len(os.listdir(OUT)), 'files in', OUT)

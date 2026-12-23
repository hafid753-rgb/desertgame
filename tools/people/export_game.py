"""Puts the people into the game: work/Person_*.glb and their sheets -> game/art/people (gitignored, private: AGLS joints), with
Godot's import settings beside them. python3 tools/people/export_game.py <scavenger pipeline dir> [who ...] [plain] [jpg] [to=<folder>] [size=<px>]
jpg: the sheets as jpg at 94 %, for the zip that goes to the owner. plain: the pictures uncompressed, for a machine without a graphics card"""
import os, re, shutil, sys
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path[:0] = [os.path.join(HERE, '../agls'), HERE]
import godot_import
from cast import PEOPLE
Image.MAX_IMAGE_PIXELS = None; arg = sys.argv[1:]; PLAIN, JPG = 'plain' in arg, 'jpg' in arg; opt = dict(a.split('=') for a in arg if '=' in a); W = os.path.join(arg[0], 'work'); OUT = os.path.abspath(opt.get('to', os.path.join(HERE, '../../game/art/people'))); os.makedirs(OUT, exist_ok=True)
TEMPLATE = re.search(r"IMPORT = '''(.*?)'''", open(os.path.join(HERE, '../scavenger/export_game.py')).read(), re.S).group(1).replace('res://game/art/survivor/Scavenger_tex/', 'res://game/art/people/'); total = 0
for n in [a for a in arg if a in PEOPLE] or list(PEOPLE):
    src = os.path.join(W, 'Person_%s.glb' % n)
    if not os.path.exists(src): continue
    glb = os.path.join(OUT, 'Person_%s.glb' % n); shutil.copy(src, glb)
    if os.path.exists(glb + '.import'): os.remove(glb + '.import')
    godot_import.write_import(glb); t = open(glb + '.import').read().replace('third_party/agls/Person_', 'people/Person_'); t = re.sub(r'"PATH:[^"]*"', '"PATH:Person_rig/Skeleton3D"', t, count=1).replace('"bone_map/Root":&"root"', '"bone_map/Root":&""'); open(glb + '.import', 'w').write(t)
    files = [('tx_%s_%s' % (n, k), '%s_Cloth_%s' % (n, k)) for k in 'cnrw'] + [('ps_%s_%s_%s' % (n, p, k), '%s_%s_%s' % (n, p, k)) for p in ('Face', 'Arms', 'Legs', 'Torso') for k in 'cnr']
    for a, b in files:
        a = os.path.join(W, a + '.png')
        if not os.path.exists(a): continue
        im = Image.open(a); lim = int(opt.get('size', 4096)); lim = lim // 2 if b.endswith(('Cloth_r',)) else lim; im = im.resize((lim, lim), Image.LANCZOS) if im.size[0] > lim else im; name = b + ('.jpg' if JPG and not b.endswith('_w') else '.png'); p = os.path.join(OUT, name); im.convert('RGB').save(p, quality=94, subsampling=0, optimize=True) if name.endswith('.jpg') else im.save(p, compress_level=3); total += os.path.getsize(p); open(p + '.import', 'w').write(TEMPLATE % (name, 0 if PLAIN else 2, 'false' if PLAIN or b.endswith('_n') else 'true', 1 if b.endswith('_n') else 2))
print(len(os.listdir(OUT)), 'files in', OUT, total // 2 ** 20, 'MB of pictures')

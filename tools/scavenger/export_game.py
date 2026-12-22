"""Puts him into the game: work/Scavenger.glb and his textures -> game/art/survivor (gitignored, private),
with Godot's import settings beside them. python3 tools/scavenger/export_game.py [work dir] [plain]
plain: the pictures uncompressed, for a machine that renders without a graphics card (BC7 is ten times slower there)"""
import os, re, shutil, sys
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, '../agls'))
import godot_import
PLAIN = 'plain' in sys.argv; W = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, 'work'); OUT = os.path.abspath(os.path.join(HERE, '../../game/art/survivor')); TEX = os.path.join(OUT, 'Scavenger_tex'); os.makedirs(TEX, exist_ok=True); glb = os.path.join(OUT, 'Scavenger.glb'); shutil.copy(os.path.join(W, 'Scavenger.glb'), glb)
if os.path.exists(glb + '.import'): os.remove(glb + '.import')
godot_import.write_import(glb); t = open(glb + '.import').read().replace('third_party/agls/Scavenger.glb', 'survivor/Scavenger.glb'); t = re.sub(r'"PATH:[^"]*"', '"PATH:Scavenger_rig/Skeleton3D"', t, count=1)
t = t.replace('"bone_map/Root":&"root"', '"bone_map/Root":&""'); open(glb + '.import', 'w').write(t)          # the clips' root motion moves the capsule, not his root bone as well
IMPORT = '''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://game/art/survivor/Scavenger_tex/%s"

[params]

compress/mode=%d
compress/high_quality=%s
compress/lossy_quality=0.7
compress/uastc_level=0
compress/rdo_quality_loss=0.0
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=true
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=0
detect_3d/compress_to=0
'''
N = {'tx_%s_%s' % (s, k): '%s_%s' % (s, v) for s in ('coat', 'cloth', 'gear') for k, v in dict(c='colour', n='normal', r='orm', w='weave').items()}; N.update({'sk_%s_%s' % (s, k): '%s_%s' % (s, v) for s in ('face', 'arms') for k, v in dict(c='colour', n='normal', r='orm').items()}); N.update({'sk_eye_c': 'eye_colour', 'sk_iris_c': 'iris_colour', 'hair_a': 'hair', 'weave': 'canvas_tile', 'pores': 'pore_tile'})
for a, b in N.items(): shutil.copy(os.path.join(W, a + '.png'), os.path.join(TEX, b + '.png')); open(os.path.join(TEX, b + '.png.import'), 'w').write(IMPORT % (b + '.png', 0 if PLAIN or b in ('canvas_tile', 'pore_tile', 'iris_colour') else 2, 'true' if b.endswith(('colour', 'orm')) else 'false', 1 if b.endswith('normal') else 2))
print('in the game folder:', os.path.getsize(glb) // 1024, 'KB and', len(N), 'textures,', sum(os.path.getsize(os.path.join(TEX, b + '.png')) for b in N.values()) // 2 ** 20, 'MB')

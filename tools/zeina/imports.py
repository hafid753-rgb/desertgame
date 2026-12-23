"""Import settings of the district's CC0 textures. `ship` (what is committed):
VRAM compression, as a graphics card wants them. `plain`: uncompressed and
smaller, for a machine that draws in software (block compression is ten times
slower there); never commit that. Usage: python3 imports.py ship|plain"""
import glob, os, sys
here = os.path.dirname(os.path.abspath(__file__)); root = os.path.normpath(os.path.join(here, '../..'))
plain = sys.argv[1] == 'plain'; n = 0
for f in sorted(glob.glob(root + '/game/art/third_party/polyhaven/**/*.[jp][pn]g', recursive=True)):
    b = os.path.basename(f); nor = '_nor' in b; ground = '/ground/' in f; mask = b.endswith('_mask.png'); sheet = b.startswith('car_')
    limit = (1024 if ground or sheet else 512) if plain and not mask else 0
    mode = 0 if plain or mask else 2
    txt = '''[remap]

importer="texture"
type="CompressedTexture2D"

[deps]

source_file="res://%s"

[params]

compress/mode=%d
compress/high_quality=false
compress/lossy_quality=0.7
compress/hdr_compression=1
compress/normal_map=%d
compress/channel_pack=0
mipmaps/generate=true
mipmaps/limit=-1
roughness/mode=0
roughness/src_normal=""
process/fix_alpha_border=%s
process/premult_alpha=false
process/normal_map_invert_y=false
process/hdr_as_srgb=false
process/hdr_clamp_exposure=false
process/size_limit=%d
detect_3d/compress_to=0
''' % (os.path.relpath(f, root), mode, 1 if nor and not plain else 2, 'false' if sheet else 'true', limit)
    i = f + '.import'
    old = open(i).read() if os.path.exists(i) else ''
    want = {l.split('=')[0]: l for l in txt.split('\n') if '=' in l and '/' in l.split('=')[0]}
    have = {l.split('=')[0]: l for l in old.split('\n') if '=' in l and '/' in l.split('=')[0]}
    if not old:
        open(i, 'w').write(txt); n += 1
    elif any(have.get(k) != v for k, v in want.items()):
        open(i, 'w').write('\n'.join(want.get(l.split('=')[0], l) for l in old.split('\n'))); n += 1
print(n, 'import settings set to', sys.argv[1])

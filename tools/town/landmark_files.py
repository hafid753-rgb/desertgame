"""Every file of the Sheraton: found, listed, checked, taken elsewhere.

python3 landmark_files.py                     writes docs/sheraton/FILES.md
python3 landmark_files.py --check <branch>    is every one of them in that branch of the repository, just as it lies here?
python3 landmark_files.py --copy <folder>     puts what the hotel needs to stand into another Godot project, at the same paths,
                                              and into its project.godot the numbers its shaders ask of the whole project

What it needs to stand is not kept by hand: the game raises the hotel and is
asked what it has loaded (landmark_files.gd); the scripts are followed by the
names they call each other, the generators by what they import. Godot is looked
for in $GODOT, on the path and in ~/godot/godot."""
import ast
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '../..'))
NAME = 'sheraton'
SITE = 'game/shooter/town/landmarks/' + NAME
OUT = 'docs/%s/FILES.md' % NAME
PARTS = {
    'near_a': 'wing A, the main front, with the great tower, the slim tower and the west stair tower', 'near_b': 'wing B, the street side with its stair tower, and the garden corner',
    'near_c': 'the conference centre with porch, dome and hall', 'near_d': 'fine things before the front: railings, signs on posts, the car park\'s shade sails',
    'near_e': 'fine things in the garden: glass balustrades, the pool bar', 'near_f': 'the front\'s low parts: the portico, the first-floor terraces, the west gate',
    'near_g': 'the garden\'s low parts: the arcades and the terraces on them', 'both_ground': 'the land: drives, car parks, paving, beds, stairs, walls, the pool, the drifted sand, the wall towards the street, and where 1,785 plants and things stand'}
SHOTS = {'plaster': 'smooth plaster (Poly Haven white_plaster_02)', 'peeling': 'old plaster, on the town\'s houses (Poly Haven cracked_concrete_wall)', 'stained': 'stains and streaks (Poly Haven concrete_wall_003)',
         'cast': 'cast concrete, roofs (Poly Haven concrete_wall_008)', 'rubble': 'rubble (Poly Haven concrete_debris)', 'shells': 'sand with shells, on the roofs (Poly Haven shell_floor_01)', 'mud': 'dry earth of the beds (Poly Haven mud_cracked_dry_riverbed_002)',
         'asphalt': 'asphalt (Poly Haven asphalt_02)', 'flags': 'stamped stone paving (Poly Haven rock_tile_floor)', 'slabs': 'large slabs (Poly Haven stone_pavers)', 'turf': 'dry lawn (Poly Haven withered_grass)',
         'tile_a': 'beige floor tiles (ambientCG)', 'tile_b': 'cream and ochre floor tiles, on the houses\' floors (ambientCG)', 'tile_c': 'black and white floor tiles, on the houses\' floors (ambientCG)', 'aerial_beach_01': 'blown sand (Poly Haven aerial_beach_01)',
         'bougain': 'bougainvillea cards, drawn by garden.py', 'fan_palm': 'fan palm fronds, drawn by garden.py', 'leaf_pale': 'shrub leaves, drawn by garden.py', 'h_linen': 'cloth of cushions and towels (Poly Haven rough_linen)',
         'm_canvas': 'canvas of the parasols (Poly Haven hessian_230)', 'm_planks': 'wood of loungers and tables (Poly Haven weathered_planks)', 'm_rust': 'metal (Poly Haven rust_coarse_01)', 'palm_trunk': 'palm bark (Poly Haven palm_tree_bark)'}
SAID = {
    SITE + '/hides.bin': 'the large faces of its walls, which hide what is behind them: the game leaves that out (made by tools/ruins/hides.py)',
    SITE + '/night.bin': 'its lamps at night: their light on every wall and on the land, in the open air, and the lamps as one sees them (made by tools/town/night.py)',
    'game/art/third_party/polyhaven/garden.glb': 'palms, shrubs, grasses, bougainvillea, loungers, parasols, tables, lamps, signs: 35 kinds (made by tools/town/garden.py)',
    'game/art/third_party/polyhaven/inside.glb': 'three heaps of rubble in it are the hotel\'s, the rest belongs to the houses',
    'game/art/third_party/polyhaven/props.json': 'materials of the props, read before any of them is dressed',
    'game/shooter/ruins/city/city.json': 'the town\'s list; `plots` holds the hotel\'s name and the outline of its land',
    'game/shooter/ruins/city/relief.bin': 'the town\'s heights, lowered under the hotel\'s land and joined to its edge',
    'game/shooter/ruins/city/ground.png': 'what lies on the town\'s ground, cleared on the plot',
    'game/shooter/ruins/city/marsh.png': 'the marsh, kept off the plot',
    'game/shooter/zeina_props.gd': 'finds a small thing by its name in the models and dresses it in its material',
    'game/shooter/town/fronts/roughcast.webp': 'relief of the terracotta houses\' rough coat (made by tools/town/fronts.py)',
    'game/shooter/town/facade.gdshader': 'windows, lattices and wooden bays as they look from afar, each painted on one flat piece',
    'tools/town/sheraton_grounds.py': 'the land round the Sheraton: drives, lawns, kerbs, terraces, stairs, the pool, walls and gates, what grows and what stands in the garden',
    'tools/ruins/blocks.py': 'writes a `.ruin` file',
    'tools/town/shell_check.py': 'finds places where one could look into a wall or through a roof',
    'tools/town/standalone_drawings.py': 'the plan, the heights and the colour chart of this documentation',
    'game/shooter/district_survey.gd': 'flying round the map without a figure; key `H` jumps to the hotel',
    'docs/TEVRAGH_ZEINA.md': 'the game\'s map of Tevragh Zeina, how to start it',
    'game/shooter/shooter_fx.gd': 'named by the doors\' script for their sound; the hotel itself makes none',
    'export_presets.cfg': 'takes `*.ruin` and `*.lod` into the Android build, which Godot would leave out',
    'tests/ruins_test.tscn': 'the scene that runs ruins_test.gd',
    'tests/ruins_test.gd': 'the town\'s checks; `_sheraton()` is the hotel\'s: its parts stand, its land joins the town\'s, ten places can be reached on foot from the road',
    'tools/zeina/look.tscn': 'the scene that runs look.gd', 'tools/zeina/look.gd': 'pictures of the whole game map from any place',
    'tools/town/map.json': 'the quarter\'s streets, houses and names (c) OpenStreetMap contributors, ODbL; the hotel\'s place comes from it',
    'tools/town/cut.py': 'the map from open data to the game\'s metres; `place(lon, lat)`',
    'tools/town/look.gd': 'the light of look_landmark.gd\'s pictures', 'tools/town/look_landmark.gd': 'pictures of the hotel alone, in the game\'s own materials',
    'tools/ruins/lods.py': 'reads `.ruin` files (`read`), and writes how the town\'s houses look from farther off',
    'standalone/sheraton/Sheraton_Nouakchott.glb': 'the whole hotel in one file, pictures inside', 'standalone/sheraton/contents.json': 'what is in it, counted when it is made',
    'standalone/sheraton/README.md': 'how to open and use it', 'docs/sheraton/README.md': 'the hotel\'s documentation', 'docs/sheraton/TECHNICAL.md': 'file formats, materials, how it is built and how to build another one', OUT: 'this list',
    'docs/TOWN.md': 'the bigger town it stands in', 'LICENSES.md': 'licences of everything not made for the game', 'game/art/third_party/polyhaven/CREDITS.md': 'where the pictures and models come from', 'game/art/third_party/pbr/CREDITS.md': 'where the sand comes from',
    'game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr': 'the sky of the pictures (Poly Haven qwantani_late_afternoon_puresky)'}
VIEWS = {'front': 'the hotel from its car park', 'front_east': 'the front from the east', 'portico': 'the portico and the terraces', 'air': 'all of it from the south-west', 'air_garden': 'all of it from the garden\'s side', 'pool': 'the pool and the garden front',
         'arcade': 'the arcades and the stair to the garden', 'conference': 'the conference centre', 'night': 'at night, from the street in the west', 'night_pool': 'the pool garden at night', 'night_front': 'the front at night', 'signs': 'emblem and letters on the great tower', 'plan': 'the plan with numbers', 'front_heights': 'heights of the front', 'street_heights': 'heights of the street side', 'colours': 'the building\'s paints'}
TOWN = ['game/shooter/ruins/last_city.gd', 'game/shooter/ruins/city_paths.gd', 'game/shooter/ruins/room_light.gd', 'game/shooter/walk_map.gd', 'game/shooter/ruins/city/city.json', 'game/shooter/ruins/city/relief.bin', 'game/shooter/ruins/city/ground.png', 'game/shooter/ruins/city/marsh.png', 'export_presets.cfg']
MAKE = ['tools/town/sheraton.py', 'tools/ruins/hides.py', 'tools/town/garden.py', 'tools/town/ground_textures.py', 'tools/town/cut.py', 'tools/ruins/plots.py', 'tools/ruins/lods.py', 'tools/zeina/imports.py']          # (and what they import)
SHOW = ['tools/town/shell_check.py', 'game/shooter/district_survey.gd', 'tests/ruins_test.gd', 'tests/ruins_test.tscn', 'tools/town/look_landmark.gd', 'tools/town/look.gd', 'tools/town/compare.py', 'tools/zeina/look.gd', 'tools/zeina/look.tscn', 'tools/town/landmark_files.py', 'tools/town/landmark_files.gd']
ALONE = ['standalone/sheraton/Sheraton_Nouakchott.glb', 'standalone/sheraton/contents.json', 'standalone/sheraton/README.md']
DRAW = ['tools/town/standalone.py', 'tools/town/standalone_pictures.py', 'tools/town/standalone_drawings.py']
WORDS = ['docs/sheraton/README.md', 'docs/sheraton/TECHNICAL.md', OUT, 'docs/TOWN.md', 'docs/TEVRAGH_ZEINA.md', 'LICENSES.md', 'game/art/third_party/polyhaven/CREDITS.md', 'game/art/third_party/pbr/CREDITS.md']


ONLY = set()                                                   # named by the scripts, but the hotel does not use it


def godot():
    for p in (os.environ.get('GODOT'), shutil.which('godot'), os.path.expanduser('~/godot/godot')):
        if p and os.path.exists(p):
            return p
    sys.exit('Godot 4.7.2 is needed: set GODOT to it')


def loaded():
    """What the game has loaded once the hotel stands."""
    with tempfile.TemporaryDirectory() as d:
        r = subprocess.run([godot(), '--headless', '--path', ROOT, '-s', 'tools/town/landmark_files.gd', '--', NAME, d + '/out.json'], capture_output=True, text=True, timeout=300)
        if not os.path.exists(d + '/out.json') or 'SCRIPT ERROR' in r.stderr:
            sys.exit('the game could not raise it:\n' + r.stdout[-2000:] + r.stderr[-2000:])
        return sorted({os.path.normpath(p.replace('res://', '')) for p in json.load(open(d + '/out.json'))})


def scripts():
    """The scripts Landmark calls, and those they call."""
    names, out, todo = {}, [], ['game/shooter/town/landmark.gd']
    for at, _, files in os.walk(os.path.join(ROOT, 'game')):
        for f in files:
            if f.endswith('.gd'):
                p = os.path.relpath(os.path.join(at, f), ROOT)
                m = re.search(r'^class_name\s+(\w+)', open(os.path.join(ROOT, p)).read(), re.M)
                if m:
                    names[m[1]] = p
    while todo:
        p = todo.pop(0)
        if p in out:
            continue
        out.append(p)
        t = open(os.path.join(ROOT, p)).read()
        todo += sorted(set(re.findall(r'load\("res://([^"]+\.gd)"\)', t)))
        t = re.sub(r'#.*', '', re.sub(r'"(?:\\.|[^"\\])*"', '', t))
        todo += sorted({names[w] for w in re.findall(r'\b[A-Z]\w+\b', t) if w in names})
    return out


def named(l):
    """What scripts ask for by preload(): without it they do not start, whether the hotel uses it or not."""
    out, todo = [], []
    for p in l:
        todo += re.findall(r'preload\("res://([^"]+)(?<!\.gd)"\)', open(os.path.join(ROOT, p)).read())
    while todo:
        p = todo.pop(0)
        if p in out:
            continue
        out.append(p)
        if '.gdshader' in p:
            for q in re.findall(r'^#include "([^"]+)"', open(os.path.join(ROOT, p)).read(), re.M):
                todo.append(q[6:] if q.startswith('res://') else os.path.normpath(os.path.join(os.path.dirname(p), q)))
    return out


def modules(starts):
    """Generators and what they import from this repository (each looks in its own folder first)."""
    out, todo = [], list(starts)
    while todo:
        p = todo.pop(0)
        if p in out:
            continue
        out.append(p)
        for n in ast.walk(ast.parse(open(os.path.join(ROOT, p)).read())):
            for m in [a.name for a in n.names] if isinstance(n, ast.Import) else [n.module] if isinstance(n, ast.ImportFrom) else []:
                q = next((q for q in ('%s/%s.py' % (d, m) for d in (os.path.dirname(p), 'tools/town', 'tools/ruins', 'tools/zeina')) if os.path.exists(os.path.join(ROOT, q))), None)
                todo += [q] if q else []
    return out


def beside(p):
    """Godot's own small files: how a picture is imported, a script's number."""
    return [p + e for e in ('.import', '.uid') if os.path.exists(os.path.join(ROOT, p + e))]


def groups():
    run, used = scripts(), loaded()
    ONLY.update(set(named(run)) - set(used))
    used = sorted({*used, *ONLY})
    own = [p for p in used if p.startswith(SITE)]
    shaders = [p for p in used if '.gdshader' in p]
    models = [p for p in used if p.endswith('.glb')] + ['game/art/third_party/polyhaven/props.json']
    pictures = [p for p in used if p.endswith(('.jpg', '.png', '.webp'))]
    rest = set(used) - {*own, *shaders, *models, *pictures}
    assert not rest, rest
    make = modules(MAKE)
    views = sorted('docs/sheraton/' + f for f in os.listdir(os.path.join(ROOT, 'docs/sheraton')) if f.endswith(('.jpg', '.png')))
    return [('The hotel itself', 'Written by `tools/town/sheraton.py`. `near_` is drawn within 62 m, `far_` from farther off.', own, True),
            ('Scripts that stand it up', '', run, True),
            ('Its materials', 'Shaders; the houses of the town share most of them. Without those that are "only named" the scripts do not start, though no part of the hotel wears them.', shaders, True),
            ('Models of its plants and furniture', '', models, True),
            ('Pictures on its surfaces', '`_diff` is the colour, `_nh` and `_nor` the relief. All free of rights (CC0) or our own.', pictures, True),
            ('Its place in the town', 'The town\'s own files that know of the hotel. The blocks of houses on its land were emptied (`block_1_4`, `1_5`, `2_3`, `2_4`, `2_5`) or cut back (`1_3`, `1_6`, `1_7`, `2_2`, `2_6`, `3_3` to `3_6`).', TOWN, False),
            ('What makes it', 'Run `python3 tools/town/sheraton.py` and all files of the first table are written again, in 50 seconds (most of it goes into the lamps\' light).', make + ['tools/town/map.json'], False),
            ('What checks it and takes pictures of it', '', SHOW, False),
            ('The standalone file', '', ALONE + [p for p in modules(DRAW) if p not in make] + ['game/art/third_party/polyhaven/sky/late_afternoon_2k.hdr'], False),
            ('Documentation', '', WORDS + views, False)]


def said(p):
    """In a line what a file is: from the tables above, or from its own first sentence."""
    if p in SAID:
        return SAID[p]
    n = os.path.basename(p)
    if n.endswith('.ruin'):
        k = n[:-5]
        h = head(p)
        return '%s%s; %s triangles' % ('from afar: ' if k.startswith('far_') else '', PARTS[k.replace('far_', 'near_')], format(sum(s['nt'] for s in h['surfaces']), ','))
    if p.startswith('docs/'):
        return VIEWS[n.split('.')[0]]
    if n.endswith(('.jpg', '.png')):
        return next(v for k, v in SHOTS.items() if n.startswith(k + '_'))
    t = open(os.path.join(ROOT, p)).read()
    if n.endswith('.py'):
        t = ast.get_docstring(ast.parse(t))
    else:
        mark = '##' if n.endswith('.gd') else '//'
        t = '\n'.join(l.strip()[len(mark):].strip() for l in re.search(r'(?:^%s.*\n)+' % mark, t, re.M)[0].splitlines())
    t = re.split(r'(?<=[a-z\)0-9])[.:](?:\s|$)|\n\n', t.strip())[0]
    return re.sub(r'\s+', ' ', re.sub(r'\s*\((?:tools|game)/[^)]*\)', '', t))


def head(p):
    with open(os.path.join(ROOT, p), 'rb') as f:
        assert f.read(4) == b'RUIN'
        n = int.from_bytes(f.read(4), 'little')
        f.read(8)
        return json.loads(f.read(n))


def size(p):
    n = os.path.getsize(os.path.join(ROOT, p))
    return '%.1f MB' % (n / 1e6) if n >= 1e6 else '%d kB' % max(round(n / 1e3), 1)


def write():
    g = groups()
    up = '../' * OUT.count('/')
    every = {q for _, _, l, _ in g for p in l for q in [p, *beside(p)]}
    need = {q for _, _, l, n in g if n for p in l for q in [p, *beside(p)]}
    weigh = lambda s: sum(os.path.getsize(os.path.join(ROOT, p)) for p in s if os.path.exists(os.path.join(ROOT, p))) / 1e6  # noqa: E731
    lines = ['# Every file of the Sheraton', '',
             'Written by `python3 tools/town/landmark_files.py`: the game stands the hotel up and is asked which files it has loaded.',
             'The first five tables are what the hotel needs to stand in the game: **%d files, %.0f MB**; with everything else it is %d files.' % (len(need), weigh(need), len(every)),
             'Beside pictures, models, scripts and shaders lies a small `.import` or `.uid` file of Godot\'s; they are counted and checked, not listed.', '',
             '- Are all of them in a branch? `python3 tools/town/landmark_files.py --check origin/<branch>`',
             '- Take the hotel into another Godot project: `python3 tools/town/landmark_files.py --copy <its folder>` (then `Landmark.open("sheraton", outline)`, see [TECHNICAL.md](TECHNICAL.md))', '']
    for title, note, l, _ in g:
        lines += ['## ' + title, ''] + ([note, ''] if note else []) + ['| File | What it is | Size |', '|---|---|---:|']
        for p in l:
            lines.append('| [%s](%s) | %s%s | %s |' % (p if title not in ('The hotel itself',) else os.path.basename(p), up + p, 'only named: ' if p in ONLY else '', said(p).replace('|', '\\|'), '' if p == OUT else size(p)))
        lines.append('')
    with open(os.path.join(ROOT, OUT), 'w') as f:
        f.write('\n'.join(lines).rstrip() + '\n')
    print(OUT, len(need), 'files needed to stand,', round(weigh(need), 1), 'MB;', len(every), 'in all,', round(weigh(every), 1), 'MB')


def check(branch):
    every = sorted({q for _, _, l, _ in groups() for p in l for q in [p, *beside(p)]})
    git = lambda *a: subprocess.run(['git', '-C', ROOT, *a], capture_output=True, text=True, check=True).stdout  # noqa: E731
    there = {l.split('\t')[1]: l.split()[2] for l in git('ls-tree', '-r', branch).splitlines()}
    here = dict(zip(every, git('hash-object', *every).split()))
    lost, other = [p for p in every if p not in there], [p for p in every if p in there and there[p] != here[p]]
    print(branch, git('rev-parse', '--short', branch).strip() + ':', len(every) - len(lost) - len(other), 'of', len(every), 'files are there, byte for byte as here')
    for p in lost:
        print('  not there:', p)
    for p in other:
        print('  differs:', p)
    return not lost and not other


def copy(to):
    if not os.path.exists(os.path.join(to, 'project.godot')):
        sys.exit(to + ' has no project.godot')
    need = [p for _, _, l, need in groups() if need for p in l]
    every = [q for p in need for q in [p, *beside(p)]]
    for q in every:
        os.makedirs(os.path.dirname(os.path.join(to, q)), exist_ok=True)
        shutil.copyfile(os.path.join(ROOT, q), os.path.join(to, q))
    print(len(every), 'files put into', to)
    p = os.path.join(to, 'project.godot')
    ours, theirs = open(os.path.join(ROOT, 'project.godot')).read(), open(p).read()
    asked = sorted({g for q in need if '.gdshader' in q for g in re.findall(r'^global uniform \w+ (\w+)', open(os.path.join(ROOT, q)).read(), re.M)})
    new = [re.search(r'^%s=\{.*?^\}' % g, ours, re.M | re.S)[0] for g in asked if not re.search(r'^%s=\{' % g, theirs, re.M)]
    if new:
        head_ = '[shader_globals]\n'
        theirs = theirs.replace(head_, head_ + '\n' + '\n'.join(new) + '\n', 1) if head_ in theirs else theirs.rstrip('\n') + '\n\n' + head_ + '\n' + '\n'.join(new) + '\n'
        with open(p, 'w') as f:
            f.write(theirs)
        print('its project.godot now has, under [shader_globals]:', ', '.join(n.split('=')[0] for n in new))


if __name__ == '__main__':
    a = sys.argv[1:]
    if not a:
        write()
    elif a[0] == '--check' and len(a) == 2:
        sys.exit(0 if check(a[1]) else 1)
    elif a[0] == '--copy' and len(a) == 2:
        copy(a[1])
    else:
        sys.exit(__doc__)

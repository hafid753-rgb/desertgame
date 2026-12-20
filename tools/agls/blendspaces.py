"""Exports the blend spaces AGLS's climbing layer (DLC_V3_Climbing) uses to
game/art/third_party/agls/blendspaces.json (gitignored, like all AGLS data):
axes, samples (clip, position, rate) and UE's editor grid (per grid point
up to 3 sample indices and weights; X-major, (GridNumX+1)*(GridNumY+1)
points). UE bilinearly interpolates that grid at runtime
(bInterpolateUsingGrid). Usage: python3 tools/agls/blendspaces.py /path/AGLS"""
import glob, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.path.insert(0, os.path.join(HERE, 'study'))
from blendspace_grid import grid

ROOT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/agls'
OUT = os.path.join(HERE, '../../game/art/third_party/agls/blendspaces.json')
GRAPH = os.path.join(HERE, '../../docs/agls_graphs/DLC_V3_Climbing.txt')

def _weight_at(g, order, pos, clip):
    nx, ny = g['axes'][0]['grid'], g['axes'][1]['grid']
    ax, ay = g['axes']
    fx = (pos[0] - ax['min']) / (ax['max'] - ax['min']) * nx
    fy = (pos[1] - ay['min']) / (ay['max'] - ay['min']) * ny
    ix, iy = int(round(fx)), int(round(fy))
    el = g['grid'][ix * (ny + 1) + iy if order == 'x' else iy * (nx + 1) + ix]
    return sum(w for i, w in zip(el['i'], el['w']) if i >= 0 and g['samples'][i]['clip'] == clip)


# + the spaces the graph switches to at run time: SetJumpBlendSpaceLH / RH
# (the long-jump evaluators' BecomeRelevant functions) set the huge-jump
# spaces when UseHugeJumpAnim
RUNTIME = ['CMC_Climb_HugeJump_LUD', 'CMC_Climb_HugeJump_RUD']
names = sorted(set(re.findall(r'"BlendSpace": "obj:([^"]+)"', open(GRAPH).read())) | set(RUNTIME))
out = {}
for n in names:
    hits = glob.glob(ROOT + '/Content/**/' + n + '.uasset', recursive=True)
    if not hits:
        print('missing', n); continue
    g = grid(hits[0])
    if not g or len(g['grid']) != (g['axes'][0]['grid'] + 1) * ((g['axes'][1]['grid'] + 1) if len(g['axes']) > 1 else 1):
        print('grid?', n, g and len(g['grid'])); 
    # grid point order: UE5-format assets store it Y-major, legacy ones
    # X-major. Pick the order under which every sample's own position gives
    # that sample's clip weight 1, as UE's grid must.
    if g and g['grid'] and len(g['axes']) > 1:
        g['order'] = None
        for order in ('x', 'y'):
            if all(_weight_at(g, order, sm['pos'], sm['clip']) > 0.99 for sm in g['samples']):
                g['order'] = order
                break
        if g['order'] is None:
            print('no consistent grid order', n)
    out[n] = g
json.dump(out, open(OUT, 'w'), indent=0)
print(len(out), 'blend spaces ->', OUT)

"""Dump PoseSearch schema channels: python3 schemas.py <PSS.uasset>..."""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
FL = {1: 'Vel', 2: 'Pos', 4: 'VelDir', 8: 'Facing', 16: 'VelXY', 32: 'PosXY', 64: 'VelDirXY', 128: 'FacingXY'}
def flags(v):
    return '+'.join(n for b, n in FL.items() if v & b) if isinstance(v, int) else v
for f in sys.argv[1:]:
    p = Package(f); C.SP[:] = softpaths(p); print('=====', os.path.basename(f))
    for e in p.exports:
        cn = p.class_name(e)
        if 'Channel' not in cn: continue
        d = {t['name']: C.V(p, t) for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])}
        if isinstance(d.get('Samples'), list):
            d['Samples'] = [(x.get('Offset'), flags(x.get('Flags')), x.get('Weight', 1.0)) for x in d['Samples']]
        if isinstance(d.get('Bone'), dict): d['Bone'] = d['Bone'].get('BoneName')
        d = {k: v for k, v in d.items() if k not in ('SubChannels', 'ParentChannel', 'Schema', 'DebugColor')}
        print(' ', cn.replace('PoseSearchFeatureChannel_', ''), json.dumps(d, default=str))

"""Dump PoseSearch database settings: python3 databases.py <PSD.uasset>..."""
import os, sys, json, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
KEEP = ('Schema', 'Tags', 'ContinuingPoseCostBias', 'BaseCostBias', 'LoopingCostBias', 'PoseSearchMode', 'NormalizationSet')
for f in sys.argv[1:]:
    if os.path.getsize(f) < 300: print(os.path.basename(f), 'LFS-pointer'); continue
    p = Package(f); C.SP[:] = softpaths(p)
    for e in p.exports:
        if p.class_name(e) != 'PoseSearchDatabase': continue
        out = {}
        for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
            if t['name'] in ('DatabaseAnimationAssets', 'AnimationAssets'):
                out['anims'] = struct.unpack_from('<i', p.d, t['start'])[0]
            elif t['name'] in KEEP:
                out[t['name']] = C.V(p, t)
        print(os.path.basename(f)[:-7], json.dumps(out, default=str))

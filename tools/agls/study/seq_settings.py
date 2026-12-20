"""AGLS study tool: an AnimSequence's additive settings and length.
Usage: python3 seq_settings.py <AnimSequence.uasset> [...]"""
import sys, json
sys.path.insert(0, '/home/claude/desertgame/tools/agls/study'); sys.path.insert(0, '/home/claude/desertgame/tools/agls')
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
KEYS = ('AdditiveAnimType', 'RefPoseType', 'RefPoseSeq', 'RefFrameIndex', 'SequenceLength', 'RateScale', 'NumberOfSampledFrames', 'NumberOfSampledKeys')
for path in sys.argv[1:]:
    p = Package(path); C.SP.extend(softpaths(p))
    for i, e in enumerate(p.exports):
        if p.class_name(e) != 'AnimSequence':
            continue
        out = {}
        try:
            tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
        except Exception as ex:
            print(path, 'ERR', ex); continue
        for t in tags:
            if t['name'] in KEYS:
                out[t['name']] = C.V(p, t)
        print(path.split('/')[-1], json.dumps(out, default=str))

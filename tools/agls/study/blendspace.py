"""AGLS study tool: a BlendSpace asset's axes and samples (clip, position,
rate). Usage: python3 blendspace.py <BlendSpace.uasset> [...]"""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths

for path in sys.argv[1:]:
    p = Package(path); C.SP.extend(softpaths(p))
    for e in p.exports:
        if not p.class_name(e).startswith('BlendSpace'):
            continue
        try:
            tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
        except Exception:                 # legacy (UE4-format) asset
            import subprocess
            print('#', os.path.basename(path), '(legacy format)')
            out = subprocess.run([sys.executable, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'ue4tags.py'), path],
                                 capture_output=True, text=True).stdout
            for line in out.splitlines():
                if any(k in line for k in ('SampleData', 'BlendParameters', 'AnimLength', 'bInterpolateUsingGrid')):
                    print(' ', line.strip()[:1500])
            break
        d = {t['name']: C.V(p, t) for t in tags}
        axes = [C.V(p, t) for t in tags if t['name'] == 'BlendParameters']
        print('#', os.path.basename(path), p.class_name(e))
        print('  axes:', json.dumps(axes, default=str)[:400])
        for s in d.get('SampleData', []) or []:
            print('  ', s.get('Animation'), s.get('SampleValue'), 'rate', s.get('RateScale', 1.0))
        extra = {k: v for k, v in d.items() if k not in ('SampleData', 'BlendParameters', 'GridSamples', 'BlendSpaceData')}
        print('  other:', json.dumps(extra, default=str)[:400])

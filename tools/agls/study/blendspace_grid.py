"""AGLS study tool: a UE5-format BlendSpace's editor grid (GridSamples:
per grid point up to 3 sample indices and weights), which UE bilinearly
interpolates at runtime when bInterpolateUsingGrid. Usage: python3
blendspace_grid.py <BlendSpace.uasset> -> JSON on stdout."""
import os, sys, json, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags


def grid_legacy(path):
    """UE4-format (legacy) asset: same fields through ue4tags' reader."""
    import ue4tags as U
    p = Package(path); d = p.d
    for e in p.exports:
        if not p.class_name(e).startswith('BlendSpace'):
            continue
        tg, _ = U.tags(p, d, e['offset'], e['offset'] + e['size'])
        out = {'axes': [], 'samples': [], 'grid': []}
        for t in tg:
            if t['name'] == 'BlendParameters':
                v = U.val(p, d, t)
                out['axes'].append({'name': v.get('DisplayName', ''), 'min': v.get('Min', 0.0), 'max': v.get('Max', 100.0),
                                    'grid': v.get('GridNum', 4)})
            elif t['name'] == 'SampleData':
                for sm in U.val(p, d, t):
                    out['samples'].append({'clip': str(sm.get('Animation', '')), 'pos': list(sm.get('SampleValue', (0, 0, 0)))[:2],
                                           'rate': sm.get('RateScale', 1.0)})
            elif t['name'] == 'GridSamples':
                s = t['start']; n = struct.unpack_from('<i', d, s)[0]; o = s + 4
                _, o = U.fn(p, d, o); _, o = U.fn(p, d, o); o += 8; _, o = U.fn(p, d, o); o += 16; o += 1
                for _ in range(n):
                    sub, o = U.tags(p, d, o, s + t['size'])
                    el = {'i': [-1, -1, -1], 'w': [0.0, 0.0, 0.0]}
                    for u in sub:
                        if u['name'] == 'Indices':
                            el['i'][u['index']] = struct.unpack_from('<i', d, u['start'])[0]
                        elif u['name'] == 'Weights':
                            el['w'][u['index']] = struct.unpack_from('<f', d, u['start'])[0]
                    out['grid'].append(el)
            elif t['name'] == 'bInterpolateUsingGrid':
                out['use_grid'] = bool(t['extra'])
        return out


def grid(path):
    try:
        return grid_ue5(path)
    except Exception:
        return grid_legacy(path)


def grid_ue5(path):
    p = Package(path)
    for e in p.exports:
        if not p.class_name(e).startswith('BlendSpace'):
            continue
        tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
        out = {'axes': [], 'samples': [], 'grid': []}
        for t in tags:
            if t['name'] == 'BlendParameters':
                v = C.V(p, t)
                out['axes'].append({'name': v.get('DisplayName', ''), 'min': v.get('Min', 0.0), 'max': v.get('Max', 100.0),
                                    'grid': v.get('GridNum', 4)})
            elif t['name'] == 'SampleData':
                for s in C.V(p, t):
                    out['samples'].append({'clip': str(s.get('Animation', '')).replace('obj:', ''),
                                           'pos': list(s.get('SampleValue', (0, 0, 0)))[:2], 'rate': s.get('RateScale', 1.0)})
            elif t['name'] == 'GridSamples':
                s = t['start']; n = struct.unpack_from('<i', p.d, s)[0]
                r = Reader(p.d, s + 4)
                for _ in range(n):
                    el = {'i': [-1, -1, -1], 'w': [0.0, 0.0, 0.0]}
                    for u in read_tags(p, r, s + t['size'], top=False):
                        if u['name'] == 'Indices':
                            el['i'][u['index']] = struct.unpack_from('<i', p.d, u['start'])[0]
                        elif u['name'] == 'Weights':
                            el['w'][u['index']] = struct.unpack_from('<f', p.d, u['start'])[0]
                    out['grid'].append(el)
            elif t['name'] == 'bInterpolateUsingGrid':
                out['use_grid'] = bool(t['flags'] & 0x10)
        return out


if __name__ == '__main__':
    print(json.dumps(grid(sys.argv[1])))

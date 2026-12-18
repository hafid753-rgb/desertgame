"""Exports AGLS montages' Motion Warping windows (AnimNotifyState_MotionWarping
with their RootMotionModifier settings) and DisableCollision windows, keyed by
the montage's sequence name, to game/art/third_party/agls/montage_warps.json
(AGLS data: gitignored). Usage: python3 montage_warps.py <AGLS Content dir>"""
import os, sys, json
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'study'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import chooser as C
from upkg import Package, Reader, read_tags

root = sys.argv[1]
out = {}
for dp, _, fs in os.walk(root):
    for f in fs:
        if not f.endswith('.uasset') or ('_MA_' not in f and 'Montage' not in f):
            continue
        path = os.path.join(dp, f)
        try:
            p = Package(path)
        except Exception:
            continue
        objs = {}
        for i, e in enumerate(p.exports):
            try:
                tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
                objs[p.path_of(i + 1).split('.')[-1]] = (p.class_name(e), {t['name']: C.V(p, t) for t in tags})
            except Exception:
                objs[p.path_of(i + 1).split('.')[-1]] = (p.class_name(e), {})
        ms = [d for cn, d in objs.values() if cn == 'AnimMontage']
        if not ms or not ms[0].get('SlotAnimTracks'):
            continue
        m = ms[0]
        segs = m['SlotAnimTracks'][0]['AnimTrack']['AnimSegments']
        if len(segs) != 1:
            continue
        seg = segs[0]
        seq = str(seg['AnimReference']).replace('obj:', '')
        warps, nocol = [], []
        for n in m.get('Notifies', []):
            cls = str(n.get('NotifyStateClass') or '').replace('obj:', '')
            o = objs.get(cls)
            s0, d = float(n.get('LinkValue', 0.0)), float(n.get('Duration', 0.0))
            if o and o[0] == 'AnimNotifyState_MotionWarping':
                mod = {}
                for k, (c2, dd) in objs.items():
                    if c2.startswith('RootMotionModifier') and k == str(o[1].get('RootMotionModifier', '')).replace('obj:', ''):
                        mod = dict(dd, cls=c2)
                if not mod:   # one modifier object per notify, named under it
                    cands = [(c2, dd) for k, (c2, dd) in objs.items() if c2.startswith('RootMotionModifier')]
                    if cands:
                        mod = dict(cands[0][1], cls=cands[0][0])
                warps.append({'start': s0, 'end': s0 + d, 'modifier': mod.get('cls', ''),
                    'target': str(mod.get('WarpTargetName', '')), 'provider': str(mod.get('WarpPointAnimProvider', '')),
                    'bone': str(mod.get('WarpPointAnimBoneName', '')), 'ignore_z': bool(mod.get('bIgnoreZAxis', False)),
                    'max_speed_clamp_ratio': float(mod.get('MaxSpeedClampRatio', 0.0))})
            elif o and o[0] == 'AnimNotify_PlayMontageNotifyWindow' and str(o[1].get('NotifyName')) == 'DisableCollision':
                nocol.append([s0, s0 + d])
        if warps or nocol:
            out[seq] = {'montage': f[:-7], 'length': float(m.get('SequenceLength', 0.0)),
                'anim_start': float(seg.get('AnimStartTime', 0.0)), 'rate': float(seg.get('AnimPlayRate', 1.0)),
                'warps': sorted(warps, key=lambda w: w['start']), 'disable_collision': nocol}
dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'game', 'art', 'third_party', 'agls', 'montage_warps.json')
json.dump(out, open(dst, 'w'), indent=1, sort_keys=True)
print(len(out), 'montages with warp windows ->', os.path.normpath(dst))

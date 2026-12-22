"""Exports AGLS montages' Motion Warping windows (AnimNotifyState_MotionWarping
with their RootMotionModifier settings), DisableCollision windows, blend in /
out and BP_NotifyState_MontageBlendOut window, keyed by the montage's sequence
name and by the montage's own name, to
game/art/third_party/agls/montage_warps.json (AGLS data: gitignored).
Usage: python3 montage_warps.py <AGLS Content dir>"""
import os, sys, json
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'study'))
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import chooser as C
from upkg import Package, Reader, read_tags, read_montage_curves

root = sys.argv[1]
out = {}
for dp, _, fs in os.walk(root):
    for f in fs:
        if not f.endswith('.uasset') or ('_MA_' not in f and 'Montage' not in f and not f.startswith('MAM_')):
            continue
        path = os.path.join(dp, f)
        try:
            p = Package(path)
        except Exception:
            continue
        objs, mods = {}, {}
        for i, e in enumerate(p.exports):
            try:
                tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
                rec = (p.class_name(e), {t['name']: C.V(p, t) for t in tags})
                objs[p.path_of(i + 1).split('.')[-1]] = rec
                if rec[0].startswith('RootMotionModifier') and e['outer'] > 0:
                    mods[p.path_of(e['outer']).split('.')[-1]] = dict(rec[1], cls=rec[0])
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
        blend_out_window, blend_out_cond, blend_out_time = None, 0, 0.25
        for n in m.get('Notifies', []):
            cls = str(n.get('NotifyStateClass') or '').replace('obj:', '')
            o = objs.get(cls)
            s0, d = float(n.get('LinkValue', 0.0)), float(n.get('Duration', 0.0))
            if o and o[0] == 'AnimNotifyState_MotionWarping':
                # the modifier is a subobject of its notify; every notify's is
                # called the same, so it is found by its outer, not its name
                mod = mods.get(cls, {})
                warps.append({'start': s0, 'end': s0 + d, 'modifier': mod.get('cls', ''),
                    'target': str(mod.get('WarpTargetName', '')), 'provider': str(mod.get('WarpPointAnimProvider', '')),
                    'bone': str(mod.get('WarpPointAnimBoneName', '')), 'ignore_z': bool(mod.get('bIgnoreZAxis', False)),
                    'rotation': bool(mod.get('bWarpRotation', True)),
                    'max_speed_clamp_ratio': float(mod.get('MaxSpeedClampRatio', 0.0))})
            elif o and o[0] == 'AnimNotify_PlayMontageNotifyWindow' and str(o[1].get('NotifyName')) == 'DisableCollision':
                nocol.append([s0, s0 + d])
            elif o and o[0] == 'BP_NotifyState_MontageBlendOut_C':
                # E_TraversalBlendOutCondition: Force Blend Out, With Movement
                # Input, If Falling, With Not Movement Input, With
                # Acceleration, With Input Axis (NewEnumerator0..5)
                blend_out_window = [s0, s0 + d]
                blend_out_cond = int(str(o[1].get('BlendOutCondition', 'NewEnumerator0')).split('NewEnumerator')[-1] or 0)
                blend_out_time = float(o[1].get('BlendOutTime', 0.25))
        if warps or nocol:
            # FAlphaBlend defaults: 0.25 s, Linear
            bi, bo = m.get('BlendIn') or {}, m.get('BlendOut') or {}
            rec = {'montage': f[:-7], 'sequence': seq, 'length': float(m.get('SequenceLength', 0.0)),
                'anim_start': float(seg.get('AnimStartTime', 0.0)), 'rate': float(seg.get('AnimPlayRate', 1.0)),
                'warps': sorted(warps, key=lambda w: w['start']), 'disable_collision': nocol,
                'slot': str(ms[0]['SlotAnimTracks'][0].get('SlotName', '')),
                'blend_in': [float(bi.get('BlendTime', 0.25)), str(bi.get('BlendOption', 'Linear')).split('::')[-1]],
                'blend_out': [float(bo.get('BlendTime', 0.25)), str(bo.get('BlendOption', 'Linear')).split('::')[-1]]}
            mc = read_montage_curves(p)
            if mc:
                rec['curves'] = {k: [[round(a, 4), round(b, 4)] for a, b in v] for k, v in mc.items()}
            if blend_out_window:
                rec.update({'blend_out_window': blend_out_window, 'blend_out_condition': blend_out_cond,
                            'blend_out_time': blend_out_time})
            # by sequence (several montages can play one sequence: the last
            # one read wins) and by the montage's own name
            out[seq] = rec
            out[f[:-7]] = rec
dst = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'game', 'art', 'third_party', 'agls', 'montage_warps.json')
json.dump(out, open(dst, 'w'), indent=1, sort_keys=True)
print(len(out), 'montages with warp windows ->', os.path.normpath(dst))

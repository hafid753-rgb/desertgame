"""AGLS study tool: a compiled AnimBP's pose graphs as nested formulas, read
from the generated class's defaults (nodes in link-id order), for blueprints
whose editor pins don't resolve. Usage: python3 cdo_tree.py <asset.uasset> [graph name]"""
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here); sys.path.insert(0, os.path.join(here, '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p = Package(sys.argv[1]); C.SP.extend(softpaths(p)); want = sys.argv[2:]; N = []
for e in p.exports:
    if e['name'].startswith('Default__'):
        for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
            if t['name'].startswith('AnimGraphNode_'):
                try: v = C.V(p, t)
                except Exception as x: v = {'err': str(x)}
                N.append((t['name'].replace('AnimGraphNode_', ''), v if isinstance(v, dict) else {}))
KEEP = ('SlotName', 'Sequence', 'BlendSpace', 'BlendTime', 'ExplicitTime', 'ExplicitFrame', 'BlendMode', 'BlendMasks', 'BlendWeights', 'bMeshSpaceRotationBlend', 'BlendRootMotionBasedOnRootBone', 'PlayRate', 'PlayRateScaleBiasClampConstants', 'GroupName', 'CachePoseName', 'Name', 'Alpha', 'AlphaInputType', 'AlphaCurveName', 'AlphaScaleBias', 'AlphaScaleBiasClamp', 'bMeshSpaceAdditive', 'TranslationMode', 'RotationMode', 'TranslationHalflife', 'RotationHalfLife', 'MaxTranslationError', 'MaxRotationError', 'BoneToModify', 'LookAt_Axis', 'LookAtClamp', 'InterpolationTime', 'InterpolationTriggerThreashold', 'InterpolationType', 'PoseCount', 'SamplingInterval', 'CollectedBones', 'BlendProfile', 'PlayRateRange', 'PoseJumpThresholdTime', 'PoseReselectHistory', 'SearchThrottleTime', 'bUseInertialBlend', 'NotifyRecencyTimeOut', 'MaxActiveBlends', 'bShouldSearch', 'SpineBones', 'RotationInterpSpeed', 'DistributedBoneOrientationAlpha', 'OrientationAngle', 'WarpingAlpha', 'TargetTime', 'ProceduralTargetTime', 'AnimatedTargetTime', 'bMirror', 'EnumToPoseIndex', 'BlendType', 'TransitionType', 'StartPosition', 'bLoopAnimation', 'AlphaBoolBlend', 'ControlRigClass', 'FootDefinitions', 'StrideScale', 'AngleThreshold', 'RootMotionThreshold', 'RootMotionAngleThreshold')
def trim(v):
    if isinstance(v, dict): return {a: trim(b) for a, b in v.items() if b not in (None, False, 0.0, 'None', 'obj:None', [], {})}
    if isinstance(v, list): return [trim(x) for x in v]
    return round(v, 4) if isinstance(v, float) else v
seen = set()
def links(v, path=''):
    if isinstance(v, dict):
        if 'LinkID' in v and 'SourceLinkID' in v:
            if v['LinkID'] >= 0: yield path, v['LinkID']
        else:
            for a, b in v.items(): yield from links(b, path + ('.' if path else '') + a)
    elif isinstance(v, list):
        for i, x in enumerate(v): yield from links(x, path + '[%d]' % i)
def show(i, d):
    nm, v = N[i]; k = trim({a: b for a, b in v.items() if a in KEEP}); print('  ' * d + '#%d %s %s' % (i, nm, json.dumps(k, default=str)[:700]))
    if i in seen: print('  ' * d + '  (again)'); return
    seen.add(i)
    for path, l in links(v):
        print('  ' * d + ' .' + path + ':'); show(l, d + 1)
for i, (nm, v) in enumerate(N):
    if nm.startswith('Root') and (not want or v.get('Name') in want): print('=====', v.get('Name')); show(i, 0)

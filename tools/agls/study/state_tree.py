"""AGLS study tool: one anim state's graph as a nested formula: which clip at
which time, blended by which curve through which scale / bias / clamp.
Usage: python3 state_tree.py <asset.uasset> <state name> (e.g. "Pistol 1H Ready")"""
import json, os, sys
here = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, here); sys.path.insert(0, os.path.join(here, '..'))
import chooser as C
import pins as PN
from upkg import Package, Reader, read_tags
from softpaths import softpaths
path, state = sys.argv[1:3]
p = Package(path); C.SP.extend(softpaths(p)); SET, BIND = {}, {}
for i, e in enumerate(p.exports):
    cn = p.class_name(e); sp = p.path_of(i + 1).split('.')
    if len(sp) < 2 or sp[-2] != state or not (cn.startswith('AnimGraphNode_') or cn.startswith('JWAN')):
        continue
    for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
        if t['name'] in ('Node', 'BlendNode') and t['type'][0] == 'StructProperty':
            try:
                SET[i + 1] = C.V(p, t)
            except Exception as x:
                SET[i + 1] = {'err': str(x)}
        if t['name'] == 'PropertyBindings' or t['name'] == 'Binding':
            try:
                BIND[i + 1] = json.dumps(C.V(p, t), default=str)[:300]
            except Exception:
                pass
import re
BINDS = {}                      # (a bound pin's path is kept as strings: "ExplicitTime", "PistolAimSweepTime")
for i, e in enumerate(p.exports):
    sp = p.path_of(i + 1).split('.')
    if p.class_name(e).startswith('AnimGraphNodeBinding') and len(sp) > 2 and sp[-3] == state:
        b = p.d[e['offset']:e['offset'] + e['size']]; out = []
        for m in re.finditer(rb'[A-Za-z_][A-Za-z0-9_ .:()\-]{2,60}(?=\x00)', b):
            q = m.group().decode()
            if q not in out and int.from_bytes(b[max(0, m.start() - 4):m.start()], 'little') == len(q) + 1:
                out.append(q)
        BINDS[sp[-2]] = [x for x in out if re.sub('[^A-Za-z]', '', x)]
_, N = PN.graph(path, state + '.'); own = {}
for k, n in N.items():
    if n['path'].split('.')[-2] == state:
        own[k] = n
byid = {pn['id']: (k, pn['name']) for k, n in own.items() for pn in n['pins']}


def src(k, name):
    for pn in own[k]['pins']:
        if pn['name'] == name and pn['dir'] == 'in':
            for node, g in pn['links']:
                if node in own or node - 1 in own:
                    return node if node in own else node - 1
    return None


def val(k, name):
    for pn in own[k]['pins']:
        if pn['name'] == name:
            return pn['default'] or pn['dobj'] or ''
    return ''


def alpha(s):
    if not isinstance(s, dict):
        return ''
    a = s.get('AlphaCurveName') if 'Curve' in str(s.get('AlphaInputType', '')) else ('=%s' % s['Alpha'] if 'Alpha' in s else 'in')
    c = s.get('AlphaScaleBiasClamp') or {}; r = {k.replace('Interp', 'I'): v for k, v in c.items() if v not in (None, False)} if isinstance(c, dict) else c
    return '%s %s' % (a, json.dumps(r, default=str) if r else '')


seen = {}


def show(k, d=0):
    if k is None:
        return
    n = own[k]; s = SET.get(k, {}); cl = n['class'].replace('AnimGraphNode_', ''); nm = n['path'].split('.')[-1].replace('AnimGraphNode_', ''); pad = '  ' * d
    if k in seen:
        print(pad + '(%s again)' % nm); return
    seen[k] = 1; s = s if isinstance(s, dict) else {}
    keep = {a: b for a, b in s.items() if a in ('ExplicitTime', 'ExplicitFrame', 'bUseExplicitFrame', 'Sequence', 'PlayRate', 'bNormalizeAlpha', 'SlotName', 'CurveMap', 'CurveValues', 'CurveNames', 'BlendTime', 'AlphaCurveName', 'BoneToModify', 'Rotation', 'Translation', 'RotationMode', 'RotationSpace', 'TranslationMode', 'TranslationSpace') and not (a == 'AlphaCurveName' and 'TwoWay' in cl)}
    al = alpha(s) if ('TwoWay' in cl or 'Additive' in cl or 'ModifyBone' in cl) else ''
    f = val(k, 'ExplicitFrame'); t_ = val(k, 'ExplicitTime'); b = BINDS.get(n['path'].split('.')[-1], [])
    print('%s%s %s%s%s%s' % (pad, nm, ('[%s] ' % al) if al else '', json.dumps(keep, default=str) if keep else '', (' pin frame %s time %s' % (f, t_)) if f or t_ else '', ' <= ' + ' | '.join(b[:8]) if b else ''))
    for pn in n['pins']:
        if pn['dir'] == 'in' and pn['links'] and not pn['hidden']:
            t = src(k, pn['name'])
            if t is not None:
                print(pad + ' .' + pn['name'] + ':'); show(t, d + 1)


root = [k for k, n in own.items() if 'StateResult' in n['class'] or n['class'].endswith('AnimGraphNode_Root')] or [k for k, n in own.items() if 'Root' in n['path'].split('.')[-1]]
for r in root:
    show(r)

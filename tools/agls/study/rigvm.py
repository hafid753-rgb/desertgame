"""AGLS study tool: a Control Rig asset's RigVM model graph (unit nodes and
their struct, pins with defaults, links), from the uncooked asset's RigVM*
objects. Usage: python3 rigvm.py <ControlRig.uasset>"""
import os, sys, json
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths

p = Package(sys.argv[1]); C.SP.extend(softpaths(p))
props = {}
for i, e in enumerate(p.exports):
    cn = p.class_name(e)
    if not cn.startswith('RigVM'):
        continue
    if cn == 'RigVMLink':      # custom serialization: two FStrings (source, target pin paths)
        import re
        b = p.d[e['offset']:e['offset'] + e['size']]
        ps = [x.decode() for x in re.findall(rb'[\x20-\x7e]{3,}', b)]
        props[i + 1] = (cn, p.path_of(i + 1), {'SourcePinPath': ps[0] if ps else '?', 'TargetPinPath': ps[1] if len(ps) > 1 else '?'})
        continue
    try:
        tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
        props[i + 1] = (cn, p.path_of(i + 1), {t['name']: C.V(p, t) for t in tags})
    except Exception as ex:
        props[i + 1] = (cn, p.path_of(i + 1), {'err': str(ex)})
show = sys.argv[2] if len(sys.argv) > 2 else ''
for k, (cn, path, d) in props.items():
    if cn in ('RigVMUnitNode', 'RigVMVariableNode', 'RigVMDispatchNode'):
        print('## %s %s %s' % (cn, path.split('.')[-1], json.dumps({x: d[x] for x in d if x in ('ScriptStructPath', 'MethodName', 'VariableName', 'FactoryName', 'TemplateNotation', 'NodeTitle')}, default=str)[:300]))
        for k2, (cn2, path2, d2) in props.items():
            if cn2 == 'RigVMPin' and path2.startswith(path + '.'):
                dv = d2.get('DefaultValue', '')
                lvl = path2.count('.') - path.count('.')
                print('    ' + '  ' * (lvl - 1) + 'pin %-28s %-6s %s' % (path2.split('.')[-1], str(d2.get('Direction', '')).replace('ERigVMPinDirection::', ''), str(dv)[:160]))
    elif cn == 'RigVMLink':
        print('-- link', d.get('SourcePinPath', '?'), '->', d.get('TargetPinPath', '?'))

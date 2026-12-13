"""AGLS study tool: a Control Rig asset dumped per RigVM graph (function library graphs and the main model): every node with all its pins (nested sub-pins) and defaults, and the graph links. Usage: python3 rigdump.py <ControlRig.uasset>"""
import sys,json,re
import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__))); sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p=Package(sys.argv[1]); C.SP.extend(softpaths(p))
props={}
for i,e in enumerate(p.exports):
    cn=p.class_name(e)
    if not cn.startswith('RigVM'): continue
    path=p.path_of(i+1)
    if cn=='RigVMLink':
        b=p.d[e['offset']:e['offset']+e['size']]
        ps=[x.decode() for x in re.findall(rb'[\x20-\x7e]{3,}',b)]
        props[i+1]=(cn,path,{'S':ps[0] if ps else '?','T':ps[1] if len(ps)>1 else '?'}); continue
    try:
        tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
        props[i+1]=(cn,path,{t['name']:C.V(p,t) for t in tags})
    except Exception as ex: props[i+1]=(cn,path,{'err':str(ex)})
graphs=sorted({path for cn,path,d in props.values() if cn=='RigVMGraph'})
for g in graphs:
    print('\n######## GRAPH', g)
    for k,(cn,path,d) in props.items():
        par=path.rsplit('.',1)[0]
        if par!=g or cn in('RigVMPin','RigVMLink','RigVMGraph') or 'Comment' in cn: continue
        extra={x:d[x] for x in d if x in('VariableName','TemplateNotation','NodeTitle','ScriptStructPath')}
        print('## %s %s %s'%(cn.replace('RigVM',''),path.split('.')[-1],json.dumps(extra,default=str)[:200]))
        for k2,(cn2,p2,d2) in props.items():
            if cn2=='RigVMPin' and p2.startswith(path+'.'):
                lvl=p2.count('.')-path.count('.')
                dv=str(d2.get('DefaultValue',''))
                if lvl>3 and not dv: continue
                print('    '+'  '*(lvl-1)+'%s %s = %s'%(p2.split('.')[-1],str(d2.get('Direction','')).replace('ERigVMPinDirection::','')[:3],dv[:150]))
    for k,(cn,path,d) in props.items():
        if cn=='RigVMLink' and path.rsplit('.',1)[0]==g:
            print('-- %s -> %s'%(d['S'],d['T']))

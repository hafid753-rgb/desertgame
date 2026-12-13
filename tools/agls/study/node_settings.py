import sys, json
sys.path.insert(0,'/home/claude/desertgame/tools/agls/study'); sys.path.insert(0,'/home/claude/desertgame/tools/agls')
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p=Package(sys.argv[1]); C.SP.extend(softpaths(p))
for i,e in enumerate(p.exports):
    cn=p.class_name(e); path=p.path_of(i+1)
    sp=path.split('.')
    if len(sp)<2 or not sp[-2]==sys.argv[2] or not cn.startswith('AnimGraphNode_'): continue
    tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
    for t in tags:
        if t['type'][0]=='StructProperty' and t['name'] not in ('NodeGuid',):
            print(path.split('.')[-1][14:], t['name'], json.dumps(C.V(p,t),default=str)[:260]); break

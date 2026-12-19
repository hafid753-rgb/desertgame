"""AGLS study tool: every AnimGraphNode_Slot of an AnimBP with its SlotName.
Usage: python3 slots.py <AnimBP.uasset>"""
import sys, json
sys.path.insert(0,'/home/claude/desertgame/tools/agls/study'); sys.path.insert(0,'/home/claude/desertgame/tools/agls')
import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p=Package(sys.argv[1]); C.SP.extend(softpaths(p))
for i,e in enumerate(p.exports):
    cn=p.class_name(e)
    if cn!='AnimGraphNode_Slot': continue
    path=p.path_of(i+1)
    tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
    for t in tags:
        if t['type'][0]=='StructProperty' and t['name']=='Node':
            print(path.split('AGLS_PlayerAnimBP')[-1], json.dumps(C.V(p,t),default=str)[:200])

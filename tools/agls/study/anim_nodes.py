"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys, json
 import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p=Package(sys.argv[1]); C.SP.extend(softpaths(p))
want=sys.argv[2:]
for e in p.exports:
    cn=p.class_name(e)
    if not cn.startswith('AnimGraphNode_'): continue
    if want and not any(w in cn for w in want): continue
    try: tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
    except Exception as ex: print(cn,'ERR',ex); continue
    d={t['name']:C.V(p,t) for t in tags if t['name'] in('Node','NodeComment')}
    print('##',cn,e['name'],json.dumps(d,default=str)[:2500])

"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys,json
 import chooser as C
from upkg import Package, Reader, read_tags
from softpaths import softpaths
p=Package(sys.argv[1]); C.SP.extend(softpaths(p))
for e in p.exports:
    if e['name'].startswith('Default__'):
        tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
        for t in tags:
            v=C.V(p,t)
            if t['name'].startswith('AnimBlueprintExtension') or t['name'] in ('__AnimBlueprintMutables',): continue
            s=json.dumps(v,default=str)
            print(t['name'],'=',s[:600])

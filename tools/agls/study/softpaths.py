"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys,struct
from upkg import Package
def softpaths(p):
    names=p.names; d=p.d
    def ok(o):
        if o<0 or o+20>len(d): return False
        a,an,b,bn,l=struct.unpack_from('<iiiii',d,o)
        return 0<=a<len(names) and (str(names[a]).startswith('/') or str(names[a])=='None') and 0<=b<len(names) and l==0
    for off in range(0,len(d)-20):
        if ok(off) and ok(off+20) and ok(off+40) and str(names[struct.unpack_from('<i',d,off)[0]]).startswith('/Game/'):
            while ok(off-20): off-=20
            out=[];o=off
            while ok(o):
                a,an,b,bn,l=struct.unpack_from('<iiiii',d,o); out.append(str(names[b])+('_%d'%(bn-1) if bn else '')); o+=20
            return out
    return []
if __name__=='__main__':
    p=Package(sys.argv[1]); sp=softpaths(p)
    for i,s in enumerate(sp): print(i,s)

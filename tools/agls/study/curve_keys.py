"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys,struct,math
for f in sys.argv[1:]:
    d=open(f,'rb').read(); print('##',f.split('/')[-1]); found=[]
    o=0
    while o<len(d)-31:
        n=struct.unpack_from('<i',d,o)[0]
        if 1<=n<=30 and o+4+27*n<=len(d):
            ok=True; ks=[]; prev=-1e9
            for k in range(n):
                b=o+4+27*k
                if d[b]>4 or d[b+1]>4 or d[b+2]>4: ok=False;break
                t,v=struct.unpack_from('<2f',d,b+3)
                if not(math.isfinite(t) and math.isfinite(v)) or t<prev or abs(t)>1e5 or abs(v)>1e6: ok=False;break
                prev=t; ks.append((round(t,3),round(v,2)))
            if ok and (n>1 or ks[0][0]!=0 or ks[0][1]!=0):
                found.append(ks); o+=4+27*n; continue
        o+=1
    for ks in found: print('  ',ks)

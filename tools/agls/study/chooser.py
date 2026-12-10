"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys, struct, json
from upkg import Package, Reader, read_tags
from softpaths import softpaths
SP=[]
def V(p,t,d=0):
    try: return V0(p,t,d)
    except Exception as ex: return '<err %s>'%ex
def V0(p, t, d=0):
    ty=t['type'][0]; s=t['start']; sub = t['type'][1][0][0] if t['type'][1] else ''
    if ty=='FloatProperty': return round(struct.unpack_from('<f',p.d,s)[0],4)
    if ty=='DoubleProperty': return round(struct.unpack_from('<d',p.d,s)[0],4)
    if ty=='IntProperty': return struct.unpack_from('<i',p.d,s)[0]
    if ty in('EnumProperty','NameProperty'): return p.fname(Reader(p.d,s))
    if ty=='ByteProperty': return p.fname(Reader(p.d,s)) if t['size']==8 else p.d[s]
    if ty=='BoolProperty': return bool(t['flags']&0x10)
    if ty=='StrProperty': return Reader(p.d,s).fstring()
    if ty=='SoftObjectProperty':
        i=struct.unpack_from('<i',p.d,s)[0]; return SP[i] if 0<=i<len(SP) else 'soft:%d'%i
    if ty=='UInt32Property': return struct.unpack_from('<I',p.d,s)[0]
    if ty=='ObjectProperty':
        i=struct.unpack_from('<i',p.d,s)[0]
        try: return 'obj:'+str(p.obj_name(i))
        except Exception: return 'obj#%d'%i
    if ty=='StructProperty': return S(p, sub, s, s+t['size'], d)
    if ty=='ArrayProperty':
        n=struct.unpack_from('<i',p.d,s)[0]; inner=t['type'][1][0][0]
        r=Reader(p.d,s+4); out=[]
        if inner=='StructProperty':
            isub=t['type'][1][0][1][0][0]
            for _ in range(n):
                if isub=='InstancedStruct':
                    v,end=INST(p,r.p,d); r.p=end; out.append(v)
                else:
                    tags=read_tags(p,r,s+t['size'],top=False)
                    out.append({u['name']:V(p,u,d+1) for u in tags})
            return out
        if inner=='BoolProperty': return list(p.d[s+4:s+4+n])
        if inner=='FloatProperty': return [round(x,3) for x in struct.unpack_from('<%df'%n,p.d,s+4)]
        if inner=='IntProperty': return list(struct.unpack_from('<%di'%n,p.d,s+4))
        if inner in('NameProperty','EnumProperty'): return [p.fname(r) for _ in range(n)]
        if inner=='ObjectProperty': return [p.obj_name(x) for x in struct.unpack_from('<%di'%n,p.d,s+4)]
        if inner=='ByteProperty': return list(p.d[s+4:s+4+n])
        return '<arr %s x%d>'%(inner,n)
    return '<%s>'%ty
def INST(p,pos,d):
    si,sz=struct.unpack_from('<ii',p.d,pos)
    if si==0: return None,pos+8
    tags=read_tags(p,Reader(p.d,pos+8),pos+8+sz,top=False)
    v={'_t':p.obj_name(si)}; v.update({u['name']:V(p,u,d+1) for u in tags}); return v,pos+8+sz
def S(p,sub,s,e,d):
    if sub=='InstancedStruct': return INST(p,s,d)[0]
    if sub in('Vector','Rotator'): return tuple(round(x,3) for x in struct.unpack_from('<3d',p.d,s))
    if sub=='Vector2D': return tuple(round(x,3) for x in struct.unpack_from('<2d',p.d,s))
    if sub=='FloatRange' or sub=='Int32Range': return '<range>'
    if sub=='GameplayTagContainer':
        n=struct.unpack_from('<i',p.d,s)[0]; r=Reader(p.d,s+4); return [p.fname(r) for _ in range(n)]
    if sub=='GameplayTag': return p.fname(Reader(p.d,s))
    try:
        tags=read_tags(p,Reader(p.d,s),e,top=False); return {u['name']:V(p,u,d+1) for u in tags}
    except Exception as ex: return '<%s err>'%sub
if __name__=="__main__":
    p=Package(sys.argv[1])
    SP.extend(softpaths(p))
    out={}
    for e in p.exports:
        tags=read_tags(p,Reader(p.d,e['offset']),e['offset']+e['size'])
        out[e['name']]={t['name']:V(p,t) for t in tags if t['name'] not in('EditorResultsColumnWidth',)}
    json.dump(out,open(sys.argv[2],'w'),indent=1,default=str)
    print('ok', len(out))
    
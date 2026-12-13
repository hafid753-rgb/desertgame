"""Dump tagged properties of a UE4-format (legacy) .uasset (montages: notify
times, play rates). Usage: python3 tools/agls/ue4tags.py <file.uasset>"""
import sys,struct; import os; sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from upkg import Package, Reader
def fn(p,d,o):
    i,n=struct.unpack_from('<ii',d,o); return p.names[i]+('' if n==0 else '_%d'%(n-1)), o+8
def tags(p,d,o,end):
    out=[]
    while o<end:
        name,o=fn(p,d,o)
        if name=='None': break
        typ,o=fn(p,d,o); size,aidx=struct.unpack_from('<ii',d,o); o+=8
        extra=None
        if typ=='StructProperty': extra,o=fn(p,d,o); o+=16
        elif typ=='BoolProperty': extra=d[o]; o+=1
        elif typ in('ByteProperty','EnumProperty','ArrayProperty','SetProperty'): extra,o=fn(p,d,o)
        elif typ=='MapProperty': o+=16
        hg=d[o]; o+=1
        if hg: o+=16
        out.append(dict(name=name,type=typ,extra=extra,size=size,start=o,index=aidx)); o+=size
    return out,o
def val(p,d,t):
    ty=t['type']; s=t['start']
    if ty=='FloatProperty': return round(struct.unpack_from('<f',d,s)[0],3)
    if ty=='StrProperty': return Reader(d,s).fstring()
    if ty=='IntProperty': return struct.unpack_from('<i',d,s)[0]
    if ty=='BoolProperty': return bool(t['extra'])
    if ty in('NameProperty','EnumProperty') or (ty=='ByteProperty' and t['size']==8): return fn(p,d,s)[0]
    if ty=='ObjectProperty':
        i=struct.unpack_from('<i',d,s)[0]
        try: return p.obj_name(i)
        except Exception: return i
    if ty=='StructProperty' and t['extra'] in ('Vector','Rotator'):
        f='<3d' if t['size']==24 else '<3f'
        return tuple(round(x,3) for x in struct.unpack_from(f,d,s))
    if ty=='StructProperty' and t['extra'] in ('Guid','LinearColor','Color','Quat','Vector2D','FrameNumber','DateTime','Timespan'):
        return t['extra']
    if ty=='StructProperty':
        sub,_=tags(p,d,s,s+t['size'])
        if not sub: return d[s:s+min(t['size'],16)].hex()
        return {x['name']:val(p,d,x) for x in sub}
    if ty=='ArrayProperty':
        n=struct.unpack_from('<i',d,s)[0]; o=s+4
        if t['extra']=='StructProperty':
            hdr,o2=fn(p,d,o); o=o2; _,o=fn(p,d,o); o+=8; _,o=fn(p,d,o); o+=16; o+=1
            res=[]
            for i in range(n):
                sub,o=tags(p,d,o,s+t['size']); res.append({x['name']:val(p,d,x) for x in sub})
            return res
        return f'[{n} x {t["extra"]}]'
    return f'<{ty} {t["size"]}>'
if __name__=='__main__':
    p=Package(sys.argv[1]); d=p.d
    for e in p.exports:
        cn=p.class_name(e)
        if cn in('MetaData','SceneThumbnailInfo'): continue
        tg,_=tags(p,d,e['offset'],e['offset']+e['size'])
        print('==',cn)
        for t in tg:
            if t['name'] in ('SlotAnimTracks',): 
                v=val(p,d,t); print(' ',t['name'],str(v)[:600]); continue
            print(' ',t['name'],str(val(p,d,t))[:900])

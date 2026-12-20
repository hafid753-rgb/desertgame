"""AGLS study tool (see docs/AGLS_GODOT_REWRITE_SPEC.md section 8)."""
import os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
import sys,struct
from upkg import Package
class D:
    def __init__(s,p,b,start): s.p=p; s.b=b; s.i=start; s.mem=0
    def u8(s): v=s.b[s.i]; s.i+=1; s.mem+=1; return v
    def i32(s): v=struct.unpack_from('<i',s.b,s.i)[0]; s.i+=4; s.mem+=4; return v
    def u32(s): v=struct.unpack_from('<I',s.b,s.i)[0]; s.i+=4; s.mem+=4; return v
    def f32(s): v=struct.unpack_from('<f',s.b,s.i)[0]; s.i+=4; s.mem+=4; return v
    def f64(s): v=struct.unpack_from('<d',s.b,s.i)[0]; s.i+=8; s.mem+=8; return v
    def name(s):
        a,n=struct.unpack_from('<ii',s.b,s.i); s.i+=8; s.mem+=12
        nm=str(s.p.names[a]) if 0<=a<len(s.p.names) else '?%d'%a
        return nm+('_%d'%(n-1) if n else '')
    def obj(s):
        x=s.i32(); s.mem+=4
        if x==0: return 'null'
        try: return s.p.obj_name(x)
        except: return 'obj%d'%x
    def field(s):
        m0=s.mem
        n=s.i32(); ns=[s.name() for _ in range(n)]; s.i32(); s.mem=m0+8; return '.'.join(ns)
    def str_(s):
        out=[]
        while s.b[s.i]!=0: out.append(chr(s.b[s.i])); s.i+=1; s.mem+=1
        s.i+=1; s.mem+=1; return '"'+''.join(out)+'"'
    def ustr(s):
        out=[]
        while struct.unpack_from('<H',s.b,s.i)[0]!=0: out.append(chr(struct.unpack_from('<H',s.b,s.i)[0])); s.i+=2; s.mem+=2
        s.i+=2; s.mem+=2; return '"'+''.join(out)+'"'
    def args(s):
        a=[]
        while s.b[s.i]!=0x16: a.append(s.e())
        s.i+=1; s.mem+=1; return a
    def e(s):
        op=s.u8()
        if op in(0x00,0x01,0x02,0x48,0x6C): return s.field()
        if op==0x04: return 'return '+s.e()
        if op==0x06: return 'goto %d'%s.u32()
        if op==0x07: t=s.u32(); return 'ifnot(%s) goto %d'%(s.e(),t)
        if op==0x09: s.i+=3; s.mem+=3; return 'assert(%s)'%s.e()
        if op in(0x0B,0x0C): return 'nop'
        if op==0x0F: f=s.field(); a=s.e(); return '%s = %s'%(a,s.e())
        if op==0x12 or op==0x19 or op==0x1A:
            o=s.e(); s.u32(); s.field(); return '%s->%s'%(o,s.e())
        if op==0x13: s.obj(); return 'metacast(%s)'%s.e()
        if op in(0x14,0x5F,0x60,0x43,0x44): a=s.e(); return '%s = %s'%(a,s.e())
        if op==0x15: return 'endparm'
        if op==0x17: return 'self'
        if op==0x18: s.u32(); return 'skip(%s)'%s.e()
        if op in(0x1B,0x45): n=s.name(); return '%s(%s)'%(n,', '.join(s.args()))
        if op in(0x1C,0x46,0x68): o=s.obj(); return '%s(%s)'%(o,', '.join(s.args()))
        if op==0x1D: return str(s.i32())
        if op==0x1E: return '%gf'%round(s.f32(),5)
        if op==0x37: return '%g'%round(s.f64(),5)
        if op==0x1F: return s.str_()
        if op==0x34: return s.ustr()
        if op==0x20: return 'obj:'+s.obj()
        if op==0x21: return "'"+s.name()+"'"
        if op==0x22: return 'Rot(%g,%g,%g)'%(s.f64(),s.f64(),s.f64())
        if op==0x23: return 'Vec(%g,%g,%g)'%(s.f64(),s.f64(),s.f64())
        if op==0x41: return 'Vec3f(%g,%g,%g)'%(s.f32(),s.f32(),s.f32())
        if op==0x24: return 'b%d'%s.u8()
        if op==0x25: return '0'
        if op==0x26: return '1'
        if op==0x27: return 'true'
        if op==0x28: return 'false'
        if op==0x29:
            t=s.u8()
            if t==0: return 'text""'
            if t==1: s.e();s.e();s.e(); return 'text'
            if t==2: s.e(); return 'text'
            if t==3: s.obj(); s.e(); return 'text'
            if t==4: s.e(); return 'text'
            return 'text?'
        if op==0x2A: return 'None'
        if op==0x2B: s.i+=8*10; s.mem+=80; return 'Transform(...)'
        if op==0x2C: return str(s.u8())
        if op==0x2D: return 'noiface'
        if op in(0x2E,0x52,0x54,0x55): o=s.obj(); return 'cast<%s>(%s)'%(o,s.e())
        if op==0x2F:
            st=s.obj(); s.i32(); a=[]
            while s.b[s.i]!=0x30: a.append(s.e())
            s.i+=1; s.mem+=1; return '%s{%s}'%(st,', '.join(a))
        if op==0x31:
            a=s.e(); v=[]
            while s.b[s.i]!=0x32: v.append(s.e())
            s.i+=1; s.mem+=1; return '%s=[%s]'%(a,', '.join(v))
        if op==0x33: return 'prop:'+s.field()
        if op in (0x39,0x3B):   # EX_SetSet / EX_SetMap: target, count, items, EX_EndSet / EX_EndMap
            a=s.e(); s.i32(); v=[]
            end=0x3A if op==0x39 else 0x3C
            while s.b[s.i]!=end: v.append(s.e())
            s.i+=1; s.mem+=1; return '%s=%s{%s}'%(a,'set' if op==0x39 else 'map',', '.join(v))
        if op==0x3D:            # EX_SetConst: inner prop, count, items, EX_EndSetConst
            s.field(); s.i32(); v=[]
            while s.b[s.i]!=0x3E: v.append(s.e())
            s.i+=1; s.mem+=1; return 'setconst{%s}'%', '.join(v)
        if op==0x3F:            # EX_MapConst: key prop, value prop, count, items, EX_EndMapConst
            s.field(); s.field(); s.i32(); v=[]
            while s.b[s.i]!=0x40: v.append(s.e())
            s.i+=1; s.mem+=1; return 'mapconst{%s}'%', '.join(v)
        if op==0x35: s.i+=8; s.mem+=8; return 'i64'
        if op==0x36: s.i+=8; s.mem+=8; return 'u64'
        if op==0x38: c=s.u8(); return 'cast%d(%s)'%(c,s.e())
        if op==0x42: f=s.field(); return '%s.%s'%(s.e(),f)
        if op==0x4C: return 'push %d'%s.u32()
        if op==0x4D: return 'pop'
        if op==0x4E: return 'cjump(%s)'%s.e()
        if op==0x4F: return 'popifnot(%s)'%s.e()
        if op==0x50: return 'bp'
        if op==0x51: return 'iface(%s)'%s.e()
        if op==0x53: return 'END'
        if op in(0x5A,0x5E): return 'trace'
        if op==0x5B: return 'skipoff %d'%s.u32()
        if op==0x65:
            s.field(); n=s.i32(); a=[]
            while s.b[s.i]!=0x66: a.append(s.e())
            s.i+=1; s.mem+=1; return '[%s]'%', '.join(a)
        if op==0x67: return 'soft(%s)'%s.e()
        if op==0x69:
            n=struct.unpack_from('<H',s.b,s.i)[0]; s.i+=2; s.mem+=2; s.u32(); idx=s.e(); cs=[]
            for _ in range(n):
                k=s.e(); s.u32(); v=s.e(); cs.append('%s:%s'%(k,v))
            d=s.e(); return 'switch(%s){%s; default:%s}'%(idx,', '.join(cs),d)
        if op==0x6B: a=s.e(); return '%s[%s]'%(a,s.e())
        if op==0x6D: return 'fieldpath:'+s.field()
        if op==0x61: n=s.name(); a=s.e(); return 'bind(%s,%s,%s)'%(n,a,s.e())
        if op in(0x5C,0x5D,0x62): a=s.e(); return 'mcd(%s,%s)'%(a,s.e()) if op!=0x5D else 'clear(%s)'%a
        if op==0x63: s.obj(); a=s.args(); return 'callmc(%s)'%a
        if op==0x64: f=s.field(); return 'persist %s=%s'%(f,s.e())
        if op==0x4B: return 'idelegate '+s.name()
        if op==0x11: return 'bitfield'
        raise Exception('op %02x at %d'%(op,s.i-1))
def script(p,fn):
    for ex in p.exports:
        if ex['name']==fn and p.class_name(ex)=='Function':
            b=p.d[ex['offset']:ex['offset']+ex['size']]
            # find bytecode: search for size fields: int32 BytecodeBufferSize, int32 SerializedScriptSize then script
            # several offsets can look like a header (a run of zeros before the
            # real one: 'mem 0, ser 65536'); take the last that fits
            found=None
            for st in range(0,len(b)-8):
                mem,ser=struct.unpack_from('<ii',b,st)
                if 0<ser and mem>0 and st+8+ser==len(b)-12 and b[st+8+ser-1]==0x53:
                    found=(st+8,st+8+ser)
            if found is None:
                for st in range(0,len(b)-8):
                    mem,ser=struct.unpack_from('<ii',b,st)
                    if 0<ser and st+8+ser==len(b)-12 and b[st+8+ser-1]==0x53:
                        found=(st+8,st+8+ser); break
            if found:
                yield b,found[0],found[1]
            return
def run(path,fn):
    p=Package(path)
    for b,s0,s1 in script(p,fn):
        d=D(p,b,s0); out=[]
        while d.i<s1:
            pos=d.i-s0; m=d.mem
            try: out.append('%5d m%5d  %s'%(pos,m,d.e()))
            except Exception as ex: out.append('ERR %s'%ex); break
        print('\n'.join(out))
if __name__=='__main__': run(sys.argv[1],sys.argv[2])

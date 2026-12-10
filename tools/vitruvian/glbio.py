import json,struct,numpy as np
CT={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1',5122:'<i2'}
NC={'SCALAR':1,'VEC2':2,'VEC3':3,'VEC4':4,'MAT4':16}
class GLB:
    def __init__(s,path):
        b=open(path,'rb').read(); n=struct.unpack('<I',b[12:16])[0]
        s.j=json.loads(b[20:20+n]); o=20+n
        ln=struct.unpack('<I',b[o:o+4])[0]; s.bin=bytearray(b[o+8:o+8+ln])
    def acc(s,i):
        a=s.j['accessors'][i]; bv=s.j['bufferViews'][a['bufferView']]
        o=bv.get('byteOffset',0)+a.get('byteOffset',0); nc=NC[a['type']]; dt=np.dtype(CT[a['componentType']])
        stride=bv.get('byteStride',0)
        if stride and stride!=nc*dt.itemsize:
            raw=np.frombuffer(bytes(s.bin[o:o+stride*a['count']]),dtype=np.uint8).reshape(a['count'],stride)[:,:nc*dt.itemsize]
            return np.frombuffer(raw.tobytes(),dtype=dt).reshape(a['count'],nc).astype(np.float64 if dt.kind=='f' else dt)
        return np.frombuffer(bytes(s.bin[o:o+a['count']*nc*dt.itemsize]),dtype=dt).reshape(a['count'],nc).copy()
    def put(s,i,arr):
        a=s.j['accessors'][i]; bv=s.j['bufferViews'][a['bufferView']]
        o=bv.get('byteOffset',0)+a.get('byteOffset',0); dt=np.dtype(CT[a['componentType']])
        assert not bv.get('byteStride') or bv['byteStride']==arr.shape[1]*dt.itemsize
        data=np.ascontiguousarray(arr.astype(dt)).tobytes(); s.bin[o:o+len(data)]=data
        if 'min' in a and dt.kind=='f':
            a['min']=arr.min(0).tolist(); a['max']=arr.max(0).tolist()
    def save(s,path):
        s.j['buffers'][0]['byteLength']=len(s.bin)
        js=json.dumps(s.j,separators=(',',':')).encode(); js+=b' '*((4-len(js)%4)%4)
        bn=bytes(s.bin)+b'\0'*((4-len(s.bin)%4)%4)
        out=struct.pack('<III',0x46546C67,2,12+8+len(js)+8+len(bn))+struct.pack('<I',len(js))+b'JSON'+js+struct.pack('<I',len(bn))+b'BIN\0'+bn
        open(path,'wb').write(out)

def _compact(s):
    """Drop accessors/buffer views nothing references (after deleting animations)."""
    j = s.j
    refs = []   # (container, key) pairs holding accessor indices
    for m in j.get('meshes', []):
        for p in m['primitives']:
            for k in p['attributes']:
                refs.append((p['attributes'], k))
            if 'indices' in p:
                refs.append((p, 'indices'))
            for t in p.get('targets', []):
                for k in t:
                    refs.append((t, k))
    for sk in j.get('skins', []):
        if 'inverseBindMatrices' in sk:
            refs.append((sk, 'inverseBindMatrices'))
    for an in j.get('animations', []):
        for sm in an['samplers']:
            refs += [(sm, 'input'), (sm, 'output')]
    used = sorted({c[k] for c, k in refs})
    amap = {old: new for new, old in enumerate(used)}
    accs = [j['accessors'][i] for i in used]
    used_bv = {a['bufferView'] for a in accs if 'bufferView' in a} | {im['bufferView'] for im in j.get('images', []) if 'bufferView' in im}
    bmap, bvs, nb = {}, [], bytearray()
    for i, bv in enumerate(j['bufferViews']):
        if i not in used_bv:
            continue
        o = bv.get('byteOffset', 0)
        data = s.bin[o:o + bv['byteLength']]
        while len(nb) % 4:
            nb.append(0)
        bv = dict(bv); bv['byteOffset'] = len(nb); nb += data
        bmap[i] = len(bvs); bvs.append(bv)
    for a in accs:
        if 'bufferView' in a:
            a['bufferView'] = bmap[a['bufferView']]
    for im in j.get('images', []):
        if 'bufferView' in im:
            im['bufferView'] = bmap[im['bufferView']]
    for c, k in refs:
        c[k] = amap[c[k]]
    j['accessors'], j['bufferViews'], s.bin = accs, bvs, nb

GLB.compact = _compact

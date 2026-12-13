"""AGLS study tool: EdGraph pins of a Blueprint/AnimBP package (UE 5.x layout).
Decodes each graph node's pins (name, direction, default value, links), so
anim graph wiring can be read: which variable feeds which node input.
Usage: python3 pins.py <asset.uasset> [path filter]"""
import os, sys, struct
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
from upkg import Package, Reader, read_tags


def fmt_arg(p, r):
    t = struct.unpack('<b', bytes([r.u8()]))[0]
    if t in (0, 1):
        r.p += 8; return None
    if t == 2:
        r.p += 4; return None
    if t == 3:
        r.p += 8; return None
    if t == 4:
        return ftext(p, r)
    if t == 5:
        r.p += 1; return None
    raise ValueError('format arg %d' % t)


def ftext(p, r):
    """FText (Text.cpp / TextHistory.cpp): flags, history type, history."""
    r.u32()
    ht = struct.unpack('<b', bytes([r.u8()]))[0]
    if ht == -1:
        return r.fstring() if r.u32() else ''
    if ht == 0:                                   # Base
        r.fstring(); r.fstring(); return r.fstring()
    if ht in (1, 3):                              # NamedFormat, ArgumentFormat
        src = ftext(p, r)
        for _ in range(r.i32()):
            r.fstring(); fmt_arg(p, r)
        return src
    if ht == 2:                                   # OrderedFormat
        src = ftext(p, r)
        for _ in range(r.i32()):
            fmt_arg(p, r)
        return src
    if ht == 11:                                  # StringTableEntry
        p.fname(r); return r.fstring()
    raise ValueError('FText history %d' % ht)


def pin_ref(p, r):
    null = r.u32()
    if null:
        return None
    node = r.i32(); g = r.guid()
    return node, g


def pin(p, r):
    owning = r.i32(); pid = r.guid()
    name = p.fname(r)
    friendly = ftext(p, r)
    src_index = r.i32()
    tip = r.fstring()
    direction = r.u8()
    cat = p.fname(r); sub = p.fname(r); subobj = r.i32()
    container = r.u8()
    if container == 3:      # map: FEdGraphTerminalType
        p.fname(r); p.fname(r); r.i32(); r.u32(); r.u32(); r.u32()
    r.u32(); r.u32()                               # bIsReference, bIsWeakPointer
    r.i32(); p.fname(r); r.guid()                  # PinSubCategoryMemberReference
    r.u32(); r.u32(); r.u32()                      # bIsConst, bIsUObjectWrapper, bSerializeAsSinglePrecisionFloat
    default = r.fstring(); auto = r.fstring(); dobj = r.i32(); dtext = ftext(p, r)
    links = [pin_ref(p, r) for _ in range(r.i32())]
    subpins = [pin_ref(p, r) for _ in range(r.i32())]
    parent = pin_ref(p, r); passthru = pin_ref(p, r)
    r.guid(); bits = r.u32()
    return {'id': pid, 'name': name, 'dir': 'out' if direction else 'in', 'cat': cat, 'default': default,
            'dobj': p.obj_name(dobj) if dobj else '', 'links': [l for l in links if l], 'hidden': bool(bits & 1)}


def node_pins(p, e):
    r = Reader(p.d, e['offset'])
    read_tags(p, r, e['offset'] + e['size'])
    r.u32()
    pins = []
    for _ in range(r.i32()):
        ref = pin_ref(p, r)
        if ref is None:
            continue
        pins.append(pin(p, r))
    return pins


def graph(path, filt=''):
    p = Package(path)
    nodes = {}
    for i, e in enumerate(p.exports):
        cn = p.class_name(e)
        if 'Binding' in cn or not (cn.startswith('AnimGraphNode_') or cn.startswith('K2Node') or cn.startswith('JWAN_')):
            continue
        full = p.path_of(i + 1)
        if filt and filt not in full:
            continue
        try:
            nodes[i + 1] = {'class': cn, 'path': full, 'pins': node_pins(p, e)}
        except Exception as ex:
            nodes[i + 1] = {'class': cn, 'path': full, 'pins': [], 'err': str(ex)}
    return p, nodes


if __name__ == '__main__':
    p, nodes = graph(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else '')
    byid = {}
    for k, n in nodes.items():
        for pn in n['pins']:
            byid[pn['id']] = (k, pn['name'])
    for k, n in nodes.items():
        print('##', n['path'].split('.')[-1], n['class'], n.get('err', ''))
        for pn in n['pins']:
            if pn['hidden']:
                continue
            ls = []
            for node, g in pn['links']:
                t = byid.get(g)
                ls.append('%s.%s' % (p.obj_name(node), t[1] if t else '?'))
            dv = pn['default'] or pn['dobj']
            print('   %-3s %-22s %s%s' % (pn['dir'], pn['name'], ('=' + dv + ' ') if dv else '', ('<- ' if pn['dir'] == 'in' else '-> ') + ', '.join(ls) if ls else ''))

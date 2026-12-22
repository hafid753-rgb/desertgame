"""Minimal reader for Unreal Engine 5.7 editor packages (.uasset).

Enough of the format to read AGLS's animations: the package summary, the
name / import / export maps, tagged properties (5.4+ complete type names)
and a few natively serialised structs. Written for this project.
"""
import struct


class Reader:
    def __init__(self, data, pos=0):
        self.d = data
        self.p = pos

    def u8(self):
        v = self.d[self.p]; self.p += 1; return v

    def i32(self):
        v = struct.unpack_from('<i', self.d, self.p)[0]; self.p += 4; return v

    def u32(self):
        v = struct.unpack_from('<I', self.d, self.p)[0]; self.p += 4; return v

    def i64(self):
        v = struct.unpack_from('<q', self.d, self.p)[0]; self.p += 8; return v

    def u16(self):
        v = struct.unpack_from('<H', self.d, self.p)[0]; self.p += 2; return v

    def f32(self):
        v = struct.unpack_from('<f', self.d, self.p)[0]; self.p += 4; return v

    def f64(self):
        v = struct.unpack_from('<d', self.d, self.p)[0]; self.p += 8; return v

    def raw(self, n):
        v = self.d[self.p:self.p + n]; self.p += n; return v

    def fstring(self):
        n = self.i32()
        if n == 0:
            return ''
        if n < 0:
            s = self.raw(-n * 2).decode('utf-16-le')
        else:
            s = self.raw(n).decode('latin-1')
        return s.rstrip('\x00')

    def guid(self):
        return self.raw(16)


class Package:
    def __init__(self, path):
        self.path = path
        self.d = open(path, 'rb').read()
        r = Reader(self.d)
        assert r.u32() == 0x9E2A83C1, 'not a package'
        self.legacy = r.i32()
        if self.legacy != -4:
            r.i32()
        self.ue4 = r.i32()
        self.ue5 = r.i32() if self.legacy <= -8 else 0
        r.i32()  # licensee
        if self.ue5 >= 1016:
            r.raw(20)
            self.total_header = r.i32()
        n = r.i32()
        self.custom = {}
        for _ in range(n):
            g = r.guid(); v = r.i32(); self.custom[g] = v
        if self.ue5 < 1016:
            self.total_header = r.i32()
        self.package_name = r.fstring()
        self.flags = r.u32()
        self.name_count = r.i32(); self.name_offset = r.i32()
        if self.ue5 >= 1008:
            r.i32(); r.i32()
        if not (self.flags & 0x80000000):
            r.fstring()  # localization id
        r.i32(); r.i32()  # gatherable text
        self.export_count = r.i32(); self.export_offset = r.i32()
        self.import_count = r.i32(); self.import_offset = r.i32()
        self._read_names()
        self._read_imports()
        self._read_exports()

    def _read_names(self):
        r = Reader(self.d, self.name_offset)
        self.names = []
        for _ in range(self.name_count):
            s = r.fstring()
            r.u16(); r.u16()
            self.names.append(s)

    def fname(self, r):
        i = r.i32(); num = r.i32()
        s = self.names[i] if 0 <= i < len(self.names) else f'<bad name {i}>'
        return s if num == 0 else f'{s}_{num - 1}'

    def _read_imports(self):
        r = Reader(self.d, self.import_offset)
        self.imports = []
        for _ in range(self.import_count):
            cpkg = self.fname(r); cname = self.fname(r); outer = r.i32(); name = self.fname(r)
            if self.ue4 >= 520:
                self.fname(r)
            if self.ue5 >= 1003:
                r.i32()
            self.imports.append({'class_package': cpkg, 'class': cname, 'outer': outer, 'name': name})
        self.import_entry_size = (r.p - self.import_offset) // max(1, self.import_count)

    def _read_exports(self):
        r = Reader(self.d, self.export_offset)
        self.exports = []
        for _ in range(self.export_count):
            e = {}
            e['class'] = r.i32(); e['super'] = r.i32(); e['template'] = r.i32(); e['outer'] = r.i32()
            e['name'] = self.fname(r); e['flags'] = r.u32()
            e['size'] = r.i64(); e['offset'] = r.i64()
            r.i32(); r.i32(); r.i32()
            if self.ue5 < 1005:
                r.guid()
            if self.ue5 >= 1006:
                r.i32()
            r.u32(); r.i32(); r.i32()
            if self.ue5 >= 1003:
                r.i32()
            r.i32(); r.i32(); r.i32(); r.i32(); r.i32()
            if self.ue5 >= 1010:
                e['script_start'] = r.i64(); e['script_end'] = r.i64()
            self.exports.append(e)

    def obj_name(self, idx):
        if idx == 0:
            return 'None'
        if idx < 0:
            return self.imports[-idx - 1]['name']
        return self.exports[idx - 1]['name']

    def class_name(self, e):
        return self.obj_name(e['class'])

    def path_of(self, idx):
        parts = []
        while idx != 0:
            if idx < 0:
                im = self.imports[-idx - 1]; parts.append(im['name']); idx = im['outer']
            else:
                ex = self.exports[idx - 1]; parts.append(ex['name']); idx = ex['outer']
        return '.'.join(reversed(parts))


# --- tagged properties (UE 5.4+: complete type names, flag byte) -----------------

F_ARRAY_INDEX = 0x01
F_GUID = 0x02
F_EXT = 0x04
F_NATIVE = 0x08
F_BOOL_TRUE = 0x10


def read_type(pkg, r):
    name = pkg.fname(r)
    n = r.i32()
    return (name, [read_type(pkg, r) for _ in range(n)])


def type_str(t):
    return t[0] + ('(' + ','.join(type_str(c) for c in t[1]) + ')' if t[1] else '')


def read_tag(pkg, r):
    name = pkg.fname(r)
    if name == 'None':
        return None
    t = read_type(pkg, r)
    size = r.i32()
    flags = r.u8()
    idx = r.i32() if flags & F_ARRAY_INDEX else 0
    if flags & F_GUID:
        r.guid()
    if flags & F_EXT:
        ext = r.u8()
        if ext & 0x02:
            r.u8()
            r.u32()
    return {'name': name, 'type': t, 'size': size, 'flags': flags, 'index': idx, 'start': r.p}


def read_tags(pkg, r, end=None, top=True):
    """Tags of one object or tagged struct (values skipped, positions kept).
    A top-level object stream starts with a serialization-control byte."""
    if top and pkg.ue5 >= 1011:
        ctl = r.u8()
        if ctl & 0x02:
            r.u8()
    tags = []
    while end is None or r.p < end:
        tag = read_tag(pkg, r)
        if tag is None:
            break
        r.p = tag['start'] + tag['size']
        tags.append(tag)
    return tags


# --- skeleton ----------------------------------------------------------------------

def read_skeleton(path):
    """Bone names, parent indices and the local reference pose (UE units: cm)."""
    p = Package(path)
    e = [e for e in p.exports if p.class_name(e) == 'Skeleton'][0]
    r = Reader(p.d, e['offset'])
    read_tags(p, r, e['offset'] + e['size'])
    if r.i32():
        r.guid()
    n = r.i32()
    bones = []
    for _ in range(n):
        name = p.fname(r)
        parent = r.i32()
        r.fstring()
        bones.append({'name': name, 'parent': parent})
    m = r.i32()
    assert m == n, (m, n)
    for b in bones:
        q = [r.f64() for _ in range(4)]
        t = [r.f64() for _ in range(3)]
        s = [r.f64() for _ in range(3)]
        b['rot'] = q; b['pos'] = t; b['scale'] = s
    return bones


# --- animation (AnimationSequencerDataModel: FK Control Rig channels) ---------------

def read_float_channel(d, pos):
    r = Reader(d, pos)
    r.u8(); r.u8()                       # pre/post infinity extrapolation
    es = r.i32(); n = r.i32()
    assert es == 4, es
    times = list(struct.unpack_from('<%di' % n, d, r.p)); r.p += 4 * n
    vs = r.i32(); m = r.i32()
    assert m == n and (m == 0 or vs >= 4), (vs, m, n)
    values = [struct.unpack_from('<f', d, r.p + k * vs)[0] for k in range(m)]
    r.p += vs * m
    default = r.f32()
    has_default = r.u32() != 0
    tick = (r.i32(), r.i32())
    return {'times': times, 'values': values, 'default': default if has_default else None, 'tick': tick}


def sample(ch, t_ticks, fallback):
    ts, vs = ch['times'], ch['values']
    if not ts:
        return ch['default'] if ch['default'] is not None else fallback
    if t_ticks <= ts[0]:
        return vs[0]
    if t_ticks >= ts[-1]:
        return vs[-1]
    lo, hi = 0, len(ts) - 1
    while hi - lo > 1:
        mid = (lo + hi) // 2
        if ts[mid] <= t_ticks:
            lo = mid
        else:
            hi = mid
    a = (t_ticks - ts[lo]) / max(1, ts[hi] - ts[lo])
    return vs[lo] + (vs[hi] - vs[lo]) * a


def euler_to_quat(roll, pitch, yaw):
    """UE FRotator(Pitch, Yaw, Roll) -> quaternion (x, y, z, w); degrees."""
    import math
    dr = math.pi / 360.0
    sp, cp = math.sin(pitch * dr), math.cos(pitch * dr)
    sy, cy = math.sin(yaw * dr), math.cos(yaw * dr)
    sr, cr = math.sin(roll * dr), math.cos(roll * dr)
    x = cr * sp * sy - sr * cp * cy
    y = -cr * sp * cy - sr * cp * sy
    z = cr * cp * sy - sr * sp * cy
    w = cr * cp * cy + sr * sp * sy
    return [x, y, z, w]


def read_clip(path):
    p = Package(path)
    seq = [e for e in p.exports if p.class_name(e) == 'AnimSequence'][0]
    r = Reader(p.d, seq['offset'])
    length = None
    for t in read_tags(p, r, seq['offset'] + seq['size']):
        if t['name'] == 'SequenceLength':
            length = struct.unpack_from('<f', p.d, t['start'])[0]
    sec = [e for e in p.exports if p.class_name(e) == 'MovieSceneControlRigParameterSection'][0]
    r = Reader(p.d, sec['offset'])
    tags = read_tags(p, r, sec['offset'] + sec['size'])
    arr = [t for t in tags if t['name'] == 'TransformParameterNamesAndCurves'][0]
    r = Reader(p.d, arr['start'])
    count = r.i32()
    bones = {}
    tick = None
    for _ in range(count):
        el = read_tags(p, r, None, top=False)
        ch = {'Translation': [None] * 3, 'Rotation': [None] * 3, 'Scale': [None] * 3}
        name = None
        for t in el:
            if t['name'] == 'ParameterName':
                name = p.fname(Reader(p.d, t['start']))
            elif t['name'] in ch:
                c = read_float_channel(p.d, t['start'])
                ch[t['name']][t['index']] = c
                if c['times']:
                    tick = c['tick']
        if name:
            bones[name.replace('_CONTROL', '')] = ch
    # anim curves (ALS layering, BasePose_*, Enable_*): the Control Rig's
    # scalar parameters "<curve>_CURVE_CONTROL"
    curves = {}
    sc = [t for t in tags if t['name'] == 'ScalarParameterNamesAndCurves']
    if sc:
        r = Reader(p.d, sc[0]['start'])
        for _ in range(r.i32()):
            el = read_tags(p, r, None, top=False)
            cname, ch = None, None
            for t in el:
                if t['name'] == 'ParameterName':
                    cname = p.fname(Reader(p.d, t['start']))
                elif t['name'] == 'ParameterCurve':
                    ch = read_float_channel(p.d, t['start'])
            if cname and ch and cname.endswith('_CURVE_CONTROL'):
                curves[cname[:-len('_CURVE_CONTROL')]] = ch
    return {'length': length, 'tick': tick, 'bones': bones, 'curves': curves, 'name': p.package_name.split('/')[-1],
            'edits': read_transform_curves(path, p)}


def _rich_at(keys, s):
    if s <= keys[0][0]:
        return keys[0][1]
    for (t0, v0), (t1, v1) in zip(keys, keys[1:]):
        if s <= t1:
            return v0 + (v1 - v0) * (s - t0) / max(t1 - t0, 1e-9)
    return keys[-1][1]


def _quat_mul(a, b):
    ax, ay, az, aw = a; bx, by, bz, bw = b
    return (aw * bx + ax * bw + ay * bz - az * by, aw * by - ax * bz + ay * bw + az * bx,
            aw * bz + ax * by - ay * bx + az * bw, aw * bw - ax * bx - ay * by - az * bz)


def _rich_curve(p, t):
    """[(time, value)] of a RichCurve property."""
    for k in read_tags(p, Reader(p.d, t['start']), t['start'] + t['size'], top=False):
        if k['name'] == 'Keys':
            n = struct.unpack_from('<i', p.d, k['start'])[0]
            return [struct.unpack_from('<2f', p.d, k['start'] + 4 + 27 * i + 3) for i in range(n)]
    return []


def read_montage_curves(p):
    """{name: [(seconds, value)]}: an AnimMontage's own float curves."""
    out = {}
    for e in p.exports:
        if p.class_name(e) != 'AnimMontage':
            continue
        for rc in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
            if rc['name'] != 'RawCurveData':
                continue
            for t in read_tags(p, Reader(p.d, rc['start']), rc['start'] + rc['size'], top=False):
                if t['name'] != 'FloatCurves':
                    continue
                r = Reader(p.d, t['start'])
                for _ in range(r.i32()):
                    name, keys = None, []
                    for c in read_tags(p, r, t['start'] + t['size'], top=False):
                        if c['name'] == 'CurveName':
                            name = p.fname(Reader(p.d, c['start']))
                        elif c['name'] == 'FloatCurve':
                            keys = _rich_curve(p, c)
                    if name:
                        out[name] = keys
    return out


def read_transform_curves(path, p=None):
    """The bone edits keyed on top of a clip in the animation editor (its
    additive layer tracks): AnimationSequencerDataModel.LegacyCurveData.
    TransformCurves. {bone: {'Translation' | 'Rotation' | 'Scale': [x, y, z]}},
    each axis [(seconds, value)] (cm; roll, pitch, yaw deg). They are not in
    the Control Rig channels read_clip() reads; UE adds them to the raw pose
    (FAnimationUtils / RetrieveAdditiveLayer: rotation multiplied, translation
    and scale added)."""
    p = p or Package(path)
    out = {}
    for e in p.exports:
        if p.class_name(e) != 'AnimationSequencerDataModel':
            continue
        end = e['offset'] + e['size']
        for lt in read_tags(p, Reader(p.d, e['offset']), end):
            if lt['name'] != 'LegacyCurveData':
                continue
            for t in read_tags(p, Reader(p.d, lt['start']), lt['start'] + lt['size'], top=False):
                if t['name'] != 'TransformCurves':
                    continue
                r = Reader(p.d, t['start'])
                for _ in range(r.i32()):
                    name, rec = None, {}
                    for c in read_tags(p, r, t['start'] + t['size'], top=False):
                        if c['name'] == 'CurveName':
                            name = p.fname(Reader(p.d, c['start']))
                        elif c['name'] in ('TranslationCurve', 'RotationCurve', 'ScaleCurve'):
                            ax = [[], [], []]
                            for f in read_tags(p, Reader(p.d, c['start']), c['start'] + c['size'], top=False):
                                if f['name'] == 'FloatCurves':
                                    ax[f['index']] = _rich_curve(p, f)
                            rec[c['name'][:-5]] = ax
                    if name:
                        out[name] = rec
    return out


def bake(clip, fps=30.0):
    """Per-frame local transforms (UE space, cm, quats) for every keyed bone."""
    tick = clip['tick'] or (fps, 1)
    tps = tick[0] / tick[1]
    n = int(round(clip['length'] * fps)) + 1
    out = {}
    bones = dict(clip['bones'])
    for name in clip.get('edits', {}):      # a bone keyed only as an edit (attach: rests on the root)
        bones.setdefault(name, {k: [{'times': [], 'values': [], 'default': None}] * 3
                                for k in ('Translation', 'Rotation', 'Scale')})
    for name, ch in bones.items():
        tr, rt, sc = [], [], []
        for f in range(n):
            tt = f / fps * tps
            t = [sample(ch['Translation'][i], tt, 0.0) for i in range(3)]
            e = [sample(ch['Rotation'][i], tt, 0.0) for i in range(3)]
            s = [sample(ch['Scale'][i], tt, 1.0) for i in range(3)]
            tr.append(t); rt.append(euler_to_quat(e[0], e[1], e[2])); sc.append(s)
        ed = clip.get('edits', {}).get(name)
        if ed:
            for f in range(n):
                for i in range(3):
                    if ed.get('Translation', [[]] * 3)[i]:
                        tr[f][i] += _rich_at(ed['Translation'][i], f / fps)
                e = [_rich_at(k, f / fps) if k else 0.0 for k in ed.get('Rotation', [[]] * 3)]
                if any(e):
                    rt[f] = _quat_mul(rt[f], euler_to_quat(*e))
        out[name] = {'t': tr, 'r': rt, 's': sc}
    return n, out


# --- skeletal mesh (editor LOD model: soft skin vertices + index buffer) -----------

SOFT_VERTEX = 136   # pos 12, tangents 12+12+16, uv 4x8, color 4, bones 12x2, weights 12x2


def read_skeletal_mesh(path):
    """LOD 0 of an editor SkeletalMesh: positions, normals, uvs, mask colours,
    triangles. Finds the soft-vertex array by structure (unit normals with
    a +-1 binormal sign) and the index buffer right after the sections."""
    import math
    p = Package(path)
    e = [e for e in p.exports if p.class_name(e) == 'SkeletalMesh'][0]
    d, o, end = p.d, e['offset'], e['offset'] + e['size']

    def ok(pos):
        x, y, z = struct.unpack_from('<3f', d, pos)
        if not all(abs(v) < 1000 for v in (x, y, z)):
            return False
        tz = struct.unpack_from('<4f', d, pos + 36)
        return abs(math.sqrt(tz[0] ** 2 + tz[1] ** 2 + tz[2] ** 2) - 1) < 0.02 and abs(abs(tz[3]) - 1) < 0.02

    found = None
    for pos in range(o, end - 8):
        n = struct.unpack_from('<i', d, pos)[0]
        if 3 <= n < 500000 and pos + 4 + n * SOFT_VERTEX <= end and ok(pos + 4) \
                and ok(pos + 4 + (n - 1) * SOFT_VERTEX) and ok(pos + 4 + (n // 2) * SOFT_VERTEX):
            found = (pos + 4, n)
            break
    assert found, 'no vertex array'
    v0, n = found
    verts = []
    for k in range(n):
        b = v0 + k * SOFT_VERTEX
        verts.append({'pos': struct.unpack_from('<3f', d, b), 'normal': struct.unpack_from('<3f', d, b + 36),
                      'uv': struct.unpack_from('<2f', d, b + 52), 'color': (d[b + 86], d[b + 85], d[b + 84], d[b + 87])})  # FColor is BGRA
    # the index buffer: a uint32 array (any alignment) after the vertices
    # whose values index exactly these vertices (max = n - 1)
    # (several arrays qualify, e.g. per-section maps: the full LOD buffer is
    # the largest one)
    idx = None
    pos = v0 + n * SOFT_VERTEX
    while pos < end - 8:
        c = struct.unpack_from('<i', d, pos)[0]
        if c >= 3 and c % 3 == 0 and pos + 4 + 4 * c <= end and (idx is None or c > len(idx)):
            head = struct.unpack_from('<%dI' % min(c, 48), d, pos + 4)
            if max(head) < n:
                vals = struct.unpack_from('<%dI' % c, d, pos + 4)
                if max(vals) == n - 1:
                    idx = vals
        pos += 1
    assert idx, 'no index buffer'
    return verts, idx

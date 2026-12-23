"""AGLS motion-matching data for the Godot rewrite (spec phase 1).

    python3 tools/agls/mm_data.py /path/to/AGLS [--no-glb] [--set=zombie]

--set=zombie: the same for AGLS's zombie (AGLS_Zombie_AnimBP: its own chooser,
databases and schemas) into game/art/third_party/agls/mm_zombie/.

Reads straight from AGLS (see docs/AGLS_GODOT_REWRITE_SPEC.md 4.6-4.7):
  chooser   Data/Chooser/AGLS_Player_PoseSearchDatabases (every nested table)
  databases every PoseSearchDatabase the chooser can return: schema, tags,
            biases, normalization set, animation entries
  schemas   their feature channels (trajectory samples + flags + weights,
            bone position / velocity / heading / pose, curve)
and writes, under game/art/third_party/agls/mm/ (gitignored, AGLS-derived):
  chooser.json, schemas.json, databases.json
  features.bin  float32 rows, already normalised and weighted, so that the
                cost of a row against a query built the same way is
                sum((q - row)^2) + biases
  index.json    per database: row range, per clip: rows, frames, length,
                loop, root deltas; per schema: the feature layout
  curves.json   per clip, per frame, anim curves with lower-case names
  agls_mmdb_<family>.glb (+ .import with the BoneMap): the clips, IK bones kept

Feature space: Godot body space of the clip's root at the sampled frame
(metres, -Z forward, +X right, +Y up). Velocities are m/s. Bone velocities
are character-space (root motion removed), as UE's default
bUseCharacterSpaceVelocities. Normalization: one deviation per sub-channel,
shared by channels in the same NormalizationGroup, computed over every
database of the same normalization set that uses the same schema.
"""
import glob, json, math, os, struct, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, 'study'))
from upkg import Package, Reader, read_tags, read_skeleton, read_clip, bake
import chooser as C
from softpaths import softpaths

ROOT = sys.argv[1]
NO_GLB = '--no-glb' in sys.argv
ZOMBIE = '--set=zombie' in sys.argv
CA = ROOT + '/Content/AdvancedLocomotionV4/CharacterAssets'
SK = CA + '/MannequinSkeleton/ALS_Mannequin_Skeleton.uasset'
CHOOSER = ROOT + '/Content/AdvancedLocomotionV4/Data/Chooser/AGLS_Player_PoseSearchDatabases.uasset'
PSDIR = ROOT + '/Content/AdvancedLocomotionV4/Data/PoseSearch/'
OUT = os.path.join(HERE, '../../game/art/third_party/agls/mm')
DBDIR = CA + '/MannequinSkeleton/MatchingData'
CLIPDIR = CA + '/AnimsMM'
if ZOMBIE:
    CHOOSER = ROOT + '/Content/AdvancedLocomotionV4/Data/Chooser/AGLS_ZombieAI_MovementDatabase.uasset'
    PSDIR = CA + '/Zombie_Character/PoseSearchData/'
    DBDIR = CA + '/Zombie_Character/PoseSearchData/Databases'
    CLIPDIR = CA + '/Zombie_Character'
    OUT += '_zombie'
FPS = 30.0          # UE PoseSearch schema default SampleRate
FD = 1.0 / 60.0     # finite difference for velocities (s)

ENUMS = {
    'AGLS_MovementDirectionState': ['F', 'B', 'LL', 'LR', 'RL', 'RR'],
    'CALS_Gait': ['Walking', 'Running', 'Sprinting'],
    'ALS_Gait': ['Walking', 'Running', 'Sprinting'],
    'CALS_Stance': ['Standing', 'Crouching'],
    'ALS_Stance': ['Standing', 'Crouching'],
    'CALS_MovementState': ['None', 'Grounded', 'InAir', 'Mantling', 'Ragdoll', 'Crawl', 'Prone'],
    'ALS_MovementState': ['None', 'Grounded', 'InAir', 'Mantling', 'Ragdoll', 'Crawl', 'Prone'],
    'AGLS_WalkingType': ['Default', 'RelaxedWalk', 'StealthWalk', 'InjuredWalk', 'SlowWalk', 'Other'],
    'AGLS_RunningType': ['Default', 'Jog', 'RelaxedRun', 'StealthRun', 'InjuredRun', 'SlowJog', 'Other'],
    'AGLS_SprintingType': ['Default', 'NormalRun', 'RelaxedSprint', 'FastSprint', 'InjuredSprint', 'SlowSprint', 'Other'],
    'AGLS_LOD_State': ['LOD0', 'LOD1', 'LOD2', 'LOD3'],
    'AGLS_CoveringDirection': ['Left', 'Right', 'AimingLeft', 'AimingRight', 'AimingForward', 'UnCovering'],
}


def decode(path):
    p = Package(path)
    C.SP[:] = softpaths(p)
    out = {}
    for e in p.exports:
        tags = read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size'])
        out[e['name']] = (p.class_name(e), {t['name']: C.V(p, t) for t in tags})
    return out


def strip(v):
    return v.replace('obj:', '') if isinstance(v, str) else v


# ---------------------------------------------------------------- chooser

def export_chooser():
    raw = decode(CHOOSER)
    tables = {}
    for name, (cls, t) in raw.items():
        if not isinstance(t.get('ResultsStructs'), list):
            continue
        cols = []
        for c in t.get('ColumnsStructs') or []:
            if not isinstance(c, dict) or c.get('bDisabled'):
                continue
            b = (c.get('InputValue') or {}).get('Binding') or {}
            col = {'kind': c['_t'], 'input': '.'.join(b.get('PropertyBindingChain') or []),
                   'enum': strip(b.get('Enum') or '')}
            labels = ENUMS.get(col['enum'], [])
            cells = []
            if c['_t'] == 'BoolColumn':
                for v in c['RowValuesWithAny']:
                    v = v.split('::')[-1]
                    cells.append(None if v == 'MatchAny' else v == 'MatchTrue')
            elif c['_t'] == 'EnumColumn':
                for r in c['RowValues']:
                    cmp = r['Comparison'].split('::')[-1]
                    val = r['ValueName'].split('::')[-1]
                    cells.append({'cmp': {'MatchEqual': 'eq', 'MatchNotEqual': 'ne', 'MatchAny': 'any'}.get(cmp, cmp),
                                  'value': labels.index(val) if val in labels else val})
            elif c['_t'] == 'MultiEnumColumn':
                cells = [r['Value'] for r in c['RowValues']]          # bitmask by enum index, 0 = any
            elif c['_t'] == 'FloatRangeColumn':
                cells = [{'min': None if r.get('bNoMin') else r.get('Min', 0.0),
                          'max': None if r.get('bNoMax') else r.get('Max', 0.0)} for r in c['RowValues']]
            else:
                raise SystemExit('unhandled chooser column ' + c['_t'])
            col['cells'] = cells
            cols.append(col)
        rows = []
        for r in t['ResultsStructs']:
            if r is None:
                rows.append(None)
            elif r['_t'] == 'NestedChooser':
                rows.append({'table': strip(r.get('Chooser'))})
            else:
                a = strip(r.get('Asset'))
                rows.append({'db': a} if a and a != 'None' else None)     # empty soft reference
        dis = t.get('DisabledRows') or []
        tables[name] = {'columns': cols, 'rows': rows,
                        'disabled': [bool(dis[i]) if i < len(dis) else False for i in range(len(rows))]}
    root = [n for n, (cls, _) in raw.items() if cls == 'ChooserTable'][0]
    return {'root': root, 'tables': tables, 'enums': ENUMS,
            'mode': 'AllResults: every non-disabled row whose cells all pass contributes its database'}


# ---------------------------------------------------------------- schemas

FLAG = {1: 'vel', 2: 'pos', 4: 'veldir', 8: 'facing', 16: 'velxy', 32: 'posxy', 64: 'veldirxy', 128: 'facingxy'}
STRIP_DIMS = {'None': 3, 'StripZ': 2, 'StripXY': 1}
# AGLS Blueprint feature channels (Data/PoseSearch/PSC_*): Position / Heading
# channels that implement BP_GetWorldPosition / BP_GetWorldRotation, so UE
# sets bUseBlueprintQueryOverride and builds their query from it. All three
# return the anim instance's InteractionTransform (TraversalInteractionInterface
# BPI_Get_InteractionTransform): its location, or its rotation. The database
# side is the plain channel on their bone ('attach').
BP_POSITION = ('PSC_Traversal_Pos_C', 'PSC_PredictableJumpPosition_C')
BP_HEADING = ('PSC_Traversal_Head_C',)


def export_schema(name):
    raw = decode(PSDIR + name + '.uasset')
    sub = []                      # sub-channels: {kind, ..., dims, weight, norm}
    pre = 'NormalizeWithCommonSchema'

    def add(**kw):
        sub.append(kw)
    for ename, (cls, d) in raw.items():
        query = ''
        if cls in BP_POSITION:
            cls, query = 'PoseSearchFeatureChannel_Position', 'interaction'
        elif cls in BP_HEADING:
            cls, query = 'PoseSearchFeatureChannel_Heading', 'interaction'
        if cls == 'PoseSearchSchema':
            pre = str(d.get('DataPreprocessor', 'EPoseSearchDataPreprocessor::NormalizeWithCommonSchema')).split('::')[-1]
        elif cls == 'PoseSearchFeatureChannel_Trajectory':
            cw = d.get('Weight', 1.0)
            for k, s in enumerate(d.get('Samples') or []):
                fl = s.get('Flags', 0); t = s.get('Offset', 0.0); w = cw * s.get('Weight', 1.0)
                for bit, fname in FLAG.items():
                    if fl & bit:
                        xy = fname.endswith('xy')
                        add(kind='traj_' + fname.replace('xy', ''), t=t, xy=xy, dims=2 if xy else 3, weight=w,
                            norm='traj%d_%s' % (k, fname))
        elif cls == 'PoseSearchFeatureChannel_Position':
            bone = d['Bone']['BoneName'] if isinstance(d.get('Bone'), dict) else d.get('Bone')
            org = (d.get('OriginBone') or {}).get('BoneName', 'root')
            # UE GetChannelCardinality: the stripped components are not stored
            st = str(d.get('ComponentStripping', 'None')).split('::')[-1]
            add(kind='bone_pos', bone=bone.lower(), origin=org.lower(), t=d.get('SampleTimeOffset', 0.0),
                strip=st, dims=STRIP_DIMS[st], query=query,
                weight=d.get('Weight', 1.0), norm=d.get('NormalizationGroup') or 'pos_' + ename,
                group=d.get('NormalizationGroup') or None)
        elif cls == 'PoseSearchFeatureChannel_Velocity':
            bone = d['Bone']['BoneName'] if isinstance(d.get('Bone'), dict) else d.get('Bone')
            org = (d.get('OriginBone') or {}).get('BoneName', 'root')
            st = str(d.get('ComponentStripping', 'None')).split('::')[-1]
            add(kind='bone_vel', bone=bone.lower(), origin=org.lower(), t=d.get('SampleTimeOffset', 0.0), strip=st,
                dims={'None': 3, 'StripZ': 2, 'StripXY': 1}[st], weight=d.get('Weight', 1.0),
                norm=d.get('NormalizationGroup') or 'vel_' + ename, group=d.get('NormalizationGroup') or None)
        elif cls == 'PoseSearchFeatureChannel_Heading':
            bone = d['Bone']['BoneName'] if isinstance(d.get('Bone'), dict) else d.get('Bone')
            st = str(d.get('ComponentStripping', 'None')).split('::')[-1]
            add(kind='heading', bone=bone.lower(), axis=str(d.get('HeadingAxis', 'X')).split('::')[-1],
                strip=st, dims=2 if st == 'StripZ' else 3, weight=d.get('Weight', 1.0), norm='heading_' + ename,
                query=query)
        elif cls == 'PoseSearchFeatureChannel_Pose':
            for k, sb in enumerate(d.get('SampledBones') or []):
                bone = sb['Reference']['BoneName'].lower(); fl = sb.get('Flags', 2); w = sb.get('Weight', 1.0)
                if fl & 2:
                    add(kind='bone_pos', bone=bone, origin='root', t=0.0, strip='None', dims=3, weight=w,
                        norm='pose%d_pos' % k)
                if fl & 1:
                    add(kind='bone_vel', bone=bone, origin='root', t=0.0, strip='None', dims=3, weight=w,
                        norm='pose%d_vel' % k)
                if fl & 4:
                    add(kind='bone_rot', bone=bone, dims=6, weight=w, norm='pose%d_rot' % k)
        elif cls == 'PoseSearchFeatureChannel_Curve':
            add(kind='curve', curve=d['CurveName'].lower(), dims=1, weight=d.get('Weight', 1.0),
                norm='curve_' + d['CurveName'].lower())
    off = 0
    for s in sub:
        s['offset'] = off; off += s['dims']
    return {'subchannels': sub, 'dims': off, 'sample_rate': FPS, 'preprocessor': pre}


# ---------------------------------------------------------------- databases

_ALL = {}
def all_files():
    if not _ALL:
        for p in glob.glob(CA + '/**/*.uasset', recursive=True):
            _ALL.setdefault(os.path.basename(p)[:-7], p)
    return _ALL


_IS_MONTAGE = {}
def is_montage(nm):
    if nm not in _IS_MONTAGE:
        p = all_files().get(nm)
        if p:
            pk = Package(p)
            _IS_MONTAGE[nm] = any(pk.class_name(e) == 'AnimMontage' for e in pk.exports)
        else:
            _IS_MONTAGE[nm] = False
    return _IS_MONTAGE[nm]


def find_dbs():
    return {os.path.basename(p)[:-7]: p for p in glob.glob(DBDIR + '/**/*.uasset', recursive=True)}


def export_db(path):
    raw = decode(path)
    for name, (cls, d) in raw.items():
        if cls != 'PoseSearchDatabase':
            continue
        entries = []
        # UE 5.4+ DatabaseAnimationAssets[].AnimAsset; older assets only keep
        # AnimationAssets[].Sequence (PSD_Crawl_Idle). Montages (MMAM_*) are
        # searched as the sequence their one segment plays (MM_*).
        for a in (d.get('DatabaseAnimationAssets') or d.get('AnimationAssets') or []):
            if not isinstance(a, dict):
                continue
            nm = strip(a.get('AnimAsset') or a.get('Sequence'))
            if isinstance(nm, str) and nm.startswith('MMAM_'):
                MONTAGES.setdefault(nm, None)
                nm = 'MM_' + nm[len('MMAM_'):]
            elif isinstance(nm, str) and is_montage(nm):
                # other montages (MM_MA_* in PSD_ClimbLedgeAction, MAM_* in
                # PSD_TraversalAction, *_Montage_* in PSD_MantleAction):
                # searched as the sequence their one segment plays
                MONTAGES.setdefault(nm, None)
                nm = montage_info(all_files()[nm])['sequence']
            # a PoseSearchBranchIn notify adds its own entry (BranchInId) next
            # to the plain one: one row set per clip
            if any(e['anim'] == nm for e in entries):
                continue
            entries.append({'anim': nm, 'enabled': a.get('bEnabled', True),
                            'disable_reselection': a.get('bDisableReselection', False),
                            'mirror': str(a.get('MirrorOption', 'UnmirroredOnly')).split('::')[-1]})
        return {'schema': strip(d.get('Schema')), 'tags': d.get('Tags') or [],
                'base_bias': d.get('BaseCostBias', 0.0), 'continuing_bias': d.get('ContinuingPoseCostBias', 0.0),
                'looping_bias': d.get('LoopingCostBias', 0.0), 'norm_set': strip(d.get('NormalizationSet') or ''),
                'entries': entries}


# ---------------------------------------------------------------- features

def qmat(q):
    x, y, z, w = q
    n = math.sqrt(x * x + y * y + z * z + w * w) or 1.0
    x, y, z, w = x / n, y / n, z / n, w / n
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def fk_all(bones, n, baked):
    """Component-space (R[n,3,3], t[n,3]) for every bone, UE cm."""
    keyed = {k.lower(): v for k, v in baked.items()}
    R = [None] * len(bones); T = [None] * len(bones)
    for i, b in enumerate(bones):
        k = keyed.get(b['name'].lower())
        if k:
            r = np.array([qmat(q) for q in k['r']]); t = np.array(k['t'], float)
        else:
            r = np.repeat(qmat(b['rot'])[None], n, 0); t = np.repeat(np.array(b['pos'], float)[None], n, 0)
        if b['parent'] >= 0:
            PR, PT = R[b['parent']], T[b['parent']]
            t = np.einsum('fij,fj->fi', PR, t) + PT
            r = np.einsum('fij,fjk->fik', PR, r)
        R[i] = r; T[i] = t
    return {b['name'].lower(): (R[i], T[i]) for i, b in enumerate(bones)}


def to_body(v):
    """UE root-local (cm; +Y fwd, +X right, Z up) -> Godot body (m; -Z fwd, +X right, Y up)."""
    v = np.asarray(v, float) * 0.01
    return np.stack([-v[..., 0], v[..., 2], -v[..., 1]], -1)


class Clip:
    """Root trajectory and bone transforms of one clip, sampled at any time
    (looping clips wrap with accumulated root motion; others extrapolate
    with the boundary velocity, as UE's sampler does)."""

    def __init__(self, bones, raw, loop):
        self.n, baked = bake(raw, FPS)
        self.loop = loop
        self.length = raw['length']
        self.T = fk_all(bones, self.n, baked)
        RR, RT = self.T['root']
        fwd = RR[:, :, 1]
        self.yaw = np.unwrap(np.arctan2(fwd[:, 0], fwd[:, 1]))     # 0 = +Y, + toward +X
        self.pos = RT.copy()
        self.curves = {}
        tick = raw['tick'] or (FPS, 1)
        from upkg import sample
        for k, ch in raw['curves'].items():
            tk = ch.get('tick') or tick      # per-channel tick rate (see to_gltf)
            self.curves[k.lower()] = np.array([sample(ch, f / FPS * tk[0] / tk[1], 0.0) for f in range(self.n)])

    def _at(self, arr, t):
        n = self.n; ft = t * FPS
        if self.loop and n > 1:
            per = n - 1; k = math.floor(ft / per); f2 = ft - k * per
            i = min(int(f2), per - 1); a = f2 - i
            return arr[i] * (1 - a) + arr[i + 1] * a + (arr[-1] - arr[0]) * k
        if ft <= 0:
            return arr[0] + ((arr[1] - arr[0]) if n > 1 else arr[0] * 0) * ft
        if ft >= n - 1:
            return arr[-1] + ((arr[-1] - arr[-2]) if n > 1 else arr[0] * 0) * (ft - (n - 1))
        i = int(ft); a = ft - i
        return arr[i] * (1 - a) + arr[i + 1] * a

    def _bone_at(self, bone, t):
        """Component-space position of a bone at time t (clamped / wrapped, no extrapolation)."""
        n = self.n; ft = t * FPS
        if self.loop and n > 1:
            per = n - 1; ft = ft - math.floor(ft / per) * per
        ft = min(max(ft, 0.0), n - 1)
        i = min(int(ft), n - 2) if n > 1 else 0; a = ft - i
        P = self.T[bone][1]
        return P[i] * (1 - a) + P[min(i + 1, n - 1)] * a, i if a < 0.5 else min(i + 1, n - 1)

    def root(self, t):
        return self._at(self.pos, t), self._at(self.yaw, t)

    def features(self, schema, f):
        t0 = f / FPS
        p0, y0 = self.root(t0)
        c, s = math.cos(y0), math.sin(y0)
        rinv = np.array([[c, -s, 0], [s, c, 0], [0, 0, 1]])     # component -> root(t0) local (UE)

        def loc(v):
            return rinv @ v
        out = np.zeros(schema['dims'], np.float32)
        for sc in schema['subchannels']:
            k = sc['kind']; o = sc['offset']
            if k.startswith('traj_'):
                t = t0 + sc['t']
                if k == 'traj_pos':
                    p, _ = self.root(t); v = to_body(loc(p - p0))
                elif k == 'traj_facing':
                    _, ya = self.root(t); a = ya - y0
                    v = to_body(np.array([math.sin(a), math.cos(a), 0.0]) * 100.0)
                else:
                    pa, _ = self.root(t + FD); pb, _ = self.root(t - FD)
                    v = to_body(loc((pa - pb) / (2 * FD)))
                    if k == 'traj_veldir':
                        h = v.copy()
                        if sc['xy']:
                            h[1] = 0.0
                        nrm = np.linalg.norm(h)
                        v = h / nrm if nrm > 1e-3 else h * 0.0
                out[o:o + sc['dims']] = [v[0], v[2]] if sc['xy'] else v
            elif k == 'bone_pos':
                t = t0 + sc['t']
                pb, _ = self._bone_at(sc['bone'], t)
                po = self._bone_at(sc['origin'], t)[0] if sc['origin'] != 'root' else self._at(self.pos, t)
                v = to_body(loc(pb - po))
                st = sc.get('strip', 'None')
                out[o:o + sc['dims']] = [v[0], v[2]] if st == 'StripZ' else ([v[1]] if st == 'StripXY' else v)
            elif k == 'bone_vel':
                t = t0 + sc['t']

                def rel(tt):
                    pr, yr = self.root(tt)
                    cc, ss = math.cos(yr), math.sin(yr)
                    rr = np.array([[cc, -ss, 0], [ss, cc, 0], [0, 0, 1]])
                    pb = self._bone_at(sc['bone'], tt)[0]
                    po = self._bone_at(sc['origin'], tt)[0] if sc['origin'] != 'root' else pr
                    return rr @ (pb - po)          # character space: root motion removed
                v = to_body((rel(t + FD) - rel(t - FD)) / (2 * FD))
                if sc['strip'] == 'StripZ':
                    out[o:o + 2] = [v[0], v[2]]
                elif sc['strip'] == 'StripXY':
                    out[o] = v[1]
                else:
                    out[o:o + 3] = v
            elif k == 'heading':
                fi = min(f, self.n - 1)
                ax = {'X': 0, 'Y': 1, 'Z': 2}[sc['axis']]
                h = loc(self.T[sc['bone']][0][fi][:, ax])
                if sc['strip'] == 'StripZ':
                    h = np.array([h[0], h[1], 0.0])
                v = to_body(h * 100.0)
                out[o:o + sc['dims']] = [v[0], v[2]] if sc['dims'] == 2 else v
            elif k == 'bone_rot':
                fi = min(f, self.n - 1)
                m = rinv @ self.T[sc['bone']][0][fi]
                ax = to_body(m[:, 0] * 100.0); ay = to_body(m[:, 1] * 100.0)
                out[o:o + 6] = np.concatenate([ax, ay])
            elif k == 'curve':
                cv = self.curves.get(sc['curve'])
                out[o] = cv[min(f, self.n - 1)] if cv is not None else 0.0
        return out

    def root_deltas(self):
        d = np.zeros((self.n, 3), np.float32)
        for f in range(1, self.n):
            y0 = self.yaw[f - 1]; c, s = math.cos(y0), math.sin(y0)
            dp = self.pos[f] - self.pos[f - 1]
            b = to_body(np.array([dp[0] * c - dp[1] * s, dp[0] * s + dp[1] * c, dp[2]]))
            d[f] = [b[0], b[2], self.yaw[f] - self.yaw[f - 1]]
        return d


def family_of(path):
    """The glb a clip goes into: AGLS's folder; all of the zombie's in one."""
    if ZOMBIE:
        return 'zombie'
    rel = os.path.relpath(path, CLIPDIR).split(os.sep)
    return rel[0].lower() if not rel[0].startswith('..') else 'other'


def asset_loop(path):
    """The sequence's own Loop flag."""
    p = Package(path)
    for e in p.exports:
        if p.class_name(e) == 'AnimSequence':
            for t in read_tags(p, Reader(p.d, e['offset']), e['offset'] + e['size']):
                if t['name'] == 'bLoop':
                    return bool(C.V(p, t))
    return False


def is_loop(name):
    if ZOMBIE:                    # its loops aren't told by their names (two of them, RunSlow F and
        return asset_loop(all_files()[name])      # WalkSlow FR, are not marked as looping in AGLS)
    n = name.lower()
    return '_loop' in n or 'circle_strafe' in n or n.endswith('_arc_f')


# ---------------------------------------------------------------- main

EXTRA_DBS = ['PSD_Dense_Rolls', 'PSD_ClimbLedgeAction', 'PSD_TraversalAction']
EXTRA_MONTAGES = ['MMAM_Neutral_Stand_Turn_%s' % a for a in ('045_L', '090_L', '135_L', '045_R', '090_R', '135_R')] \
    + ['MMAM_Neutral_Crouch_Turn_%s' % a for a in ('045_L', '090_L', '045_R', '090_R')] \
    + ['MMAM_Crawling_TurnInPlace_%s' % a for a in ('045_L', '090_L', '045_R', '090_R')]
EXTRA_CLIPS = []        # clips no database holds
if ZOMBIE:
    EXTRA_DBS, EXTRA_MONTAGES = [], []
    # what its AnimBP plays over the matching: attacks, screams, looking about,
    # hits, falls into the crawl, bumps; the posture sheet, look sweep, jiggle
    EXTRA_CLIPS = sorted(os.path.basename(p)[:-7] for pat in (
        'Animations/Actions/Attacks/Z_Att*', 'Animations/Actions/Scream/Z_*', 'Animations/Actions/GetUp/Z_Crawl_To_N', 'Animations/Looking/Z_Looking*',
        'Animations/HitReaction/Z_*', 'Animations/HitReaction/Large/Z_*', 'Animations/HitReaction/Small/Z-Hit_Reaction_[BFN]*', 'AnimsMM/BumpReaction/MM_*',
        'Animations/Addtive/LookingSweep/Z_SpineLooking_Sweep', 'Animations/Addtive/StancePoses/Z_PosturesVariations_Poses', 'Animations/BasePoses/Z_N_Pose', 'AnimsMM/Idles/*RandomJiggle*')
        for p in glob.glob(CLIPDIR + '/' + pat + '.uasset'))
MONTAGES = {}      # montage name -> its windows (montage_info), filled by export_db


def montage_info(path):
    """An AnimMontage's sequence, length and notify windows (seconds):
    PoseSearchBranchIn, MotionWarping (+ its RootMotionModifier settings),
    BP_NotifyState_MontageBlendOut (+ BlendOutTime)."""
    raw = decode(path)
    out = {'windows': {}}
    for name, (cls, d) in raw.items():
        if cls == 'AnimMontage':
            seg = d['SlotAnimTracks'][0]['AnimTrack']['AnimSegments'][0]
            out['sequence'] = strip(seg['AnimReference'])
            out['length'] = float(seg.get('CachedPlayLength') or
                                  (float(seg.get('AnimEndTime', 0.0)) - float(seg.get('AnimStartTime', 0.0))))
            out['slot'] = d['SlotAnimTracks'][0]['SlotName']
            # FAlphaBlend defaults: 0.25 s, Linear
            for key, field in (('blend_in', 'BlendIn'), ('blend_out', 'BlendOut')):
                b = d.get(field) or {}
                out[key] = [float(b.get('BlendTime', 0.25)), str(b.get('BlendOption', 'Linear')).split('::')[-1]]
            for n in d.get('Notifies', []):
                cls_n = strip(str(n.get('NotifyStateClass') or n.get('Notify') or ''))
                end = float(n.get('EndLink', {}).get('LinkValue', 0.0))
                dur = float(n.get('Duration', 0.0))
                out['windows'][cls_n.rsplit('_', 1)[0]] = [end - dur, end]
    for name, (cls, d) in raw.items():
        if cls == 'BP_NotifyState_MontageBlendOut_C':
            out['blend_out_time'] = float(d.get('BlendOutTime', 0.25))
            # E_TraversalBlendOutCondition: Force Blend Out, With Movement
            # Input, If Falling, With Not Movement Input, With Acceleration,
            # With Input Axis (NewEnumerator0..5)
            out['blend_out_condition'] = int(str(d.get('BlendOutCondition', 'NewEnumerator0')).split('NewEnumerator')[-1] or 0)
        if cls == 'AnimNotifyState_PoseSearchBranchIn':
            out['branch_db'] = strip(d.get('Database'))
        if cls.startswith('RootMotionModifier'):
            out['warp'] = {'modifier': cls, 'target': d.get('WarpTargetName'),
                'translation': d.get('bWarpTranslation', True), 'rotation': d.get('bWarpRotation', True)}
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    ch = export_chooser()
    json.dump(ch, open(OUT + '/chooser.json', 'w'), indent=1)
    # + databases searched outside the locomotion chooser, through a
    # montage's branch-in (AnimNotifyState_PoseSearchBranchIn): PSD_Dense_Rolls
    # (TryPlayRollMontage's MotionMatch), PSD_ClimbLedgeAction (the ledge
    # grabs, TryActivateTraversalAction) and PSD_TraversalAction (the climb up
    # from a hang, MantleStart -> MAM_Neutral_Mantle_2m)
    dbnames = sorted({r['db'] for t in ch['tables'].values() for r in t['rows'] if r and 'db' in r} | set(EXTRA_DBS))
    allp = find_dbs()
    dbs = {n: export_db(allp[n]) for n in dbnames}
    json.dump(dbs, open(OUT + '/databases.json', 'w'), indent=1)
    for m in EXTRA_MONTAGES:
        MONTAGES.setdefault(m, None)
    mfiles = all_files()
    json.dump({m: montage_info(mfiles[m]) for m in sorted(MONTAGES) if m in mfiles},
              open(OUT + '/montages.json', 'w'), indent=1)
    schemas = {s: export_schema(s) for s in sorted({d['schema'] for d in dbs.values()})}
    json.dump(schemas, open(OUT + '/schemas.json', 'w'), indent=1)
    print(len(ch['tables']), 'tables', len(dbs), 'databases', len(schemas), 'schemas')

    files = {}
    for p in glob.glob(CA + '/**/*.uasset', recursive=True):
        files.setdefault(os.path.basename(p)[:-7], p)
    # + montages played outside the databases: the aimed turns in place
    # (AGLS_PlayerAnimBP.TurnInPlaceWhenAiming -> ALS_TurnsInPlaceData)
    for m in EXTRA_MONTAGES:
        MONTAGES.setdefault(m, None)
    names = sorted({e['anim'] for d in dbs.values() for e in d['entries'] if e['enabled']}
                   | {montage_info(files[m])['sequence'] for m in EXTRA_MONTAGES if m in files} | set(EXTRA_CLIPS))   # (not always the montage's name: MMAM_.._045_R plays MM_.._045_R_Smooth)
    bones = read_skeleton(SK)
    clips, curves, bad = {}, {}, []
    for nm in names:
        try:
            clips[nm] = Clip(bones, read_clip(files[nm]), is_loop(nm))
        except Exception as ex:
            bad.append((nm, type(ex).__name__))
    print(len(clips), 'clips', 'unreadable:', bad)

    # rows per (database, clip)
    rows, meta = [], {}
    raw_by_key = {}
    r0 = 0
    for dn in dbnames:
        d = dbs[dn]; sch = schemas[d['schema']]
        ent = []
        for e in d['entries']:
            c = clips.get(e['anim'])
            if not e['enabled'] or c is None:
                continue
            F = np.stack([c.features(sch, f) for f in range(c.n)])
            raw_by_key[(dn, e['anim'])] = F
            ent.append({'anim': e['anim'], 'frames': c.n, 'disable_reselection': e['disable_reselection']})
        meta[dn] = ent

    # deviations as UE's NormalizationSet: every database of a set is
    # normalized together, channel by channel, across schemas — two channels
    # share a deviation when CanBeNormalizedWith holds: same class and
    # cardinality and the same NormalizationGroup, or else the same settings
    # (bone, origin, sample time, stripping/flags; weight excluded).
    def norm_key(ns, sc):
        cls = {'traj_pos': 'Position', 'bone_pos': 'Position', 'traj_vel': 'Velocity', 'bone_vel': 'Velocity',
               'traj_veldir': 'VelocityDir', 'traj_facing': 'Heading', 'heading': 'Heading',
               'bone_rot': 'PoseRot', 'curve': 'Curve'}[sc['kind']]
        if sc.get('group'):
            return (ns, cls, sc['dims'], 'group', sc['group'])
        return (ns, cls, sc['dims'], sc['kind'].startswith('traj_'), sc.get('bone', 'root'), sc.get('origin', 'root'),
                round(float(sc.get('t', 0.0)), 4), sc.get('strip', ''), sc.get('xy', ''), sc.get('axis', ''), sc.get('curve', ''))
    # A database without a NormalizationSet is normalized with itself only;
    # a schema whose DataPreprocessor is None is not normalized at all
    # (UE: deviations of 1, the weights alone).
    def nset(dn):
        return dbs[dn]['norm_set'] or '#' + dn
    cols = {}            # key -> list of column blocks (n x dims)
    for dn in dbnames:
        d = dbs[dn]; sch = schemas[d['schema']]
        if not meta[dn] or sch.get('preprocessor') == 'None':
            continue
        F = np.concatenate([raw_by_key[(dn, e['anim'])] for e in meta[dn]])
        for sc in sch['subchannels']:
            cols.setdefault(norm_key(nset(dn), sc), []).append(F[:, sc['offset']:sc['offset'] + sc['dims']])
    keydev = {}
    for k, blocks in cols.items():
        A = np.concatenate(blocks)
        v = float(np.sqrt(np.mean(np.var(A, axis=0))))
        keydev[k] = v if v >= 1e-4 else 1.0
    dev = {}
    for dn in dbnames:
        d = dbs[dn]; sch = schemas[d['schema']]
        dv = dev.setdefault('%s|%s' % (nset(dn), d['schema']), {})
        for sc in sch['subchannels']:
            dv[sc['norm']] = 1.0 if sch.get('preprocessor') == 'None' else keydev.get(norm_key(nset(dn), sc), 1.0)

    # normalised + weighted rows
    index = {'fps': FPS, 'dbs': {}, 'clips': {}, 'deviations': dev}
    for dn in dbnames:
        d = dbs[dn]; sch = schemas[d['schema']]; dv = dev.get('%s|%s' % (nset(dn), d['schema']), {})
        scale = np.ones(sch['dims'], np.float32)
        for sc in sch['subchannels']:
            scale[sc['offset']:sc['offset'] + sc['dims']] = math.sqrt(max(sc['weight'], 0.0)) / dv.get(sc['norm'], 1.0)
        ents = []
        start = r0
        for e in meta[dn]:
            F = raw_by_key[(dn, e['anim'])] * scale
            rows.append(F.astype(np.float32))
            ents.append(dict(e, row=r0))
            r0 += F.shape[0]
        index['dbs'][dn] = {'row': start, 'rows': r0 - start, 'dims': sch['dims'], 'schema': d['schema'],
                            'scale': [round(float(x), 6) for x in scale], 'entries': ents}
    for nm, c in clips.items():
        index['clips'][nm] = {'frames': c.n, 'length': c.length, 'loop': c.loop,
                              'root': [round(float(x), 5) for x in c.root_deltas().reshape(-1)]}
        curves[nm] = {k: [round(float(x), 4) for x in v] for k, v in c.curves.items()}
    # rows have different widths per schema: each database's block is stored
    # contiguously in `dbnames` order (the order rows were appended), rows of
    # width `dims`; `byte` is the block's file offset
    with open(OUT + '/features.bin', 'wb') as fbin:
        for F in rows:
            fbin.write(F.tobytes())
    off = 0
    for dn in dbnames:
        info = index['dbs'][dn]; info['byte'] = off
        off += info['rows'] * info['dims'] * 4
    json.dump(index, open(OUT + '/index.json', 'w'), separators=(',', ':'))
    json.dump(curves, open(OUT + '/curves.json', 'w'), separators=(',', ':'))
    print('features.bin', off, 'bytes;', sum(i['rows'] for i in index['dbs'].values()), 'rows')

    if not NO_GLB:
        from to_gltf import export
        from godot_import import write_import
        fam = {}
        for nm in clips:
            fam.setdefault(family_of(files[nm]), []).append(files[nm])
        for key, paths in sorted(fam.items()):
            glb = os.path.join(OUT, '..', 'agls_mmdb_%s.glb' % key)
            rep = export(glb, SK, sorted(paths), FPS)
            write_import(glb)
            print(key, len(paths), 'clips ->', os.path.basename(glb), [r for r in rep if 'frames' not in r[1]])


if __name__ == '__main__':
    main()

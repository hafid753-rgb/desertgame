"""Exports AGLS curve assets (UCurveVector / UCurveFloat: FRichCurve keys) the
climbing component samples (ChooseInterpolationMethod, the anim BP) to
game/art/third_party/agls/curve_assets.json (gitignored, like all AGLS data):
{asset: [[keys of X], [keys of Y], [keys of Z]]} (a float curve: one list),
each key [interp mode, tangent mode, tangent weight mode, time, value,
arrive tangent, arrive weight, leave tangent, leave weight] (UE enums:
ERichCurveInterpMode Linear 0 / Constant 1 / Cubic 2 / None 3). Reads the
UE4-format tags these assets keep (StructProperty FloatCurves[i] RichCurve
{Keys: Array of RichCurveKey}). Usage: python3 tools/agls/curve_assets.py
/path/AGLS [asset ...]"""
import glob, json, os, struct, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from upkg import Package

ROOT = sys.argv[1] if len(sys.argv) > 1 else '/home/claude/agls'
OUT = os.path.join(HERE, '../../game/art/third_party/agls/curve_assets.json')
NAMES = sys.argv[2:] or ['CMC_BlendingWithFreeHangCurve', 'CMC_CornerOuterCurve', 'CMC_CornerOuterFH_Curve',
	'CMC_CornerInnerCurve', 'CMC_RotationBlendingCurves', 'CMC_RotationBlendingCurvesP2', 'CMC_BlendingInOutCurve',
	'CMC_Turn180Transition', 'CMC_ShortMoveCurve', 'CMC_ForwardMoveCurve', 'CMC_Climb_FH_JumpNextForwardCurve',
	'CMC_JumpToStartHangingBarCurve', 'CMC_JumpToStartHangingBar2Curve', 'CMC_JumpToStartHangingBar3Curve',
	'CMC_NarrowFloorJumpBlendCurve', 'CMC_MantleNormalCurve', 'DLC_HandsIK_Alpha']


def curves(path):
	p = Package(path)
	d = p.d
	out = {}
	# every "Keys" ArrayProperty of RichCurveKey structs, in file order, with
	# the FloatCurves array index of the RichCurve that holds it
	key_name = p.names.index('Keys') if 'Keys' in p.names else -1
	fc_name = p.names.index('FloatCurves') if 'FloatCurves' in p.names else -1
	fc2 = p.names.index('FloatCurve') if 'FloatCurve' in p.names else -1
	rk = p.names.index('RichCurveKey') if 'RichCurveKey' in p.names else -1
	if key_name < 0 or rk < 0:
		return None
	i = 0
	cur_index = 0
	while i < len(d) - 32:
		n, num = struct.unpack_from('<ii', d, i)
		if n in (fc_name, fc2) and num == 0 and n >= 0:
			# tag: name, type, size (i32), array index (i32)
			idx = struct.unpack_from('<i', d, i + 20)[0]
			if 0 <= idx < 3:
				cur_index = idx
		if n == key_name and num == 0:
			# inner array header: count after (type 8, size 4, index 4, inner type 8, guid flag 1)
			cnt_at = i + 8 + 8 + 4 + 4 + 8 + 1
			if cnt_at + 4 < len(d):
				cnt = struct.unpack_from('<i', d, cnt_at)[0]
				# struct header: name 8, type 8, size 4, index 4, struct name 8, guid 16, guid flag 1
				kat = cnt_at + 4 + 8 + 8 + 4 + 4 + 8 + 16 + 1
				if 0 < cnt < 200 and kat + 27 * cnt <= len(d) and struct.unpack_from('<i', d, cnt_at + 4 + 8 + 8 + 4 + 4)[0] == rk:
					keys = []
					for k in range(cnt):
						b = kat + 27 * k
						im, tm, twm = d[b], d[b + 1], d[b + 2]
						t, v, at, atw, lt, ltw = struct.unpack_from('<6f', d, b + 3)
						keys.append([im, tm, twm, t, v, at, atw, lt, ltw])
					out[cur_index] = keys
					i = kat + 27 * cnt
					continue
		i += 1
	return [out.get(k, []) for k in range(max(out) + 1)] if out else None


res = {}
for n in NAMES:
	hits = glob.glob(ROOT + '/Content/**/' + n + '.uasset', recursive=True)
	if not hits:
		print('missing', n); continue
	c = curves(hits[0])
	if c is None:
		print('no keys (LFS pointer?)', n); continue
	res[n] = c
	print(n, [len(k) for k in c])
os.makedirs(os.path.dirname(OUT), exist_ok=True)
old = json.load(open(OUT)) if os.path.exists(OUT) else {}
old.update(res)
json.dump(old, open(OUT, 'w'), indent=0)
print(len(res), 'curve assets ->', OUT)

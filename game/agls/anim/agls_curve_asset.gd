class_name AglsCurveAsset
extends RefCounted
## AGLS curve assets (UCurveVector / UCurveFloat) as UE's FRichCurve::Eval
## samples them: keys [interp mode, tangent mode, tangent weight mode, time,
## value, arrive tangent, arrive weight, leave tangent, leave weight]; a
## segment interpolates by its first key's mode (Linear 0, Constant 1, Cubic 2:
## the Bezier through the keys' values with the leave / arrive tangents x a
## third of the segment, as BezierInterp); outside the keys the end values
## (RCCE_Constant); no keys, 0. Data: game/art/third_party/agls/
## curve_assets.json (tools/agls/curve_assets.py; weighted tangents are not in
## the assets the climbing samples).

const PATH := "res://game/art/third_party/agls/curve_assets.json"
static var _data := {}


static func _curves(asset: String) -> Array:
	if _data.is_empty():
		assert(FileAccess.file_exists(PATH), "run tools/agls/curve_assets.py")
		_data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	return _data.get(asset, [])


## The asset's curve `axis` (0 X, 1 Y, 2 Z; a float curve has only 0) at t.
static func value(asset: String, axis: int, t: float) -> float:
	var c := _curves(asset)
	return _eval(c[axis] if axis < c.size() else [], t)


## The vector curve at t (UCurveVector::GetVectorValue).
static func vector(asset: String, t: float) -> Vector3:
	return Vector3(value(asset, 0, t), value(asset, 1, t), value(asset, 2, t))


static func _eval(keys: Array, t: float) -> float:
	if keys.is_empty():
		return 0.0
	var first: Array = keys[0]
	var last: Array = keys[keys.size() - 1]
	if t <= float(first[3]):
		return float(first[4])
	if t >= float(last[3]):
		return float(last[4])
	for i in keys.size() - 1:
		var k1: Array = keys[i]
		var k2: Array = keys[i + 1]
		if t >= float(k2[3]):
			continue
		var dt := float(k2[3]) - float(k1[3])
		if dt <= 0.0:
			return float(k2[4])
		var a := (t - float(k1[3])) / dt
		match int(k1[0]):
			1:
				return float(k1[4])
			2:
				var p0 := float(k1[4])
				var p3 := float(k2[4])
				var p1 := p0 + float(k1[7]) * dt / 3.0
				var p2 := p3 - float(k2[5]) * dt / 3.0
				var u := 1.0 - a
				return u * u * u * p0 + 3.0 * u * u * a * p1 + 3.0 * u * a * a * p2 + a * a * a * p3
			_:
				return lerpf(float(k1[4]), float(k2[4]), a)
	return float(last[4])

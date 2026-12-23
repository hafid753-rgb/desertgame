class_name OverlayFade
extends RefCounted
## One weight of AGLS's overlay state machines (ALS_OverlayState_Rifle,
## _Pistol_1H, _Pistol_2H), moved by their transitions: the crossfade time and
## blend option of each as authored, with UE's rule that a transition back to a
## state still fading out takes only what is left of it
## (FAnimationActiveTransitionEntry). Read from the assets with
## tools/agls/study (docs/agls_graphs, README).

## [seconds, blend option]: Ready -> Aiming, Aiming -> Ready, Relaxed -> Ready,
## Ready -> Relaxed (after 3 s), Ready -> Relaxed (sprinting or in the air).
const TIMES := {
	"rifle": {"raise": [0.3, "in"], "lower": [1.0, "quad"], "ready": [0.2, "linear"], "relax": [0.75, "cubic"], "run": [0.25, "linear"]},
	"1h": {"raise": [0.35, "in"], "lower": [1.0, "out"], "ready": [0.2, "linear"], "relax": [0.75, "cubic"], "run": [0.3, "linear"]},
	"2h": {"raise": [0.3, "in"], "lower": [1.0, "out"], "ready": [0.2, "linear"], "relax": [0.75, "cubic"], "run": [0.2, "linear"]},
}
## VC_AimingInCurve and VC_AimingOutCurve: [time, value, tangent]
const AIM_IN := [[0.0, 0.0, 0.0], [0.198, 0.2465, 2.524], [1.0, 1.0, 0.0]]
const AIM_OUT := [[0.0, 0.0, 0.0], [0.5, 0.5, 3.123], [1.0, 1.0, 0.0]]

var value := 0.0
var target := 0.0
var _from := 0.0
var _t := 0.0
var _len := 0.0
var _kind := "linear"


func set_now(v: float) -> void:
	value = v
	target = v
	_len = 0.0


func go(to: float, how: Array, slower := 1.0) -> void:
	if is_equal_approx(to, target):
		return
	_from = value
	target = to
	_t = 0.0
	_kind = how[1]
	_len = float(how[0]) * absf(to - value) * slower


func tick(delta: float) -> float:
	if _len <= 0.0:
		value = target
		return value
	_t = minf(_t + delta, _len)
	value = lerpf(_from, target, shape(_kind, _t / _len))
	if _t >= _len:
		_len = 0.0
		value = target
	return value


static func shape(kind: String, x: float) -> float:
	match kind:
		"in":
			return _curve(AIM_IN, x)
		"out":
			return _curve(AIM_OUT, x)
		"quad":        # EAlphaBlendOption::QuadraticInOut
			return 2.0 * x * x if x < 0.5 else 1.0 - 2.0 * (1.0 - x) * (1.0 - x)
		"cubic":       # EAlphaBlendOption::Cubic
			return x * x * (3.0 - 2.0 * x)
	return x


## FRichCurve::Eval between cubic keys (a Bezier through the tangents).
static func _curve(keys: Array, x: float) -> float:
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if x <= float(b[0]) or i == keys.size() - 1:
			var d := float(b[0]) - float(a[0])
			return bezier_interpolate(a[1], float(a[1]) + float(a[2]) * d / 3.0, float(b[1]) - float(b[2]) * d / 3.0, b[1], clampf((x - float(a[0])) / d, 0.0, 1.0))
	return x

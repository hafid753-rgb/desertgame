class_name AglsCamera
extends RefCounted
## AGLS's camera rig (Blueprints/CameraSystem/GameplayCamera, on UE's
## GameplayCameras plugin), node by node as GCR_MainCameraRig runs them:
##   BCN_PivotInitialPosition   the middle between the head's and the root's joint
##   BCN_PivotLagControl        its lag, an FInterpTo of its own along the view, across it and up
##   OffsetCameraNode           the pivot's height
##   BoomArmCameraNode          turned as the player looks
##   DampenRotationCameraNode   critically damped, 50
##   BCN_OffsetWithShoulderSwap the camera's place, over either shoulder (1.2 s from one to the other)
##   CollisionPushCameraNode    ShooterCamera sweeps the ball; back out critically damped, 10
##   FieldOfViewCameraNode
## with one rig for each stance and gait (GCR_Looking_*, GCR_Aiming_*), picked
## by the rotation mode as ST_CameraDirectorStates does and blended in by the
## rig's own time (SmoothStep).
##
## The framing is the reference's (the owner's recording of 25 December 2026),
## measured: behind him 2.0 m through an 80 degree lens, not 2.75 m through
## 90; aiming, AGLS's own 0.80 m with the lens drawn to 62. Audit: -- cam=agls.

## The pivot's height (m), the camera behind him, beside him and above, the lag
## (along the view, across, up: FInterpTo's speeds), the time to blend into it.
const RIGS := {
	"walk": [0.40, Vector3(2.80, 0.70, 0.35), Vector3(8, 8, 15), 1.5],
	"run": [0.40, Vector3(2.75, 0.75, 0.35), Vector3(4, 6, 15), 2.0],
	"sprint": [0.40, Vector3(2.30, 0.70, 0.10), Vector3(10, 5, 15), 0.6],
	"crouch": [0.25, Vector3(2.50, 0.55, 0.35), Vector3(5, 5, 15), 1.8],
	"crawl": [0.25, Vector3(2.00, 0.40, 0.25), Vector3(8, 8, 15), 1.5],
	"aim": [0.50, Vector3(0.80, 0.45, 0.35), Vector3(15, 15, 15), 0.3],
	"aim_crouch": [0.30, Vector3(0.80, 0.40, 0.35), Vector3(15, 15, 15), 0.3],
	"aim_cover": [0.30, Vector3(0.80, 0.50, 0.40), Vector3(15, 15, 15), 0.5],
	"aim_crawl": [0.15, Vector3(0.80, 0.40, 0.20), Vector3(8, 8, 15), 1.0],
}
const DAMP_TURN := 50.0
const SWAP_TIME := 1.2
const SWAP_INTERP := 10.0
## The reference: the looking rigs nearer (behind, beside, above), the lenses
## (the picture's height in degrees), out of an aim in this time (AGLS 1.5 to
## 2), and the lag along the view no slower than this (at AGLS's 4 he runs
## nearly a metre ahead of the camera; the reference holds him).
const NEAR := Vector3(0.73, 0.58, 1.10)
const LENS := 50.5
const LENS_AIM := 37.5
const OUT_OF_AIM := 0.9
const HOLD := 7.0
static var OWN := OS.get_cmdline_user_args().has("cam=agls")

var rig := "walk"
var up := 0.40                       # the blended values
var offset := Vector3(2.0, 0.40, 0.38)
var lag := Vector3(8, 8, 15)
var lens := LENS
var pivot := Vector3.INF             # after its lag
var yaw := 0.0                       # after the damping
var pitch := 0.0
var swap := 1.0
var _swap_t := SWAP_TIME
var _t := 1.0
var _time := 0.0
var _from: Array = []
var _vy := 0.0
var _vp := 0.0
var _started := false


## A rig's values as they are used here.
static func values(name_: String) -> Array:
	var r: Array = RIGS[name_]
	var aims := name_.begins_with("aim")
	if OWN:
		return [r[0], r[1], r[2], 58.7]
	if aims:
		return [r[0], r[1], r[2], LENS_AIM]
	var l: Vector3 = r[2]
	return [r[0], (r[1] as Vector3) * NEAR, Vector3(maxf(l.x, HOLD), l.y, l.z), LENS]


## ST_CameraDirectorStates.
static func pick(aiming: bool, stance: String, gait: int, covering: bool) -> String:
	if aiming:
		return "aim_crawl" if stance == "crawl" else (("aim_cover" if covering else "aim_crouch") if stance == "crouch" else "aim")
	if stance != "stand":
		return stance
	return ["walk", "run", "sprint"][clampi(gait, 0, 2)]


## One picture: `at` the middle between head and root, `view` where the
## player looks (yaw, pitch), `right` whether over the right shoulder.
func tick(dt: float, name_: String, at: Vector3, view: Vector2, right: bool) -> void:
	if not _started:
		_started = true
		_take(values(name_))
		rig = name_
		yaw = view.x
		pitch = view.y
		swap = 1.0 if right else -1.0
		_swap_t = SWAP_TIME if right else 0.0
	if name_ != rig:
		_from = [up, offset, lag, lens]
		_time = float(RIGS[name_][3])
		if rig.begins_with("aim") and not name_.begins_with("aim") and not OWN:
			_time = OUT_OF_AIM
		_t = 0.0
		rig = name_
	if _t < 1.0:
		_t = minf(_t + dt / maxf(_time, 0.01), 1.0)
		var w := smoothstep(0.0, 1.0, _t)
		var to := values(rig)
		_take([lerpf(_from[0], to[0], w), (_from[1] as Vector3).lerp(to[1], w), (_from[2] as Vector3).lerp(to[2], w), lerpf(_from[3], to[3], w)])
	# the rotation's damping (FCriticalDamper)
	var ty := yaw + angle_difference(yaw, view.x)
	var a := damp(yaw, _vy, ty, DAMP_TURN, dt)
	yaw = wrapf(a.x, -PI, PI)
	_vy = a.y
	var b := damp(pitch, _vp, view.y, DAMP_TURN, dt)
	pitch = b.x
	_vp = b.y
	# the pivot's lag, each way by itself, in the frame of the view's yaw
	if pivot == Vector3.INF or pivot.distance_squared_to(at) > 16.0:
		pivot = at
	else:
		var f := Basis(Vector3.UP, view.x)
		var d := f.inverse() * (at - pivot)
		pivot += f * Vector3(d.x * _near(lag.y, dt), d.y * _near(lag.z, dt), d.z * _near(lag.x, dt))
	_swap_t = clampf(_swap_t + (dt if right else -dt), 0.0, SWAP_TIME)
	swap += (-cos(_swap_t / SWAP_TIME * PI) - swap) * _near(SWAP_INTERP, dt)


func basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


## Where the camera wants to be, nothing in its way.
func place(far := 1.0, wide := 1.0) -> Vector3:
	return pivot + Vector3.UP * up + basis() * Vector3(offset.y * swap * wide, offset.z, offset.x * far)


func _take(v: Array) -> void:
	up = v[0]
	offset = v[1]
	lag = v[2]
	lens = v[3]


## FInterpTo's share of the way in one picture, whatever the picture rate.
static func _near(speed: float, dt: float) -> float:
	return 1.0 - exp(-speed * dt)


## FCriticalDamper: x and its speed after dt.
static func damp(x: float, v: float, to: float, w: float, dt: float) -> Vector2:
	var e := x - to
	var b := v + w * e
	var k := exp(-w * dt)
	return Vector2(to + (e + b * dt) * k, (v - w * b * dt) * k)

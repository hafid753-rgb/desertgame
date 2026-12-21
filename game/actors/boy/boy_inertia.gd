class_name BoyInertia
extends SkeletonModifier3D
## Inertialization (David Bollo, GDC 2018 "Inertialization: High-Performance
## Animation Transitions in Gears of War"), in Daniel Holden's spring form
## (orangeduck/Motion-Matching, spring.h + controller.cpp, MIT, (c) 2021
## Daniel Holden: decay_spring_damper_exact, inertialize_transition,
## inertialize_update; ported to GDScript).
##
## A crossfade averages two clips for its whole length: the body floats
## between poses and loses the momentum it had. Inertialization switches to
## the new clip at once and carries the DIFFERENCE (pose offset and its
## velocity) from the old one, decaying it with a critically damped spring:
##   y = 4 ln2 / (2 halflife),  j1 = v + x y
##   x(t+dt) = e^{-y dt} (x + j1 dt),  v(t+dt) = e^{-y dt} (v - j1 y dt)
## Limbs keep their velocity through the change of clip and settle into the
## new pose: the weight carries over instead of being blended away.
##
## Runs first in the modifier stack (right after the AnimationPlayer), on the
## body bones (fingers are left to the clip).

const LN2 := 0.69314718056
const BONES: Array[String] = ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head",
	"LeftShoulder", "LeftUpperArm", "LeftLowerArm", "LeftHand",
	"RightShoulder", "RightUpperArm", "RightLowerArm", "RightHand",
	"LeftUpperLeg", "LeftLowerLeg", "LeftFoot", "RightUpperLeg", "RightLowerLeg", "RightFoot"]

var halflife := 0.1
var _ids: PackedInt32Array = []
# per bone: rotation offset (quat) + angular velocity offset (scaled axis/s)
var _off_q: Array[Quaternion] = []
var _off_w: PackedVector3Array = []
# hips translation offset + velocity
var _off_p := Vector3.ZERO
var _off_v := Vector3.ZERO
# last output (for the source of the next transition) and its velocity
var _out_q: Array[Quaternion] = []
var _out_w: PackedVector3Array = []
var _out_p := Vector3.ZERO
var _out_v := Vector3.ZERO
var _pending := false
var _ready_out := false
## The last pass's delta: 0 in the passes Godot makes for a pose it does not
## draw (a clip scrubbed in a physics tick); the offset is left out of those.
var last_dt := 0.0
var debug_offset := 0.0      # largest remaining offset angle (rad), for tests


static func halflife_to_damping(h: float) -> float:
	return (4.0 * LN2) / (h + 1e-5)


## Holden's decay_spring_damper_exact, scalar/vector form: x, v decay to 0.
static func decay(x: Vector3, v: Vector3, h: float, dt: float) -> Array:
	var y := halflife_to_damping(h) / 2.0
	var j1 := v + x * y
	var eydt := exp(-y * dt)
	return [eydt * (x + j1 * dt), eydt * (v - j1 * y * dt)]


static func to_scaled_axis(q: Quaternion) -> Vector3:
	q = q.normalized()
	if q.w < 0.0:
		q = -q
	var ang := q.get_angle()
	if ang < 1e-6:
		return Vector3.ZERO
	return q.get_axis() * ang


static func from_scaled_axis(v: Vector3) -> Quaternion:
	var ang := v.length()
	if ang < 1e-6:
		return Quaternion.IDENTITY
	return Quaternion(v / ang, ang)


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in BONES:
		var i := sk.find_bone(n)
		if i >= 0:
			_ids.append(i)
	for i in _ids.size():
		_off_q.append(Quaternion.IDENTITY)
		_off_w.append(Vector3.ZERO)
		_out_q.append(Quaternion.IDENTITY)
		_out_w.append(Vector3.ZERO)


## The clip just changed: carry the difference from here on.
func transition(h: float = 0.1) -> void:
	halflife = clampf(h, 0.03, 0.3)
	_pending = true


func _process_modification_with_delta(dt: float) -> void:
	last_dt = dt
	var sk := get_skeleton()
	if sk == null or _ids.is_empty() or dt <= 1e-6:
		return
	var hips := _ids[0]
	if _pending and _ready_out:
		# inertialize_transition with the destination velocity taken as zero
		# (the new clip's first frame): off = src_out * inv(dst_in)
		for k in _ids.size():
			var dst := sk.get_bone_pose_rotation(_ids[k])
			_off_q[k] = (_out_q[k] * dst.inverse()).normalized()
			_off_w[k] = _out_w[k]
		_off_p = _out_p - sk.get_bone_pose_position(hips)
		_off_v = _out_v
	_pending = false
	var worst := 0.0
	for k in _ids.size():
		var b := _ids[k]
		var r := decay(to_scaled_axis(_off_q[k]), _off_w[k], halflife, dt)
		_off_q[k] = from_scaled_axis(r[0])
		_off_w[k] = r[1]
		worst = maxf(worst, (r[0] as Vector3).length())
		var out := (_off_q[k] * sk.get_bone_pose_rotation(b)).normalized()
		if _ready_out:
			_out_w[k] = to_scaled_axis(out * _out_q[k].inverse()) / dt
		_out_q[k] = out
		sk.set_bone_pose_rotation(b, out)
	var rp := decay(_off_p, _off_v, halflife, dt)
	_off_p = rp[0]
	_off_v = rp[1]
	var pos := sk.get_bone_pose_position(hips) + _off_p
	if _ready_out:
		_out_v = (pos - _out_p) / dt
	_out_p = pos
	sk.set_bone_pose_position(hips, pos)
	_ready_out = true
	debug_offset = worst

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

## He gets up no faster than this (m/s, his head): struck down in a deep lunge
## he stood upright a tenth of a second later.
const RISES := 1.7

var bones: Array[String] = BONES      # (the hips first; the jinn have their own names for theirs)
var halflife := 0.1
var _ids: PackedInt32Array = []
var _head := -1
var _head_was := 0.0         # how high it was shown a step ago
# per bone: rotation offset + angular velocity offset (scaled axis, scaled axis/s)
var _off_r: PackedVector3Array = []
var _off_w: PackedVector3Array = []
# hips translation offset + velocity
var _off_p := Vector3.ZERO
var _off_v := Vector3.ZERO
# the last two outputs: the source of the next transition and its velocity
var _out_q: Array[Quaternion] = []
var _was_q: Array[Quaternion] = []
var _out_p := Vector3.ZERO
var _was_p := Vector3.ZERO
var _out_dt := 0.0           # the time between the two (0: there is only one)
var _pending := false
var _ready_out := false
var _asleep := true          # nothing is carried any more: the clip is the pose
var _fresh: PackedByteArray = []      # bones whose clip began a step ago: how fast it goes is known only now
var _fresh_p := false
var _clip_p := Vector3.ZERO
var debug_offset := 0.0      # largest remaining offset angle (rad), for tests
var _clip_q: Array[Quaternion] = []      # the clip's own pose, before the offsets (BoySwordPath)


## A bone's rotation as the clip has it in this frame.
func clip_pose(bone: int) -> Quaternion:
	var k := _ids.find(bone)
	return _clip_q[k] if k >= 0 and k < _clip_q.size() else Quaternion.IDENTITY


## These bones are carried over by something else: their offsets go.
func drop(ids: Array) -> void:
	for b: int in ids:
		var k := _ids.find(b)
		if k >= 0:
			_off_r[k] = Vector3.ZERO
			_off_w[k] = Vector3.ZERO
			_fresh[k] = 0


static func halflife_to_damping(h: float) -> float:
	return (4.0 * LN2) / (h + 1e-5)


## Holden's decay_spring_damper_exact, scalar/vector form: x, v decay to 0.
static func decay(x: Vector3, v: Vector3, h: float, dt: float) -> Array:
	var y := halflife_to_damping(h) / 2.0
	var j1 := v + x * y
	var eydt := exp(-y * dt)
	return [eydt * (x + j1 * dt), eydt * (v - j1 * y * dt)]


## A difference may fade, or turn, as fast as it likes, but it grows by a fifth
## at most (and by `free` more, so that one that begins at nothing can grow at
## all): two moves that go against each other bent a knee past the thigh.
const GROWS_R := 0.15        # rad
const GROWS_P := 0.03        # m
func held(x: Vector3, v: Vector3, free: float) -> Vector3:
	var far := x.length()
	if far < 1e-5:
		return v.limit_length(free * halflife_to_damping(halflife) / 2.0)
	var along := v.dot(x) / far
	var most := (far + free) * halflife_to_damping(halflife) / 2.0
	return v - x / far * (along - most) if along > most else v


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
	for n in bones:
		var i := sk.find_bone(n)
		if i >= 0:
			_ids.append(i)
			if n.to_lower() == "head":
				_head = i
	for i in _ids.size():
		_off_r.append(Vector3.ZERO)
		_off_w.append(Vector3.ZERO)
		_out_q.append(Quaternion.IDENTITY)
		_was_q.append(Quaternion.IDENTITY)
		_clip_q.append(Quaternion.IDENTITY)
		_fresh.append(0)


## The clip just changed: carry the difference from here on.
func transition(h: float = 0.1) -> void:
	halflife = clampf(h, 0.03, 0.3)
	_pending = true


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or _ids.is_empty() or dt <= 1e-6:
		return
	var hips := _ids[0]
	if _pending and _ready_out:
		# inertialize_transition: off = src_out * inv(dst_in). How fast the new
		# clip goes shows only in the next step: taken off then
		for k in _ids.size():
			_off_r[k] = to_scaled_axis(_out_q[k] * sk.get_bone_pose_rotation(_ids[k]).inverse())
			_off_w[k] = to_scaled_axis(_out_q[k] * _was_q[k].inverse()) / _out_dt if _out_dt > 0.0 else Vector3.ZERO
			_fresh[k] = 1
		_off_p = _out_p - sk.get_bone_pose_position(hips)
		_off_v = (_out_p - _was_p) / _out_dt if _out_dt > 0.0 else Vector3.ZERO
		if _head >= 0:
			# (such a spring is at its fastest at .51 of its way in a halflife)
			halflife = clampf(maxf(halflife, 0.51 * (sk.get_bone_global_pose(_head).origin.y - _head_was) / RISES), 0.03, 0.3)
		_fresh_p = true
		_asleep = false
	elif _fresh_p:
		# the difference goes as fast as he went less what the new clip does
		# itself. (Taken for standing still, a clip that begins in full motion
		# had that motion twice, and a foot was flung 40 cm in a step.)
		for k in _ids.size():
			if _fresh[k]:
				var w := to_scaled_axis(sk.get_bone_pose_rotation(_ids[k]) * _clip_q[k].inverse()) / dt
				_off_w[k] = held(_off_r[k], _off_w[k] - from_scaled_axis(_off_r[k]) * w, GROWS_R)
				_fresh[k] = 0
		_off_v = held(_off_p, _off_v - (sk.get_bone_pose_position(hips) - _clip_p) / dt, GROWS_P)
		_fresh_p = false
	_pending = false
	var last := _was_q
	_was_q = _out_q
	_out_q = last
	_was_p = _out_p
	_out_dt = dt if _ready_out else 0.0
	_ready_out = true
	if _asleep:
		for k in _ids.size():
			var q := sk.get_bone_pose_rotation(_ids[k])
			_clip_q[k] = q
			_out_q[k] = q
		_out_p = sk.get_bone_pose_position(hips)
		_clip_p = _out_p
		_note_head(sk)
		return
	var y := halflife_to_damping(halflife) / 2.0
	var e := exp(-y * dt)
	var worst := 0.0
	var fastest := 0.0
	for k in _ids.size():
		var j := _off_w[k] + _off_r[k] * y
		var x := (_off_r[k] + j * dt) * e
		var w := (_off_w[k] - j * (y * dt)) * e
		var ang := x.length()
		worst = maxf(worst, ang)
		fastest = maxf(fastest, w.length())
		var q := sk.get_bone_pose_rotation(_ids[k])
		_clip_q[k] = q
		if ang > 1e-6:
			q = (Quaternion(x / ang, ang) * q).normalized()
			sk.set_bone_pose_rotation(_ids[k], q)
			if ang > PI:                       # (from here on the other way round is shorter)
				x *= 1.0 - TAU / ang
		_out_q[k] = q
		_off_r[k] = x
		_off_w[k] = w
	var jp := _off_v + _off_p * y
	_off_p = (_off_p + jp * dt) * e
	_off_v = (_off_v - jp * (y * dt)) * e
	_clip_p = sk.get_bone_pose_position(hips)
	_out_p = _clip_p + _off_p
	sk.set_bone_pose_position(hips, _out_p)
	if worst < 0.0006 and fastest < 0.006 and _off_p.length() < 0.0002 and _off_v.length() < 0.002:
		_asleep = true
		worst = 0.0
	debug_offset = worst
	_note_head(sk)


func _note_head(sk: Skeleton3D) -> void:
	if _head >= 0:
		_head_was = sk.get_bone_global_pose(_head).origin.y

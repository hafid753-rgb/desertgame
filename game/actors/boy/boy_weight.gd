class_name BoyWeight
extends BoyLayer
## The body's weight on top of the clips, on foot (the sword-board has
## BoyBalance). The Team Ico games built their characters' presence from
## procedural layers over keyframes (Masanobu Tanaka, CEDEC 2017: ICO's feet
## matched to step heights; Wander and Agro leaning into motion); this is
## that idea in four damped springs, each x'' + 2 zeta w0 x' + w0^2 (x - x*) = 0
## (semi-implicit Euler, substepped):
##
##  * lean: an inverted pendulum stays over its feet only if it tilts by
##      theta* = atan(a / g)
##    into the acceleration; a_fwd from speeding up / braking, a_lat = v w
##    from turning (centripetal). The spine and chest carry it; the feet are
##    pinned by BoyFootPlant, so the body visibly pivots over them.
##  * heel strike: each landing (BoyFootPlant.stepped) gives the pelvis a
##    downward kick dv = -k v, the legs (IK) fold to absorb it and it rebounds:
##    the 2-4 cm compression that sells mass at a run.
##  * head: the gaze is held level against the stride's bob and roll (the
##    vestibulo-ocular reflex: heads stabilise while bodies bounce), and the
##    head turns toward what matters (look_target: the threat, an
##    interactable), clamped to a neck's range, lagging like a glance.
##  * slope: a blow goes level with the sand he stands on and not with the
##    horizon (a golfer's advice for a ball on a hillside: shoulders along the
##    slope). Upright, the low wind-up went into the hill beside him, hand and
##    all, and the sand threw the blade off its way: 64 degrees in one tick.
##  * breath: the chest rises and falls; exertion (time spent fast) raises
##    the rate and depth, then he slowly gets his breath back.
##
## Runs after BoyFootPlant (it has set the foot targets) and before the leg
## IK, which then bends the knees under the lowered pelvis.

const G := 9.8
const LEAN_W := 7.0
const LEAN_Z := 0.75
const LEAN_MAX := Vector2(0.22, 0.18)    # pitch, roll (rad)
const BOB_W := 15.0
const BOB_Z := 0.45
const BOB_K := 0.012                     # pelvis kick per m/s of speed (m/s)
const BOB_MAX := 0.06
const LOOK_W := 6.0
const GLANCE_W := 3.2                    # nothing calls him: he looks round slowly
const LOOK_Z := 0.9
const LOOK_YAW := 1.2                    # neck + head range (rad)
const LOOK_PITCH := 0.45

## In a fight his eyes stay on the enemy, whatever his body does. (The
## recordings bow his head with the blow: over a fight he looked 62 degrees too
## low, at the sand, and away to the side after the first cut.)
const EYES_FAR := 1.1                     # how far his neck goes for it at the most (rad)
const EYES_LOSE := Vector2(1.9, 2.7)      # turned further away than this he lets go of him (rad)
const EYES_TIME := 0.16                   # (s)

const SLOPE_MAX := 0.5                    # (rad)
const SLOPE_PITCH := 0.12
const SLOPE_HALF := 0.055                # he has it before the top of the wind-up (s)

var model: Node3D
## How much of the ground's tilt his trunk takes over, and which way up is there.
var along := 0.0
var ground_up := Vector3.UP
var tilts := true                         # (tests)
## Standing still (set by the model each frame): the carriage settles and,
## with nothing to look at, he glances around.
var idle := false
## Sword drawn: the settle is held back (alert).
var alert := false
## 0 = off .. 1 = full; the model eases it by state (lower in attacks, 0 in the air)
var strength := 1.0
var look_target := Vector3.INF
## He has an enemy before him: his face goes to look_target itself.
var eyes := false
var exertion := 0.0
var debug := {}

var _ids := {}
## Gaze turns wider than this (rad) bring the torso in, by this share.
const TRUNK_FROM := deg_to_rad(25.0)
const TRUNK_SHARE := 0.45
var _prev_pos := Vector3.INF
var _vel := Vector3.ZERO
var _prev_yaw := 0.0
var _tick := 0
var _acc := Vector3.ZERO
var _yaw_rate := 0.0
var _lean := Vector2.ZERO          # pitch, roll
var _lean_v := Vector2.ZERO
var _bob := 0.0
var _bob_v := 0.0
var _look := Vector2.ZERO          # yaw, pitch
var _look_v := Vector2.ZERO
var _slope := Vector3.ZERO         # turn of the trunk with the ground (world)
var _slope_v := Vector3.ZERO
var _breath_ph := 0.0
var _head_avg := Vector2.ZERO
var _eyes := 0.0
var _eyes_at := Vector3.ZERO
var idle_t := 0.0
var settle := 0.0
var _glance := Vector2.ZERO
var _glance_t := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1187
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["Hips", "Spine", "Chest", "UpperChest", "Neck", "Head", "LeftShoulder", "RightShoulder"]:
		_ids[n] = sk.find_bone(n)


## Nothing is left of how he moved before (he was on his sword).
func rest() -> void:
	_prev_pos = Vector3.INF
	_vel = Vector3.INF
	_acc = Vector3.ZERO
	_yaw_rate = 0.0
	_lean = Vector2.ZERO
	_lean_v = Vector2.ZERO
	_bob = 0.0
	_bob_v = 0.0
	_look = Vector2.ZERO
	_look_v = Vector2.ZERO
	_slope = Vector3.ZERO
	_slope_v = Vector3.ZERO
	_eyes = 0.0
	idle_t = 0.0
	settle = 0.0


## How often he breathes (times a second): at rest, and out of breath.
const BREATH := Vector2(0.28, 0.75)


func breaths() -> float:
	return lerpf(BREATH.x, BREATH.y, exertion)


## A heel strike: the pelvis takes the body's weight (dv = -k v).
func step(speed: float) -> void:
	_bob_v -= BOB_K * clampf(speed, 0.0, 8.0) * 12.0


static func spring(x: float, v: float, target: float, w: float, z: float, h: float) -> Vector2:
	v += (-2.0 * z * w * v - w * w * (x - target)) * h
	x += v * h
	return Vector2(x, v)


## Rotate `bone` about an axis given in skeleton space (pre-multiplied in
## the bone's parent frame), keeping its pose.
func _rot(sk: Skeleton3D, bone: int, axis_sk: Vector3, angle: float) -> void:
	if bone < 0 or absf(angle) < 1e-5:
		return
	var parent := sk.get_bone_parent(bone)
	var pg := Quaternion.IDENTITY
	if parent >= 0:
		pg = sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var r := pg.inverse() * Quaternion(axis_sk.normalized(), angle) * pg
	sk.set_bone_pose_rotation(bone, r * sk.get_bone_pose_rotation(bone))


func _moves(_sk: Skeleton3D) -> Array:
	return _ids.values()


func _layer(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null or dt <= 1e-5 or _ids.is_empty():
		return
	# --- measured motion of the body (world) -----------------------------
	var pos := model.global_position
	var yaw := model.global_rotation.y
	# The body moves on physics ticks; this runs every rendered frame. A
	# frame between two ticks saw v = 0 and the next one a double step:
	# +-80 m/s^2 spikes that cancelled the lean. So the motion is measured
	# only when a tick has moved the body, over the ticks' own time.
	var acc := _acc
	var yaw_rate := _yaw_rate
	var tick := Engine.get_physics_frames()
	if _prev_pos == Vector3.INF or pos.distance_to(_prev_pos) >= 2.0:
		_prev_pos = pos
		_prev_yaw = yaw
		_tick = tick
		acc = Vector3.ZERO
		yaw_rate = 0.0
	elif tick != _tick:
		var span := float(tick - _tick) / float(Engine.physics_ticks_per_second)
		var v := (pos - _prev_pos) / span
		v.y = 0.0
		var nv := v if _vel == Vector3.INF else _vel.lerp(v, 1.0 - exp(-span / 0.05))
		acc = Vector3.ZERO if _vel == Vector3.INF else (nv - _vel) / span
		_vel = nv
		yaw_rate = wrapf(yaw - _prev_yaw, -PI, PI) / span
		_prev_pos = pos
		_prev_yaw = yaw
		_tick = tick
	_acc = acc
	_yaw_rate = yaw_rate
	var basis := model.global_basis
	var fwd := -basis.z
	var right := basis.x
	var speed := 0.0 if _vel == Vector3.INF else _vel.length()
	var a_fwd := acc.dot(fwd)
	# lateral: dv/dt already holds the turn's centripetal part (v w): the
	# velocity vector rotating toward the inside of the turn
	var a_lat := acc.dot(right)
	var want := Vector2(
		clampf(atan(a_fwd / G), -LEAN_MAX.x, LEAN_MAX.x),
		clampf(atan(a_lat / G), -LEAN_MAX.y, LEAN_MAX.y)) * strength
	# --- springs (substepped) ---------------------------------------------
	var n := clampi(ceili(dt * 240.0), 1, 16)
	var h := minf(dt, 0.1) / float(n)
	for i in n:
		var p := spring(_lean.x, _lean_v.x, want.x, LEAN_W, LEAN_Z, h)
		var r := spring(_lean.y, _lean_v.y, want.y, LEAN_W, LEAN_Z, h)
		_lean = Vector2(p.x, r.x)
		_lean_v = Vector2(p.y, r.y)
		var b := spring(_bob, _bob_v, 0.0, BOB_W, BOB_Z, h)
		_bob = clampf(b.x, -BOB_MAX, BOB_MAX * 0.5)
		_bob_v = b.y
	# exertion: builds while running fast, recovers slowly
	exertion = clampf(exertion + dt * (0.12 if speed > 3.5 else -0.05), 0.0, 1.0)
	_breath_ph += dt * TAU * breaths()
	# --- apply (skeleton space; the rig faces +Z inside the model) --------
	var inv := sk.global_basis.inverse()
	var right_sk := (inv * right).normalized()
	var fwd_sk := (inv * fwd).normalized()
	var up_sk := (inv * Vector3.UP).normalized()
	# pitch forward = rotate about the right axis so the chest moves forward
	var pitch_axis := right_sk
	var roll_axis := fwd_sk
	var hips: int = _ids["Hips"]
	_rot(sk, hips, pitch_axis, -_lean.x * 0.3)
	_rot(sk, _ids["Spine"], pitch_axis, -_lean.x * 0.4)
	_rot(sk, _ids["Chest"], pitch_axis, -_lean.x * 0.3)
	_rot(sk, hips, roll_axis, _lean.y * 0.5)
	_rot(sk, _ids["Spine"], roll_axis, _lean.y * 0.5)
	# along the slope: the trunk tilts with the ground, the hips go the other way
	# under it, his head stays nearly level
	var tilt := Vector3.UP.cross(ground_up)
	if tilts and tilt.length() > 1e-3 and along > 0.0:
		tilt = tilt.normalized() * minf(Vector3.UP.angle_to(ground_up), SLOPE_MAX) * along
		# (to the side; up and down the hill he keeps himself over his feet: bent
		# with the slope as well he lay flat on the sand in the long lunge)
		tilt = fwd * tilt.dot(fwd) + right * tilt.dot(right) * SLOPE_PITCH
	else:
		tilt = Vector3.ZERO
	var eased := BoyInertia.decay(_slope - tilt, _slope_v, SLOPE_HALF, dt)
	_slope = tilt + eased[0]
	_slope_v = eased[1]
	if _slope.length() > 1e-3:
		var ax := (inv * _slope).normalized()
		var by := _slope.length()
		_rot(sk, hips, ax, by * 0.25)
		_rot(sk, _ids["Spine"], ax, by * 0.35)
		_rot(sk, _ids["Chest"], ax, by * 0.4)
		_rot(sk, _ids["Neck"], ax, -by * 0.35)
		_rot(sk, _ids["Head"], ax, -by * 0.35)
		sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) - inv * _slope.cross(Vector3.UP) * 0.15)
	# heel-strike compression + breath (chest lifts on the in-breath)
	if hips >= 0:
		sk.set_bone_pose_position(hips, sk.get_bone_pose_position(hips) + inv * Vector3(0, _bob * strength, 0))
	var breath := sin(_breath_ph) * lerpf(0.012, 0.04, exertion)
	_rot(sk, _ids["UpperChest"], pitch_axis, breath)
	# --- carriage at rest: a child's, and a melancholy one ------------------
	# after ~2 s still, the shoulders round and drop and the head bows a
	# little (half that with the sword drawn); it lifts as soon as he moves
	idle_t = idle_t + dt if idle else 0.0
	var want_settle := smoothstep(1.0, 3.5, idle_t) * (0.45 if alert else 1.0)
	settle += (want_settle - settle) * (1.0 - exp(-dt * (1.2 if want_settle > settle else 6.0)))
	var st := settle * strength
	_rot(sk, _ids["UpperChest"], pitch_axis, -0.07 * st)
	_rot(sk, _ids["Neck"], pitch_axis, -0.12 * st)
	_rot(sk, _ids["LeftShoulder"], fwd_sk, 0.07 * st)
	_rot(sk, _ids["RightShoulder"], fwd_sk, -0.07 * st)
	# Ico's glances: with nothing claiming his attention, every few seconds
	# he looks off somewhere (the horizon, the sand by his feet), then back
	if idle and idle_t > 3.0 and look_target == Vector3.INF:
		_glance_t -= dt
		if _glance_t <= 0.0:
			if _glance == Vector2.ZERO:
				_glance = Vector2(_rng.randf_range(-0.9, 0.9), _rng.randf_range(-0.3, 0.08))
				_glance_t = _rng.randf_range(1.8, 3.2)
			else:
				_glance = Vector2.ZERO
				_glance_t = _rng.randf_range(3.5, 7.0)
	else:
		_glance = Vector2.ZERO
		_glance_t = 1.0
	# --- head: level the gaze, then look ----------------------------------
	var head: int = _ids["Head"]
	if head >= 0:
		var hq := (sk.global_basis * sk.get_bone_global_pose(head).basis).get_rotation_quaternion()
		var head_fwd := (hq * Vector3(0, 0, 1)).normalized()     # rig faces +Z
		# stabilise: undo most of the stride's head pitch and roll
		var lv := _glance
		if look_target != Vector3.INF:
			var to := look_target - (sk.global_transform * sk.get_bone_global_pose(head).origin)
			var flat := Vector3(to.x, 0, to.z)
			if flat.length() > 0.2:
				var ang := atan2(fwd.cross(flat.normalized()).y, fwd.dot(flat.normalized()))
				lv = Vector2(clampf(ang, -LOOK_YAW, LOOK_YAW), clampf(atan2(to.y, flat.length()), -LOOK_PITCH, LOOK_PITCH))
		var w := LOOK_W if look_target != Vector3.INF else GLANCE_W
		for i in n:
			var ly := spring(_look.x, _look_v.x, lv.x * strength, w, LOOK_Z, h)
			var lp := spring(_look.y, _look_v.y, lv.y * strength, w, LOOK_Z, h)
			_look = Vector2(ly.x, lp.x)
			_look_v = Vector2(ly.y, lp.y)
		# VOR: cancel the FAST part of the head's pitch and roll (the stride's
		# bob), not the clip's held pose: a high-pass against a 0.6 s average
		var pitch_now := asin(clampf(head_fwd.y, -1.0, 1.0))
		var roll_now := asin(clampf((hq * Vector3(1, 0, 0)).y, -1.0, 1.0))
		var k_avg := 1.0 - exp(-dt / 0.6)
		_head_avg += (Vector2(pitch_now, roll_now) - _head_avg) * k_avg
		var fast := Vector2(pitch_now, roll_now) - _head_avg
		# about the right axis, -angle raises the gaze (see _rot sign notes)
		_rot(sk, head, pitch_axis, -fast.x * 0.7 * strength)
		_rot(sk, head, (inv * head_fwd).normalized(), fast.y * 0.7 * strength)
		# the turn is shared down the body (gaze-shift studies: Guitton &
		# Volle 1987, Freedman & Sparks 1997; the head carries small shifts,
		# the trunk joins wide ones): past TRUNK_FROM the torso takes
		# TRUNK_SHARE of the excess (spine 30 %, chest 35 %, upper chest
		# 35 %), the neck 40 % and the head 60 % of the rest
		var gaze := _look.x
		var trunk := signf(gaze) * maxf(0.0, absf(gaze) - TRUNK_FROM) * TRUNK_SHARE
		_rot(sk, _ids["Spine"], up_sk, trunk * 0.30)
		_rot(sk, _ids["Chest"], up_sk, trunk * 0.35)
		_rot(sk, _ids["UpperChest"], up_sk, trunk * 0.35)
		_rot(sk, _ids["Neck"], up_sk, (gaze - trunk) * 0.4)
		_rot(sk, head, up_sk, (gaze - trunk) * 0.6)
		_rot(sk, head, pitch_axis, _look.y)
		_keep_eyes(sk, head, inv, dt)
	debug = {"lean": _lean, "bob": _bob, "look": _look, "a_fwd": a_fwd, "a_lat": a_lat, "exertion": exertion, "settle": settle}


## His face to look_target by the shortest way: a third of it in the neck.
func _keep_eyes(sk: Skeleton3D, head: int, inv: Basis, dt: float) -> void:
	var on := eyes and look_target != Vector3.INF
	_eyes = move_toward(_eyes, 1.0 if on else 0.0, dt / EYES_TIME)
	if on:
		_eyes_at = look_target if _eyes_at == Vector3.ZERO or _eyes < 0.1 else _eyes_at.lerp(look_target, 1.0 - exp(-dt / 0.06))
	if _eyes <= 0.0:
		_eyes_at = Vector3.ZERO
		return
	var at := sk.global_transform * sk.get_bone_global_pose(head)
	var face := at.basis.get_rotation_quaternion() * Vector3(0, 0, 1)
	var to := (_eyes_at - at.origin).normalized()
	var off := face.angle_to(to)
	var axis := face.cross(to)
	if off < 0.01 or axis.length() < 1e-4:
		return
	var turn := EYES_FAR * tanh(off / EYES_FAR) * smoothstep(0.0, 1.0, _eyes) * (1.0 - smoothstep(EYES_LOSE.x, EYES_LOSE.y, off))
	var ax := (inv * axis).normalized()
	_rot(sk, _ids["Neck"], ax, turn * 0.35)
	_rot(sk, head, ax, turn * 0.65)

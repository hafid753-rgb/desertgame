class_name AglsFootPlacement
extends BoyFootPlant
## UE FAnimNode_FootPlacement as AGLS's IK layer (AGLS_PlayerDefaultIK_Layer)
## sets it up (rewrite spec §4.12), feeding the existing leg IK (targets,
## poles) and foot-keep. Values from the layer's class defaults:
##  - Plant (PlantSpeedMode Manual, footspeed_l/r curves): planted below
##    SpeedThreshold, fully unaligned at 200; LockType PivotAroundBall
##    (the ball is pinned, the clip rolls the foot about it); released past
##    UnplantRadius or UnplantAngle, replanted once back within the ratio of
##    them (DefaultSimple 60 cm/s, 25 cm, 60 deg, x0.25; Stops 20 cm/s,
##    40 cm, 60 deg, x0.75 / x0.2). An unplanted foot springs back to the clip
##    (UnplantLinearStiffness 250, damping 1). Disable_FootLock_* turns the
##    lock off; Disable_FootIK_R turns a leg off (AGLS uses the _R curve for
##    both legs; kept).
##  - Pelvis (AllLegs): every leg must reach its target. A leg may stretch to
##    its current length + MaxExtensionRatio 0.5 of what is left to full
##    extension, and shrink to MinExtensionRatio 0.2 of its length; the
##    horizontal foot adjustment counted is capped at MaxOffsetHorizontal
##    16 cm (beyond it the planted foot rolls, then slides). HeelLiftRatio
##    0.5: half of a missing reach is taken by lifting the heel, half by
##    dropping the hips. HorizontalRebalancingWeight 0.5 moves the pelvis
##    toward the planted feet's offsets. The offset (up to MaxOffset 250 cm)
##    follows a critically damped spring (LinearStiffness 200, damping 1).
##  - Trace: from 30 cm above to 60 cm below the foot; the plant plane is
##    the ground under the foot.
## Not ported: floor/separation interpolation springs, ankle twist on
## slopes (the foot-keep lays the sole on the ground instead).

## GetFootsPlantSettings (the IK layer's PlantSettings binding): Stops while
## a Pivots or Stops database plays (SetCurrentlyUsePivotsDatabase), else
## DefaultSimple; WhenGroundMoving only on moving floors (none here). Both
## PivotAroundBall, UnalignmentSpeedThreshold 200.
const PLANT_DEFAULT_SIMPLE := {"speed": 60.0, "unplant_radius": 0.25, "replant_radius_ratio": 0.25,
	"unplant_angle": 60.0, "replant_angle_ratio": 0.25}
const PLANT_STOPS := {"speed": 20.0, "unplant_radius": 0.40, "replant_radius_ratio": 0.75,
	"unplant_angle": 60.0, "replant_angle_ratio": 0.2}
const UNALIGN_SPEED := 200.0
var SPEED_THRESHOLD := 60.0
var UNPLANT_RADIUS := 0.25
var REPLANT_RADIUS_RATIO := 0.25
var UNPLANT_ANGLE := deg_to_rad(60.0)
var REPLANT_ANGLE_RATIO := 0.25
## Set by the owner each frame: a Pivots / Stops database is playing.
var pivots_or_stops := false


func _apply_plant_settings() -> void:
	var p: Dictionary = PLANT_STOPS if pivots_or_stops else PLANT_DEFAULT_SIMPLE
	SPEED_THRESHOLD = p["speed"]
	UNPLANT_RADIUS = p["unplant_radius"]
	REPLANT_RADIUS_RATIO = p["replant_radius_ratio"]
	UNPLANT_ANGLE = deg_to_rad(p["unplant_angle"])
	REPLANT_ANGLE_RATIO = p["replant_angle_ratio"]
const MAX_EXTENSION_RATIO := 0.5
const MIN_EXTENSION_RATIO := 0.2
const MAX_OFFSET := 2.5
const MAX_OFFSET_HORIZONTAL := 0.16
const HEEL_LIFT_RATIO := 0.5
const HORIZONTAL_REBALANCING := 0.5
const PELVIS_STIFFNESS := 200.0
const UNPLANT_STIFFNESS := 250.0
const TRACE_UP := 0.30
const TRACE_DOWN := 0.60

## Per-foot FK speed (cm/s, the clip's footspeed curves) and the disable
## curves; set by the owner every frame.
var foot_speed := [0.0, 0.0]
var disable_lock := [0.0, 0.0]
var disable_leg := 0.0
static var _SWITCH := OS.get_cmdline_user_args().has("legdisable=switch")  # audit

## The rifle overlay and its fade: the feet's IK bones (ik_foot_l / _r) after
## AGLS's layer blending (AglsRifleLayer.ik_feet). UE reads the input feet
## from the IK bones, not from the FK feet the layering bent. Audit: feetik=fk.
var overlay: AglsRifleLayer = null
var overlay_fade: PoseFade = null
## The knees' poles at the animated knees alone (set in rolls).
var fk_poles := false
static var _FK_FEET := OS.get_cmdline_user_args().has("feetik=fk")

var _lock := [false, false]
var _unplanted := [false, false]      # released this plant; may replant
var _ball_lock: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _yaw_lock := [0.0, 0.0]
var _foff: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]     # target - clip foot
var _foffv: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _pel := Vector3.ZERO
var _pel_v := Vector3.ZERO
var _first := true


func reset_contacts() -> void:
	super.reset_contacts()
	_lock = [false, false]
	_unplanted = [false, false]
	_foff = [Vector3.ZERO, Vector3.ZERO]
	_foffv = [Vector3.ZERO, Vector3.ZERO]
	_first = true


## The capsule was lifted onto a step at once: the hips stay where they were
## and come up by their spring.
func lifted(h: float) -> void:
	_pel.y -= h


## Critically damped spring of x toward 0 (stiffness k, damping ratio 1).
static func spring(x: Vector3, v: Vector3, k: float, dt: float) -> Array:
	var w := sqrt(k)
	var e := exp(-w * dt)
	var j := v + w * x
	return [(x + j * dt) * e, (v - w * j * dt) * e]


func _process_modification_with_delta(delta: float) -> void:
	# a scrubbed clip (a roll) makes Godot evaluate the skeleton in the physics
	# ticks too, with no time passed and the inertialization standing aside:
	# never drawn, and a foot locked there is locked ~20 cm off
	if delta <= 1e-6:
		return
	_apply_plant_settings()
	var sk := get_skeleton()
	if sk == null or model == null or targets.size() < 2 or int(_bones.get("Hips", -1)) < 0:
		return
	var dt := maxf(delta, 1e-4)
	var space := sk.get_world_3d().direct_space_state
	var root := model.global_position
	var gx := sk.global_transform
	var feet := ["LeftFoot", "RightFoot"]
	var toes := ["LeftToes", "RightToes"]
	var hips_n := ["LeftUpperLeg", "RightUpperLeg"]
	var knees := ["LeftLowerLeg", "RightLowerLeg"]
	if _prev_root != Vector3.INF and root.distance_to(_prev_root) > 2.0:
		reset_contacts()
	var speed := 0.0 if _prev_root == Vector3.INF else Vector2(root.x - _prev_root.x, root.z - _prev_root.z).length() / dt
	_prev_root = root
	var fk: Array[Vector3] = []
	var hip: Array[Vector3] = []
	var tgt: Array[Vector3] = []
	var limb := PackedFloat32Array([0.0, 0.0])
	var yaw_fk := [0.0, 0.0]
	var layered := overlay != null and overlay.active and overlay.ik_feet.size() == 2 and not _FK_FEET
	for i in 2:
		var ft := gx * AglsPoseHistory.global_pose(sk, _bones[feet[i]])
		var tb: int = sk.find_bone(toes[i])
		var ball := (gx * AglsPoseHistory.global_pose(sk, tb).origin) if tb >= 0 else ft.origin
		var hp := gx * AglsPoseHistory.global_pose(sk, _bones[hips_n[i]]).origin
		var kn := gx * AglsPoseHistory.global_pose(sk, _bones[knees[i]]).origin
		limb[i] = hp.distance_to(kn) + kn.distance_to(ft.origin)
		var fwd := ball - ft.origin
		if layered:
			# the IK foot, the ball with it (the foot's rotation is the FK one)
			var w := clampf(overlay_fade.weight, 0.0, 1.0) if overlay_fade else 1.0
			ft.origin = gx * overlay.ik_feet_base[i].lerp(overlay.ik_feet[i], w)
			ball = ft.origin + fwd
		fk.append(ft.origin)
		hip.append(hp)
		yaw_fk[i] = atan2(-fwd.x, -fwd.z) if Vector2(fwd.x, fwd.z).length() > 1e-3 else model.global_rotation.y
		# plant plane: the ground under the foot; the clip's height above the
		# root plane is kept over it
		var q := PhysicsRayQueryParameters3D.create(ft.origin + Vector3.UP * TRACE_UP, ft.origin - Vector3.UP * TRACE_DOWN, Combat.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		var ground := root.y
		ground_n[i] = Vector3.UP
		if not hit.is_empty():
			ground = (hit["position"] as Vector3).y
			ground_n[i] = (hit["normal"] as Vector3).normalized()
		var p := ft.origin + Vector3.UP * (ground - root.y)
		# plant state from the FK speed curve (PlantSpeedMode Manual)
		var s := float(foot_speed[i])
		planted[i] = 1.0 - clampf((s - SPEED_THRESHOLD) / (UNALIGN_SPEED - SPEED_THRESHOLD), 0.0, 1.0)
		var can_lock: bool = lock_feet and s < SPEED_THRESHOLD and float(disable_lock[i]) < 0.5
		var ball_p := ball + Vector3.UP * (ground - root.y)
		if _first:
			_foff[i] = Vector3.ZERO
		if can_lock and _lock[i]:
			# PivotAroundBall: the ball stays, the clip rolls the foot about it
			var d := Vector2(ball_p.x - _ball_lock[i].x, ball_p.z - _ball_lock[i].z).length()
			if d > UNPLANT_RADIUS or absf(angle_difference(_yaw_lock[i], yaw_fk[i])) > UNPLANT_ANGLE:
				_lock[i] = false
				_unplanted[i] = true
			else:
				var lt := _ball_lock[i] + (p - ball_p)
				lt.y = p.y
				_foff[i] = lt - p
				_foffv[i] = Vector3.ZERO
		if can_lock and not _lock[i]:
			# replant once the spring has brought the foot back within
			# ReplantRadiusRatio of the radius (the foot's rotation follows the
			# clip here, so the angle part has nothing to wait for)
			var replant: bool = not _unplanted[i] or _foff[i].length() < UNPLANT_RADIUS * REPLANT_RADIUS_RATIO
			if replant:
				_lock[i] = true
				_ball_lock[i] = ball_p + Vector3(_foff[i].x, 0.0, _foff[i].z)
				_yaw_lock[i] = yaw_fk[i]
				if not _unplanted[i]:
					locks += 1
					var heading := Combat.flat(-model.global_basis.z).normalized()
					stepped.emit(i, Vector3(ball_p.x, ground, ball_p.z), heading, speed)
				_unplanted[i] = false
		if not can_lock:
			_lock[i] = false
			_unplanted[i] = false
		if not _lock[i]:
			var r := spring(_foff[i], _foffv[i], UNPLANT_STIFFNESS, dt)
			_foff[i] = r[0]
			_foffv[i] = r[1]
		_c_lock[i] = _lock[i]
		tgt.append(p + _foff[i])
	_first = false
	# --- pelvis (AllLegs): the offset range every leg allows ---
	var lo := -MAX_OFFSET
	var hi := MAX_OFFSET
	var heel := PackedFloat32Array([0.0, 0.0])
	var reb := Vector3.ZERO
	var n_reb := 0
	for i in 2:
		var cur_len := hip[i].distance_to(fk[i])
		var max_len: float = cur_len + (limb[i] - cur_len) * MAX_EXTENSION_RATIO
		var min_len: float = limb[i] * MIN_EXTENSION_RATIO
		var adj := Vector3(tgt[i].x - fk[i].x, 0.0, tgt[i].z - fk[i].z)
		var adj_c := adj.limit_length(MAX_OFFSET_HORIZONTAL)
		var foot_h := Vector3(fk[i].x, 0.0, fk[i].z) + adj_c
		var dh := Vector2(hip[i].x - foot_h.x, hip[i].z - foot_h.z).length()
		if dh < max_len:
			var up_room := sqrt(max_len * max_len - dh * dh) - (hip[i].y - tgt[i].y)
			if up_room < 0.0:
				# out of reach: HeelLiftRatio of it by the heel, the rest by the hips
				heel[i] = -up_room * HEEL_LIFT_RATIO
				up_room *= (1.0 - HEEL_LIFT_RATIO)
			hi = minf(hi, up_room)
		if dh < min_len:
			lo = maxf(lo, sqrt(min_len * min_len - dh * dh) - (hip[i].y - tgt[i].y))
		if _lock[i]:
			reb += adj
			n_reb += 1
	var want := Vector3(0.0, clampf(0.0, lo, minf(hi, MAX_OFFSET)) if lo <= hi else hi, 0.0)
	if n_reb > 0:
		want += reb / n_reb * HORIZONTAL_REBALANCING
	var pr := spring(_pel - want, _pel_v, PELVIS_STIFFNESS, dt)
	_pel = want + pr[0]
	_pel_v = pr[1]
	# DisableLegCurveName (Disable_FootIK_R) is an alpha: the clips ramp it over
	# 4-6 frames. Taken as a switch at 0.5 it threw a foot held 30 cm off the
	# clip onto it in one frame (a back roll). Audit legdisable=switch.
	var off := clampf(disable_leg, 0.0, 1.0)
	if _SWITCH:
		off = 1.0 if disable_leg > 0.5 else 0.0
	if off >= 1.0:
		_pel = Vector3.ZERO
		_pel_v = Vector3.ZERO
	var pel := _pel * (1.0 - off)
	var hb: int = _bones["Hips"]
	sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + gx.basis.inverse() * pel)
	for i in 2:
		var t: Vector3 = tgt[i] + Vector3.UP * heel[i]
		t = t.lerp(fk[i], off)
		targets[i].global_position = t
		if poles.size() == 2:
			var kn := gx * AglsPoseHistory.global_pose(sk, _bones[knees[i]]).origin
			# UE LegIK bends the leg in its animated plane; upside down in a
			# roll the pole ahead of the body would flip the knee
			poles[i].global_position = kn + pel + (Vector3.ZERO if fk_poles else model.global_basis * Vector3(0, 0, -0.6))
	_raise = pel.y
	debug = {"pelvis": _pel, "lock_l": _lock[0], "lock_r": _lock[1], "off_l": _foff[0], "off_r": _foff[1],
		"heel_l": heel[0], "heel_r": heel[1]}

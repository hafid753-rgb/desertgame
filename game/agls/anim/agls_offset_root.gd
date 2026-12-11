class_name AglsOffsetRoot
extends RefCounted
## UE FAnimNode_OffsetRootBone + FAnimNode_Steering as AGLS's player AnimBP
## drives them (rewrite spec §4.7, values from the AnimBP's class defaults
## and bindings), yaw only:
##  - OffsetRootBone rotation Accumulate (grounded): the visual root turns by
##    the pose's root-motion rotation and ignores the capsule's turning;
##    Interpolate also pulls it back with RotationHalfLife 0.1; Release
##    lets the capsule drive. Translation: the AnimBP's radius 0 keeps the
##    root on the capsule.
##  - Steering (locomotion node): TargetOrientation = trajectory facing at
##    MapRange(SteeringTargetTime, 0..1, 0.6..1.2) s. (1) The current clip's
##    root rotation over AnimatedTargetTime 2 s is scaled (0.3..1.7) to reach
##    the target when it turns more than RootMotionThreshold 1 deg; (2) what
##    is left is added at ProceduralTargetTime (GetProceduralTargetTime:
##    MapRange(SteeringTargetTime, 0..1, 0.3..0.6) s, x0.5 aiming). Off below
##    DisableSteeringBelowSpeed 10 cm/s of root motion. Bool alpha, 0.1 s
##    linear in/out; enabled while the blend stack plays and IsMoving.
##  - Steering (turn-in-place node): same target, AnimatedTargetTime 5 s,
##    ProceduralTargetTime 0.2, scale 0.5..1.5, never speed-disabled; on
##    while the DB is tagged TurnInPlace and |RotationAmount| > 2.

enum Mode { ACCUMULATE, INTERPOLATE, RELEASE }

const ROTATION_HALF_LIFE := 0.1
const LOCO := {"animated": 2.0, "threshold": deg_to_rad(1.0), "min": 0.3, "max": 1.7, "below": 0.10}
const TIP := {"animated": 5.0, "threshold": deg_to_rad(1.0), "min": 0.5, "max": 1.5, "below": -1.0}
const ALPHA_BLEND := 0.1

var yaw := NAN                 # world yaw of the visual root (Godot sign)
var loco_alpha := 0.0
var tip_alpha := 0.0
var last_err := 0.0            # debug: target - root before this frame (rad)


func reset(capsule_yaw: float) -> void:
	yaw = capsule_yaw
	loco_alpha = 0.0
	tip_alpha = 0.0


## `root_dyaw`: the blended pose's root-motion yaw this frame (rad).
## `steer`: {target, anim_turn (top clip, rad, over AnimatedTargetTime),
## root_speed (m/s), proc_time, loco_on, tip_on, tip_anim_turn}.
func update(dt: float, capsule_yaw: float, root_dyaw: float, steer: Dictionary, mode := Mode.ACCUMULATE) -> float:
	if is_nan(yaw):
		yaw = capsule_yaw
	loco_alpha = move_toward(loco_alpha, 1.0 if steer.get("loco_on", false) else 0.0, dt / ALPHA_BLEND)
	tip_alpha = move_toward(tip_alpha, 1.0 if steer.get("tip_on", false) else 0.0, dt / ALPHA_BLEND)
	var d := root_dyaw
	var target: float = steer.get("target", capsule_yaw)
	last_err = angle_difference(yaw, target)
	if loco_alpha > 0.0:
		var s := _steer(dt, d, target, float(steer.get("anim_turn", 0.0)), float(steer.get("root_speed", 0.0)),
			float(steer.get("proc_time", 0.3)), LOCO)
		d = lerpf(d, s, loco_alpha)
	if tip_alpha > 0.0:
		var s2 := _steer(dt, d, target, float(steer.get("tip_anim_turn", 0.0)), float(steer.get("root_speed", 0.0)), 0.2, TIP)
		d = lerpf(d, s2, tip_alpha)
	match mode:
		Mode.ACCUMULATE:
			yaw += d
		Mode.INTERPOLATE:
			yaw += d
			yaw += angle_difference(yaw, capsule_yaw) * (1.0 - exp(-dt * log(2.0) / ROTATION_HALF_LIFE))
		Mode.RELEASE:
			yaw += angle_difference(yaw, capsule_yaw) * (1.0 - exp(-dt * log(2.0) / ROTATION_HALF_LIFE))
	yaw = wrapf(yaw, -PI, PI)
	return yaw


## FAnimNode_Steering on one frame's root yaw delta.
func _steer(dt: float, d: float, target: float, anim_turn: float, root_speed: float, proc_time: float, p: Dictionary) -> float:
	if float(p["below"]) >= 0.0 and root_speed < float(p["below"]):
		return d
	var err := angle_difference(yaw, target)
	# A target about 180 deg away is ambiguous (UE settles it by float
	# rounding): take the way round the playing clip turns, so steering helps
	# the clip's turn instead of fighting it.
	if absf(anim_turn) > PI * 0.5 and signf(err) != signf(anim_turn):
		var alt := err + signf(anim_turn) * TAU
		if absf(alt - anim_turn) < absf(err - anim_turn):
			err = alt
	var remaining := err
	if absf(anim_turn) > float(p["threshold"]):
		var ratio := clampf(err / anim_turn, float(p["min"]), float(p["max"]))
		d *= ratio
		remaining = err - anim_turn * ratio
	# procedural additive correction (DisableAdditiveBelowSpeed -1: always)
	return d + remaining * clampf(dt / maxf(proc_time, 1e-3), 0.0, 1.0)

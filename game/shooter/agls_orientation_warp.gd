class_name AglsOrientationWarp
extends SkeletonModifier3D
## UE5's Orientation Warping, set up as AGLS's player AnimBP has it
## (AnimGraphNode_OrientationWarping in AGLS_PlayerAnimBP: Graph mode,
## MaxRootMotionDeltaToCompensateDegrees 60, LocomotionAngleDeltaThreshold
## 135, RotationInterpSpeed 8, spine bones spine_01..03).
##
## Motion matching plays the clip nearest the wanted movement; the angle left
## between the clip's own root direction and where the capsule actually goes
## (AGLS GetOrientationForWarping) is taken up by turning the lower body onto
## the travel line, so the feet step where he goes instead of sliding
## sideways, while the spine turns back by the same angle and the chest (and
## the rifle) keep facing where they faced.
##
## Runs right after the inertialization, before the rifle overlay, so the
## overlay's aim rotation and the leg IK work on the warped pose.

const SPINE: Array[String] = ["Spine", "Chest", "UpperChest"]
const MAX_ANGLE := deg_to_rad(60.0)
const THRESHOLD := deg_to_rad(135.0)
const INTERP_SPEED := 8.0

## Wanted warp (rad, + turns the legs to his left, as Godot's +Y): set each
## frame by the model; 0 releases it.
var target := 0.0
## The warp applied this frame (smoothed toward target).
var angle := 0.0
var _hips := -1
var _spine: PackedInt32Array = []


## The warp for a clip moving along `clip_dir` while the body goes along
## `move_dir` (both in the model's frame, Y up): the signed angle between
## them, none past the threshold, capped.
static func angle_for(clip_dir: Vector3, move_dir: Vector3) -> float:
	clip_dir.y = 0.0
	move_dir.y = 0.0
	if clip_dir.length() < 0.3 or move_dir.length() < 0.3:
		return 0.0
	var a := clip_dir.signed_angle_to(move_dir, Vector3.UP)
	if absf(a) > THRESHOLD:
		return 0.0
	return clampf(a, -MAX_ANGLE, MAX_ANGLE)


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _hips < 0:
		_hips = sk.find_bone("Hips")
		for b in SPINE:
			var i := sk.find_bone(b)
			if i >= 0:
				_spine.append(i)
	# UE's FInterpTo at RotationInterpSpeed
	angle = move_toward(angle, target, absf(target - angle) * clampf(dt * INTERP_SPEED, 0.0, 1.0)) if dt > 0.0 else angle
	if absf(angle) < 1e-4 or _hips < 0:
		return
	var q := Quaternion(Vector3.UP, angle)
	sk.set_bone_pose_rotation(_hips, (q * sk.get_bone_pose_rotation(_hips)).normalized())
	# the spine turns back by the same angle, spread over its bones
	if _spine.is_empty():
		return
	var back := Quaternion(Vector3.UP, -angle / _spine.size())
	for i in _spine:
		var p := sk.get_bone_parent(i)
		var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion()
		var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
		sk.set_bone_pose_rotation(i, (pg.inverse() * back * g).normalized())

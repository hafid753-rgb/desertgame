class_name BoyOffHand
extends SkeletonModifier3D
## The left hand on the takouba's grip. The heavy clips swing one-handed (the
## left hand stays 0.6-1.25 m from the grip through every attack), which reads
## wrong for a two-handed blade. In a two-handed grip the lead hand sits by
## the guard and the rear hand on the handle just above the pommel; the lead
## hand is the fulcrum, the rear hand the lever (German longsword sources:
## Doebringer, Meyer; kenjutsu's left hand at the kashira end).
##
## Two instances, around a TwoBoneIK3D on the left arm:
##  * PLACE (before the IK): from the right hand's FINAL pose (after the
##    swing-weight layer), the rear-hand point GRIP_GAP down the handle; the
##    left wrist target keeps the same wrist-to-fist offset as the right hand
##    (both forearms come from the same side of the grip); the elbow pole
##    points down and out.
##  * ALIGN (after the IK): the left hand turns (shortest arc) so its fingers
##    wrap the handle the same way as the right hand's.
## `weight` (0..1) is eased by the model per state.

enum Phase { PLACE, ALIGN }

## A child's fist is ~7 cm across; a hand's width and a little apart.
const GRIP_GAP := 0.10

var phase := Phase.PLACE
var model: Node3D
var hand_mount := Transform3D.IDENTITY   # the sword in the right hand (BoyModel.HAND_SWORD)
var target: Node3D
var pole: Node3D
var weight := 0.0
var reach_error := 0.0                   # last frame: left hand to its target (m), tests
var _ids := {}


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["RightHand", "LeftHand", "LeftLowerArm", "LeftUpperArm", "UpperChest", "LeftShoulder"]:
		_ids[n] = sk.find_bone(n)


## Turn limits (rad): chest twist toward the grip, collarbone protraction.
const LIMIT := {"UpperChest": 0.35, "LeftShoulder": 0.35}


func _rear_target(sk: Skeleton3D) -> Vector3:
	var rh := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var sword := rh * hand_mount
	var lead := sword.origin
	var rear := lead - (sword.basis.y).normalized() * GRIP_GAP
	return rear + (rh.origin - lead)


func _arm_length(sk: Skeleton3D) -> float:
	var u := sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"]).origin
	var e := sk.global_transform * sk.get_bone_global_pose(_ids["LeftLowerArm"]).origin
	var h := sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"]).origin
	return u.distance_to(e) + e.distance_to(h)


## Rotate a bone by `angle` about a WORLD axis through its origin.
func _rotate_global(sk: Skeleton3D, id: int, axis: Vector3, angle: float) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var g := (sk.global_transform * sk.get_bone_global_pose(id)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * Quaternion(axis, angle) * g).normalized())


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or _ids.is_empty() or weight <= 0.001:
		return
	var rh := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var sword := rh * hand_mount
	if phase == Phase.PLACE:
		var tgt := _rear_target(sk)
		# out of the left arm's reach: turn into the grip as a swordsman does,
		# first the chest (it carries the right hand too, so the target is
		# recomputed), then the collarbone forward; anatomical limits
		var reach := _arm_length(sk) * 0.97
		for bone in ["UpperChest", "LeftShoulder"]:
			var sh := sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"]).origin
			if sh.distance_to(tgt) <= reach:
				break
			var id: int = _ids[bone]
			var pivot := sk.global_transform * sk.get_bone_global_pose(id).origin
			var a := sh - pivot
			var b := tgt - pivot
			var axis := a.cross(b)
			if axis.length() < 1e-5:
				continue
			var ang := minf(a.angle_to(b), LIMIT[bone]) * weight
			_rotate_global(sk, id, axis.normalized(), ang)
			tgt = _rear_target(sk)
		target.global_position = tgt
		var elbow := sk.global_transform * sk.get_bone_global_pose(_ids["LeftLowerArm"]).origin
		var down_out := (Vector3.DOWN + model.global_basis.x * -0.6).normalized()
		pole.global_position = elbow + down_out * 0.4
		return
	# ALIGN: fingers (bone +Y) of the left hand along the right hand's fingers
	var lid: int = _ids["LeftHand"]
	var lg := sk.global_transform * sk.get_bone_global_pose(lid)
	reach_error = lg.origin.distance_to(target.global_position)
	var want := (rh.basis.y).normalized()
	var have := (lg.basis.y).normalized()
	if want.dot(have) > 0.9999:
		return
	var turn := Quaternion(have, want)
	turn = Quaternion.IDENTITY.slerp(turn, clampf(weight, 0.0, 1.0))
	# apply in the parent's frame: new_global = turn * old_global
	var parent := sk.get_bone_parent(lid)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var old_g := lg.basis.get_rotation_quaternion()
	var new_g := turn * old_g
	sk.set_bone_pose_rotation(lid, (pg.inverse() * new_g).normalized())

class_name BoyBalance
extends SkeletonModifier3D
## Procedural balance on the sword-board, applied after the clip and before
## the leg IK: arms spread out (more when braking or leaning hard), chest
## counter-rotates against the lean, head stays level and looks ahead.

var lean := 0.0          # whole-body bank (rad), already applied on the rig
var crouch := 0.3
var brake := 0.0
## Board nose direction in skeleton space (the stance is sideways, so the
## board axis is not a rig axis we can hard-code).
var nose := Vector3(1, 0, 0)
## Extra trunk pitch toward the nose (rad): weight over the front foot.
var pitch := 0.0
## Balance error -1..1: fore-aft (+ = thrown back, wants forward) and bank
## (rate of banking); the arms counter it.
var flail_fa := 0.0
var flail_bank := 0.0

var _bones := {}


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	# humanoid profile names (Godot retarget) -> short keys used below
	var names := {"upperarm.l": "LeftUpperArm", "upperarm.r": "RightUpperArm", "lowerarm.l": "LeftLowerArm",
		"lowerarm.r": "RightLowerArm", "spine": "Spine", "chest": "UpperChest", "head": "Head", "hips": "Hips"}
	for k in names:
		var i := sk.find_bone(names[k])
		if i < 0:
			i = sk.find_bone(k)
		_bones[k] = i


func _rot(sk: Skeleton3D, bone: int, axis: Vector3, angle: float) -> void:
	if bone < 0:
		return
	var parent := sk.get_bone_parent(bone)
	var pg := Quaternion.IDENTITY
	if parent >= 0:
		pg = sk.get_bone_global_pose(parent).basis.get_rotation_quaternion()
	var r := pg.inverse() * Quaternion(axis, angle) * pg
	sk.set_bone_pose_rotation(bone, r * sk.get_bone_pose_rotation(bone))


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _bones.is_empty():
		return
	# rig space: +Z forward, +X the rig's left, +Y up
	var spread := 0.9 + 0.35 * brake + absf(lean) * 0.5 + absf(flail_fa) * 0.4
	_rot(sk, _bones["upperarm.l"], Vector3.FORWARD, spread * 0.55)
	_rot(sk, _bones["upperarm.r"], Vector3.FORWARD, -spread * 0.55)
	_rot(sk, _bones["lowerarm.l"], Vector3.UP, 0.35)
	_rot(sk, _bones["lowerarm.r"], Vector3.UP, -0.35)
	# crouch: fold forward at the hips, keep the chest up
	_rot(sk, _bones["spine"], Vector3.RIGHT, 0.18 + crouch * 0.25)
	_rot(sk, _bones["chest"], Vector3.RIGHT, -0.08 - crouch * 0.1)
	# fore-aft: the trunk folds toward the nose (or back on the tail)
	var n := nose.normalized()
	var k := Vector3.UP.cross(n).normalized()    # +angle about k tilts up toward the nose
	_rot(sk, _bones["spine"], k, pitch * 0.55)
	_rot(sk, _bones["chest"], k, pitch * 0.45)
	# angulation: legs bank, the chest stays nearer upright, the head level
	_rot(sk, _bones["chest"], n, -lean * 0.3)
	_rot(sk, _bones["head"], n, -lean * 0.45)
	_rot(sk, _bones["head"], k, -pitch * 0.8)
	# arms catch the balance error: thrown back -> the arm span swings
	# nose-up; a fast bank change -> arms go out over the low side
	var swing := -flail_fa * 0.75
	_rot(sk, _bones["upperarm.l"], k, swing)
	_rot(sk, _bones["upperarm.r"], k, swing)
	_rot(sk, _bones["upperarm.l"], n, -flail_bank * 0.6)
	_rot(sk, _bones["upperarm.r"], n, -flail_bank * 0.6)
	_rot(sk, _bones["head"], Vector3.UP, 0.9)   # look along the board (stance is sideways)

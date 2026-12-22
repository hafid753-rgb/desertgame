class_name AglsClimbHandsIK
extends SkeletonModifier3D
## DLC_V3_Climbing NormalClimbing's hand IK, after the climbing state machine
## and its inertialization: ModifyBone ik_hand_l / ik_hand_r to IdleHandIK_L /
## _R (BMM_Replace, component space), then a TwoBoneIK per arm (IKBone
## hand_X, effector the ik_hand_X bone, joint target hand_X's parent where it
## is: the elbow keeps its plane; no stretching; the hand keeps its
## component-space rotation), alpha HandIKAlpha_X through AlphaScaleBiasClamp
## with bInterpResult (FInterpTo, speed 10 both ways).
##
## The owner (AglsClimbing) sets each frame:
##   targets   world goals of the hands (IdleHandIK_X; UpdateHandsIK)
##   alpha_target  HandIKAlpha_L / _R (the pose's Enable_HandIK_X, 0 when the
##             IK ledge is out of reach)
## `pre_ik`: the hands' world positions as the animation had them this frame,
## before the IK (the climbing's fit reads them).

const ARMS := [["LeftUpperArm", "LeftLowerArm", "LeftHand"], ["RightUpperArm", "RightLowerArm", "RightHand"]]
const INTERP := 10.0

var targets := [Vector3.ZERO, Vector3.ZERO]
## No IK ledge: IdleHandIK_X is the hand's own position (UpdateHandsIK reads
## the hand sockets), so the fading IK holds the hands where they are.
var hold := true
var alpha_target := Vector2.ZERO
var alpha := Vector2.ZERO
var pre_ik := [Vector3.ZERO, Vector3.ZERO]
## AGLS's IK retargeter, BlendToSource: the wrists where the source mannequin
## has them in the clip, by Retarget_Hand_L / _R_BlendToSource. Our man's arms
## are shorter: on their angles alone his hands stop under and short of the
## ledge. `source_goals` are in `source_space`'s frame (the capsule).
## Its own instance (`source_only`), after the overlay and the rifle's hands: the
## retargeter is the last thing AGLS does to the arms.
var source_only := false
var source_space: Node3D
var source_goals := [Vector3.ZERO, Vector3.ZERO]
var source_w := Vector2.ZERO
## How far beyond an arm's reach the source goals are (m, below 0: slack) and
## the way there (world), of the arm that lacks most.
var source_lack := 0.0
var source_dir := Vector3.ZERO
const REACH := 0.985           # of the arm's length: not quite straight
var _ids := []
var _cache := AglsPassCache.new()
static var _OFF := OS.get_cmdline_user_args().has("climbhandik=off")   # audit
static var _LOG := OS.get_cmdline_user_args().has("climbhands_log")


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if dt <= 0.0:   # a re-evaluation inside the frame (AglsPassCache)
		_cache.replay(sk)
		return
	_cache.clear()
	if _ids.is_empty():
		for arm in ARMS:
			_ids.append([sk.find_bone(arm[0]), sk.find_bone(arm[1]), sk.find_bone(arm[2])])
	var gx := sk.global_transform
	if source_only:
		_to_source(sk, gx)
		return
	alpha.x = AglsClimbFeetIK.finterp_to(alpha.x, alpha_target.x, dt, INTERP)
	alpha.y = AglsClimbFeetIK.finterp_to(alpha.y, alpha_target.y, dt, INTERP)
	for i in 2:
		pre_ik[i] = gx * AglsPoseHistory.global_pose(sk, int(_ids[i][2])).origin
		if hold:
			targets[i] = pre_ik[i]
	if _OFF or (alpha.x <= 1e-3 and alpha.y <= 1e-3):
		return
	var to_sk := gx.affine_inverse()
	var touched := []
	for i in 2:
		var a := alpha.x if i == 0 else alpha.y
		if a <= 1e-3:
			continue
		var ib: Array = _ids[i]
		var g := []
		for b in ib:
			g.append(AglsPoseHistory.global_pose(sk, b))
		_two_bone(sk, ib, g, to_sk * (targets[i] as Vector3), clampf(a, 0.0, 1.0))
		touched += ib
	_cache.record(sk, touched)
	if _LOG and Engine.get_physics_frames() % 15 == 0:
		var post := [gx * AglsPoseHistory.global_pose(sk, int(_ids[0][2])).origin, gx * AglsPoseHistory.global_pose(sk, int(_ids[1][2])).origin]
		print("CLIMBHANDS alpha %s pre->goal %.1f / %.1f cm, after %.1f / %.1f cm" % [alpha,
			(pre_ik[0] as Vector3).distance_to(targets[0]) * 100.0, (pre_ik[1] as Vector3).distance_to(targets[1]) * 100.0,
			(post[0] as Vector3).distance_to(targets[0]) * 100.0, (post[1] as Vector3).distance_to(targets[1]) * 100.0])


## UE FAnimNode_TwoBoneIK without stretching, in skeleton space: the upper
## and lower arm turned in the arm's own plane (the joint target is the
## elbow where the pose has it) so the hand reaches the goal, blended in by
## alpha; the hand keeps its global rotation.
func _two_bone(sk: Skeleton3D, ib: Array, g: Array, goal: Vector3, alpha_: float) -> void:
	var a: Transform3D = g[0]
	var b: Transform3D = g[1]
	var c: Transform3D = g[2]
	var l1 := a.origin.distance_to(b.origin)
	var l2 := b.origin.distance_to(c.origin)
	var to_goal := goal - a.origin
	var d := clampf(to_goal.length(), absf(l1 - l2) + 1e-4, l1 + l2 - 1e-4)
	var gdir := to_goal.normalized()
	var pole := (b.origin - a.origin) - gdir * (b.origin - a.origin).dot(gdir)
	if pole.length() < 1e-5:
		return
	pole = pole.normalized()
	var ca := clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0)
	var elbow := a.origin + gdir * (l1 * ca) + pole * (l1 * sqrt(1.0 - ca * ca))
	var end := a.origin + gdir * d
	var ra := Quaternion((b.origin - a.origin).normalized(), (elbow - a.origin).normalized())
	var a2 := Transform3D(Basis(ra) * a.basis, a.origin)
	var b_after := a2 * (a.affine_inverse() * b)
	var rb := Quaternion((b_after.basis * (b.basis.inverse() * (c.origin - b.origin))).normalized(), (end - elbow).normalized())
	var b2 := Transform3D(Basis(rb) * b_after.basis, elbow)
	var pa := sk.get_bone_parent(ib[0])
	var pg := AglsPoseHistory.global_pose(sk, pa) if pa >= 0 else Transform3D()
	var la := pg.affine_inverse() * a2
	var lb := a2.affine_inverse() * b2
	var lc := b2.affine_inverse() * c   # the hand keeps its global rotation
	sk.set_bone_pose_rotation(ib[0], sk.get_bone_pose_rotation(ib[0]).slerp(la.basis.get_rotation_quaternion(), alpha_))
	sk.set_bone_pose_rotation(ib[1], sk.get_bone_pose_rotation(ib[1]).slerp(lb.basis.get_rotation_quaternion(), alpha_))
	sk.set_bone_pose_rotation(ib[2], sk.get_bone_pose_rotation(ib[2]).slerp(lc.basis.get_rotation_quaternion(), alpha_))


func _to_source(sk: Skeleton3D, gx: Transform3D) -> void:
	source_dir = Vector3.ZERO
	var touched := []
	for i in 2:
		if source_space == null or source_w[i] <= 1e-3:
			continue
		var g := []
		for b in _ids[i]:
			g.append(AglsPoseHistory.global_pose(sk, b))
		var a := (g[0] as Transform3D).origin
		var b := (g[1] as Transform3D).origin
		var c := (g[2] as Transform3D).origin
		var goal := source_space.global_transform * (source_goals[i] as Vector3)
		var arm := goal - gx * a
		var lack := arm.length() - ((gx.basis * (b - a)).length() + (gx.basis * (c - b)).length()) * REACH
		if source_dir == Vector3.ZERO or lack > source_lack:
			source_lack = lack
			source_dir = arm.normalized()
		_two_bone(sk, _ids[i], g, gx.affine_inverse() * goal, clampf(source_w[i], 0.0, 1.0))
		touched += _ids[i]
	if not touched.is_empty():
		_cache.record(sk, touched)

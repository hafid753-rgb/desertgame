class_name AglsHandsIK
extends SkeletonModifier3D
## AGLS's CMC_HandsIK_Global Control Rig as DLC_V3_Climbing runs it in the
## short ledge-jump state (TransitionForShortDistance / PlayAnimWithIK,
## decoded in docs/AGENT_HANDOFF.md): one Full Body IK (AglsPBIK) pulls the
## reaching hand (left when MovingDirection is left, else right) onto
## TransitionHandIK_X while Pelvis, the other hand and Foot_L stay where the
## animation has them; the reaching hand keeps the animation's rotation
## (Effector rotation = CachedHand_X). Alpha: curve CMC-Hands_IK, clamped to
## at most 0.9 (AlphaScaleBiasClamp ClampMax 0.9).
##
## TransitionHandIK_X = ConvertLedgeTransformToHandIK(the target ledge's X
## point, UpOffset HandsConstOffsetZ 7 cm (+ RootOffset_Z, 0 here), forward
## offset -4 cm left / HandRightOffsetF -7 cm right): location - up x up
## offset + forward x forward offset, the point's rotation.

const ALPHA_MAX := 0.9
const UP_OFFSET := 0.07
const FWD_OFFSET := [-0.04, -0.07]

## Set by the climbing: the target ledge (AglsLedges dict), which hand
## (0 left, 1 right), the alpha this frame. Inactive with alpha 0.
var target_ledge := {}
var hand := 0
var alpha := 0.0

var _ik := AglsPBIK.new()
var _set_for := -1
var _b := {}


func _goal_world() -> Vector3:
	var pt: Dictionary = target_ledge["left" if hand == 0 else "right"]
	var fwd: Vector3 = AglsTrace.normal_to_vector(pt["normal"])
	return (pt["location"] as Vector3) - Vector3.UP * UP_OFFSET + fwd * float(FWD_OFFSET[hand])


func _process_modification() -> void:
	var sk := get_skeleton()
	if sk == null or alpha <= 1e-3 or target_ledge.is_empty():
		return
	if _b.is_empty():
		for n in ["Hips", "LeftHand", "RightHand", "LeftFoot"]:
			_b[n] = sk.find_bone(n)
	var reach: int = _b["LeftHand" if hand == 0 else "RightHand"]
	var other: int = _b["RightHand" if hand == 0 else "LeftHand"]
	if _set_for != hand:
		_ik.setup(sk, _b["Hips"], [reach, _b["Hips"], other, _b["LeftFoot"]])
		_set_for = hand
	var g := {}
	for i in sk.get_bone_count():
		g[i] = AglsPoseHistory.global_pose(sk, i)
	var goal: Transform3D = g[reach]
	goal.origin = sk.global_transform.affine_inverse() * _goal_world()
	var out := _ik.solve(g, [[reach, goal, 1.0, 1.0], [_b["Hips"], g[_b["Hips"]], 1.0, 1.0],
		[other, g[other], 1.0, 1.0], [_b["LeftFoot"], g[_b["LeftFoot"]], 1.0, 1.0]])
	var a := clampf(alpha, 0.0, ALPHA_MAX)
	# the rig's output as locals (parents first), blended with the input
	# locals by alpha (the Control Rig node's alpha works in local space)
	for i in sk.get_bone_count():
		if not out.has(i):
			continue
		var p := sk.get_bone_parent(i)
		var pg: Transform3D = out[p] if out.has(p) else (g[p] if p >= 0 else Transform3D())
		var loc: Transform3D = pg.affine_inverse() * (out[i] as Transform3D)
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(loc.basis.get_rotation_quaternion(), a))
		if p < 0 or i == _b["Hips"]:
			sk.set_bone_pose_position(i, sk.get_bone_pose_position(i).lerp(loc.origin, a))
	if OS.get_cmdline_user_args().has("handsik_log"):
		var fin := sk.global_transform * AglsPoseHistory.global_pose(sk, reach).origin
		var before := sk.global_transform * (g[reach] as Transform3D).origin
		print("HANDSIK hand %d alpha %.2f goal err before %.1f cm after %.1f cm" % [hand, a, before.distance_to(_goal_world()) * 100.0, fin.distance_to(_goal_world()) * 100.0])

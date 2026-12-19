class_name AglsCrawlIK
extends SkeletonModifier3D
## AGLS's crawling IK layer (ALS_IK_Control_Crawl): the Control Rig
## ALS_CrawlingFullBodyIK, ported node for node from its RigVM graph
## (decoded: docs/agls_graphs/rig_ALS_CrawlingFullBodyIK.txt; the virtual
## bones from ALS_Mannequin_Skeleton). All in world space, metres; "up" is
## the root bone's up (UE: component Z).
##
## Forwards Solve, in Sequence order:
##  A  ik_hand_l_ctrl = VB ik_hand_l_ground (= ik_hand_l), ik_hand_r_ctrl =
##     VB ik_hand_r_ground (= hand_r), spine_03_ctrl = spine_03.
##  B-F  per limb, TryFindBestBoneOffset -> ApplyInterpolationToIK ->
##     ProcessRelativeOffset (table LIMBS: the traced bone, BoneHeight,
##     TraceRadius, TracingOffsetUp / Down):
##     - TryFindBestBoneOffset: a sphere trace (TraceTypeQuery1) from the bone
##       + up x OffsetUp to the bone - up x OffsetDown. On a hit:
##       NewOffset = |bone - hit| (signed: + when the bone is above the hit)
##       - BoneHeight - Clamp(|distance of (bone - up x BoneHeight) to the
##       root's ground plane|, 0, 70 cm); the normal is the hit normal. No
##       hit: offset 0, normal 0. (The trace direction comes from two Aim
##       Math nodes with constant inputs: Z aimed at Y, axis Y, inverted =
##       up; the plane is the root's, normal Z.)
##     - ApplyInterpolationToIK: the offset by Spring Interpolate (Strength 3,
##       CriticalDamping 1, TargetVelocityAmount 0.02), the normal by Spring
##       Interpolate (Strength 8, CriticalDamping 1); Strength is the undamped
##       frequency in Hz (FMath::SpringDamper).
##     - ProcessRelativeOffset (Weight): the control moves down the root's up
##       by the offset (Offset Transform, weighted), then is turned by the
##       rotation taking the root's up onto the normal (Aim Math, Primary
##       axis Z -> CurHitNormal; Set Transform, weighted).
##  G  Full Body IK (root pelvis; Iterations 15, SubIterations 2, MaxAngle
##     30, OverRelaxation 1.3, no stretch, root PrePull): effectors foot_l /
##     foot_r at VB ik_foot_X_Offset (chain depth 4, strength FootAlpha_X),
##     hand_l / hand_r at ik_hand_X_ctrl (position, rotation and strength =
##     WeightHand_X), spine_03 at spine_03_ctrl.
## Weights: FootAlpha_X = 1 - Disable_FootIK_X; WeightHand_X =
## Remap(Layering_Arm_X x PullinStrength_HandX (1), 0..0.25 -> 1..0) x
## (1 - DisableCrawlHandIK_X); the spine's weight = (FootAlpha_L +
## FootAlpha_R) x 0.5.
##
## Stand-ins (the man has no IK bones): ik_foot_l/r -> LeftFoot / RightFoot
## (in AGLS's 33 crawling clips they are within 0.3-2.5 cm of foot_l/r,
## tools/audit/crawl_ik_bones.gd), ik_hand_l -> LeftHand (1-4 cm).
## The layer is linked (alpha 1) while BasePose_Crawl > 0.5
## (AGLS_PlayerAnimBP LinkSkeletalControlGraph); a newly linked layer is a
## new instance, so the springs start from zero.

const CM := 0.01
## [traced bone, controlled bone, BoneHeight, TraceRadius, OffsetUp, OffsetDown] (cm)
const LIMBS := {
	"foot_l": ["LeftFoot", "LeftFoot", 17.0, 2.0, 20.0, 50.0],
	"foot_r": ["RightFoot", "RightFoot", 21.0, 2.0, 20.0, 50.0],
	"hand_l": ["LeftHand", "LeftHand", 2.0, 2.0, 25.0, 36.0],
	"hand_r": ["RightHand", "RightHand", 3.0, 2.0, 25.0, 36.0],
	"spine": ["UpperChest", "UpperChest", 15.0, 8.0, 25.0, 30.0],
}
const PLANE_CLAMP := 70.0
const OFFSET_STRENGTH := 3.0
const OFFSET_TARGET_VEL := 0.02
const NORMAL_STRENGTH := 8.0
const PULLIN_STRENGTH := 1.0    # PullinStrength_HandR / _HandL (rig defaults)

## Set by the owner every frame.
var alpha := 0.0
var trace: AglsTrace
var curves := {}                # Disable_FootIK_L/R, DisableCrawlHandIK_L/R (lower case keys)
var layering_arm := [0.0, 0.0]  # Layering_Arm_L, Layering_Arm_R of the pose (overlay)

var debug := {}
var _ik := AglsPBIK.new()
var _ids := {}
var _linked := false
var _state := {}                # limb -> {off, off_v, prev_target, nrm, nrm_v}


func _ready() -> void:
	_ik.iterations = 15
	_ik.sub_iterations = 2
	_ik.max_angle = deg_to_rad(30.0)
	_ik.over_relaxation = 1.3
	for k in LIMBS:
		_state[k] = {"off": 0.0, "off_v": 0.0, "prev_target": INF, "nrm": Vector3.ZERO, "nrm_v": Vector3.ZERO}


func _c(n: String) -> float:
	return float(curves.get(n, 0.0))


## FMath::SpringDamper, critically damped (DampingRatio 1) closed form:
## [value, rate] after dt toward a target moving at target_rate.
static func spring_damper(x, v, goal, goal_rate, dt: float, hz: float) -> Array:
	var w := TAU * hz
	var c = goal + goal_rate * (2.0 / w)
	var j0 = x - c
	var j1 = v + j0 * w
	var e := exp(-w * dt)
	return [e * (j0 + j1 * dt) + c, e * (v - j1 * w * dt)]


func _trace_offset(pos: Vector3, up: Vector3, root: Vector3, l: Array) -> Array:
	var bh: float = l[2] * CM
	var hit := trace.sphere(pos + up * (l[4] * CM), pos - up * (l[5] * CM), l[3] * CM)
	if not hit["hit"]:
		return [0.0, Vector3.ZERO]
	var impact: Vector3 = hit["impact"]
	var d := pos.distance_to(impact) * (1.0 if (pos - impact).dot(up) >= 0.0 else -1.0)
	var plane := absf((pos - up * bh - root).dot(up))
	return [d - bh - clampf(plane, 0.0, PLANE_CLAMP * CM), hit["normal"]]


var _cache := AglsPassCache.new()


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk != null and dt <= 0.0:   # a re-evaluation inside the frame (AglsPassCache)
		_cache.replay(sk)
		return
	_cache.clear()
	if sk == null or alpha <= 1e-3 or trace == null:
		_linked = false
		return
	if not _linked:
		_linked = true
		for k in LIMBS:
			_state[k] = {"off": 0.0, "off_v": 0.0, "prev_target": INF, "nrm": Vector3.ZERO, "nrm_v": Vector3.ZERO}
	if _ids.is_empty():
		for n in ["Root", "Hips", "LeftFoot", "RightFoot", "LeftHand", "RightHand", "UpperChest"]:
			_ids[n] = sk.find_bone(n)
		_ik.setup(sk, _ids["Hips"], [_ids["LeftFoot"], _ids["RightFoot"], _ids["LeftHand"], _ids["RightHand"], _ids["UpperChest"]])
	var gx := sk.global_transform
	var g := {}
	for i in sk.get_bone_count():
		g[i] = AglsPoseHistory.global_pose(sk, i)
	# the root bone (UE root = the component; the man has no Root bone: the
	# skeleton node, at the capsule's floor, is the component)
	var root_w := gx * (g[_ids["Root"]] as Transform3D) if _ids["Root"] >= 0 else gx
	var up := root_w.basis.y.normalized()
	var fa_l := 1.0 - _c("disable_footik_l")
	var fa_r := 1.0 - _c("disable_footik_r")
	var wh_l := remap(clampf(layering_arm[0] * PULLIN_STRENGTH, 0.0, 0.25), 0.0, 0.25, 1.0, 0.0) * (1.0 - _c("disablecrawlhandik_l"))
	var wh_r := remap(clampf(layering_arm[1] * PULLIN_STRENGTH, 0.0, 0.25), 0.0, 0.25, 1.0, 0.0) * (1.0 - _c("disablecrawlhandik_r"))
	var weight := {"foot_l": fa_l, "foot_r": fa_r, "hand_l": wh_l, "hand_r": wh_r, "spine": (fa_l + fa_r) * 0.5}
	var ctrl := {}
	for k in LIMBS:
		var l: Array = LIMBS[k]
		var t_w: Transform3D = gx * (g[_ids[l[1]]] as Transform3D)
		var r := _trace_offset((gx * (g[_ids[l[0]]] as Transform3D)).origin, up, root_w.origin, l)
		var st: Dictionary = _state[k]
		var tgt: float = r[0]
		var tv := 0.0 if st["prev_target"] == INF else (tgt - float(st["prev_target"])) / dt * OFFSET_TARGET_VEL
		st["prev_target"] = tgt
		var so := spring_damper(float(st["off"]), float(st["off_v"]), tgt, tv, dt, OFFSET_STRENGTH)
		st["off"] = so[0]
		st["off_v"] = so[1]
		var sn := spring_damper(st["nrm"] as Vector3, st["nrm_v"] as Vector3, r[1] as Vector3, Vector3.ZERO, dt, NORMAL_STRENGTH)
		st["nrm"] = sn[0]
		st["nrm_v"] = sn[1]
		# ProcessRelativeOffset
		var w: float = weight[k]
		var basis_q := t_w.basis.get_rotation_quaternion()
		t_w.origin = t_w.origin.lerp(t_w.origin - up * float(st["off"]), w)
		var n: Vector3 = st["nrm"]
		if n.length() > 1e-4:
			var turned := (Quaternion(up, n.normalized()) * basis_q).normalized()
			basis_q = basis_q.slerp(turned, w)
		ctrl[k] = Transform3D(Basis(basis_q), t_w.origin)
		debug[k] = [tgt, float(st["off"]), w]
	var to_sk := gx.affine_inverse()
	var eff := []
	for e in [["foot_l", "LeftFoot", 1.0, fa_l], ["foot_r", "RightFoot", 1.0, fa_r],
			["hand_l", "LeftHand", wh_l, wh_l], ["hand_r", "RightHand", wh_r, wh_r], ["spine", "UpperChest", 1.0, 1.0]]:
		var b: int = _ids[e[1]]
		var goal: Transform3D = to_sk * (ctrl[e[0]] as Transform3D)
		goal.basis = goal.basis.orthonormalized()
		eff.append([b, goal, e[2], e[2], e[3]])
	var out := _ik.solve(g, eff)
	# reach: how far each effector ended from its goal (m, world)
	var sc := gx.basis.get_scale().x
	for i in eff.size():
		var k: String = ["foot_l", "foot_r", "hand_l", "hand_r", "spine"][i]
		(debug[k] as Array).append(((out[eff[i][0]] as Transform3D).origin.distance_to((eff[i][1] as Transform3D).origin)) * sc)
	if OS.get_cmdline_user_args().has("crawlik_rot") and (Engine.get_process_frames() % 15 == 0 or OS.get_cmdline_user_args().has("everyframe")):
		var line := "CRAWLIKROT up %s nl %s nsp %s |" % [up, (_state["foot_l"]["nrm"] as Vector3), (_state["spine"]["nrm"] as Vector3)]
		for bi in out:
			var d := rad_to_deg((g[bi] as Transform3D).basis.get_rotation_quaternion().angle_to((out[bi] as Transform3D).basis.get_rotation_quaternion()))
			var dp := (g[bi] as Transform3D).origin.distance_to((out[bi] as Transform3D).origin) * 100.0 * sc
			if d > 3.0 or dp > 3.0:
				line += " %s %.0fdeg %.1fcm" % [sk.get_bone_name(bi), d, dp]
		print(line)
	if OS.get_cmdline_user_args().has("crawlik_log") and Engine.get_process_frames() % 15 == 0:
		var line := "CRAWLIKLOG"
		for i in eff.size():
			var e: Array = eff[i]
			var inp: Vector3 = (g[e[0]] as Transform3D).origin
			var gl: Vector3 = (e[1] as Transform3D).origin
			var o: Vector3 = (out[e[0]] as Transform3D).origin
			line += "  %s tgt %.1f off %.1f goal-in %.1f out-goal %.1f" % [["fl", "fr", "hl", "hr", "sp"][i], debug[["foot_l", "foot_r", "hand_l", "hand_r", "spine"][i]][0] * 100.0,
				debug[["foot_l", "foot_r", "hand_l", "hand_r", "spine"][i]][1] * 100.0, gl.distance_to(inp) * 100.0 * gx.basis.get_scale().x, o.distance_to(gl) * 100.0 * gx.basis.get_scale().x]
		print(line)
	# the rig's output as locals (parents first), blended with the input by
	# the node's alpha (local space)
	for i in sk.get_bone_count():
		if not out.has(i):
			continue
		var p := sk.get_bone_parent(i)
		var pg: Transform3D = out[p] if out.has(p) else (g[p] if p >= 0 else Transform3D())
		var loc: Transform3D = pg.affine_inverse() * (out[i] as Transform3D)
		sk.set_bone_pose_rotation(i, sk.get_bone_pose_rotation(i).slerp(loc.basis.get_rotation_quaternion(), alpha))
		if i == _ids["Hips"]:
			sk.set_bone_pose_position(i, sk.get_bone_pose_position(i).lerp(loc.origin, alpha))
	_cache.record(sk, out.keys())

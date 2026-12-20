class_name AglsClimbFeetIK
extends SkeletonModifier3D
## AGLS's climbing feet (AGLS_PlayerDefaultIK_Layer: the event graph's
## ManualProcessFootsIK_ForClimbing / SetFootOffsetsInClimbing /
## FindOnlyIKPointInClimbing, the library's "Climbing Foot IKTrace" and its
## C++ UHelpfulFunctionsBPLibrary::ClimbingFootIK, then the anim graph's
## FootsIK_ClimbingMode). Decoded: docs/agls_graphs/climb_feet_layer_kismet.txt,
## climb_foot_iktrace_kismet.txt; AGENT_HANDOFF §4-pre.
##
## Per foot, while BasePose_CMC_Climbing >= 0.4 (and not a narrow floor):
##  - Enable_FootIK_X > 0: from (foot x/z, root height + 35 cm - Trace Up
##    Offset) ClimbingFootIK traces along the character's forward: an 18 cm
##    sphere from 8 to 46 cm out, then two line traces (-12 .. +6 cm along
##    the forward) beside the impact, kept when the surface faces the trace
##    (normal . forward < -0.65); then a two-bone reach clamp (no stretch)
##    from the thigh. The foot's target offset = (impact + normal x 6 +
##    normal x 13.5 + up x 13.5) - (origin + up x 13.5), approached by
##    VInterpTo 15 (moving down) / 10.
##  - Enable_FootIK_X <= 0: offset 0, not detected.
##  ClimbFootsIK_Alpha: FInterpTo_Constant toward "both feet detected" at
##  Lerp(10, 0.2, CMC-CornerAlpha) while Enable_FootIK_L + _R > 0.6.
## Below BasePose_CMC_Climbing 0.4 only the detection runs
## (FindOnlyIKPointInClimbing: the same trace from root height - Trace Up
## Offset, no offsets).
## Locomotion_ControlIK blends the layer in by SetClimbProcessAlpha
## (BasePose_CMC_Climbing x (1 - CMC-NarrowFloorAlpha), clamped).
## Output: each foot moved by its offset x Enable_FootIK_X (ModifyBone on VB
## ik_foot_X_Offset, additive, world space), the leg solved onto it (two-bone
## IK, the knee kept in its plane), blended in by the rig alpha (alpha x
## (1 - BasePose_Ladder)) through the layer's TwoWayBlend (interp 8 up, 4
## down).
## Not ported: the rotation offsets (RInterpTo 30; ~0 on vertical walls), the
## knee-target nudges (VB ik_knee_target_X ±(20, 30) cm) and the rig's Full
## Body IK pass; pickaxe and rope-swing variants.

const CM := 0.01
## [foot bone, thigh, calf, TraceRightOffsetScale, Trace Up Offset (cm)]
const FEET := [["LeftFoot", "LeftUpperLeg", "LeftLowerLeg", 6.0, 6.0, "l"],
	["RightFoot", "RightUpperLeg", "RightLowerLeg", -6.0, 2.0, "r"]]

## Set by the owner every frame.
var trace: AglsTrace
var forward := Vector3.FORWARD        # the character's forward (world)
var curves := {}                      # enable_footik_l/r, basepose_cmc_climbing, cmc-narrowflooralpha, cmc-corneralpha, basepose_ladder
var running := false                  # a clip carrying these curves is playing

var climb_alpha := 0.0                # ClimbFootsIK_Alpha
var blend := 0.0                      # the TwoWayBlend's interpolated alpha (GetClimbingFootsIK_RigAlpha)
var weight := 0.0                     # what reaches the pose: blend x SetClimbProcessAlpha
var offset := [Vector3.ZERO, Vector3.ZERO]
var detected := [false, false]
var debug := {}
var _cache := AglsPassCache.new()
static var _LOG := OS.get_cmdline_user_args().has("climbfeet_log")
static var _OFF := OS.get_cmdline_user_args().has("climbfeet=off")   # audit


func _c(n: String) -> float:
	return float(curves.get(n, 0.0))


## UHelpfulFunctionsBPLibrary::ClimbingFootIK (UpOffset 0, radius 18, trace
## length (8, 46)): [hit, location, normal].
func _foot_trace(origin: Vector3, dir: Vector3, up: Vector3) -> Array:
	var ts := origin + dir * (8.0 * CM)
	var te := origin + dir * (46.0 * CM)
	var h := trace.sphere(ts, te, 18.0 * CM)
	if not h["hit"]:
		return [false, origin, dir]
	var impact: Vector3 = h["impact"]
	var line := (te - ts).normalized()
	var mid := (ts + te) * 0.5
	var look_start := mid + line * (impact - mid).dot(line)
	# DistancePointToLine: |y| + |z| of the impact in the line's frame (cm)
	var perp := impact - look_start
	var side := line.cross(up).normalized()
	var dist_cm := (absf(perp.dot(side)) + absf(perp.dot(side.cross(line).normalized()))) / CM
	var rel := clampf(dist_cm * 10.0, 2.0, 5.0) * CM if dist_cm > 0.5 else 0.0
	var away := (impact - look_start).normalized() if (impact - look_start).length() > 1e-6 else Vector3.ZERO
	for i in 2:
		var p := impact + away * rel * (1.0 if i == 0 else -1.0)
		var l := trace.line(p - dir * (12.0 * CM), p + dir * (6.0 * CM))
		if not l["hit"]:
			continue
		var n: Vector3 = l["normal"]
		if n.dot(up) > 0.85 and (l["impact"] as Vector3).dot(up) < origin.dot(up):
			continue      # the floor-step branch never returns in AGLS (its floor hit is never filled)
		if n.dot(dir) < -0.65:
			return [true, l["impact"], n]
	return [false, origin, dir]


## K2_TwoBoneIK with no stretch: the end clamped to the leg's reach.
static func _reach(root: Vector3, joint: Vector3, end: Vector3, goal: Vector3) -> Vector3:
	var reach := root.distance_to(joint) + joint.distance_to(end)
	var v := goal - root
	return root + v.limit_length(reach)


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk != null and dt <= 0.0:   # a re-evaluation inside the frame (AglsPassCache)
		_cache.replay(sk)
		return
	_cache.clear()
	if sk == null or trace == null or _OFF:
		return
	var target_blend := 0.0
	var gx := sk.global_transform
	var up := gx.basis.y.normalized()
	var root := gx.origin
	var dir := forward.normalized()
	if running:
		var cmc := _c("basepose_cmc_climbing")
		var full := cmc >= 0.4 and _c("cmc-narrowflooralpha") <= 0.8
		var en := [_c("enable_footik_l"), _c("enable_footik_r")]
		for i in 2:
			var f: Array = FEET[i]
			var foot := gx * AglsPoseHistory.global_pose(sk, sk.find_bone(f[0]))
			var thigh := gx * AglsPoseHistory.global_pose(sk, sk.find_bone(f[1]))
			var calf := gx * AglsPoseHistory.global_pose(sk, sk.find_bone(f[2]))
			if full and float(en[i]) > 0.0:
				var org := foot.origin - up * foot.origin.dot(up) + up * (root.dot(up) + (35.0 - float(f[4])) * CM)
				var r := _foot_trace(org, dir, up)
				var tgt: Vector3 = offset[i]
				if r[0]:
					var n: Vector3 = r[2]
					var hit := _reach(thigh.origin, calf.origin, foot.origin, r[1] as Vector3)
					var nup := (up - n * n.dot(up)).normalized() if absf(n.dot(up)) < 0.99 else up
					var imp := hit + n * (6.0 * CM)
					tgt = (imp + n * (13.5 * CM) + nup * (13.5 * CM)) - (org + up * (13.5 * CM))
					detected[i] = true
				else:
					detected[i] = false
				var speed := 15.0 if (offset[i] as Vector3).dot(up) > tgt.dot(up) else 10.0
				offset[i] = AglsClimbFeetIK.vinterp_to(offset[i], tgt, dt, speed)
			elif full:
				offset[i] = Vector3.ZERO
				detected[i] = false
			else:
				var org2 := foot.origin - up * foot.origin.dot(up) + up * (root.dot(up) - float(f[4]) * CM)
				detected[i] = _foot_trace(org2, dir, up)[0]
		if float(en[0]) + float(en[1]) > 0.6 or not full:
			var sp := lerpf(10.0, 0.2, _c("cmc-corneralpha"))
			climb_alpha = move_toward(climb_alpha, 1.0 if detected[0] and detected[1] else 0.0, sp * dt)
		target_blend = lerpf(climb_alpha, 0.0, _c("basepose_ladder"))
	else:
		climb_alpha = 0.0
		offset = [Vector3.ZERO, Vector3.ZERO]
		detected = [false, false]
	# the TwoWayBlend's interpolated alpha (FInterpTo 8 up / 4 down)
	blend = AglsClimbFeetIK.finterp_to(blend, target_blend, dt, 8.0 if target_blend > blend else 4.0)
	debug = {"alpha": climb_alpha, "blend": blend, "off_l": offset[0], "off_r": offset[1], "det": detected.duplicate()}
	if running and _LOG:
		print("CLIMBFEET cmc=%.2f en=%.2f/%.2f alpha=%.2f blend=%.2f w=%.2f off_l=%s off_r=%s det=%s" % [_c("basepose_cmc_climbing"), _c("enable_footik_l"), _c("enable_footik_r"), climb_alpha, blend, weight, offset[0], offset[1], detected])
	# SetClimbProcessAlpha: Locomotion_ControlIK's blend into the climbing
	# layer = clamp(BasePose_CMC_Climbing x (1 - CMC-NarrowFloorAlpha), 0, 1)
	var process := clampf(_c("basepose_cmc_climbing") * (1.0 - _c("cmc-narrowflooralpha")), 0.0, 1.0) if running else 0.0
	weight = blend * process
	debug["weight"] = weight
	if weight <= 1e-3:
		return
	var en2 := [_c("enable_footik_l"), _c("enable_footik_r")]
	var to_sk := gx.affine_inverse()
	var touched := []
	for i in 2:
		var w := clampf(float(en2[i]), 0.0, 1.0)
		var off: Vector3 = offset[i]
		if w <= 1e-3 or off.length() < 1e-5:
			continue
		var f: Array = FEET[i]
		var ib := [sk.find_bone(f[1]), sk.find_bone(f[2]), sk.find_bone(f[0])]
		var g := []
		for b in ib:
			g.append(AglsPoseHistory.global_pose(sk, b))
		var goal: Vector3 = (g[2] as Transform3D).origin + to_sk.basis * (off * w)
		_two_bone(sk, ib, g, goal, weight)
		touched += ib
	_cache.record(sk, touched)


## Two-bone IK in skeleton space (UE TwoBoneIK, no stretch): the thigh and
## calf turned in the leg's own plane so the foot reaches the goal; the
## result blended in by alpha. The foot keeps its global rotation.
func _two_bone(sk: Skeleton3D, ib: Array, g: Array, goal: Vector3, alpha: float) -> void:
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
	var knee := a.origin + gdir * (l1 * ca) + pole * (l1 * sqrt(1.0 - ca * ca))
	var end := a.origin + gdir * d
	var ra := Quaternion((b.origin - a.origin).normalized(), (knee - a.origin).normalized())
	var a2 := Transform3D(Basis(ra) * a.basis, a.origin)
	var b_after := a2 * (a.affine_inverse() * b)
	var rb := Quaternion((b_after.basis * (b.basis.inverse() * (c.origin - b.origin))).normalized(), (end - knee).normalized())
	var b2 := Transform3D(Basis(rb) * b_after.basis, knee)
	var pa := sk.get_bone_parent(ib[0])
	var pg := AglsPoseHistory.global_pose(sk, pa) if pa >= 0 else Transform3D()
	var la := pg.affine_inverse() * a2
	var lb := a2.affine_inverse() * b2
	var lc := b2.affine_inverse() * c   # the foot keeps its global rotation
	sk.set_bone_pose_rotation(ib[0], sk.get_bone_pose_rotation(ib[0]).slerp(la.basis.get_rotation_quaternion(), alpha))
	sk.set_bone_pose_rotation(ib[1], sk.get_bone_pose_rotation(ib[1]).slerp(lb.basis.get_rotation_quaternion(), alpha))
	sk.set_bone_pose_rotation(ib[2], sk.get_bone_pose_rotation(ib[2]).slerp(lc.basis.get_rotation_quaternion(), alpha))


static func vinterp_to(cur: Vector3, tgt: Vector3, dt: float, speed: float) -> Vector3:
	var d := tgt - cur
	if d.length_squared() < 1e-8:
		return tgt
	return cur + d * clampf(dt * speed, 0.0, 1.0)


static func finterp_to(cur: float, tgt: float, dt: float, speed: float) -> float:
	var d := tgt - cur
	if absf(d) < 1e-6:
		return tgt
	return cur + d * clampf(dt * speed, 0.0, 1.0)


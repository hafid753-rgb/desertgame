class_name AglsStrideWarp
extends SkeletonModifier3D
## UE's Stride Warping as AGLS_PlayerAnimBP sets it (AnimGraphNode_StrideWarping_0
## inside the MotionMatching blend stack graph, decoded in docs/AGENT_HANDOFF.md):
## Mode Graph, LocomotionSpeed = SpeedC (the capsule's speed), StrideScale =
## LocomotionSpeed / the pose's root-motion speed, StrideScaleModifier clamp
## [0, 1] with FInterpTo up 8 / down 10, alpha = 1 - clamp(Disable_FootIK_L +
## Disable_FootIK_R) while Grounded through AlphaScaleBiasClamp interp 6 / 12,
## MinRootMotionSpeedThreshold 10 cm/s.
##
## Each foot moves along the stride direction (the root motion's) by
## (scale - 1) x its offset from the IK foot root (the component origin) along
## that direction; the leg is re-solved two-bone with the knee kept in its
## FK bend plane and the foot's rotation kept. The scale is clamped to at
## most 1, so strides only shorten and the legs never over-extend: UE's
## pelvis pull-down solver (left at its defaults in AGLS) has nothing to
## pull. Its job the other way round is done instead (_lift): the hips rise
## until a leg is back at its clip length. Runs once on the blended pose (UE
## runs it per blend-stack player) before Orientation Warping, as in AGLS's
## graph.

const MIN_ROOT_SPEED := 0.10          # MinRootMotionSpeedThreshold 10 cm/s
const SCALE_UP := 8.0                 # StrideScaleModifier InterpSpeedIncreasing
const SCALE_DOWN := 10.0              # InterpSpeedDecreasing (default)
const ALPHA_UP := 6.0                 # AlphaScaleBiasClamp InterpSpeedIncreasing
const ALPHA_DOWN := 12.0              # InterpSpeedDecreasing

## Set each frame by the model: capsule speed (m/s), the pose's root-motion
## velocity in skeleton space (m/s), the alpha target.
var locomotion_speed := 0.0
var root_velocity := Vector3.ZERO
var alpha_target := 0.0
var stride_scale := 1.0
var alpha := 0.0
var _dir := Vector3.ZERO     # the last root-motion direction above the threshold
var _legs := []
var _hips := -1
## The hips' rise this frame (skeleton space).
var lift := 0.0


static func _interp(cur: float, target: float, up: float, down: float, dt: float) -> float:
	var sp := up if target > cur else down
	return cur + (target - cur) * clampf(dt * sp, 0.0, 1.0)


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _legs.is_empty():
		for side in ["Left", "Right"]:
			_legs.append([sk.find_bone(side + "UpperLeg"), sk.find_bone(side + "LowerLeg"), sk.find_bone(side + "Foot")])
		_hips = sk.find_bone("Hips")
	lift = 0.0
	var rv := Vector3(root_velocity.x, 0.0, root_velocity.z)
	var target := 1.0
	if rv.length() >= MIN_ROOT_SPEED:
		target = clampf(locomotion_speed / rv.length(), 0.0, 1.0)
		_dir = rv.normalized()
	stride_scale = _interp(stride_scale, target, SCALE_UP, SCALE_DOWN, dt)
	alpha = _interp(alpha, alpha_target, ALPHA_UP, ALPHA_DOWN, dt)
	var s := lerpf(1.0, stride_scale, clampf(alpha, 0.0, 1.0))
	# under the threshold the scale eases back to 1 (StrideScaleModifier's
	# interp) along the last root-motion direction: cut there, a stop whose
	# capsule had halted (scale 0) snapped the planted foot 21 cm back
	if absf(s - 1.0) < 1e-3 or _dir == Vector3.ZERO:
		return
	var dir := _dir
	var legs := []      # [leg, hip, knee, foot, target]
	for leg in _legs:
		if leg[0] < 0 or leg[1] < 0 or leg[2] < 0:
			continue
		var f := AglsPoseHistory.global_pose(sk, leg[2])
		var off := f.origin
		var along := Vector3(off.x, 0.0, off.z).dot(dir)
		legs.append([leg, AglsPoseHistory.global_pose(sk, leg[0]), AglsPoseHistory.global_pose(sk, leg[1]), f,
			f.origin + dir * (s - 1.0) * along])
	lift = _lift(legs)
	var up := Vector3.UP * lift
	if lift > 0.0 and _hips >= 0:
		var hp := sk.get_bone_parent(_hips)
		var pb := AglsPoseHistory.global_pose(sk, hp).basis if hp >= 0 else Basis()
		sk.set_bone_pose_position(_hips, sk.get_bone_pose_position(_hips) + pb.inverse() * up)
	for l in legs:
		_two_bone(sk, l[0], (l[1] as Transform3D).translated(up), (l[2] as Transform3D).translated(up),
			(l[3] as Transform3D).translated(up), l[4])


## UE's pelvis solver (FIKFootPelvisPullDownSolver) pulls the hips down until
## the warped feet are within each leg's FK length. The scale here only
## shortens strides, so the solver has nothing to do. The opposite case, a
## foot closer than its clip length, is left to the knees: they took the
## whole shortening, an 18 deg deeper bend walking at a 0.4 stick (a
## crouched walk). So the hips rise until a leg is back at its clip length
## (hip to ankle), as much as the leg that needs the least allows, so no
## leg is ever longer than in the clip. That flattens the bob at double
## support, as a slow walker's legs stay long.
static func _lift(legs: Array) -> float:
	var rise := INF
	for l in legs:
		var h: Vector3 = (l[1] as Transform3D).origin
		var fk := h.distance_to((l[3] as Transform3D).origin)
		var t: Vector3 = l[4]
		var hv := Vector2(h.x - t.x, h.z - t.z).length()
		if hv >= fk:
			return 0.0
		rise = minf(rise, sqrt(fk * fk - hv * hv) - (h.y - t.y))
	return clampf(rise, 0.0, 0.15) if rise != INF else 0.0


## Two-bone IK: thigh and shin turned so the foot reaches t, the knee kept in
## the FK bend plane, the foot's global rotation kept.
func _two_bone(sk: Skeleton3D, leg: Array, h: Transform3D, k: Transform3D, f: Transform3D, t: Vector3) -> void:
	var a := h.origin.distance_to(k.origin)
	var b := k.origin.distance_to(f.origin)
	var ht := t - h.origin
	var d := clampf(ht.length(), absf(a - b) + 1e-4, a + b - 1e-4)
	var dir := ht.normalized()
	# the bend plane's pole: the knee's offset from the hip-foot line
	var hf := (f.origin - h.origin).normalized()
	var pole := (k.origin - h.origin) - hf * (k.origin - h.origin).dot(hf)
	if pole.length() < 1e-5:
		return
	pole = (pole - dir * pole.dot(dir)).normalized()
	var x := (a * a - b * b + d * d) / (2.0 * d)
	var y := sqrt(maxf(a * a - x * x, 0.0))
	var knee := h.origin + dir * x + pole * y
	# thigh: rotate its global so hip->knee points at the new knee
	var r1 := Quaternion((k.origin - h.origin).normalized(), (knee - h.origin).normalized())
	var thigh_g := Basis(r1) * h.basis
	var shin_from := Basis(r1) * (f.origin - k.origin).normalized()
	var r2 := Quaternion(shin_from.normalized(), (h.origin + dir * d - knee).normalized())
	var shin_g := Basis(r2) * Basis(r1) * k.basis
	var p := sk.get_bone_parent(leg[0])
	var pg := AglsPoseHistory.global_pose(sk, p).basis if p >= 0 else Basis()
	sk.set_bone_pose_rotation(leg[0], (pg.inverse() * thigh_g).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[1], (thigh_g.inverse() * shin_g).get_rotation_quaternion())
	sk.set_bone_pose_rotation(leg[2], (shin_g.inverse() * f.basis).get_rotation_quaternion())

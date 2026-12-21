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
## most 1, so strides only shorten and the legs never over-extend: the
## pelvis pull-down solver (left at UE's defaults in AGLS) has nothing to
## pull and is not ported. Runs once on the blended pose (UE runs it per
## blend-stack player) before Orientation Warping, as in AGLS's graph.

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
var _legs := []
var _dir := Vector3.ZERO              # the stride's direction (skeleton space)
static var _SNAP := OS.get_cmdline_user_args().has("stridesnap=old")  # audit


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
	var rv := Vector3(root_velocity.x, 0.0, root_velocity.z)
	var target := 1.0
	if rv.length() >= MIN_ROOT_SPEED:
		target = clampf(locomotion_speed / rv.length(), 0.0, 1.0)
	stride_scale = _interp(stride_scale, target, SCALE_UP, SCALE_DOWN, dt)
	alpha = _interp(alpha, alpha_target, ALPHA_UP, ALPHA_DOWN, dt)
	var s := lerpf(1.0, stride_scale, clampf(alpha, 0.0, 1.0))
	# below the threshold only the target goes to 1: StrideScaleModifier's
	# interpolation eases the warp out (Epic's docs ask for it with a threshold
	# over 0). Cutting the warp there threw both feet ~15 cm for one frame at
	# the turnaround of every reversal, where the root motion passes through 0.
	# The direction is held meanwhile: that of ~0 root motion is noise.
	if rv.length() >= MIN_ROOT_SPEED:
		_dir = rv.normalized()
	elif _SNAP:
		return
	if absf(s - 1.0) < 1e-3 or _dir == Vector3.ZERO:
		return
	var dir := _dir
	for leg in _legs:
		if leg[0] < 0 or leg[1] < 0 or leg[2] < 0:
			continue
		var h := AglsPoseHistory.global_pose(sk, leg[0])
		var k := AglsPoseHistory.global_pose(sk, leg[1])
		var f := AglsPoseHistory.global_pose(sk, leg[2])
		var off := f.origin
		var along := Vector3(off.x, 0.0, off.z).dot(dir)
		var t := f.origin + dir * (s - 1.0) * along
		_two_bone(sk, leg, h, k, f, t)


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

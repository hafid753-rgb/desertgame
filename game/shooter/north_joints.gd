class_name NorthJoints
extends SkeletonModifier3D
## North's added joints (tools/north/build_rig.py): in Blender they are
## constraints, here this, the last modifier. A half-way joint sits between a
## limb and its parent and takes half the bend, so the inside of an elbow or
## knee keeps its volume; a twist bone takes a share of the roll along a limb,
## so a wrist or shoulder does not wring the sleeve. No AGLS bone is touched.
## Audit: -- northjoints=off.

## [bone, the joint it halves]: both hang on the same parent
const HALF := [["shoulder_half_", "UpperArm"], ["elbow_half_", "LowerArm"], ["wrist_half_", "Hand"],
	["hip_half_", "UpperLeg"], ["knee_half_", "LowerLeg"], ["ankle_half_", "Foot"]]
## [bone on the limb, the limb's end whose roll it shares, share]
const FOLLOW := [["lowerarm_twist_01_", "Hand", 0.5], ["lowerarm_twist_02_", "Hand", 0.85],
	["calf_twist_01_", "Foot", 0.35], ["calf_twist_02_", "Foot", 0.7]]
## [bone on the limb, the limb whose own roll it takes back, share]
const HOLD := [["upperarm_twist_01_", "UpperArm", 0.9], ["upperarm_twist_02_", "UpperArm", 0.45],
	["thigh_twist_02_", "UpperLeg", 0.9], ["thigh_twist_01_", "UpperLeg", 0.45]]
static var _OFF := OS.get_cmdline_user_args().has("northjoints=off")
var _half := []
var _follow := []
var _hold := []


static func fits(sk: Skeleton3D) -> bool:
	return sk.find_bone("elbow_half_l") >= 0


func setup(sk: Skeleton3D) -> void:
	for side in [["l", "Left"], ["r", "Right"]]:
		for h in HALF:
			_half.append([sk.find_bone(h[0] + side[0]), sk.find_bone(side[1] + h[1])])
		for f in FOLLOW:
			var b := sk.find_bone(f[0] + side[0])
			var end := sk.find_bone(side[1] + f[1])
			_follow.append([b, end, f[2], sk.get_bone_rest(end).origin.normalized()])
		for f in HOLD:
			var b := sk.find_bone(f[0] + side[0])
			# the limb's axis: the way to its next joint
			var next := sk.find_bone(side[1] + ("LowerArm" if f[1] == "UpperArm" else "LowerLeg"))
			_hold.append([b, sk.find_bone(side[1] + f[1]), f[2], sk.get_bone_rest(next).origin.normalized()])


## The roll of `q` about the unit `axis` (swing-twist).
static func roll(q: Quaternion, axis: Vector3) -> float:
	var w := q.w
	var d := Vector3(q.x, q.y, q.z).dot(axis)
	return wrapf(2.0 * atan2(d, w), -PI, PI)


func _process_modification_with_delta(_delta: float) -> void:
	if _OFF:
		return
	var sk := get_skeleton()
	for h in _half:
		var d := sk.get_bone_pose_rotation(h[1]) * sk.get_bone_rest(h[1]).basis.get_rotation_quaternion().inverse()
		sk.set_bone_pose_rotation(h[0], Quaternion.IDENTITY.slerp(d, 0.5) * sk.get_bone_rest(h[0]).basis.get_rotation_quaternion())
	for f in _follow:
		var d: Quaternion = sk.get_bone_pose_rotation(f[1]) * sk.get_bone_rest(f[1]).basis.get_rotation_quaternion().inverse()
		sk.set_bone_pose_rotation(f[0], Quaternion(f[3], roll(d, f[3]) * f[2]) * sk.get_bone_rest(f[0]).basis.get_rotation_quaternion())
	for f in _hold:
		var d: Quaternion = sk.get_bone_rest(f[1]).basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(f[1])
		sk.set_bone_pose_rotation(f[0], Quaternion(f[3], -roll(d, f[3]) * f[2]) * sk.get_bone_rest(f[0]).basis.get_rotation_quaternion())

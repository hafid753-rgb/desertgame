class_name BoyLimbIK
extends SkeletonModifier3D
## Analytic two-bone IK (thigh-shin-foot, upper arm-forearm-hand), solved in
## the same modifier pass that places its targets.
##
## Why not TwoBoneIK3D: measured (tests/body_test.gd), the engine's solver
## read its target nodes one frame late. A planted foot is fixed in the world
## while the body moves, so in the skeleton's frame its target moves by
## v dt every frame and the foot trailed it by exactly that: 2 cm at a walk,
## 6.3 cm at a 3.8 m/s run, a planted foot that slid. The left hand on the
## grip trailed the swing the same way.
##
## The solve (law of cosines in the plane of the root, the target and the
## pole):
##   d = clamp(|T - r|, |a - b| + e, a + b - e)
##   cos(alpha) = (a^2 + d^2 - b^2) / (2 a d)          angle at the root
##   m' = r + D a cos(alpha) + N a sin(alpha)          D = (T - r)/|T - r|,
##                                                     N = pole direction _|_ D
## then the root bone turns (shortest arc) from its mid direction onto m' - r
## and the middle bone from its end direction onto T' - m'. The end bone
## keeps its local pose (it rides on the middle bone); BoyFootKeep and
## BoyOffHand's ALIGN orient the foot and the hand afterwards. `influence`
## (SkeletonModifier3D) blends the solve with the input pose.

var _set: Array[Dictionary] = []
## UE LegIK: the end bone takes the IK target's rotation, which Foot
## Placement leaves at the FK (animated) one, so the foot keeps its animated
## world rotation through the solve instead of riding the shin (a planted
## foot's ball, pinned by PivotAroundBall, swung round the ankle).
var keep_end_rotation := false


func set_setting_count(n: int) -> void:
	_set.resize(n)
	for i in n:
		if _set[i] == null or _set[i].is_empty():
			_set[i] = {"root": "", "mid": "", "end": "", "target": NodePath(), "pole": NodePath(), "ids": []}


func set_root_bone_name(i: int, n: String) -> void:
	_set[i]["root"] = n
	_set[i]["ids"] = []


func set_middle_bone_name(i: int, n: String) -> void:
	_set[i]["mid"] = n
	_set[i]["ids"] = []


func set_end_bone_name(i: int, n: String) -> void:
	_set[i]["end"] = n
	_set[i]["ids"] = []


func set_target_node(i: int, p: NodePath) -> void:
	_set[i]["target"] = p


func set_pole_node(i: int, p: NodePath) -> void:
	_set[i]["pole"] = p


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	var inv := sk.global_transform.affine_inverse()
	for s in _set:
		if (s["ids"] as Array).is_empty():
			s["ids"] = [sk.find_bone(s["root"]), sk.find_bone(s["mid"]), sk.find_bone(s["end"])]
		var ids: Array = s["ids"]
		if ids.has(-1):
			continue
		var tn := get_node_or_null(s["target"]) as Node3D
		if tn == null:
			continue
		var pn := get_node_or_null(s["pole"]) as Node3D
		var end_rot := sk.get_bone_global_pose(ids[2]).basis.get_rotation_quaternion()
		_solve(sk, ids[0], ids[1], ids[2], inv * tn.global_position, inv * pn.global_position if pn else Vector3.INF)
		if keep_end_rotation:
			var pg := sk.get_bone_global_pose(ids[1]).basis.get_rotation_quaternion()
			sk.set_bone_pose_rotation(ids[2], (pg.inverse() * end_rot).normalized())


static func _solve(sk: Skeleton3D, ri: int, mi: int, ei: int, t: Vector3, pole: Vector3) -> void:
	var r := sk.get_bone_global_pose(ri).origin
	var m := sk.get_bone_global_pose(mi).origin
	var e := sk.get_bone_global_pose(ei).origin
	var a := r.distance_to(m)
	var b := m.distance_to(e)
	var to := t - r
	if to.length() < 1e-5 or a < 1e-5 or b < 1e-5:
		return
	var D := to.normalized()
	var d := clampf(to.length(), absf(a - b) + 1e-4, a + b - 1e-4)
	# the bend plane: toward the pole, else the joint's current bend
	var ref := (pole - r) if pole != Vector3.INF else (m - r)
	var n := ref - D * ref.dot(D)
	if n.length() < 1e-5:
		n = (m - r) - D * (m - r).dot(D)
	if n.length() < 1e-5:
		return
	n = n.normalized()
	var ca := clampf((a * a + d * d - b * b) / (2.0 * a * d), -1.0, 1.0)
	var m2 := r + D * (a * ca) + n * (a * sqrt(1.0 - ca * ca))
	var e2 := r + D * d
	_aim(sk, ri, m - r, m2 - r)
	var m_now := sk.get_bone_global_pose(mi).origin
	var e_now := sk.get_bone_global_pose(ei).origin
	_aim(sk, mi, e_now - m_now, e2 - m_now)


## Turn bone i (in skeleton space) so that direction `from` points along `to`.
static func _aim(sk: Skeleton3D, i: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 1e-6 or to.length() < 1e-6:
		return
	var q := Quaternion(from.normalized(), to.normalized())
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i, (pg.inverse() * q * g).normalized())

class_name BoyLimbIK
extends BoyLayer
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
## BoyOffHand's ALIGN orient the foot and the hand afterwards. `share`
## (BoyLayer) blends the solve with the input pose.

var _set: Array[Dictionary] = []
## Over this share of its length a limb comes to its full length ever more
## slowly (0: not at all). Two bones near a straight line move their middle
## joint by many times what their end moves: as he pushed off, his knee was
## thrown 9 cm in one step, and back again in the next. (The riggers' "soft IK":
## the end stays a little short of a target that is that far away.)
var soft := 0.0
## The middle joint swings round the line from root to end no faster than this
## (rad/s; 0: it may turn over in one step).
var swivel := 0.0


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


func _moves(sk: Skeleton3D) -> Array:
	var at := []
	for s in _set:
		at.append(sk.find_bone(s["root"]))
		at.append(sk.find_bone(s["mid"]))
	return at


## The pole, no further round than `swivel` lets it come in this step. (Which way
## a limb is bent is remembered as the bone it hangs from sees it.)
func _round(sk: Skeleton3D, s: Dictionary, to: Vector3, pole: Vector3, dt: float) -> Vector3:
	var root: int = s["ids"][0]
	var a := sk.get_bone_global_pose(root).origin
	var d := (to - a).normalized()
	var want := pole - a
	want -= d * want.dot(d)
	if want.length() < 1e-4 or dt <= 1e-5:
		return pole
	want = want.normalized()
	var frame := sk.get_bone_global_pose(sk.get_bone_parent(root)).basis.orthonormalized()
	var tick := Engine.get_physics_frames()
	if tick - int(s.get("tick", -9)) <= 1:
		var was := frame * (s["bent"] as Vector3)
		was -= d * was.dot(d)
		if was.length() > 0.05:
			var by := was.signed_angle_to(want, d)
			if absf(by) > swivel * dt:
				want = was.normalized().rotated(d, signf(by) * swivel * dt)
	s["bent"] = frame.inverse() * want
	s["tick"] = tick
	return a + want


func _layer(dt: float) -> void:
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
		var to := inv * tn.global_position
		var pole := inv * pn.global_position if pn else Vector3.INF
		if swivel > 0.0 and pn:
			pole = _round(sk, s, to, pole, dt)
		_solve(sk, ids[0], ids[1], ids[2], to, pole, soft)


static func _solve(sk: Skeleton3D, ri: int, mi: int, ei: int, t: Vector3, pole: Vector3, softly := 0.0) -> void:
	var r := sk.get_bone_global_pose(ri).origin
	var m := sk.get_bone_global_pose(mi).origin
	var e := sk.get_bone_global_pose(ei).origin
	var a := r.distance_to(m)
	var b := m.distance_to(e)
	var to := t - r
	if to.length() < 1e-5 or a < 1e-5 or b < 1e-5:
		return
	var D := to.normalized()
	var far := to.length()
	var give := (a + b) * softly
	if far > a + b - give and give > 0.0:
		far = a + b - give * exp(-(far - (a + b - give)) / give)
	var d := clampf(far, absf(a - b) + 1e-4, a + b - 1e-4)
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


## `to`, but no nearer to the joint `a` than `near`: on its way from `from` it
## goes round it. An arm folds only so far.
static func beside(a: Vector3, from: Vector3, to: Vector3, near: float) -> Vector3:
	var off := to - a
	var d := off.length() / near
	if d >= 1.0:
		return to
	var side := (from - a).normalized()
	var out := off / near + side * (1.0 - d)
	return a + (out.normalized() if out.length() > 1e-3 else side) * near


## Turn bone i (in skeleton space) so that direction `from` points along `to`.
static func _aim(sk: Skeleton3D, i: int, from: Vector3, to: Vector3) -> void:
	if from.length() < 1e-6 or to.length() < 1e-6:
		return
	var q := Quaternion(from.normalized(), to.normalized())
	var g := sk.get_bone_global_pose(i).basis.get_rotation_quaternion()
	var p := sk.get_bone_parent(i)
	var pg := sk.get_bone_global_pose(p).basis.get_rotation_quaternion() if p >= 0 else Quaternion.IDENTITY
	sk.set_bone_pose_rotation(i, (pg.inverse() * q * g).normalized())

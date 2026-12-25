class_name BoyOffHand
extends SkeletonModifier3D
## The left hand on the takouba's grip. The heavy clips swing one-handed (the
## left hand stays 0.6-1.25 m from the grip through every attack), which reads
## wrong for a two-handed blade. In a two-handed grip the lead hand sits by
## the guard and the rear hand on the handle just above the pommel; the lead
## hand is the fulcrum, the rear hand the lever (German longsword sources:
## Doebringer, Meyer; kenjutsu's left hand at the kashira end).
##
## Two instances, around a BoyLimbIK on the left arm:
##  * PLACE (before the IK): from the right hand's FINAL pose (after the
##    swing-weight layer), the rear-hand point GRIP_GAP down the handle; the
##    left wrist target keeps the same wrist-to-fist offset as the right hand
##    (both forearms come from the same side of the grip); the elbow pole
##    points down and out. What the left arm lacks the left shoulder comes
##    forward, as far as it needs to and no further; then the right arm gives:
##    with two hands on a grip both come to the middle. (The chest used to turn
##    as well, by 20 deg at once as soon as a millimetre was missing. It
##    carries both the shoulder and the sword, so it brought them no nearer,
##    but it threw the blade half a metre in one tick.)
##  * ALIGN (after the IK): the left hand turns (shortest arc) so its fingers
##    wrap the handle the same way as the right hand's.
## On its way to the grip and away from it the hand goes round before him.
## (The joints were blended straight from the one pose to the other, and his
## fist went through his own belly.)
## `weight` (0..1) is eased by the model per state; `miss` tells it when the
## grip is out of the left hand's reach altogether: a long thrust is struck
## with one hand, and the other goes where the swordsman of the clip has it.

enum Phase { PLACE, ALIGN }

## A child's fist is ~7 cm across; a hand's width and a little apart.
const GRIP_GAP := 0.10
## How far to the front that way bends (1 = as far as his arm is long).
const FRONT := 0.45

var phase := Phase.PLACE
var model: Node3D
var hand_mount := Transform3D.IDENTITY   # the sword in the right hand (BoyModel.HAND_SWORD)
var target: Node3D
var pole: Node3D
var weight := 0.0
var reach_error := 0.0                   # last frame: left hand to its target (m), tests
## With the shoulders turned as far as they go: what the left arm lacks (m).
var miss := 0.0
## And how much of that the right arm gives, drawn in towards him (m, set by
## the model).
var pull := 0.15
var _ids := {}
## His elbow swings round to its new side; it does not flip (rad/s). (Where the
## hand passed close by the shoulder it turned inside out in one tick, 27 cm.)
const SWIVEL := 14.0
var lag := 0.0                           # how far round it still has to go (rad)
var _side := Vector3.ZERO                # the way it is bent, as his chest sees it


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for n in ["RightHand", "RightLowerArm", "RightUpperArm", "LeftHand", "LeftLowerArm", "LeftUpperArm", "LeftShoulder", "UpperChest"]:
		_ids[n] = sk.find_bone(n)


## How far the collarbone comes forward (rad).
const LIMIT := 0.35


func _left_shoulder(sk: Skeleton3D) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"]).origin


## So near his right fist comes to his own right shoulder (m): his elbow folded.
## (Drawn in for the left hand, lifted out of the sand and drawn in once more
## it went through the shoulder, and his elbow flew over: 14 cm in one tick.)
## A fist that is nearer already is not pushed out. (It was, for as long as the
## left hand lacked a millimetre, and jumped back by 5 cm as soon as it did not.)
const NEAR := 0.24


## The right hand by `by` (world, m); the blade keeps the way it points.
func _draw_in(sk: Skeleton3D, by: Vector3) -> void:
	var ri: int = _ids["RightHand"]
	var g := sk.get_bone_global_pose(ri)
	var a := sk.get_bone_global_pose(_ids["RightUpperArm"]).origin
	BoyLimbIK._solve(sk, _ids["RightUpperArm"], _ids["RightLowerArm"], ri, BoyLimbIK.beside(a, g.origin, g.origin + sk.global_basis.inverse() * by, minf(NEAR, a.distance_to(g.origin))), Vector3.INF)
	var pg := sk.get_bone_global_pose(_ids["RightLowerArm"]).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(ri, (pg.inverse() * g.basis.get_rotation_quaternion()).normalized())


func _rear_target(sk: Skeleton3D) -> Vector3:
	var rh := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var sword := rh * hand_mount
	var lead := sword.origin
	var rear := lead - (sword.basis.y).normalized() * GRIP_GAP
	return rear + (rh.origin - lead)


## His collarbone comes forward and goes back no faster than this (rad/s), and
## his right arm goes back to its own way no faster than that (m/s). (Where the
## blade is quick the grip is in reach again from one step to the next: his
## shoulder, his elbow and both hands jumped, by up to 21 cm.)
const COLLAR := 6.0
const GOES_BACK := 1.5
var _collar := Vector3.ZERO              # its turn as his chest sees it
var _drawn := 0.0


## Both hands to the grip where it is now: what the left arm lacks the right
## arm gives. (Once more after BoyBladeGround has turned the blade in the sand:
## without `dt`.)
func meet(sk: Skeleton3D, dt := -1.0) -> void:
	var tgt := _rear_target(sk)
	var from := _left_shoulder(sk)
	var lack := from.distance_to(tgt) - _arm_length(sk) * 0.97
	var gives := clampf(lack, 0.0, pull) * weight
	if dt >= 0.0:
		gives = maxf(gives, _drawn - GOES_BACK * dt)
		if dt > 1e-5:                          # (see _bend_to)
			_drawn = gives
	if gives > 0.0:
		_draw_in(sk, (from - tgt).normalized() * gives)
		tgt = _rear_target(sk)
	target.global_position = tgt if weight > 0.999 else _on_the_way(sk, tgt)


## The arm is the clip's own again.
func forget() -> void:
	_side = Vector3.ZERO
	lag = 0.0
	_collar = Vector3.ZERO
	_drawn = 0.0


## The elbow towards `to` (world), from where it is (`from`: the clip's, when
## the arm has only now begun). (When a clip starts the pose is worked out once
## with no time gone by, before the one that is shown: nothing to go by.)
func _bend_to(sk: Skeleton3D, from: Vector3, to: Vector3, dt: float) -> void:
	var a := _left_shoulder(sk)
	var d := (target.global_position - a).normalized()
	var chest := (sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])).basis.orthonormalized()
	var now := (from - a) if _side == Vector3.ZERO else chest * _side
	now -= d * now.dot(d)
	var want := to - a
	want -= d * want.dot(d)
	if want.length() < 1e-3:
		want = now
	if now.length() > 1e-3 and want.length() > 1e-3:
		now = now.normalized()
		var left := now.signed_angle_to(want.normalized(), d)
		var by := clampf(left, -SWIVEL * dt, SWIVEL * dt)
		if dt > 1e-5:
			lag = absf(left - by)
		want = now.rotated(d, by)
	elif dt > 1e-5:
		lag = 0.0
	if dt > 1e-5:
		_side = chest.inverse() * want.normalized()
	pole.global_position = a + want.normalized() * 0.4


## Between where the clip has the hand and the grip, `weight` of the way: round
## his shoulder, as an arm goes, and by the front. (Runs before the left arm's
## IK: the hand is still the clip's.)
func _on_the_way(sk: Skeleton3D, grip: Vector3) -> Vector3:
	var a := _left_shoulder(sk)
	var from := sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"]).origin - a
	var to := grip - a
	var w := clampf(weight, 0.0, 1.0)
	var d0 := from.normalized()
	var d1 := to.normalized()
	var back := model.global_basis.z.normalized()
	var by := (d0 + d1) * 0.5
	by = (by - back * (maxf(by.dot(back), 0.0) + FRONT)).normalized()
	return a + d0.slerp(by, w).slerp(by.slerp(d1, w), w) * lerpf(from.length(), to.length(), w)


func _arm_length(sk: Skeleton3D) -> float:
	var u := sk.global_transform * sk.get_bone_global_pose(_ids["LeftUpperArm"]).origin
	var e := sk.global_transform * sk.get_bone_global_pose(_ids["LeftLowerArm"]).origin
	var h := sk.global_transform * sk.get_bone_global_pose(_ids["LeftHand"]).origin
	return u.distance_to(e) + e.distance_to(h)


## Rotate a bone by `angle` about a WORLD axis through its origin.
func _rotate_global(sk: Skeleton3D, id: int, axis: Vector3, angle: float) -> void:
	var parent := sk.get_bone_parent(id)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var g := (sk.global_transform * sk.get_bone_global_pose(id)).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(id, (pg.inverse() * Quaternion(axis, angle) * g).normalized())


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null or _ids.is_empty():
		return
	if phase == Phase.PLACE:
		var tgt := _rear_target(sk)
		# out of the left arm's reach: the collarbone comes forward by just what
		# is missing. With a the shoulder and b the grip from the bone's own
		# joint, phi the angle between them, the shoulder turned by th is
		#   d^2 = a^2 + b^2 - 2 a b cos(phi - th)
		# from the grip: solved for d = reach
		var reach := _arm_length(sk) * 0.97
		var id: int = _ids["LeftShoulder"]
		var pivot := sk.global_transform * sk.get_bone_global_pose(id).origin
		var a := _left_shoulder(sk) - pivot
		var b := tgt - pivot
		var axis := a.cross(b)
		var turn := 0.0
		if (b - a).length() > reach and axis.length() > 1e-5:
			var c := (a.length_squared() + b.length_squared() - reach * reach) / (2.0 * a.length() * b.length())
			turn = clampf(a.angle_to(b) - (acos(c) if c < 1.0 else 0.0), 0.0, LIMIT)
			axis = axis.normalized()
		miss = maxf(0.0, (a.rotated(axis, turn) if turn > 0.0 else a).distance_to(b) - reach)
		var chest := (sk.global_transform * sk.get_bone_global_pose(_ids["UpperChest"])).basis.orthonormalized()
		_collar = _collar.move_toward(chest.inverse() * axis * turn * weight if turn > 0.0 else Vector3.ZERO, COLLAR * dt)
		if _collar.length() > 1e-4:
			_rotate_global(sk, id, chest * _collar.normalized(), _collar.length())
		if weight <= 0.001 and lag <= 0.02:
			forget()
			return
		meet(sk, dt)
		var elbow := sk.global_transform * sk.get_bone_global_pose(_ids["LeftLowerArm"]).origin
		var down_out := (Vector3.DOWN + model.global_basis.x * -0.6).normalized()
		_bend_to(sk, elbow, elbow + down_out * 0.4 * weight, dt)
		return
	# ALIGN: fingers (bone +Y) of the left hand along the right hand's fingers
	if weight <= 0.001:
		return
	var rh := sk.global_transform * sk.get_bone_global_pose(_ids["RightHand"])
	var lid: int = _ids["LeftHand"]
	var lg := sk.global_transform * sk.get_bone_global_pose(lid)
	reach_error = lg.origin.distance_to(target.global_position)
	var want := (rh.basis.y).normalized()
	var have := (lg.basis.y).normalized()
	if want.dot(have) > 0.9999:
		return
	var round_ := Quaternion.IDENTITY.slerp(Quaternion(have, want), clampf(weight, 0.0, 1.0))
	# apply in the parent's frame: new_global = turn * old_global
	var parent := sk.get_bone_parent(lid)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion() if parent >= 0 else sk.global_basis.get_rotation_quaternion()
	var old_g := lg.basis.get_rotation_quaternion()
	var new_g := round_ * old_g
	sk.set_bone_pose_rotation(lid, (pg.inverse() * new_g).normalized())

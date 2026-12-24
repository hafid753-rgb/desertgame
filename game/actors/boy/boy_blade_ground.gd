class_name BoyBladeGround
extends SkeletonModifier3D
## The ground stops the blade. A chop's follow-through drives the takouba
## down past the boy's feet; through solid sand that is impossible. When the
## tip would sink deeper than BITE below the surface, his arm lifts the sword
## by a share of what is missing (LIFT, at most REACH; the blade keeps its way,
## the elbow its side), and the right wrist turns the blade in its own vertical
## plane (about the horizontal axis across it, pivoting at the hand) just
## enough that the tip bites BITE into the sand:
##   r = tip - hand,  phi = atan2(r_y, |r_xz|),  phi' = asin((y_g - BITE - hand_y) / |r|)
## so the blade lies into the slope instead of through it. The bite keeps
## the tip's path crossing the surface, so BladeTracker still registers the
## sand strike (spray, gash). Runs after the off hand's chest turn (which
## moves the right arm) and before the left arm's IK, which then follows the
## corrected grip.

const BITE := 0.03
## (The rising cut's recording goes half a metre into the sand. By the wrist
## alone that was a turn of 60 degrees; a blade that hangs so steeply goes
## round fast, and laid flat it whipped: 64 degrees in one tick.)
const LIFT := 0.6
const REACH := 0.26
const ARM: Array[String] = ["RightUpperArm", "RightLowerArm", "RightHand"]

var hand_mount := Transform3D.IDENTITY     # BoyModel.HAND_SWORD
var tip_local := Vector3(0, 1, 0)
var correction := 0.0                       # last frame's wrist turn (rad), tests
## Runs after BoyOffHand's PLACE (its chest turn moves the right arm too);
## after a correction the left hand's target is placed again on the grip.
var off_hand: BoyOffHand
## How much the arm helps (the model: in a blow 1).
var lifts := 0.0
var lifted := 0.0                            # last frame's lift of the hand (m), tests
var _hand := -1
var _arm := PackedInt32Array()


func _process_modification_with_delta(_dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	if _hand < 0:
		_hand = sk.find_bone("RightHand")
		for n in ARM:
			_arm.append(sk.find_bone(n))
	correction = 0.0
	lifted = 0.0
	var hx := sk.global_transform * sk.get_bone_global_pose(_hand)
	var tip := (hx * hand_mount) * tip_local
	var grip := hx.origin
	if tip.y > grip.y:
		return
	var space := sk.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(tip + Vector3.UP * 1.2, tip + Vector3.DOWN * 1.5, Combat.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return
	var floor_y: float = (hit["position"] as Vector3).y - BITE
	if tip.y >= floor_y:
		return
	# the arm first (in a roll his legs are where it would lift the sword to)
	lifted = minf((floor_y - tip.y) * LIFT, REACH) * lifts
	var a := sk.get_bone_global_pose(_arm[0]).origin
	var h := sk.get_bone_global_pose(_hand)
	var bend := BoySwordPath._bend(a, sk.get_bone_global_pose(_arm[1]).origin, h.origin)
	var up := sk.global_transform.affine_inverse() * (grip + Vector3.UP * lifted)
	BoyLimbIK._solve(sk, _arm[0], _arm[1], _arm[2], up, a.lerp(up, 0.5) + bend)
	sk.set_bone_pose_rotation(_hand, (sk.get_bone_global_pose(_arm[1]).basis.get_rotation_quaternion().inverse() * h.basis.get_rotation_quaternion()).normalized())
	hx = sk.global_transform * sk.get_bone_global_pose(_hand)
	tip = (hx * hand_mount) * tip_local
	grip = hx.origin
	var r := tip - grip
	var flat := Vector3(r.x, 0, r.z)
	var horiz := flat.normalized() if flat.length() > 1e-4 else (-(sk.global_basis.z)).normalized()
	var len := r.length()
	var phi_new := asin(clampf((maxf(floor_y, tip.y) - grip.y) / len, -1.0, 1.0))
	var want := (horiz * cos(phi_new) + Vector3.UP * sin(phi_new)).normalized()
	var turn := Quaternion(r.normalized(), want)
	correction = turn.get_angle()
	var parent := sk.get_bone_parent(_hand)
	var pg := (sk.global_transform * sk.get_bone_global_pose(parent)).basis.get_rotation_quaternion()
	var g := hx.basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_hand, (pg.inverse() * turn * g).normalized())
	# the hands met on the uncorrected grip: once more
	if off_hand and off_hand.weight > 0.001:
		off_hand.meet(sk)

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
##
## And no blade turns faster than FASTEST, the peak of his own cuts. Laid flat
## out of the sand a blade that hangs steeply goes round far faster than the
## arm that swings it (49 degrees in one tick as the rising cut began on a
## hillside, 27 in the next); what it lacks it makes up in the ticks after.

const BITE := 0.03
const FASTEST := 36.0                        # rad/s
## (The rising cut's recording goes half a metre into the sand. By the wrist
## alone that was a turn of 60 degrees; a blade that hangs so steeply goes
## round fast, and laid flat it whipped: 64 degrees in one tick.)
const LIFT := 0.6
const REACH := 0.26
## He lifts it as a spring would, half of the way in this time (s), and lets it
## down again no faster than LIFT_DOWN (m/s): a tip that goes into the sand at
## 30 m/s threw his fist up by 13 cm in one tick, and dropped it as fast. What
## the arm lacks the wrist does.
const LIFT_HALF := 0.05
const LIFT_DOWN := 2.4
## The blade does not strike the sand's surface and turn there at once: it
## leaves its way so far above it (m; in a blow, else NEARS.x) and glides on.
const NEARS := Vector2(0.04, 0.2)
const ARM: Array[String] = ["RightUpperArm", "RightLowerArm", "RightHand"]

var hand_mount := Transform3D.IDENTITY     # BoyModel.HAND_SWORD
var tip_local := Vector3(0, 1, 0)
var correction := 0.0                       # last frame's wrist turn (rad), tests
## Runs after BoyOffHand's PLACE (its chest turn moves the right arm too);
## after a correction the left hand's target is placed again on the grip.
var off_hand: BoyOffHand
## How much the arm helps (the model: in a blow 1).
var lifts := 0.0
## 1: his hand has let it sink, it lies on the sand (he is beaten).
var falls := 0.0
var lifted := 0.0                            # last frame's lift of the hand (m), tests
var _lift := 0.0
var _lift_v := 0.0
var _need := 0.0                             # the lift that was called for, held a moment
var _hand := -1
var _arm := PackedInt32Array()
var _shown := Vector3.ZERO                   # where the blade pointed in the last tick (world)
var _stood := Transform3D.IDENTITY


func _process_modification_with_delta(dt: float) -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	_ground(sk, true, dt)
	if dt > 1e-5:                              # (else a clip was only set: nothing to go by)
		_evenly(sk, dt)
		_swing_round(sk, dt)


func _evenly(sk: Skeleton3D, dt: float) -> void:
	var hx := sk.global_transform * sk.get_bone_global_pose(_hand)
	var b := (hx.basis * hand_mount.basis).y.normalized()
	var at := sk.global_transform.orthonormalized()
	var same := at.origin.distance_to(_stood.origin) < 2.0 and at.basis.z.dot(_stood.basis.z) > 0.7   # (else he was put there)
	_stood = at
	var by := _shown.angle_to(b) if _shown != Vector3.ZERO and same else 0.0
	if by > FASTEST * dt and dt > 1e-5 and by < 3.1:
		b = _shown.rotated(_shown.cross(b).normalized(), FASTEST * dt)
		_turn(sk, hx, Quaternion((hx.basis * hand_mount.basis).y.normalized(), b))
		_ground(sk, false)                     # (between two ways over the sand it hangs a little lower)
		b = ((sk.global_transform * sk.get_bone_global_pose(_hand)).basis * hand_mount.basis).y.normalized()
		if off_hand and off_hand.weight > 0.001:
			off_hand.meet(sk)
	_shown = b


## The sword is not in his hand.
func forget() -> void:
	_shown = Vector3.ZERO
	_lift = 0.0
	_lift_v = 0.0
	_need = 0.0
	_side = Vector3.ZERO


## His right elbow swings round to its new side; it does not flip. (Last of all
## that moves this arm. A stretched arm bends to whichever side it was a hair
## off the straight line, and drawn in for the left hand it flew there: 15 cm
## in one tick.)
var _side := Vector3.ZERO                    # which way it is bent, as his chest sees it


func _swing_round(sk: Skeleton3D, dt: float) -> void:
	var chest := sk.get_bone_global_pose(sk.get_bone_parent(sk.get_bone_parent(_arm[0]))).basis.orthonormalized()
	var a := sk.get_bone_global_pose(_arm[0]).origin
	var h := sk.get_bone_global_pose(_hand)
	var d := (h.origin - a).normalized()
	var now := BoySwordPath._bend(a, sk.get_bone_global_pose(_arm[1]).origin, h.origin)
	if _side != Vector3.ZERO and now.length() > 1e-3:
		var was := chest * _side
		was -= d * was.dot(d)
		if was.length() > 0.05:
			var by := was.signed_angle_to(now, d)
			if absf(by) > BoySwordPath.SWIVEL * dt:
				now = was.normalized().rotated(d, signf(by) * BoySwordPath.SWIVEL * dt)
				BoyLimbIK._solve(sk, _arm[0], _arm[1], _arm[2], h.origin, a.lerp(h.origin, 0.5) + now)
				sk.set_bone_pose_rotation(_hand, (sk.get_bone_global_pose(_arm[1]).basis.get_rotation_quaternion().inverse() * h.basis.get_rotation_quaternion()).normalized())
	_side = chest.inverse() * now


## How high the sand lies where the tip is. On the side of a dune that can be
## higher than his hand (a level cut to the hill's side went a metre into it,
## and for one tick in between, when the tip hung lower than the fist, it was
## thrown out: 75 cm up and 75 cm down again). But only sand that lies between
## his shoulder and the tip: not a wall it stands beside, or a roof over it.
func _sand_under(space: PhysicsDirectSpaceState3D, shoulder: Vector3, tip: Vector3) -> float:
	var over := Vector3(tip.x, maxf(tip.y, shoulder.y) + 1.6, tip.z)      # (from below its surface the sand is not seen)
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(over, tip + Vector3.DOWN * 1.5, Combat.LAYER_WORLD))
	if hit.is_empty():
		return -INF
	var y := (hit["position"] as Vector3).y
	if y > tip.y + 0.02:
		var through := space.intersect_ray(PhysicsRayQueryParameters3D.create(shoulder, tip, Combat.LAYER_WORLD))
		if through.is_empty() or (through["normal"] as Vector3).y < 0.5:
			hit = space.intersect_ray(PhysicsRayQueryParameters3D.create(tip, tip + Vector3.DOWN * 1.5, Combat.LAYER_WORLD))
			return (hit["position"] as Vector3).y if not hit.is_empty() else -INF
	return y


## The height the tip comes to that would be at y: a soft corner between its
## own way and the floor.
func _glides(y: float, floor_y: float) -> float:
	var m := lerpf(NEARS.x, NEARS.y, lifts)
	var d := floor_y - y
	return y if d <= -m else floor_y if d >= m else y + (d + m) * (d + m) / (4.0 * m)


func _turn(sk: Skeleton3D, hx: Transform3D, turn: Quaternion) -> void:
	var pg := (sk.global_transform * sk.get_bone_global_pose(sk.get_bone_parent(_hand))).basis.get_rotation_quaternion()
	sk.set_bone_pose_rotation(_hand, (pg.inverse() * turn * hx.basis.get_rotation_quaternion()).normalized())


func _ground(sk: Skeleton3D, arm: bool = true, dt: float = 0.0) -> void:
	if _hand < 0:
		_hand = sk.find_bone("RightHand")
		for n in ARM:
			_arm.append(sk.find_bone(n))
	if arm:
		correction = 0.0
		lifted = 0.0
	var hx := sk.global_transform * sk.get_bone_global_pose(_hand)
	var tip := (hx * hand_mount) * tip_local
	var grip := hx.origin
	var floor_y := _sand_under(sk.get_world_3d().direct_space_state, sk.global_transform * sk.get_bone_global_pose(_arm[0]).origin, tip) - BITE
	# the arm first (in a roll his legs are where it would lift the sword to)
	if arm:
		var most := minf(maxf(floor_y - tip.y, 0.0) * LIFT, REACH) * lifts
		if dt > 1e-5:
			_need = maxf(most, _need - LIFT_DOWN * dt)
			var s := BoyInertia.decay(Vector3(_lift - _need, 0.0, 0.0), Vector3(_lift_v, 0.0, 0.0), LIFT_HALF, dt)
			_lift = maxf(_need + (s[0] as Vector3).x, 0.0)
			_lift_v = (s[1] as Vector3).x
		lifted = _lift
	if arm and _lift > 1e-4:
		var a := sk.get_bone_global_pose(_arm[0]).origin
		var h := sk.get_bone_global_pose(_hand)
		var bend := BoySwordPath._bend(a, sk.get_bone_global_pose(_arm[1]).origin, h.origin)
		var up := BoyLimbIK.beside(a, h.origin, sk.global_transform.affine_inverse() * (grip + Vector3.UP * _lift), minf(BoyOffHand.NEAR, a.distance_to(h.origin)))
		BoyLimbIK._solve(sk, _arm[0], _arm[1], _arm[2], up, a.lerp(up, 0.5) + bend)
		sk.set_bone_pose_rotation(_hand, (sk.get_bone_global_pose(_arm[1]).basis.get_rotation_quaternion().inverse() * h.basis.get_rotation_quaternion()).normalized())
	hx = sk.global_transform * sk.get_bone_global_pose(_hand)
	tip = (hx * hand_mount) * tip_local
	grip = hx.origin
	var to := _glides(tip.y, floor_y)
	if falls > 0.0 and is_finite(floor_y):
		_sinks(sk, hx, tip, floor_y)
		return
	if to <= tip.y + 1e-4:
		if arm and _lift > 1e-4 and off_hand and off_hand.weight > 0.001:
			off_hand.meet(sk)
		return
	var r := tip - grip
	var flat := Vector3(r.x, 0, r.z)
	var horiz := flat.normalized() if flat.length() > 1e-4 else (-(sk.global_basis.z)).normalized()
	var len := r.length()
	var phi_new := asin(clampf((to - grip.y) / len, -1.0, 1.0))
	var want := (horiz * cos(phi_new) + Vector3.UP * sin(phi_new)).normalized()
	var turn := Quaternion(r.normalized(), want)
	correction += turn.get_angle()
	_turn(sk, hx, turn)
	# the hands met on the uncorrected grip: once more
	if off_hand and off_hand.weight > 0.001:
		off_hand.meet(sk)


## Out of a hand that has no hold on it any more the blade comes down until it
## lies on the sand, along the hill if there is one.
func _sinks(sk: Skeleton3D, hx: Transform3D, tip: Vector3, floor_y: float) -> void:
	var grip := hx.origin
	var r := tip - grip
	var flat := Vector3(r.x, 0, r.z)
	if flat.length() < 0.05:
		return
	var way := flat.normalized()
	var from := grip + Vector3.UP * 0.8
	var down := asin(clampf(r.y / r.length(), -1.0, 1.0))
	var phi := asin(clampf((floor_y + BITE + 0.02 - grip.y) / r.length(), -1.0, 1.0))
	for i in 2:
		var y := _sand_under(sk.get_world_3d().direct_space_state, from, grip + (way * cos(phi) + Vector3.UP * sin(phi)) * r.length())
		if is_finite(y):
			phi = asin(clampf((y + 0.02 - grip.y) / r.length(), -1.0, 1.0))
	phi = lerpf(maxf(down, phi), phi, falls)
	var turn := Quaternion(r.normalized(), (way * cos(phi) + Vector3.UP * sin(phi)).normalized())
	correction += turn.get_angle()
	_turn(sk, hx, turn)

class_name SwingWeight
extends SkeletonModifier3D
## The takouba's weight on the body (docs/COMBAT_PLAN.md step 6), on top of
## the authored swing clips, only while attacking:
##   I = m L^2 / 3          the blade's rotational inertia about the grip
##   tau = -I alpha         reaction torque when the blade's yaw rate changes
## The pelvis counter-rotates against tau through the body's torsional
## stiffness K_BODY (theta = tau / K_BODY), the chest and wrist lag behind
## the blade's turn and follow through after it. Each is a damped spring
##   x'' + 2 zeta w0 x' + w0^2 (x - x_target) = 0
## clamped (+-0.18 rad) so it never breaks the clip's silhouette.

const BLADE_MASS := 1.6       # kg (effective)
const BLADE_LEN := 1.1        # m
const INERTIA := BLADE_MASS * BLADE_LEN * BLADE_LEN / 3.0
const K_BODY := 800.0         # N m / rad: torso torsional stiffness
const W0 := 14.0
const ZETA := 0.6
const MAX_ANGLE := 0.18
const CHEST_LAG := 0.05       # rad per (rad/s) of blade yaw rate

var tracker: BladeTracker
var strength := 0.0           # 0 idle .. 1 attacking (eased by the model)
var pelvis := Vector2.ZERO    # (angle, velocity)
var chest := Vector2.ZERO
var _prev_dir := Vector3.ZERO
var _prev_rate := 0.0
var _ids := {}


## Spring step toward `target` (semi-implicit Euler).
static func spring(state: Vector2, target: float, dt: float) -> Vector2:
	var x := state.x
	var v := state.y
	v += (-2.0 * ZETA * W0 * v - W0 * W0 * (x - target)) * dt
	x += v * dt
	return Vector2(clampf(x, -MAX_ANGLE, MAX_ANGLE), v)


## Pelvis counter-rotation target from the blade's yaw acceleration.
static func pelvis_target(alpha: float) -> float:
	return clampf(-INERTIA * alpha / K_BODY, -MAX_ANGLE, MAX_ANGLE)


func _bone(sk: Skeleton3D, n: String) -> int:
	if not _ids.has(n):
		_ids[n] = sk.find_bone(n)
	return _ids[n]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or tracker == null or delta <= 1e-5:
		return
	var dir := Combat.flat(tracker.t1 - tracker.b1).normalized()
	var rate := 0.0
	if _prev_dir.length() > 0.5 and dir.length() > 0.5:
		rate = atan2(_prev_dir.cross(dir).y, _prev_dir.dot(dir)) / delta
	var alpha := (rate - _prev_rate) / delta
	_prev_dir = dir
	_prev_rate = rate
	pelvis = spring(pelvis, pelvis_target(alpha) * strength, delta)
	chest = spring(chest, clampf(-rate * CHEST_LAG, -MAX_ANGLE, MAX_ANGLE) * strength, delta)
	if absf(pelvis.x) < 1e-4 and absf(chest.x) < 1e-4:
		return
	var up_local := Vector3.UP
	for pair in [["Hips", pelvis.x], ["Chest", chest.x], ["RightHand", chest.x * 0.6]]:
		var id := _bone(sk, String(pair[0]))
		if id < 0:
			continue
		# a yaw about the skeleton's up axis, expressed in the bone's frame
		var gp := sk.get_bone_global_pose(id)
		var axis := (gp.basis.inverse() * up_local).normalized()
		sk.set_bone_pose_rotation(id, sk.get_bone_pose_rotation(id) * Quaternion(axis, float(pair[1])))

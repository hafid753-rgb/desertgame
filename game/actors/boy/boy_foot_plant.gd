class_name BoyFootPlant
extends SkeletonModifier3D
## Foot planting on uneven ground (Guerrilla's Horizon Zero Dawn traversal
## talk; Ubisoft's GDC 2016 "Fitting the World"): the ANIMATION decides when a
## foot is planted (it is near the ground in the clip), the CODE decides
## where: a ray from knee height finds the sand under each foot, the foot
## target moves up or down to it, and the pelvis drops by the deeper of the
## two so the downhill leg can reach. Runs after the clip and before the
## BoyLimbIK that solves the legs to these targets.
##
## Foot locking (Daniel Holden, orangeduck/Motion-Matching controller.cpp
## contact_update, MIT, (c) 2021 Daniel Holden; ported): when a foot comes
## down it is pinned where it landed, so it cannot slide while the body moves
## over it or turns on it. It lets go when the clip lifts it or when the clip
## has carried it more than UNLOCK_RADIUS away; both changes are
## inertialized (BoyInertia.decay) so the foot never pops. A landing reports
## a heel strike (`stepped`): prints, dust and sound come from the real foot.

signal stepped(side: int, at: Vector3, heading: Vector3, speed: float)

const ANKLE_H := 0.087          # ankle above the sole in the bind pose (m)
const MAX_ADJUST := 0.4
const SMOOTH := 14.0
## Holden's defaults: ik_unlock_radius 0.2, ik_blending_halflife 0.1.
const UNLOCK_RADIUS := 0.2
const LOCK_HALFLIFE := 0.1
## Turning on the spot: a planted foot lets go once the body has turned this
## far since it landed (people re-step after ~30-40 deg; the radius alone
## would let the legs cross for ~110 deg), and a foot still on the ground
## re-plants after RESTEP s: the small shuffle of turning in place.
const TURN_UNLOCK := 0.5
const RESTEP := 0.15
## Contact from the clip's ankle height with hysteresis (m above standing).
const CONTACT_ON := 0.035
const CONTACT_OFF := 0.075

var model: Node3D
var targets: Array[Node3D] = []     # [left foot, right foot] IK targets
var poles: Array[Node3D] = []       # [left knee, right knee] IK poles
## Pin feet while they are planted (off in rolls, jumps and surfing).
var lock_feet := true
## The clip's own foot contact (0..1) when it carries one (AGLS clips:
## contact_l / contact_r curves), set by the model each frame; -1: decide
## from the foot's height instead.
var contact_curve := [-1.0, -1.0]
## Stand tall (deg): the knee bend wanted on the weight-bearing leg; 0 = the
## clip's own stance (fights keep their crouch). Set per state by BoyModel.
var upright_knee := 0.0
const MAX_RAISE := 0.14
## Pelvis drop allowed to keep planted feet in reach, and the fraction of the
## leg's length a planted leg may extend to: 0.996 leaves the knee ~10 deg
## (2 acos(REACH) for thigh ~ shin), short of locked straight.
const MAX_DROP := 0.06
## The widest a leg may swing from vertical under its hip (rad).
const LEG_SIDE := deg_to_rad(30.0)
const LEG_FWD := deg_to_rad(40.0)
## Out of a fight a running stride reaches further fore and aft.
const LEG_FWD_FREE := deg_to_rad(55.0)
## No foot target ever goes past this from vertical (locked or not).
const LEG_HARD := deg_to_rad(50.0)
const REACH := 0.996
var _over := [false, false]
var _raise := 0.0
## Stride warping (BoyModel._gait): feet spread along stride_dir about the
## hips by this factor before they are pinned; 1 = the clip's own stride.
var stride := 1.0
var stride_dir := Vector3.ZERO
var _bones := {}
var _off := [0.0, 0.0]
var _pelvis := 0.0
var debug := {}
# contact_update state per foot
var _c_state := [false, false]
var _c_lock := [false, false]
var _c_pos: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_vel: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_point: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_target: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_off_p: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_off_v: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO]
var _c_init := false
var _c_yaw := [0.0, 0.0]
var _c_free_t := [0.0, 0.0]
var _prev_root := Vector3.INF
var locks := 0                      # heel strikes so far (tests)
## The sand's normal under each foot and how planted the foot is in the
## clip: BoyFootKeep lays the planted soles on the sand after the leg IK.
var ground_n: Array[Vector3] = [Vector3.UP, Vector3.UP]
var planted := [0.0, 0.0]


func _ready() -> void:
	var sk := get_skeleton()
	if sk == null:
		return
	for k in ["LeftFoot", "RightFoot", "LeftLowerLeg", "RightLowerLeg", "LeftUpperLeg", "RightUpperLeg", "Hips"]:
		_bones[k] = sk.find_bone(k)


## Forget the locks (teleports, respawns, leaving the ground).
func reset_contacts() -> void:
	_c_init = false
	_c_lock = [false, false]
	_c_state = [false, false]


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or model == null or targets.size() < 2 or int(_bones.get("Hips", -1)) < 0:
		return
	var space := sk.get_world_3d().direct_space_state
	var root_y := model.global_position.y
	var up := Vector3.UP
	var feet := ["LeftFoot", "RightFoot"]
	var knees := ["LeftLowerLeg", "RightLowerLeg"]
	var want := [0.0, 0.0]
	var world_feet: Array[Vector3] = []
	var plant_w := [0.0, 0.0]
	var heights := [0.0, 0.0]
	for i in 2:
		var fb: int = _bones[feet[i]]
		var foot := sk.global_transform * sk.get_bone_global_pose(fb).origin
		world_feet.append(foot)
		# planted in the clip: the ankle is near its standing height
		var h := foot.y - root_y - ANKLE_H
		heights[i] = h
		plant_w[i] = 1.0 - smoothstep(0.03, 0.16, h)
		planted[i] = plant_w[i]
		var q := PhysicsRayQueryParameters3D.create(foot + up * 0.55, foot - up * 0.7, Combat.LAYER_WORLD)
		var hit := space.intersect_ray(q)
		ground_n[i] = Vector3.UP
		if not hit.is_empty():
			want[i] = clampf((hit["position"] as Vector3).y - root_y, -MAX_ADJUST, MAX_ADJUST)
			ground_n[i] = (hit["normal"] as Vector3).normalized()
	var k := 1.0 - exp(-SMOOTH * delta)
	for i in 2:
		_off[i] = lerpf(_off[i], want[i] * plant_w[i], k)
	# the pelvis drops by the deeper foot (never rises: the capsule holds it)
	_pelvis = lerpf(_pelvis, minf(0.0, minf(_off[0], _off[1])), k)
	var hb: int = _bones["Hips"]
	var down_local := sk.global_basis.inverse() * Vector3(0, _pelvis, 0)
	sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + down_local)
	# a teleport (respawn, cutscene) drops the locks
	var root := model.global_position
	if _prev_root != Vector3.INF and root.distance_to(_prev_root) > 2.0:
		reset_contacts()
	var speed := 0.0 if _prev_root == Vector3.INF else Vector2(root.x - _prev_root.x, root.z - _prev_root.z).length() / maxf(delta, 1e-4)
	_prev_root = root
	var hips_w := sk.global_transform * sk.get_bone_global_pose(hb).origin
	for i in 2:
		var p := world_feet[i]
		if stride_dir != Vector3.ZERO and absf(stride - 1.0) > 0.01:
			var along := (p - hips_w).dot(stride_dir)
			p += stride_dir * along * (stride - 1.0)
		if lock_feet:
			# a lock point already out of the leg's reach (even with the
			# pelvis down by MAX_DROP) lets go now, not a frame late
			if _c_lock[i] and not _reachable(sk, i, Vector3(_c_point[i].x, root_y + ANKLE_H + _off[i], _c_point[i].z)):
				_over[i] = true
			var in_contact: bool = heights[i] < (CONTACT_OFF if _c_state[i] else CONTACT_ON)
			if contact_curve[i] >= 0.0:
				in_contact = contact_curve[i] > 0.5
			p = _contact_update(i, p, in_contact, delta, speed)
		elif _c_init:
			reset_contacts()
		# the sole never goes below the sand: the clip's foot height counts
		# only upward (heel and toe lift), from the ankle's standing height
		var base_y := root_y + ANKLE_H + maxf(heights[i], 0.0)
		var tgt: Vector3 = Vector3(p.x, base_y, p.z) + up * (_off[i] + _pelvis * (1.0 - plant_w[i]))
		# a leg never swings out toward the horizontal: the foot stays in a
		# cone under its hip (LEG_SIDE sideways, LEG_FWD fore and aft); a
		# locked foot outside it lets go and steps
		var hip := sk.global_transform * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
		var drop := maxf(hip.y + minf(_raise, 0.0) - 0.04 - tgt.y, 0.2)
		var rel := model.global_basis.inverse() * Vector3(tgt.x - hip.x, 0.0, tgt.z - hip.z)
		var lim_x := drop * tan(LEG_SIDE)
		var lim_z := drop * tan(LEG_FWD if model.get("armed") else LEG_FWD_FREE)
		var cx := clampf(rel.x, -lim_x, lim_x)
		var cz := clampf(rel.z, -lim_z, lim_z)
		if absf(cx - rel.x) > 0.01 or absf(cz - rel.z) > 0.01:
			if _c_lock[i]:
				# a planted foot is not dragged in: it lets go (the unlock is
				# inertialized next frame) and steps; only the hard limit
				# holds it meanwhile
				_over[i] = true
				var hl := drop * tan(LEG_HARD)
				cx = clampf(rel.x, -hl, hl)
				cz = clampf(rel.z, -hl, hl)
			var w := model.global_basis * Vector3(cx, 0.0, cz)
			tgt = Vector3(hip.x + w.x, tgt.y, hip.z + w.z)
		targets[i].global_position = tgt
		var kb: int = _bones[knees[i]]
		if kb >= 0 and poles.size() == 2:
			var knee := sk.global_transform * sk.get_bone_global_pose(kb).origin
			poles[i].global_position = knee + model.global_basis * Vector3(0, 0, -0.6) + up * _pelvis
	# Reach: a planted foot must stay within the leg's length of the hip.
	# Stride warping and the lock leave the trailing foot behind; past full
	# extension the IK fell short and the foot was dragged up to 7 cm. In
	# human gait the pelvis is lowest in double support (the compass /
	# inverted-pendulum walk): so the pelvis may DROP too, to the height at
	# which every planted leg reaches its foot at REACH of its length,
	#   r_max = sqrt((REACH L)^2 - h^2) - v
	# and a foot still out of reach after MAX_DROP lets go (heel-off).
	var want_raise := 0.0
	var reach_raise := INF
	var first := true
	for i in 2:
		_over[i] = false
		if plant_w[i] < 0.5:
			continue
		var ul := sk.global_transform * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
		var ll := sk.global_transform * sk.get_bone_global_pose(_bones[knees[i]]).origin
		var ft := sk.global_transform * sk.get_bone_global_pose(_bones[feet[i]]).origin
		var a := ul.distance_to(ll)
		var b := ll.distance_to(ft)
		var tgt := targets[i].global_position
		var hz := Vector2(ul.x - tgt.x, ul.z - tgt.z).length()
		var lmax := (a + b) * REACH
		if hz >= lmax:
			_over[i] = _c_lock[i]
			continue
		var r_max := sqrt(lmax * lmax - hz * hz) - (ul.y - tgt.y)
		if r_max < -MAX_DROP:
			_over[i] = _c_lock[i]
		reach_raise = minf(reach_raise, r_max)
		# stand tall: the souls-like clips stand and move in a fighter's
		# crouch (knees 30-40 deg at rest, 60-86 deg at a run). Out of a
		# fight a child stands nearly straight, so the pelvis rises until the
		# weight-bearing leg reaches the hip-to-ankle distance of the wanted
		# knee bend phi (law of cosines, knee angle PI - phi):
		#   d^2 = a^2 + b^2 + 2 a b cos(phi),  raise = sqrt(d^2 - h^2) - v
		if upright_knee > 0.0:
			var d := sqrt(a * a + b * b + 2.0 * a * b * cos(deg_to_rad(upright_knee)))
			if d > hz:
				var dv := sqrt(d * d - hz * hz) - (ul.y - tgt.y)
				want_raise = dv if first else minf(want_raise, dv)
				first = false
	want_raise = clampf(minf(want_raise, reach_raise), -MAX_DROP, MAX_RAISE)
	# drop fast (the reach is a hard limit), rise gently
	var rate := 30.0 if want_raise < _raise else 8.0
	_raise = lerpf(_raise, want_raise, 1.0 - exp(-rate * delta))
	if absf(_raise) > 1e-4:
		sk.set_bone_pose_position(hb, sk.get_bone_pose_position(hb) + sk.global_basis.inverse() * Vector3(0, _raise, 0))
	debug = {"off_l": _off[0], "off_r": _off[1], "pelvis": _pelvis, "lock_l": _c_lock[0], "lock_r": _c_lock[1], "raise": _raise,
		"h_l": heights[0], "h_r": heights[1]}


## Whether the leg i can reach an ankle position p with the pelvis lowered
## by at most MAX_DROP (REACH of its length).
func _reachable(sk: Skeleton3D, i: int, p: Vector3) -> bool:
	var ul := sk.global_transform * sk.get_bone_global_pose(_bones[["LeftUpperLeg", "RightUpperLeg"][i]]).origin
	var ll := sk.global_transform * sk.get_bone_global_pose(_bones[["LeftLowerLeg", "RightLowerLeg"][i]]).origin
	var ft := sk.global_transform * sk.get_bone_global_pose(_bones[["LeftFoot", "RightFoot"][i]]).origin
	var lmax := (ul.distance_to(ll) + ll.distance_to(ft)) * REACH
	var hz := Vector2(ul.x - p.x, ul.z - p.z).length()
	if hz >= lmax:
		return false
	return sqrt(lmax * lmax - hz * hz) - (ul.y + _raise - p.y) >= -MAX_DROP


## Holden's contact_update for foot i (world space): returns the foot
## position to solve to.
func _contact_update(i: int, input: Vector3, input_state: bool, dt: float, speed: float) -> Vector3:
	if not _c_init:
		for j in 2:
			_c_pos[j] = input
			_c_point[j] = input
			_c_target[j] = input
			_c_off_p[j] = Vector3.ZERO
			_c_off_v[j] = Vector3.ZERO
			_c_vel[j] = Vector3.ZERO
		_c_init = true
	var input_vel := (input - _c_target[i]) / (dt + 1e-8)
	_c_target[i] = input
	# inertialize_update toward the lock point (or the clip's foot)
	var r := BoyInertia.decay(_c_off_p[i], _c_off_v[i], LOCK_HALFLIFE, dt)
	_c_off_p[i] = r[0]
	_c_off_v[i] = r[1]
	var goal := _c_point[i] if _c_lock[i] else input
	_c_pos[i] = goal + _c_off_p[i]
	_c_vel[i] = (Vector3.ZERO if _c_lock[i] else input_vel) + _c_off_v[i]
	var yaw := model.global_rotation.y
	# a turn frees one foot at a time (the other stays planted): he steps
	# round, he does not hop
	var turned: bool = absf(angle_difference(_c_yaw[i], yaw)) > TURN_UNLOCK and _c_lock[1 - i]
	var unlock: bool = _c_lock[i] and ((_c_point[i] - input).length() > UNLOCK_RADIUS or turned or _over[i])
	if not _c_lock[i]:
		_c_free_t[i] += dt
	var restep: bool = not _c_lock[i] and _c_state[i] and input_state and _c_free_t[i] > RESTEP and _c_off_p[i].length() < 0.02
	if (not _c_state[i] and input_state) or restep:
		_c_lock[i] = true
		_c_point[i] = _c_pos[i]
		# inertialize_transition(src = input, dst = lock point at rest), with
		# one change: the ground stops the heel (an impulse), so the landing
		# velocity is not carried into the spring (Holden carries it, which
		# lets the planted foot glide ~v0 / (e y) ~ 5 cm and come back)
		_c_off_p[i] = (input + _c_off_p[i]) - _c_point[i]
		_c_off_v[i] = Vector3.ZERO
		_c_yaw[i] = yaw
		if restep:
			_c_state[i] = input_state
			return _c_pos[i]
		locks += 1
		var heading := Combat.flat(-model.global_basis.z).normalized()
		stepped.emit(i, Vector3(_c_point[i].x, model.global_position.y, _c_point[i].z), heading, speed)
	elif (_c_lock[i] and _c_state[i] and not input_state) or unlock:
		_c_lock[i] = false
		_c_free_t[i] = 0.0
		# inertialize_transition(src = lock point at rest, dst = input)
		_c_off_p[i] = (_c_point[i] + _c_off_p[i]) - input
		_c_off_v[i] = _c_off_v[i] - input_vel
	_c_state[i] = input_state
	return _c_pos[i]

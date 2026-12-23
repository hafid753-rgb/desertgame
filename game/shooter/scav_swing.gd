class_name ScavSwing
extends SpringBoneSimulator3D
## What hangs on the scavenger swings: the coat below the belt, the point of
## the scarf, pouches, canteen, knife, amulet. Godot's own spring bones, on the
## bones tools/scavenger/rig.py hangs under AGLS's (no AGLS bone is moved), the
## legs pushing the coat out of their way. Runs after every AGLS layer.
## Audit: -- swing=off.

## [first bone, last bone, length past the last, radius, stiffness, drag, gravity, the legs push it]
## front panels hold to what ScavCoat gives them, the back ones hang and trail
## [panel, stiffness, drag, gravity]
const COAT := [["f", 9.0, 0.62, 0.3], ["s", 7.0, 0.6, 0.5], ["t", 5.0, 0.55, 0.8], ["b", 4.4, 0.52, 0.9]]
const HUNG := [["scarf_1", "scarf_2", 0.05, 0.01, 2.2, 0.5, 0.35, false], ["pouch_fl", "pouch_fl", 0.1, 0.035, 5.0, 0.55, 0.5, true],
	["pouch_fr", "pouch_fr", 0.1, 0.04, 5.0, 0.55, 0.5, true], ["pouch_b", "pouch_b", 0.1, 0.035, 5.0, 0.55, 0.5, false],
	["canteen", "canteen", 0.12, 0.05, 2.6, 0.4, 0.9, true], ["knife", "knife", 0.25, 0.02, 2.4, 0.4, 0.9, true],
	["amulet", "amulet", 0.07, 0.005, 0.8, 0.3, 1.0, false]]
## Thigh and shin with the trousers on: [bone, next, radius, from, to] (shares of its length)
const LEGS := [["UpperLeg", "LowerLeg", 0.102, 0.05, 0.5], ["UpperLeg", "LowerLeg", 0.082, 0.5, 1.0], ["LowerLeg", "Foot", 0.072, 0.0, 0.8]]
const SEAT := [0.075, -0.045, -0.048, 0.072]                      # each side, up, forward, radius
## How much of his own speed blows through the coat.
const WIND := 0.35

static var _OFF := OS.get_cmdline_user_args().has("swing=off")
var _center: Node3D
var _last := Vector3.INF
var _wind := Vector3.ZERO


static func fits(sk: Skeleton3D) -> bool:
	return sk.find_bone("coat_fl_1") >= 0 and not _OFF


func setup(sk: Skeleton3D) -> void:
	# the swing is measured from a point that goes where he goes but does not
	# turn with him: his turns throw the coat, his speed does not tear it off
	_center = Node3D.new()
	_center.name = "SwingCenter"
	_center.top_level = true
	add_child(_center)
	var legs: Array[SpringBoneCollision3D] = []
	for side in ["Left", "Right"]:
		for l in LEGS:
			var next := sk.get_bone_rest(sk.find_bone(side + l[1])).origin
			var c := SpringBoneCollisionCapsule3D.new()
			c.name = "%s%s%d" % [side, l[0], legs.size()]
			add_child(c)
			c.bone_name = side + l[0]
			c.radius = l[2]
			c.height = next.length() * (l[4] - l[3]) + 2.0 * float(l[2])
			c.position_offset = next * (l[3] + l[4]) * 0.5
			c.rotation_offset = Quaternion(Vector3.UP, next.normalized())
			legs.append(c)
	# and what he sits on
	var hips := sk.get_bone_global_rest(sk.find_bone("Hips"))
	for x in [-float(SEAT[0]), float(SEAT[0])]:
		var g := SpringBoneCollisionSphere3D.new()
		g.name = "Seat" + ("R" if x < 0.0 else "L")
		add_child(g)
		g.bone_name = "Hips"
		g.radius = SEAT[3]
		g.position_offset = hips.affine_inverse() * (hips.origin + Vector3(x, SEAT[1], SEAT[2]))
		legs.append(g)
	var all := []
	for c in COAT:
		for side in "lr":
			# the last bone reaches as far down as the one before it
			var last := sk.get_bone_global_rest(sk.find_bone("coat_%s%s_3" % [c[0], side])).origin
			var reach := last.distance_to(sk.get_bone_global_rest(sk.find_bone("coat_%s%s_2" % [c[0], side])).origin)
			all.append(["coat_%s%s_1" % [c[0], side], "coat_%s%s_3" % [c[0], side], reach, 0.012, c[1], c[2], c[3], true])
	all.append_array(HUNG.filter(func(h: Array) -> bool: return sk.find_bone(h[0]) >= 0 and sk.find_bone(h[1]) >= 0))
	setting_count = all.size()
	for i in all.size():
		var s: Array = all[i]
		set_root_bone_name(i, s[0])
		set_end_bone_name(i, s[1])
		set_extend_end_bone(i, true)
		set_end_bone_direction(i, SkeletonModifier3D.BONE_DIRECTION_FROM_PARENT)
		set_end_bone_length(i, s[2])
		set_center_from(i, SpringBoneSimulator3D.CENTER_FROM_NODE)
		set_center_node(i, get_path_to(_center))
		set_radius(i, s[3])
		set_stiffness(i, s[4])
		set_drag(i, s[5])
		set_gravity(i, s[6])
		set_gravity_direction(i, Vector3.DOWN)
		set_enable_all_child_collisions(i, false)
		if s[7]:
			set_collision_count(i, legs.size())
			for k in legs.size():
				set_collision_path(i, k, get_path_to(legs[k]))
	# towards the hem a panel gives in to its weight, so it falls over a bent knee;
	# it swings away from the body and back, never round it (it would slip off a
	# thigh and wrap itself round the leg)
	for i in COAT.size() * 2:
		set_individual_config(i, true)
		var at := sk.get_bone_global_rest(sk.find_bone(all[i][0])).origin - hips.origin
		var along := Vector3.UP.cross(Vector3(at.x, 0.0, at.z)).normalized()
		for j in get_joint_count(i):
			var h := clampf(float(j) / 2.0, 0.0, 1.0)
			set_joint_radius(i, j, 0.012)
			set_joint_stiffness(i, j, all[i][4] * lerpf(1.0, 0.16, h))
			set_joint_drag(i, j, all[i][5])
			set_joint_gravity(i, j, lerpf(all[i][6], 1.5, h))
			set_joint_gravity_direction(i, j, Vector3.DOWN)
			var b := get_joint_bone(i, j)
			set_joint_rotation_axis(i, j, SkeletonModifier3D.ROTATION_AXIS_CUSTOM)
			set_joint_rotation_axis_vector(i, j, (sk.get_bone_global_rest(b).basis.orthonormalized().inverse() * along).normalized())


## Once a physics frame, before the pose: where he is and the wind of his run.
func follow(at: Vector3, delta: float) -> void:
	if _center == null or delta <= 0.0:
		return
	if _last == Vector3.INF or at.distance_to(_last) > 1.5:      # just placed, or moved by the game
		_last = at
		_center.global_position = at
		reset()
	var v := (at - _last) / delta
	_last = at
	_center.global_position = at
	_wind = _wind.lerp(-v.limit_length(9.0) * WIND * 0.1, 1.0 - exp(-8.0 * delta))
	external_force = _wind

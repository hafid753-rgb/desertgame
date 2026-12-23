class_name ZombieRagdoll
extends PhysicalBoneSimulator3D
## AGLS lets its zombies fall by physics (StartDeathSequence -> RagdollStart):
## every body below the pelvis simulates, the clips stop, and RagdollUpdate
## drives all joints towards their middle, the harder the faster he moves
## (0..10 m/s: 0..5000), so he falls stiffly and lies limp.
## Bodies, masses, damping, joint frames and limits are those of AGLS's own
## physics asset (tools/agls/ragdoll.py), carried over to this rig's bones.

const FILE := "res://game/art/third_party/agls/mm_zombie/ragdoll.json"
const SPRING := 5000.0             # RagdollUpdate's OutSpringRange (1/s2, acceleration mode)
const DRIVE_SCALE := 1.5           # p.Chaos.JointConstraint.AngularDriveStiffnessScale
const LAYER := 1 << 6              # the bodies' own layer: limbs meet limbs
const AXES := [Vector3.AXIS_X, Vector3.AXIS_Y, Vector3.AXIS_Z]

static var _data := {}
var bodies := {}                   # bone -> PhysicalBone3D
var without := {}                  # bodies he has lost
var started := false
var _joints: Array[Dictionary] = []
var _sk: Skeleton3D
var _start := {}
var _still := 0.0


static func data() -> Dictionary:
	if _data.is_empty() and FileAccess.file_exists(FILE):
		_data = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	return _data


## A direction or offset of the reference pose (body space, facing -Z), in the
## bone's own axes.
static func _local(rest: Basis, v: Array) -> Vector3:
	return rest.inverse() * Vector3(-float(v[0]), float(v[1]), -float(v[2]))


## A body's shapes as capsules in its bone, [bone, end, other end, radius]
## (hands and feet are boxes in AGLS: the capsule along the longest side).
static func capsules(r: Dictionary) -> Array:
	var rest := AglsLibrary.ue_rest(r["bone"]).basis.orthonormalized()
	var out := []
	for s: Dictionary in r["shapes"]:
		var c := _local(rest, s["c"])
		if s.has("r"):
			var half := _local(rest, s["axis"]).normalized() * (float(s["h"]) * 0.5 - float(s["r"]))
			out.append([r["bone"], c - half, c + half, float(s["r"])])
		else:
			var z: Array = s["size"]
			var k := 0 if z[0] >= z[1] and z[0] >= z[2] else 1 if z[1] >= z[2] else 2
			var rad := (float(z[0]) + float(z[1]) + float(z[2]) - float(z[k])) * 0.25
			var half := _local(rest, s["axes"][k]).normalized() * maxf(float(z[k]) * 0.5 - rad, 0.001)
			out.append([r["bone"], c - half, c + half, rad])
	return out


## Hangs a body on every bone and lets go at the end of this frame's pose.
## `vel`: bone -> [linear, angular] velocity it had. The shot: AGLS adds a
## radial impulse where it hit (HitReactionAndDamage: 12 m/s, 25 cm, falling
## off linearly, as a change of velocity), measured to the bodies' middles.
const PUNCH_RADIUS := 0.25
func fall(sk: Skeleton3D, vel: Dictionary, at := Vector3.INF, punch := 0.0) -> void:
	_sk = sk
	_start = {"vel": vel, "at": at, "punch": punch}
	for r: Dictionary in data()["bodies"]:
		if without.has(r["bone"]):
			continue
		var rest := AglsLibrary.ue_rest(r["bone"]).basis.orthonormalized()
		var pb := PhysicalBone3D.new()
		pb.name = "Body_" + String(r["bone"])
		pb.bone_name = r["bone"]
		pb.mass = float(r["mass"])
		pb.friction = 0.7
		pb.bounce = 0.05
		pb.linear_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		pb.linear_damp = 0.01
		pb.angular_damp_mode = PhysicalBone3D.DAMP_MODE_REPLACE
		pb.angular_damp = float(r["damp"])
		pb.collision_layer = LAYER
		pb.collision_mask = 1 | LAYER
		var inertia := Vector2.ZERO                          # about the long axis, across it
		for s: Dictionary in r["shapes"]:
			var cs := CollisionShape3D.new()
			var y: Vector3
			var b: Basis
			if s.has("r"):
				var cap := CapsuleShape3D.new()
				cap.radius = float(s["r"])
				cap.height = float(s["h"])
				cs.shape = cap
				y = _local(rest, s["axis"]).normalized()
				var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
				b = Basis(x, y, x.cross(y))
				if inertia == Vector2.ZERO:
					inertia = pb.mass * Vector2(0.5 * cap.radius * cap.radius, cap.height * cap.height / 12.0 + cap.radius * cap.radius * 0.25)
			else:
				var box := BoxShape3D.new()
				var z: Array = s["size"]
				box.size = Vector3(z[0], z[1], z[2])
				cs.shape = box
				var bx := _local(rest, s["axes"][0]).normalized()
				var by := _local(rest, s["axes"][1]).normalized()
				b = Basis(bx, by, bx.cross(by))
				inertia = pb.mass * Vector2(1, 1) * (box.size.length_squared() / 18.0)
			cs.transform = Transform3D(b.orthonormalized(), _local(rest, s["c"]))
			pb.add_child(cs)
		pb.set_meta("inertia", inertia)
		pb.set_meta("middle", _local(rest, r["shapes"][0]["c"]))
		add_child(pb)
		bodies[r["bone"]] = pb
	active = true
	sk.skeleton_updated.connect(_let_go, CONNECT_ONE_SHOT)


## Inside the skeleton's update, where the bones still have the drawn pose
## (outside it they read as the unmodified one).
func _let_go() -> void:
	var pose := []
	for i in _sk.get_bone_count():
		pose.append(_sk.get_bone_pose(i))
	var g := {}
	for n in bodies:
		g[n] = _sk.get_bone_global_pose(_sk.find_bone(n)).orthonormalized()
	physical_bones_start_simulation()
	var ps := PhysicsServer3D
	for j: Dictionary in data()["joints"]:
		if without.has(j["parent"]) or without.has(j["child"]):
			continue
		var a: PhysicalBone3D = bodies[j["parent"]]
		var b: PhysicalBone3D = bodies[j["child"]]
		var fa := _frame(AglsLibrary.ue_rest(j["parent"]).basis.orthonormalized(), j["a"])
		var fb := _frame(AglsLibrary.ue_rest(j["child"]).basis.orthonormalized(), j["b"])
		var rid := ps.joint_create()
		ps.joint_make_generic_6dof(rid, a.get_rid(), Transform3D(fa, (g[j["parent"]] as Transform3D).affine_inverse() * (g[j["child"]] as Transform3D).origin), b.get_rid(), Transform3D(fb, Vector3.ZERO))
		ps.joint_disable_collisions_between_bodies(rid, true)
		for k in 3:
			var ax: Vector3.Axis = AXES[k]
			ps.generic_6dof_joint_set_flag(rid, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_LINEAR_LIMIT, true)
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_LOWER_LIMIT, 0.0)
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_LINEAR_UPPER_LIMIT, 0.0)
			var deg := float(j["limits"][k])
			ps.generic_6dof_joint_set_flag(rid, ax, PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_LIMIT, deg >= 0.0)
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_LOWER_LIMIT, -deg_to_rad(maxf(deg, 0.0)))
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_UPPER_LIMIT, deg_to_rad(maxf(deg, 0.0)))
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_EQUILIBRIUM_POINT, 0.0)
			ps.generic_6dof_joint_set_param(rid, ax, PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_DAMPING, 0.0)
		# acceleration mode: the drive works on the two bodies' joint inertia
		var ia: Vector2 = a.get_meta("inertia")
		var ib: Vector2 = b.get_meta("inertia")
		var across := 1.0 / (1.0 / ia.y + 1.0 / ib.y)
		_joints.append({"rid": rid, "inertia": Vector3(1.0 / (1.0 / ia.y + 1.0 / ib.x), across, across), "on": false})
	var pairs := {}
	for p: Array in data()["free"]:
		pairs[p[0] + p[1]] = true
		pairs[p[1] + p[0]] = true
	var names := bodies.keys()
	for i in names.size():
		for k in range(i + 1, names.size()):
			if not pairs.has(names[i] + names[k]):
				ps.body_add_collision_exception(bodies[names[i]].get_rid(), bodies[names[k]].get_rid())
				ps.body_add_collision_exception(bodies[names[k]].get_rid(), bodies[names[i]].get_rid())
	var vel: Dictionary = _start["vel"]
	for n in bodies:
		var pb: PhysicalBone3D = bodies[n]
		if vel.has(n):
			pb.linear_velocity = vel[n][0]
			pb.angular_velocity = vel[n][1]
		if float(_start["punch"]) > 0.0 and _start["at"] != Vector3.INF:
			var mid := _sk.global_transform * (g[n] as Transform3D) * (pb.get_meta("middle") as Vector3)
			var d := mid.distance_to(_start["at"])
			if d < PUNCH_RADIUS:
				pb.linear_velocity += (mid - (_start["at"] as Vector3)).normalized() * float(_start["punch"]) * (1.0 - d / PUNCH_RADIUS)
	started = true
	# bones without a body (fingers, toes) keep the pose he died in
	(func() -> void:
		for i in pose.size():
			_sk.set_bone_pose(i, pose[i])).call_deferred()


func _frame(rest: Basis, axes: Array) -> Basis:
	var x := _local(rest, axes[0]).normalized()
	var y := _local(rest, axes[1])
	y = (y - x * x.dot(y)).normalized()
	return Basis(x, y, x.cross(y))


func _physics_process(dt: float) -> void:
	if not started:
		return
	var v := (bodies["Hips"] as PhysicalBone3D).linear_velocity.length()
	var k := clampf(v / 10.0, 0.0, 1.0) * SPRING * DRIVE_SCALE
	var ps := PhysicsServer3D
	for j in _joints:
		var on := k > 1.0
		for i in 3:
			if on:
				ps.generic_6dof_joint_set_param(j["rid"], AXES[i], PhysicsServer3D.G6DOF_JOINT_ANGULAR_SPRING_STIFFNESS, k * (j["inertia"] as Vector3)[i])
			if on != j["on"]:
				ps.generic_6dof_joint_set_flag(j["rid"], AXES[i], PhysicsServer3D.G6DOF_JOINT_FLAG_ENABLE_ANGULAR_SPRING, on)
		j["on"] = on
	_still = _still + dt if v < 0.03 else 0.0
	if _still > 2.0:
		set_physics_process(false)             # he lies; the bodies go to sleep by themselves


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for j in _joints:
			PhysicsServer3D.free_rid(j["rid"])


## Where he lies now (the hips), world.
func hips() -> Vector3:
	return (bodies["Hips"] as PhysicalBone3D).global_position if started else Vector3.INF

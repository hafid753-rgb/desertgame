class_name ZombieModel
extends Node3D
## A zombie's body on AGLS's skeleton, moved by AGLS's zombie AnimBP as ported
## in AglsZombieCore (matching) and ZombieLayer (attack, posture, hits, look),
## then Foot Placement + leg IK as the player's and the added joints.
## Bodies: tools/zombie/ (local, like every model with AGLS's joints in it).

const BODY := "res://game/art/zombie/Zombie_%s.glb"
const WHO := ["worker", "guard"]

signal stepped(side: int, at: Vector3)

var rig: Node3D
var skel: Skeleton3D
var core: AglsZombieCore
var stack: AglsBlendStack
var layer: ZombieLayer
var inertia: BoyInertia
var feet: AglsFootPlacement
var ik: BoyLimbIK
var joints: NorthJoints
var ragdoll: ZombieRagdoll
var _to_body := Transform3D.IDENTITY
## The drawn pose of the bones others ask for, taken at the end of the
## skeleton's update (outside it the bones read as the unmodified pose).
var _drawn := {}                   # bone -> Transform3D, in the skeleton
var _before := {}
var _shapes: Array = []            # [bone, end, other end, radius], in the bone
var _dt := 1.0 / 60.0


static func available() -> bool:
	return AglsZombieCore.available() and ResourceLoader.exists(AglsBlendStack.MMDB % "zombie") and ResourceLoader.exists(BODY % WHO[0])


func build(who: String) -> void:
	rig = (load(BODY % who) as PackedScene).instantiate()
	add_child(rig)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)       # glTF faces +Z, the body -Z
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	for a in rig.find_children("*", "AnimationPlayer", true, false):
		a.queue_free()
	ZombieLook.apply(rig)
	core = AglsZombieCore.new()
	stack = AglsBlendStack.new()
	stack.name = "AglsBlendStack"
	stack.data = core.data
	skel.add_child(stack)
	var nd: Node = skel
	while nd != self:
		_to_body = (nd as Node3D).transform * _to_body
		nd = nd.get_parent()
	stack.to_body = _to_body
	stack.history = core.history
	core.stack = stack
	inertia = BoyInertia.new()
	inertia.name = "Inertia"
	skel.add_child(inertia)
	layer = ZombieLayer.new()
	layer.name = "ZombieLayer"
	layer.core = core
	layer.data = core.data
	layer.stack = stack
	skel.add_child(layer)
	layer.setup(skel)
	_build_feet()
	for r: Dictionary in ZombieRagdoll.data().get("bodies", []):
		_drawn[r["bone"]] = skel.get_bone_global_rest(skel.find_bone(r["bone"]))
		_shapes.append_array(ZombieRagdoll.capsules(r))
	skel.skeleton_updated.connect(_record)
	if NorthJoints.fits(skel):
		joints = NorthJoints.new()
		joints.name = "Joints"
		skel.add_child(joints)
		joints.setup(skel)


func _build_feet() -> void:
	var t: Array[Node3D] = []
	for i in 4:
		var n := Node3D.new()
		add_child(n)
		t.append(n)
	feet = AglsFootPlacement.new()
	feet.name = "FootPlacement"
	feet.model = self
	feet.targets = [t[0], t[1]] as Array[Node3D]
	feet.poles = [t[2], t[3]] as Array[Node3D]
	feet.stepped.connect(func(side: int, at: Vector3, _h: Vector3, _s: float) -> void: stepped.emit(side, at))
	skel.add_child(feet)
	ik = BoyLimbIK.new()
	ik.name = "LegIK"
	skel.add_child(ik)
	ik.set_setting_count(2)
	for i in 2:
		var s: String = ["Left", "Right"][i]
		ik.set_root_bone_name(i, s + "UpperLeg")
		ik.set_middle_bone_name(i, s + "LowerLeg")
		ik.set_end_bone_name(i, s + "Foot")
		ik.set_target_node(i, ik.get_path_to(t[i]))
		ik.set_pole_node(i, ik.get_path_to(t[2 + i]))
	ik.keep_end_rotation = true


## One frame: `s` as AglsZombieCore.update() takes it.
func animate(dt: float, s: Dictionary) -> void:
	if ragdoll:
		return
	_dt = dt
	core.near_attack = layer.near
	core.update(dt, s)
	layer.speed = Vector2((s["vel"] as Vector3).x, (s["vel"] as Vector3).z).length()
	layer.crawling = int(s.get("movement_state", 1)) == AglsZombieCore.STATE_CRAWL
	# the visual root: its own yaw and lead on the capsule
	var par := get_parent() as Node3D
	rotation.y = angle_difference(par.global_rotation.y, core.mesh_yaw)
	position = par.global_basis.inverse() * core.mesh_offset
	# GetFootsIK_Alpha: on the ground, upright, and not lying or falling
	var on := not layer.crawling and core.montage.is_empty()
	if feet.active and not on:
		feet.reset_contacts()
	feet.active = on
	ik.active = on
	if on:
		feet.foot_speed = [stack.curve("footspeed_l"), stack.curve("footspeed_r")]
		feet.disable_lock = [0.0, 0.0]
		feet.disable_leg = maxf(stack.curve("disable_footik_r"), layer.attack * 0.0)
		for i in 2:
			var fs := float(feet.foot_speed[i])
			feet.contact_curve[i] = 1.0 if fs < (90.0 if float(feet.contact_curve[i]) > 0.5 else 60.0) else 0.0


## A full-body clip on AGLS's BaseLayer slots.
func play(clip: String, t0 := 0.0, rate := 1.0, end := -1.0, blend_in := 0.25, blend_out := 0.25) -> void:
	core.play_montage(clip, t0, rate, end, blend_in, blend_out)


func playing() -> String:
	return String(core.montage.get("clip", ""))


## Where the head looks, flat, world.
func facing() -> Vector3:
	var f := skel.global_basis * (_drawn["Head"] as Transform3D).basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.2 else Vector3.ZERO


## The body the ray meets first in the drawn pose: {bone, at, normal, dist},
## or {} (AGLS's bullets hit the bodies of its physics asset, not the capsule).
func ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var best := {}
	var near := length
	var g := skel.global_transform
	for r: Array in _shapes:
		var b: Transform3D = g * (_drawn[r[0]] as Transform3D)
		if ragdoll and ragdoll.started:
			b = (ragdoll.bodies[r[0]] as Node3D).global_transform
		var a1 := b * (r[1] as Vector3)
		var a2 := b * (r[2] as Vector3)
		var t := _ray_capsule(from, dir, a1, a2, r[3])
		if t >= 0.0 and t < near:
			near = t
			var at := from + dir * t
			best = {"bone": r[0], "at": at, "dist": t, "normal": (at - Geometry3D.get_closest_point_to_segment(at, a1, a2)).normalized()}
	return best


## Distance along the ray to a capsule from a to b, or -1.
static func _ray_capsule(o: Vector3, d: Vector3, a: Vector3, b: Vector3, r: float) -> float:
	var ab := b - a
	var ao := o - a
	var l2 := ab.length_squared()
	var along := ab.dot(d)
	var up := ab.dot(ao)
	var qa := l2 - along * along
	var qb := l2 * d.dot(ao) - up * along
	var qc := l2 * ao.length_squared() - up * up - r * r * l2
	if qa > 1e-9:
		var disc := qb * qb - qa * qc
		if disc < 0.0:
			return -1.0
		var t := (-qb - sqrt(disc)) / qa
		var y := up + t * along
		if y > 0.0 and y < l2:
			return t if t >= 0.0 else -1.0
		ao = ao if y <= 0.0 else o - b
	elif along < 0.0:
		ao = o - b
	# the round ends
	var hb := d.dot(ao)
	var hc := ao.length_squared() - r * r
	var dh := hb * hb - hc
	if dh < 0.0:
		return -1.0
	var te := -hb - sqrt(dh)
	return te if te >= 0.0 else -1.0


func _record() -> void:
	if ragdoll and ragdoll.started:
		return
	_before = _drawn.duplicate()
	for b in _drawn:
		_drawn[b] = skel.get_bone_global_pose(skel.find_bone(b))


## A bone's place in the world, as last drawn (the bones AGLS's ragdoll has).
func at_bone(bone: String) -> Vector3:
	return (skel.global_transform * (_drawn[bone] as Transform3D)).origin


## He falls by physics from the pose and the speed of the moment; `v` is the
## body's own velocity, `punch` the shot's radial impulse at `at` (m/s).
func fall(v: Vector3, at := Vector3.INF, punch := 0.0) -> void:
	if ragdoll:
		return
	var vel := {}
	var g := skel.global_basis
	for b in _drawn:
		var now: Transform3D = _drawn[b]
		var was: Transform3D = _before.get(b, now)
		var q := (now.basis.orthonormalized() * was.basis.orthonormalized().inverse()).get_rotation_quaternion()
		vel[b] = [v + g * ((now.origin - was.origin) / _dt).limit_length(8.0), g * (q.get_axis() * wrapf(q.get_angle(), -PI, PI) / _dt).limit_length(12.0) if q.get_angle() > 1e-4 else Vector3.ZERO]
	ragdoll = ZombieRagdoll.new()
	ragdoll.name = "Ragdoll"
	skel.add_child(ragdoll)
	if joints:
		skel.move_child(ragdoll, joints.get_index())
	ragdoll.fall(skel, vel, at, punch)
	skel.skeleton_updated.connect(func() -> void:
		for m in [stack, inertia, layer, feet, ik]:
			(m as SkeletonModifier3D).set_deferred("active", false), CONNECT_ONE_SHOT)

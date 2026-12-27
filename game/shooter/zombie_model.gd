class_name ZombieModel
extends Node3D
## A zombie's body on AGLS's skeleton, moved by AGLS's zombie AnimBP as ported
## in AglsZombieCore (matching) and ZombieLayer (attack, posture, hits, look),
## then Foot Placement + leg IK as the player's and the added joints.
## Bodies: tools/zombie/ (local, like every model with AGLS's joints in it).

const BODY := "res://game/art/zombie/Zombie_%s.glb"
const WHO := ["worker", "guard", "elder", "merchant", "herder"]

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
## Coming apart, as AGLS's do (BreakPhysicAssetBodies): the body that is shot
## through goes, and all below it: [limb (0, 1 the arms, 2, 3 the legs, 4 the
## head), metres down it, the bodies that go]. The places are tools/zombie/'s.
const CUTS := {"UpperArm": [0, 0.125, ["UpperArm", "LowerArm", "Hand"]], "LowerArm": [0, 0.365, ["LowerArm", "Hand"]], "Hand": [0, 0.365, ["LowerArm", "Hand"]],
	"UpperLeg": [2, 0.200, ["UpperLeg", "LowerLeg", "Foot"]], "LowerLeg": [2, 0.505, ["LowerLeg", "Foot"]], "Foot": [2, 0.505, ["LowerLeg", "Foot"]],
	"Head": [4, 0.046, ["Head", "Neck"]], "Neck": [4, 0.046, ["Head", "Neck"]]}
const WHOLE := 99.0
const PIECES := 20                 # lying about at most
static var _pieces: Array[RigidBody3D] = []
var ends := [WHOLE, WHOLE, WHOLE, WHOLE, WHOLE]          # where each limb ends
var gone := {}                     # bodies he has no more
var _limb_meshes := {}             # limb -> [mesh, skin, materials]: each once more by itself
var _loose: Array = []             # cut this frame, thrown once the pose is drawn
var coat: ScavCoat
var swing: ScavSwing
var stand_in := false             # not his own body (ZombieStandIn): it stays whole


static func available() -> bool:
	return AglsZombieCore.available() and (ResourceLoader.exists(AglsBlendStack.MMDB % "zombie") or ResourceLoader.exists(AglsLibrary.PRESSED + "mmdb_zombie.res")) and (ResourceLoader.exists(BODY % WHO[0]) or ResourceLoader.exists(ZombieStandIn.BODY))


func build(who: String) -> void:
	stand_in = not ResourceLoader.exists(BODY % who)
	rig = (load(ZombieStandIn.BODY if stand_in else BODY % who) as PackedScene).instantiate()
	add_child(rig)
	rig.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)       # glTF faces +Z, the body -Z
	skel = rig.find_children("*", "Skeleton3D", true, false)[0]
	for a in rig.find_children("*", "AnimationPlayer", true, false):
		a.queue_free()
	if stand_in:
		ZombieStandIn.dress(rig, skel, who)
	else:
		ZombieLook.apply(rig)
	for m: MeshInstance3D in rig.find_children("Zombie_piece_*", "MeshInstance3D", true, false):
		var mats := []
		for i in m.mesh.get_surface_count():
			mats.append(m.get_surface_override_material(i))
		_limb_meshes[int(String(m.name).get_slice("_", 2)) - 1] = [m.mesh, m.skin, mats]
		m.free()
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
	if ScavCoat.fits(skel):                                       # a robe hangs and swings as the scavenger's coat does
		coat = ScavCoat.new()
		coat.name = "Robe"
		skel.add_child(coat)
		coat.setup(skel)
	if ScavSwing.fits(skel):
		swing = ScavSwing.new()
		swing.name = "RobeSwing"
		skel.add_child(swing)
		swing.setup(skel)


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


## Posed every so many ticks (Unreal's Update Rate Optimisation): far off it is
## not seen, and a street full of them costs half.
var every := 1
## AGLS's own: its state by distance, and whether he is in the picture at all
## (AglsDetail). Not seen he is not posed; only near the hero he goes on, one
## tick in three, for his steps are heard.
var lod := 0
var seen := true
var _rested := false
var _owed := 0.0
var _tick := int(get_instance_id() % 6)      # (not from the common random numbers: a film must come out the same)


## One frame: `s` as AglsZombieCore.update() takes it.
func animate(dt: float, s: Dictionary) -> void:
	if ragdoll:
		return
	_owed += dt
	_tick += 1
	var busy := not core.montage.is_empty() or layer.strike != "" or layer.near > 0.0 or not _loose.is_empty()
	var nth := maxi(every, 2 if lod == 3 else 1)
	if not seen and not busy:
		nth = maxi(nth, 3) if lod == 0 else 0
	var by_hand := nth != 1 and core.montage.is_empty()
	var mode := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if by_hand else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if skel.modifier_callback_mode_process != mode:
		skel.modifier_callback_mode_process = mode
	if nth == 0:
		_rested = true
		_owed = 0.0
		core.mesh_yaw = float(s["capsule_yaw"])            # (he may be told to look about before he is ever seen)
		core.mesh_offset = Vector3.ZERO
		return
	if by_hand and _tick % nth != 0:
		return
	if _rested:
		_wake()
	dt = _owed
	_owed = 0.0
	_dt = dt
	if swing:
		swing.follow(global_position, dt)
	core.near_attack = layer.near
	core.lod = mini(lod, 2)
	core.update(dt, s)
	layer.speed = Vector2((s["vel"] as Vector3).x, (s["vel"] as Vector3).z).length()
	layer.crawling = int(s.get("movement_state", 1)) == AglsZombieCore.STATE_CRAWL
	# the visual root: its own yaw and lead on the capsule
	var par := get_parent() as Node3D
	rotation.y = angle_difference(par.global_rotation.y, core.mesh_yaw)
	position = par.global_basis.inverse() * core.mesh_offset
	# GetFootsIK_Alpha: on the ground, upright, and not lying or falling
	var on := not layer.crawling and core.montage.is_empty() and lod < 2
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
	if by_hand:
		skel.advance(dt)


## Back in the picture: from where he is now, not from where he was left.
func _wake() -> void:
	_rested = false
	core.reset()
	core.mesh_yaw = (get_parent() as Node3D).global_rotation.y
	feet.reset_contacts()


## A full-body clip on AGLS's BaseLayer slots.
func play(clip: String, t0 := 0.0, rate := 1.0, end := -1.0, blend_in := 0.25, blend_out := 0.25) -> void:
	if _rested:
		_wake()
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
		if gone.has(r[0]):
			continue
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
	for l: Array in _loose:
		_throw.callv(l)
	_loose.clear()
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
	ragdoll.without = gone
	skel.add_child(ragdoll)
	if joints:
		skel.move_child(ragdoll, joints.get_index())
	ragdoll.fall(skel, vel, at, punch)
	skel.skeleton_updated.connect(func() -> void:
		for m in [stack, inertia, layer, feet, ik]:
			(m as SkeletonModifier3D).set_deferred("active", false), CONNECT_ONE_SHOT)


# --- coming apart ------------------------------------------------------------------------------

## Takes a body and all below it off; the piece flies with `v` (m/s). False if
## there is nothing to take.
func sever(bone: String, v: Vector3) -> bool:
	var side := "Left" if bone.begins_with("Left") else "Right" if bone.begins_with("Right") else ""
	var c: Array = CUTS.get(bone.trim_prefix(side), [])
	if c.is_empty() or ragdoll or stand_in or gone.has(bone):
		return false
	var limb: int = int(c[0]) + (1 if side == "Right" else 0)
	var to: float = ends[limb]
	if float(c[1]) > to - 0.01:
		return false
	ends[limb] = float(c[1])
	var off := []
	for b: String in c[2]:
		if not gone.has(side + b):
			off.append(side + b)
			gone[side + b] = true
	for m: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		m.set_instance_shader_parameter("cut_limbs", Vector4(ends[0], ends[1], ends[2], ends[3]))
		m.set_instance_shader_parameter("cut_head", Vector4(ends[4], 0.0, 0.0, WHOLE))
		if ends[4] < WHOLE and _of_head(m):
			m.visible = false
	_loose.append([limb, float(c[1]), to, off, v])
	return true


static func _of_head(m: Node) -> bool:
	return m.name.begins_with("Zombie_eyes") or m.name.begins_with("Zombie_mouth") or m.name.begins_with("Zombie_hair")


## The piece: that limb's own mesh on a skeleton stiff in the pose of the
## moment, shown from its cut on, as one falling body.
func _throw(limb: int, from: float, to: float, bones: Array, v: Vector3) -> void:
	var sk := Skeleton3D.new()
	for i in skel.get_bone_count():
		sk.add_bone(skel.get_bone_name(i))
	for i in skel.get_bone_count():
		sk.set_bone_parent(i, skel.get_bone_parent(i))
		sk.set_bone_rest(i, skel.get_bone_rest(i))
		sk.set_bone_pose(i, skel.get_bone_pose(i))
	var g := skel.global_transform
	var body := RigidBody3D.new()
	body.name = "Piece"
	body.collision_layer = ZombieRagdoll.LAYER
	body.collision_mask = 1 | ZombieRagdoll.LAYER
	body.linear_damp = 0.05
	body.angular_damp = 0.6
	body.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 0.8
	pm.bounce = 0.12
	body.physics_material_override = pm
	var at := Vector3.ZERO
	var shapes := []
	for r: Array in _shapes:
		if bones.has(r[0]):
			var b := g * skel.get_bone_global_pose(skel.find_bone(r[0]))
			shapes.append([b * (r[1] as Vector3), b * (r[2] as Vector3), float(r[3])])
			at += (shapes.back()[0] + shapes.back()[1]) * 0.5
	at /= maxf(shapes.size(), 1.0)
	body.mass = [2.5, 2.5, 7.0, 7.0, 4.5][limb]
	var home := Transform3D(Basis.IDENTITY, at)
	for q: Array in shapes:
		var cap := CapsuleShape3D.new()
		cap.radius = q[2]
		cap.height = (q[0] as Vector3).distance_to(q[1]) + 2.0 * float(q[2])
		var cs := CollisionShape3D.new()
		cs.shape = cap
		var y := ((q[1] as Vector3) - (q[0] as Vector3)).normalized() if cap.height > 2.02 * float(q[2]) else Vector3.UP
		var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
		cs.transform = home.affine_inverse() * Transform3D(Basis(x, y, x.cross(y)), ((q[0] as Vector3) + (q[1] as Vector3)) * 0.5)
		body.add_child(cs)
	sk.transform = home.affine_inverse() * g
	body.add_child(sk)
	if _limb_meshes.has(limb):
		var d := MeshInstance3D.new()
		d.mesh = _limb_meshes[limb][0]
		d.skin = _limb_meshes[limb][1]
		for i in d.mesh.get_surface_count():
			d.set_surface_override_material(i, _limb_meshes[limb][2][i])
		sk.add_child(d)
		d.skeleton = NodePath("..")
		d.set_instance_shader_parameter("cut_head", Vector4(WHOLE, limb + 1.0, from, to))
	_let_fly.call_deferred(body, home, v)


func _let_fly(body: RigidBody3D, home: Transform3D, v: Vector3) -> void:
	get_tree().current_scene.add_child(body)
	body.global_transform = home
	body.linear_velocity = v
	body.angular_velocity = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 9.0
	_pieces = _pieces.filter(func(p: Variant) -> bool: return is_instance_valid(p))
	_pieces.append(body)
	if _pieces.size() > PIECES:
		(_pieces.pop_front() as Node).queue_free()

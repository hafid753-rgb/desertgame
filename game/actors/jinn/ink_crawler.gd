class_name InkCrawler
extends Node3D
## A small spider-like jinn of the abandoned villages (owner's request; the
## procedural legs follow CBerry22's "Godot 4.0 Procedural Animation"
## technique). Nothing is keyframed:
##   * every foot has a REST spot under the body; a ray finds the ground
##     there. When the planted foot falls more than STEP_DIST behind its
##     spot, it steps: an arc (lift h sin(pi t)) to the new spot over STEP_T.
##     Legs come in two alternating sets (a tripod gait, as real insects
##     walk): a set may step only while the other set is planted.
##   * the body rides at BODY_H above the mean of its feet and tilts to the
##     plane they span, so it climbs rubble and dune slopes on its own.
##   * each leg is two segments solved analytically (two-bone IK, law of
##     cosines) with the knee up and out, drawn as tapering, slightly curved
##     ink brush strokes: an ink creature, not a machine.
## It attacks by throwing itself at you: it crouches (0.55 s, the readable
## anticipation), then LEAPS on an exact projectile arc to where you stood
## (Ballistic.launch); landing within reach hits; then it lies sprawled for
## RECOVER_T (the punish window, Dark Souls style).
## It joins the "jinn" group with the interface the boy's blade uses
## (radius, state, riposte_open, is_dead(), take_damage()).

signal defeated(who: Node3D)

enum C { IDLE, STALK, CROUCH, LEAP, RECOVER, DEAD }
const LEGS := 8                 # four per side, like a spider
const BODY_H := 0.26
const STEP_DIST := 0.3
const STEP_T := 0.14
const STEP_LIFT := 0.16
const THIGH := 0.44              # femur: up from the body to a high knee
const SHIN := 0.42               # tibia: down to the ankle
const TARSUS := 0.13             # the short foot segment to the tip
const SPEED := 3.4
const CROUCH_T := 0.55
const RECOVER_T := 0.9
const LEAP_ANGLE := deg_to_rad(34.0)
const SENSE := 13.0
const LEAP_RANGE := 5.5
const HP := 16.0               # two clean cuts of the takouba (CombatMath: ~6-9 each)
const CONTACT_D := 0.75         # m: its body radius + the boy's
const STANDOFF := 1.6           # m: inside this it backs off to leap again
const SLEEP_D := 40.0           # m: beyond this an idle crawler sleeps

var radius := 0.5
var state: int = -1            # Jinn.S values while telegraphing / attacking
var riposte_open := false
var home := Vector3.ZERO
var mode: int = C.IDLE
var hp := HP
var _t := 0.0
var _cool := 0.0
var _wander := Vector3.ZERO
var _vel := Vector3.ZERO
var _leap_from := Vector3.ZERO
var _leap_v := Vector3.ZERO
var _leap_t := 0.0
var _leap_T := 0.0
var _crouch := 0.0
var _up := Vector3.UP
var _feet: Array[Vector3] = []
var _step_from: Array[Vector3] = []
var _step_to: Array[Vector3] = []
var _step_k: Array[float] = []      # -1 planted, else 0..1 progress
var _rest: Array[Vector3] = []      # local rest spots
var _hips: Array[Vector3] = []      # local hip points
var _im := ImmediateMesh.new()
var _legs_mi: MeshInstance3D
var _body: Node3D
var _ink: ShaderMaterial
var _leg_mat: ShaderMaterial
var _form := 1.0
var _player: Node3D


func _ready() -> void:
	add_to_group("jinn")
	home = global_position
	_wander = home
	for i in LEGS:
		var side := -1.0 if i < 4 else 1.0
		var k := float(i % 4)                       # 0 front .. 3 back
		# legs fan from the thorax: the front pair reaches forward, the back
		# pair backward, the middle two out to the side
		var fan := lerpf(-0.95, 0.85, k / 3.0)
		_hips.append(Vector3(side * 0.1, 0.03, -0.12 + k * 0.05))
		var reach := lerpf(0.82, 0.74, absf(k - 1.5) / 1.5)
		_rest.append(Vector3(side * reach * cos(fan * 0.9), -BODY_H, reach * sin(fan) * 1.05 - 0.02))
		_feet.append(Vector3.ZERO)
		_step_from.append(Vector3.ZERO)
		_step_to.append(Vector3.ZERO)
		_step_k.append(-1.0)
	_build_body()
	for i in LEGS:
		_feet[i] = _ground(global_transform * (_rest[i] + Vector3(0, BODY_H, 0)))


## Put it down somewhere else (spawn, a director, a film): the feet go with
## it, planted round the body, or they would stride from where it was.
func place(at: Vector3) -> void:
	global_position = at
	home = at
	_vel = Vector3.ZERO
	for i in LEGS:
		_feet[i] = _ground(global_transform * (_rest[i] + Vector3(0, BODY_H, 0)))
		_step_k[i] = -1.0


func _build_body() -> void:
	_ink = ShaderMaterial.new()
	_ink.shader = preload("res://game/shaders/ink_shadow.gdshader")
	_body = Node3D.new()
	add_child(_body)
	# a lumpy ink body: a swollen abdomen behind, a small thorax in front
	for part in [[Vector3(0, 0.02, 0.2), Vector3(0.24, 0.2, 0.3)], [Vector3(0, 0.03, -0.08), Vector3(0.17, 0.14, 0.17)],
			[Vector3(0, 0.06, -0.24), Vector3(0.11, 0.1, 0.11)]]:
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 14
		sm.rings = 8
		mi.mesh = sm
		mi.scale = part[1]
		mi.position = part[0]
		mi.material_override = _ink
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_body.add_child(mi)
	# the pale mask with its one hole, small, on the head
	var mask := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.14, 0.17)
	q.subdivide_width = 4
	q.subdivide_depth = 4
	mask.mesh = q
	var mm := ShaderMaterial.new()
	mm.shader = preload("res://game/shaders/ink_mask.gdshader")
	mm.set_shader_parameter("bulge", 0.02)
	mask.material_override = mm
	mask.position = Vector3(0, 0.08, -0.34)
	mask.rotation.y = PI
	_body.add_child(mask)
	# the blade's target: body and head (Hurtbox)
	for hbspec in [[Vector3(0, 0.02, 0.15), 0.28, "torso", 1.0], [Vector3(0, 0.05, -0.22), 0.14, "head", 1.2]]:
		var hb := Hurtbox.new()
		hb.target = self
		hb.region = hbspec[2]
		hb.mult = hbspec[3]
		hb.collision_layer = Combat.LAYER_HURTBOX
		hb.collision_mask = 0
		hb.monitoring = false
		var cs := CollisionShape3D.new()
		var sph := SphereShape3D.new()
		sph.radius = hbspec[1]
		cs.shape = sph
		hb.add_child(cs)
		hb.position = hbspec[0]
		_body.add_child(hb)
	_legs_mi = MeshInstance3D.new()
	_legs_mi.mesh = _im
	_legs_mi.top_level = true
	_legs_mi.extra_cull_margin = 4.0
	_leg_mat = ShaderMaterial.new()
	_leg_mat.shader = preload("res://game/shaders/ink_leg.gdshader")
	_legs_mi.material_override = _leg_mat
	add_child(_legs_mi)


func is_dead() -> bool:
	return mode == C.DEAD


func take_damage(info: Dictionary) -> void:
	if mode == C.DEAD:
		return
	if info.get("sign", false):
		# the Fire sign throws the crawler (smokeless fire does not burn it)
		var src: Vector3 = info.get("from", global_position)
		global_position += Combat.flat(global_position - src).normalized() * float(info.get("knockback", 4.0)) * 0.15
		if mode == C.CROUCH:
			mode = C.RECOVER
			_t = 0.0
			state = -1
		return
	hp -= float(info.get("amount", 0.0))
	var from: Vector3 = info.get("from", global_position)
	var push := Combat.flat(global_position - from).normalized() * float(info.get("knockback", 1.0)) * 0.25
	global_position += push
	Fx.burst(get_parent(), global_position + Vector3.UP * 0.2, Color(0.03, 0.03, 0.04, 0.9), 0.4, 0.3)
	if hp <= 0.0:
		_die()
	elif mode != C.LEAP:
		mode = C.RECOVER
		_t = 0.0
		state = -1


func _die() -> void:
	mode = C.DEAD
	state = -1
	defeated.emit(self)
	var tw := create_tween()
	tw.tween_method(func(f: float) -> void:
		_form = f
		_ink.set_shader_parameter("form", f)
		_leg_mat.set_shader_parameter("form", f), 1.0, 0.0, 0.9)
	tw.tween_callback(queue_free)


func _ground(p: Vector3) -> Vector3:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p - Vector3.UP * 3.0, Combat.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return Vector3(p.x, p.y - BODY_H, p.z)
	return hit["position"]


## Which alternating set a leg belongs to (0 or 1).
static func leg_set(i: int) -> int:
	return (i % 4 + (0 if i < 4 else 1)) % 2


## Where the next leap starts its arc to land at `to` (exact projectile).
static func leap_velocity(from: Vector3, to: Vector3) -> Vector3:
	return Ballistic.launch(from, to, LEAP_ANGLE)


func _physics_process(delta: float) -> void:
	if mode == C.DEAD:
		return
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	# far from the boy it sleeps: no leg rays, no stepping, no AI (distance
	# LOD; it wakes well before it could be seen up close or sense him)
	if _player and global_position.distance_squared_to(_player.global_position) > SLEEP_D * SLEEP_D and mode == C.IDLE:
		_legs_mi.visible = global_position.distance_squared_to(_player.global_position) < 120.0 * 120.0
		return
	_legs_mi.visible = true
	_t += delta
	_cool = maxf(0.0, _cool - delta)
	var to_p := Vector3.ZERO
	var d := 1e9
	if _player and not (_player.has_method("is_dead") and _player.is_dead()):
		to_p = Combat.flat(_player.global_position - global_position)
		d = to_p.length()
	var want := Vector3.ZERO
	match mode:
		C.IDLE:
			if _wander.distance_to(global_position) < 0.4 or _t > 4.0:
				var a := randf() * TAU
				_wander = home + Vector3(cos(a), 0, sin(a)) * randf_range(1.0, 5.0)
				_t = 0.0
			want = Combat.flat(_wander - global_position).normalized() * SPEED * 0.35
			if d < SENSE:
				mode = C.STALK
		C.STALK:
			if d > SENSE * 1.6:
				mode = C.IDLE
			elif d < LEAP_RANGE and _cool <= 0.0:
				mode = C.CROUCH
				_t = 0.0
				state = Jinn.S.TELEGRAPH
			elif d < STANDOFF:
				# too close to spring: give ground, sidling (it needs the run-up)
				var side := to_p.normalized().cross(Vector3.UP) * 0.7
				want = (-to_p.normalized() + side).normalized() * SPEED * 0.5
			else:
				# close in, circling a little (never straight like a machine)
				var side := to_p.normalized().cross(Vector3.UP) * sin(_t * 1.3) * 0.6
				want = (to_p.normalized() + side).normalized() * SPEED * (1.0 if d > LEAP_RANGE else 0.4)
		C.CROUCH:
			_crouch = smoothstep(0.0, 1.0, _t / CROUCH_T)
			if d < 1e8:
				rotation.y = lerp_angle(rotation.y, Combat.yaw_for(to_p), 1.0 - exp(-10.0 * delta))
			if _t >= CROUCH_T:
				# aim at contact, not at his centre: bodies meet at CONTACT_D
				var target := _player.global_position
				if d > CONTACT_D:
					target -= to_p / d * CONTACT_D
				_leap_from = global_position
				_leap_v = leap_velocity(_leap_from, target)
				_leap_T = Ballistic.flight_time(_leap_from, target, LEAP_ANGLE)
				_leap_t = 0.0
				mode = C.LEAP
				state = Jinn.S.ATTACK
				_crouch = 0.0
		C.LEAP:
			_leap_t += delta
			global_position = Ballistic.at(_leap_from, _leap_v, minf(_leap_t, _leap_T))
			if _leap_t >= _leap_T:
				_land()
		C.RECOVER:
			riposte_open = false
			if _t >= RECOVER_T:
				mode = C.STALK
				_cool = 1.4
				state = -1
	if mode in [C.IDLE, C.STALK]:
		_vel = _vel.lerp(want, 1.0 - exp(-6.0 * delta))
		global_position += _vel * delta
		if _vel.length() > 0.2:
			rotation.y = lerp_angle(rotation.y, Combat.yaw_for(_vel), 1.0 - exp(-8.0 * delta))
	elif mode != C.LEAP:
		_vel = Vector3.ZERO
	if mode != C.LEAP:
		# two bodies never share space: push out to the contact distance
		if d < CONTACT_D and d > 1e-4:
			global_position -= to_p / d * (CONTACT_D - d)
		_settle_body(delta)
	_legs(delta)


func _land() -> void:
	mode = C.RECOVER
	_t = 0.0
	state = -1
	var g := _ground(global_position + Vector3.UP * BODY_H)
	global_position.y = g.y + BODY_H * 0.6
	Fx.ring(get_parent(), g + Vector3.UP * 0.05, Color(0.05, 0.04, 0.05, 0.5), 1.2, 0.3)
	if _player and _player.has_method("receive_attack"):
		if _player.global_position.distance_to(global_position) < 1.15:
			_player.receive_attack({"damage": 12.0, "range": 1.2, "arc": 360.0, "telegraph": CROUCH_T,
				"active": 0.15, "recovery": RECOVER_T, "stagger": 1, "posture": 18.0}, self)


## The body rides above the mean of its planted feet and tilts to their plane.
func _settle_body(delta: float) -> void:
	var mean := Vector3.ZERO
	for f in _feet:
		mean += f
	mean /= LEGS
	var left := (_feet[0] + _feet[1] + _feet[2] + _feet[3]) * 0.25
	var right := (_feet[4] + _feet[5] + _feet[6] + _feet[7]) * 0.25
	var front := (_feet[0] + _feet[4]) * 0.5
	var back := (_feet[3] + _feet[7]) * 0.5
	var n := (right - left).cross(front - back).normalized()
	if n.y < 0.0:
		n = -n
	_up = _up.lerp(n, 1.0 - exp(-8.0 * delta)).normalized()
	var lifting := 0
	for k in _step_k:
		if k >= 0.0:
			lifting += 1
	var h := BODY_H * (1.0 - 0.45 * _crouch) + (0.0 if mode != C.RECOVER else -0.1) + 0.012 * lifting
	global_position.y = lerpf(global_position.y, mean.y + h, 1.0 - exp(-14.0 * delta))
	var fwd := -global_basis.z
	var x := fwd.cross(_up).normalized()
	_body.global_basis = Basis(x, _up, x.cross(_up)).orthonormalized() if x.length() > 0.1 else _body.global_basis


func _legs(delta: float) -> void:
	var xf := global_transform
	var airborne := mode == C.LEAP
	for i in LEGS:
		var spot := _ground(xf * (_rest[i] + Vector3(0, BODY_H, 0)))
		if airborne:
			# legs reach forward and out in the air
			_feet[i] = _feet[i].lerp(xf * (_rest[i] * Vector3(1.1, 0.5, 1.2) + Vector3(0, 0.05, -0.15)), 1.0 - exp(-12.0 * delta))
			_step_k[i] = -1.0
			continue
		if _step_k[i] >= 0.0:
			_step_k[i] += delta / STEP_T
			var k := minf(_step_k[i], 1.0)
			var e := k * k * (3.0 - 2.0 * k)          # eased: the foot accelerates, then sets down
			_feet[i] = _step_from[i].lerp(_step_to[i], e) + Vector3.UP * STEP_LIFT * sin(PI * k)
			if _step_k[i] >= 1.0:
				_step_k[i] = -1.0
				_feet[i] = _step_to[i]
		elif _feet[i].distance_to(spot) > STEP_DIST * (0.6 if mode == C.RECOVER else 1.0):
			# alternating tetrapod gait (spiders): L1 R2 L3 R4 step together,
			# then R1 L2 R3 L4; a set lifts only while the other is planted
			var other_busy := false
			for j in LEGS:
				if leg_set(j) != leg_set(i) and _step_k[j] >= 0.0:
					other_busy = true
			if not other_busy:
				_step_from[i] = _feet[i]
				# overshoot along the motion so the foot lands ahead
				_step_to[i] = spot + _vel * STEP_T * 1.5
				_step_k[i] = 0.0
	_draw_legs()


## Two-bone IK (law of cosines) from the hip to the ANKLE (just above and
## inside the foot), the knee arched HIGH above the body as a spider's is;
## the tarsus runs from the ankle down to the tip. Drawn as tapering brush
## strokes with an ink blob at each knee.
func _draw_legs() -> void:
	var cam := get_viewport().get_camera_3d()
	_im.clear_surfaces()
	if cam == null:
		return
	_im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var bx := _body.global_transform
	for i in LEGS:
		var hip := bx * _hips[i]
		var foot := _feet[i]
		var out := Vector3(foot.x - global_position.x, 0, foot.z - global_position.z).normalized()
		var ankle := foot + _up * TARSUS * 0.85 - out * TARSUS * 0.45
		var to := ankle - hip
		var dist := clampf(to.length(), 0.05, THIGH + SHIN - 0.01)
		var dir := to.normalized()
		var cos_a := clampf((THIGH * THIGH + dist * dist - SHIN * SHIN) / (2.0 * THIGH * dist), -1.0, 1.0)
		var a := acos(cos_a)
		# the knee bends up and slightly out: pole high above the hip
		var pole := (_up * 1.0 + out * 0.25).normalized()
		var axis := dir.cross(pole).normalized()
		if axis.length() < 0.1:
			axis = global_basis.x
		# rotating dir about (dir x pole) by +a turns it TOWARD the pole
		# (right-hand rule): the knee rises above the hip-ankle line
		var knee := hip + dir.rotated(axis, a) * THIGH
		_stroke(cam, hip, knee, 0.05, 0.034, _up * 0.03)
		_stroke(cam, knee, ankle, 0.032, 0.018, out * 0.025)
		_stroke(cam, ankle, foot, 0.018, 0.003, Vector3.ZERO)
		_blob(cam, knee, 0.038)
	_im.surface_end()


func _blob(cam: Camera3D, c: Vector3, r: float) -> void:
	var right := cam.global_basis.x * r
	var up := cam.global_basis.y * r
	var n := 8
	for k in n:
		var a0 := TAU * k / n
		var a1 := TAU * (k + 1) / n
		for v in [[c, 0.5, 0.0], [c + right * cos(a1) + up * sin(a1), 1.0, 0.3], [c + right * cos(a0) + up * sin(a0), 0.0, 0.3]]:
			_im.surface_set_uv(Vector2(v[1], v[2]))
			_im.surface_set_color(Color(1, 1, 1, 1))
			_im.surface_add_vertex(v[0])


func _stroke(cam: Camera3D, a: Vector3, b: Vector3, w0: float, w1: float, bow: Vector3) -> void:
	var n := 5
	var prev_l := Vector3.ZERO
	var prev_r := Vector3.ZERO
	for k in n + 1:
		var t := float(k) / n
		var p := a.lerp(b, t) + bow * sin(PI * t)
		var tg := (b - a).normalized()
		var sd := tg.cross(cam.global_position - p)
		if sd.length() < 1e-3:
			sd = cam.global_basis.x      # seen end-on: keep a width
		var side := sd.normalized() * lerpf(w0, w1, t)
		var l := p - side
		var r := p + side
		if k > 0:
			for v in [[prev_l, 0.0, t - 1.0 / n], [l, 0.0, t], [r, 1.0, t], [prev_l, 0.0, t - 1.0 / n], [r, 1.0, t], [prev_r, 1.0, t - 1.0 / n]]:
				_im.surface_set_uv(Vector2(v[1], v[2]))
				_im.surface_set_color(Color(1, 1, 1, 1.0))
				_im.surface_add_vertex(v[0])
		prev_l = l
		prev_r = r

class_name Fireball
extends Node3D
## Jinn fireball: thrown at the player, curves gently toward them, bursts on
## contact with the player or the world. Blockable and parryable through the
## player's normal receive_attack rules.

const SPEED := 10.5
const TURN := 1.6        # rad/s of homing
const LIFE := 3.0
const HIT_RADIUS := 0.65

var atk: Dictionary
var target: Player
var dir := Vector3.FORWARD
var fx_parent: Node
var _t := 0.0
var _trail: CPUParticles3D
var _light: OmniLight3D
var _done := false


static func spawn(parent: Node, at: Vector3, direction: Vector3, attack: Dictionary, who: Player, scale: float = 1.0) -> Fireball:
	var f := Fireball.new()
	f.atk = attack
	f.target = who
	f.dir = direction.normalized()
	f.fx_parent = parent
	parent.add_child(f)
	f.global_position = at
	f.scale = Vector3.ONE * scale
	return f


## Smokeless fire (fire_ball.gdshader): colour from temperature, no smoke
## below the Draper point, a tail along the relative wind bent up by
## buoyancy. Rise speed of the hot gas (Froude): u = sqrt(g L dT / T_air)
## with L = the ball's diameter, dT = T_GAS - T_AIR.
const RADIUS := 0.3
const T_GAS := 1900.0
const T_AIR := 310.0
const T_CORE := 2250.0
var _fire: MeshInstance3D
var _fire_mat: ShaderMaterial
var _core: MeshInstance3D
var _noise := FastNoiseLite.new()


static func buoyant_rise(diameter: float) -> float:
	return sqrt(9.8 * diameter * (T_GAS - T_AIR) / T_AIR)


## Direction the flame streams: the air relative to the ball (-velocity)
## plus the buoyant rise.
static func tail_dir(velocity: Vector3, diameter: float) -> Vector3:
	return (-velocity + Vector3.UP * buoyant_rise(diameter)).normalized()


static func ember_ramp(t_start: float, life: float, tau: float) -> Gradient:
	var g := Gradient.new()
	var n := 8
	var pts := PackedFloat32Array()
	var cols := PackedColorArray()
	for i in n:
		var f := float(i) / float(n - 1)
		var t := Blackbody.cooled(t_start, T_AIR, f * life, tau)
		var c := Blackbody.color(t)
		var b := pow(Blackbody.luminance(t) / Blackbody.luminance(t_start), 0.3)
		pts.append(f)
		cols.append(Color(c.r * b, c.g * b, c.b * b, smoothstep(798.0, 950.0, t)))
	g.offsets = pts
	g.colors = cols
	return g


func _ready() -> void:
	add_to_group("fireball")
	_noise.frequency = 3.0
	_noise.seed = randi()
	var ramp := Blackbody.ramp_texture(700.0, 2400.0, 1900.0)
	_fire = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 14
	_fire.mesh = sm
	_fire_mat = ShaderMaterial.new()
	_fire_mat.shader = preload("res://game/shaders/fire_ball.gdshader")
	_fire_mat.set_shader_parameter("ramp", ramp)
	_fire_mat.set_shader_parameter("t_core", T_CORE)
	_fire_mat.set_shader_parameter("seed", randf() * 50.0)
	_fire_mat.set_shader_parameter("flow", SPEED / RADIUS * 0.3)
	_fire.material_override = _fire_mat
	_fire.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_fire.top_level = true
	_fire.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # (_orient puts it where the picture shows the ball)
	add_child(_fire)
	# the nucleus: the hottest gas, small and steady
	_core = MeshInstance3D.new()
	var cs := SphereMesh.new()
	cs.radius = RADIUS * 0.42
	cs.height = RADIUS * 0.84
	cs.radial_segments = 12
	cs.rings = 6
	_core.mesh = cs
	var cm := StandardMaterial3D.new()
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var hot := Blackbody.color(2600.0)
	cm.albedo_color = Color(hot.r, hot.g, hot.b).lerp(Color.WHITE, 0.35)
	_core.material_override = cm
	_core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_core)
	# embers: thrown off the surface, they keep a little of the ball's
	# motion (drag), fall slowly and cool by Newton's law until they pass
	# the Draper point and vanish (no smoke, no ash)
	_trail = CPUParticles3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.07, 0.07)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = JinnLook.glow_texture()
	pq.material = pm
	_trail.mesh = pq
	_trail.amount = 46
	_trail.lifetime = 0.7
	_trail.local_coords = false
	_trail.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE_SURFACE
	_trail.emission_sphere_radius = RADIUS * 0.8
	_trail.spread = 180.0
	_trail.initial_velocity_min = 0.4
	_trail.initial_velocity_max = 2.6
	_trail.gravity = Vector3(0, -2.5, 0)
	_trail.damping_min = 1.0
	_trail.damping_max = 2.5
	_trail.scale_amount_min = 0.5
	_trail.scale_amount_max = 1.3
	_trail.color_ramp = ember_ramp(T_GAS, 0.7, 0.3)
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)
	_light = OmniLight3D.new()
	_light.light_color = Blackbody.color(T_GAS)
	_light.light_energy = 1.6
	_light.omni_range = 5.0
	_light.omni_attenuation = 2.0
	add_child(_light)
	_orient()


## The flame mesh: +Z down the tail, scaled to the ball.
func _orient() -> void:
	var td := tail_dir(dir * SPEED, RADIUS * 2.0 * scale.x)
	var up := Vector3.UP if absf(td.dot(Vector3.UP)) < 0.98 else Vector3.RIGHT
	var bz := td
	var bx := up.cross(bz).normalized()
	var by := bz.cross(bx)
	var r := RADIUS * scale.x
	_fire.global_transform = Transform3D(Basis(bx, by, bz).scaled(Vector3(r, r, r)), get_global_transform_interpolated().origin)


func _process(_delta: float) -> void:
	if _done or _fire == null:
		return
	_orient()
	# flicker: the light follows the turbulent burning rate, not a sine
	_light.light_energy = 1.6 + 0.5 * _noise.get_noise_1d(_t * 6.0)


func _physics_process(delta: float) -> void:
	if _done:
		return
	_t += delta
	if target and is_instance_valid(target) and not target.is_dead():
		var want := (target.global_position + Vector3(0, 0.9, 0) - global_position).normalized()
		var ang := dir.angle_to(want)
		if ang > 0.001:
			var axis := dir.cross(want).normalized()
			if axis.length() > 0.5:
				dir = dir.rotated(axis, minf(ang, TURN * delta))
	var step := dir * SPEED * delta
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position, global_position + step, Combat.LAYER_WORLD)
	if not space.intersect_ray(q).is_empty():
		_explode()
		return
	global_position += step
	if target and is_instance_valid(target) and global_position.distance_to(target.global_position + Vector3(0, 0.9, 0)) < HIT_RADIUS:
		target.receive_attack(atk, self)
		_explode()
		return
	if _t > LIFE:
		_explode()


func _explode() -> void:
	_done = true
	FireBurst.spawn(fx_parent, global_position, scale.x)
	Fx.ring(fx_parent, global_position - Vector3(0, 0.6, 0), Color(1.0, 0.6, 0.2, 0.5), 1.4, 0.3)
	Juice.play("fire", global_position)
	queue_free()

class_name FireBurst
extends Node3D
## A fireball's burst. The fire front grows like a blast wave (Sedov-Taylor:
## R = xi (E t^2 / rho)^(1/5), so R ~ t^(2/5): fast at first, then slowing)
## while the gas cools by Newton's law; the flame ends where it drops below
## the Draper point. Embers fly out ballistically with drag and cool the same
## way. Smokeless: nothing is left behind.

const LIFE := 0.75
const R_MAX := 1.5
const T_START := 2300.0
const TAU := 0.28

var _t := 0.0
var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _light: OmniLight3D
var _scale := 1.0


static func spawn(parent: Node, at: Vector3, s: float = 1.0) -> FireBurst:
	if Fx.unseen(parent):
		return null
	var b := FireBurst.new()
	b._scale = s
	parent.add_child(b)
	b.global_position = at
	return b


## Fire-front radius at time t (Sedov-Taylor shape, reaching R_MAX at LIFE).
static func front_radius(t: float, r_max: float = R_MAX) -> float:
	return r_max * pow(clampf(t / LIFE, 0.0, 1.0), 0.4)


func _ready() -> void:
	_mesh = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 24
	sm.rings = 14
	_mesh.mesh = sm
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://game/shaders/fire_ball.gdshader")
	_mat.set_shader_parameter("ramp", Blackbody.ramp_texture(700.0, 2400.0, 1900.0))
	_mat.set_shader_parameter("tail", 1.0)
	_mat.set_shader_parameter("flow", 3.0)
	_mat.set_shader_parameter("seed", randf() * 50.0)
	_mesh.material_override = _mat
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	var em := CPUParticles3D.new()
	var pq := QuadMesh.new()
	pq.size = Vector2(0.08, 0.08)
	var pm := StandardMaterial3D.new()
	pm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	pm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	pm.vertex_color_use_as_albedo = true
	pm.albedo_texture = JinnLook.glow_texture()
	pq.material = pm
	em.mesh = pq
	em.one_shot = true
	em.explosiveness = 1.0
	em.amount = 60
	em.lifetime = 1.1
	em.spread = 180.0
	em.initial_velocity_min = 2.0
	em.initial_velocity_max = 7.0
	em.gravity = Vector3(0, -6.0, 0)
	em.damping_min = 1.5
	em.damping_max = 3.0
	em.color_ramp = Fireball.ember_ramp(T_START, 1.1, 0.35)
	em.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	em.emitting = true
	add_child(em)
	_light = OmniLight3D.new()
	_light.light_color = Blackbody.color(T_START)
	_light.omni_range = 7.0
	_light.omni_attenuation = 2.0
	add_child(_light)
	_tick(0.0)


func _process(delta: float) -> void:
	_t += delta
	_tick(_t)
	if _t > 1.2:
		queue_free()


func _tick(t: float) -> void:
	var r := front_radius(t) * _scale
	_mesh.scale = Vector3.ONE * maxf(r, 0.05)
	var temp := Blackbody.cooled(T_START, Fireball.T_AIR, t, TAU)
	_mat.set_shader_parameter("t_core", temp)
	_mat.set_shader_parameter("t_tail", temp * 0.6)
	_mat.set_shader_parameter("heat", clampf(1.0 - t / LIFE, 0.0, 1.0))
	_mesh.visible = t < LIFE
	_light.light_color = Blackbody.color(maxf(temp, 900.0))
	_light.light_energy = 4.0 * clampf(1.0 - t / LIFE, 0.0, 1.0)

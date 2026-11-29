class_name SandSpray
extends Node3D
## Sand thrown by the sword while surfing (owner rule 5):
##     Emission = k1 * speed + k2 * speed^2 * |curvature|
## Two GPU particle systems at the blade: a fine directional plume (thrown back
## and to the outside of the turn, sharper the harder the carve) and a few
## heavier grains that arc and fall. Braking adds a spray off the edge.
## Soft, lit, depth-faded sprites; ordinary walking emits almost nothing
## (BoyModel only puffs on running contacts).

const K1 := 4.0
const K2 := 1.8
const E_MAX := 150.0

var player: Player
var plume: GPUParticles3D
var grains: GPUParticles3D
var _pm: ParticleProcessMaterial
var _gm: ParticleProcessMaterial
var emission := 0.0


func _ready() -> void:
	top_level = true
	plume = _make(320, 0.9, 0.16, Color(0.9, 0.7, 0.54, 0.42))
	_pm = plume.process_material
	_pm.gravity = Vector3(0, -2.5, 0)
	_pm.damping_min = 2.0
	_pm.damping_max = 3.5
	_pm.scale_min = 0.6
	_pm.scale_max = 1.6
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.4))
	grow.add_point(Vector2(1, 2.2))
	var sc := CurveTexture.new()
	sc.curve = grow
	_pm.scale_curve = sc
	grains = _make(140, 0.6, 0.035, Color(0.72, 0.52, 0.38, 0.95))
	_gm = grains.process_material
	_gm.gravity = Vector3(0, -9.8, 0)
	_gm.damping_min = 0.2
	_gm.damping_max = 0.6


func _make(amount: int, life: float, size: float, col: Color) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-8, -3, -8), Vector3(16, 8, 16))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.12, 0.03, 0.35)
	pm.spread = 18.0
	pm.initial_velocity_min = 1.5
	pm.initial_velocity_max = 4.0
	var fade := Gradient.new()
	fade.set_color(0, Color(col, col.a))
	fade.add_point(0.15, Color(col, col.a))
	fade.set_color(fade.get_point_count() - 1, Color(col, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.proximity_fade_enabled = true
	m.proximity_fade_distance = 0.4
	m.roughness = 1.0
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	tex.width = 64
	tex.height = 64
	m.albedo_texture = tex
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _process(_delta: float) -> void:
	if player == null:
		return
	var surfing := player.state == Player.State.SURF and player.is_on_floor()
	var s := player.surf
	var v := s.speed() if surfing else 0.0
	emission = K1 * v + K2 * v * v * s.curvature
	if s.braking and surfing:
		emission += 6.0 * v
	var r := clampf(emission / E_MAX, 0.0, 1.0)
	global_position = player.global_position + Vector3(0, 0.05, 0)
	var back := -s.heading
	var outward := s.heading.cross(Vector3.UP) * signf(-s.lean)   # outside of the turn
	var dir := (back * 1.0 + outward * clampf(absf(s.lean) * 2.2, 0.0, 1.6) + Vector3(0, 0.55, 0)).normalized()
	for p in [plume, grains]:
		p.emitting = surfing and r > 0.04
		p.amount_ratio = r
		var pm := p.process_material as ParticleProcessMaterial
		pm.direction = dir
		pm.initial_velocity_min = 0.25 * v + 1.0
		pm.initial_velocity_max = 0.45 * v + 2.0
		# harder carves throw a tighter, sharper sheet
		pm.spread = lerpf(24.0, 8.0, clampf(s.curvature * v * 0.25, 0.0, 1.0))

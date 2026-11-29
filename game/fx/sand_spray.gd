class_name SandSpray
extends Node3D
## Sand thrown by the sword while surfing (owner rule 5 + the owner's wake
## reference: crisp streaks, no smoke):
##     Emission = k1 * speed + k2 * speed^2 * |curvature|
##   * a wake ribbon on the sand behind the blade (wake_ribbon.gdshader): a
##     bright core streak inside a softer sheet, fading over WAKE_LIFE seconds,
##     wider when braking or carving hard
##   * spray streaks: velocity-aligned grain streaks fanned back and to the
##     outside of the turn, sharper and longer the harder the carve
##   * a few heavier grains that arc and drop
## Walking emits almost nothing (BoyModel only puffs on running contacts).

const K1 := 4.0
const K2 := 1.8
const E_MAX := 150.0
const WAKE_LIFE := 1.6
const WAKE_STEP := 0.12

var player: Player
var streaks: GPUParticles3D
var grains: GPUParticles3D
var emission := 0.0

var _wake_mesh := ImmediateMesh.new()
var _wake: MeshInstance3D
var _pts: Array = []        # [pos, side, width, born]
var _t := 0.0


func _ready() -> void:
	top_level = true
	streaks = _make(300, 0.32, Vector2(0.045, 0.5), Color(1.0, 0.92, 0.8, 0.7), true)
	(streaks.process_material as ParticleProcessMaterial).gravity = Vector3(0, -2.0, 0)
	(streaks.process_material as ParticleProcessMaterial).damping_min = 0.1
	(streaks.process_material as ParticleProcessMaterial).damping_max = 0.3
	grains = _make(90, 0.65, Vector2(0.045, 0.045), Color(0.8, 0.6, 0.44, 0.95), false)
	(grains.process_material as ParticleProcessMaterial).gravity = Vector3(0, -9.8, 0)
	_wake = MeshInstance3D.new()
	_wake.mesh = _wake_mesh
	_wake.top_level = true
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/wake_ribbon.gdshader")
	_wake.material_override = m
	_wake.extra_cull_margin = 200.0
	add_child(_wake)


func _make(amount: int, life: float, size: Vector2, col: Color, stretch: bool) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = life
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-10, -3, -10), Vector3(20, 8, 20))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.06, 0.02, 0.4)
	pm.spread = 14.0
	pm.initial_velocity_min = 2.0
	pm.initial_velocity_max = 5.0
	pm.damping_min = 0.6
	pm.damping_max = 1.4
	pm.particle_flag_align_y = stretch
	var fade := Gradient.new()
	fade.set_color(0, col)
	fade.add_point(0.6, col)
	fade.set_color(fade.get_point_count() - 1, Color(col, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if stretch else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0) if not stretch else Vector2(1.0, 0.5)
	tex.width = 32
	tex.height = 32
	m.albedo_texture = tex
	if stretch:
		# two crossed quads along the particle's velocity axis (align_y): a streak
		# that reads from any camera angle, never a camera-facing stick
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in 2:
			var ax := Vector3.RIGHT if k == 0 else Vector3.BACK
			var hw := ax * size.x * 0.5
			var hy := Vector3.UP * size.y * 0.5
			var q := [-hw - hy, hw - hy, hw + hy, -hw + hy]
			var uv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_uv(uv[idx])
				st.set_normal(Vector3.UP)
				st.add_vertex(q[idx])
		var mesh := st.commit()
		mesh.surface_set_material(0, m)
		p.draw_pass_1 = mesh
	else:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		var q := QuadMesh.new()
		q.size = size
		q.material = m
		p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _process(delta: float) -> void:
	if player == null:
		return
	_t += delta
	var surfing := player.state == Player.State.SURF and player.is_on_floor()
	var s := player.surf
	var v := s.speed() if surfing else 0.0
	emission = K1 * v + K2 * v * v * s.curvature
	if s.braking and surfing:
		emission += 6.0 * v
	var r := clampf(emission / E_MAX, 0.0, 1.0)
	global_position = player.global_position + Vector3(0, 0.06, 0)
	var back := -s.heading
	var outward := s.heading.cross(Vector3.UP) * signf(-s.lean)   # outside of the turn
	var carve := clampf(s.curvature * v * 0.25, 0.0, 1.0)
	var dir := (back + outward * (0.35 + 1.4 * carve) + Vector3(0, 0.1 + 0.25 * carve, 0)).normalized()
	for p in [streaks, grains]:
		p.emitting = surfing and r > 0.03
		p.amount_ratio = r
		var pm := p.process_material as ParticleProcessMaterial
		pm.direction = dir
		pm.initial_velocity_min = 0.3 * v + 1.0
		pm.initial_velocity_max = 0.55 * v + 2.0
		pm.spread = lerpf(18.0, 6.0, carve)
	_update_wake(surfing, v, s)


func _update_wake(surfing: bool, v: float, s: SwordSurf) -> void:
	var here := player.global_position + Vector3(0, 0.035, 0)
	if surfing and v > 0.8:
		if _pts.is_empty() or (_pts[_pts.size() - 1][0] as Vector3).distance_to(here) > WAKE_STEP:
			var side := s.heading.cross(Vector3.UP).normalized()
			var w := 0.22 + 0.25 * clampf(absf(s.lean) * 1.5, 0.0, 1.0) + (0.25 if s.braking else 0.0)
			w *= clampf(v / 8.0, 0.4, 1.2)
			_pts.append([here, side, w, _t])
	while not _pts.is_empty() and _t - float(_pts[0][3]) > WAKE_LIFE:
		_pts.pop_front()
	_wake_mesh.clear_surfaces()
	if _pts.size() < 2:
		return
	_wake_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var dist := 0.0
	for i in _pts.size():
		var p: Array = _pts[i]
		if i > 0:
			dist += (p[0] as Vector3).distance_to(_pts[i - 1][0])
		var age := (_t - float(p[3])) / WAKE_LIFE
		var head := clampf(float(_pts.size() - 1 - i) / 3.0, 0.0, 1.0)   # soft start at the blade
		var a := (1.0 - age) * (1.0 - age) * head
		var side: Vector3 = p[1]
		var w: float = p[2] * (1.0 + age * 0.6)                            # the sheet spreads as it settles
		for k in 2:
			_wake_mesh.surface_set_color(Color(1, 1, 1, a))
			_wake_mesh.surface_set_uv(Vector2(float(k), dist))
			_wake_mesh.surface_set_normal(Vector3.UP)
			_wake_mesh.surface_add_vertex((p[0] as Vector3) + side * w * (float(k) - 0.5))
	_wake_mesh.surface_end()

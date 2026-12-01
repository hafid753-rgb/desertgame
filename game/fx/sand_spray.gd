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
##   * GEOSWEEP plumes: a curved sheet swept along the board's path, whose
##     cross-section is a plume profile (out of the blade, up and over to the
##     outside of the turn) that rises, spreads and falls back with age; a
##     lower curtain on the inside. Shaded by sand_sweep.gdshader (streaming
##     fbm grain, dissolves as it ages, soft against the dune)
##   * a soft dust cloud that lingers behind the board (lit billboards)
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
var dust: GPUParticles3D
## A big slow cloud that rolls up behind the board at speed (owner: a more
## prominent sand cloud when speeding).
var billow: GPUParticles3D
const SWEEP_LIFE := 0.95
const SWEEP_STEP := 0.09
const PROFILE := 9
var _sweep_mesh := ImmediateMesh.new()
var _sweep: MeshInstance3D
var _sw: Array = []         # [pos, outward, heading, born, strength, carve, speed]


func _ready() -> void:
	top_level = true
	streaks = _make(420, 0.36, Vector2(0.06, 0.62), Color(0.98, 0.83, 0.64, 0.9), true)
	(streaks.process_material as ParticleProcessMaterial).gravity = Vector3(0, -2.0, 0)
	(streaks.process_material as ParticleProcessMaterial).damping_min = 0.1
	(streaks.process_material as ParticleProcessMaterial).damping_max = 0.3
	grains = _make(90, 0.65, Vector2(0.045, 0.045), Color(0.8, 0.6, 0.44, 0.95), false)
	(grains.process_material as ParticleProcessMaterial).gravity = Vector3(0, -9.8, 0)
	dust = _make_dust()
	billow = _make_billow()
	_sweep = MeshInstance3D.new()
	_sweep.mesh = _sweep_mesh
	_sweep.top_level = true
	_sweep.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sweep.extra_cull_margin = 200.0
	var sm := ShaderMaterial.new()
	sm.shader = load("res://game/shaders/sand_sweep.gdshader")
	_sweep.material_override = sm
	add_child(_sweep)
	_wake = MeshInstance3D.new()
	_wake.mesh = _wake_mesh
	_wake.top_level = true
	_wake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/wake_ribbon.gdshader")
	_wake.material_override = m
	_wake.extra_cull_margin = 200.0
	add_child(_wake)


func _make_billow() -> GPUParticles3D:
	var p := _make_dust()
	p.amount = 90
	p.lifetime = 3.6
	p.visibility_aabb = AABB(Vector3(-25, -3, -25), Vector3(50, 14, 50))
	var pm := p.process_material as ParticleProcessMaterial
	pm.emission_sphere_radius = 0.5
	pm.spread = 25.0
	pm.initial_velocity_min = 0.6
	pm.initial_velocity_max = 2.2
	pm.gravity = Vector3(0, 0.45, 0)
	pm.damping_min = 0.6
	pm.damping_max = 1.2
	var fade := Gradient.new()
	fade.set_color(0, Color(0.93, 0.78, 0.62, 0.0))
	fade.add_point(0.15, Color(1.0, 0.86, 0.62, 0.5))
	fade.add_point(0.55, Color(0.98, 0.84, 0.64, 0.3))
	fade.set_color(fade.get_point_count() - 1, Color(0.92, 0.8, 0.68, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	(p.draw_pass_1 as QuadMesh).size = Vector2(2.6, 2.6)
	# never let the cloud swallow the camera: fade puffs near the lens
	var bm := ((p.draw_pass_1 as QuadMesh).material as ShaderMaterial).duplicate() as ShaderMaterial
	bm.set_shader_parameter("near_fade", 5.0)
	bm.set_shader_parameter("aspect", 2.0)
	(p.draw_pass_1 as QuadMesh).material = bm
	return p


func _make_dust() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 160
	p.lifetime = 2.3
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-12, -3, -12), Vector3(24, 10, 24))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = 0.25
	pm.spread = 40.0
	pm.initial_velocity_min = 0.4
	pm.initial_velocity_max = 1.4
	pm.gravity = Vector3(0, 0.25, 0)
	pm.damping_min = 1.5
	pm.damping_max = 2.5
	pm.scale_min = 0.7
	pm.scale_max = 1.3
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 1.6))
	var gt := CurveTexture.new()
	gt.curve = grow
	pm.scale_curve = gt
	var fade := Gradient.new()
	fade.set_color(0, Color(0.92, 0.76, 0.6, 0.0))
	fade.add_point(0.12, Color(1.0, 0.86, 0.64, 0.75))
	fade.set_color(fade.get_point_count() - 1, Color(0.92, 0.78, 0.64, 0.0))
	var ft := GradientTexture1D.new()
	ft.gradient = fade
	pm.color_ramp = ft
	p.process_material = pm
	# painterly dust (owner's reference painting): knife-stroke dabs that
	# glow against the sun (paint_dust.gdshader)
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/paint_dust.gdshader")
	var q := QuadMesh.new()
	q.size = Vector2(1.15, 1.15)
	q.material = m
	p.draw_pass_1 = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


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
	# grains and streaks fly back toward the chase camera: fade them out near
	# the lens or they cross the frame as long beams
	m.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	m.distance_fade_min_distance = 2.5
	m.distance_fade_max_distance = 7.0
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
	var hover := player.hovering()
	var surfing := player.state == Player.State.SURF and (player.is_on_floor() or (hover and player.surf.ride < 1.0))
	var s := player.surf
	var v := s.speed() if surfing else 0.0
	emission = K1 * v + K2 * v * v * s.curvature
	if s.braking and surfing:
		emission += 6.0 * v
	var r := clampf(emission / E_MAX, 0.0, 1.0)
	var under := _under()
	global_position = under + Vector3(0, 0.06, 0)
	if hover:
		# the field throws less sand the higher the board rides
		r *= clampf(1.25 - player.surf.ride * 0.5, 0.35, 1.2)
	var back := -s.heading
	var outward := s.heading.cross(Vector3.UP) * signf(-s.lean)   # outside of the turn
	var carve := clampf(s.curvature * v * 0.25, 0.0, 1.0)
	var dir := (back + outward * (0.35 + 1.4 * carve) + Vector3(0, 0.1 + 0.25 * carve, 0)).normalized()
	for p in [streaks, grains]:
		p.emitting = surfing and r > 0.03
		p.amount_ratio = r
		var pm := p.process_material as ParticleProcessMaterial
		pm.direction = dir
		# grains leave the blade at a fraction of the board speed (they are
		# kicked by the cushion, not fired): capped so at 30 m/s they do not
		# hurtle past the chase camera
		pm.initial_velocity_min = minf(0.25 * v, 5.0) + 1.0
		pm.initial_velocity_max = minf(0.4 * v, 8.0) + 2.0
		pm.spread = lerpf(18.0, 6.0, carve)
	# speed makes the cloud: more, bigger puffs thrown back along the path,
	# and above ~6 m/s a big billowing layer rolls up behind
	var sp := smoothstep(4.0, 12.0, v)
	dust.emitting = surfing and (r > 0.06 or sp > 0.1)
	dust.amount_ratio = clampf(r * 1.2 + sp * 0.7, 0.0, 1.0)
	var dpm := dust.process_material as ParticleProcessMaterial
	dpm.direction = (back + Vector3(0, 0.6 - 0.3 * sp, 0)).normalized()
	dpm.initial_velocity_min = 0.4 + 0.15 * v
	dpm.initial_velocity_max = 1.4 + 0.3 * v
	dpm.emission_sphere_radius = 0.25 + 0.3 * sp
	billow.emitting = surfing and sp > 0.2
	billow.amount_ratio = clampf(sp * 1.1, 0.0, 1.0)
	(billow.process_material as ParticleProcessMaterial).direction = (back + Vector3(0, 0.5, 0)).normalized()
	var off := OS.get_environment("SPRAY_OFF")
	if off != "":
		for nm in off.split(","):
			var n: Node = get(nm) if nm in ["streaks", "grains", "dust", "billow"] else null
			if n:
				(n as GPUParticles3D).emitting = false
				(n as GPUParticles3D).visible = false
		if "sweep" in off:
			_sweep.visible = false
		if "wake" in off:
			_wake.visible = false
	_update_wake(surfing, v, s)
	_update_sweep(surfing, v, s, r, carve, outward)


## The sand point under the player (the hovering board rides ~0.5 m above it).
func _under() -> Vector3:
	var p := player.global_position
	if player.hovering():
		return Vector3(p.x, player.hover_ground.height(p.x, p.z), p.z)
	return p


## Geosweep: a sheet swept along the path; every sample carries a plume
## cross-section that evolves with its age.
func _update_sweep(surfing: bool, v: float, s: SwordSurf, r: float, carve: float, outward: Vector3) -> void:
	var here := _under() + Vector3(0, 0.04, 0)
	if surfing and v > 1.5 and r > 0.05:
		if _sw.is_empty() or (_sw[_sw.size() - 1][0] as Vector3).distance_to(here) > SWEEP_STEP:
			var o := outward if outward.length() > 0.5 else s.heading.cross(Vector3.UP).normalized()
			_sw.append([here, o.normalized(), s.heading, _t, r, carve, v])
	elif not _sw.is_empty() and float(_sw[_sw.size() - 1][3]) < _t - 0.02:
		_sw.append(_sw[_sw.size() - 1].duplicate())   # break the strip
		_sw[_sw.size() - 1][4] = 0.0
		_sw[_sw.size() - 1][3] = _t
	while not _sw.is_empty() and _t - float(_sw[0][3]) > SWEEP_LIFE:
		_sw.pop_front()
	_sweep_mesh.clear_surfaces()
	if _sw.size() < 2:
		return
	# outer plume (rooster tail over the outside of the turn), inner curtain
	_strip(1.0, 1.0)
	_strip(-1.0, 0.45)


func _strip(side_sign: float, scale: float) -> void:
	var dist := 0.0
	var rows: Array = []
	for i in _sw.size():
		var p: Array = _sw[i]
		if i > 0:
			dist += (p[0] as Vector3).distance_to(_sw[i - 1][0])
		var age := (_t - float(p[3])) / SWEEP_LIFE
		var str_: float = p[4]
		var carve: float = p[5]
		var spd: float = p[6]
		var head := clampf(float(_sw.size() - 1 - i) / 2.0, 0.0, 1.0)
		var a := (1.0 - age) * head * clampf(0.45 + str_ * 1.6, 0.0, 1.0) * float(str_ > 0.0)
		var o: Vector3 = (p[1] as Vector3) * side_sign
		var hd: Vector3 = p[2]
		# capped at sizes the cushion can actually throw sand to: unbounded,
		# at boost speed the sheet ballooned to ~10 m and its edges swept
		# past the chase camera as bright beams
		var reach := minf((0.25 + 1.5 * carve + 0.6 * str_) * scale * (1.0 + age * 1.3), 2.2 * scale)
		var lift := minf((0.2 + 0.9 * carve + 0.55 * str_) * scale * (1.0 + age * 0.9), 1.4 * scale)
		var row: Array = []
		for k in PROFILE:
			var u := float(k) / float(PROFILE - 1)
			var pos: Vector3 = p[0]
			pos += o * (0.08 + u * reach)
			pos += Vector3.UP * (lift * sin(u * PI * 0.62) - 4.9 * age * age * u * 0.6)
			pos -= hd * minf(age * spd * 0.12, 1.5) * u
			row.append([pos, u])
		rows.append([row, dist, a, 1.0 - age])
	var any := false
	for i in rows.size() - 1:
		var r0: Array = rows[i]
		var r1: Array = rows[i + 1]
		if float(r0[2]) <= 0.001 and float(r1[2]) <= 0.001:
			continue
		if not any:
			_sweep_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
			any = true
		for k in PROFILE - 1:
			var quad := [[r0, k], [r1, k], [r1, k + 1], [r0, k], [r1, k + 1], [r0, k + 1]]
			for c in quad:
				var rr: Array = c[0]
				var e: Array = rr[0][c[1]]
				_sweep_mesh.surface_set_color(Color(float(rr[3]), 1, 1, float(rr[2])))
				_sweep_mesh.surface_set_uv(Vector2(float(e[1]), float(rr[1])))
				_sweep_mesh.surface_set_normal(Vector3.UP)
				_sweep_mesh.surface_add_vertex(e[0])
	if any:
		_sweep_mesh.surface_end()


func _update_wake(surfing: bool, v: float, s: SwordSurf) -> void:
	var here := _under() + Vector3(0, 0.035, 0)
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

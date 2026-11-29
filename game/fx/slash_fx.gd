class_name SlashFx
extends Node3D
## Hit feedback for the takouba: a bright crescent arc across the swing plane,
## a short burst of warm sparks, and dark smoke torn out of the jinn. Lives
## ~0.4 s and frees itself. Heavy blows are bigger and brighter.

var heavy := false
var _t := 0.0
var _arc := ImmediateMesh.new()
var _mi: MeshInstance3D
var _mat: StandardMaterial3D
const LIFE := 0.22


static func spawn(parent: Node, at: Vector3, forward: Vector3, is_heavy: bool, side: float = 1.0) -> SlashFx:
	var fx := SlashFx.new()
	fx.heavy = is_heavy
	parent.add_child(fx)
	fx.global_position = at
	var f := Vector3(forward.x, 0, forward.z).normalized()
	if f.length() < 0.5:
		f = Vector3.FORWARD
	# swing plane: tilted, rotated around the forward axis per combo side
	var b := Basis.looking_at(f, Vector3.UP)
	fx.global_basis = b * Basis(Vector3.FORWARD, 0.5 * side)
	fx._build()
	return fx


func _build() -> void:
	_mi = MeshInstance3D.new()
	_mi.mesh = _arc
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mi.material_override = _mat
	add_child(_mi)
	# sparks and smoke
	var sparks := _particles(18 if heavy else 10, 0.35, Vector2(0.025, 0.18), Color(1.0, 0.85, 0.55, 1.0), 6.0, true)
	sparks.restart()
	var smoke := _particles(10 if heavy else 6, 0.6, Vector2(0.35, 0.35), Color(0.12, 0.08, 0.16, 0.65), 1.4, false)
	smoke.restart()


func _particles(n: int, life: float, size: Vector2, col: Color, speed: float, stretch: bool) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.explosiveness = 0.95
	p.amount = n
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3(0, 0.3, 1)
	p.spread = 70.0
	p.initial_velocity_min = speed * 0.5
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0 if stretch else 0.6, 0)
	p.damping_min = 1.0 if stretch else 2.5
	p.damping_max = 2.0 if stretch else 4.0
	p.particle_flag_align_y = stretch
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES if not stretch else BaseMaterial3D.BILLBOARD_FIXED_Y
	if stretch:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	m.albedo_texture = tex
	q.material = m
	p.mesh = q
	var ramp := Gradient.new()
	ramp.set_color(0, col)
	ramp.set_color(1, Color(col, 0.0))
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / LIFE, 0.0, 1.0)
	_arc.clear_surfaces()
	if k < 1.0:
		var r := (1.3 if heavy else 1.0) * (0.85 + 0.35 * k)
		var w := (0.16 if heavy else 0.11) * (1.0 - k)
		var a0 := -1.2
		var a1 := lerpf(-0.4, 1.3, minf(1.0, k * 3.0))
		_arc.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
		var steps := 20
		for i in steps + 1:
			var t := float(i) / steps
			var a := lerpf(a0, a1, t)
			var taper := sin(PI * t)
			var alpha := taper * (1.0 - k)
			var dir := Vector3(sin(a), 0, -cos(a))
			_arc.surface_set_color(Color(1.0, 0.92, 0.75, alpha * 0.2))
			_arc.surface_add_vertex(dir * (r - w))
			_arc.surface_set_color(Color(1.0, 0.97, 0.9, alpha))
			_arc.surface_add_vertex(dir * (r + w * taper))
		_arc.surface_end()
	if _t > 0.8:
		queue_free()

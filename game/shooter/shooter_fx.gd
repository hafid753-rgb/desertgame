class_name ShooterFx
extends RefCounted
## Small one-shot effects and the gun's sound, all generated (no assets):
## a sand puff where a round hits the ground or a wall, a cloth puff on a
## body, and a rifle report synthesised once (noise burst + low thump).

static var _shot_stream: AudioStreamWAV
static var _far_stream: AudioStreamWAV
static var _puff_mat: StandardMaterial3D
static var _spark_mat: StandardMaterial3D


static func _ensure() -> void:
	if _puff_mat == null:
		_puff_mat = StandardMaterial3D.new()
		_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_puff_mat.vertex_color_use_as_albedo = true
		_puff_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		# a soft round puff, not a square
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.55, Color(1, 1, 1, 0.55))
		var tex := GradientTexture2D.new()
		tex.gradient = g
		tex.fill = GradientTexture2D.FILL_RADIAL
		tex.fill_from = Vector2(0.5, 0.5)
		tex.fill_to = Vector2(1.0, 0.5)
		tex.width = 64
		tex.height = 64
		_puff_mat.albedo_texture = tex
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = Color(1.0, 0.8, 0.45)
		_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	if _shot_stream == null:
		_shot_stream = _report(0.42, 1.0, 1979)
		_far_stream = _report(0.5, 0.55, 2024)


static func _report(seconds: float, bright: float, seed_v: int) -> AudioStreamWAV:
	var rate := 22050
	var n := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var lp := 0.0
	var lp2 := 0.0
	for i in n:
		var t := float(i) / rate
		var noise := rng.randf_range(-1.0, 1.0)
		lp += (noise - lp) * lerpf(0.08, 0.6, bright)
		lp2 += (lp - lp2) * 0.12
		var crack := noise * exp(-t * 90.0) * bright
		var body := lp * exp(-t * 14.0)
		var thump := sin(TAU * 58.0 * t) * exp(-t * 22.0) * 0.8
		var tail := lp2 * exp(-t * 5.0) * 0.6
		var s := clampf((crack + body + thump + tail) * 0.75, -1.0, 1.0)
		var v := int(s * 32767.0)
		data.encode_s16(i * 2, v)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = rate
	w.stereo = false
	w.data = data
	return w


static func shot_sound(at: Vector3, near: bool) -> void:
	_ensure()
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.current_scene == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _shot_stream if near else _far_stream
	p.volume_db = -2.0 if near else -6.0
	p.pitch_scale = randf_range(0.93, 1.07)
	p.unit_size = 12.0
	p.max_db = 3.0
	tree.current_scene.add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)


static func _burst(parent: Node, at: Vector3, normal: Vector3, color: Color, count: int, size: float, speed: float, life: float) -> void:
	_ensure()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = count
	p.lifetime = life
	p.explosiveness = 0.95
	p.direction = normal
	p.spread = 35.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -6.0, 0)
	p.damping_min = 3.0
	p.damping_max = 6.0
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size * 1.4
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.4))
	curve.add_point(Vector2(0.3, 1.0))
	curve.add_point(Vector2(1, 1.3))
	p.scale_amount_curve = curve
	var g := Gradient.new()
	g.set_color(0, Color(color, 0.85))
	g.set_color(1, Color(color, 0.0))
	p.color_ramp = g
	var m := QuadMesh.new()
	m.size = Vector2(0.3, 0.3)
	m.material = _puff_mat
	p.mesh = m
	parent.add_child(p)
	p.global_position = at + normal * 0.05
	p.emitting = true
	p.finished.connect(p.queue_free)


## A round into sand or mud brick: a puff of the wall's dust and sparks.
static func impact(parent: Node, at: Vector3, normal: Vector3) -> void:
	_burst(parent, at, normal, Color(0.86, 0.66, 0.52), 10, 1.0, 3.5, 0.9)
	var s := CPUParticles3D.new()
	s.one_shot = true
	s.amount = 5
	s.lifetime = 0.18
	s.explosiveness = 1.0
	s.direction = normal
	s.spread = 50.0
	s.initial_velocity_min = 4.0
	s.initial_velocity_max = 9.0
	var m := QuadMesh.new()
	m.size = Vector2(0.04, 0.04)
	m.material = _spark_mat
	s.mesh = m
	parent.add_child(s)
	s.global_position = at + normal * 0.03
	s.emitting = true
	s.finished.connect(s.queue_free)


## A round into a raider's daraa: a dark cloth puff (no gore).
static func hit_puff(parent: Node, at: Vector3, normal: Vector3) -> void:
	_burst(parent, at, normal, Color(0.25, 0.22, 0.26), 8, 0.6, 2.5, 0.5)

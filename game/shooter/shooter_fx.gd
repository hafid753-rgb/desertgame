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
		_dust_mat = _puff_mat.duplicate() as StandardMaterial3D
		_dust_mat.albedo_texture = _smoke_tex()
		# (a particle not yet thrown has no size; without this Godot draws it where
		# the emitter is, full size and black)
		_dust_mat.billboard_keep_scale = true
		_dust_mat.proximity_fade_enabled = true
		_dust_mat.proximity_fade_distance = 0.5
		_spark_mat = StandardMaterial3D.new()
		_spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_spark_mat.albedo_color = Color(1.0, 0.8, 0.45)
		_spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		_spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_spark_mat.albedo_texture = tex        # (round, not a square)
	if _shot_stream == null:
		_shot_stream = _report(0.42, 1.0, 1979)
		_far_stream = _report(0.5, 0.55, 2024)


static var _dust_mat: StandardMaterial3D
static func dust_material() -> StandardMaterial3D:
	_ensure()
	return _dust_mat


## A cloud's edge: noise under a round falloff.
static func _smoke_tex() -> Texture2D:
	var n := FastNoiseLite.new()
	n.seed = 7
	n.frequency = 0.035
	n.fractal_octaves = 4
	var s := 96
	var im := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
			var k := n.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - d) * 1.5 - (1.0 - k) * 0.95, 0.0, 1.0)
			var l := 0.86 + 0.14 * k
			im.set_pixel(x, y, Color(l, l, l, a * a * (3.0 - 2.0 * a)))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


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


## AGLS's own recordings (tools/agls/sounds.py; local, like all its assets):
## one of the takes of a sound at a place. False where they are not built here.
const SOUNDS := "res://game/art/third_party/agls/sounds/"
const VOICES := "res://game/art/third_party/zombie_voice/"       # CC0 (artisticdude), so it is in the repository
static var _takes := {}
static func sound(name_: String, at: Vector3, db := 0.0, size := 6.0, pitch := 1.0) -> bool:
	if not _takes.has(name_):
		var got: Array = []
		if ResourceLoader.exists(SOUNDS + name_ + ".wav"):
			got.append(load(SOUNDS + name_ + ".wav"))
		for dir: String in [SOUNDS, VOICES]:
			for k in 8:
				if ResourceLoader.exists("%s%s_%d.wav" % [dir, name_, k]):
					got.append(load("%s%s_%d.wav" % [dir, name_, k]))
		_takes[name_] = got
	var takes: Array = _takes[name_]
	var tree := Engine.get_main_loop() as SceneTree
	if takes.is_empty() or tree == null or tree.current_scene == null:
		return false
	var p := AudioStreamPlayer3D.new()
	p.stream = takes.pick_random()
	p.volume_db = db
	p.pitch_scale = pitch * randf_range(0.97, 1.03)
	p.unit_size = size
	p.max_db = 3.0
	tree.current_scene.add_child(p)
	p.global_position = at
	p.play()
	p.finished.connect(p.queue_free)
	return true


static func shot_sound(at: Vector3, near: bool, gun := "ak47") -> void:
	if sound(gun + ("_shot" if near else "_far"), at, -3.0 if near else 0.0, 12.0 if near else 18.0):
		return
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


static func _burst(parent: Node, at: Vector3, normal: Vector3, color: Color, count: int, size: float, speed: float, life: float, thick := 0.85) -> void:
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
	g.set_color(0, Color(color, thick))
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
	_burst(parent, at, normal, Color(0.50, 0.385, 0.285), 11, 1.0, 3.5, 0.9, 0.40)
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
	sound("bullet", at, -8.0, 4.0)


## A round into a raider's daraa: a dark cloth puff (no gore).
static func hit_puff(parent: Node, at: Vector3, normal: Vector3) -> void:
	_burst(parent, at, normal, Color(0.25, 0.22, 0.26), 8, 0.6, 2.5, 0.5)


## A round into something dead: a dark spray along the bullet, and drops.
static func blood_puff(parent: Node, at: Vector3, normal: Vector3, dir: Vector3) -> void:
	_burst(parent, at, normal, Color(0.030, 0.0025, 0.002), 7, 0.24, 1.8, 0.34)
	_ensure()
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = false
	p.amount = 14
	p.lifetime = 0.55
	p.explosiveness = 1.0
	p.direction = (dir + Vector3.UP * 0.35).normalized()
	p.spread = 24.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.35
	p.scale_amount_max = 1.0
	p.color = Color(0.028, 0.002, 0.0015)
	var m := QuadMesh.new()
	m.size = Vector2(0.035, 0.035)
	m.material = _puff_mat
	p.mesh = m
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)


## A dark stain on the ground, wall or whatever is there (a decal): `size` in
## metres; the oldest go when there are more than STAINS.
const STAINS := 24
static var _stain_tex: Array = []
static var _stains: Array = []
static func stain(parent: Node, at: Vector3, normal: Vector3, size: float, grow := 0.0) -> void:
	if _stain_tex.is_empty():
		for k in 4:
			_stain_tex.append(_stain_picture(11 + k))
	var d := Decal.new()
	d.texture_albedo = _stain_tex.pick_random()
	d.modulate = Color(1, 1, 1, 0.92)
	d.albedo_mix = 1.0
	d.size = Vector3(size, 0.6, size)
	d.upper_fade = 0.4
	d.lower_fade = 0.4
	d.cull_mask = 1
	d.distance_fade_enabled = true
	d.distance_fade_begin = 40.0
	d.distance_fade_length = 10.0
	parent.add_child(d)
	var y := normal.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	d.global_transform = Transform3D(Basis(x, y, x.cross(y)).rotated(y, randf() * TAU), at)
	if grow > 0.0:
		d.size = Vector3(size * 0.3, 0.6, size * 0.3)
		d.create_tween().tween_property(d, "size", Vector3(size, 0.6, size), grow).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	_stains.append(d)
	_stains = _stains.filter(func(o) -> bool: return is_instance_valid(o))
	if _stains.size() > STAINS:
		(_stains.pop_front() as Node).queue_free()


## A splash: a few blots run together, and drops round it.
static func _stain_picture(seed_v: int) -> Texture2D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = 0.05
	var blots: Array = [Vector3(0, 0, 0.42)]
	for i in 5:
		var a := rng.randf() * TAU
		blots.append(Vector3(cos(a) * 0.28, sin(a) * 0.28, rng.randf_range(0.10, 0.24)))
	for i in 26:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.45, 0.95)
		blots.append(Vector3(cos(a) * r, sin(a) * r, rng.randf_range(0.012, 0.05)))
	var s := 128
	var im := Image.create(s, s, false, Image.FORMAT_RGBA8)
	for y in s:
		for x in s:
			var q := Vector2(x + 0.5, y + 0.5) / s * 2.0 - Vector2.ONE
			q += Vector2(n.get_noise_2d(x, y), n.get_noise_2d(x + 500, y)) * 0.12
			var v := 0.0
			for b: Vector3 in blots:
				v = maxf(v, 1.0 - q.distance_to(Vector2(b.x, b.y)) / b.z)
			var a := smoothstep(0.0, 0.16, v)
			var k := lerpf(0.75, 1.0, smoothstep(0.1, 0.5, v)) * (0.9 + 0.2 * n.get_noise_2d(x * 3, y * 3))
			im.set_pixel(x, y, Color(0.17 * k, 0.022 * k, 0.017 * k, a))
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)

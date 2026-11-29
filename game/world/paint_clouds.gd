class_name PaintClouds
extends Node3D
## Painterly cumulus ring (owner's environment paintings): a few big clouds
## low over the horizon, each made of puffs painted with rectangular brush
## dabs (paint_cloud.gdshader). The ring follows the camera at ~200 m (inside
## the 250 m far plane) so it reads as sky; dabs are sorted far-to-near once
## (the camera is always at the centre, so the order never changes).
## Colours follow the sun and the sky each frame.

@export var cloud_count := 7
@export var radius := 205.0
@export var seed := 7
var sun: DirectionalLight3D
var sky: ProceduralSkyMaterial
var _mm: MultiMeshInstance3D
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	top_level = true
	_rng.seed = seed
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://game/shaders/paint_cloud.gdshader")
	var dabs: Array = []
	for c in cloud_count:
		var az := TAU * (float(c) + _rng.randf_range(-0.3, 0.3)) / cloud_count
		var el := deg_to_rad(_rng.randf_range(4.0, 9.0))
		var dir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
		_cloud(dir * radius, _rng.randf_range(45.0, 72.0), dabs)
	dabs.sort_custom(func(a, b): return a[0] > b[0])
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = dabs.size()
	for i in dabs.size():
		var d: Array = dabs[i]
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(d[2])), d[1]))
		var n: Vector3 = d[3]
		mm.set_instance_color(i, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, float(d[4])))
		mm.set_instance_custom_data(i, d[5])
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.material_override = _mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-radius * 1.3, -50, -radius * 1.3), Vector3(radius * 2.6, 200, radius * 2.6))
	_mm.extra_cull_margin = 500.0
	add_child(_mm)


## One cumulus: a flat-bottomed heap of puffs; each puff is painted with dabs
## on the hemisphere that faces the viewer, plus long drags along the base.
func _cloud(centre: Vector3, size: float, dabs: Array) -> void:
	var to_cam := -centre.normalized()
	var side := Vector3.UP.cross(to_cam).normalized()
	var puffs: Array = []
	var n_p := _rng.randi_range(5, 9)
	for i in n_p:
		var u := _rng.randf_range(-1.0, 1.0)
		var r := size * _rng.randf_range(0.28, 0.5) * (1.0 - absf(u) * 0.45)
		var h := r * 0.6 + size * 0.55 * (1.0 - absf(u)) * _rng.randf_range(0.4, 1.0)
		puffs.append([centre + side * u * size * 1.2 + Vector3(0, h, 0) + to_cam * _rng.randf_range(-0.3, 0.3) * size, r])
	for pf in puffs:
		var pc: Vector3 = pf[0]
		var r: float = pf[1]
		var k := int(r * 1.1)
		for j in k:
			# points on the hemisphere toward the camera, biased to the rim
			var n := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.35, 1), _rng.randf_range(-1, 1)).normalized()
			if n.dot(to_cam) < -0.2:
				n = (n + to_cam * 1.2).normalized()
			var at := pc + n * r * _rng.randf_range(0.55, 0.95)
			if at.y < centre.y - 1.0:
				at.y = centre.y - 1.0 + _rng.randf() * 0.5
			var sc := r * _rng.randf_range(0.5, 0.95)
			var roll := _rng.randf_range(-0.45, 0.45) + (PI * 0.5 if _rng.randf() < 0.15 else 0.0)
			dabs.append([at.length(), at, sc, n, _rng.randf_range(0.92, 1.0),
				Color(_rng.randf(), 0.0, roll, _rng.randf_range(1.3, 2.6))])
	# flat dragged base
	for j in int(size * 0.6):
		var u := _rng.randf_range(-1.3, 1.3)
		var at := centre + side * u * size + Vector3(0, _rng.randf_range(-1.5, 2.0), 0) + to_cam * size * 0.2
		dabs.append([at.length(), at, size * _rng.randf_range(0.25, 0.45), Vector3(0, -1, 0), _rng.randf_range(0.5, 0.8),
			Color(_rng.randf(), 1.0, _rng.randf_range(-0.06, 0.06), _rng.randf_range(3.0, 5.0))])


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position
	if sun:
		var d := sun.global_transform.basis.z.normalized()
		_mat.set_shader_parameter("sun_dir", d)
		# shared with the painterly dust / ground
		RenderingServer.global_shader_parameter_set("paint_sun_dir", d)
		RenderingServer.global_shader_parameter_set("paint_sun_col", sun.light_color * sun.light_energy)
		var lc := sun.light_color * clampf(sun.light_energy, 0.15, 1.2)
		var day := clampf(d.y * 4.0 + 0.3, 0.0, 1.0)
		_mat.set_shader_parameter("lit_col", Color(0.97, 0.88, 0.8).lerp(lc, 0.3) * lerpf(0.35, 0.95, day))
		_mat.set_shader_parameter("rim_col", Color(1.0, 0.78, 0.74) * lerpf(0.3, 1.0, day))
	if sky:
		var top := sky.sky_top_color
		var hz := sky.sky_horizon_color
		# shade takes the sky's own colour (lavender at noon, gold at golden
		# hour - owner's painting: no grey-blue clouds in an amber sky)
		var warm := clampf((hz.r - hz.b) * 2.5, 0.0, 1.0)
		var shade := hz.lerp(top, 0.4).darkened(0.12).lerp(Color(0.6, 0.6, 0.78), 0.35 * (1.0 - warm))
		_mat.set_shader_parameter("shade_col", shade)
		_mat.set_shader_parameter("deep_col", shade.darkened(0.18))

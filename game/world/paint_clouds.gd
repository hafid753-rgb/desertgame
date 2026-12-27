class_name PaintClouds
extends Node3D
## Painterly cumulus ring (owner's environment paintings): a few big clouds
## low over the horizon, each made of puffs painted with rectangular brush
## dabs (paint_cloud.gdshader). The ring follows the camera at ~200 m (inside
## the 250 m far plane) so it reads as sky; dabs are sorted far-to-near, anew
## only after some 500 m of travel (the camera is nearly always at the centre).
## Colours follow the sun and the sky each frame, and so does the shadow a
## cloud throws on itself: paint_cloud.gdshader works it out from the puffs
## (done here for all dabs, whenever the sun had moved by 3 degrees, it held up
## one picture in every nine seconds by 10 ms).
## On the first day they are bright all through; from the first evening on
## they are heavy with that shadow.

@export var cloud_count := 7
@export var radius := 205.0
@export var seed := 7
var sun: DirectionalLight3D
var sky: ProceduralSkyMaterial
var _mm: MultiMeshInstance3D
var _mat: ShaderMaterial
var _rng := RandomNumberGenerator.new()


var _dabs: Array = []          # [pos (ring space), scale, normal, opacity, custom]
var _puffs := PackedVector4Array()   # centre (ring space) and radius, MOST for each cloud
var _rows := PackedFloat32Array()    # the instances as they were first written, one after the other
var _sorted_from := Vector3.INF
var _heavy := false            # an evening has gone by
var _own := 0.0                # how much of its own shadow a cloud has by now
const MOST := 10               # puffs of a cloud
const PARALLAX := 0.97         # the ring follows the camera 97%: a little depth when travelling


func _ready() -> void:
	top_level = true
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF   # (it goes along with the camera, once a picture)
	process_priority = 100                                             # (after the camera has moved, not where it was)
	_rng.seed = seed
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://game/shaders/paint_cloud.gdshader")
	for c in cloud_count:
		var az := TAU * (float(c) + _rng.randf_range(-0.3, 0.3)) / cloud_count
		var el := deg_to_rad(_rng.randf_range(4.0, 9.0))
		var dir := Vector3(cos(az) * cos(el), sin(el), sin(az) * cos(el))
		_cloud(dir * radius, _rng.randf_range(45.0, 72.0), c)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mm.mesh = q
	mm.instance_count = _dabs.size()
	_mm = MultiMeshInstance3D.new()
	_mm.multimesh = mm
	_mm.material_override = _mat
	_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mm.custom_aabb = AABB(Vector3(-radius * 1.4, -60, -radius * 1.4), Vector3(radius * 2.8, 260, radius * 2.8))
	_mm.extra_cull_margin = 600.0
	add_child(_mm)
	_mat.set_shader_parameter("puffs", _puffs)
	for i in _dabs.size():
		var d: Array = _dabs[i]
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(d[1])), d[0]))
		var n: Vector3 = d[2]
		mm.set_instance_color(i, Color(n.x * 0.5 + 0.5, n.y * 0.5 + 0.5, n.z * 0.5 + 0.5, float(d[3])))
		mm.set_instance_custom_data(i, d[4])
	_rows = mm.buffer
	_resort(Vector3.ZERO)


## One cumulus as a VOLUME: puffs stacked into a flat-bottomed heap; dabs
## fill each puff in 3D (weighted to the outer shell, where they show), so
## the cloud has a back, a top and an underside from every angle.
func _cloud(centre: Vector3, size: float, ci: int) -> void:
	var to_cam := -centre.normalized()
	var side := Vector3.UP.cross(to_cam).normalized()
	var puffs: Array = []
	var n_p := _rng.randi_range(6, MOST)
	for i in n_p:
		var u := _rng.randf_range(-1.0, 1.0)
		var r := size * _rng.randf_range(0.28, 0.5) * (1.0 - absf(u) * 0.45)
		var h := r * 0.6 + size * 0.55 * (1.0 - absf(u)) * _rng.randf_range(0.4, 1.0)
		var depth := _rng.randf_range(-0.6, 0.6) * size
		puffs.append([centre + side * u * size * 1.2 + Vector3(0, h, 0) + to_cam * depth, r])
	for i in MOST:
		_puffs.append(Vector4(puffs[i][0].x, puffs[i][0].y, puffs[i][0].z, puffs[i][1]) if i < n_p else Vector4.ZERO)
	for pf in puffs:
		var pc: Vector3 = pf[0]
		var r: float = pf[1]
		for j in int(r * 2.0):
			var n := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 1), _rng.randf_range(-1, 1)).normalized()
			var at := pc + n * r * pow(_rng.randf_range(0.25, 1.0), 0.45)
			if at.y < centre.y - 1.0:
				at.y = centre.y - 1.0 + _rng.randf() * 0.5
				n = (n + Vector3.DOWN).normalized()
			var sc := r * _rng.randf_range(0.5, 0.95)
			var roll := _rng.randf_range(-0.45, 0.45) + (PI * 0.5 if _rng.randf() < 0.15 else 0.0)
			_dabs.append([at, sc, n, _rng.randf_range(0.92, 1.0), Color(_rng.randf(), 2.0 * ci, roll, _rng.randf_range(1.3, 2.6))])
	# flat dragged base
	for j in int(size * 0.6):
		var u := _rng.randf_range(-1.3, 1.3)
		var at := centre + side * u * size + Vector3(0, _rng.randf_range(-1.5, 2.0), 0) + to_cam * _rng.randf_range(-0.5, 0.5) * size
		_dabs.append([at, size * _rng.randf_range(0.25, 0.45), Vector3(0, -1, 0), _rng.randf_range(0.5, 0.8),
			Color(_rng.randf(), 2.0 * ci + 1.0, _rng.randf_range(-0.06, 0.06), _rng.randf_range(3.0, 5.0))])


## Far-to-near order for the camera at `rel` (ring space).
func _resort(rel: Vector3) -> void:
	_sorted_from = rel
	var n := _dabs.size()
	if _rows.is_empty():             # (no pictures: a test without a screen)
		return
	# the farthest first: how far, in millimetres, above the dab's number
	var order := PackedInt64Array()
	order.resize(n)
	for i in n:
		order[i] = (int((_dabs[i][0] as Vector3).distance_to(rel) * -1000.0) << 16) | i
	order.sort()
	var one := _rows.size() / n
	var sorted := PackedFloat32Array()
	for k in order:
		var i := (k & 0xFFFF) * one
		sorted.append_array(_rows.slice(i, i + one))
	_mm.multimesh.buffer = sorted


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		global_position = cam.global_position * PARALLAX
		_mat.set_shader_parameter("ring", global_position)
		var rel := cam.global_position - global_position
		if rel.distance_to(_sorted_from) > 15.0:
			_resort(rel)
	if sun:
		var d := sun.global_transform.basis.z.normalized()
		_mat.set_shader_parameter("sun_dir", d)
		_heavy = _heavy or d.x < 0.0 and d.y < 0.0
		_own = move_toward(_own, 1.0 if _heavy else 0.0, delta / 15.0)
		_mat.set_shader_parameter("own_shadow", _own)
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

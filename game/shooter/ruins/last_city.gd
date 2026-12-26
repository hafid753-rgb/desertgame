class_name LastCity
extends Node3D
## What is left of Nouakchott (tools/ruins/city.py): a square of ruined
## streets between the dunes and the marsh, dunes to the horizon. The blocks
## of houses stand up from their files, the nearest first; what lies in them,
## which doors are shut and where the dead are is drawn anew every game.
signal raised(b: RuinBlock)
signal gone(b: RuinBlock)                  # on a phone a block goes again when he is far off (CityStream)

const DIR := "res://game/shooter/ruins/city/"
const GROUND := "res://game/art/third_party/polyhaven/ground/"
const NEAR := 210.0                        # blocks nearer than this stand before the game begins
var city: Dictionary
var relief: PackedFloat32Array
var n := 0
var cell := 2.0
var span := 1024.0
var water := -0.45
var half := 448.0
var blocks := {}                           # Vector2i -> RuinBlock
var start := Vector3.ZERO
var seed_ := 7
var shade: SmallShade
var stream: CityStream
var kept := {}                             # block -> how he left it
var _waiting: Array = []
var _tex: ImageTexture


static func here() -> bool:
	return FileAccess.file_exists(DIR + "city.json")


func read() -> void:
	city = JSON.parse_string(FileAccess.get_file_as_string(DIR + "city.json"))
	cell = float(city["cell"])
	span = float(city["span"])
	water = float(city["water"])
	half = float(city["half"])
	n = int(2.0 * span / cell) + 1
	relief = FileAccess.get_file_as_bytes(DIR + "relief.bin").decompress(n * n * 4, FileAccess.COMPRESSION_ZSTD).to_float32_array()


## The height of the ground: the two triangles of the square it lies in, as
## the physics and the drawing have them.
func height_at(x: float, z: float) -> float:
	var c := clampf((x + span) / cell, 0.0, n - 1.001)
	var r := clampf((z + span) / cell, 0.0, n - 1.001)
	var i := int(r) * n + int(c)
	var u := c - int(c)
	var v := r - int(r)
	# (two triangles a cell, parted from its second corner to its third, as the physics has them)
	if u + v < 1.0:
		return relief[i] * (1.0 - u - v) + relief[i + 1] * u + relief[i + n] * v
	return relief[i + n + 1] * (u + v - 1.0) + relief[i + n] * (1.0 - u) + relief[i + 1] * (1.0 - v)


## Where something of the old map lies now. The map's first version has east
## and west changed over; the dressed street keeps it, the rest of the town
## was turned the right way round (tools/ruins/city.py, `turned`).
func turned(p: Vector3) -> Vector3:
	var t: Dictionary = city.get("turned", {})
	if t.is_empty():
		return p
	var k: Array = t["street"]
	if p.x > float(k[0]) and p.x < float(k[2]) and p.z > float(k[1]) and p.z < float(k[3]):
		return p
	var x := -p.x
	return Vector3(x, p.y, p.z + (1.0 if x < 0.0 else -1.0) * float(t["by"]) * exp(-maxf(absf(x) - float(k[2]), 0.0) / float(t["over"])))


## Has the sand (or the water) taken the road here? The ground's own mark says
## how much lies on it.
var _mark: Image
var _near: Image
func buried(p: Vector3) -> bool:
	if absf(p.x) < 92.0 and p.z > -60.0 and p.z < 34.0:
		return false
	if maxf(absf(p.x), absf(p.z)) > half - 4.0 or height_at(p.x, p.z) < water + 0.05:
		return true
	return _marked(p).g > 0.40


## Is it tarmac that one treads on here?
func paved(p: Vector3) -> bool:
	var c := _marked(p)
	return c.r > 0.5 and c.g < 0.45


## What the ground's mark says of a place: the road's edge in red, sand in
## green (the dressed street has its own, finer one, as in the shader).
func _marked(p: Vector3) -> Color:
	if _mark == null:
		_mark = _picture(DIR + "ground.png")
		_near = _picture("res://game/shooter/zeina/near_mask.png")
	if absf(p.x) < 93.0 and p.z > -59.0 and p.z < 31.0:
		return _near.get_pixel(int((p.x + 96.0) / 192.0 * _near.get_width()), int((p.z + 62.0) / 96.0 * _near.get_height()))
	return _mark.get_pixel(clampi(int((p.x + 512.0) * 2.0), 0, 2047), clampi(int((p.z + 512.0) * 2.0), 0, 2047))


static func _picture(path: String) -> Image:
	var i := (load(path) as Texture2D).get_image()
	if i.is_compressed():
		i.decompress()
	return i


## How deep the marsh stands at a place (0: dry).
func depth_at(p: Vector3) -> float:
	return maxf(water - height_at(p.x, p.z), 0.0)


func build(at: Vector3, seed_value: int) -> void:
	start = at
	seed_ = seed_value
	shade = SmallShade.new()
	shade.name = "SmallShade"
	add_child(shade)
	_ground()
	_water()
	var list: Array = city["blocks"]
	var size := float(city["block"])
	if Phone.on:
		stream = CityStream.new()
		add_child(stream)
		stream.setup(self)
		stream.begin(at)
		list = []
	for b: Array in list:
		var c := Vector3((int(b[0]) + 0.5) * size - 512.0, 0, (int(b[1]) + 0.5) * size - 512.0)
		_waiting.append([Vector2(c.x - at.x, c.z - at.z).length(), Vector2i(int(b[0]), int(b[1]))])
	_waiting.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	while not _waiting.is_empty() and float(_waiting[0][0]) < NEAR:
		_raise(_waiting.pop_front()[1])
	_wrecks()
	_trees()
	_smoke()


## The rest of the town rises while the game runs, one block at a time.
func _process(_delta: float) -> void:
	if _waiting.is_empty():
		set_process(false)
		return
	_raise(_waiting.pop_front()[1])


## Nothing more is to come at this block (on a phone it may stand another time).
func stands(k: Vector2i) -> bool:
	if stream:
		return blocks.has(k) or not stream._all.has(k)
	for w: Array in _waiting:
		if w[1] == k:
			return false
	return true


func finish() -> void:
	while not _waiting.is_empty():
		_raise(_waiting.pop_front()[1])


func _raise(k: Vector2i) -> void:
	var b := RuinBlock.new()
	b.name = "Block_%d_%d" % [k.x, k.y]
	add_child(b)
	if b.stand(DIR + "block_%d_%d.ruin" % [k.x, k.y]):
		while b.lay():
			pass
		blocks[k] = b
		b.hang(seed_)
		raised.emit(b)


# --- the ground -------------------------------------------------------------------------------------------

static func _load(name_: String) -> Texture2D:
	return load(GROUND + name_ + ".jpg") as Texture2D


func _ground() -> void:
	var heights := Image.create_from_data(n, n, false, Image.FORMAT_RF, relief.to_byte_array())
	if Phone.on:
		heights.convert(Image.FORMAT_RH)          # (the phone's chip does not blend between 32-bit numbers)
	_tex = ImageTexture.create_from_image(heights)
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/ruins/city_ground.gdshader")
	for l in ["asphalt", "shells", "mud"]:
		m.set_shader_parameter(l + "_diff", _load(l + "_diff"))
		m.set_shader_parameter(l + "_nh", _load(l + "_nh"))
	m.set_shader_parameter("sand_diff", load("res://game/art/third_party/pbr/aerial_beach_01_diff_2k.jpg"))
	m.set_shader_parameter("sand_nor", load("res://game/art/third_party/pbr/aerial_beach_01_nor_gl_2k.png"))
	m.set_shader_parameter("near_mask", load("res://game/shooter/zeina/near_mask.png"))
	m.set_shader_parameter("far_mask", load(DIR + "ground.png"))
	m.set_shader_parameter("marsh_mask", load(DIR + "marsh.png"))
	m.set_shader_parameter("noise", ZeinaProps.noise())
	m.set_shader_parameter("relief", _tex)
	m.set_shader_parameter("span", span)
	m.set_shader_parameter("step_", cell)
	m.set_shader_parameter("water", water)
	m.set_shader_parameter("half_", half)
	# three sizes of the same grid, each within the next (visibility parents)
	var grids := [_grid(32, 2.0), _grid(32, 4.0), _grid(32, 8.0)]
	var reach := [0.0, 170.0, 400.0]
	var root := Node3D.new()
	root.name = "Ground"
	add_child(root)
	var out := span * 1.5
	for i in int(2.0 * out / 256.0):
		for j in int(2.0 * out / 256.0):
			var a := Vector2(-out + i * 256.0, -out + j * 256.0)
			var far := _tile(root, grids[2], m, a, 256.0, reach[2], null)
			if maxf(absf(a.x + 128.0), absf(a.y + 128.0)) > span:
				far.visibility_range_begin = 0.0
				continue
			for q in 4:
				var b := a + Vector2(q % 2, q / 2) * 128.0
				var mid := _tile(root, grids[1], m, b, 128.0, reach[1], far)
				for w in 4:
					_tile(root, grids[0], m, b + Vector2(w % 2, w / 2) * 64.0, 64.0, 0.0, mid)
	var body := StaticBody3D.new()
	body.name = "CityGround"
	body.add_to_group("sand")
	var sh := HeightMapShape3D.new()
	sh.map_width = n
	sh.map_depth = n
	sh.map_data = relief
	var cs := CollisionShape3D.new()
	cs.shape = sh
	cs.scale = Vector3(cell, 1.0, cell)
	body.add_child(cs)
	add_child(body)
	# nobody walks off the edge of the world
	for s in 4:
		var w := StaticBody3D.new()
		var bs := CollisionShape3D.new()
		var plane := BoxShape3D.new()
		plane.size = Vector3(2.0 * span, 60.0, 2.0)
		bs.shape = plane
		w.add_child(bs)
		w.transform = Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3.ZERO) * Transform3D(Basis(), Vector3(0, 10, span - 40.0))
		add_child(w)


func _tile(root: Node3D, mesh: Mesh, m: Material, at: Vector2, size: float, from: float, parent: Node3D) -> MeshInstance3D:
	var t := MeshInstance3D.new()
	t.mesh = mesh
	t.material_override = m
	t.position = Vector3(at.x + size * 0.5, 0.0, at.y + size * 0.5)
	t.custom_aabb = AABB(Vector3(-size * 0.5, -4.0, -size * 0.5), Vector3(size, 26.0, size))
	t.visibility_range_begin = from
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if size < 100.0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(t)
	if parent:
		t.visibility_parent = t.get_path_to(parent)
	return t


## A flat square of `k` x `k` cells round its middle, with a skirt that hides
## the cracks between two sizes.
static func _grid(k: int, s: float) -> ArrayMesh:
	var v := PackedVector3Array()
	var ix := PackedInt32Array()
	var h := k * s * 0.5
	var w := k + 3
	for j in w:
		for i in w:
			var edge := i == 0 or j == 0 or i == w - 1 or j == w - 1
			v.append(Vector3(clampf((i - 1) * s - h, -h, h), -2.5 if edge else 0.0, clampf((j - 1) * s - h, -h, h)))
	for j in w - 1:
		for i in w - 1:
			var a := j * w + i
			# the same way across as the physics has it (height_at)
			for q in [a, a + 1, a + w, a + 1, a + w + 1, a + w]:
				ix.append(q)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _water() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var any := false
	var s := 16.0
	var k := int(s / cell)
	for x in range(int(-half / s), int(half / s)):
		for z in range(int(-half / s), int(half / s)):
			var c0 := int((x * s + span) / cell)
			var r0 := int((z * s + span) / cell)
			var wet := false
			for j in range(0, k + 1):
				for i in range(0, k + 1):
					if relief[(r0 + j) * n + c0 + i] < water + 0.03:
						wet = true
						break
				if wet:
					break
			if not wet:
				continue
			any = true
			var a := Vector3(x * s, water, z * s)
			for q in [Vector3.ZERO, Vector3(s, 0, 0), Vector3(s, 0, s), Vector3.ZERO, Vector3(s, 0, s), Vector3(0, 0, s)]:
				st.add_vertex(a + q)
	if not any:
		return
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/ruins/city_water.gdshader")
	m.set_shader_parameter("relief", _tex)
	m.set_shader_parameter("noise", ZeinaProps.noise())
	m.set_shader_parameter("span", span)
	m.set_shader_parameter("step_", cell)
	var mi := MeshInstance3D.new()
	mi.name = "Marsh"
	mi.mesh = st.commit()
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# --- wrecks and trees ----------------------------------------------------------------------------------------

func _wrecks() -> void:
	var body := StaticBody3D.new()
	body.name = "CityWrecks"
	add_child(body)
	var i := 0
	for c: Array in city.get("cars", []):
		var car := ZeinaProps.car(c[0], c[1], c[2], i + 40)
		var b := Basis(Vector3.UP, float(c[6])) * Basis(Vector3.BACK, float(c[7])) * Basis(Vector3.RIGHT, float(c[8]))
		car.name = "Wreck%d" % i
		car.transform = Transform3D(b, Vector3(c[3], c[5], c[4]))
		add_child(car)
		for g: GeometryInstance3D in car.find_children("*", "GeometryInstance3D", true, false):
			g.visibility_range_end = 170.0
		var pick: bool = c[0] == "pickup"
		for q in [[Vector3(0, 0.55, 0), Vector3(4.5, 0.70, 1.75)], [Vector3(0.35 if pick else -0.25, 1.15, 0), Vector3(1.6 if pick else 2.1, 0.62, 1.4)]]:
			var sh := BoxShape3D.new()
			sh.size = q[1]
			var cs := CollisionShape3D.new()
			cs.shape = sh
			cs.transform = car.transform * Transform3D(Basis(), q[0])
			body.add_child(cs)
		i += 1


## Something still burns: columns of smoke over the town, from wrecks that
## have burnt out and from a few houses far off.
func _smoke() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = hash([seed_, "smoke"])
	var at: Array[Vector3] = []
	for c: Array in city.get("cars", []):
		if c[1] == "burnt":
			at.append(Vector3(c[3], float(c[5]) + 0.9, c[4]))
	for h: Dictionary in city.get("houses", []):
		if r.randf() < 0.12:
			at.append(Vector3(h["at"][0], float(h["at"][1]) + 3.2 * float(h["floors"]), h["at"][2]))
	var puffs := MultiMesh.new()                     # (their places are the shader's)
	puffs.transform_format = MultiMesh.TRANSFORM_3D
	puffs.mesh = QuadMesh.new()
	puffs.instance_count = 56
	for i in 56:
		puffs.set_instance_transform(i, Transform3D.IDENTITY)
	var n_ := 0
	while n_ < 6 and not at.is_empty():
		var p: Vector3 = at.pop_at(r.randi() % at.size())
		if Vector2(p.x - start.x, p.z - start.z).length() < 95.0:
			continue
		var m := ShaderMaterial.new()
		m.shader = preload("res://game/shooter/ruins/smoke_column.gdshader")
		m.set_shader_parameter("noise", ZeinaProps.noise())
		m.set_shader_parameter("id", r.randf() * 9.0)
		m.set_shader_parameter("tall", r.randf_range(70.0, 130.0))
		m.set_shader_parameter("wide", r.randf_range(0.8, 1.8))
		m.set_shader_parameter("lean", r.randf_range(0.45, 0.8))
		m.set_shader_parameter("thick", r.randf_range(0.8, 1.0))
		m.set_shader_parameter("sun", (Basis.from_euler(Vector3(deg_to_rad(-18.0), deg_to_rad(-129.0), 0.0)) * Vector3.BACK))
		var mi := MultiMeshInstance3D.new()
		mi.name = "Smoke%d" % n_
		mi.multimesh = puffs
		mi.material_override = m
		mi.position = p
		mi.custom_aabb = AABB(Vector3(-130, -2, -130), Vector3(260, 140, 260))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		add_child(mi)
		n_ += 1


func _trees() -> void:
	for t: Array in city.get("trees", []):
		var kind: String = t[0]
		var s := float(t[5])
		var b := (Basis(Vector3.UP, float(t[4])) * Basis(Vector3.RIGHT, float(t[6]))).scaled(Vector3.ONE * s)
		ZeinaProps.tree(self, kind, Transform3D(b, Vector3(t[1], t[3], t[2])), 34.0 if kind.begins_with("palm") else 40.0)

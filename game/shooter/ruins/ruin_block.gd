class_name RuinBlock
extends Node3D
## A block of ruined houses (tools/ruins): reads one .ruin file and stands it
## up: what is seen, what stops a man or a bullet (the walls, floors and heaps
## as they are drawn, and what the file adds: stairs to run on, furniture),
## the small pieces, and the places the loot may lie. The materials are shared
## by all blocks.
const GROUND := "res://game/art/third_party/polyhaven/ground/"
const PBR := "res://game/art/third_party/pbr/"
## How far off a piece is still drawn, by the first word of its name (metres).
const REACH := {"heap": 230.0, "power": 420.0, "water": 260.0, "dish": 200.0, "aerial": 200.0, "aircon": 120.0, "reeds": 130.0, "shrub": 90.0, "bush": 90.0, "chunk": 75.0, "stone": 34.0, "tin": 34.0, "bottle": 36.0,
	"cardboard": 50.0, "branch": 45.0, "grass": 45.0, "weed": 45.0, "rock": 80.0, "curtain": 70.0, "matla": 45.0, "bolster": 40.0, "cushion": 38.0, "rug": 60.0, "picture": 40.0, "wall": 40.0, "bulb": 40.0, "kettle": 36.0, "pot": 38.0,
	"fanpalm": 420.0, "bougain": 110.0, "shrubcard": 90.0, "agave": 70.0, "banana": 130.0, "tuftgrass": 60.0, "lounger": 90.0, "parasol": 170.0, "totem": 150.0, "mast": 320.0, "garden": 110.0, "bollard": 90.0, "towel": 30.0, "stool": 60.0, "spot": 45.0, "sapling": 150.0}
const STONES := ["stone_a", "stone_b", "stone_c", "tin", "bottle", "chunk_d", "chunk_f", "chunk_h", "cushion", "branch_a", "branch_b"]
static var _mats := {}
var head := {}
var apart := false                            # the larger town: what stands in a house is drawn from near it only, trees change with the distance
var solid: StaticBody3D
var drift: StaticBody3D
var doors: Array[RuinDoor] = []


static func _tex(n: String) -> Texture2D:
	return load(GROUND + n + ".jpg") as Texture2D


static func material(name_: String) -> Material:
	if _mats.has(name_):
		return _mats[name_]
	var m := ShaderMaterial.new()
	match name_:
		"Wall":
			m.shader = preload("res://game/shooter/ruins/ruin_wall.gdshader")
			for l in ["plaster_diff", "plaster_nh", "peeling_diff", "peeling_nh", "stained_diff", "cast_diff", "cast_nh"]:
				m.set_shader_parameter(l, _tex(l))
		"Floor":
			m.shader = preload("res://game/shooter/ruins/ruin_floor.gdshader")
			for l in ["tile_a", "tile_b", "tile_c"]:
				m.set_shader_parameter(l, _tex(l + "_diff"))
				m.set_shader_parameter(l + "_nh", _tex(l + "_nh"))
			for l in ["cast_diff", "cast_nh"]:
				m.set_shader_parameter(l, _tex(l))
		"Rubble", "Drift":
			m.shader = preload("res://game/shooter/ruins/ruin_heap.gdshader")
			m.set_shader_parameter("rubble_diff", _tex("rubble_diff"))
			m.set_shader_parameter("rubble_nh", _tex("rubble_nh"))
			m.set_shader_parameter("sand", name_ == "Drift")
		"Glass":
			m.shader = preload("res://game/shooter/town/window.gdshader")
		"Soot":
			m.shader = preload("res://game/shooter/ruins/ruin_soot.gdshader")
		"Trim":
			m.shader = preload("res://game/shooter/town/trim.gdshader")
		"Lattice":
			m.shader = preload("res://game/shooter/town/lattice.gdshader")
		"Tile":
			m.shader = preload("res://game/shooter/town/tiles.gdshader")
		"Vitre":
			m.shader = preload("res://game/shooter/town/vitre.gdshader")
		"Facade":
			m.shader = preload("res://game/shooter/town/facade.gdshader")
		"Grounds":
			m.shader = preload("res://game/shooter/town/grounds.gdshader")
			for l in ["flags", "slabs", "asphalt", "turf", "mud"]:
				m.set_shader_parameter(l + "_diff", _tex(l + "_diff"))
				m.set_shader_parameter(l + "_nh", _tex(l + "_nh"))
		"Basin":
			m.shader = preload("res://game/shooter/town/basin.gdshader")
		"Iron":
			m = (ZeinaProps.material("irongrey") as ShaderMaterial).duplicate()
			m.set_shader_parameter("base", Color(1, 1, 1))
			m.set_shader_parameter("foot", 0.0)
			m.set_shader_parameter("rough", 0.75)
			m.set_shader_parameter("dust", 0.7)
		"Pane":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.42, 0.50, 0.48, 0.34)
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s.roughness = 0.12
			s.metallic_specular = 0.7
			_mats[name_] = s
			return s
	if name_ in ["Floor", "Rubble", "Drift", "Grounds"]:
		m.set_shader_parameter("sand_diff", load(PBR + "aerial_beach_01_diff_2k.jpg"))
		m.set_shader_parameter("sand_nor", load(PBR + "aerial_beach_01_nor_gl_2k.png"))
	m.set_shader_parameter("noise", ZeinaProps.noise())
	_mats[name_] = m
	return m


## The file's arrays: {"head": the header, "raw": all bytes}.
static func read(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "RUIN":
		return {}
	var nh := f.get_32()
	var nr := f.get_32()
	var nz := f.get_32()
	var h: Dictionary = JSON.parse_string(f.get_buffer(nh).get_string_from_utf8())
	return {"head": h, "raw": f.get_buffer(nz).decompress(nr, FileAccess.COMPRESSION_ZSTD) if nr > 0 else PackedByteArray()}


static func _cut(raw: PackedByteArray, at: Array) -> PackedByteArray:
	return raw.slice(int(at[0]), int(at[0]) + int(at[1]))


## `far`: how it looks from farther off (tools/ruins/lods.py), with the corners that only this needs.
static func arrays(raw: PackedByteArray, s: Dictionary, far := {}) -> Array:
	var x: Dictionary = (far["head"] as Dictionary).get(s["name"], {}) if not far.is_empty() else {}
	var get := func(k: String) -> PackedByteArray:
		var d := _cut(raw, s[k])
		if x.has(k):
			d.append_array(_cut(far["raw"], x[k]))
		return d
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = get.call("P").to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = get.call("N").to_vector3_array()
	a[Mesh.ARRAY_TANGENT] = get.call("G").to_float32_array()
	a[Mesh.ARRAY_TEX_UV] = get.call("UV").to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2] = get.call("U2").to_vector2_array()
	a[Mesh.ARRAY_COLOR] = get.call("C").to_color_array()
	a[Mesh.ARRAY_CUSTOM0] = get.call("M")
	a[Mesh.ARRAY_INDEX] = _cut(raw, s["T"]).to_int32_array()
	return a


## Godot itself takes the coarsest drawing that shows no difference from where one stands.
static func mesh_of(raw: PackedByteArray, s: Dictionary, far := {}) -> ArrayMesh:
	var m := ArrayMesh.new()
	var lods := {}
	if not far.is_empty() and far["head"].has(s["name"]):
		for l: Array in far["head"][s["name"]]["at"]:
			var t := _cut(far["raw"], [l[1], l[2]]).to_int32_array()
			lods[float(l[0])] = t if not t.is_empty() else PackedInt32Array([0, 0, 0])
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays(raw, s, far), [], lods, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## The coarser drawings that lie beside a file, {} if there are none.
static func lods_of(path: String) -> Dictionary:
	var p := path.get_basename() + ".lod"
	return read(p) if FileAccess.file_exists(p) else {}


## What the loot, the doors and the walkers need lies in `head`.
func stand(path: String) -> bool:
	var d := read(path)
	if d.is_empty():
		push_warning("No ruins in " + path)
		return false
	head = d["head"]
	var raw: PackedByteArray = d["raw"]
	var far := lods_of(path)
	var baked: ImageTexture
	if head.has("light"):
		var l: Array = head["light"]
		baked = ImageTexture.create_from_image(Image.create_from_data(int(l[0]), int(l[1]), false, Image.FORMAT_RGBA8, _cut(raw, l[2])))
	var faces := _cut(raw, head["solid"]).to_vector3_array()
	for s: Dictionary in head["surfaces"]:
		var mi := MeshInstance3D.new()
		mi.name = s["name"]
		mi.mesh = mesh_of(raw, s, far)
		if s["name"] in ["Wall", "Floor", "Rubble"]:
			faces.append_array(mi.mesh.get_faces())
		var m := material(s["name"])
		if baked and s["name"] in ["Wall", "Floor", "Drift"]:
			m = m.duplicate()
			(m as ShaderMaterial).set_shader_parameter("baked", baked)
			(m as ShaderMaterial).set_shader_parameter("lit", true)
		mi.material_override = m
		match String(s["name"]):
			"Iron":
				mi.visibility_range_end = 120.0
			"Pane":
				mi.visibility_range_end = 90.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"Soot", "Facade", "Grounds", "Basin":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"Drift":
				mi.visibility_range_end = 130.0
		add_child(mi)
	for p: Array in head.get("props", []):
		if String(p[0]).begins_with("heap_"):
			faces.append_array(_place(p) * _mound(p[0]))
	solid = _body("Ruins", faces)
	drift = _body("RuinSand", _cut(raw, head["sand"]).to_vector3_array())
	if drift:
		drift.add_to_group("sand")
	_pieces()
	for q: Dictionary in head.get("doors", []):
		var n := RuinDoor.hang(q)
		add_child(n)
		doors.append(n)
	return true


## How the doors hang when the game begins: the same for the same seed.
func hang(seed_: int) -> void:
	for i in doors.size():
		var d := doors[i]
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed_, name, i])
		var u := rng.randf()
		match d.kind:
			"street":
				d.stand(0.0 if u < 0.30 else (rng.randf_range(0.25, 0.6) if u < 0.55 else rng.randf_range(0.8, 1.0)), rng.randi())
			"room":
				if u < 0.24:
					d.gone = true
				d.stand(0.0 if u > 0.88 else rng.randf_range(0.30, 1.0), rng.randi())
			"wardrobe":
				d.stand(0.0 if u < 0.7 else rng.randf_range(0.1, 1.0), rng.randi())
			_:
				d.stand(0.0 if u < 0.75 else 1.0, rng.randi())


func _body(n: String, faces: PackedVector3Array) -> StaticBody3D:
	if faces.is_empty():
		return null
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(faces)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	var b := StaticBody3D.new()
	b.name = n
	b.add_child(cs)
	add_child(b)
	return b


## A heap stops a man with its mound, not with every block in it.
static var _mounds := {}
static func _mound(n: String) -> PackedVector3Array:
	if not _mounds.has(n):
		var a := ZeinaProps.mesh(n).surface_get_arrays(0)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var out := PackedVector3Array()
		for i: int in a[Mesh.ARRAY_INDEX]:
			out.append(v[i])
		_mounds[n] = out
	return _mounds[n]


## What one walks on and into, for the ways of the dead.
func faces() -> Array[PackedVector3Array]:
	var out: Array[PackedVector3Array] = []
	for b in [solid, drift]:
		if b:
			out.append(((b.get_child(0) as CollisionShape3D).shape as ConcavePolygonShape3D).get_faces())
	return out


static func _place(p: Array) -> Transform3D:
	var b := Basis(Vector3.UP, float(p[2])) * Basis(Vector3.RIGHT, float(p[5])) * Basis(Vector3.BACK, float(p[6]))
	var at: Array = p[1]
	var s := Vector3(p[3][0], p[3][1], p[3][2]) if p[3] is Array else Vector3.ONE * float(p[3])
	return Transform3D(b * Basis.from_scale(s), Vector3(at[0], at[1], at[2]))


## Pieces of one kind in one draw call: [name, place, yaw, size, tint, pitch, roll].
func _pieces() -> void:
	var by := {}
	for p: Array in head.get("props", []):
		var key := String(p[0])
		if apart:
			if key.ends_with("_near"):
				ZeinaProps.tree(self, key.trim_suffix("_near"), _place(p))
				continue
			if p[4].size() > 3 and float(p[4][3]) < 1.0:
				key += "|%d|%d" % [floori(p[1][0] / 16.0), floori(p[1][2] / 16.0)]
			else:
				key += "#%d#%d" % [floori(p[1][0] / 32.0), floori(p[1][2] / 32.0)]
		if not by.has(key):
			by[key] = [[] as Array[Transform3D], []]
		by[key][0].append(_place(p))
		var t: Array = p[4]
		by[key][1].append(Color(t[0], t[1], t[2], t[3] if t.size() > 3 else 1.0))
	for key: String in by:
		var n := key.get_slice("|", 0).get_slice("#", 0)
		var places: Array[Transform3D] = []
		places.assign(by[key][0])
		var small := ZeinaProps.scatter(self, n, places, by[key][1], 0.0)
		if small:
			small.visibility_range_end = REACH.get(n.get_slice("_", 0), 95.0)
			if "|" in key:
				small.visibility_range_end = 34.0 if n not in STONES else 20.0
				small.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

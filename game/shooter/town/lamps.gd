class_name Lamps
extends RefCounted
## A landmark's lamps, when the game is played at night (-- night). Their
## light has been worked out beforehand (tools/town/night.py, night.bin): a
## sheet for its walls and its land, a box of cells for what stands in the open
## air, and ribbons for the lamps themselves. No wall is lit by one of Godot's
## own lights, so there can be as many lamps as the building really has. Only
## who walks there has a few real ones, which nothing else sees.
const PEOPLE := 1 << 9                     # their layer (RoomLight.LAYER)
static var lit := OS.get_cmdline_user_args().has("night")          # is it night? (Look.light goes by it, too)
var head := {}
var sheet: ImageTexture
var _raw := PackedByteArray()
var _mats := {}


## The lamps of the landmark in `dir`; null by day, or where nobody has worked them out.
static func of(dir: String) -> Lamps:
	var path := dir.path_join("night.bin")
	if not lit or not FileAccess.file_exists(path):
		return null
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "NITE":
		return null
	var nh := f.get_32()
	var nr := f.get_32()
	var nz := f.get_32()
	var l := Lamps.new()
	l.head = JSON.parse_string(f.get_buffer(nh).get_string_from_utf8())
	l._raw = f.get_buffer(nz).decompress(nr, FileAccess.COMPRESSION_ZSTD)
	var s: Array = l.head["sheet_size"]
	l.sheet = ImageTexture.create_from_image(Image.create_from_data(int(s[0]), int(s[1]), false, Image.FORMAT_RGBA8, l._part("sheet")))
	l._fill_air()
	return l


func _part(k: String) -> PackedByteArray:
	return _raw.slice(int(head[k][0]), int(head[k][0]) + int(head[k][1]))


## A surface's material with the sheet in it: the same for all of the landmark's files.
func material(name_: String) -> Material:
	if not _mats.has(name_):
		var m := RuinBlock.material(name_)
		if m is ShaderMaterial and name_ in ["Wall", "Floor", "Trim", "Lattice", "Tile", "Vitre", "Facade", "Grounds", "Basin"]:
			m = m.duplicate()
			(m as ShaderMaterial).set_shader_parameter("lamps", sheet)
			(m as ShaderMaterial).set_shader_parameter("lamps_on", true)
		_mats[name_] = m
	return _mats[name_]


static var air: ImageTexture3D
func _fill_air() -> void:
	var n: Array = head["air_size"]
	var b: Array = head["air_box"]
	var raw := _part("air")
	var one := int(n[0]) * int(n[1]) * 4
	var slices: Array[Image] = []
	for i in int(n[2]):
		slices.append(Image.create_from_data(int(n[0]), int(n[1]), false, Image.FORMAT_RGBA8, raw.slice(i * one, (i + 1) * one)))
	air = ImageTexture3D.new()
	air.create(Image.FORMAT_RGBA8, int(n[0]), int(n[1]), int(n[2]), false, slices)
	RenderingServer.global_shader_parameter_set("lamp_air", air)
	RenderingServer.global_shader_parameter_set("lamp_box", Vector4(b[0], b[1], b[2], b[3]))
	RenderingServer.global_shader_parameter_set("lamp_size", Vector4(n[0], n[1], n[2], 0))


## The lamps' light on people: small ones without shadows, near by only.
func lights() -> Node3D:
	var n := Node3D.new()
	n.name = "LampLight"
	var a := _part("light").to_float32_array()
	for i in range(0, a.size(), 8):
		var l := OmniLight3D.new()
		l.position = Vector3(a[i], a[i + 1], a[i + 2])
		l.omni_range = a[i + 3]
		l.omni_attenuation = 2.0
		l.light_color = Color(a[i + 4], a[i + 5], a[i + 6])
		l.light_energy = a[i + 7]
		l.light_specular = 0.3
		l.light_cull_mask = PEOPLE
		l.shadow_enabled = false
		l.distance_fade_enabled = true
		l.distance_fade_begin = 26.0
		l.distance_fade_length = 8.0
		n.add_child(l)
	return n


## The lamps as one sees them, all in one piece.
func glow() -> MeshInstance3D:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _part("glow_at").to_vector3_array()
	a[Mesh.ARRAY_NORMAL] = _part("glow_way").to_vector3_array()
	a[Mesh.ARRAY_TEX_UV] = _part("glow_uv").to_vector2_array()
	a[Mesh.ARRAY_TEX_UV2] = _part("glow_long").to_vector2_array()
	a[Mesh.ARRAY_CUSTOM0] = _part("glow_col").to_float32_array()
	a[Mesh.ARRAY_INDEX] = _part("glow_tri").to_int32_array()
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var mi := MeshInstance3D.new()
	mi.name = "Glow"
	mi.mesh = m
	var s := ShaderMaterial.new()
	s.shader = preload("res://game/shooter/town/glow.gdshader")
	mi.material_override = s
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.extra_cull_margin = 2.0
	return mi

class_name TownPiece
extends Node3D
## 256 m of the larger town as tools/town/piece.py wrote it: its ground, and
## its blocks of 64 m, the near ones in full (rooms, furniture, what stops a
## man), the others as shapes. walk(eye) keeps that so as one goes.
const DIR := "res://game/shooter/town/pieces/"
var info := {}
var full := 70.0                             # a block nearer than this is there in full, metres from its edge
var _dir := ""
var _near := {}
var _far := {}
var _busy := {}                              # block -> the thread's task that reads it


static func open(name_: String) -> TownPiece:
	var p := TownPiece.new()
	p.name = "Piece_" + name_
	p._dir = DIR + name_ + "/"
	p.info = JSON.parse_string(FileAccess.get_file_as_string(p._dir + "piece.json"))
	return p


func _ready() -> void:
	_ground()
	for b: Array in info["blocks"]:
		var f := _dir + "far_%d_%d.ruin" % [b[0], b[1]]
		if not FileAccess.file_exists(f):
			continue
		var n := Node3D.new()
		var d := RuinBlock.read(f)
		for s: Dictionary in d["head"]["surfaces"]:
			var mi := MeshInstance3D.new()
			mi.mesh = RuinBlock.mesh_of(d["raw"], s)
			mi.material_override = RuinBlock.material(s["name"])
			n.add_child(mi)
		add_child(n)
		_far[Vector2i(b[0], b[1])] = n


func gap(k: Vector2i, eye: Vector3) -> float:
	var b := float(info["block"])
	var c := Vector2(float(info["x"]) + (k.x + 0.5) * b, float(info["z"]) + (k.y + 0.5) * b)
	var d := (Vector2(eye.x, eye.z) - c).abs() - Vector2.ONE * b / 2
	return d.max(Vector2.ZERO).length()


## At most one block a call is stood up or taken down. Returns whether all is as it should be.
func walk(eye: Vector3) -> bool:
	var best := Vector2i(-1, -1)
	for b: Array in info["blocks"]:
		var k := Vector2i(b[0], b[1])
		var g := gap(k, eye)
		if _near.has(k):
			if g > full + 25.0:
				_near[k].queue_free()
				_near.erase(k)
				if _far.has(k):
					_far[k].visible = true
				return false
		elif g < full and (best.x < 0 or g < gap(best, eye)):
			best = k
	if best.x < 0:
		return true
	var n := RuinBlock.new()
	n.apart = true
	n.name = "Near_%d_%d" % [best.x, best.y]
	add_child(n)
	n.stand(_dir + "near_%d_%d.ruin" % [best.x, best.y])
	n.hang(5)
	_near[best] = n
	if _far.has(best):
		_far[best].visible = false
	return false


func _ground() -> void:
	var n := int(float(info["size"]) / 2) + 1
	var h := FileAccess.get_file_as_bytes(_dir + "ground.bin").to_float32_array()
	var v := PackedVector3Array()
	var nn := PackedVector3Array()
	var t := PackedInt32Array()
	var uv := PackedVector2Array()
	for j in n:
		for i in n:
			v.append(Vector3(float(info["x"]) + i * 2.0, h[j * n + i], float(info["z"]) + j * 2.0))
			nn.append(Vector3(h[j * n + maxi(i - 1, 0)] - h[j * n + mini(i + 1, n - 1)], 4.0, h[maxi(j - 1, 0) * n + i] - h[mini(j + 1, n - 1) * n + i]).normalized())
			uv.append(Vector2(i, j) / (n - 1))
			if i < n - 1 and j < n - 1:
				var a := j * n + i
				t.append_array([a, a + 1, a + n + 1, a, a + n + 1, a + n])
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = nn
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = t
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = m
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://game/shooter/town/town_ground.gdshader")
	var im := Image.new()
	im.load_png_from_buffer(FileAccess.get_file_as_bytes(_dir + "ground.png"))
	im.generate_mipmaps()
	mat.set_shader_parameter("mask", ImageTexture.create_from_image(im))
	mat.set_shader_parameter("noise", ZeinaProps.noise())
	for q in ["asphalt_diff", "asphalt_nh", "shells_diff", "shells_nh"]:
		mat.set_shader_parameter(q, RuinBlock._tex(q))
	mat.set_shader_parameter("sand_diff", load(RuinBlock.PBR + "aerial_beach_01_diff_2k.jpg"))
	mat.set_shader_parameter("sand_nor", load(RuinBlock.PBR + "aerial_beach_01_nor_gl_2k.png"))
	mi.material_override = mat
	mi.create_trimesh_collision()
	mi.get_child(0).add_to_group("sand")
	add_child(mi)

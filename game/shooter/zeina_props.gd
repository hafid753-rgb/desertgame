class_name ZeinaProps
## The district's props and trees: Poly Haven's CC0 models as slimmed by
## tools/zeina/slim.py and trees.py (props.glb, trees.glb, props.json), with
## the materials put together here. mesh("tyre") is ready to place; scatter()
## draws many of one kind in a single call.
const DIR := "res://game/art/third_party/polyhaven/"
const LEAF := {
	"street_tree_leaves": {"diff": "street_tree_leaves_diff.png", "sway": 0.035, "through": 0.6, "dust": 0.12, "tint": Color(0.86, 0.96, 0.66)},
	"bush_leaves": {"diff": "bush_leaves_diff.png", "sway": 0.02, "through": 0.45, "dust": 0.26, "tint": Color(0.88, 0.95, 0.68)},
	"reed": {"blade": true, "sway": 0.16, "through": 0.5, "dust": 0.08},
	"palm_leaf": {"blade": true, "sway": 0.10, "through": 0.55, "dust": 0.20},
	"palm_card": {"diff": "palm_card_diff.png", "blade": true, "sway": 0.10, "through": 0.5, "dust": 0.20, "cut": 0.38},
	"fan_palm": {"diff": "fan_palm_diff.png", "blade": true, "sway": 0.09, "through": 0.5, "dust": 0.20, "cut": 0.42},
	"bougain": {"diff": "bougain_diff.png", "blade": true, "sway": 0.03, "through": 0.55, "dust": 0.10, "cut": 0.42},
	"leaf_pale": {"diff": "leaf_pale_diff.png", "blade": true, "sway": 0.03, "through": 0.4, "dust": 0.20, "cut": 0.40},
}
## The street's own pieces (tools/zeina/made.py, made.glb): a texture set, or a
## plain colour; the pieces' vertex colours tint them.
const MADE := {
	"concrete": {"set": "ground/cast", "rough": 0.92, "dust": 0.5}, "broken": {"set": "ground/shells", "rough": 0.96, "base": Color(0.86, 0.86, 0.86), "dust": 0.35},
	"kerb": {"set": "ground/cast", "rough": 0.9, "paint": 1.0, "dust": 0.45, "foot": 0.10}, "trim": {"set": "ground/plaster", "rough": 0.9, "base": Color(1.5, 1.48, 1.42), "dust": 0.35, "foot": 0.0},
	"steel": {"base": Color(0.36, 0.37, 0.36), "metal": 0.55, "rough": 0.52, "dust": 0.3}, "lampglass": {"base": Color(0.80, 0.80, 0.74), "rough": 0.25, "dust": 0.2}, "tank": {"base": Color(0.055, 0.06, 0.066), "rough": 0.48, "dust": 0.5},
	"alu": {"base": Color(0.60, 0.61, 0.60), "metal": 0.8, "rough": 0.42, "dust": 0.25, "foot": 0.0}, "glass": {"base": Color(0.045, 0.065, 0.072), "rough": 0.10, "dust": 0.22, "foot": 0.0}, "irongrey": {"base": Color(0.12, 0.115, 0.11), "metal": 0.3, "rough": 0.6, "dust": 0.3, "foot": 0.0},
	"shutter": {"base": Color(1, 1, 1), "rough": 0.62, "dust": 0.35, "foot": 0.0}, "plain": {"base": Color(1, 1, 1), "rough": 0.7, "dust": 0.12, "foot": 0.0}, "signboard": {"base": Color(1, 1, 1), "rough": 0.7, "dust": 0.25, "foot": 0.0}, "rope": {"base": Color(0.42, 0.34, 0.22), "rough": 0.95, "dust": 0.2, "foot": 0.0},
	"bark": {"set": "tex/street_tree_bark", "rough": 0.95, "dust": 0.3, "foot": 0.25, "base": Color(1.25, 1.2, 1.1)}, "sack": {"set": "tex/m_sack", "rough": 0.96, "dust": 0.45, "foot": 0.3}, "planks": {"set": "tex/m_planks", "rough": 0.88, "dust": 0.4, "foot": 0.0, "base": Color(1.5, 1.38, 1.2)},
	"container": {"set": "tex/m_container", "rough": 0.6, "dust": 0.45, "foot": 0.5}, "iron": {"set": "tex/m_iron", "rough": 0.6, "metal": 0.4, "dust": 0.5, "foot": 0.0}, "blue": {"set": "tex/m_blue", "rough": 0.6, "dust": 0.45, "foot": 0.4}, "rust": {"set": "tex/m_rust", "rough": 0.85, "metal": 0.2, "dust": 0.3, "foot": 0.0},
	"carplain": {"base": Color(1, 1, 1), "rough": 0.6, "dust": 0.45, "foot": 0.5}, "carplain_dark": {"base": Color(0.055, 0.05, 0.045), "rough": 0.85, "dust": 0.35, "foot": 0.0}, "carmirror": {"base": Color(0.55, 0.57, 0.58), "metal": 1.0, "rough": 0.1, "dust": 0.3, "foot": 0.0}, "carlamp": {"base": Color(0.82, 0.83, 0.80), "metal": 0.3, "rough": 0.12, "dust": 0.25, "foot": 0.0},
	"white": {"set": "tex/m_white", "rough": 0.6, "dust": 0.3, "foot": 0.0}, "check": {"set": "tex/m_check", "rough": 0.95, "dust": 0.25, "foot": 0.0}, "check2": {"set": "tex/m_check2", "rough": 0.95, "dust": 0.25, "foot": 0.0}, "canvas": {"set": "tex/m_canvas", "rough": 0.96, "dust": 0.3, "foot": 0.35},
	"damask": {"set": "tex/m_damask", "rough": 0.95, "dust": 0.55, "foot": 0.0, "base": Color(1.25, 1.25, 1.25)}, "rug": {"set": "tex/m_rug", "rough": 0.98, "dust": 0.62, "foot": 0.0},
	"h_linen": {"set": "tex/h_linen", "rough": 0.96, "dust": 0.34, "foot": 0.0}, "h_velvet": {"set": "tex/h_velvet", "rough": 0.92, "dust": 0.34, "foot": 0.10}, "h_leather": {"set": "tex/h_leather", "rough": 0.55, "dust": 0.32, "foot": 0.06}, "h_weave": {"set": "tex/h_weave", "rough": 0.96, "dust": 0.34, "foot": 0.0},
	"h_walnut": {"set": "tex/h_walnut", "rough": 0.48, "dust": 0.34, "foot": 0.08}, "h_marble": {"set": "tex/h_marble", "rough": 0.24, "dust": 0.30, "foot": 0.06}, "h_floor": {"set": "tex/h_floor", "rough": 0.22, "dust": 0.42, "foot": 0.0}, "h_carpet": {"set": "tex/h_carpet", "rough": 0.98, "dust": 0.40, "foot": 0.0}, "h_parquet": {"set": "tex/h_parquet", "rough": 0.42, "dust": 0.42, "foot": 0.0},
	"h_rattan": {"set": "tex/h_rattan", "png": true, "cutoff": 0.5, "rough": 0.8, "dust": 0.3, "foot": 0.0}, "h_rope": {"base": Color(1, 1, 1), "rough": 0.95, "dust": 0.25, "foot": 0.0}, "h_shade": {"set": "tex/h_linen", "rough": 0.95, "dust": 0.3, "foot": 0.0, "glow": 0.06}, "h_bulb": {"base": Color(1, 1, 1), "rough": 0.3, "dust": 0.1, "foot": 0.0, "glow": 2.6},
	"brass": {"base": Color(0.74, 0.52, 0.25), "metal": 0.92, "rough": 0.36, "dust": 0.25, "foot": 0.0}, "gloss": {"base": Color(1, 1, 1), "rough": 0.14, "dust": 0.22, "foot": 0.0}, "mirror": {"base": Color(0.52, 0.55, 0.56), "metal": 1.0, "rough": 0.08, "dust": 0.38, "foot": 0.0},
	"carpet": {"set": "tex/m_carpet", "rough": 0.98, "dust": 0.35, "foot": 0.0, "base": Color(2.0, 1.7, 1.5)}, "block": {"set": "tex/m_block", "rough": 0.95, "dust": 0.4, "foot": 0.2},
}
static var _meshes := {}
static var _mats := {}
static var _meta := {}
static var _noise: NoiseTexture2D


static func here() -> bool:
	return ResourceLoader.exists(DIR + "props.glb")


static func noise() -> NoiseTexture2D:
	if _noise == null:
		_noise = NoiseTexture2D.new()
		var n := FastNoiseLite.new()
		n.frequency = 0.02
		n.fractal_octaves = 5
		n.seed = 5
		_noise.noise = n
		_noise.seamless = true
		_noise.generate_mipmaps = true
	return _noise


static func _tex(f: String) -> Texture2D:
	return load(DIR + "tex/" + f) as Texture2D


static func material(name_: String) -> Material:
	if _mats.has(name_):
		return _mats[name_]
	if name_ == "heap":
		return RuinBlock.material("Rubble")
	var m := ShaderMaterial.new()
	if LEAF.has(name_):
		var l: Dictionary = LEAF[name_]
		m.shader = preload("res://game/shooter/zeina_leaf.gdshader")
		m.set_shader_parameter("textured", l.has("diff"))
		if l.has("diff"):
			m.set_shader_parameter("diff", _tex(l["diff"]))
		for k in ["blade", "sway", "through", "dust", "tint", "cut"]:
			if l.has(k):
				m.set_shader_parameter(k, l[k])
	elif name_ == "h_blot":
		m.shader = preload("res://game/shooter/zeina_blot.gdshader")
	elif name_ == "carglass":
		m.shader = preload("res://game/shooter/zeina_carglass.gdshader")
	elif name_ in ["car_saloon", "car_pickup"]:
		m.shader = preload("res://game/shooter/zeina_car.gdshader")
		m.set_shader_parameter("diff", _tex(name_ + "_diff.png"))
		m.set_shader_parameter("nor", _tex(name_ + "_nor.jpg"))
		m.set_shader_parameter("mask", _tex(name_ + "_mask.jpg"))
		m.set_shader_parameter("rust_diff", _tex("m_rust_diff.jpg"))
	elif MADE.has(name_):
		var e: Dictionary = MADE[name_]
		m.shader = preload("res://game/shooter/zeina_prop.gdshader")
		if e.has("set"):
			m.set_shader_parameter("diff", load(DIR + String(e["set"]) + ("_diff.png" if e.has("png") else "_diff.jpg")))
			m.set_shader_parameter("nor", load(DIR + String(e["set"]) + ("_nh.jpg" if String(e["set"]).begins_with("ground/") else "_nor.jpg")))
		m.set_shader_parameter("metal", float(e.get("metal", 0.0)))
		for k in ["rough", "dust", "foot", "paint", "base", "cutoff", "glow"]:
			if e.has(k):
				m.set_shader_parameter(k, e[k])
	else:
		if _meta.is_empty():
			_meta = JSON.parse_string(FileAccess.get_file_as_string(DIR + "props.json"))
			for f in ["furniture.json", "hotel_props.json"]:
				if FileAccess.file_exists(DIR + f):
					_meta.merge(JSON.parse_string(FileAccess.get_file_as_string(DIR + f)))
		m.shader = preload("res://game/shooter/zeina_prop.gdshader")
		if name_ == "street_tree_bark" or name_ == "palm_trunk":
			m.set_shader_parameter("diff", _tex(name_ + "_diff.jpg"))
			m.set_shader_parameter("nor", _tex(name_ + "_nor.jpg"))
			m.set_shader_parameter("metal", 0.0)
			m.set_shader_parameter("dust", 0.25)
			m.set_shader_parameter("foot", 0.6)
			if name_ == "palm_trunk":
				m.set_shader_parameter("base", Color(0.80, 0.68, 0.55))
		else:
			var e: Dictionary = _meta.get(name_, {})
			for k in ["diff", "arm", "nor"]:
				if e.has(k):
					m.set_shader_parameter(k, _tex(e[k]))
			if not e.has("arm"):
				m.set_shader_parameter("metal", float(e.get("metal", 0.0)))
				m.set_shader_parameter("rough", float(e.get("rough", 0.8)))
			if e.has("dust"):
				m.set_shader_parameter("dust", float(e["dust"]))
			if e.has("color") and not e.has("diff"):
				m.set_shader_parameter("base", Color(e["color"][0], e["color"][1], e["color"][2]))
	m.set_shader_parameter("noise", noise())
	_mats[name_] = m
	return m


static func mesh(name_: String) -> Mesh:
	if _meshes.is_empty():
		for f in ["props.glb", "trees.glb", "made.glb", "cars.glb", "furniture.glb", "inside.glb", "ruin_plants.glb", "hotel.glb", "hotel_props.glb", "garden.glb"]:
			if not ResourceLoader.exists(DIR + f):
				continue
			var root := (load(DIR + f) as PackedScene).instantiate()
			for n in root.find_children("*", "MeshInstance3D", true, false):
				_meshes[String(n.name)] = (n as MeshInstance3D).mesh
			root.free()
	var m: Mesh = _meshes.get(name_)
	if m and not m.has_meta("dressed"):
		for s in m.get_surface_count():
			var src := m.surface_get_material(s)
			m.surface_set_material(s, material(src.resource_name if src else ""))
		m.set_meta("dressed", true)
		m.set_meta("kind", name_)
	return m


static func names() -> Array:
	mesh("")
	return _meshes.keys()


## Many of one kind in one draw call; tints may be empty.
static func scatter(parent: Node3D, name_: String, places: Array[Transform3D], tints: Array = [], reach := 0.0) -> MultiMeshInstance3D:
	var me := mesh(name_)
	if me == null or places.is_empty():
		return null
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = me
	mm.instance_count = places.size()
	for i in places.size():
		mm.set_instance_transform(i, places[i])
		mm.set_instance_color(i, tints[i] if i < tints.size() else Color.WHITE)
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.name = name_
	if reach > 0.0:
		n.visibility_range_end = reach
		n.visibility_range_end_margin = reach * 0.1
		n.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	parent.add_child(n)
	return n


## One piece by itself. Where there are few of a kind this is cheaper than a
## MultiMesh: Godot draws all of a kind that are in the picture in one go of its
## own accord (automatic instancing), and each is left out, hidden behind a wall
## or drawn coarser by its own place.
static func one(parent: Node3D, name_: String, place: Transform3D, tint := Color.WHITE, reach := 0.0) -> MeshInstance3D:
	var me := mesh(name_)
	if me == null:
		return null
	var n := MeshInstance3D.new()
	n.mesh = me
	n.name = name_
	n.transform = place
	n.visibility_range_end = reach
	if tint != Color.WHITE:
		n.set_instance_shader_parameter("own", Vector4(tint.r, tint.g, tint.b, tint.a))
	parent.add_child(n)
	return n


## A tree with its far stand-in beyond `swap` metres.
static func tree(parent: Node3D, kind: String, at: Transform3D, swap := 38.0) -> void:
	# (the near one's shadow is thrown by the light far one: a quarter of the triangles)
	for t in [["_near", 0.0, swap], ["_far", swap, 0.0], ["_far", 0.0, swap]]:
		var me := mesh(kind + t[0])
		if me == null:
			continue
		var n := MeshInstance3D.new()
		if t[0] == "_near":
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif t[1] == 0.0:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		n.mesh = me
		n.transform = at
		n.visibility_range_begin = t[1]
		n.visibility_range_end = t[2]
		n.visibility_range_begin_margin = 3.0 if t[1] > 0.0 else 0.0
		n.visibility_range_end_margin = 3.0 if t[2] > 0.0 else 0.0
		parent.add_child(n)


# --- cars -------------------------------------------------------------------------------------

## paint: [upper, lower, belt height (-1 = one colour)]
const PAINTS := {
	"white": [Color("d9d6cc"), Color("d9d6cc"), -1.0], "cream": [Color("cdb98f"), Color("cdb98f"), -1.0], "blue": [Color("3a5f86"), Color("3a5f86"), -1.0], "green": [Color("4d6b52"), Color("4d6b52"), -1.0],
	"red": [Color("8f2f27"), Color("8f2f27"), -1.0], "sand": [Color("a08a62"), Color("a08a62"), -1.0], "taxi": [Color("d8b13c"), Color("2f6a45"), 0.79], "burnt": [Color("5a4a40"), Color("5a4a40"), -1.0],
}
const WHEELS := {"saloon": [1.315, -1.325, 0.305, 0.765, 1.0], "pickup": [1.42, -1.42, 0.390, 0.765, 1.29]}      # front x, rear x, radius, half track, wheel scale


const HOOD := Vector3(1.215, 1.062, 0.0)        # the pickup's bonnet hangs on its back edge


## A car standing on the ground at the node's origin, its nose along +X.
## state: dusty, stripped (no wheels, on blocks), wreck (burnt out, on its rims), clean.
static func car(kind: String, paint := "white", state := "dusty", seed_ := 1) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ * 7919 + hash(kind)
	kind = "saloon" if kind == "sedan" else kind
	var root := Node3D.new()
	var w: Array = WHEELS[kind]
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	var burnt := state == "wreck"
	var dust: float = {"dusty": rng.randf_range(0.55, 0.85), "stripped": 0.9, "wreck": 0.55, "clean": 0.22}[state]
	var rust: float = {"dusty": rng.randf_range(0.30, 0.55), "stripped": 0.72, "wreck": 1.0, "clean": 0.22}[state]
	var p: Array = PAINTS[paint]
	if _soot == null:
		_soot = (material("carplain_dark") as ShaderMaterial).duplicate() as ShaderMaterial
		_soot.set_shader_parameter("base", Color(0.10, 0.075, 0.06))
	var parts := [["car_" + kind, Vector3.ZERO]]
	if kind == "pickup":
		parts += [["car_pickup_hood", HOOD], ["car_pickup_door_l", Vector3(0.985, 0.78, -0.80)], ["car_pickup_door_r", Vector3(0.985, 0.78, 0.80)], ["car_pickup_steering", Vector3(0.62, 1.10, -0.36)]]
		if not burnt and rng.randf() < 0.6:
			parts.append(["car_pickup_bar", Vector3.ZERO])
	if paint == "taxi":
		parts.append(["car_taxi_sign", Vector3(-0.25, 1.392 if kind == "saloon" else 1.70, 0)])
	for q in parts:
		var n := MeshInstance3D.new()
		n.name = q[0]
		n.mesh = mesh(q[0])
		n.position = q[1]
		for i in n.mesh.get_surface_count():
			var src := n.mesh.surface_get_material(i)
			if src == material("car_" + kind):
				n.set_instance_shader_parameter("paint", _linear(p[0]))
				n.set_instance_shader_parameter("paint2", _linear(p[1]))
				n.set_instance_shader_parameter("wear", Vector4(p[2], rust, dust, 1.0 if burnt else 0.0))
			elif src == material("carglass"):
				n.set_instance_shader_parameter("pane", dust * 0.85)
				if burnt or (state == "stripped" and rng.randf() < 0.7):
					n.set_surface_override_material(i, _nothing())
			elif burnt and src in [material("carplain"), material("carmirror")]:
				n.set_surface_override_material(i, _soot)
		body.add_child(n)
	var drop := 0.0
	if burnt:
		drop = 0.115 * float(w[4])
	elif state == "stripped":
		drop = -0.045
	body.position.y = -drop
	if burnt:
		body.rotation = Vector3(rng.randf_range(-0.02, 0.02), 0, rng.randf_range(-0.02, 0.02))
	for fx in 2:
		for s in [-1, 1]:
			if state == "stripped":
				if fx == 0 or s < 0:
					for h in 2:
						_part(root, "chunk_g", Vector3(float(w[fx]) - signf(w[fx]) * 0.55, 0.20 * h * 0.0 + 0.0, s * 0.55), rng.randf_range(-0.3, 0.3))
				continue
			var at := Vector3(w[fx], 0, float(w[3]) * s)
			var hub := Node3D.new()
			hub.name = "Wheel%s%s" % ["F" if fx == 0 else "R", "L" if s < 0 else "R"]
			hub.position = at + Vector3(0, float(w[2]) - drop, 0)
			root.add_child(hub)
			var k: float = w[4]
			var flat_ := state == "dusty" and rng.randf() < 0.22
			if not burnt:
				var t := _part(hub, "tyre", Vector3(0, -0.30 * k, 0), 0.0)
				t.scale = Vector3(k * (1.03 if flat_ else 1.0), k * (0.93 if flat_ else 1.0), k)
			var r := _part(hub, "rim", Vector3(0, -0.20 * k, 0), 0.0 if s > 0 else PI)
			r.scale = Vector3(k, k, k)
	return root


static var _soot: ShaderMaterial
static func _linear(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	return Vector3(l.r, l.g, l.b)


static var _none: ShaderMaterial
static func _nothing() -> ShaderMaterial:
	if _none == null:
		_none = ShaderMaterial.new()
		_none.shader = Shader.new()
		_none.shader.code = "shader_type spatial;\nvoid fragment() { discard; }"
	return _none


static func _part(to: Node3D, n: String, at: Vector3, yaw: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh(n)
	m.position = at
	m.rotation.y = yaw
	to.add_child(m)
	return m

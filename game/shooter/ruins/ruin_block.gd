class_name RuinBlock
extends Node3D
## A block of ruined houses (tools/ruins): reads one .ruin file and stands it
## up: what is seen, what stops a man or a bullet (the walls, floors and heaps
## as they are drawn, and what the file adds: stairs to run on, furniture),
## the small pieces, and the places the loot may lie. The materials are shared
## by all blocks.
const GROUND := "res://game/art/third_party/polyhaven/ground/"
const PBR := "res://game/art/third_party/pbr/"
const FRONTS := "res://game/shooter/town/fronts/"
## How far off a piece is still drawn, by the first word of its name (metres).
const REACH := {"heap": 230.0, "power": 420.0, "water": 260.0, "dish": 200.0, "aerial": 200.0, "aircon": 120.0, "reeds": 130.0, "shrub": 90.0, "bush": 90.0, "chunk": 75.0, "stone": 34.0, "tin": 34.0, "bottle": 36.0,
	"cardboard": 50.0, "branch": 45.0, "grass": 45.0, "weed": 45.0, "rock": 80.0, "curtain": 70.0, "matla": 45.0, "bolster": 40.0, "cushion": 38.0, "rug": 60.0, "picture": 40.0, "wall": 40.0, "bulb": 40.0, "kettle": 36.0, "pot": 38.0,
	"fanpalm": 420.0, "bougain": 110.0, "shrubcard": 90.0, "agave": 70.0, "banana": 130.0, "tuftgrass": 60.0, "lounger": 90.0, "parasol": 170.0, "totem": 150.0, "mast": 320.0, "garden": 110.0, "bollard": 90.0, "towel": 30.0, "stool": 60.0, "spot": 45.0, "sapling": 150.0}
const STONES := ["stone_a", "stone_b", "stone_c", "tin", "bottle", "chunk_d", "chunk_f", "chunk_h", "cushion", "branch_a", "branch_b"]
## What stands in a room is seen from the next room or through a window: not so far.
const REACH_IN := 48.0
## Of these there are many in a place: drawn together, by squares of 16 or 32
## m, each left out or drawn coarser by its own distance.
const MANY := ["chunk", "reeds", "stone", "tin", "bottle", "cardboard", "branch", "grass", "weed", "rock"]
## What is smaller than this (m), rubble, and what stands in a room throws a
## shadow only near by (SmallShade); what is tiny, none.
const SMALL := 0.9
const TINY := 0.19
static var _mats := {}
var head := {}
var lamps: Lamps                              # a landmark's at night, null by day
var apart := false                            # the larger town: what stands in a house is drawn from near it only, trees change with the distance
var solid: StaticBody3D
var drift: StaticBody3D
var doors: Array[RuinDoor] = []


static func _tex(n: String) -> Texture2D:
	return load(GROUND + n + ".jpg") as Texture2D


## The sheet of doors, gates, windows and grilles (tools/town/fronts.py) and where each of them lies on it.
static func _fronts(m: ShaderMaterial) -> void:
	var at := PackedVector4Array()
	var l := fronts()
	for q: Array in l:
		at.append(Vector4(q[1], q[4], -float(q[5]) if q[7] else float(q[5]), q[6]))
	at.resize(64)
	m.set_shader_parameter("cells", at)
	m.set_shader_parameter("per_metre", Vector2((l[0][3] - l[0][1]) / l[0][5], (l[0][4] - l[0][2]) / l[0][6]))
	m.set_shader_parameter("fronts_col", load(FRONTS + "fronts_col.webp"))
	m.set_shader_parameter("fronts_nor", load(FRONTS + "fronts_nor.webp"))


static var _things: Array = []
static func fronts() -> Array:
	if _things.is_empty():
		_things = JSON.parse_string(FileAccess.get_file_as_string(FRONTS + "fronts.json"))
	return _things


static func material(name_: String) -> Material:
	if _mats.has(name_):
		return _mats[name_]
	var m := ShaderMaterial.new()
	match name_:
		"Wall":
			m.shader = preload("res://game/shooter/ruins/ruin_wall.gdshader")
			for l in ["plaster_diff", "plaster_nh", "peeling_diff", "peeling_nh", "stained_diff", "cast_diff", "cast_nh"]:
				m.set_shader_parameter(l, _tex(l))
			m.set_shader_parameter("roughcast", load(FRONTS + "roughcast.webp"))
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
			_fronts(m)
		"Front":
			m.shader = preload("res://game/shooter/town/front.gdshader")
			_fronts(m)
		"Grille":
			m.shader = preload("res://game/shooter/town/grille.gdshader")
			_fronts(m)
		"GrilleNear":
			m.shader = preload("res://game/shooter/town/grille_near.gdshader")
			_fronts(m)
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


## What a file says of itself, its corners left packed.
static func head_of(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "RUIN":
		return {}
	var nh := f.get_32()
	f.get_64()
	return JSON.parse_string(f.get_buffer(nh).get_string_from_utf8())


## Makes what a file needs and shares with others: this is not for a thread (CityStream).
static func prepare(path: String, lamps_: Lamps = null) -> void:
	var h := head_of(path)
	for s: Dictionary in h.get("surfaces", []):
		if lamps_:
			lamps_.material(s["name"])
		else:
			material(s["name"])
	var kinds := {}
	for p: Array in h.get("props", []):
		kinds[String(p[0])] = true
	for n: String in kinds:
		if n.ends_with("_near"):
			ZeinaProps.mesh(n.trim_suffix("_near") + "_far")
		ZeinaProps.mesh(n)
		if n.begins_with("heap_"):
			_mound(n)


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
		var m := lamps.material(s["name"]) if lamps else material(s["name"])
		if baked and s["name"] in ["Wall", "Floor", "Drift"]:
			m = m.duplicate()
			(m as ShaderMaterial).set_shader_parameter("baked", baked)
			(m as ShaderMaterial).set_shader_parameter("lit", true)
		mi.material_override = m
		match String(s["name"]):
			"Iron":
				mi.visibility_range_end = 120.0
				if not _WHOLE:                            # (the grilles' shadows, from near by)
					var bare := mi.duplicate() as MeshInstance3D
					bare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					bare.visibility_range_begin = 64.0
					add_child(bare)
					mi.visibility_range_end = 64.0
			"Pane":
				mi.visibility_range_end = 90.0
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"Soot", "Facade", "Grounds", "Basin":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			"Grille":                                     # (once more, solid, for what is near: grille.gdshaderinc)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var bars := MeshInstance3D.new()
				bars.name = "GrilleNear"
				bars.mesh = mi.mesh
				bars.material_override = material("GrilleNear")
				bars.visibility_range_end = mi.mesh.get_aabb().size.length() * 0.5 + 17.0      # (counted from its middle; the shader draws to 16 m)
				add_child(bars)
			"Drift":
				mi.visibility_range_end = 130.0
		add_child(mi)
	for p: Array in head.get("props", []):
		if String(p[0]).begins_with("heap_"):
			faces.append_array(_place(p) * _mound(p[0]))
	_solid = faces
	_squares = _split(_solid) if Phone.on else [_solid]
	_sand = _cut(raw, head["sand"]).to_vector3_array()
	_pieces()
	if not apart:                                 # (a landmark hangs them up itself: they hide while its light drawing shows, too)
		_hides(path)
	for q: Dictionary in head.get("doors", []):
		var n := RuinDoor.hang(q)
		add_child(n)
		doors.append(n)
	return true


## What one walks on, laid down after the block stands: in one go on the PC; on
## a phone square by square, one to a call (Jolt sorts a mesh's triangles into
## its tree when it comes into the world, ten thousand at once is a stutter).
## True while there is more to come.
var _solid := PackedVector3Array()
var _sand := PackedVector3Array()
var _squares: Array = []
var _laid := 0
func lay() -> bool:
	if _laid == 0:
		solid = StaticBody3D.new()
		solid.name = "Ruins"
		add_child(solid)
	if _laid < _squares.size():
		_shape(solid, _squares[_laid])
		_laid += 1
		return true
	if drift == null and not _sand.is_empty():
		drift = StaticBody3D.new()
		drift.name = "RuinSand"
		_shape(drift, _sand)
		drift.add_to_group("sand")
		add_child(drift)
	_squares = []
	return false


static func _split(f: PackedVector3Array) -> Array:
	var by := {}
	for i in range(0, f.size(), 3):
		var m := (f[i] + f[i + 1] + f[i + 2]) / 3.0
		var k := Vector2i(floori(m.x / 16.0), floori(m.z / 16.0))
		if not by.has(k):
			by[k] = PackedVector3Array()
		by[k].append(f[i])                       # (no cast here: that would be a copy)
		by[k].append(f[i + 1])
		by[k].append(f[i + 2])
	return by.values()


static func _shape(to: StaticBody3D, f: PackedVector3Array) -> void:
	if f.is_empty():
		return
	var sh := ConcavePolygonShape3D.new()
	sh.backface_collision = true
	sh.set_faces(f)
	var cs := CollisionShape3D.new()
	cs.shape = sh
	to.add_child(cs)


## How he leaves it: the doors as they hang.
func leave() -> Array:
	return doors.map(func(d: RuinDoor) -> float: return d.opened)


func as_left(l: Array) -> void:
	for i in mini(l.size(), doors.size()):
		doors[i].opened = l[i]
		doors[i]._want = l[i]
		if not doors[i].gone:
			doors[i]._place()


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
	for f in [_solid, _sand]:
		if not f.is_empty():
			out.append(f)
	return out


static func _place(p: Array) -> Transform3D:
	var b := Basis(Vector3.UP, float(p[2])) * Basis(Vector3.RIGHT, float(p[5])) * Basis(Vector3.BACK, float(p[6]))
	var at: Array = p[1]
	var s := Vector3(p[3][0], p[3][1], p[3][2]) if p[3] is Array else Vector3.ONE * float(p[3])
	return Transform3D(b * Basis.from_scale(s), Vector3(at[0], at[1], at[2]))


## The small pieces [name, place, yaw, size, tint, pitch, roll]: what there is
## much of (bricks, reeds, stones) square by square, one draw call for a kind;
## everything else by itself (ZeinaProps.one).
func _pieces() -> void:
	if apart:
		_apart()
		return
	var by := {}
	var rooms: Array = head.get("rooms", [])
	for p: Array in head.get("props", []):
		if String(p[0]).ends_with("_near"):
			ZeinaProps.tree(self, String(p[0]).trim_suffix("_near"), _place(p))
			continue
		var first := String(p[0]).get_slice("_", 0)
		var reach: float = REACH.get(first, 95.0)
		var t: Array = p[4]
		var tint := Color(t[0], t[1], t[2], t[3] if t.size() > 3 else 1.0)
		var at: Array = p[1]
		var k := [p[0], 0, 0]
		if not _WHOLE:
			if not MANY.has(first):
				var inside := reach < 130.0 and _in_a_room(at, rooms)
				var n := ZeinaProps.one(self, p[0], _place(p), tint, minf(reach, REACH_IN) if inside else reach)
				if n and (inside or _size(n.mesh, n.transform) < SMALL):
					_near_shade(n, n.position)
				continue
			var side := 16.0 if reach <= 60.0 else 32.0
			k = [p[0], int(floor(at[0] / side)), int(floor(at[2] / side))]
		if not by.has(k):
			by[k] = [[] as Array[Transform3D], [], reach]
		by[k][0].append(_place(p))
		by[k][1].append(tint)
	for k: Array in by:
		var n := ZeinaProps.scatter(self, k[0], by[k][0], by[k][1], 0.0)
		if n == null:
			continue
		n.visibility_range_end = by[k][2]
		if _WHOLE:
			continue
		var size := _size(n.multimesh.mesh, by[k][0][0])
		if size < TINY:
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		elif String(k[0]).get_slice("_", 0) != "reeds":
			var mid := Vector3.ZERO
			for q: Transform3D in by[k][0]:
				mid += q.origin / by[k][0].size()
			_near_shade(n, mid)


## The same for the larger town and its real buildings (`apart`), where there
## is much of everything: trees change with the distance, all else lies in
## squares, those of what stands indoors (it has less than all the light) small
## and seen from near by only.
func _apart() -> void:
	var by := {}
	for p: Array in head.get("props", []):
		if String(p[0]).ends_with("_near"):
			ZeinaProps.tree(self, String(p[0]).trim_suffix("_near"), _place(p))
			continue
		var t: Array = p[4]
		var tint := Color(t[0], t[1], t[2], t[3] if t.size() > 3 else 1.0)
		var side := 16.0 if tint.a < 1.0 else 32.0
		var k := [p[0], side, floori(p[1][0] / side), floori(p[1][2] / side)]
		if not by.has(k):
			by[k] = [[] as Array[Transform3D], []]
		by[k][0].append(_place(p))
		by[k][1].append(tint)
	for k: Array in by:
		var n := ZeinaProps.scatter(self, k[0], by[k][0], by[k][1], 0.0)
		if n == null:
			continue
		n.visibility_range_end = REACH.get(String(k[0]).get_slice("_", 0), 95.0)
		if k[1] < 32.0:
			n.visibility_range_end = 34.0 if k[0] not in STONES else 20.0
			n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _size(m: Mesh, at: Transform3D) -> float:
	var s := m.get_aabb().size * at.basis.get_scale()
	return maxf(s.x, maxf(s.y, s.z))


## Who looks after its small shadows: the town it stands in, itself or as a
## part of a landmark. Elsewhere (a tool, another game) nobody does: they stay.
func _shades() -> SmallShade:
	var p := get_parent()
	if p is Landmark:
		p = p.get_parent()
	return p.get("shade") as SmallShade if p else null


## (Put together outside the tree, or on a thread, it learns that only with the town around it.)
var _small: Array = []
func _near_shade(n: GeometryInstance3D, at: Vector3) -> void:
	if not is_inside_tree():
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_small.append([n, at])
	elif _shades():
		_shades().keep(n, at)


func _enter_tree() -> void:
	var c := _shades()
	for q: Array in _small:
		if c:
			c.keep(q[0], q[1])
		else:
			(q[0] as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_small = []


## audit: a kind's pieces by the whole block, as before 2026-12-26
static var _WHOLE := OS.get_cmdline_user_args().has("pieces=whole")


static func _in_a_room(at: Array, rooms: Array) -> bool:
	for r: Dictionary in rooms:
		var c: Array = r["at"]
		if at[1] < c[1] - 0.4 or at[1] > c[1] + 3.3:
			continue
		var q := Vector2(at[0] - c[0], at[2] - c[2]).rotated(float(r["yaw"]))
		if absf(q.x) < float(r["size"][0]) * 0.5 + 0.1 and absf(q.y) < float(r["size"][1]) * 0.5 + 0.1:
			return true
	return false


## The large faces of the walls hide what is behind them (occlusion culling, as
## Unreal's: a small picture of the depths, made of these alone, is asked about
## everything before it is drawn). They are the walls' own triangles, picked
## out beforehand by tools/ruins/hides.py: a hides.bin for each folder of blocks.
static var _hide := {}                        # folder -> [{file: [first corner, corners]}, the corners]
static func hides(folder: String) -> Array:
	if not _hide.has(folder):
		_hide[folder] = [{}, PackedVector3Array()]
		var f := FileAccess.open(folder.path_join("hides.bin"), FileAccess.READ)
		if f and f.get_buffer(4).get_string_from_ascii() == "HIDE":
			var nh := f.get_32()
			var nr := f.get_32()
			var nz := f.get_32()
			var h: Dictionary = JSON.parse_string(f.get_buffer(nh).get_string_from_utf8())
			_hide[folder] = [h, f.get_buffer(nz).decompress(nr, FileAccess.COMPRESSION_ZSTD).to_vector3_array()]
	return _hide[folder]


func _hides(path: String) -> void:
	var n := hiding(path)
	if n:
		add_child(n)


static func hiding(path: String) -> OccluderInstance3D:
	var h := hides(path.get_base_dir())
	var l: Array = h[0].get(path.get_file().get_basename(), [])
	if l.is_empty():
		return null
	var pts := (h[1] as PackedVector3Array).slice(int(l[0]), int(l[0]) + int(l[1]))
	var ix := PackedInt32Array()
	ix.resize(pts.size())
	for i in ix.size():
		ix[i] = i
	var o := ArrayOccluder3D.new()
	o.set_arrays(pts, ix)
	var n := OccluderInstance3D.new()
	n.name = "Hides"
	n.occluder = o
	return n

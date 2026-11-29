class_name JourneyWorld
extends Node3D
## Everything that stands on the sand in the demo, built procedurally from a
## small modular kit so an artist's meshes can replace pieces later:
##   * two ksour (Ouadane / Chinguetti style): dry-stone house blocks with
##     flat roofs, palm-beam ends, wooden doors, narrow alleys, a courtyard,
##     sand drifts burying the windward walls
##   * wells (Well): the one in the oasis ksar works (drink, heal, save, rest),
##     the one in the empty ksar is dry
##   * the Adrar escarpment: a band of layered sandstone blocks with ledges,
##     a canyon through it and a stepped descent on the north side
##   * lone buttes in the dune sea (climbable observation points)
##   * caravan cairns along the old route north
##   * the boy's village on the far northern horizon: a square minaret with
##     ostrich-egg finials, the landmark the whole journey aims at
## Pieces merge into one mesh per material (few draw calls on mobile).

const SAND := Color(0.86, 0.6, 0.47)
const WOOD := Color(0.36, 0.22, 0.13)
const WOOD_DARK := Color(0.2, 0.12, 0.08)
const EGG := Color(0.95, 0.93, 0.86)

var terrain: JourneyTerrain
var wells: Array[Well] = []
var safe_zones: Array = []   # [Vector3 centre, radius] — the light of working wells
var landmark: Node3D
var cairns: Array[Vector3] = []
var spawn := Vector3.ZERO
var oasis_ksar_center := Vector3.ZERO
var empty_ksar_center := Vector3.ZERO

var _geo := {}           # material key -> SurfaceTool
var _mats := {}
var _bodies := {}        # group -> StaticBody3D
var _rng := RandomNumberGenerator.new()


var oasis_center := Vector3.ZERO


## The ksour, the oasis and the spawn come from the offline bake
## (tools/terrain/bake_dunes.py), which also deposited and relaxed the sand
## around these exact buildings.
func plan(t: JourneyTerrain) -> void:
	terrain = t
	var k0: Dictionary = t.layout["ksars"][0]
	var k1: Dictionary = t.layout["ksars"][1]
	empty_ksar_center = Vector3(k0["center"][0], k0["ground"], k0["center"][1])
	oasis_ksar_center = Vector3(k1["center"][0], k1["ground"], k1["center"][1])
	var o: Array = t.layout["oasis"]
	oasis_center = Vector3(o[0], o[1], o[2])


func build(t: JourneyTerrain) -> void:
	terrain = t
	_rng.seed = 1979
	_materials()
	spawn = _ground(Vector3(10, 0, 470))
	for k in terrain.layout["ksars"]:
		_ksar_from(k)
	_minaret(oasis_ksar_center + Vector3(-9.0, 0, -9.0), 13.0)
	_escarpment()
	_buttes()
	_cairns()
	_acacias()
	_props()
	_steppe()
	_home_village()
	_commit()


# --- helpers ---------------------------------------------------------------------

func _ground(p: Vector3) -> Vector3:
	return Vector3(p.x, terrain.height(p.x, p.z), p.z)


func _materials() -> void:
	var sh := load("res://game/shaders/stone_masonry.gdshader")
	var masonry := ShaderMaterial.new()
	masonry.shader = sh
	_mats["masonry"] = masonry
	# owner's environment paintings: palette-knife rock (paint_rock.gdshader)
	var rock := ShaderMaterial.new()
	rock.shader = load("res://game/shaders/paint_rock.gdshader")
	rock.set_shader_parameter("sand_height", 1.2)
	_mats["rock"] = rock
	var rock_small := rock.duplicate() as ShaderMaterial
	rock_small.set_shader_parameter("stroke_len", 0.55)
	rock_small.set_shader_parameter("stroke_w", 0.2)
	rock_small.set_shader_parameter("sand_height", 0.0)
	_mats["rock_small"] = rock_small
	var rock_prop := rock.duplicate() as ShaderMaterial
	rock_prop.set_shader_parameter("sand_height", 0.0)
	_mats["rock_prop"] = rock_prop
	var wood := StandardMaterial3D.new()
	wood.vertex_color_use_as_albedo = true
	wood.roughness = 0.95
	_mats["wood"] = wood
	var plain := StandardMaterial3D.new()
	plain.vertex_color_use_as_albedo = true
	plain.roughness = 1.0
	_mats["plain"] = plain


func _st(key: String) -> SurfaceTool:
	if not _geo.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_geo[key] = st
	return _geo[key]


## Box into the merged mesh for `key`, optional collision in `group`.
## UV2.y carries the height above `ground_y` (the shader banks sand there).
func _box(key: String, center: Vector3, size: Vector3, yaw: float = 0.0, color: Color = Color.WHITE,
		group: String = "", ground_y: float = NAN, tilt: Vector3 = Vector3.ZERO) -> void:
	var b := Basis.from_euler(Vector3(tilt.x, yaw, tilt.z))
	var xf := Transform3D(b, center)
	var gy := center.y - size.y * 0.5 if is_nan(ground_y) else ground_y
	var st := _st(key)
	var h := size * 0.5
	var faces := [
		[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
		[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
		[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
		[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var c := n * h
		var du := u * h
		var dv := v * h
		var quad := [c - du - dv, c + du - dv, c + du + dv, c - du + dv]
		var wn := (b * n).normalized()
		var idx := [0, 1, 2, 0, 2, 3]
		# keep the winding clockwise seen from outside (Godot front faces)
		if (quad[1] - quad[0]).cross(quad[2] - quad[0]).dot(n) > 0.0:
			idx = [0, 2, 1, 0, 3, 2]
		for i in idx:
			var wp: Vector3 = xf * (quad[i] as Vector3)
			st.set_normal(wn)
			st.set_color(color)
			st.set_uv(Vector2(wp.x, wp.z))
			st.set_uv2(Vector2(0.0, wp.y - gy))
			st.add_vertex(wp)
	if group != "":
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.transform = xf
		_body(group).add_child(col)


func _body(group: String) -> StaticBody3D:
	if not _bodies.has(group):
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.add_to_group(group)
		add_child(sb)
		_bodies[group] = sb
	return _bodies[group]


func _commit() -> void:
	for key in _geo:
		var mi := MeshInstance3D.new()
		mi.name = "Batch_" + key
		mi.mesh = (_geo[key] as SurfaceTool).commit()
		mi.material_override = _mats.get(key, _mats["plain"])
		add_child(mi)
	_geo.clear()


# --- ksar ------------------------------------------------------------------------

## A ksar from the bake layout: dry-stone house blocks (some sunk into the
## deposited sand, some roofs fallen in), the enclosure wall with its gate and
## the well in the courtyard. No drift meshes: the sand is in the terrain.
func _ksar_from(k: Dictionary) -> void:
	var g: float = k["ground"]
	var c := Vector3(k["center"][0], g, k["center"][1])
	for h in k["houses"]:
		_rng.seed = int(h["seed"])
		var p := Vector3(h["x"], g, h["z"])
		var gx: float = h["x"] - c.x
		var gz: float = h["z"] - c.z
		_house(p, Vector3(h["w"], h["h"], h["d"]), h["yaw"], float(h.get("sink", 0.0)), gz, gx, g, bool(h["fallen"]))
	for w in k["walls"]:
		var hh: float = w["h"]
		var top := terrain.height(w["x"], w["z"])
		var base := minf(g, top) - 0.5
		var hgt := maxf(hh + (g - base), top - base + 0.4)
		_box("masonry", Vector3(w["x"], base + hgt * 0.5, w["z"]), Vector3(w["w"], hgt, w["d"]), 0.0, Color.WHITE, "rock", base)
	_well(c, String(k["well"]))


func _house(p: Vector3, size: Vector3, yaw: float, sink: float, gz: float, gx: float, ground: float, fallen: bool = false) -> void:
	var b := Basis(Vector3.UP, yaw)
	var center := p + Vector3(0, size.y * 0.5 - sink, 0)
	var tint := Color(1, 1, 1).lerp(Color(0.92, 0.9, 0.95), _rng.randf())
	_box("masonry", center, size, yaw, tint, "rock", ground)
	var top := center.y + size.y * 0.5
	# flat roof: a thin slab of beams and earth; parapet with small merlons
	if not fallen:
		_box("plain", Vector3(center.x, top + 0.08, center.z), Vector3(size.x - 0.1, 0.16, size.z - 0.1), yaw,
			Color(0.62, 0.45, 0.34), "rock", ground)
		for k in int(size.x / 1.1):
			var t := (k + 0.5) / int(size.x / 1.1) - 0.5
			for sz in [-1.0, 1.0]:
				if _rng.randf() < 0.7:
					_box("masonry", Vector3(center.x, top + 0.35, center.z) + b * Vector3(t * size.x, 0, sz * (size.z * 0.5 - 0.15)),
						Vector3(0.45, 0.4, 0.3), yaw, tint, "", ground)
	else:
		# the walls stand, the roof lies inside as rubble: jagged top
		for k in 5:
			_box("masonry", Vector3(center.x, top + 0.2, center.z) + b * Vector3(_rng.randf_range(-1, 1) * size.x * 0.4, 0, _rng.randf_range(-1, 1) * size.z * 0.4),
				Vector3(_rng.randf_range(0.6, 1.4), 0.4, _rng.randf_range(0.6, 1.4)), _rng.randf() * PI, tint, "", ground)
	# palm-wood beam ends poking out just below the roof line
	for k in int(size.x / 0.7):
		var t := (k + 0.5) / int(size.x / 0.7) - 0.5
		for sz in [-1.0, 1.0]:
			_box("wood", Vector3(center.x, top - 0.18, center.z) + b * Vector3(t * size.x, 0, sz * (size.z * 0.5 + 0.12)),
				Vector3(0.11, 0.11, 0.3), yaw, WOOD)
	# door on the side facing the courtyard/alley, a little window or two
	var face := Vector3(0, 0, -1.0 if gz > 0.0 else 1.0)
	if absf(gx) > absf(gz) * 1.6:
		face = Vector3(-1.0 if gx > 0.0 else 1.0, 0, 0)
	var half_d := (size.z if face.z != 0.0 else size.x) * 0.5
	var dpos := center + b * (face * (half_d + 0.03))
	var door_h := minf(2.0, size.y - sink - 0.2)
	if door_h > 1.1:
		var floor_y := center.y - size.y * 0.5 + sink
		var dsize := Vector3(1.0, door_h, 0.08) if face.z != 0.0 else Vector3(0.08, door_h, 1.0)
		var dc := Vector3(dpos.x, floor_y + door_h * 0.5, dpos.z)
		_box("wood", dc, dsize, yaw, WOOD if _rng.randf() < 0.6 else WOOD_DARK)
		# carved frame / lintel beam
		_box("wood", dc + Vector3(0, door_h * 0.5 + 0.08, 0), dsize * Vector3(1.4, 0.0, 1.4) + Vector3(0, 0.12, 0), yaw, WOOD_DARK)
	for k in _rng.randi_range(0, 2):
		var off := _rng.randf_range(-0.35, 0.35) * (size.x if face.z != 0.0 else size.z)
		var wpos := dpos + (Vector3(off, 0, 0) if face.z != 0.0 else Vector3(0, 0, off))
		wpos.y = center.y + size.y * 0.25
		_box("wood", wpos, Vector3(0.4, 0.4, 0.06) if face.z != 0.0 else Vector3(0.06, 0.4, 0.4), yaw, Color(0.06, 0.04, 0.03))


func _minaret(base: Vector3, h: float) -> void:
	# Chinguetti-style: square, slightly tapering stone tower, a crown of
	# merlons and five ostrich-egg finials
	var steps := 5
	for k in steps:
		var t := float(k) / steps
		var w := lerpf(3.2, 2.5, t)
		_box("masonry", base + Vector3(0, h * (t + 0.5 / steps), 0), Vector3(w, h / steps + 0.02, w), 0.0, Color.WHITE, "rock", base.y)
	var top := base.y + h
	for k in 4:
		var a := k * PI * 0.5
		_box("masonry", Vector3(base.x, top + 0.35, base.z) + Vector3(cos(a), 0, sin(a)) * 1.05, Vector3(0.6, 0.7, 0.6), a)
	for k in 5:
		var off := Vector3.ZERO if k == 0 else Vector3(cos(k * PI * 0.5 + PI * 0.25), 0, sin(k * PI * 0.5 + PI * 0.25)) * 1.0
		var egg := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.16
		sm.height = 0.42
		egg.mesh = sm
		var m := StandardMaterial3D.new()
		m.albedo_color = EGG
		egg.material_override = m
		egg.position = Vector3(base.x, top + (1.05 if k == 0 else 0.85), base.z) + off
		add_child(egg)
	# palm-beam ends up the tower
	for k in 3:
		for s in 4:
			var a := s * PI * 0.5
			_box("wood", base + Vector3(0, h * (0.3 + k * 0.25), 0) + Vector3(cos(a), 0, sin(a)) * 1.6, Vector3(0.12, 0.12, 0.35), a, WOOD)


func _well(c: Vector3, kind: String) -> void:
	var w := Well.new()
	w.working = kind == "working"
	# stands on the sand as deposited in the courtyard
	w.position = Vector3(c.x, terrain.height(c.x, c.z) - 0.05, c.z)
	add_child(w)
	w.build(_mats["masonry"], _mats["wood"])
	wells.append(w)
	if w.working:
		safe_zones.append([w.global_position, 13.0])


# --- Adrar escarpment, buttes, cairns ---------------------------------------------

## A band of sandstone blocks across the map. South face: cliffs 8-13 m with
## ledges (climb); a canyon at x 60..92 (walk/surf through); north side steps
## down in ledges (jump down).
func _escarpment() -> void:
	var top_y := 17.0
	var cs := 9.0
	for zi in range(0, 9):
		var z := -24.0 - zi * cs
		for xi in range(-30, 31):
			var x := xi * cs + (_rng.randf_range(-1.5, 1.5) if zi == 0 else 0.0)
			if x > 56.0 and x < 96.0:
				# canyon: low boulders on the walls only
				if x < 62.0 or x > 90.0:
					pass
				else:
					continue
			var g := terrain.height(x, z)
			var tier := top_y + _rng.randf_range(-0.8, 0.8)
			if zi >= 6:
				tier = top_y - (zi - 5) * 4.0 + _rng.randf_range(-0.4, 0.4)   # ledges down to the north
			if zi == 0:
				tier -= _rng.randf_range(0.0, 3.0)                            # ragged lip
			var bottom := g - 3.0
			var hgt := tier - bottom
			if hgt < 1.0:
				continue
			var tint := Color(1, 1, 1).lerp(Color(0.9, 0.87, 0.92), _rng.randf())
			if zi <= 1:
				# the south face: stacked sandstone strata, each slab stepping in or
				# out a little -> ledges and small overhangs (natural holds)
				var y := bottom
				var face := z + cs * 0.5
				while y < tier - 0.3:
					var th := minf(_rng.randf_range(1.6, 3.6), tier - y)
					var out := _rng.randf_range(-1.1, 0.9) if zi == 0 else 0.0
					var w := cs + _rng.randf_range(-0.8, 1.6)
					var d := cs + 0.6 + out
					_box("rock", Vector3(x + _rng.randf_range(-0.6, 0.6), y + th * 0.5, face - d * 0.5), Vector3(w, th, d),
						_rng.randf_range(-0.08, 0.08), tint, "rock", g, Vector3(0, 0, _rng.randf_range(-0.03, 0.03)))
					y += th
			else:
				_box("rock", Vector3(x, bottom + hgt * 0.5, z), Vector3(cs + 0.6, hgt, cs + 0.6), _rng.randf_range(-0.06, 0.06),
					tint, "rock", g)
			# talus: fallen blocks banked in the sand at the foot of the cliff
			if zi == 0 and _rng.randf() < 0.7:
				for k in _rng.randi_range(1, 3):
					var bx := x + _rng.randf_range(-4, 4)
					var bz := z + cs * 0.5 + _rng.randf_range(1.0, 6.0)
					var bg := terrain.height(bx, bz)
					var bs := _rng.randf_range(0.6, 2.4)
					_box("rock", Vector3(bx, bg + bs * 0.25, bz), Vector3(bs * 1.3, bs, bs * 1.1), _rng.randf() * PI, tint, "rock", bg,
						Vector3(_rng.randf_range(-0.35, 0.35), 0, _rng.randf_range(-0.35, 0.35)))
	# the canyon walls lean in a little and a few fallen blocks sit in it
	for k in 6:
		var x := _rng.randf_range(64.0, 88.0)
		var z := -24.0 - _rng.randf_range(5.0, 70.0)
		var g := terrain.height(x, z)
		var s := _rng.randf_range(1.5, 3.2)
		_box("rock", Vector3(x, g + s * 0.35, z), Vector3(s * 1.4, s, s), _rng.randf() * PI, Color.WHITE, "rock", g, Vector3(_rng.randf_range(-0.2, 0.2), 0, _rng.randf_range(-0.2, 0.2)))


func _buttes() -> void:
	# lone rock towers in the dune sea: observation points
	for b in [Vector3(-120, 0, 330), Vector3(140, 0, 250), Vector3(-60, 0, -250), Vector3(110, 0, -310)]:
		var g := terrain.height(b.x, b.z)
		var hgt := _rng.randf_range(9.0, 14.0)
		var r := _rng.randf_range(5.0, 7.0)
		var layers := 4
		for k in layers:
			var t := float(k) / layers
			var s := r * lerpf(1.25, 0.8, t)
			_box("rock", Vector3(b.x + _rng.randf_range(-0.6, 0.6), g - 2.0 + (hgt + 2.0) * (t + 0.5 / layers), b.z),
				Vector3(s * 2.0, (hgt + 2.0) / layers + 0.05, s * 1.7), _rng.randf() * PI, Color.WHITE, "rock", g)


func _cairns() -> void:
	# stacked stones every ~120 m along the old caravan route
	var route := [Vector3(12, 0, 400), Vector3(-5, 0, 300), Vector3(-25, 0, 230), Vector3(40, 0, 90),
		Vector3(72, 0, 10), Vector3(78, 0, -130), Vector3(45, 0, -220), Vector3(25, 0, -320)]
	for r in route:
		var p := _ground(r)
		cairns.append(p)
		var y := p.y - 0.15
		for k in 5:
			var s := lerpf(0.75, 0.3, k / 4.0)
			_box("rock", Vector3(p.x + _rng.randf_range(-0.06, 0.06), y + s * 0.3, p.z), Vector3(s, s * 0.55, s * 0.85), _rng.randf() * PI, Color.WHITE, "rock", p.y)
			y += s * 0.55


func _acacias() -> void:
	var placed := 0
	var tries := 0
	while placed < 60 and tries < 1200:
		tries += 1
		var x := _rng.randf_range(-480, 480)
		var z := _rng.randf_range(-480, 480)
		if z < 0.0 and z > -120.0:
			continue
		var n := terrain.normal_at(x, z)
		if n.y < 0.97:
			continue   # acacias stand in the flat troughs (interdune corridors)
		PaintTree.acacia(self, _ground(Vector3(x, 0, z)) - Vector3(0, 0.1, 0), _rng.randf_range(0.8, 1.3), _rng)
		placed += 1


# --- CC0 props (game/art/third_party: Polygonal Mind, flo-bit) ---------------------

const PM := "res://game/art/third_party/polygonal_mind/"
const FB := "res://game/art/third_party/flo_bit/"
var _prop_cache := {}


## Plants move with the shared wind (prop_sway.gdshader); rocks and jars don't.
static func _sway_params(path: String) -> Vector2:
	var f := path.get_file()
	if f.begins_with("palm"):
		return Vector2(0.45, 0.09)
	if f.begins_with("grass") or f.begins_with("SmallGrass"):
		return Vector2(0.12, 0.05)
	if f.begins_with("plant") or f.begins_with("Bush") or f.begins_with("bush"):
		return Vector2(0.08, 0.035)
	if f.begins_with("dead_tree"):
		return Vector2(0.05, 0.0)
	return Vector2.ZERO


func _wind(path: String, n: Node3D) -> void:
	var sp := _sway_params(path)
	if sp == Vector2.ZERO:
		return
	var top := 0.0
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var bb := (mi as MeshInstance3D).get_aabb()
		top = maxf(top, bb.position.y + bb.size.y)
	Vegetation.sway_model(n, maxf(top, 0.2), sp.x, sp.y)


## The oasis's own palms: CC0 palm meshes in the hand-built palms' places,
## with wind and shed leaves drifting down from the crowns.
func oasis_palms(o: Node3D) -> void:
	var spots := [[Vector3(-2.2, 0, -4.9), 1.05, "palm_tree_1"], [Vector3(4.3, 0, -2.8), 1.0, "palm_tree_2"],
		[Vector3(1.6, 0, 5.2), 1.1, "palm_tree_3"], [Vector3(-5.6, 0, 2.4), 0.8, "palm_tree_2"]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	for sp in spots:
		var path: String = FB + str(sp[2]) + ".glb"
		var at: Vector3 = o.global_position + sp[0]
		var palm := _prop(path, _ground(at), float(sp[1]), rng.randf() * TAU, true, 0.1)
		var top := 4.0
		for mi in palm.find_children("*", "MeshInstance3D", true, false):
			var bb := (mi as MeshInstance3D).get_aabb()
			top = maxf(top, bb.position.y + bb.size.y)
		var shed := []
		for k in 24:
			var a := rng.randf() * TAU
			shed.append(Vector3(cos(a), 0, sin(a)) * rng.randf_range(0.6, 2.2) + Vector3(0, top * rng.randf_range(0.82, 0.98), 0))
		Vegetation.falling_leaves(palm, shed, Vegetation.tex_path("res://game/art/pixel/veg_leaf_fine.png"), 8.0,
			[5, 6, 5, 6, 0, 7], 0.12, 0.12, 0.0, rng, 0.45, 15.0)


func _prop(path: String, at: Vector3, scale: float, yaw: float, collide: bool = false, sink: float = 0.0) -> Node3D:
	if not _prop_cache.has(path):
		_prop_cache[path] = load(path)
	var n := (_prop_cache[path] as PackedScene).instantiate() as Node3D
	add_child(n)
	_wind(path, n)
	n.position = at - Vector3(0, sink * scale, 0)
	n.rotation.y = yaw
	n.scale = Vector3.ONE * scale
	# rocks take the painterly palette-knife material
	if path.contains("Mountain") or path.contains("Stone") or path.contains("stone_"):
		var m: Material = _mats["rock_prop"] if path.contains("Mountain") else _mats["rock_small"]
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = m
	if collide:
		var body := StaticBody3D.new()
		body.add_to_group("rock")
		n.add_child(body)
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var cs := CollisionShape3D.new()
			cs.shape = (mi as MeshInstance3D).mesh.create_convex_shape(true, true)
			cs.transform = (mi as Node3D).transform
			body.add_child(cs)
	return n


func _props() -> void:
	_rng.seed = 314
	# sandstone formations on the dunes and at the foot of the escarpment
	var rocks := [PM + "Mountain01.glb", PM + "Mountain03.glb", PM + "Mountain05.glb"]
	for k in 26:
		var x := _rng.randf_range(-470, 470)
		var z := _rng.randf_range(-470, 470)
		if absf(z + 65.0) < 60.0 or Vector2(x - oasis_center.x, z - oasis_center.z).length() < 40.0:
			continue
		if Vector2(x - empty_ksar_center.x, z - empty_ksar_center.z).length() < 45.0 or Vector2(x - oasis_ksar_center.x, z - oasis_ksar_center.z).length() < 45.0:
			continue
		var path: String = rocks[_rng.randi() % rocks.size()]
		var sc := _rng.randf_range(1.6, 3.4) if not path.ends_with("05.glb") else _rng.randf_range(0.9, 1.6)
		_prop(path, _ground(Vector3(x, 0, z)), sc, _rng.randf() * TAU, true, 0.25)
	for k in 14:
		var x := _rng.randf_range(-240, 260)
		var z := _rng.randf_range(-12.0, 0.0)
		_prop(rocks[_rng.randi() % 2], _ground(Vector3(x, 0, z)), _rng.randf_range(0.8, 1.6), _rng.randf() * TAU, true, 0.2)
	# stones, dry bushes and dead trees scattered in the troughs and on the reg
	for k in 90:
		var x := _rng.randf_range(-480, 480)
		var z := _rng.randf_range(-480, 480)
		if absf(z + 65.0) < 50.0:
			continue
		var n := terrain.normal_at(x, z)
		if n.y < 0.96:
			continue
		var r := _rng.randf()
		var at := _ground(Vector3(x, 0, z))
		if r < 0.35:
			_prop([PM + "Stone01.glb", PM + "Stone03.glb", FB + "stone_4.glb", FB + "stone_5.glb"][_rng.randi() % 4], at,
				_rng.randf_range(0.4, 1.1), _rng.randf() * TAU, false, 0.15)
		elif r < 0.8:
			_prop([PM + "Bush04.glb", PM + "Bush07.glb", FB + "bush_1.glb", FB + "bush_3.glb"][_rng.randi() % 4], at,
				_rng.randf_range(0.5, 0.9), _rng.randf() * TAU)
		else:
			PaintTree.dead(self, at - Vector3(0, 0.05, 0), _rng.randf_range(0.8, 1.2), _rng)
	# dead trees and stones around the empty ksar
	for k in 6:
		var a := _rng.randf() * TAU
		var p := empty_ksar_center + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(30, 45)
		PaintTree.dead(self, _ground(p) - Vector3(0, 0.05, 0), _rng.randf_range(0.9, 1.3), _rng)
	# oasis: a grove of date palms around the pool, reeds of grass at the
	# water's edge, broad-leaved plants and agave between the trunks
	var palms := [FB + "palm_tree_1.glb", FB + "palm_tree_2.glb", FB + "palm_tree_3.glb"]
	for k in 11:
		var a := TAU * k / 11.0 + _rng.randf_range(-0.2, 0.2)
		var p := oasis_center + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(7.0, 13.5)
		_prop(palms[k % 3], _ground(p), _rng.randf_range(0.8, 1.25), _rng.randf() * TAU, true, 0.1)
	for k in 46:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(5.4, 9.0) if k < 30 else _rng.randf_range(8.0, 15.0)
		var p := oasis_center + Vector3(cos(a), 0, sin(a)) * r
		var pick: String
		if k < 30:
			pick = [FB + "grass_1.glb", FB + "grass_2.glb", PM + "SmallGrass01.glb"][k % 3]
		else:
			pick = [FB + "plant_1.glb", FB + "plant_2.glb", PM + "Bush02.glb", PM + "Bush08.glb"][k % 4]
		var sc := _rng.randf_range(1.6, 2.6) if pick.contains("grass_") else _rng.randf_range(0.55, 0.95)
		_prop(pick, _ground(p), sc, _rng.randf() * TAU)
	# a few lone palms and agave where the water table is near: the ksour
	for c in [oasis_ksar_center, empty_ksar_center]:
		for k in 4:
			var a := _rng.randf() * TAU
			var p: Vector3 = c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(22, 34)
			if k < 2 and c == oasis_ksar_center:
				_prop(palms[_rng.randi() % 3], _ground(p), _rng.randf_range(0.7, 1.0), _rng.randf() * TAU, true, 0.1)
			else:
				_prop([PM + "Bush02.glb", PM + "Bush08.glb"][k % 2], _ground(p), _rng.randf_range(0.5, 0.8), _rng.randf() * TAU)
	# agave in the interdune troughs
	for k in 40:
		var x := _rng.randf_range(-460, 460)
		var z := _rng.randf_range(-460, 460)
		if absf(z + 65.0) < 50.0 or terrain.normal_at(x, z).y < 0.97:
			continue
		_prop([PM + "Bush02.glb", PM + "Bush08.glb", FB + "plant_2.glb"][k % 3], _ground(Vector3(x, 0, z)),
			_rng.randf_range(0.45, 0.75), _rng.randf() * TAU)
	# pottery: water jars beside the wells and against ksar walls
	for w in wells:
		for k in 3:
			var a := _rng.randf_range(-0.6, 0.6) + (PI if k == 2 else 0.0)
			var p := w.global_position + Vector3(cos(a) * 1.9, 0, sin(a) * 1.9 + 0.4)
			_prop([PM + "Jar01_Art.glb", PM + "Jar02_Art.glb"][k % 2], _ground(p), _rng.randf_range(0.36, 0.48), _rng.randf() * TAU, true)
	for k0 in terrain.layout["ksars"]:
		for h in (k0["houses"] as Array).slice(0, 6):
			var p := Vector3(h["x"] + float(h["w"]) * 0.5 + 0.5, 0, h["z"] + _rng.randf_range(-1.0, 1.0))
			_prop([PM + "Jar01_Art.glb", PM + "Jar02_Art.glb"][_rng.randi() % 2], _ground(p), _rng.randf_range(0.3, 0.42), _rng.randf() * TAU)


# --- Steppe cover (owner's references: Tidjikja's Idwaali dunes, a red-dune
# erg at sunset): hundreds of small dark-green shrub clumps in the troughs and
# on the lower flanks, clustered, thinning up the dunes; dark gravel (reg)
# patches on the interdune flats; dead branches lying on the sand. Instanced
# per 128 m tile and mesh, each tile with a visibility range.

const TILE := 128.0


func _steppe() -> void:
	_rng.seed = 2718
	var cluster := FastNoiseLite.new()
	cluster.seed = 77
	cluster.frequency = 0.022
	cluster.fractal_octaves = 3
	var reg := FastNoiseLite.new()
	reg.seed = 91
	reg.frequency = 0.012
	var kinds := {
		"shrub": [PM + "Bush04.glb", PM + "Bush07.glb", FB + "bush_1.glb", FB + "bush_3.glb", FB + "plant_2.glb", PM + "Bush02.glb"],
		"tuft": [PM + "SmallGrass01.glb", FB + "grass_2.glb"],
		"gravel": [PM + "Stone01.glb", PM + "Stone03.glb", FB + "stone_4.glb"],
		"branch": [FB + "dead_tree_2.glb"],
	}
	var xf := {}     # path -> {tile key -> Array[Transform3D]}
	for k in 26000:
		var x := _rng.randf_range(-500, 500)
		var z := _rng.randf_range(-500, 500)
		if z < 2.0 and z > -115.0:
			continue    # escarpment
		if Vector2(x - oasis_center.x, z - oasis_center.z).length() < 16.0:
			continue
		var n := terrain.normal_at(x, z)
		var flat := smoothstep(0.86, 0.985, n.y)
		var c := 0.5 + 0.5 * cluster.get_noise_2d(x, z)
		var roll := _rng.randf()
		var path := ""
		var sc := 1.0
		var tilt := 0.0
		if roll < 0.55:
			if _rng.randf() > flat * smoothstep(0.35, 0.8, c) * 0.9:
				continue
			path = "paint_shrub"
			sc = _rng.randf_range(0.35, 0.8) * (0.7 + 0.5 * c)
		elif roll < 0.75:
			if _rng.randf() > flat * smoothstep(0.3, 0.7, c):
				continue
			path = kinds["tuft"][_rng.randi() % 2]
			sc = _rng.randf_range(0.6, 1.4) if path.contains("grass_") else _rng.randf_range(0.3, 0.55)
		elif roll < 0.97:
			var rg := 0.5 + 0.5 * reg.get_noise_2d(x, z)
			if n.y < 0.975 or _rng.randf() > smoothstep(0.62, 0.8, rg):
				continue
			path = kinds["gravel"][_rng.randi() % 3]
			sc = _rng.randf_range(0.12, 0.38)
		else:
			if _rng.randf() > flat:
				continue
			path = kinds["branch"][0]
			sc = _rng.randf_range(0.18, 0.32)
			tilt = _rng.randf_range(1.2, 1.5)    # lying on the sand
		var at := _ground(Vector3(x, 0, z)) - Vector3(0, 0.04, 0)
		var b := Basis(Vector3.UP, _rng.randf() * TAU)
		if tilt > 0.0:
			b = b * Basis(Vector3.RIGHT, tilt)
		else:
			# lean with the slope a little
			var axis := Vector3.UP.cross(n)
			if axis.length() > 1e-3:
				b = Basis(axis.normalized(), Vector3.UP.angle_to(n) * 0.5) * b
		var key := Vector2i(floori(x / TILE), floori(z / TILE))
		if not xf.has(path):
			xf[path] = {}
		if not xf[path].has(key):
			xf[path][key] = []
		xf[path][key].append(Transform3D(b.scaled(Vector3.ONE * sc), at))
	var count := 0
	# painted scrub: one tuft MultiMesh per tile (paint_tuft.gdshader)
	if xf.has("paint_shrub"):
		for key in xf["paint_shrub"]:
			var items: Array = []
			for t in xf["paint_shrub"][key]:
				var tr := t as Transform3D
				PaintTree.shrub_items(items, tr.origin, 0.45 + 0.75 * tr.basis.get_scale().x, _rng)
			var mmi := PaintTree.foliage_multimesh(items)
			mmi.visibility_range_end = 230.0
			mmi.visibility_range_end_margin = 20.0
			mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			add_child(mmi)
			count += (xf["paint_shrub"][key] as Array).size()
		xf.erase("paint_shrub")
	for path in xf:
		var parts := _mesh_parts(path)
		var sp := _sway_params(path)
		if sp != Vector2.ZERO:
			for part in parts:
				var bb := (part[0] as Mesh).get_aabb()
				part[0] = Vegetation.sway_mesh(part[0], maxf(bb.position.y + bb.size.y, 0.2), sp.x, sp.y)
		for key in xf[path]:
			var list: Array = xf[path][key]
			for part in parts:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = part[0]
				mm.instance_count = list.size()
				for i in list.size():
					mm.set_instance_transform(i, (list[i] as Transform3D) * (part[1] as Transform3D))
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				if path.contains("Stone") or path.contains("stone"):
					mmi.material_override = _mats["rock_small"]
				elif path.contains("dead_tree"):
					var bw := StandardMaterial3D.new()
					bw.albedo_color = Color(0.42, 0.27, 0.22)
					bw.roughness = 1.0
					mmi.material_override = bw
				mmi.visibility_range_end = 260.0 if not path.contains("Stone") and not path.contains("stone") else 160.0
				mmi.visibility_range_end_margin = 20.0
				mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
				mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if path.contains("Bush") or path.contains("bush") else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mmi)
			count += list.size()
	steppe_count = count


var steppe_count := 0


## Meshes inside a .glb with their transforms relative to the scene root.
func _mesh_parts(path: String) -> Array:
	var root := (load(path) as PackedScene).instantiate() as Node3D
	var out := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var x := Transform3D.IDENTITY
		var cur: Node = mi
		while cur != null and cur != root:
			x = (cur as Node3D).transform * x
			cur = cur.get_parent()
		out.append([(mi as MeshInstance3D).mesh, x])
	root.free()
	return out


func _home_village() -> void:
	# beyond the northern edge, on a low plateau: seen from the crests
	landmark = Node3D.new()
	landmark.name = "HomeVillage"
	add_child(landmark)
	var c := Vector3(-30, -10.0, -760)
	_box("rock", c + Vector3(0, 8, 0), Vector3(260, 18, 120), 0.0, Color.WHITE, "", c.y - 2.0)
	_minaret(c + Vector3(0, 17, 0), 26.0)
	for k in 14:
		var p := c + Vector3(_rng.randf_range(-60, 60), 17, _rng.randf_range(-30, 30))
		var s := Vector3(_rng.randf_range(5, 9), _rng.randf_range(4, 7), _rng.randf_range(5, 9))
		_box("masonry", p + Vector3(0, s.y * 0.5, 0), s, 0.0, Color.WHITE, "", p.y)
	landmark.position = Vector3.ZERO

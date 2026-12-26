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

var _geo := {}           # [material key, place] -> Heap
var _mats := {}
var _bodies := {}        # group -> StaticBody3D
var _rng := RandomNumberGenerator.new()


var oasis_center := Vector3.ZERO
## The lowland ksar and its town (TownPlanner, OpenCastle's planner).
const TOWN_C := Vector2(160, 370)
const TOWN_R := 95.0
var town: TownPlanner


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
	# owner's drawing: the fortress on its mesa above the northern ksar
	var k0: Dictionary = terrain.layout["ksars"][0]
	_citadel(Vector3(float(k0["center"][0]), 0.0, float(k0["center"][1]) + 44.0))
	_planned_town()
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
	# the mesas of the owner's village drawings: warm layered sandstone, the
	# shadows a deep red-brown (not the open desert's navy)
	var rock_warm := rock.duplicate() as ShaderMaterial
	rock_warm.set_shader_parameter("shadow_col", Color(0.36, 0.17, 0.12))
	rock_warm.set_shader_parameter("red_amount", 0.6)
	rock_warm.set_shader_parameter("stroke_len", 3.2)
	rock_warm.set_shader_parameter("stroke_w", 0.5)
	_mats["rock_warm"] = rock_warm
	# owner's village drawings: plastered mud brick (paint_mud.gdshader)
	var mud := ShaderMaterial.new()
	mud.shader = load("res://game/shaders/paint_mud.gdshader")
	_mats["mud"] = mud


## What a merged mesh is made of while the world is being laid. One for every
## material and every PLACE metres: only what is in view is drawn, and only what
## is near throws a shadow.
const PLACE := 48.0
class Heap:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tints := PackedColorArray()
	var above := PackedVector2Array()     # UV2.y: height above the local ground
	var idx := PackedInt32Array()

	func put(v: Vector3, n: Vector3, c: Color, h: float) -> void:
		verts.append(v)
		norms.append(n)
		tints.append(c)
		above.append(Vector2(0.0, h))


func _heap(key: String, at: Vector3) -> Heap:
	var k := [key, floori(at.x / PLACE), floori(at.z / PLACE)]
	if not _geo.has(k):
		_geo[k] = Heap.new()
	return _geo[k]


# a cube of one metre: four corners a face, clockwise seen from outside (Godot front faces)
static var _cube_v := PackedVector3Array()
static var _cube_n := PackedVector3Array()
static var _cube_i := PackedInt32Array()


static func _cube() -> void:
	for f in [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
			[Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
			[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
			[Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
			[Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)],
			[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)]]:
		var c: Vector3 = f[0] * 0.5
		var du: Vector3 = f[1] * 0.5
		var dv: Vector3 = f[2] * 0.5
		var o := _cube_v.size()
		_cube_v.append_array([c - du - dv, c + du - dv, c + du + dv, c - du + dv])
		for i in 4:
			_cube_n.append(f[0])
		var turned: bool = (du * 2.0).cross((du + dv) * 2.0).dot(f[0]) > 0.0
		for i: int in ([0, 2, 1, 0, 3, 2] if turned else [0, 1, 2, 0, 2, 3]):
			_cube_i.append(o + i)


## Box into the merged mesh for `key`, optional collision in `group`.
## UV2.y carries the height above `ground_y` (the shader banks sand there).
func _box(key: String, center: Vector3, size: Vector3, yaw: float = 0.0, color: Color = Color.WHITE,
		group: String = "", ground_y: float = NAN, tilt: Vector3 = Vector3.ZERO) -> void:
	if _cube_v.is_empty():
		_cube()
	var b := Basis.from_euler(Vector3(tilt.x, yaw, tilt.z))
	var gy := center.y - size.y * 0.5 if is_nan(ground_y) else ground_y
	var h := _heap(key, center)
	var o := h.verts.size()
	var v: PackedVector3Array = Transform3D(b * Basis.from_scale(size), center) * _cube_v
	h.verts.append_array(v)
	h.norms.append_array(Transform3D(b, Vector3.ZERO) * _cube_n)
	for p in v:
		h.tints.append(color)
		h.above.append(Vector2(0.0, p.y - gy))
	for i in _cube_i:
		h.idx.append(o + i)
	if group != "":
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.transform = Transform3D(b, center)
		_body(group).add_child(col)


func _body(group: String) -> StaticBody3D:
	if not _bodies.has(group):
		var sb := StaticBody3D.new()
		sb.collision_layer = 1
		sb.add_to_group(group)
		_bodies[group] = sb      # enters the world in _commit(): with every shape put into
		                         # a body already there the engine builds it all anew
	return _bodies[group]


func _commit() -> void:
	for k: Array in _geo:
		var h: Heap = _geo[k]
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = h.verts
		arr[Mesh.ARRAY_NORMAL] = h.norms
		arr[Mesh.ARRAY_COLOR] = h.tints
		arr[Mesh.ARRAY_TEX_UV2] = h.above
		arr[Mesh.ARRAY_INDEX] = h.idx
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		var mi := MeshInstance3D.new()
		mi.name = "Batch_%s_%d_%d" % k
		mi.mesh = m
		mi.material_override = _mats.get(k[0], _mats["plain"])
		add_child(mi)
	_geo.clear()
	for sb: StaticBody3D in _bodies.values():
		if sb.get_parent() == null:
			add_child(sb)


# --- mud architecture (owner's village drawings) -----------------------------------

## A plastered mud-brick block: a rounded rectangle in plan (corner radius
## `r`), walls BATTERED (each face leans in by BATTER per metre of height:
## adobe is thick at the foot and thin at the top for stability, ~1/8 of the
## height at the base), the roof rim rolled over and the roof domed a little
## so rain runs off; the plaster undulates (hand-laid). Collision is the box.
const BATTER := 0.07
# the corners' directions round a block, their angles, and the triangles between five such rings and the roof's top
static var _round := PackedVector2Array()
static var _round_a := PackedFloat32Array()
static var _round_i := PackedInt32Array()


static func _rounding() -> void:
	var steps := 4
	for ci in 4:
		for j in steps + 1:
			var a := (float(ci) + float(j) / steps) * PI * 0.5
			_round.append(Vector2(cos(a), sin(a)))
			_round_a.append(a)
	var m := _round.size()
	for k in 4:
		for i in m:
			var i2 := (i + 1) % m
			_round_i.append_array([k * m + i, (k + 1) * m + i2, (k + 1) * m + i, k * m + i, k * m + i2, (k + 1) * m + i2])
	for i in m:
		_round_i.append_array([6 * m, 5 * m + (i + 1) % m, 5 * m + i])


func _mud_block(center_base: Vector3, size: Vector3, yaw: float, ground_y: float, tint: Color = Color.WHITE,
		r: float = 0.35, group: String = "rock", sink: float = 0.5, key: String = "mud", jag: float = 0.0) -> float:
	var b := Basis(Vector3.UP, yaw)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var hgt := size.y
	var ys := [-sink, hgt * 0.35, hgt * 0.7, hgt, hgt + 0.07]
	var last := ys.size() - 1
	if _round.is_empty():
		_rounding()
	var m := _round.size()
	var at := PackedVector3Array()         # ring by ring from the foot up …
	var facing := PackedVector3Array()
	for k in ys.size():
		var y: float = ys[k]
		var s: float = BATTER * maxf(y, 0.0) + (0.1 if k == last else 0.0)
		var ex := hx - s
		var ez := hz - s
		var rr := clampf(r - s * 0.3, 0.05, minf(ex, ez) * 0.9)
		var corner := [Vector2(ex - rr, ez - rr), Vector2(-(ex - rr), ez - rr), Vector2(-(ex - rr), -(ez - rr)), Vector2(ex - rr, -(ez - rr))]
		for i in m:
			var nn := _round[i]
			var pp: Vector2 = (corner[i * 4 / m] as Vector2) + nn * rr
			var wob := (_rng.randf() - 0.5) * 0.05 if k > 0 and k < last else 0.0
			if jag > 0.0:
				# rock: the outline breaks into buttresses and gullies (a
				# fixed pattern per angle, so every ring follows it)
				var a := _round_a[i]
				wob = (sin(a * 7.0 + center_base.x) * 0.5 + sin(a * 13.0 + center_base.z) * 0.3) * jag
			pp += nn * wob
			at.append(Vector3(pp.x, y, pp.y))
			facing.append(Vector3(nn.x, BATTER if k < last else 0.9, nn.y).normalized())
	# … the roof: a shallow dome over the rolled rim
	for i in m:
		at.append(at[last * m + i])
		facing.append(facing[last * m + i].lerp(Vector3.UP, 0.7).normalized())
	at.append(Vector3(0, hgt + 0.07 + 0.08, 0))
	facing.append(Vector3.UP)
	var h := _heap(key, center_base)
	var o := h.verts.size()
	var v: PackedVector3Array = Transform3D(b, center_base) * at
	h.verts.append_array(v)
	h.norms.append_array(Transform3D(b, Vector3.ZERO) * facing)
	for p in v:
		h.tints.append(tint)
		h.above.append(Vector2(0.0, p.y - ground_y))
	for i in _round_i:
		h.idx.append(o + i)
	if group != "":
		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(size.x, hgt + sink, size.z)
		col.shape = shape
		col.transform = Transform3D(b, center_base + Vector3(0, (hgt - sink) * 0.5, 0))
		_body(group).add_child(col)
	return center_base.y + hgt


## An arched opening (door / window) on a wall: a rectangle with a round top,
## laid as a fan into the `key` batch, facing `n`.
func _arch(key: String, base: Vector3, n: Vector3, w: float, h: float, color: Color) -> void:
	var up := Vector3.UP
	var right := up.cross(n).normalized()
	var hw := w * 0.5
	var pts: Array[Vector3] = [base - right * hw, base + right * hw, base + right * hw + up * (h - hw)]
	for k in 9:
		var a := float(k) / 8.0 * PI
		pts.append(base + up * (h - hw) + right * (cos(a) * hw) + up * (sin(a) * hw))
	pts.append(base - right * hw + up * (h - hw))
	var c := base + up * (h * 0.5)
	var heap := _heap(key, base)
	var o := heap.verts.size()
	heap.put(c, n, color, 2.0)
	for i in pts.size():
		heap.put(pts[i], n, color, 2.0)
		heap.idx.append_array([o, o + 1 + (i + 1) % pts.size(), o + 1 + i])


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
		_mud_block(Vector3(w["x"], base + 0.5, w["z"]), Vector3(w["w"] + 0.2, hgt - 0.5, w["d"] + 0.25), 0.0, base, Color(0.97, 0.94, 0.92), 0.3)
	_well(c, String(k["well"]))


func _house(p: Vector3, size: Vector3, yaw: float, sink: float, gz: float, gx: float, ground: float, fallen: bool = false, foundation: float = 0.5) -> void:
	var b := Basis(Vector3.UP, yaw)
	var tint := Color(1, 1, 1).lerp(Color(1.04, 0.97, 0.9), _rng.randf())
	var floor_y := p.y - sink
	var h := size.y if not fallen else size.y * _rng.randf_range(0.55, 0.8)
	var top := _mud_block(Vector3(p.x, floor_y, p.z), Vector3(size.x, h, size.z), yaw, ground, tint,
		_rng.randf_range(0.25, 0.6), "rock", foundation)
	var center := Vector3(p.x, floor_y + h * 0.5, p.z)
	if fallen:
		for k in 4:
			_box("mud", Vector3(center.x, top + 0.05, center.z) + b * Vector3(_rng.randf_range(-1, 1) * size.x * 0.35, 0, _rng.randf_range(-1, 1) * size.z * 0.35),
				Vector3(_rng.randf_range(0.6, 1.3), 0.35, _rng.randf_range(0.6, 1.3)), _rng.randf() * PI, tint, "", ground)
	# palm-wood beam ends poking out just below the roof line
	var inset_top := BATTER * h
	for k in int(size.x / 0.75):
		var t := (k + 0.5) / int(size.x / 0.75) - 0.5
		for sz in [-1.0, 1.0]:
			_box("wood", Vector3(center.x, top - 0.22, center.z) + b * Vector3(t * (size.x - 2.0 * inset_top), 0, sz * (size.z * 0.5 - inset_top + 0.12)),
				Vector3(0.1, 0.1, 0.32), yaw, WOOD)
	# a frame of poles on some roofs (shade, drying dates), as in the drawings
	if not fallen and _rng.randf() < 0.45:
		var px := size.x * 0.5 - inset_top - 0.45
		var pz := size.z * 0.5 - inset_top - 0.45
		var ph := _rng.randf_range(0.9, 1.3)
		for cx in [-1.0, 1.0]:
			for cz in [-1.0, 1.0]:
				_box("wood", Vector3(center.x, top + ph * 0.5, center.z) + b * Vector3(cx * px, 0, cz * pz), Vector3(0.08, ph, 0.08), yaw, WOOD_DARK)
		for cz in [-1.0, 1.0]:
			_box("wood", Vector3(center.x, top + ph, center.z) + b * Vector3(0, 0, cz * pz), Vector3(px * 2.0 + 0.3, 0.07, 0.07), yaw, WOOD_DARK)
		for k in 5:
			var t := (k + 0.5) / 5.0 - 0.5
			_box("wood", Vector3(center.x, top + ph + 0.06, center.z) + b * Vector3(t * px * 2.0, 0, 0), Vector3(0.05, 0.05, pz * 2.0 + 0.4), yaw + _rng.randf_range(-0.08, 0.08), WOOD)
	# an arched door on the side facing the courtyard/alley, small arched windows
	var face := Vector3(0, 0, -1.0 if gz > 0.0 else 1.0)
	if absf(gx) > absf(gz) * 1.6:
		face = Vector3(-1.0 if gx > 0.0 else 1.0, 0, 0)
	var wn := (b * face).normalized()
	var half_d := (size.z if face.z != 0.0 else size.x) * 0.5
	var door_h := minf(2.1, h - 0.4)
	if door_h > 1.2:
		var at := Vector3(center.x, floor_y, center.z) + wn * (half_d + 0.02)
		_arch("wood", at - wn * 0.0 + Vector3(0, -0.02, 0), wn, 1.3, door_h + 0.15, Color(0.12, 0.08, 0.06))
		_arch("wood", at + wn * 0.02, wn, 1.05, door_h, WOOD if _rng.randf() < 0.6 else WOOD_DARK)
	var wr := Vector3.UP.cross(wn).normalized()
	for k in _rng.randi_range(1, 2):
		var off := _rng.randf_range(0.25, 0.4) * (size.x if face.z != 0.0 else size.z) * (1.0 if k == 0 else -1.0)
		var wy := floor_y + h * 0.58
		var at := Vector3(center.x, wy, center.z) + wn * (half_d - BATTER * h * 0.58 + 0.02) + wr * off
		_arch("wood", at, wn, 0.38, 0.55, Color(0.07, 0.05, 0.04))


## The fortress on its mesa (owner's drawing): a sandstone mesa of stacked,
## receding strata (each layer set back ~6 % like an eroding caprock), the
## citadel on its flat top: battered mud ramparts with rounded merlons, round
## corner towers each crowned by a dome, a tall keep with arched windows, and
## a gate at the head of a ramp that climbs the mesa's flank to the town.
func citadel_center() -> Vector3:
	return _citadel_c


var _citadel_c := Vector3.ZERO


func _citadel(c: Vector3) -> void:
	var g := terrain.height(c.x, c.z)
	c.y = g
	_citadel_c = c
	var mw := 30.0
	var md := 22.0
	var mh := 13.0
	var rings := _mesa_organic(c, 17.5, 13.0, mh)
	# fallen blocks at the foot (talus)
	for k in 10:
		var a := _rng.randf() * TAU
		var at := c + Vector3(cos(a) * 17.5 * 2.45, 0, sin(a) * 13.0 * 1.8)
		var bs := _rng.randf_range(1.2, 2.6)
		_mud_block(_ground(at) - Vector3(0, 0.3, 0), Vector3(bs, bs * 0.7, bs * 0.85), _rng.randf() * PI, terrain.height(at.x, at.z),
			Color.WHITE, bs * 0.4, "rock", 0.3, "rock_warm", 0.25)
	var top := g + mh
	# the ramparts follow the rock's own rim (owner's drawing: walls on the
	# cliff edge), with square battered bastions on its outward bends
	_rampart(rings["top"], c, top, 1.6, 4.2, 1.3, true)
	# a lower wall partway down the slope ties the fortress into the hill
	# (only on the town side, as in the drawing: not a ring round the hill)
	_rampart(rings["mid"], c, float(rings["mid_y"]), -0.6, 2.4, 1.0, false, Vector3(0, 0, -1), 0.45)
	# inside: a crowd of buildings at different heights, tallest at the back
	var tint := Color(1.0, 0.93, 0.86)
	var blocks := [[Vector3(4.0, 0, -1.5), Vector3(9.0, 8.5, 7.0)], [Vector3(-5.5, 0, 1.0), Vector3(6.0, 5.5, 5.0)],
		[Vector3(-1.0, 0, 3.8), Vector3(5.0, 4.2, 4.0)], [Vector3(-7.0, 0, -3.0), Vector3(4.5, 6.5, 4.5)],
		[Vector3(8.5, 0, 3.0), Vector3(4.0, 5.0, 4.0)]]
	for bl in blocks:
		var o: Vector3 = bl[0]
		var sz: Vector3 = bl[1]
		var at := Vector3(c.x + o.x, top, c.z + o.z)
		var bt := _mud_block(at, sz, _rng.randf_range(-0.06, 0.06), top, tint.lerp(Color(1.05, 0.97, 0.9), _rng.randf()), 0.35)
		# stepped merlons along the roof edge
		for k in int(sz.x / 1.2):
			var x := -sz.x * 0.5 + 0.6 + k * 1.2 + BATTER * sz.y
			_mud_block(Vector3(at.x + x - BATTER * sz.y, bt, at.z + sz.z * 0.5 - BATTER * sz.y - 0.3), Vector3(0.55, 0.55, 0.5), 0.0, top, tint, 0.12, "", 0.05)
		for row in int(sz.y / 2.8):
			for k in int(sz.x / 2.0):
				var wy := top + 1.8 + row * 2.6
				var wx := -sz.x * 0.5 + 1.0 + k * 2.0
				_arch("wood", Vector3(at.x + wx, wy, at.z + sz.z * 0.5 - BATTER * (wy - top) + 0.03), Vector3(0, 0, 1), 0.5, 0.9, Color(0.08, 0.05, 0.04))
		if _rng.randf() < 0.5:
			var ph := 1.1
			for cx in [-1.0, 1.0]:
				_box("wood", Vector3(at.x + cx * (sz.x * 0.5 - 1.0), bt + ph * 0.5, at.z), Vector3(0.08, ph, 0.08), 0.0, WOOD_DARK)
			_box("wood", Vector3(at.x, bt + ph, at.z), Vector3(sz.x - 1.6, 0.07, 0.07), 0.0, WOOD_DARK)
	# a slender square tower (Chinguetti style) above the roofs
	_minaret(Vector3(c.x + 1.5, top, c.z - 4.5), 9.0)
	# the gate on the town side
	var gate := Vector3(c.x - 5.0, top, c.z - 9.5)
	_mud_block(gate, Vector3(5.0, 6.0, 3.0), 0.0, top, tint, 0.3)
	_arch("wood", gate + Vector3(0, 0, -1.48), Vector3(0, 0, -1), 2.4, 3.4, Color(0.1, 0.07, 0.05))
	_arch("wood", gate + Vector3(0, 0, -1.52), Vector3(0, 0, -1), 2.0, 3.1, WOOD_DARK)
	_hill_town(mh)



## An organic mesa, one continuous rock surface (owner: "make it look
## organic"). Its shape follows how a caprock mesa erodes:
##   * plan: an irregular, lobed outline (low harmonics of the angle);
##   * GULLIES: narrow vertical grooves cut down the faces by runoff, the same
##     at every height (the streaks of the reference painting);
##   * cliff: steep, leaning back a little, broken into LEDGES where harder
##     strata stand out (radius steps every few metres);
##   * TALUS: an apron of fallen rock at the foot, sloping at the angle of
##     repose of loose debris (~34 deg): r grows by (h_t - y) / tan(34 deg);
##   * the rim rolls over into the flat top the fortress stands on.
var _mesa_p := {}


## Horizontal radius of the hill surface at angle a and height y (the same
## profile _mesa_organic builds: lobes, gullies, ledges, concave flanks).
func _mesa_radius(a: float, y: float) -> float:
	var rx: float = _mesa_p["rx"]
	var rz: float = _mesa_p["rz"]
	var h: float = _mesa_p["h"]
	var ph: Array = _mesa_p["ph"]
	var lobes := 1.0 + 0.13 * sin(3.0 * a + ph[0]) + 0.07 * sin(5.0 * a + ph[1]) + 0.03 * sin(8.0 * a + ph[2])
	var gully := -0.055 * pow(absf(sin(11.0 * a + ph[3])), 6.0) - 0.025 * pow(absf(sin(23.0 * a + ph[1])), 8.0)
	var yy := maxf(y, 0.0)
	var ledge := 0.035 * smoothstep(0.75, 0.95, fposmod(yy, 2.6) / 2.6)
	var scale := lobes + gully + ledge - 0.012 * yy - 0.06 * pow(clampf((yy - (h - 1.2)) / 1.2, 0.0, 1.0), 2.0)
	var w := pow(clampf(1.0 - clampf(y / h, 0.0, 1.0) / 0.82, 0.0, 1.0), 1.9)
	var px := cos(a) * rx * (scale + 1.5 * w)
	var pz := sin(a) * rz * (scale + 0.8 * w)
	return Vector2(px, pz).length()


## The hill's surface point at angle a and height y.
func _mesa_point(a: float, y: float) -> Vector3:
	var c: Vector3 = _mesa_p["c"]
	var r := _mesa_radius(a, y)
	var d := Vector2(cos(a) * float(_mesa_p["rx"]), sin(a) * float(_mesa_p["rz"])).normalized()
	return Vector3(c.x + d.x * r, c.y + y, c.z + d.y * r)


func _mesa_organic(c: Vector3, rx: float, rz: float, h: float) -> Dictionary:
	var heap := _heap("rock_warm", c)
	var na := 72
	var ys: Array[float] = []
	for k in 40:
		ys.append(lerpf(-2.0, h, float(k) / 39.0))
	var ph := [_rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU, _rng.randf() * TAU]
	_mesa_p = {"c": c, "rx": rx, "rz": rz, "h": h, "ph": ph}
	var band := 2.6
	# owner's markup: the fortress crowns a HILL. A short cliff band under the
	# walls, then long concave flanks spreading to the desert floor (the
	# profile of a hill whose slopes are graded by runoff: steep at the top,
	# easing out toward the foot): r(u) = r_top + (r_base - r_top) (1 - u)^p
	var spread_x := 2.5
	var spread_z := 1.8
	var cliff_u := 0.82
	var p_conc := 1.9
	var grid: Array = []
	for y in ys:
		var row: Array[Vector3] = []
		for i in na:
			var a := TAU * float(i) / na
			var lobes := 1.0 + 0.13 * sin(3.0 * a + ph[0]) + 0.07 * sin(5.0 * a + ph[1]) + 0.03 * sin(8.0 * a + ph[2])
			var gully := -0.055 * pow(absf(sin(11.0 * a + ph[3])), 6.0) - 0.025 * pow(absf(sin(23.0 * a + ph[1])), 8.0)
			var r := lobes + gully
			var yy := maxf(y, 0.0)
			# cliff lean, strata ledges, the rolled rim
			var ledge := 0.035 * smoothstep(0.75, 0.95, fposmod(yy, band) / band)
			var lean := -0.012 * yy
			var rim := -0.06 * pow(clampf((yy - (h - 1.2)) / 1.2, 0.0, 1.0), 2.0)
			var scale := r + ledge + lean + rim
			var u := clampf(y / h, 0.0, 1.0)
			# below the cliff band the flank widens (concave, out to the foot)
			var w := pow(clampf(1.0 - u / cliff_u, 0.0, 1.0), p_conc)
			var px := cos(a) * rx * (scale + (spread_x - 1.0) * w)
			var pz := sin(a) * rz * (scale + (spread_z - 1.0) * w)
			row.append(Vector3(c.x + px, 0.0, c.z + pz))
		grid.append(row)
	# heights: follow the terrain at the foot, then the cliff
	for k in ys.size():
		for i in na:
			var v: Vector3 = grid[k][i]
			var gy := terrain.height(v.x, v.z)
			v.y = (gy - 2.0) if k == 0 else maxf(c.y + ys[k], gy - 0.3) if ys[k] < h * 0.3 else c.y + ys[k]
			grid[k][i] = v
	var faces := PackedVector3Array()
	var emit := func(v: Vector3, n: Vector3) -> void:
		heap.idx.append(heap.verts.size())
		heap.put(v, n, Color.WHITE, v.y - c.y)
		faces.append(v)
	var nrm := func(k: int, i: int) -> Vector3:
		var k0 := maxi(k - 1, 0)
		var k1 := mini(k + 1, ys.size() - 1)
		var up: Vector3 = grid[k1][i] - grid[k0][i]
		var tg: Vector3 = grid[k][(i + 1) % na] - grid[k][(i - 1 + na) % na]
		return tg.cross(up).normalized()
	for k in ys.size() - 1:
		for i in na:
			var i2 := (i + 1) % na
			var q := [[k, i], [k + 1, i2], [k + 1, i], [k, i], [k, i2], [k + 1, i2]]
			for e in q:
				emit.call(grid[e[0]][e[1]], nrm.call(e[0], e[1]))
	# the flat top, slightly domed
	var top: Array = grid[ys.size() - 1]
	var apex := Vector3(c.x, c.y + h + 0.3, c.z)
	for i in na:
		var i2 := (i + 1) % na
		for v in [apex, top[i2], top[i]]:
			emit.call(v, Vector3.UP)
	# collision: the exact rock surface
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	var col := CollisionShape3D.new()
	col.shape = shape
	_body("rock").add_child(col)
	var mid_k := int(ys.size() * 0.72)
	return {"top": grid[ys.size() - 1], "mid": grid[mid_k], "mid_y": c.y + ys[mid_k]}


## A rampart along a ring of rim points (inset toward `c` by `inset`):
## battered wall segments joined end to end, merlons on top, and square
## battered bastions (stepped merlon crowns) where the rim bends outward.
func _rampart(ring: Array, c: Vector3, y: float, inset: float, wall_h: float, thick: float, bastions: bool, arc_dir: Vector3 = Vector3.ZERO, arc_cos: float = -2.0) -> void:
	var tint := Color(1.0, 0.93, 0.86)
	var pts: Array[Vector3] = []
	var step := 3
	for i in range(0, ring.size(), step):
		var v: Vector3 = ring[i]
		var d := Vector3(v.x - c.x, 0, v.z - c.z)
		var p := c + d.normalized() * (d.length() - inset)
		p.y = y
		pts.append(p)
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		var mid := (a + b) * 0.5
		if arc_dir != Vector3.ZERO and Vector3(mid.x - c.x, 0, mid.z - c.z).normalized().dot(arc_dir) < arc_cos:
			continue
		var seg := Vector3(b.x - a.x, 0, b.z - a.z)
		var yaw := atan2(seg.x, seg.z) + PI * 0.5
		var gy := minf(terrain.height(mid.x, mid.z), y)
		_mud_block(Vector3(mid.x, y, mid.z), Vector3(seg.length() + thick * 0.8, wall_h, thick), yaw, gy, tint.lerp(Color(1.04, 0.96, 0.9), _rng.randf()), 0.2, "rock", y - gy + 1.0)
		for k in int(seg.length() / 1.3):
			var t := (k + 0.5) / int(seg.length() / 1.3)
			var mp := a.lerp(b, t)
			_mud_block(Vector3(mp.x, y + wall_h - BATTER * wall_h, mp.z), Vector3(0.6, 0.55, thick * 0.7), yaw, y, tint, 0.12, "", 0.05)
	if not bastions:
		return
	for i in n:
		var prev := pts[(i - 1 + n) % n]
		var cur := pts[i]
		var nxt := pts[(i + 1) % n]
		var outward := (Vector3(cur.x - c.x, 0, cur.z - c.z)).normalized()
		var bend := ((prev + nxt) * 0.5 - cur).dot(outward)
		if bend < -0.15 or i % 4 == 0:
			var th := wall_h + 2.4
			var yaw := atan2(outward.x, outward.z)
			var tt := _mud_block(Vector3(cur.x, y, cur.z), Vector3(3.2, th, 3.2), yaw, y, tint, 0.3, "rock", 1.5)
			for cx in [-1.0, 1.0]:
				for cz in [-1.0, 1.0]:
					var o := Basis(Vector3.UP, yaw) * Vector3(cx * 1.05, 0, cz * 1.05)
					_mud_block(Vector3(cur.x + o.x, tt, cur.z + o.z), Vector3(0.6, 0.75, 0.6), yaw, y, tint, 0.15, "", 0.05)
			_arch("wood", Vector3(cur.x, y + th * 0.62, cur.z) + outward * (1.6 - BATTER * th * 0.62 + 0.03), outward, 0.32, 0.8, Color(0.08, 0.05, 0.04))


## The town climbing the hill to the fortress (owner's drawing): terraces of
## mud houses on the town-facing flank, each standing at the hill's surface
## height at its spot (solved from the same profile), backs dug into the
## slope (deep foundations hidden in the rock), doors facing downhill;
## every few houses a gap leaves a lane up toward the gate.
func _hill_town(h: float) -> void:
	var rows := [1.2, 2.9, 4.6, 6.3]
	for ri in rows.size():
		var y: float = rows[ri]
		# the arc facing the ksar (south, -z): angles around -90 deg
		var a := deg_to_rad(-140.0 + ri * 6.0)
		var a_end := deg_to_rad(-40.0 - ri * 6.0)
		var k := 0
		while a < a_end:
			var p := _mesa_point(a, y)
			var out := Vector3(cos(a) * float(_mesa_p["rx"]), 0, sin(a) * float(_mesa_p["rz"])).normalized()
			k += 1
			var w := _rng.randf_range(3.6, 5.0)
			var r := _mesa_radius(a, y)
			if k % 4 != 0:       # every fourth spot: a lane
				var size := Vector3(w, _rng.randf_range(3.0, 4.2), _rng.randf_range(3.4, 4.4))
				var yaw := atan2(-out.x, -out.z)
				var at := p + out * (size.z * 0.5 + 0.2)
				var ground := terrain.height(at.x, at.z)
				_house(Vector3(at.x, at.y, at.z), size, yaw, 0.0, 1.0, 0.0, ground, false, 3.5)
			a += (w + _rng.randf_range(0.6, 1.4)) / maxf(r, 1.0)


func _dome(base: Vector3, r: float, mat: Material) -> void:
	var d := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = r
	sm.height = r * 2.0
	sm.is_hemisphere = true
	sm.radial_segments = 16
	sm.rings = 6
	d.mesh = sm
	d.material_override = mat
	d.position = base
	add_child(d)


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
		sm.radial_segments = 16
		sm.rings = 8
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
		if in_town(x, z):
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


var _hulls := {}         # mesh -> its convex shape: every copy of a rock shares it


func _prop(path: String, at: Vector3, scale: float, yaw: float, collide: bool = false, sink: float = 0.0) -> Node3D:
	if not _prop_cache.has(path):
		_prop_cache[path] = load(path)
	var n := (_prop_cache[path] as PackedScene).instantiate() as Node3D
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
			var of := (mi as MeshInstance3D).mesh
			if not _hulls.has(of):
				_hulls[of] = of.create_convex_shape(true, true)
			cs.shape = _hulls[of]
			cs.transform = (mi as Node3D).transform
			body.add_child(cs)
	add_child(n)                                     # (complete: a body in the world is worked out anew with every shape it gets)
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
		if in_town(x, z):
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
		if absf(z + 65.0) < 50.0 or in_town(x, z):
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
		if in_town(x, z):
			continue
		# (which way the ground faces is sixty-four heights: asked only where chance
		# and the clusters have not said no already, which is one place in five)
		var roll := _rng.randf()
		var path := ""
		var sc := 1.0
		var tilt := 0.0
		var c := 0.0
		var n: Vector3
		if roll < 0.75:
			c = 0.5 + 0.5 * cluster.get_noise_2d(x, z)
		if roll < 0.55:
			var want := smoothstep(0.35, 0.8, c)
			var r := _rng.randf()
			if r > want * 0.9:
				continue
			n = terrain.normal_at(x, z)
			if r > smoothstep(0.86, 0.985, n.y) * want * 0.9:
				continue
			path = "paint_shrub"
			sc = _rng.randf_range(0.35, 0.8) * (0.7 + 0.5 * c)
		elif roll < 0.75:
			var want := smoothstep(0.3, 0.7, c)
			var r := _rng.randf()
			if r > want:
				continue
			n = terrain.normal_at(x, z)
			if r > smoothstep(0.86, 0.985, n.y) * want:
				continue
			path = kinds["tuft"][_rng.randi() % 2]
			sc = _rng.randf_range(0.6, 1.4) if path.contains("grass_") else _rng.randf_range(0.3, 0.55)
		elif roll < 0.97:
			var rg := 0.5 + 0.5 * reg.get_noise_2d(x, z)
			n = terrain.normal_at(x, z)
			if n.y < 0.975 or _rng.randf() > smoothstep(0.62, 0.8, rg):
				continue
			path = kinds["gravel"][_rng.randi() % 3]
			sc = _rng.randf_range(0.12, 0.38)
		else:
			n = terrain.normal_at(x, z)
			if _rng.randf() > smoothstep(0.86, 0.985, n.y):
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
		if path.contains("dead_tree"):
			for part in parts:
				part[0] = Vegetation.with_levels(part[0], [0.16, 0.32, 0.6] as Array[float])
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
				var biggest := 0.0
				for i in list.size():
					var at := (list[i] as Transform3D) * (part[1] as Transform3D)
					mm.set_instance_transform(i, at)
					var sc := at.basis.get_scale().abs()
					biggest = maxf(biggest, maxf(sc.x, maxf(sc.y, sc.z)))
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				mmi.lod_bias = biggest       # the engine knows how far a tile is, not how small the copies in it are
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


# --- the lowland ksar and its town (TownPlanner: OpenCastle's planner) -------------

## Is (x, z) taken by the planned town (anything but open sand)? The scatters
## (rocks, shrubs, acacias) keep off its streets, courts and buildings.
func in_town(x: float, z: float) -> bool:
	if town == null or Vector2(x, z).distance_to(TOWN_C) > TOWN_R + 70.0:
		return false
	var k := town.land(Vector2(x, z))
	return k != TownPlanner.L.FREE and k != 255


func town_center() -> Vector3:
	return _ground(Vector3(TOWN_C.x, 0, TOWN_C.y))


## Plan (TownPlanner) and build the lowland ksar: the gate toward the caravan
## route, the town outside it; everything in the same mud as the other ksour.
func _planned_town() -> void:
	town = TownPlanner.new(terrain, TOWN_C, 4242, 300.0)
	# the gate looks toward the nearest point of the caravan route
	var route: Array = terrain.layout["route"]
	var near := Vector2(route[0][0], route[0][1])
	for i in range(route.size() - 1):
		var q := Geometry2D.get_closest_point_to_segment(TOWN_C, Vector2(route[i][0], route[i][1]), Vector2(route[i + 1][0], route[i + 1][1]))
		if q.distance_to(TOWN_C) < near.distance_to(TOWN_C):
			near = q
	town.lay_ksar(TOWN_C, (near - TOWN_C).normalized(), 56.0, "quad", 17.0, 2.2, 1.2, 6.0)
	# (it grows toward the route but stops ~45 m short of it: the caravan
	# route and the dunes either side of it stay open sand to ride)
	town.lay_town(minf(TOWN_R * 0.7, TOWN_C.distance_to(near) * 0.45))
	town.lay_market_stalls()
	_rng.seed = 4242
	var tint := Color(1.0, 0.93, 0.86)
	for it in town.items:
		var at: Vector2 = it["at"] if it.has("at") else Vector2.ZERO
		match it["kind"]:
			"tower":
				_town_tower(it, tint)
			"curtain":
				_town_curtain(it, tint)
			"gate":
				_town_gate(it, tint)
			"agadir":
				_town_agadir(it, tint)
			"mosque":
				_town_mosque(it, tint)
			"house":
				var y: float = it["y"]
				_rng.seed = int(at.x * 131.0 + at.y * 71.0)
				# the door on the front (+Z: gz < 0 picks the +Z face in _house)
				_house(Vector3(at.x, y, at.y), Vector3(it["w"], it["h"], it["d"]), it["yaw"], 0.0, -1.0, 0.0,
					y - float(it["base"]), false, float(it["base"]) + 0.5)
			"court":
				_town_court(it, tint)
			"well":
				_well(Vector3(at.x, 0, at.y), "working")
			"stall":
				_town_stall(it)
			"palm":
				var lean := Vector3(_rng.randf_range(-0.6, 0.6), 0, _rng.randf_range(-0.6, 0.6))
				_town_palm(Vector3(at.x, float(it["y"]) - 0.05, at.y), float(it["h"]), lean)


func _town_palm(at: Vector3, tall: float, lean: Vector3) -> void:
	Vegetation.date_palm(self, at, tall, lean, _rng, false)


func _town_tower(it: Dictionary, tint: Color) -> void:
	var at: Vector2 = it["at"]
	var s: float = float(it["r"]) * 2.0
	var y: float = it["y"]
	var h: float = it["h"]
	var yaw: float = it["yaw"]
	var top := _mud_block(Vector3(at.x, y, at.y), Vector3(s, h, s), yaw, y - float(it["foot"]),
		tint.lerp(Color(1.04, 0.96, 0.9), _rng.randf()), 0.3, "rock", float(it["foot"]) + 0.5)
	# stepped merlons at the corners and a slit window looking out
	var b := Basis(Vector3.UP, yaw)
	var e := s * 0.5 - BATTER * h - 0.3
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var o := b * Vector3(cx * e, 0, cz * e)
			_mud_block(Vector3(at.x + o.x, top - 0.05, at.y + o.z), Vector3(0.6, 0.8, 0.6), yaw, y, tint, 0.15, "", 0.05)
	var out := b * Vector3(0, 0, 1)
	_arch("wood", Vector3(at.x, y + h * 0.66, at.y) + out * (s * 0.5 - BATTER * h * 0.66 + 0.03), out, 0.3, 0.8, Color(0.08, 0.05, 0.04))


func _town_curtain(it: Dictionary, tint: Color) -> void:
	var at: Vector2 = it["at"]
	var y: float = it["y"]
	var h: float = it["h"]
	var len: float = it["len"]
	var yaw: float = it["yaw"]
	var th: float = it["thick"]
	_mud_block(Vector3(at.x, y, at.y), Vector3(len + th * 0.8, h, th), yaw, y - float(it["foot"]),
		tint.lerp(Color(1.04, 0.96, 0.9), _rng.randf()), 0.2, "rock", float(it["foot"]) + 0.5)
	var a: Vector2 = it["a"]
	var b: Vector2 = it["b"]
	var n := int(len / 1.3)
	for k in n:
		var mp := a.lerp(b, (k + 0.5) / n)
		_mud_block(Vector3(mp.x, y + h - BATTER * h, mp.y), Vector3(0.6, 0.55, th * 0.7), yaw, y, tint, 0.12, "", 0.05)


func _town_gate(it: Dictionary, tint: Color) -> void:
	var at: Vector2 = it["at"]
	var y: float = it["y"]
	var h: float = it["h"]
	var yaw: float = it["yaw"]
	var half: float = it["half"]
	var b := Basis(Vector3.UP, yaw)
	var out := b * Vector3(0, 0, 1)
	var right := b * Vector3(1, 0, 0)
	var d: float = float(it["thick"]) + 2.4
	# two towers either side of the passage, a lintel block over it
	for sd in [-1.0, 1.0]:
		var c: Vector3 = Vector3(at.x, y, at.y) + right * (float(sd) * (half - 1.25))
		var tt := _mud_block(c, Vector3(2.5, h + 1.2, d), yaw, y - float(it["foot"]), tint, 0.3, "rock", float(it["foot"]) + 0.5)
		for k in 2:
			_mud_block(c + right * (0.6 * (k * 2 - 1)) + Vector3(0, tt - y - 0.05, 0), Vector3(0.6, 0.8, 0.6), yaw, y, tint, 0.15, "", 0.05)
	var lintel_y := y + 4.2
	_mud_block(Vector3(at.x, lintel_y, at.y), Vector3(half * 2.0 - 4.6, h - 4.2, d), yaw, lintel_y, tint, 0.2, "rock", 0.05)
	# the arch: dark opening, then the doors, on both faces
	for sd in [1.0, -1.0]:
		var face: Vector3 = out * float(sd)
		_arch("wood", Vector3(at.x, y, at.y) + face * (d * 0.5 + 0.02), face, 2.5, 4.3, Color(0.1, 0.07, 0.05))
	_arch("wood", Vector3(at.x, y, at.y) + out * (d * 0.5 + 0.05), out, 2.1, 3.9, WOOD_DARK)


## The agadir: the ksar's fortified granary, a tall battered tower-house,
## rows of small store windows, palm-beam ends, a stepped crown.
func _town_agadir(it: Dictionary, tint: Color) -> void:
	var at: Vector2 = it["at"]
	var y: float = it["y"]
	var h: float = it["h"]
	var s: float = it["side"]
	var yaw: float = it["yaw"]
	var b := Basis(Vector3.UP, yaw)
	var top := _mud_block(Vector3(at.x, y, at.y), Vector3(s, h, s), yaw, y - float(it["base"]), tint, 0.35, "rock", float(it["base"]) + 0.5)
	var e := s * 0.5 - BATTER * h - 0.3
	for k in int(s / 1.2):
		var t := -e + (k + 0.5) * (2.0 * e) / int(s / 1.2)
		for f in 4:
			var fb := Basis(Vector3.UP, yaw + f * PI * 0.5)
			var o := fb * Vector3(t, 0, e)
			_mud_block(Vector3(at.x + o.x, top - 0.05, at.y + o.z), Vector3(0.5, 0.6, 0.5), yaw, y, tint, 0.12, "", 0.05)
	for f in 4:
		var fb := Basis(Vector3.UP, yaw + f * PI * 0.5)
		var n := fb * Vector3(0, 0, 1)
		var right := fb * Vector3(1, 0, 0)
		for row in int((h - 3.0) / 2.4):
			var wy := 2.6 + row * 2.4
			for k in 3:
				var x := (k - 1) * s * 0.28
				_arch("wood", Vector3(at.x, y + wy, at.y) + right * x + n * (s * 0.5 - BATTER * wy + 0.03), n, 0.32, 0.5, Color(0.07, 0.05, 0.04))
		for k in 4:
			var x := (k - 1.5) * s * 0.22
			_box("wood", Vector3(at.x, top - 0.6, at.y) + right * x + n * (s * 0.5 - BATTER * (h - 0.6) + 0.12), Vector3(0.11, 0.11, 0.34), yaw + f * PI * 0.5, WOOD)
	var front := b * Vector3(0, 0, 1)
	_arch("wood", Vector3(at.x, y, at.y) + front * (s * 0.5 + 0.03), front, 1.2, 2.0, WOOD_DARK)


## The mosque: a low prayer hall, its qibla wall to the east, the minaret at
## the corner opposite the mihrab (as the Saharan mosques stand), the door
## facing the court.
func _town_mosque(it: Dictionary, tint: Color) -> void:
	var at: Vector2 = it["at"]
	var y: float = it["y"]
	var yaw: float = it["yaw"]
	var wc: float = it["w"]
	var lc: float = it["l"]
	var b := Basis(Vector3.UP, yaw)
	var hall := _mud_block(Vector3(at.x, y, at.y), Vector3(wc, 4.4, lc), yaw, y - float(it["base"]), tint.lerp(Color(1.05, 1.0, 0.95), 0.4), 0.35, "rock", float(it["base"]) + 0.5)
	# the mihrab: a half-round bay on the qibla wall
	var back := b * Vector3(0, 0, -1)
	_mud_block(Vector3(at.x, y, at.y) + back * (lc * 0.5 + 0.6), Vector3(2.0, 3.6, 1.6), yaw, y, tint, 0.75, "rock", float(it["base"]) + 0.5)
	# rounded merlons along the roof edge
	var e := wc * 0.5 - BATTER * 4.4 - 0.25
	for k in int(lc / 1.5):
		var t := -lc * 0.5 + 0.75 + k * 1.5
		for sd in [-1.0, 1.0]:
			var o := b * Vector3(sd * e, 0, t)
			_mud_block(Vector3(at.x + o.x, hall - 0.05, at.y + o.z), Vector3(0.45, 0.6, 0.45), yaw, y, tint, 0.2, "", 0.05)
	var front := b * Vector3(0, 0, 1)
	var right := b * Vector3(1, 0, 0)
	var corner := Vector3(at.x, y, at.y) + front * (lc * 0.5 - 1.6) + right * (wc * 0.5 - 1.6)
	_minaret(corner, 11.0)
	_arch("wood", Vector3(at.x, y, at.y) + front * (lc * 0.5 + 0.03), front, 1.5, 2.6, Color(0.1, 0.07, 0.05))
	_arch("wood", Vector3(at.x, y, at.y) + front * (lc * 0.5 + 0.06), front, 1.2, 2.4, WOOD)
	for sd in [-1.0, 1.0]:
		_arch("wood", Vector3(at.x, y + 2.2, at.y) + front * (lc * 0.5 - BATTER * 2.2 + 0.03) + right * (sd * wc * 0.28), front, 0.5, 0.8, Color(0.07, 0.05, 0.04))


## A house's court: its walls round the back of the plot (behind the house).
func _town_court(it: Dictionary, tint: Color) -> void:
	var pts: Array = [it["a"], it["d"], it["c"], it["b"]]
	var h: float = it["h"]
	for i in 3:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		var len := a.distance_to(b)
		if len < 0.8:
			continue
		var mid := a.lerp(b, 0.5)
		var gy := minf(terrain.height(a.x, a.y), terrain.height(b.x, b.y))
		var top := maxf(terrain.height(a.x, a.y), terrain.height(b.x, b.y))
		var yaw := atan2(b.x - a.x, b.y - a.y) + PI * 0.5
		_mud_block(Vector3(mid.x, top, mid.y), Vector3(len + 0.3, h, 0.45), yaw, gy, tint.lerp(Color(1.03, 0.95, 0.88), _rng.randf()),
			0.12, "rock", top - gy + 0.4)


## A market stall: four poles and a cloth awning, a low bench of goods.
func _town_stall(it: Dictionary) -> void:
	var at: Vector2 = it["at"]
	var y: float = it["y"]
	var yaw: float = it["yaw"]
	var b := Basis(Vector3.UP, yaw)
	var sw: float = it["w"]
	var sd: float = it["d"]
	for cx in [-1.0, 1.0]:
		for cz in [-1.0, 1.0]:
			var ph := 2.2 if cz > 0.0 else 1.9
			var o := b * Vector3(cx * sw * 0.5, 0, cz * sd * 0.5)
			_box("wood", Vector3(at.x + o.x, y + ph * 0.5, at.y + o.z), Vector3(0.07, ph, 0.07), yaw, WOOD_DARK)
	var cloth: Color = [Color(0.62, 0.22, 0.14), Color(0.86, 0.74, 0.52), Color(0.2, 0.3, 0.42)][_rng.randi() % 3]
	_box("wood", Vector3(at.x, y + 2.08, at.y), Vector3(sw + 0.3, 0.04, sd + 0.3), yaw, cloth, "", y, Vector3(-0.14, 0, 0))
	_box("wood", Vector3(at.x, y + 0.35, at.y), Vector3(sw * 0.8, 0.7, sd * 0.45), yaw, WOOD, "rock", y)

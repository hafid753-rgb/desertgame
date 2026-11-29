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


## Before the terrain mesh is built: flatten the ground under the ksour and
## the oasis (the terrain reads `pans` while it samples heights).
func plan(t: JourneyTerrain) -> void:
	terrain = t
	empty_ksar_center = _ground(Vector3(-36, 0, 175))
	oasis_ksar_center = _ground(Vector3(18, 0, -405))
	oasis_center = Vector3(-36, oasis_ksar_center.y - 0.4, -446)
	terrain.pans.append([empty_ksar_center.x, empty_ksar_center.z, 34.0, empty_ksar_center.y])
	terrain.pans.append([oasis_ksar_center.x, oasis_ksar_center.z, 34.0, oasis_ksar_center.y])
	terrain.pans.append([oasis_center.x, oasis_center.z, 26.0, oasis_center.y])


func build(t: JourneyTerrain) -> void:
	terrain = t
	_rng.seed = 1979
	_materials()
	spawn = _ground(Vector3(10, 0, 470))
	_ksar(empty_ksar_center, 31, 0.55, "dry")
	_ksar(oasis_ksar_center, 47, 0.25, "working")
	_minaret(oasis_ksar_center + Vector3(-9.0, 0, -9.0), 13.0)
	_escarpment()
	_buttes()
	_cairns()
	_acacias()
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
	var rock := ShaderMaterial.new()
	rock.shader = sh
	rock.set_shader_parameter("mode", 1)
	rock.set_shader_parameter("stone_a", Color(0.55, 0.33, 0.24))
	rock.set_shader_parameter("stone_b", Color(0.48, 0.3, 0.23))
	rock.set_shader_parameter("stone_c", Color(0.66, 0.45, 0.33))
	rock.set_shader_parameter("sand_height", 1.2)
	_mats["rock"] = rock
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


func _drift(at: Vector3, radius: float, height: float) -> void:
	# a sand drift banked against a wall: a squashed half-ellipsoid
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 16
	sm.rings = 8
	mi.mesh = sm
	mi.scale = Vector3(radius, height, radius * 0.7)
	mi.position = at
	var m := StandardMaterial3D.new()
	m.albedo_color = SAND
	m.roughness = 1.0
	mi.material_override = m
	add_child(mi)


# --- ksar ------------------------------------------------------------------------

## A ksar: house blocks on a jittered grid around a courtyard with a well,
## narrow alleys between blocks, some roofs fallen in, windward walls
## half-buried by drifts. `buried` 0..1.
func _ksar(c: Vector3, seed_v: int, buried: float, well_kind: String) -> void:
	_rng.seed = seed_v
	var cell := 6.4
	var cols := 6
	var rows := 5
	for j in rows:
		for i in cols:
			var gx := (i - (cols - 1) * 0.5) * cell
			var gz := (j - (rows - 1) * 0.5) * cell
			# courtyard in the middle, and alleys: every block keeps a 1.6-2 m gap
			if absf(gx) < cell * 0.9 and absf(gz) < cell * 0.6:
				continue
			if _rng.randf() < 0.12:
				continue   # a gap: collapsed house, rubble only
			var w := cell - _rng.randf_range(1.5, 2.2)
			var d := cell - _rng.randf_range(1.5, 2.2)
			var hgt := _rng.randf_range(3.0, 4.6)
			var sink := buried * _rng.randf_range(0.3, 1.6) if gz < 0.0 else buried * 0.3
			var p := c + Vector3(gx + _rng.randf_range(-0.4, 0.4), 0, gz + _rng.randf_range(-0.4, 0.4))
			var yaw := _rng.randf_range(-0.05, 0.05)
			_house(p, Vector3(w, hgt, d), yaw, sink, gz, gx, c.y)
	# low enclosure wall with a gate on the south side
	var half := Vector2(cols * cell * 0.5 + 2.0, rows * cell * 0.5 + 2.0)
	for side in 4:
		var horiz := side < 2
		var len := half.x * 2.0 if horiz else half.y * 2.0
		var segs := int(len / 4.0)
		for k in segs:
			var t := (k + 0.5) / segs - 0.5
			if side == 0 and absf(t) < 0.08:
				continue  # gate
			var pos := c + (Vector3(t * len, 0, half.y if side == 0 else -half.y) if horiz else Vector3(half.x if side == 2 else -half.x, 0, t * len))
			var hh := _rng.randf_range(1.2, 2.2) * (0.6 if _rng.randf() < 0.2 else 1.0)
			_box("masonry", pos + Vector3(0, hh * 0.5 - 0.3, 0), Vector3(4.05 if horiz else 0.7, hh, 0.7 if horiz else 4.05), 0.0, Color.WHITE, "rock", c.y)
	_well(c + Vector3(0, 0, 0), well_kind)
	# drifts on the windward (south) side
	for k in 7:
		_drift(c + Vector3(_rng.randf_range(-half.x, half.x), -0.5, half.y + _rng.randf_range(-1.0, 2.0)),
			_rng.randf_range(2.5, 5.5), _rng.randf_range(0.9, 2.0 + buried * 2.0))


func _house(p: Vector3, size: Vector3, yaw: float, sink: float, gz: float, gx: float, ground: float) -> void:
	var b := Basis(Vector3.UP, yaw)
	var center := p + Vector3(0, size.y * 0.5 - sink, 0)
	var tint := Color(1, 1, 1).lerp(Color(0.92, 0.9, 0.95), _rng.randf())
	_box("masonry", center, size, yaw, tint, "rock", ground)
	var top := center.y + size.y * 0.5
	var fallen := _rng.randf() < 0.3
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
	w.position = c + Vector3(0, 0, 0)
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
			_box("rock", Vector3(x, bottom + hgt * 0.5, z), Vector3(cs + 0.6, hgt, cs + 0.6), _rng.randf_range(-0.06, 0.06),
				Color(1, 1, 1).lerp(Color(0.9, 0.88, 0.92), _rng.randf()), "rock", g)
			# a ledge band part-way up the south face: hand- and foot-holds read
			if zi == 0 and _rng.randf() < 0.55:
				var ly := g + _rng.randf_range(3.5, 7.0)
				_box("rock", Vector3(x, ly, z + cs * 0.5 + 0.5), Vector3(cs * 0.8, 0.5, 1.2), 0.0, Color.WHITE, "rock", g)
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
	while placed < 26 and tries < 400:
		tries += 1
		var x := _rng.randf_range(-480, 480)
		var z := _rng.randf_range(-480, 480)
		if z < 0.0 and z > -120.0:
			continue
		var n := terrain.normal_at(x, z)
		if n.y < 0.97:
			continue   # acacias stand in the flat troughs (interdune corridors)
		Vegetation.acacia(self, _ground(Vector3(x, 0, z)) - Vector3(0, 0.1, 0), _rng.randf_range(0.8, 1.3), _rng)
		placed += 1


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

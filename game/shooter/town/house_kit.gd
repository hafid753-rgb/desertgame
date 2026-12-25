class_name HouseKit
extends RefCounted
## One house made from its size: 5 types, each in 3 states. Everything is boxes
## in one mesh with vertex colours (one draw a house), and the same boxes are
## what one walks into. Local axes: x along the front, z into the house (the
## front is at -d/2), y up.
enum Type { KIOSK, COURT, VILLA, GRAND, BLOCK }
enum State { OPEN, RUINED, CLOSED }

const STOREY := 3.1
const SLAB := 0.18
const WALL := 0.2
const DOOR := Vector2(1.15, 2.25)
const NO_DOOR := -1000.0         # (a door left of the middle is at a negative place)
const PAINT := ["e4dcc8", "efe9dc", "d9c39c", "d8b48c", "cfae86", "c9b7a0", "bfc4bc", "d2a884"]
const TRIM := ["8a3b2a", "2f5d6e", "6b5138", "e8e2d4", "3c5a3a"]


## Which type a footprint gets (w, d in metres).
static func type_for(w: float, d: float, rng: RandomNumberGenerator) -> Type:
	var a := w * d
	if a < 55.0:
		return Type.KIOSK
	if a < 140.0:
		return Type.COURT
	if a < 260.0:
		return Type.VILLA
	return Type.GRAND if rng.randf() < 0.65 else Type.BLOCK


static func storeys_of(t: Type) -> int:
	return [1, 1, 2, 2, 4][t]


var boxes: Array = []          # [AABB, Color, solid]
var _rng := RandomNumberGenerator.new()
var _state: State
var _paint: Color
var _trim: Color


static func make(w: float, d: float, t: Type, s: State, seed_: int) -> HouseKit:
	var k := HouseKit.new()
	k._rng.seed = seed_
	k._state = s
	k._paint = Color(PAINT[k._rng.randi() % PAINT.size()])
	k._trim = Color(TRIM[k._rng.randi() % TRIM.size()])
	k._build(w, d, t)
	return k


func mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b: Array in boxes:
		_cube(st, b[0], b[1])
	var m := st.commit()
	m.surface_set_material(0, material())
	return m


func body() -> StaticBody3D:
	var sb := StaticBody3D.new()
	for b: Array in boxes:
		if not b[2]:
			continue
		var c := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = (b[0] as AABB).size
		c.shape = sh
		c.position = (b[0] as AABB).get_center()
		sb.add_child(c)
	return sb


static var _mat: StandardMaterial3D
static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.95
	return _mat


static func _cube(st: SurfaceTool, a: AABB, col: Color) -> void:
	var p := a.position
	var e := a.end
	var f := [
		[Vector3.LEFT, Vector3(p.x, p.y, p.z), Vector3(p.x, p.y, e.z), Vector3(p.x, e.y, e.z), Vector3(p.x, e.y, p.z)],
		[Vector3.RIGHT, Vector3(e.x, p.y, e.z), Vector3(e.x, p.y, p.z), Vector3(e.x, e.y, p.z), Vector3(e.x, e.y, e.z)],
		[Vector3.FORWARD, Vector3(e.x, p.y, p.z), Vector3(p.x, p.y, p.z), Vector3(p.x, e.y, p.z), Vector3(e.x, e.y, p.z)],
		[Vector3.BACK, Vector3(p.x, p.y, e.z), Vector3(e.x, p.y, e.z), Vector3(e.x, e.y, e.z), Vector3(p.x, e.y, e.z)],
		[Vector3.UP, Vector3(p.x, e.y, e.z), Vector3(e.x, e.y, e.z), Vector3(e.x, e.y, p.z), Vector3(p.x, e.y, p.z)],
		[Vector3.DOWN, Vector3(p.x, p.y, p.z), Vector3(e.x, p.y, p.z), Vector3(e.x, p.y, e.z), Vector3(p.x, p.y, e.z)]]
	for q: Array in f:
		st.set_color(col)
		st.set_normal(q[0])
		for i in [1, 3, 2, 1, 4, 3]:
			st.add_vertex(q[i])


func _add(x0: float, y0: float, z0: float, x1: float, y1: float, z1: float, col: Color, solid := true) -> void:
	if x1 - x0 > 0.01 and y1 - y0 > 0.01 and z1 - z0 > 0.01:
		boxes.append([AABB(Vector3(x0, y0, z0), Vector3(x1 - x0, y1 - y0, z1 - z0)), col, solid])


## A wall along x (along = true) or z, from a to b at place c, with holes
## [from, width, sill, head]. A ruined one is broken off unevenly.
func _wall(along: bool, a: float, b: float, c: float, y: float, h: float, holes: Array, col: Color, broken: float) -> void:
	var piece := func(s0: float, s1: float, y0: float, y1: float) -> void:
		if along:
			_add(s0, y0, c - WALL * 0.5, s1, y1, c + WALL * 0.5, col)
		else:
			_add(c - WALL * 0.5, y0, s0, c + WALL * 0.5, y1, s1, col)
	var cuts := [a, b]
	for o: Array in holes:
		cuts.append_array([o[0], o[0] + o[1]])
	if broken > 0.0:
		var s := a + 1.2
		while s < b - 0.6:
			cuts.append(s)
			s += 1.2
	cuts.sort()
	for i in cuts.size() - 1:
		var s0: float = cuts[i]
		var s1: float = cuts[i + 1]
		if s0 < a or s1 > b or s1 - s0 < 0.02:
			continue
		var top := h
		if _rng.randf() < broken:
			top = h * _rng.randf_range(0.15, 0.8)
		var hole: Array = []
		for o: Array in holes:
			if s0 >= o[0] - 0.01 and s1 <= o[0] + o[1] + 0.01:
				hole = o
		if hole.is_empty():
			piece.call(s0, s1, y, y + top)
		else:
			piece.call(s0, s1, y, y + minf(hole[2], top))
			piece.call(s0, s1, y + hole[3], y + top)


func _windows(a: float, b: float, door: float) -> Array:
	var out := []
	if door != NO_DOOR:
		out.append([door, DOOR.x, 0.0, DOOR.y])
	var n := int((b - a) / 3.2)
	for i in n:
		var at := a + (b - a) * (i + 0.5) / n - 0.55
		if door == NO_DOOR or at + 1.1 < door - 0.3 or at > door + DOOR.x + 0.3:
			out.append([at, 1.1, 0.95, 2.1])
	return out


func _build(w: float, d: float, t: Type) -> void:
	var x := w * 0.5
	var z := d * 0.5
	var n := storeys_of(t)
	var ruined := _state == State.RUINED
	if ruined:
		n = maxi(1, n - _rng.randi_range(0, 1))
	var z0 := -z
	if t == Type.COURT:
		# a yard behind its own wall, the house at the back
		z0 = -z + d * 0.35
		var gate := -0.7
		_wall(true, -x, x, -z + 0.1, 0.0, 2.1, [[gate, 1.4, 0.0, 2.1]], _paint.darkened(0.08), 0.5 if ruined else 0.0)
		for s in [-x + 0.1, x - 0.1]:
			_wall(false, -z, z0, s, 0.0, 2.1, [], _paint.darkened(0.08), 0.5 if ruined else 0.0)
	_add(-x, -0.3, -z, x, 0.02, z, Color("8d857a"))
	var stair := n > 1 and _state != State.CLOSED
	for lev in n:
		var y := lev * STOREY
		var broken := 0.0
		if ruined:
			broken = 0.6 if lev == n - 1 else 0.15
		var h := STOREY - SLAB
		var door := -DOOR.x * 0.5 - (w * 0.22 if w > 6.0 else 0.0) if lev == 0 else NO_DOOR
		var front := _windows(-x + 0.3, x - 0.3, door)
		if t == Type.BLOCK and lev == 0:                 # shops along the street
			front = []
			var bays := maxi(2, int(w / 3.6))
			for i in bays:
				var bw := (w - 0.6) / bays
				front.append([-x + 0.3 + i * bw + 0.3, bw - 0.6, 0.0, 2.5])
		var back := _windows(-x + 0.3, x - 0.3, NO_DOOR)
		var side := _windows(z0 + 0.3, z - 0.3, NO_DOOR)
		if _state == State.CLOSED:                       # shut: nothing to go through, shutters painted on
			for o: Array in front:
				_add(o[0], y + o[2], z0 - 0.04, o[0] + o[1], y + o[3], z0 + 0.02, _trim, false)
			for o: Array in back:
				_add(o[0], y + o[2], z - 0.02, o[0] + o[1], y + o[3], z + 0.04, _trim, false)
			for o: Array in side:
				_add(-x - 0.04, y + o[2], o[0], -x + 0.02, y + o[3], o[0] + o[1], _trim, false)
				_add(x - 0.02, y + o[2], o[0], x + 0.04, y + o[3], o[0] + o[1], _trim, false)
			front = []
			back = []
			side = []
		_wall(true, -x, x, z0 + WALL * 0.5, y, h, front, _paint, broken)
		_wall(true, -x, x, z - WALL * 0.5, y, h, back, _paint, broken)
		_wall(false, z0 + WALL, z - WALL, -x + WALL * 0.5, y, h, side, _paint, broken)
		_wall(false, z0 + WALL, z - WALL, x - WALL * 0.5, y, h, side, _paint, broken)
		if _state != State.CLOSED and t != Type.KIOSK:   # two rooms or more
			var mid := (z0 + z) * 0.5
			var inner := _paint.lightened(0.15)
			_wall(true, -x + WALL, x - WALL, mid, y, h, [[-0.6, DOOR.x, 0.0, DOOR.y]], inner, broken)
			if w > 9.0:
				_wall(false, mid + WALL, z - WALL, 0.9, y, h, [[mid + 0.6, DOOR.x, 0.0, DOOR.y]], inner, broken)
		var top := y + h
		var slab := Color("b9b0a2")
		var fallen := ruined and lev == n - 1
		if stair and lev < n - 1:
			# a straight flight along the back right, and the hole it comes up through
			var sx1 := x - WALL
			var sx0 := sx1 - 1.1
			var run := minf(4.2, z - z0 - 1.6)
			var sz := z - WALL - 0.9 - run
			for i in 16:
				_add(sx0, y, sz + run * i / 16.0, sx1, y + STOREY * (i + 1) / 16.0, sz + run * (i + 1) / 16.0, Color("a79f93"))
			_add(-x, top, z0, sx0, top + SLAB, z, slab)
			_add(sx0, top, z0, x, top + SLAB, sz, slab)
			_add(sx0, top, sz + run, x, top + SLAB, z, slab)
		elif fallen:
			var bw := w / 4.0
			for i in 4:
				if _rng.randf() < 0.4:
					_add(-x + i * bw, top, z0, -x + (i + 1) * bw, top + SLAB, z0 + (z - z0) * _rng.randf_range(0.3, 1.0), slab)
		else:
			_add(-x, top, z0, x, top + SLAB, z, slab)
	var roof := n * STOREY
	if not ruined:
		for s in [[-x, z0, x, z0 + WALL], [-x, z - WALL, x, z], [-x, z0, -x + WALL, z], [x - WALL, z0, x, z]]:
			_add(s[0], roof, s[1], s[2], roof + (1.0 if t != Type.KIOSK else 0.35), s[3], _paint)
		_add(-x - 0.06, roof - SLAB, z0 - 0.06, x + 0.06, roof, z0, _trim, false)
	if t == Type.GRAND:                                   # a porch on columns over the door
		var px := -w * 0.22
		for s in [-1.6, 1.45]:
			_add(px + s, 0.0, z0 - 1.6, px + s + 0.3, STOREY, z0 - 1.3, Color("efe9dc"))
		if not ruined or _rng.randf() < 0.4:
			_add(px - 1.9, STOREY, z0 - 1.9, px + 2.0, STOREY + 0.3, z0, _trim)
	if t == Type.BLOCK:                                   # balconies
		for lev in range(1, n):
			_add(-x + 0.6, lev * STOREY - SLAB, z0 - 0.9, x - 0.6, lev * STOREY, z0, Color("b9b0a2"))
			_add(-x + 0.6, lev * STOREY, z0 - 0.9, x - 0.6, lev * STOREY + 0.9, z0 - 0.82, _trim, not ruined)
	if ruined:                                            # what came down
		for i in int(w * d / 7.0):
			var s := _rng.randf_range(0.15, 0.55)
			var p := Vector2(_rng.randf_range(-x - 0.8, x - 0.3), _rng.randf_range(-z - 0.9, z - 0.3))
			_add(p.x, 0.0, p.y, p.x + s * 1.4, s * 0.6, p.y + s, _paint.darkened(_rng.randf_range(0.05, 0.35)), s > 0.4)

class_name PathSheet
extends MeshInstance3D
## A sheet laid along the way something has just gone: the wake in the sand,
## the sand thrown up beside it, the light behind the board and the blade.
## Only the way itself is kept here, as a short row of points; what the sheet
## looks like at every age is worked out by its shader on the graphics card
## (path_sheet.gdshaderinc). Built corner by corner in the script the thrown
## sand alone took 3 ms a picture at speed, more than all other scripts of the
## game together.

const MOST := 96                    # points, as many as path_sheet.gdshaderinc has

var life := 1.0                     # s a point lasts
var step := 0.1                     # m between two points, at least
var wide := 2.5                     # m the sheet reaches beside the way
## Over how many points it begins behind him (a sheet that starts at once at
## full strength looks cut off).
var soft := 2.0

var _where := PackedVector4Array()  # place, when
var _side := PackedVector4Array()   # outwards, how much
var _way := PackedVector4Array()    # heading, how hard it turns
var _more := PackedVector4Array()   # speed, width, metres gone, is there a sheet at all
var _t := 0.0
var _on := false
var _run := 0                      # points since it last began

static var _nets := {}


## `across` corners over its breadth (0..1 in VERTEX.y), on one side of the
## way or on both (VERTEX.z = 1 and -1), `finer` rows from point to point.
func _init(shader: Shader, across: int, both: bool, life_s: float, step_m: float, wide_m: float, finer: int = 1) -> void:
	life = life_s
	step = step_m
	wide = wide_m
	mesh = _net(across, both, finer)
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("u_life", life)
	material_override = m
	top_level = true                 # (its corners are places in the world)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	visible = false


## He is here now. The newest point goes along with him; once it is a step
## further on it stays there and a new one goes along.
func follow(at: Vector3, side: Vector3, way: Vector3, much: float = 1.0, carve: float = 0.0, speed: float = 0.0, width: float = 0.0) -> void:
	var a := Vector4(at.x, at.y, at.z, _t)
	var b := Vector4(side.x, side.y, side.z, much)
	var c := Vector4(way.x, way.y, way.z, carve)
	var n := _where.size()
	if not _on or n == 0:
		_on = true
		_run = 1
		var gone := 0.0
		if n == 0:
			_t = 0.0
			a.w = 0.0
		else:                        # (what is left of the last one ends where it ended)
			gone = _more[n - 1].z
			_put(_where[n - 1], _side[n - 1], _way[n - 1], Vector4(speed, width, gone, 0.0))
			_put(a, b, c, Vector4(speed, width, gone, 0.0))
		_put(a, b, c, Vector4(speed, width, gone, 1.0))
		return
	var last := n - 1                # the last one that stays
	if _run > 1:
		var h := _where[n - 1]
		var q := _where[n - 2]
		if h.w - q.w <= life / float(MOST - 8) or Vector3(h.x - q.x, h.y - q.y, h.z - q.z).length() <= step:
			last = n - 2
	var p := _where[last]
	var e := Vector4(speed, width, _more[last].z + Vector3(at.x - p.x, at.y - p.y, at.z - p.z).length(), 1.0)
	if last == n - 1:
		_run += 1
		_put(a, b, c, e)
	else:
		_where[n - 1] = a
		_side[n - 1] = b
		_way[n - 1] = c
		_more[n - 1] = e


## He has gone on without it: it stays where it is and fades.
func rest() -> void:
	_on = false


func clear() -> void:
	_on = false
	_where.clear()
	_side.clear()
	_way.clear()
	_more.clear()
	visible = false


func points() -> int:
	return _where.size()


## The place of its newest end.
func head() -> Vector3:
	var q := _where[-1] if not _where.is_empty() else Vector4.ZERO
	return Vector3(q.x, q.y, q.z)


## Once a picture, after follow().
func tick(delta: float) -> void:
	if _where.is_empty():
		return
	_t += delta
	# the last one goes when the one before it is gone as well, so that the
	# sheet always ends in nothing
	while _where.size() > 1 and _t - _where[1].w > life or _where.size() > MOST:
		_drop()
	if not _on and _t - _where[-1].w > life:
		clear()
		return
	if _where.size() < 2:            # (it has only just begun)
		visible = false
		return
	visible = true
	var m := material_override as ShaderMaterial
	m.set_shader_parameter(&"u_where", _where)
	m.set_shader_parameter(&"u_side", _side)
	m.set_shader_parameter(&"u_way", _way)
	m.set_shader_parameter(&"u_more", _more)
	m.set_shader_parameter(&"u_count", _where.size())
	m.set_shader_parameter(&"u_now", _t)
	m.set_shader_parameter(&"u_soft", soft * maxf(step, _more[-1].x / 60.0))
	var far := 0.0
	var p := _where[0]
	var box := AABB(Vector3(p.x, p.y, p.z), Vector3.ZERO)
	for i in range(4, _where.size() + 4, 4):
		var q := _where[mini(i, _where.size() - 1)]
		far = maxf(far, p.distance_to(q))
		box = box.expand(Vector3(q.x, q.y, q.z))
		p = q
	custom_aabb = box.grow(wide + far * 0.5)


func _put(a: Vector4, b: Vector4, c: Vector4, d: Vector4) -> void:
	_where.append(a)
	_side.append(b)
	_way.append(c)
	_more.append(d)


func _drop() -> void:
	_run = mini(_run, _where.size() - 1)
	_where.remove_at(0)
	_side.remove_at(0)
	_way.remove_at(0)
	_more.remove_at(0)


## The net all sheets of a kind share: VERTEX = (row, across, side).
static func _net(across: int, both: bool, finer: int) -> ArrayMesh:
	var key := Vector3i(across, int(both), finer)
	if _nets.has(key):
		return _nets[key]
	var at := PackedVector3Array()
	var idx := PackedInt32Array()
	var rows := (MOST - 1) * finer + 1
	for s in (2 if both else 1):
		var from := at.size()
		for r in rows:
			for k in across:
				at.append(Vector3(float(r) / finer, float(k) / (across - 1), 1.0 - 2.0 * s))
		for r in rows - 1:
			for k in across - 1:
				var i := from + r * across + k
				idx.append_array([i, i + across, i + across + 1, i, i + across + 1, i + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = at
	arrays[Mesh.ARRAY_INDEX] = idx
	var net := ArrayMesh.new()
	net.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_nets[key] = net
	return net

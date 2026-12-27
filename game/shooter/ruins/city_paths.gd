class_name CityPaths
extends Node3D
## Where the dead can walk in the ruined city, doors, stairs and all: Godot's
## navigation mesh, baked block by block round the hero while the game runs
## (Godot docs, "Using navigation mesh chunks": each chunk is baked with a
## border from its neighbours' geometry, which is cut off again, so that the
## chunks' edges meet). A block takes a second or so, on a worker thread.
const CELL := 0.125                    # 512 to a block: its edges lie on the grid
const CELL_H := 0.10
const AGENT := 0.25                    # two cells: a door of one metre stays open however the house lies
const BORDER := 8 * CELL
const LINK := 0.7                       # how near its ends a flight of stairs takes hold of the mesh
var city: LastCity
var _street: Array = []                # [bounds, geometry] of the street's own bodies and the hotel
var _jobs: Array[Dictionary] = []
var _done := {}                        # block -> region (null while it is being made)
var _since := {}                       # block -> when it went to the map (which takes it in off the main thread)


func setup(c: LastCity, district: Node) -> void:
	city = c
	name = "CityPaths"
	var map := get_viewport().world_3d.navigation_map
	NavigationServer3D.map_set_cell_size(map, CELL)
	NavigationServer3D.map_set_cell_height(map, CELL_H)
	NavigationServer3D.map_set_merge_rasterizer_cell_scale(map, 0.2)          # (its corners lie closer than a cell)
	NavigationServer3D.map_set_link_connection_radius(map, LINK)
	_street = street(district, c)


## The standing things of the level that are not the city's, body by body.
static func street(district: Node, c: Node) -> Array:
	var out := []
	var nm := _mesh(AABB())
	for n in district.get_children():
		if n == c:
			continue
		var src := NavigationMeshSourceGeometryData3D.new()
		NavigationServer3D.parse_source_geometry_data(nm, src, n)
		if src.has_data():
			out.append([src.get_bounds(), src])
	return out


static func _mesh(area: AABB, cell := CELL, agent := AGENT, border := BORDER) -> NavigationMesh:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = cell
	nm.cell_height = CELL_H
	nm.border_size = border
	nm.agent_radius = agent
	nm.agent_height = 1.6                                 # (sand lies up to 30 cm deep in some doorways)
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 45.0
	nm.filter_baking_aabb = area
	return nm


## The block a place lies in.
func block_of(p: Vector3) -> Vector2i:
	var s := float(city.city["block"])
	return Vector2i(floori((p.x + 512.0) / s), floori((p.z + 512.0) / s))


func ready_at(p: Vector3) -> bool:
	var b := block_of(p)
	return _done.get(b) != null and Time.get_ticks_msec() - int(_since.get(b, 0)) > 900


## Makes the ways of the blocks within `reach` metres; the nearest first, a few at a time.
## Those of blocks he has left far behind are given up again.
func want(p: Vector3, reach: float) -> void:
	for b: Vector2i in _done.keys():
		var r: Node = _done[b]
		if r and Vector2((b.x + 0.5) * 64.0 - 512.0 - p.x, (b.y + 0.5) * 64.0 - 512.0 - p.z).length() > reach + 190.0:
			r.queue_free()
			_done.erase(b)
			_since.erase(b)
	if _jobs.size() >= (1 if Phone.on else clampi(OS.get_processor_count() - 2, 2, 6)):
		return
	var s := float(city.city["block"])
	var best := Vector2i.MAX
	var bd := INF
	var c := block_of(p)
	var k := ceili(reach / s)
	for i in range(c.x - k, c.x + k + 1):
		for j in range(c.y - k, c.y + k + 1):
			var b := Vector2i(i, j)
			if _done.has(b) or i < -1 or j < -1 or i > 16 or j > 16:
				continue
			var x0 := i * s - 512.0
			var z0 := j * s - 512.0
			var d := Vector2(maxf(maxf(x0 - p.x, p.x - x0 - s), 0.0), maxf(maxf(z0 - p.z, p.z - z0 - s), 0.0)).length()
			if d > reach or d >= bd or not _stands(b):
				continue
			bd = d
			best = b
	if best != Vector2i.MAX:
		_start(best)


## Its neighbours are up (walls reach over from them).
func _stands(b: Vector2i) -> bool:
	for i in range(-1, 2):
		for j in range(-1, 2):
			if not city.stands(b + Vector2i(i, j)):
				return false
	var s := float(city.city["block"])
	var here := AABB(Vector3((b.x - 0.25) * s - 512.0, -50.0, (b.y - 0.25) * s - 512.0), Vector3(1.5 * s, 200.0, 1.5 * s))      # (as LastCity.round_about)
	for m in city.landmarks:
		if not m.whole(here):
			return false
	return true


func _start(b: Vector2i) -> void:
	_done[b] = null
	var s := float(city.city["block"])
	var area := AABB(Vector3(b.x * s - 512.0, -4.0, b.y * s - 512.0), Vector3(s, 26.0, s))
	var around := area.grow(BORDER)
	var faces: Array[PackedVector3Array] = []
	for r in city.round_about(b):
		faces.append_array(r.faces())
	var more := []
	for q: Array in _street:
		if (q[0] as AABB).intersects(around):
			more.append(q[1])
	var job := {"block": b, "mesh": _mesh(around), "faces": faces, "street": more, "area": around}
	job["task"] = WorkerThreadPool.add_task(_bake.bind(job), false, "CityPaths")
	_jobs.append(job)


func _bake(job: Dictionary) -> void:
	var src := NavigationMeshSourceGeometryData3D.new()
	src.add_faces(ground(city, job["area"]), Transform3D.IDENTITY)
	for f: PackedVector3Array in job["faces"]:
		src.add_faces(f, Transform3D.IDENTITY)
	for o: NavigationMeshSourceGeometryData3D in job["street"]:
		src.merge(o)
	var nm: NavigationMesh = job["mesh"]
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nm.filter_baking_aabb = AABB()
	var v := nm.vertices                       # (against rounding, as in the docs' sample)
	for i in v.size():
		v[i] = v[i].snappedf(CELL * 0.1)
	nm.vertices = v


## The sand of a place, as faces.
static func ground(c: LastCity, a: AABB) -> PackedVector3Array:
	var out := PackedVector3Array()
	var s := c.cell
	var i0 := maxi(floori((a.position.x + c.span) / s), 0)
	var j0 := maxi(floori((a.position.z + c.span) / s), 0)
	var i1 := mini(ceili((a.end.x + c.span) / s), c.n - 1)
	var j1 := mini(ceili((a.end.z + c.span) / s), c.n - 1)
	for j in range(j0, j1):
		for i in range(i0, i1):
			var q := [Vector3(i, 0, j), Vector3(i + 1, 0, j), Vector3(i + 1, 0, j + 1), Vector3(i, 0, j + 1)]
			for k in 4:
				q[k] = Vector3(q[k].x * s - c.span, c.relief[int(q[k].z) * c.n + int(q[k].x)], q[k].z * s - c.span)
			for k in [0, 1, 3, 1, 2, 3]:
				out.append(q[k])
	return out


func _process(_dt: float) -> void:
	for i in range(_jobs.size() - 1, -1, -1):
		var job := _jobs[i]
		if not WorkerThreadPool.is_task_completed(job["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(job["task"])
		_jobs.remove_at(i)
		var r := NavigationRegion3D.new()
		r.navigation_mesh = job["mesh"]
		add_child(r)
		_flights(job["block"], r)
		_done[job["block"]] = r
		_since[job["block"]] = Time.get_ticks_msec()


## The flights of the stairs are as wide as a man and a half: too narrow for
## the mesh wherever they do not lie along its grid. So each is a link of its
## own, up its middle (Godot docs, "Using NavigationLinks").
func _flights(b: Vector2i, region: Node3D) -> void:
	var here: Array[RuinBlock] = []
	if city.blocks.has(b):
		here.append(city.blocks[b])
	for m in city.landmarks:
		here.append_array(m.blocks)
	for r in here:
		for f: Array in r.head.get("flights", []):
			var l := NavigationLink3D.new()
			l.start_position = Vector3(f[0][0], f[0][1], f[0][2])
			l.end_position = Vector3(f[1][0], f[1][1], f[1][2])
			l.bidirectional = true
			if city.blocks.get(b) == r or block_of(l.start_position) == b:
				region.add_child(l)
			else:
				l.free()


func _exit_tree() -> void:
	for job in _jobs:
		WorkerThreadPool.wait_for_task_completion(job["task"])
	_jobs.clear()

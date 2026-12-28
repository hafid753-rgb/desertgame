class_name CityStream
extends Node
## The town on a phone: only the blocks round him stand, as Unreal's World
## Partition loads its cells, and beyond them their far shapes, one mesh to a
## block (its HLOD; tools/ruins/far.gd). A block is read and put together on a
## worker thread; what must be done on the main one is spread over pictures:
## its nodes, its loot, and what one walks on, square by square. The parts of
## the real buildings (Landmark) come and go in the same way.
const STAND := 138.0                   # m from him to a block's nearest edge: it stands
const LEAVE := 162.0                   # ... it is taken away again
const FAR := "res://game/shooter/ruins/city/far.bin"
var city: LastCity
var who: Node3D
var stand := STAND if not PhoneLite.on() else PhoneLite.REACH
var leave := LEAVE if not PhoneLite.on() else PhoneLite.REACH + 20.0
var _all := {}                         # Vector2i -> centre (x, z)
var _job := {}                         # {block, task, node} or {landmark, file, task, node}
var _put: RuinBlock                    # one whose ground is still being laid
var _far := {}                         # Vector2i -> MeshInstance3D
var _t := 0.0


func setup(c: LastCity) -> void:
	name = "CityStream"
	city = c
	var s := float(city.city["block"])
	for b: Array in city.city["blocks"]:
		_all[Vector2i(int(b[0]), int(b[1]))] = Vector2((int(b[0]) + 0.5) * s - 512.0, (int(b[1]) + 0.5) * s - 512.0)
	# what all blocks share is made here, not on the thread
	for n in ["Wall", "Floor", "Rubble", "Drift", "Soot", "Iron", "Pane", "Front", "Grille", "GrilleNear", "Glass", "Tile"]:
		RuinBlock.material(n)
	var kinds: Array = _far_shapes()
	for n: String in (kinds if not kinds.is_empty() else ZeinaProps.names()):
		ZeinaProps.mesh(n)
		if n.begins_with("heap_"):
			RuinBlock._mound(n)
	RuinBlock.hides(LastCity.DIR.trim_suffix("/"))
	for m in c.landmarks:
		m.prepare()


func _gap(k: Vector2i, p: Vector3) -> float:
	var m: Vector2 = _all[k]
	return Vector2(maxf(absf(p.x - m.x) - 32.0, 0.0), maxf(absf(p.z - m.y) - 32.0, 0.0)).length()


## Before the game begins: all that is near, at once.
func begin(p: Vector3) -> void:
	for k: Vector2i in _all:
		if _gap(k, p) < stand:
			var b := RuinBlock.new()
			b.name = "Block_%d_%d" % [k.x, k.y]
			if b.stand(LastCity.DIR + b.name.to_lower() + ".ruin"):
				_arrive(k, b)
				while b.lay():
					pass
	for m in city.landmarks:
		var f: String = m.next(p, p, stand)[1]
		while f != "":
			m.raise(city.seed_, f)
			f = m.next(p, p, stand)[1]


func _process(delta: float) -> void:
	if who == null or not is_instance_valid(who):
		return
	if _put:
		if is_instance_valid(_put) and _put.lay():
			return
		_put = null
	if not _job.is_empty():
		if not WorkerThreadPool.is_task_completed(_job["task"]):
			return
		WorkerThreadPool.wait_for_task_completion(_job["task"])
		var b: RuinBlock = _job["node"]
		if _job.has("landmark"):
			var m: Landmark = _job["landmark"]
			var f: String = _job["file"]
			_job = {}
			if m.arrive(f, b, city.seed_):
				_put = b
			return
		var k: Vector2i = _job["block"]
		_job = {}
		if b.head.is_empty():
			b.free()
			_all.erase(k)
		else:
			_arrive(k, b)
			_put = b
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.12
	var p := who.global_position
	var v: Vector3 = who.get("velocity") if who.get("velocity") is Vector3 else Vector3.ZERO
	var ahead := p + Vector3(v.x, 0, v.z) * 2.0
	var best := Vector2i.MAX
	var bd := stand
	for k: Vector2i in _all:
		var d := _gap(k, p)
		if city.blocks.has(k):
			if d > leave:
				_go(k)
				return
		elif d < stand:
			d = minf(d, _gap(k, ahead))
			if d < bd:
				bd = d
				best = k
	for m in city.landmarks:
		if m.let_go(p, leave):
			return
		var q := m.next(p, ahead, stand)
		if q[1] != "" and float(q[0]) < bd:
			var b := m.blank(q[1])
			_job = {"landmark": m, "file": q[1], "node": b, "task": WorkerThreadPool.add_task(b.stand.bind(m.path_of(q[1])), false, "a part of " + m.name)}
			return
	if best != Vector2i.MAX:
		var b := RuinBlock.new()
		b.name = "Block_%d_%d" % [best.x, best.y]
		_job = {"block": best, "node": b, "task": WorkerThreadPool.add_task(b.stand.bind(LastCity.DIR + "block_%d_%d.ruin" % [best.x, best.y]), false, "a block of the town")}


func _arrive(k: Vector2i, b: RuinBlock) -> void:
	city.add_child(b)
	city.blocks[k] = b
	b.hang(city.seed_)
	if city.kept.has(k):
		b.as_left(city.kept[k])
	city.raised.emit(b)
	if _far.has(k):
		(_far[k] as Node3D).visible = false


func _go(k: Vector2i) -> void:
	var b: RuinBlock = city.blocks[k]
	city.kept[k] = b.leave()
	city.blocks.erase(k)
	city.gone.emit(b)
	if _far.has(k):
		(_far[k] as Node3D).visible = true
	b.queue_free()


## Hangs them up; gives back which kinds of pieces the town has.
func _far_shapes() -> Array:
	var f := FileAccess.open(FAR, FileAccess.READ)
	if f == null or f.get_buffer(4).get_string_from_ascii() != "FARS":
		return []
	var nh := f.get_32()
	var nr := f.get_32()
	var nz := f.get_32()
	var h: Dictionary = JSON.parse_string(f.get_buffer(nh).get_string_from_utf8())
	var raw := f.get_buffer(nz).decompress(nr, FileAccess.COMPRESSION_ZSTD)
	var m := ShaderMaterial.new()
	m.shader = preload("res://game/shooter/ruins/far_house.gdshader")
	m.set_shader_parameter("noise", ZeinaProps.noise())
	for q: Dictionary in h["blocks"]:
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = raw.slice(int(q["p"][0]), int(q["p"][0]) + int(q["p"][1])).to_vector3_array()
		a[Mesh.ARRAY_COLOR] = raw.slice(int(q["c"][0]), int(q["c"][0]) + int(q["c"][1])).to_color_array()
		a[Mesh.ARRAY_INDEX] = raw.slice(int(q["i"][0]), int(q["i"][0]) + int(q["i"][1])).to_int32_array()
		var coarser := {}
		for l: Array in q.get("l", []):
			coarser[float(l[0])] = raw.slice(int(l[1]), int(l[1]) + int(l[2])).to_int32_array()
		var me := ArrayMesh.new()
		me.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], coarser)
		var n := MeshInstance3D.new()
		n.name = "Far_%d_%d" % [int(q["at"][0]), int(q["at"][1])]
		n.mesh = me
		n.material_override = m
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(n)
		_far[Vector2i(int(q["at"][0]), int(q["at"][1]))] = n
	return h.get("kinds", [])


func _exit_tree() -> void:
	if not _job.is_empty():
		WorkerThreadPool.wait_for_task_completion(_job["task"])
		(_job["node"] as Node).free()
		_job = {}

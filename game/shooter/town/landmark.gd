class_name Landmark
extends Node3D
## A real building with land of its own (tools/town/sheraton.py), for which
## the town has left the place free (tools/ruins/plots.py). A light drawing of
## it stands there all the time and can be seen over the roofs; its parts are
## drawn in full near by, each for itself. What stops a man is there as soon
## as a part is up, whichever of the two one sees. On a phone the parts come
## and go with him, as the town's blocks do (CityStream).
signal raised(b: RuinBlock)
signal gone(b: RuinBlock)

const DIR := "res://game/shooter/town/landmarks/"
const NEAR := 62.0                         # a part is drawn in full from here on, metres from its walls ...
const AGAIN := 8.0                         # ... and simply again this much farther off
var blocks: Array[RuinBlock] = []          # what one walks on and into: its land, its parts
var boxes: Array[AABB] = []                # and where each of them lies
var box := AABB()
var _dir := ""
var _waiting: Array[String] = []           # its files still to come, the land first
var _where := {}                           # file -> where it will stand
var _kept := {}                            # file -> how he left it
var _parts: Array[Dictionary] = []         # {"box", "near": RuinBlock, "far": Node3D}
var _far := {}
var _t := 0
var _lamps: Lamps                          # they burn when it is night


## `ring`: its land's outline, [x, z] each.
static func open(name_: String, ring: Array) -> Landmark:
	var m := Landmark.new()
	m.name = name_.capitalize().replace(" ", "")
	m._dir = DIR + name_ + "/"
	m.box = AABB(Vector3(ring[0][0], -8.0, ring[0][1]), Vector3(0, 60, 0))
	for q: Array in ring:
		m.box = m.box.expand(Vector3(q[0], 0, q[1]))
	return m


func _ready() -> void:
	_lamps = Lamps.of(_dir)
	if _lamps:
		add_child(_lamps.glow())
		add_child(_lamps.lights())
	var files := Array(DirAccess.get_files_at(_dir)).filter(func(f: String) -> bool: return f.ends_with(".ruin"))
	files.sort()
	for f: String in files:
		if not f.begins_with("far_"):
			_waiting.append(f)
			continue
		var d := RuinBlock.read(_dir + f)
		var far := RuinBlock.lods_of(_dir + f)
		var n := Node3D.new()
		n.name = f.get_basename()
		for s: Dictionary in d["head"]["surfaces"]:
			var mi := MeshInstance3D.new()
			mi.mesh = RuinBlock.mesh_of(d["raw"], s, far)
			mi.material_override = _lamps.material(s["name"]) if _lamps else RuinBlock.material(s["name"])
			if s["name"] == "Facade":                    # (its own walls throw the shadow)
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n.add_child(mi)
		add_child(n)
		_far[f.trim_prefix("far_")] = n
	for f in _waiting:
		var light: Node3D = _far.get(f.trim_prefix("near_"))
		_where[f] = _around(light) if light else box
		var hides := RuinBlock.hiding(_dir + f)
		if hides:
			add_child(hides)


func up() -> bool:
	return _waiting.is_empty()


## Is everything up that reaches into a place?
func whole(area: AABB) -> bool:
	return not _waiting.any(func(f: String) -> bool: return (_where[f] as AABB).intersects(area))


func gap(p: Vector3, a := box) -> float:
	var c := a.get_center()
	return Vector2(maxf(absf(p.x - c.x) - a.size.x * 0.5, 0.0), maxf(absf(p.z - c.z) - a.size.z * 0.5, 0.0)).length()


## Stands up the next of its files, or this one, all in one go: the land first, then part after part.
func raise(seed_: int, f := "") -> void:
	if _waiting.is_empty():
		return
	if f == "":
		f = _waiting[0]
	var b := blank(f)
	b.stand(_dir + f)
	if arrive(f, b, seed_):
		while b.lay():
			pass


## The same in steps, for a phone. What is nearest to come for one at `p` who
## will soon be `ahead`: [how far off, file], no farther than `within`.
func next(p: Vector3, ahead: Vector3, within: float) -> Array:
	var best := [INF, ""]
	for f in _waiting:
		var d := gap(p, _where[f])
		if d < within:
			d = minf(d, gap(ahead, _where[f]))
			if d < float(best[0]):
				best = [d, f]
	return best


## Makes what its files share with others, so that a thread need not.
func prepare() -> void:
	for f in _waiting:
		RuinBlock.prepare(_dir + f, _lamps)


func blank(f: String) -> RuinBlock:
	var b := RuinBlock.new()
	b.apart = true
	b.lamps = _lamps
	b.name = "%s_%s" % [name, f.get_basename()]
	return b


func path_of(f: String) -> String:
	return _dir + f


## A file has been put together (RuinBlock.stand): now it belongs to the town.
func arrive(f: String, b: RuinBlock, seed_: int) -> bool:
	_waiting.erase(f)
	if b.head.is_empty():
		b.free()
		return false
	var a := _around(b)
	_where[f] = a                                    # (of what has no light drawing one learns it only now)
	add_child(b)
	b.hang(seed_)
	if _kept.has(f):
		b.as_left(_kept[f])
	b.set_meta("file", f)
	blocks.append(b)
	boxes.append(a)
	if f.begins_with("near_"):
		_parts.append({"box": a, "near": b, "far": _far.get(f.trim_prefix("near_"))})
		_swap(_parts[-1], false)
	raised.emit(b)
	return true


## What is farther off than `away` goes again, one at a time; its light drawing stays.
func let_go(p: Vector3, away: float) -> bool:
	for i in blocks.size():
		if gap(p, boxes[i]) <= away:
			continue
		var b := blocks[i]
		var f: String = b.get_meta("file")
		_kept[f] = b.leave()
		blocks.remove_at(i)
		boxes.remove_at(i)
		for q in _parts:
			if q["near"] == b:
				_swap(q, false)
				_parts.erase(q)
				break
		_waiting.append(f)
		_waiting.sort()
		gone.emit(b)
		b.queue_free()
		return true
	return false


static func _around(n: Node3D) -> AABB:
	var a := AABB()
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh:
			var one := (c as MeshInstance3D).transform * (c as MeshInstance3D).get_aabb()
			a = one if not a.has_volume() else a.merge(one)
	return a


func _swap(q: Dictionary, near: bool) -> void:
	q["on"] = near
	(q["near"] as Node3D).visible = near
	if q["far"]:
		(q["far"] as Node3D).visible = not near


func _process(_dt: float) -> void:
	_t += 1
	if _t % 6 != 0:
		return
	var cam := get_viewport().get_camera_3d()
	if cam:
		look(cam.global_position)


## Which drawing of each part is right for an eye at `p`.
func look(p: Vector3) -> void:
	for q in _parts:
		var d := gap(p, q["box"])
		if q["on"] and d > NEAR + AGAIN:
			_swap(q, false)
		elif not q["on"] and d < NEAR:
			_swap(q, true)


## Those of its parts that reach into a place.
func reaching(area: AABB) -> Array[RuinBlock]:
	var out: Array[RuinBlock] = []
	for i in blocks.size():
		if boxes[i].intersects(area):
			out.append(blocks[i])
	return out

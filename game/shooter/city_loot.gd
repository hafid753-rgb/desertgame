class_name CityLoot
extends Node3D
## What there is to take in the ruined city, drawn anew every game: in each
## place that tools/ruins found for it (a table, a trunk, a wardrobe, a corner
## of the floor) there may lie something that belongs in such a room. Also
## knows the doors, wardrobes and trunks one can open.
signal taken(what: String, count: int)

## mesh, what the line says, how many at once (from, to)
const THINGS := {
	"rounds": ["take_rounds", "RIFLE ROUNDS", 12, 30], "magazine": ["take_magazine", "RIFLE MAGAZINE", 30, 30], "pistol": ["take_rounds", "PISTOL ROUNDS", 8, 16],
	"medicine": ["take_medicine", "MEDICINE", 1, 1], "water": ["take_water", "WATER", 1, 1], "food": ["take_food", "FOOD", 1, 1], "tea": ["take_tea", "GREEN TEA", 1, 1], "battery": ["take_battery", "BATTERY", 1, 1],
}
## How often a place holds anything, and what a room keeps (weights).
const SHARE := {"floor": 0.20, "table": 0.34, "wardrobe": 0.60, "trunk": 0.46}
const ROOMS := {
	"salon": {"tea": 5, "water": 3, "rounds": 3, "food": 2, "pistol": 2}, "bed": {"medicine": 3, "rounds": 3, "pistol": 3, "water": 3, "food": 2, "tea": 2, "magazine": 1, "battery": 1}, "kitchen": {"food": 6, "water": 5, "tea": 3, "rounds": 1},
	"wash": {"medicine": 5, "water": 4}, "store": {"battery": 4, "rounds": 4, "magazine": 3, "food": 2, "pistol": 2}, "hall": {"rounds": 4, "water": 2, "food": 2, "pistol": 2}, "patio": {"water": 4, "food": 2, "rounds": 3},
	"camp": {"food": 4, "water": 4, "tea": 3, "rounds": 3, "medicine": 2}, "post": {"rounds": 5, "magazine": 4, "pistol": 3, "medicine": 2}, "ruin": {"rounds": 3, "battery": 2, "food": 2, "medicine": 2, "pistol": 2},
}
const HELD := {"trunk": {"rounds": 4, "pistol": 3, "medicine": 3, "food": 3, "magazine": 2, "tea": 2, "battery": 1}, "wardrobe": {"medicine": 3, "rounds": 3, "food": 3, "water": 2, "magazine": 2, "pistol": 2, "battery": 1}}
const REACH := 1.75
var things: Array[Dictionary] = []
var by_cell := {}                  # 8 m squares -> what lies in them
var bag := {}                      # what he has: name -> count
var doors: Array[RuinDoor] = []
var _done := {}
var hero_view := Vector3.FORWARD


static func _pick(table: Dictionary, r: RandomNumberGenerator) -> String:
	var sum := 0.0
	for k: String in table:
		sum += float(table[k])
	var x := r.randf() * sum
	for k: String in table:
		x -= float(table[k])
		if x <= 0.0:
			return k
	return table.keys()[0]


## Fills one block of the city.
func stock(b: RuinBlock, seed_: int) -> void:
	if _done.has(b.name):
		return
	_done[b.name] = true
	var list: Array = b.head.get("loot", [])
	for i in list.size():
		var p: Dictionary = list[i]
		var r := RandomNumberGenerator.new()
		r.seed = hash([seed_, b.name, "loot", i])
		var share := 0.62 if p["room"] in ["camp", "post"] else float(SHARE.get(p["where"], 0.3))
		if r.randf() > share or (_took.get(b.name, {}) as Dictionary).has(i):
			continue
		var what := _pick(HELD[p["where"]] if HELD.has(p["where"]) else ROOMS.get(p["room"], ROOMS["hall"]), r)
		var t: Array = THINGS[what]
		var holder: RuinDoor = b.doors[int(p["holder"])] if p.has("holder") else null
		var at := Vector3(p["at"][0], p["at"][1], p["at"][2])
		var n := MeshInstance3D.new()
		n.mesh = ZeinaProps.mesh(t[0])
		n.position = at
		n.rotation.y = r.randf() * TAU
		n.visibility_range_end = 26.0
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.layers |= RoomLight.LAYER
		add_child(n)
		_put({"kind": "item", "of": b.name, "no": i, "what": what, "count": r.randi_range(int(t[2]), int(t[3])), "at": at, "out": Vector3(p["out"][0], 0, p["out"][1]), "where": p["where"], "holder": holder, "node": n, "house": int(p.get("house", -1))})
	for d in b.doors:
		if d.gone:
			continue
		doors.append(d)
		var at := d.global_position if d.is_inside_tree() else d.position
		_put({"kind": "door", "of": b.name, "what": d.kind, "at": at, "out": d.out, "door": d})


## A block goes (on a phone, when he is far off): what lay in it goes with it,
## and what he has taken stays taken when it comes again.
var _took := {}                    # block -> {number in its list: true}
func clear(b: RuinBlock) -> void:
	if not _done.has(b.name):
		return
	_done.erase(b.name)
	things = things.filter(func(e: Dictionary) -> bool: return e["of"] != b.name)
	for c: Vector2i in by_cell.keys():
		var l: Array = by_cell[c]
		for e: Dictionary in l:
			if e["of"] != b.name:
				continue
			if e["kind"] == "item":
				if e.get("gone", false):
					if not _took.has(b.name):
						_took[b.name] = {}
					_took[b.name][e["no"]] = true
				if e.get("node") and is_instance_valid(e["node"]):
					(e["node"] as Node).queue_free()
		l = l.filter(func(e: Dictionary) -> bool: return e["of"] != b.name)
		if l.is_empty():
			by_cell.erase(c)
		else:
			by_cell[c] = l
	doors = doors.filter(func(d: RuinDoor) -> bool: return not b.doors.has(d))


func _put(e: Dictionary) -> void:
	things.append(e)
	var c := Vector2i(floori(e["at"].x / 8.0), floori(e["at"].z / 8.0))
	if not by_cell.has(c):
		by_cell[c] = []
	by_cell[c].append(e)


func around(p: Vector3) -> Array:
	var out := []
	var c := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
	for x in range(-1, 2):
		for z in range(-1, 2):
			out.append_array(by_cell.get(c + Vector2i(x, z), []))
	return out


## What the hero looks at and could reach: {} or an entry with "say".
func near(hero: ShooterHero) -> Dictionary:
	var p := hero.global_position
	var view := -hero.cam.camera.global_basis.z
	var eye := hero.cam.camera.global_position
	var may := []
	for e: Dictionary in around(p):
		if e.get("gone", false):
			continue
		var at: Vector3 = e["at"]
		var d := Vector2(at.x - p.x, at.z - p.z).length()
		var reach := REACH if e["kind"] == "item" else 2.1
		if d > reach or at.y - p.y > 2.0 or at.y - p.y < -0.5:
			continue
		var aim := at + Vector3.UP * (0.08 if e["kind"] == "item" else (0.3 if e["what"] == "trunk" else 1.1))
		var on := (aim - eye).normalized().dot(view)
		if on < 0.80:
			continue
		if e["kind"] == "item":
			var h: RuinDoor = e["holder"]
			if h and h.opened < 0.6:
				continue
		else:
			var q: RuinDoor = e["door"]
			if absf(q.opened) > 0.35:
				continue
			# a wardrobe or a trunk from its front only
			if q.kind in ["wardrobe", "trunk"] and (p - at).normalized().dot(q.out) < 0.3:
				continue
		may.append([on * 5.0 - d * 0.35 + (0.35 if e["kind"] == "item" else 0.0), e])
	may.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var best := {}
	for m: Array in may:
		var e: Dictionary = m[1]
		if _clear(hero, e) and (e["kind"] != "item" or not hero.looting.place(e).is_empty()):
			best = e
			break
	if not best.is_empty():
		best["say"] = _say(best)
		if best["kind"] == "door" and best["what"] in ["street", "room"]:
			# he pushes at the handle's side
			var door: RuinDoor = best["door"]
			var from := p - (best["at"] as Vector3)
			var o := door.out if door.out.dot(from) > 0.0 else -door.out
			var hinge := door._leaves[0].global_position - (best["at"] as Vector3)
			var right := (-o).cross(Vector3.UP)
			best["aside"] = -signf(hinge.dot(right)) * (door.size.x * 0.5 - 0.16)
	return best


## Nothing solid between him and it (a wall, a floor).
func _clear(hero: ShooterHero, e: Dictionary) -> bool:
	var from := hero.global_position + Vector3.UP * 1.35
	var to: Vector3 = e["at"]
	var out: Vector3 = e.get("out", Vector3.ZERO)
	if e["kind"] == "item":
		to += Vector3.UP * 0.18 + out * (0.42 if e["where"] != "floor" else 0.0)
	elif e["what"] in ["street", "room"]:
		return true
	else:
		to += Vector3.UP * 1.0 + out * 0.6
	var q := PhysicsRayQueryParameters3D.create(from, to, 1, [hero.get_rid()])
	return hero.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _say(e: Dictionary) -> String:
	if e["kind"] == "item":
		var t: Array = THINGS[e["what"]]
		return "E    TAKE  %s%s" % [t[1], "  ·  %d" % e["count"] if int(e["count"]) > 1 else ""]
	return "E    " + {"street": "OPEN THE DOOR", "room": "OPEN THE DOOR", "wardrobe": "OPEN THE WARDROBE", "trunk": "OPEN THE TRUNK"}[e["what"]]


## It is in his hand now.
func lift(e: Dictionary) -> Node3D:
	var n: MeshInstance3D = e["node"]
	e["gone"] = true
	if n == null or not is_instance_valid(n):
		return null
	n.top_level = true
	return n


func give(e: Dictionary, hero: ShooterHero) -> void:
	e["gone"] = true
	if e.get("node") and is_instance_valid(e["node"]):
		(e["node"] as Node3D).visible = false
	bag[e["what"]] = int(bag.get(e["what"], 0)) + int(e["count"])
	hero.gain(e["what"], int(e["count"]))
	taken.emit(THINGS[e["what"]][1], int(e["count"]))


func left() -> int:
	var n := 0
	for e in things:
		if e["kind"] == "item" and not e.get("gone", false):
			n += 1
	return n

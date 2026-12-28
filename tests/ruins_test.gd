extends Node3D
## The ruined city (headless; needs the private AGLS export, else it only says
## so): its houses can be entered, what lies in them can be reached and is
## another in every game, he opens and takes with AGLS's clips, the ways of
## the dead lead through the doors, a step is climbed and a wall is not.
##   godot --headless --path . --fixed-fps 60 res://tests/ruins_test.tscn

var passed := 0
var failed := 0
var main: Node3D
var hero: ShooterHero


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("PASS " if ok else "FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	if not AglsLooting.available() or not LastCity.here():
		print("ruins_test: needs the private AGLS export and the city's files")
		get_tree().quit()
		return
	main = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	main.with = {"auto": "1", "enemies": "0", "zombies": "0", "dead": "0", "seed": "7", "at": "41.5,68.6"}
	add_child(main)
	while not main.ready_for_play:
		await get_tree().process_frame
	hero = main.hero
	var city: LastCity = main.district.city
	var t := Time.get_ticks_msec()
	city.finish()
	_turned(city)
	print("the rest of the town stands after %d ms" % (Time.get_ticks_msec() - t))
	await _frames(4)
	_town(city)
	_loot(city)
	_rooms(city)
	_sheraton(city)
	_night()
	await _ways(city)
	await _walk(city)
	await _dead(city)
	_footfalls(city)
	await _upstairs(city)
	print("ruins_test: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed else 0)


func _capsule(p: Vector3, up := 0.24, r := 0.23, h := 1.45) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var c := CapsuleShape3D.new()
	c.radius = r
	c.height = h
	q.shape = c
	q.transform = Transform3D(Basis(), p + Vector3.UP * (up + h * 0.5))
	q.collision_mask = 1
	q.exclude = [hero.get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _town(city: LastCity) -> void:
	var houses: Array = city.city["houses"]
	_check("there are houses to enter all over the town", houses.size() >= 45, "%d" % houses.size())
	_check("every block stands", city.blocks.size() == (city.city["blocks"] as Array).size(), "%d" % city.blocks.size())
	var open := 0
	var shut := 0
	var gone := 0
	for b: RuinBlock in city.blocks.values():
		for d in b.doors:
			if d.kind != "street":
				continue
			if d.gone:
				gone += 1
			elif absf(d.opened) < 0.05:
				shut += 1
			else:
				open += 1
	_check("street doors stand open, are shut, are gone", open > 5 and shut > 5 and gone > 5, "%d open, %d shut, %d gone" % [open, shut, gone])


## East is to the east: the stadium lies south-west of the hotel, as it does in
## Nouakchott (x runs to the east-north-east, z to the south-south-east).
func _turned(city: LastCity) -> void:
	var t := city.turned(Vector3(287, 0, 357))
	_check("the town lies the right way round", t.x < -250.0 and t.z > 300.0 and city.turned(Vector3(20, 0, -20)) == Vector3(20, 0, -20), "%s" % t.snappedf(0.1))
	# the avenue meets the street's two ends
	var gaps := []
	for r: Array in main.district.geo.roads:
		if int(r[0]) != 450861495:
			continue
		var ends := {}
		for i in range(1, (r[3] as Array).size()):
			var a := Vector3(r[3][i - 1][0], 0, r[3][i - 1][1])
			var b := Vector3(r[3][i][0], 0, r[3][i][1])
			for x: float in [-96.0, 96.0]:
				if (a.x - x) * (b.x - x) <= 0.0 and a.x != b.x:
					ends[x] = a.lerp(b, (x - a.x) / (b.x - a.x))
		for x: float in ends:
			var over := city.turned(ends[-x] + Vector3(signf(-x) * 0.01, 0, 0))
			gaps.append(absf(over.z - (ends[x] as Vector3).z))
	_check("the avenue goes on where the street ends", gaps.size() == 2 and gaps.max() < 0.3, "%s" % [gaps])


func _loot(city: LastCity) -> void:
	var places := 0
	var bad := []
	var by := {}
	for b: RuinBlock in city.blocks.values():
		for p: Dictionary in b.head.get("loot", []):
			places += 1
			var at := Vector3(p["at"][0], p["at"][1], p["at"][2])
			var out := Vector3(p["out"][0], 0, p["out"][1])
			var base := at.y - float(p["h"])
			by[p["where"]] = int(by.get(p["where"], 0)) + 1
			var ok := false
			for i in range(-6, 7) if p["where"] != "floor" else range(0, 24):
				var d := out.rotated(Vector3.UP, deg_to_rad(15.0 * i))
				for reach: float in [AglsLooting.STAND, 0.54, 0.61, 0.68, 0.76, 0.86]:
					var s := at + d * reach + d.cross(Vector3.UP) * AglsLooting.ASIDE
					s.y = base
					if _capsule(s, 0.24, 0.275) or p["where"] == "floor" and _capsule(s, 0.45, 0.275):
						ok = true
						break
				if ok:
					break
			if not ok:
				bad.append("%s %s %s" % [p["where"], p["room"], at.snappedf(0.1)])
	print("places for loot: %d %s" % [places, by])
	_check("nearly every one of them can be reached", bad.size() < places * 0.04, "%d cannot: %s" % [bad.size(), bad.slice(0, 12)])
	# what a game puts there
	var a := _drawn(city, 7)
	var c := _drawn(city, 7)
	var d := _drawn(city, 8)
	_check("the same seed puts the same things out", a == c, "%d things" % a.size())
	var same := 0
	for k in a:
		if d.get(k) == a[k]:
			same += 1
	_check("another game has others", same < a.size() * 0.35, "%d of %d the same" % [same, a.size()])
	var kinds := {}
	for k in a:
		kinds[a[k]] = int(kinds.get(a[k], 0)) + 1
	print("drawn: ", kinds)
	_check("every kind of thing is to be found", kinds.size() == CityLoot.THINGS.size(), "%d kinds" % kinds.size())


func _drawn(city: LastCity, seed_: int) -> Dictionary:
	var l := CityLoot.new()
	add_child(l)
	for b: RuinBlock in city.blocks.values():
		l.stock(b, seed_)
	var out := {}
	for e in l.things:
		if e["kind"] == "item":
			out[e["at"]] = e["what"]
	l.free()
	return out


## The Sheraton (tools/town/sheraton.py) on the plot the town has left free: its
## land meets the town's ground, and one can walk from the road to all of it.
const SHERATON := {"the porch": Vector3(-427.3, 3.0, -195.4), "its front terrace": Vector3(-406.6, 3.5, -204.0), "the west gate": Vector3(-484.8, 1.0, -198.5), "the arcades": Vector3(-434.5, 3.0, -252.9), "the garden": Vector3(-462.6, 1.4, -244.0), "the pool's edge": Vector3(-493.2, 1.0, -260.9), "the pool": Vector3(-503.6, -0.8, -277.7), "the bar": Vector3(-438.8, 3.0, -290.7), "the conference centre": Vector3(-332.3, 3.5, -214.2), "the car park": Vector3(-465.2, 0.7, -117.4)}

func _sheraton(city: LastCity) -> void:
	var m: Landmark = city.landmarks[0] if not city.landmarks.is_empty() else null
	_check("the Sheraton stands", m != null and m.up() and m.blocks.size() >= 8, "%d parts" % (m.blocks.size() if m else 0))
	if m == null:
		return
	var space := get_world_3d().direct_space_state
	var ring: Array = city.city["plots"][0]["ring"]
	var mid := m.box.get_center()
	var steps := []
	for i in ring.size():
		var a := Vector3(ring[i][0], 0, ring[i][1])
		var b := Vector3(ring[(i + 1) % ring.size()][0], 0, ring[(i + 1) % ring.size()][1])
		for k in range(1, int(a.distance_to(b) / 7.0)):
			var p := a.lerp(b, k * 7.0 / a.distance_to(b))
			var n := (b - a).normalized().cross(Vector3.UP)
			var h := []
			for d: float in [0.6, -0.6]:                    # (from low above it: walls stand on some of it)
				var q := p + n * d
				var y := city.height_at(q.x, q.z)
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(q.x, y + 1.1, q.z), Vector3(q.x, y - 1.0, q.z), 1))
				if not hit.is_empty():
					h.append((hit["position"] as Vector3).y)
			if h.size() == 2:
				steps.append(absf(h[0] - h[1]))
	steps.sort()
	_check("its land goes over into the town's", steps.size() > 60 and steps[int(steps.size() * 0.9)] < 0.35, "%d places, %.2f m in the middle, %.2f at nine of ten" % [steps.size(), steps[steps.size() / 2], steps[int(steps.size() * 0.9)]])
	var around := AABB(m.box.position - Vector3(4, 0, 4), m.box.size + Vector3(12, 0, 8))
	around.position.y = -4.0
	var src := NavigationMeshSourceGeometryData3D.new()
	src.add_faces(CityPaths.ground(city, around), Transform3D.IDENTITY)
	for b in city.standing():
		for f in b.faces():
			src.add_faces(f, Transform3D.IDENTITY)
	var nm := CityPaths._mesh(around, 0.25)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	var map := NavigationServer3D.map_create()
	NavigationServer3D.map_set_use_async_iterations(map, false)
	NavigationServer3D.map_set_cell_size(map, 0.25)
	NavigationServer3D.map_set_cell_height(map, CityPaths.CELL_H)
	NavigationServer3D.map_set_active(map, true)
	var region := NavigationServer3D.region_create()
	NavigationServer3D.region_set_use_async_iterations(region, false)
	NavigationServer3D.region_set_map(region, map)
	NavigationServer3D.region_set_navigation_mesh(region, nm)
	NavigationServer3D.map_force_update(map)
	var from := NavigationServer3D.map_get_closest_point(map, Vector3(-274, 0.8, -186))
	var missed := []
	for k: String in SHERATON:
		var to: Vector3 = SHERATON[k]
		var w := NavigationServer3D.map_get_path(map, from, to, true)
		if w.is_empty() or w[-1].distance_to(to) > 1.2:
			missed.append(k)
	_check("one can walk from the road to all of it", missed.is_empty(), "%d places%s" % [SHERATON.size(), "" if missed.is_empty() else ", not to " + ", ".join(missed)])
	NavigationServer3D.free_rid(region)
	NavigationServer3D.free_rid(map)


## At night (-- night) its lamps burn: their light has been worked out beforehand
## for every wall and all of its land (tools/town/night.py).
func _night() -> void:
	var dir := Landmark.DIR + "sheraton/"
	var was := Lamps.lit
	Lamps.lit = false
	_check("by day no lamp burns", Lamps.of(dir) == null)
	Lamps.lit = true
	var l := Lamps.of(dir)
	_check("at night the Sheraton's lamps burn", l != null and Vector2(l.sheet.get_size()) == Vector2(l.head["sheet_size"][0], l.head["sheet_size"][1]))
	if l:
		var parts := 0
		var corners := 0
		var off := 0
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".ruin"):
				continue
			var d := RuinBlock.read(dir + f)
			for s: Dictionary in d["head"]["surfaces"]:
				if l.material(s["name"]) == RuinBlock.material(s["name"]):
					continue                                        # (glass one looks through: it has no place there)
				parts += 1
				for u in RuinBlock.arrays(d["raw"], s)[Mesh.ARRAY_TEX_UV2] as PackedVector2Array:
					corners += 1
					if u.x <= 0.0 or u.y <= 0.0 or u.x >= 1.0 or u.y >= 1.0:
						off += 1
		_check("every one of its walls has its place in the lamps' light", parts > 40 and off == 0, "%d surfaces, %d corners, %d off the sheet" % [parts, corners, off])
		var g := l.glow()
		var n := l.lights()
		_check("one sees the lamps, and they shine on people", g.mesh.surface_get_array_index_len(0) == int(l.head["glow_triangles"]) * 3 and n.get_child_count() > 60, "%d lamps, %d m of strips, %d for people" % [l.head["lamps"], l.head["metres"], n.get_child_count()])
		g.free()
		n.free()
	Lamps.lit = was
	RenderingServer.global_shader_parameter_set("lamp_box", Vector4.ZERO)


## From the street into the rooms, on the dead's own ways.
func _ways(city: LastCity) -> void:
	var paths := main.find_child("CityPaths", true, false) as CityPaths
	if paths == null:
		_check("the ways of the town are made", false)
		return
	var some: Array = city.city["houses"].slice(0)
	some.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a["at"][0], a["at"][2]).length() < Vector2(b["at"][0], b["at"][2]).length())
	var t := Time.get_ticks_msec()
	var rooms := 0
	var reached := 0
	for h: Dictionary in some.slice(0, 6):
		var c := Vector3(h["at"][0], h["at"][1], h["at"][2])
		var until := Time.get_ticks_msec() + 20000
		while Time.get_ticks_msec() < until:
			paths.want(c, 24.0)
			await get_tree().process_frame
			if paths._jobs.is_empty() and paths.ready_at(c):
				paths.want(c, 24.0)
				if paths._jobs.is_empty():
					break
		var map := get_world_3d().navigation_map
		until = Time.get_ticks_msec() + 8000       # (the map takes the new ways in off the main thread)
		while Time.get_ticks_msec() < until and NavigationServer3D.map_get_closest_point(map, c).distance_to(c) > 4.0:
			await _frames(10)
		await _frames(30)
		var door := Vector3(h["door"][0], h["door"][1], h["door"][2])
		var out := Vector3.BACK
		for b: RuinBlock in city.blocks.values():
			for d in b.doors:
				if d.kind == "street" and d.global_position.distance_to(door) < 0.05:
					out = d.out
		var from := NavigationServer3D.map_get_closest_point(map, door + out * 2.0)
		var here := 0
		var all := 0
		for r: Array in h["rooms"]:
			if int(r[1]) != 0 or r[0] in ["wash"]:
				continue
			rooms += 1
			all += 1
			var to := Vector3(r[2][0], r[2][1], r[2][2])
			var w := NavigationServer3D.map_get_path(map, from, to, true)
			if w.size() > 0 and Vector2(w[-1].x - to.x, w[-1].z - to.z).length() < 1.6:
				reached += 1
				here += 1
		print("  house at %s: %d of %d rooms from %s" % [c.snappedf(0.1), here, all, from.snappedf(0.1)])
	print("ways through six houses after %d ms" % (Time.get_ticks_msec() - t))
	_check("the dead find their way into the rooms", reached >= rooms * 0.75, "%d of %d rooms" % [reached, rooms])


## Every house by itself: the rooms one can walk to from its street door, and
## those upstairs. (Its ways are made at once here, on a map of their own.)
func _rooms(city: LastCity) -> void:
	var n := [0, 0, 0, 0]
	var shut := []
	for h: Dictionary in city.city["houses"]:
		var c := Vector3(h["at"][0], h["at"][1], h["at"][2])
		var r := Vector2(h["size"][0], h["size"][1]).length() * 0.5 + 4.0
		var around := AABB(Vector3(c.x - r, -4.0, c.z - r), Vector3(2.0 * r, 26.0, 2.0 * r)).grow(CityPaths.BORDER)
		var src := NavigationMeshSourceGeometryData3D.new()
		src.add_faces(CityPaths.ground(city, around), Transform3D.IDENTITY)
		var flights := []
		for b: RuinBlock in city.blocks.values():
			var k := b.name.split("_")
			var at := AABB(Vector3(int(k[1]) * 64.0 - 512.0, -10, int(k[2]) * 64.0 - 512.0), Vector3(64, 60, 64)).grow(14.0)
			if at.intersects(around):
				for f in b.faces():
					src.add_faces(f, Transform3D.IDENTITY)
				flights.append_array(b.head.get("flights", []))
		var nm := CityPaths._mesh(around)
		NavigationServer3D.bake_from_source_geometry_data(nm, src)
		var map := NavigationServer3D.map_create()
		NavigationServer3D.map_set_use_async_iterations(map, false)
		NavigationServer3D.map_set_cell_size(map, CityPaths.CELL)
		NavigationServer3D.map_set_cell_height(map, CityPaths.CELL_H)
		NavigationServer3D.map_set_link_connection_radius(map, CityPaths.LINK)
		NavigationServer3D.map_set_active(map, true)
		var made: Array[RID] = [NavigationServer3D.region_create()]
		NavigationServer3D.region_set_use_async_iterations(made[0], false)
		NavigationServer3D.region_set_map(made[0], map)
		NavigationServer3D.region_set_navigation_mesh(made[0], nm)
		for f: Array in flights:
			var a := Vector3(f[0][0], f[0][1], f[0][2])
			if around.has_point(a):
				var l := NavigationServer3D.link_create()
				NavigationServer3D.link_set_map(l, map)
				NavigationServer3D.link_set_start_position(l, a)
				NavigationServer3D.link_set_end_position(l, Vector3(f[1][0], f[1][1], f[1][2]))
				made.append(l)
		NavigationServer3D.map_force_update(map)
		var door := Vector3(h["door"][0], h["door"][1], h["door"][2])
		var out := Vector3.ZERO
		for b: RuinBlock in city.blocks.values():
			for d in b.doors:
				if d.kind == "street" and d.global_position.distance_to(door) < 0.05:
					out = d.out
		var from := NavigationServer3D.map_get_closest_point(map, door + out * 1.6)
		var missed := 0
		for q: Array in h["rooms"]:
			var ok := false
			for off: Vector3 in [Vector3.ZERO, Vector3(0.8, 0, 0.5), Vector3(-0.7, 0, 0.6), Vector3(0.5, 0, -0.8), Vector3(-0.6, 0, -0.7)]:
				var to := Vector3(q[2][0], q[2][1], q[2][2]) + off
				var w := NavigationServer3D.map_get_path(map, from, to, true)
				ok = ok or w.size() > 0 and Vector2(w[-1].x - to.x, w[-1].z - to.z).length() < 1.0 and absf(w[-1].y - to.y) < 0.9
			n[0 if int(q[1]) == 0 else 2] += 1 if ok else 0
			n[1 if int(q[1]) == 0 else 3] += 1
			missed += 0 if ok else 1
		if missed:
			shut.append("%s: %d of %d" % [c.snappedf(0.1), missed, (h["rooms"] as Array).size()])
		for q in made:
			NavigationServer3D.free_rid(q)
		NavigationServer3D.free_rid(map)
	print("  rooms not to be reached: ", shut)
	_check("one can walk from the street into nearly every room", n[0] > n[1] * 0.95, "%d of %d" % [n[0], n[1]])
	_check("and up into those on the upper floors", n[2] > n[3] * 0.88, "%d of %d" % [n[2], n[3]])


func _go(to: Vector3, limit := 8.0) -> bool:
	for i in int(limit * 60.0):
		var d := to - hero.global_position
		d.y = 0.0
		if d.length() < 0.3:
			hero.ctl["move"] = Vector2.ZERO
			return true
		hero.cam.yaw = atan2(-d.x, -d.z)
		hero.cam.pitch = -0.15
		hero.ctl["move"] = Vector2(0, 1)
		hero.ctl["walk"] = false
		await _frames(1)
	hero.ctl["move"] = Vector2.ZERO
	return false


func _use(limit := 5.0) -> void:
	await _frames(8)
	hero.ctl["cover"] = true
	await _frames(3)
	hero.ctl["cover"] = false
	for i in int(limit * 60.0):
		await _frames(1)
		if not hero.looting.busy():
			break


func _walk(city: LastCity) -> void:
	# a shut street door near by, and something inside
	var door: RuinDoor
	for b: RuinBlock in city.blocks.values():
		for d in b.doors:
			if d.kind == "street" and not d.gone and absf(d.opened) < 0.05 and (door == null or d.global_position.distance_to(Vector3.ZERO) < door.global_position.distance_to(Vector3.ZERO)):
				var s := d.global_position + d.out * 1.7
				if _capsule(Vector3(s.x, city.height_at(s.x, s.z), s.z), 0.35) and absf(city.height_at(s.x, s.z) - d.global_position.y) < 0.42:
					door = d
	if door == null:
		_check("a shut door was found", false)
		return
	var at := door.global_position + door.out * 1.7
	hero.global_position = Vector3(at.x, maxf(city.height_at(at.x, at.z), door.global_position.y - 0.4) + 0.25, at.z)
	hero.velocity = Vector3.ZERO
	await _frames(40)
	hero.cam.yaw = atan2(door.out.x, door.out.z)
	hero.cam.pitch = -0.1
	await _frames(10)
	_check("before a shut door he is offered to open it", hero.hint.contains("OPEN THE DOOR"), hero.hint)
	await _use()
	_check("he has pushed it open", absf(door.opened) > 0.9, "%.2f" % door.opened)
	var y0 := hero.global_position.y
	var inside := door.global_position - door.out * 1.4
	await _go(door.global_position + door.out * 0.6)
	var got := await _go(inside)
	_check("and walks in over the sill", got, "%.2f m up, %.2f m short" % [hero.global_position.y - y0, Vector2(inside.x - hero.global_position.x, inside.z - hero.global_position.z).length()])
	# take what lies in the open: every kind of place once
	for where in ["floor", "table", "trunk", "wardrobe"]:
		var e := _near(where)
		if e.is_empty():
			print("no %s to try" % where)
			continue
		var out: Vector3 = e["out"]
		if where == "floor":
			for i in 24:
				var d := Vector3.BACK.rotated(Vector3.UP, i * TAU / 24.0)
				var s: Vector3 = e["at"] + d * 1.0
				if _capsule(s, 0.30) and _capsule(e["at"] + d * 0.5, 0.30):
					out = d
					break
		var base: float = (e["at"] as Vector3).y - float(e["h"])
		hero.global_position = Vector3(e["at"].x, base + 0.05, e["at"].z) + out * 1.05
		hero.velocity = Vector3.ZERO
		hero.cam.yaw = atan2(out.x, out.z)
		hero.cam.pitch = -0.45 if where in ["floor", "trunk"] else -0.15
		await _frames(30)
		if e["holder"]:
			_check("the %s can be opened" % where, hero.hint.contains("OPEN THE " + where.to_upper()), hero.hint)
			await _use()
			_check("it stands open", (e["holder"] as RuinDoor).opened > 0.9)
			await _frames(20)
			hero.cam.yaw = atan2(out.x, out.z)
			await _frames(12)
		var before: int = int(main.loot.bag.get(e["what"], 0))
		var ammo: int = hero.reserve
		_check("what lies there is offered (%s)" % where, hero.hint.contains("TAKE"), hero.hint)
		await _use()
		_check("he has it (%s)" % where, int(main.loot.bag.get(e["what"], 0)) == before + int(e["count"]), "%s: %d" % [e["what"], int(main.loot.bag.get(e["what"], 0))])
		if e["what"] in ["rounds", "magazine"]:
			_check("the rounds are his", hero.reserve == ammo + int(e["count"]), "%d -> %d" % [ammo, hero.reserve])
	# steps
	await _steps(city)


func _near(where: String) -> Dictionary:
	var best := {}
	var bd := INF
	for e: Dictionary in main.loot.things:
		if e["kind"] != "item" or e.get("gone", false) or e["where"] != where:
			continue
		if e["holder"] and (e["holder"] as RuinDoor).opened > 0.05:
			continue
		# (nothing else within reach: he would be offered that)
		if main.loot.around(e["at"]).any(func(o: Dictionary) -> bool: return o != e and not o.get("gone", false) and o.get("door") != e["holder"] and (o["at"] as Vector3).distance_to(e["at"]) < 2.2):
			continue
		var out: Vector3 = e["out"]
		var h := 0.02
		for b: RuinBlock in main.district.city.blocks.values():
			for p: Dictionary in b.head.get("loot", []):
				if Vector3(p["at"][0], p["at"][1], p["at"][2]).distance_to(e["at"]) < 0.01:
					h = float(p["h"])
		var stand: Vector3 = e["at"] + out * 1.05 - Vector3.UP * h
		if not _capsule(stand, 0.30):
			continue
		var d: float = (e["at"] as Vector3).distance_to(hero.global_position)
		if d < bd:
			bd = d
			best = e
			best["h"] = h
	return best


## The dead of the town: they are there when he comes, on ground they can walk,
## a shot brings them, and they find him in a house.
func _dead(city: LastCity) -> void:
	if not ZombieModel.available():
		print("no zombies here: their bodies are private")
		return
	var d: CityDead = main.dead
	# the nearest house with a corridor
	var is_hall := func(r: Array) -> bool: return r[0] == "hall" and int(r[1]) == 0
	var some: Array = city.city["houses"].filter(func(q: Dictionary) -> bool: return (q["rooms"] as Array).any(is_hall))
	some.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a["at"][0], a["at"][2]).length() < Vector2(b["at"][0], b["at"][2]).length())
	var hall: Array = (some[0]["rooms"] as Array).filter(is_hall)[0][2]
	hero.global_position = Vector3(hall[0], hall[1] + 0.1, hall[2])
	hero.velocity = Vector3.ZERO
	hero.health = 1e6
	d.most = 9
	d.setup(main, city, d.paths, 9, 7)
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < 25000 and main.zombies.size() < 6:
		await _frames(1)
	_check("the dead are there when he comes", main.zombies.size() >= 5, "%d after %.1f s" % [main.zombies.size(), (Time.get_ticks_msec() - t) * 0.001])
	var fallen := 0
	var start := {}
	for z: Zombie in main.zombies:
		start[z] = z.global_position
		if z.global_position.y < city.height_at(z.global_position.x, z.global_position.z) - 1.0:
			fallen += 1
	_check("none has fallen through the ground", fallen == 0, "%d" % fallen)
	for k in 5:
		for z: Zombie in main.zombies:
			if is_instance_valid(z):
				z.hear(hero.global_position, 1.0)
		await _frames(30)
	var close := 99.0
	var saw := 0
	for k in 40:
		await _frames(60)
		for z: Zombie in main.zombies:
			if is_instance_valid(z):
				close = minf(close, z.global_position.distance_to(hero.global_position))
				if z.mind == Zombie.Mind.SIGHT:
					saw += 1
		if close < 1.6:
			break
	var moved := 0
	for z in start:
		if is_instance_valid(z) and (z as Zombie).global_position.distance_to(start[z]) > 2.0:
			moved += 1
	_check("a noise brings them", moved >= 1, "%d of %d have come away" % [moved, start.size()])
	_check("one finds him in the house", close < 2.2, "%.1f m" % close)


## He is upstairs, one of them stands in the passage below and knows it.
func _upstairs(city: LastCity) -> void:
	var some: Array = main.zombies.filter(func(q: Node) -> bool: return is_instance_valid(q) and not q.dead)
	if some.is_empty():
		return
	var hall := func(h: Dictionary, lev: int) -> Vector3:
		for r: Array in h["rooms"]:
			if r[0] == "hall" and int(r[1]) == lev:
				return Vector3(r[2][0], r[2][1], r[2][2])
		return Vector3.INF
	var two: Array = city.city["houses"].filter(func(q: Dictionary) -> bool: return hall.call(q, 1) != Vector3.INF)
	two.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return Vector2(a["at"][0], a["at"][2]).length() < Vector2(b["at"][0], b["at"][2]).length())
	var low: Vector3 = hall.call(two[0], 0)
	var high: Vector3 = hall.call(two[0], 1)
	for q: Zombie in some.slice(1):
		q.process_mode = Node.PROCESS_MODE_DISABLED
		q.global_position.y -= 40.0
	var z: Zombie = some[0]
	hero.global_position = high + Vector3.UP * 0.1
	hero.velocity = Vector3.ZERO
	z.global_position = low + Vector3.UP * 0.3
	var paths := main.find_child("CityPaths", true, false) as CityPaths
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and not paths.ready_at(low):
		paths.want(low, 24.0)
		await get_tree().process_frame
	await _frames(60)
	z.global_position = low + Vector3.UP * 0.3
	z._deaf = 0.0
	z._heard_at = hero.global_position
	z._set_mind(Zombie.Mind.HEARD)
	var top := 0.0
	var close := 99.0
	for k in 40:
		await _frames(30)
		if not is_instance_valid(z):
			break
		if z.mind == Zombie.Mind.ROUNDS:                     # (he hears him again)
			z._heard_at = hero.global_position
			z._set_mind(Zombie.Mind.HEARD)
		if OS.get_cmdline_user_args().has("verbose"):
			print("  %.1f s: %s %s phase %d, way %d, next %s, pressed %.1f, %s" % [k * 0.5, z.global_position.snappedf(0.01), Zombie.Mind.keys()[z.mind], z._phase, z._way.size(), z._way[mini(z._way_i, z._way.size() - 1)].snappedf(0.01) if z._way.size() else "-", z._pressed, "crawls" if z.crawling else z.model.playing()])
		top = maxf(top, z.global_position.y - low.y)
		close = minf(close, z.global_position.distance_to(hero.global_position))
		if close < 1.8:
			break
	_check("one of them comes up the stairs after him", close < 2.2, "%.1f m up, %.1f m from him" % [top, close])


## What he treads on, and that running over a floor is heard by the dead near
## by, over sand not (AGLS's footsteps).
func _footfalls(city: LastCity) -> void:
	var space := hero.get_world_3d().direct_space_state
	var room: Array = []
	for r: Array in city.city["houses"][0]["rooms"]:            # (sand lies in most of them: a bare floor)
		for k in 9:
			var p := Vector3(r[2][0] + (k % 3 - 1) * 0.8, r[2][1], r[2][2] + (k / 3 - 1) * 0.8)
			if room.is_empty() and Footfalls.ground(p, space) == "concrete":
				room = [p.x, p.y, p.z]
	_check("there is a bare floor in a house", not room.is_empty())
	if room.is_empty():
		return
	var wet := Vector3.INF
	var dry := Vector3.INF
	for x in range(-300, 300, 10):
		for z in range(-300, 300, 10):
			var p := Vector3(x, city.height_at(x, z), z)
			if city.depth_at(p) > 0.15 and wet == Vector3.INF:
				wet = p
			if dry == Vector3.INF and absf(x) > 120 and city.depth_at(p) == 0.0 and not city.paved(p) and city.buried(p):
				dry = p
	var on := [Footfalls.ground(Vector3(room[0], room[1], room[2]), space), Footfalls.ground(Vector3(0, 0, -21), space), Footfalls.ground(wet, space), Footfalls.ground(dry, space)]
	_check("a floor, the tarmac, the marsh and the sand are told apart", on == ["concrete", "concrete", "water", "sand"], "%s" % [on])
	var some: Array = main.zombies.filter(func(q: Node) -> bool: return is_instance_valid(q) and not q.dead)
	if some.is_empty():
		return
	var z: Zombie = some[0]
	var floor_ := Vector3(room[0], room[1], room[2])
	var got := []
	for how in [[floor_, false], [floor_, true], [dry, false]]:
		z.global_position = how[0] + Vector3(1.0, 0.1, 0)
		z.mind = Zombie.Mind.ROUNDS
		z._deaf = 0.0
		z._heard = 0.0
		for k in 3:
			Footfalls.step(how[0], hero.get_world_3d(), AglsMovement.Gait.RUN, how[1], hero)
		got.append(z._heard)
	_check("the dead hear him run over a floor, hardly when he crouches, not on sand", got[0] > 1.0 and got[1] < 0.3 and got[2] == 0.0, "%s" % [got])


func _steps(_city: LastCity) -> void:
	for h: float in [0.18, 0.40, 0.62]:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(4, h, 4)
		cs.shape = bx
		b.add_child(cs)
		# on the flat street before the hotel
		b.position = Vector3(1.0, h * 0.5, -25.0)
		add_child(b)
		hero.global_position = Vector3(1.0, 0.1, -30.0)
		hero.velocity = Vector3.ZERO
		await _frames(30)
		await _go(Vector3(1.0, 0, -25.5), 4.0)
		var up := hero.global_position.y
		print("  step %.2f: he is at %s, state %s, clip '%s', looting '%s'" % [h, hero.global_position.snappedf(0.01), hero.state, hero._clip, hero.looting.phase])
		if h < 0.45:
			_check("a step of %d cm is climbed" % int(h * 100.0), up > h - 0.05, "%.2f" % up)
		else:
			_check("one of %d cm is not" % int(h * 100.0), up < 0.2, "%.2f" % up)
		b.queue_free()
		await _frames(2)

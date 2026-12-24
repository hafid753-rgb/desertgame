extends Node
## TownPlanner (OpenCastle's planner, re-dressed as a Saharan ksar): the
## invariants its plan must keep, on the real baked terrain.
##   godot --headless --path . res://tests/town_test.tscn
var passed := 0
var failed := 0
const C := Vector2(160, 370)


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _plan(t: JourneyTerrain) -> TownPlanner:
	var tp := TownPlanner.new(t, C, 4242, 300.0)
	tp.lay_ksar(C, Vector2(-1, 0.05), 56.0, "quad", 17.0, 2.2, 1.2, 6.0)
	tp.lay_town(62.0)
	tp.lay_market_stalls()
	return tp


func _footprint(it: Dictionary) -> PackedVector2Array:
	var at: Vector2 = it["at"]
	var yaw: float = it["yaw"]
	var sx: float
	var sz: float
	match it["kind"]:
		"house":
			sx = it["w"]
			sz = it["d"]
		"agadir":
			sx = it["side"]
			sz = it["side"]
		"mosque":
			sx = it["w"]
			sz = it["l"]
	var out := PackedVector2Array()
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		# (shrunk 5 cm: houses built wall to wall share a face)
		out.append(TownPlanner.local_pt(at, yaw, c.x * (sx * 0.5 - 0.05), c.y * (sz * 0.5 - 0.05)))
	return out


func _ready() -> void:
	var t := JourneyTerrain.new()
	var t0 := Time.get_ticks_usec()
	var tp := _plan(t)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	_check("plans in well under a frame budget's worth of load time", ms < 1500.0, "%.0f ms" % ms)
	var tp2 := _plan(t)
	_check("deterministic from its seed", tp2.items.size() == tp.items.size() and (tp2.items[-1]["at"] as Vector2).is_equal_approx(tp.items[-1]["at"]),
		"%d items" % tp.items.size())
	var kinds := {}
	for it in tp.items:
		kinds[it["kind"]] = int(kinds.get(it["kind"], 0)) + 1
	_check("a walled ksar: >= 4 towers, curtains, one gate", int(kinds.get("tower", 0)) >= 4 and int(kinds.get("curtain", 0)) >= 4 and int(kinds.get("gate", 0)) == 1, str(kinds))
	_check("an agadir, a mosque, a well", kinds.has("agadir") and kinds.has("mosque") and kinds.has("well"), "")
	_check("a town: >= 25 plots, a market square, >= 5 streets", tp.plots.size() >= 25 and not tp.square.is_empty() and tp.streets.size() >= 5,
		"%d plots, %d streets" % [tp.plots.size(), tp.streets.size()])
	var gn: Vector2 = tp.ksar["gn"]
	_check("the gate looks toward the town (OpenCastle's gate side)", gn.dot(Vector2(-1, 0.05).normalized()) > 0.7, "gn.u %.2f" % gn.dot(Vector2(-1, 0.05).normalized()))
	# curtains end inside a tower or at the gate (never stop short in the open)
	var nodes: Array = tp.ksar["nodes"]
	var bad := 0
	for it in tp.items:
		if it["kind"] != "curtain":
			continue
		for e in [it["a"], it["b"]]:
			var ok := false
			for nd in nodes:
				var lim: float = 4.0 if nd["kind"] == "gate" else float(nd["r"])
				if (e as Vector2).distance_to(nd["p"]) <= lim + 0.01:
					ok = true
			if not ok:
				bad += 1
	_check("every curtain ends inside a tower or the gate", bad == 0, "%d loose ends" % bad)
	# no two buildings overlap
	var fps: Array = []
	for it in tp.items:
		if it["kind"] in ["house", "agadir", "mosque"]:
			fps.append(_footprint(it))
	var overlaps := 0
	for i in fps.size():
		for j in range(i + 1, fps.size()):
			for poly in Geometry2D.intersect_polygons(fps[i], fps[j]):
				if TownPlanner.area(poly) > 0.25:
					overlaps += 1
	_check("no two buildings share ground (the land raster)", overlaps == 0, "%d of %d buildings" % [overlaps, fps.size()])
	# buildings stay off the streets
	var on_street := 0
	for it in tp.items:
		if it["kind"] != "house":
			continue
		for st in tp.streets:
			if TownPlanner.to_polyline(it["at"], st["pts"]) < float(st["width"]) * 0.5:
				on_street += 1
	_check("no house stands in a street", on_street == 0, "%d" % on_street)
	# every town house opens on its street
	var facing := 0
	var town_houses := 0
	for it in tp.items:
		if it["kind"] != "house" or it["tag"] != "town":
			continue
		town_houses += 1
		var f := Vector2(sin(it["yaw"]), cos(it["yaw"]))
		var door: Vector2 = (it["at"] as Vector2) + f * (float(it["d"]) * 0.5 + 1.2)
		for st in tp.streets:
			if TownPlanner.to_polyline(door, st["pts"]) < float(st["width"]) * 0.5 + 1.0:
				facing += 1
				break
	_check("every town house's door opens on a street", facing == town_houses, "%d / %d" % [facing, town_houses])
	# the mosque's qibla wall to the east (its back, local -Z)
	for it in tp.items:
		if it["kind"] == "mosque":
			var back := -Vector2(sin(it["yaw"]), cos(it["yaw"]))
			_check("the mosque's qibla wall faces east (within 45 deg)", back.x > cos(deg_to_rad(45.0)), "back %s" % str(back))
		if it["kind"] == "agadir":
			var d_ag := (it["at"] as Vector2).distance_to(tp.ksar["gp"])
			_check("the agadir stands at the far side from the gate (placeKeep)", d_ag > (tp.ksar["C"] as Vector2).distance_to(tp.ksar["gp"]), "%.1f m" % d_ag)
	# inside the walls; the town outside them
	var ring: PackedVector2Array = tp.ksar["ring"]
	var out_in := 0
	for it in tp.items:
		if it["kind"] == "house" and it["tag"] == "ksar" and not TownPlanner.inside(it["at"], ring):
			out_in += 1
		if it["kind"] == "house" and it["tag"] == "town" and TownPlanner.inside(it["at"], tp.ksar["outer"]):
			out_in += 1
	_check("ksar houses inside the walls, town houses outside them", out_in == 0, "%d misplaced" % out_in)
	var steep := 0
	for it in tp.items:
		if it["kind"] == "house" and float(it["base"]) > 2.45:
			steep += 1
	_check("no house on ground falling > 2.45 m under it", steep == 0, "%d" % steep)
	await _in_the_films_look()
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


## The film's look (game/film) shows the same town and lets it stand still:
## its walls, and the rocks of the gorge, must stay solid all the same.
func _in_the_films_look() -> void:
	var place: RefCounted = load("res://game/film/live/film_place.gd").new(10.0, 403.0)
	place.build(self)
	for i in 3:
		await get_tree().physics_frame
	var space := get_tree().root.find_world_3d().direct_space_state
	var ground: JourneyTerrain = place.terrain
	var high := func(at: Vector2) -> float:                                     # how far the solid thing there reaches over the sand
		var g := ground.height(at.x, at.y)
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(at.x, g + 60.0, at.y), Vector3(at.x, g - 2.0, at.y), Combat.LAYER_WORLD))
		return -9.0 if hit.is_empty() else (hit.position as Vector3).y - g
	var houses := 0
	var solid := 0
	for it: Dictionary in place.world.town.items:
		if it["kind"] == "house":
			houses += 1
			var most := -9.0                                                        # (some have an open yard in the middle)
			for c: Vector2 in _footprint(it):
				most = maxf(most, high.call(c.lerp(it["at"], 0.12)))
			if most > 1.5:
				solid += 1
	_check("in the film's look the houses are solid", houses > 20 and solid == houses, "%d of %d" % [solid, houses])
	var cliffs: Array = [Vector2(20, -60), Vector2(-100, -60), Vector2(130, -60)].map(high)
	_check("... and so are the cliffs of the gorge, and its way through is free", cliffs.min() > 4.0 and high.call(Vector2(76, -90)) < 0.5,
		"%s m high; the way %.1f" % [cliffs.map(func(h: float) -> String: return "%.1f" % h), high.call(Vector2(76, -90))])

class_name CityDead
extends Node3D
## The dead who keep the town. City.py marked some five hundred places where
## one may stand, in rooms and in the streets; every game draws who is there.
## Those near the hero walk about (Zombie: AGLS's own mind, sight and
## hearing), the others wait where they were left.
const SHARE := 0.42                    # how many of the places are taken
const STREET := 72.0                   # one in the open is there from this far on ...
const ROOM := 46.0                     # ... one behind walls from here
const AWAY := 30.0                     # and this much farther off he is put away again
var hero: ShooterHero
var main: Node3D
var city: LastCity
var paths: CityPaths
var most := 10
var posts: Array[Dictionary] = []
var fallen := 0
var _t := 0.0


func setup(main_: Node3D, city_: LastCity, paths_: CityPaths, most_: int, seed_: int) -> void:
	name = "CityDead"
	main = main_
	hero = main.hero
	city = city_
	paths = paths_
	most = most_
	var list: Array = city.city["posts"]
	for i in list.size():
		var r := RandomNumberGenerator.new()
		r.seed = hash([seed_, "dead", i])
		if r.randf() > SHARE:
			continue
		var p: Array = list[i]
		var at := Vector3(p[0], p[1], p[2])
		if at.distance_to(hero.global_position) < 16.0:
			continue
		posts.append({"at": at, "house": int(p[3]), "who": ZombieModel.WHO[r.randi() % ZombieModel.WHO.size()], "seed": r.randi(), "dead": false, "z": null})


func _physics_process(delta: float) -> void:
	_t -= delta
	if _t > 0.0 or not main.ready_for_play:
		return
	_t = 0.25
	var p := hero.global_position
	paths.want(p, STREET)
	var here := 0
	for q in posts:
		var z: Zombie = q["z"]
		if z == null:
			continue
		if not is_instance_valid(z) or z.dead:
			if not q["dead"]:
				q["dead"] = true
				fallen += 1
			if is_instance_valid(z) and z.global_position.distance_to(p) > STREET + AWAY:
				_remove(q)
			continue
		if z.mind == Zombie.Mind.ROUNDS and z.global_position.distance_to(p) > (ROOM if q["house"] >= 0 else STREET) + AWAY:
			q["at"] = z.global_position
			_remove(q)
			continue
		here += 1
	if here >= most:
		return
	# the nearest who is not there yet
	var best := {}
	var bd := INF
	for q in posts:
		if q["dead"] or q["z"] != null:
			continue
		var d := (q["at"] as Vector3).distance_to(p)
		if d < bd and d < (ROOM if q["house"] >= 0 else STREET) and paths.ready_at(q["at"]):
			bd = d
			best = q
	if not best.is_empty():
		_put(best)


func _remove(q: Dictionary) -> void:
	var z: Zombie = q["z"]
	main.zombies.erase(z)
	z.queue_free()
	q["z"] = null
	if q["dead"]:
		posts.erase(q)


func _put(q: Dictionary) -> void:
	var map := get_world_3d().navigation_map
	var at: Vector3 = NavigationServer3D.map_get_closest_point(map, q["at"])
	if at == Vector3.ZERO or at.distance_to(q["at"]) > 2.5:
		q["dead"] = true                       # (nobody can stand there after all)
		return
	var r := RandomNumberGenerator.new()
	r.seed = q["seed"]
	var z := Zombie.new()
	z.who = q["who"]
	z.target = hero
	z.seed_value = r.randi()
	# his rounds: a few steps in the street, from room to room in a house
	z.rounds.append(at)
	for k in 5:
		var to := at + Vector3(r.randf_range(-7, 7), 0, r.randf_range(-7, 7))
		if q["house"] >= 0:
			var near: Array = city.city["posts"].filter(func(e: Array) -> bool: return int(e[3]) == q["house"] and absf(float(e[1]) - at.y) < 0.6)
			var e: Array = near[r.randi() % near.size()] if not near.is_empty() else [at.x, at.y, at.z]
			to = Vector3(e[0], e[1], e[2]) + Vector3(r.randf_range(-0.5, 0.5), 0, r.randf_range(-0.5, 0.5))
		to = NavigationServer3D.map_get_closest_point(map, to)
		if to.distance_to(z.rounds[-1]) > 1.5 and absf(to.y - at.y) < 1.2:
			z.rounds.append(to)
		if z.rounds.size() > 2:
			break
	z._round = 1 % z.rounds.size()
	z.position = at + Vector3.UP * 0.05
	z.rotation.y = r.randf() * TAU
	add_child(z)
	RoomLight.wear(z)
	q["z"] = z
	main.zombies.append(z)
	main.cam.exclude.append(z.get_rid())


func left() -> int:
	return posts.filter(func(q: Dictionary) -> bool: return not q["dead"]).size()

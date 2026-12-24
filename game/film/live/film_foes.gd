extends Node
## The game's jinn on the film's dunes: Jinn as it is (what it wants, its blows, how it is hurt), kept on this sand, and round its bones the film's ink (film_jinn.gd).
## (No class_name: this is only loaded where the game is.)

const INK := "res://game/film/live/film_jinn.gd"
const K := FilmMirror.K
var play: Control                     ## film_play.gd
var hero: RefCounted                  ## film_hero.gd
var north: RefCounted                 ## film_north.gd, on the journey
var all := []                         ## [the game's jinn, its ink]
var felled := 0
var _n := 0


func _init(p: Control, h: RefCounted) -> void:
	play = p
	hero = h


## one draws itself up out of the sand here (film metres); size 1 is as tall as he is, 1.35 half as tall again
func rise(at: Vector2, size: float, strong := 1.0) -> Node3D:
	var j := Jinn.new()
	_n += 1
	j.visual_scale = 0.75 * size
	j.max_hp = 55.0 * strong
	j.radius = 0.4 * size
	j.chase_speed = 4.4 / sqrt(size)
	j.tempo = 1.25 / size
	j.climbable = false
	j.attacks = Jinn.ATTACKS.duplicate(true)
	for a: String in ["vanish", "ambush", "burst"]:                                # (they fight straight and throw fire; the ring the film has no picture of is left out)
		j.attacks.erase(a)
	for a: String in j.attacks:
		j.attacks[a]["damage"] = float(j.attacks[a]["damage"]) * 0.6
		j.attacks[a]["range"] = float(j.attacks[a]["range"]) * lerpf(1.0, size, 0.7)
	j.ai_enabled = false
	var g: FilmGround = hero.ground
	var x := at.x / K
	var z := -at.y / K
	j.position = Vector3(x, g.height(x, z), z)
	var to: Vector3 = hero.player.global_position - j.position
	j.rotation.y = atan2(-to.x, -to.z)
	play.add_child(j)
	j.home = j.global_position
	j.aggro_radius = 60.0
	j._rng.seed = int(play.A.get("luck", "40")) + _n
	j.reset_physics_interpolation()
	var ink: Node3D = load(INK).new(j, play.scene, Vector3(0, 0, -FilmGround.UP * K))
	play.scene.add_child(ink)
	play.scene.jinn.append(ink)
	all.append([j, ink])
	if play.spray:
		play.spray.ring(at, 0.30 * size, 1.5, 150, 0.22)
	return j


func living() -> Array:
	return all.map(func(q: Array) -> Variant: return q[0]).filter(func(j: Variant) -> bool: return is_instance_valid(j) and not j.is_dead())


## it never goes up or down by itself: this keeps it on the sand
func _physics_process(dt: float) -> void:
	for q: Array in all:
		if is_instance_valid(q[0]) and not (q[0] as Node3D).is_queued_for_deletion():
			var j: Node3D = q[0]
			if north:                                                              # (none goes where a lantern burns)
				var p := Vector2(j.global_position.x, -j.global_position.z) * K
				var out: Vector2 = north.out_of_it(p)
				if out != Vector2.ZERO:
					j.global_position += Vector3(out.x, 0, -out.y) * (5.0 * dt)
				j.aggro_radius = 0.0 if north.in_light > 0.0 else 60.0
				if north.in_light > 5.0 and not j.is_dead() and j.ai_enabled:
					j._die()
			j.global_position.y = lerpf(j.global_position.y, hero.ground.height(j.global_position.x, j.global_position.z), 1.0 - exp(-16.0 * dt))


func step(dt: float) -> void:
	if all.is_empty():
		return
	var were := []
	for q: Array in all:
		var ink: Node3D = q[1]
		ink.wind = FilmWind.WAY * (play.wind * FilmWind.sway(play.night))
		ink.watched = Vector3(play.him.x, play.him.y, play.him_up + 0.25)
		ink.thin = lerpf(ink.thin, _in_the_way(ink), 1.0 - exp(-dt / 0.10))
		were.append(ink._dead)
		ink.begin(dt)
	if all.size() > 1:                                                             # (their strokes are the most work: each jinn's on a processor of its own)
		var t := WorkerThreadPool.add_group_task(func(i: int) -> void: all[i][1].strokes(dt), all.size(), -1, true, "jinn")
		WorkerThreadPool.wait_for_group_task_completion(t)
	else:
		all[0][1].strokes(dt)
	for i in all.size():
		var ink: Node3D = all[i][1]
		var j: Variant = all[i][0] if is_instance_valid(all[i][0]) else null
		var dead: bool = were[i]
		ink.show_()
		if j and not j.ai_enabled and ink.formed >= 0.97 and not j.is_dead():
			j.ai_enabled = true
		if ink.formed < 0.85 and play.spray:                                       # sand runs off it while it comes up
			var a: float = play.dice.randf() * TAU
			play.spray.kick(Vector2(ink._feet.x + cos(a) * 0.22 * ink.size, ink._feet.y + sin(a) * 0.22 * ink.size), Vector3(cos(a) * 0.5, sin(a) * 0.5, 1.4 * ink.formed + 0.6), 14, 0.08, 0.06)
		if ink._dead and not dead:
			felled += 1
			if play.spray:
				play.spray.ring(Vector2(ink._feet.x, ink._feet.y), 0.28 * ink.size, 1.6, 90, 0.14)
		if ink.done:
			ink.leave()
			play.scene.jinn.erase(ink)
	all = all.filter(func(q: Array) -> bool: return not q[1].done)


## does it stand between the lens and him? Then its ink grows thin
func _in_the_way(ink: Node3D) -> float:
	var c := FilmBoy.to_film(play.cam.global_position)
	var to := Vector3(play.him.x, play.him.y, play.him_up) - c
	var p: Vector3 = ink._mid - c
	var s := p.dot(to) / to.length_squared()
	var off := (p - to * s).length() / float(ink.size)
	var near := 1.0 - smoothstep(1.3, 2.3, p.length())                          # (so close that it would fill the picture)
	var front := (1.0 - smoothstep(0.80, 0.95, s)) * smoothstep(-0.1, 0.1, s) * (1.0 - smoothstep(0.45, 0.85, off))
	return 1.0 - maxf(front * 0.85, near)


# ---------------------------------------------------------------- when somebody plays
const WAVES := [[[1.0, 1.0]], [[1.0, 1.0], [1.0, 1.0]], [[1.35, 1.6], [1.0, 1.0], [1.0, 1.0]]]      ## who comes: how tall, how strong
var wave := 0
var quiet := 9.0                      ## so long nobody comes, seconds


## They come up where he has got to: first one, then two, then a tall one with two others. Only where the sand is nearly level, before him, and never at once.
func come(dt: float) -> void:
	var him: Vector2 = play.him
	if not all.is_empty():
		quiet = 11.0
		var l := living()
		var near := 1e9
		for j: Node3D in l:
			near = minf(near, (Vector2(j.global_position.x, -j.global_position.z) * K).distance_to(him))
		if near > 45.0 and not l.is_empty():
			clear()                                                                # he has left them behind
			wave = maxi(wave - 1, 0)
			quiet = 5.0
		return
	if north and north.in_light > 0.0:
		quiet = maxf(quiet, 7.0)
		return
	quiet -= dt
	if quiet > 0.0 or hero.player.is_dead():
		return
	var go: Vector2 = play.him_go
	var way: float = atan2(go.x, -go.y) if go.length() > 1.0 else play._view_heading()
	var far := 8.5 + 1.7 * maxf(go.length() - 2.0, 0.0)
	var who: Array = WAVES[mini(wave, WAVES.size() - 1)]
	var places := []
	for i in who.size():
		var a := way + (i - (who.size() - 1) * 0.5) * 0.44
		var p := him + Vector2(sin(a), -cos(a)) * (far + (1.8 if i % 2 == 1 else 0.0))
		if not _level(p) or north and north.safe(p) > 0.0:
			quiet = 0.35
			return
		places.append(p)
	for i in who.size():
		rise(places[i], who[i][0], who[i][1])
	wave += 1


func _level(p: Vector2) -> bool:
	var land: FilmLand = play.scene.land
	var s := Vector2(land.height(p + Vector2(0.8, 0)) - land.height(p - Vector2(0.8, 0)), land.height(p + Vector2(0, 0.8)) - land.height(p - Vector2(0, 0.8))) / 1.6
	if s.length() >= 0.22 or absf(land.height(p) - land.height(play.him)) >= 5.0:
		return false
	if land.place == null:
		return true
	if land.place.pond.w > 0.0 and p.distance_to(Vector2(land.place.pond.x, land.place.pond.y)) < land.place.pond.w:
		return false
	for o: Vector2 in [Vector2.ZERO, Vector2(0.7, 0), Vector2(-0.7, 0), Vector2(0, 0.7), Vector2(0, -0.7)]:      # (nor in a house, or in a wall)
		var g := Vector3(p.x + o.x, land.height(p + o), -(p.y + o.y)) / K + Vector3(0, FilmGround.UP, 0)
		var hit: Dictionary = hero.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(g + Vector3(0, 30, 0), g + Vector3(0, 0.5, 0)))
		if not hit.is_empty():
			return false
	return true


func clear() -> void:
	for q: Array in all:
		if is_instance_valid(q[0]):
			(q[0] as Node).queue_free()
		q[1].leave()
	all.clear()
	play.scene.jinn.clear()

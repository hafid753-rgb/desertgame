extends RefCounted
## The journey itself in the film's light: water at a well makes him whole, and there he wakes when he has fallen; no jinn follows him into its lantern's light; some wait
## in the empty ksar, small ones with eight legs among them; an enormous one walks the dunes far off; and when he stops and reads the sky a star falls where he has to go.
## (No class_name: this is only loaded where the game is.)

const K := FilmMirror.K
const SAVE := "user://hafid_north.json"
var play: Control                                ## film_play.gd
var hero: RefCounted                             ## film_hero.gd
var place: RefCounted                            ## film_place.gd
var lights: Array = []                           ## [where a well's light is (film metres), how far it reaches]
var nests: Array = []                            ## [where, who: [how tall, how strong] ..., they have come]
var home := Vector3.INF                          ## where he wakes (film metres; z: which way he looks)
var in_light := 0.0                              ## so long he has been in such a light
var alone := 50.0                                ## so long yet until the enormous one is seen, seconds


func _init(p: Control, h: RefCounted) -> void:
	play = p
	hero = h
	place = p.scene.place
	JourneySave.path = SAVE
	for z: Array in place.world.safe_zones:
		var c := FilmBoy.to_film(place.into_film * (z[0] as Vector3))
		lights.append([Vector2(c.x, c.y), float(z[1]) * K])
	for w: Node3D in place.world.wells:
		w.process_mode = Node.PROCESS_MODE_PAUSABLE
		w.used.connect(_drank)
	for k: Dictionary in place.terrain.layout["ksars"]:
		if String(k["well"]) == "dry":
			var c := FilmBoy.to_film(place.into_film * Vector3(float(k["center"][0]), 0, float(k["center"][1])))
			nests.append([Vector2(c.x, c.y), [[0.4, 1.0], [1.0, 1.0], [0.4, 1.0], [0.4, 1.0]], false])
	h.player.read_sky.connect(_show_the_way)
	alone = float(str(p.A.get("giant", "50.0")).get_slice(",", 0))
	var was := JourneySave.load_checkpoint()
	if was.has("at") and not p.A.has("auto"):
		home = Vector3((place.at.x - float(was.at[0])) * K, (float(was.at[1]) - place.at.z) * K, float(was.at[2]))


static func to_film(p: Vector3) -> Vector2:      ## the game's metres -> the film's
	return Vector2(p.x, -p.z) * K


func _drank(w: Node3D, _rested: bool) -> void:
	var at := to_film(w.global_position) + Vector2(0, 2.4) * K                         # (on its south side: he sees the way that is still before him)
	home = Vector3(at.x, at.y, 0.0)
	hero.player.spawn_point = Vector3(at.x, place.height(at) + FilmGround.UP * K, -at.y) / K
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"at": [place.at.x - home.x / K, place.at.z + home.y / K, home.z]}))


## from the beginning again
func forget() -> void:
	home = Vector3.INF
	JourneySave.clear()
	for n: Array in nests:
		n[2] = false
	alone = 50.0


## how far inside a well's light: 0 out in the dark
func safe(p: Vector2) -> float:
	for l: Array in lights:
		var d: float = (l[0] as Vector2).distance_to(p)
		if d < l[1]:
			return 1.0 - d / l[1]
	return 0.0


## out of the light again, if it lies in one
func out_of_it(p: Vector2) -> Vector2:
	for l: Array in lights:
		var v: Vector2 = p - (l[0] as Vector2)
		if v.length() < l[1]:
			return v.normalized()
	return Vector2.ZERO


func step(dt: float) -> void:
	var him: Vector2 = play.him
	in_light = in_light + dt if safe(him) > 0.0 else 0.0
	_ends(dt)
	if not play.A.has("auto") or play.A.has("giant"):
		_far_off(dt)
	for n: Array in nests:
		if not n[2] and him.distance_to(n[0]) < 13.0 and hero.foes.all.is_empty() and not hero.player.is_dead():
			n[2] = true
			var a: float = atan2(him.y - n[0].y, him.x - n[0].x)
			for i in n[1].size():
				var w: float = a + PI + (i - 1) * 0.9
				var at: Vector2 = n[0] + Vector2(cos(w), sin(w)) * (2.6 if i == 1 else 4.0)
				hero.foes.rise(at, n[1][i][0], n[1][i][1])


## Out in the dark the enormous one gets up some fifty metres away, where the land stands highest against the stars; it stays until he has left it far behind.
func _far_off(dt: float) -> void:
	var f: Node = hero.foes
	var him: Vector2 = play.him
	if not f.giant.is_empty():
		var j: Variant = f.giant[0]
		if is_instance_valid(j) and not j.is_dead() and to_film(j.global_position).distance_to(him) > 105.0:
			j._die()
		alone = 80.0
		return
	if in_light > 0.0 or hero.player.is_dead():
		return
	alone -= dt
	if alone > 0.0:
		return
	var said: PackedStringArray = str(play.A.get("giant", "")).split(",")           # (giant=seconds,x,y: a story that says where)
	if said.size() > 2:
		f.stand(Vector2(float(said[1]), float(said[2])))
		return
	var land: FilmLand = play.scene.land
	var eyes := land.height(him) + 1.4
	for i in 2:                                                                  # two places in every picture, twenty-four in all: then the best of them
		_tried += 1
		var a: float = play.dice.randf() * TAU
		var far: float = play.dice.randf_range(42.0, 56.0)
		var at := him + Vector2(sin(a), -cos(a)) * far
		if safe(at) > 0.0 or not f._level(at, 14.0):
			continue
		var up := land.height(at) + 4.0 - eyes                                     # (its breast is to be seen over whatever lies between)
		var good: float = up / far + 0.12 * cos(angle_difference(a, play._view_heading()))
		if good > _best.z and _free(him, at, eyes, up):
			_best = Vector3(at.x, at.y, good)
	if _tried >= 24:
		if _best.z > -1e8:
			f.stand(Vector2(_best.x, _best.y))
		alone = 1.0
		_tried = 0
		_best = Vector3(0, 0, -1e9)


var _tried := 0
var _best := Vector3(0, 0, -1e9)


func _free(from: Vector2, to: Vector2, eyes: float, up: float) -> bool:
	for k in range(1, 12):
		if play.scene.land.height(from.lerp(to, k / 12.0)) > eyes + up * k / 12.0:
			return false
	var a := Vector3(from.x, eyes, -from.y) / K + Vector3(0, FilmGround.UP, 0)
	var b := Vector3(to.x, eyes + up, -to.y) / K + Vector3(0, FilmGround.UP, 0)
	return hero.player.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(a, b)).is_empty()


## F: he stops and looks up, and a star falls where he has to go: along the old road of the caravans to the well that has water, from there to the pond, and then home
func _show_the_way() -> void:
	var him: Vector2 = play.him
	var road := []
	for r: Array in place.terrain.layout["route"]:
		road.append(_at(float(r[0]), float(r[1])))
	road.append_array([_at(place.world.oasis_ksar_center.x, place.world.oasis_ksar_center.z), _at(place.world.oasis_center.x, place.world.oasis_center.z), _at(-30, -760)])
	var best := 0
	var least := INF
	for i in road.size() - 1:
		var d := Geometry2D.get_closest_point_to_segment(him, road[i], road[i + 1]).distance_to(him)
		if d < least:
			least = d
			best = i
	var on: Vector2 = Geometry2D.get_closest_point_to_segment(him, road[best], road[best + 1])
	var far := 70.0                                                             # so far along it
	while best < road.size() - 1:
		var piece := on.distance_to(road[best + 1])
		if piece >= far:
			on = on.move_toward(road[best + 1], far)
			break
		far -= piece
		on = road[best + 1]
		best += 1
	var to := on - him
	var way := atan2(to.x, -to.y)
	play.fall_there(way)
	hero.eye.look_up(way - PI, 4.3)
	hero.up_to = way
	hero.up_until = hero.player.now + 3.7


func _at(x: float, z: float) -> Vector2:         ## the journey's metres -> the film's
	return Vector2((place.at.x - x) * K, (z - place.at.z) * K)


## where the land that is known ends the sand gets deeper and deeper, and he comes no farther
const BOUND := 520.0
func _ends(dt: float) -> void:
	var p := Vector2(place.at.x - play.him.x / K, place.at.z + play.him.y / K)
	var over := maxf(p.length(), maxf(absf(p.x), absf(p.y))) - BOUND
	if over > 0.0 and hero.player.state != Player.State.DEAD:
		var back := -p.normalized()                                               # (journey x to the east: the game's x is turned round)
		hero.player.global_position += Vector3(-back.x, 0.0, -back.y) * minf(over * 1.2, 16.0) * dt

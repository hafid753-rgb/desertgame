class_name FilmGround
extends Node3D
## The film's desert as the ground of the game: how high the sand is and how it slopes (as JourneyTerrain tells it), solid ground that goes with him,
## and what presses into the sand (as SandDeform takes it, group "sand_fx"). All in the game's metres; the film's are FilmMirror.K of them, and the
## film's crest lies UP metres high (the game takes whoever is below -10 for lost).

const K := FilmMirror.K
const UP := 60.0
const CELL := 0.25
const N := 37                                    ## corners along one side: 9 m
const HALF := (N - 1) / 2
const FAR := 6                                   ## cells he may go from the middle before the next patch lies under him
const KEEP := 64                                 ## heights that are remembered, in a square that goes round

var land: FilmLand
var who: CharacterBody3D
var patch: Array[Dictionary] = []                ## two of them: the next one is there before the last one goes
var on := 0
var still := false                               ## the film's own walk makes the footprints now
var spray: FilmSpray                             ## and what flies up from it
var _age := 100
var _h := PackedFloat32Array()
var _c := PackedInt32Array()


func _init(l: FilmLand) -> void:
	land = l
	add_to_group("sand_fx")
	_h.resize(KEEP * KEEP)
	_c.resize(KEEP * KEEP * 2)
	_c.fill(1 << 28)
	for i in 2:
		var m := HeightMapShape3D.new()
		m.map_width = N
		m.map_depth = N
		var s := CollisionShape3D.new()
		s.shape = m
		s.scale = Vector3(CELL, 1.0, CELL)
		s.disabled = true
		var b := StaticBody3D.new()
		b.collision_layer = 1
		b.collision_mask = 0
		b.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		b.add_to_group("sand")
		b.add_child(s)
		add_child(b)
		patch.append({"body": b, "shape": s, "map": m, "mid": Vector2i(1 << 20, 0)})


static func to_film(p: Vector3) -> Vector2:
	return Vector2(p.x, -p.z) * K


func height(x: float, z: float) -> float:
	return land.height(Vector2(x, -z) * K) / K + UP


func normal_at(x: float, z: float) -> Vector3:
	var e := 0.2
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


## how high a corner lies; asked for once and remembered
func _corner(i: int, j: int) -> float:
	var k := posmod(j, KEEP) * KEEP + posmod(i, KEEP)
	if _c[k * 2] != i or _c[k * 2 + 1] != j:
		_c[k * 2] = i
		_c[k * 2 + 1] = j
		_h[k] = height(i * CELL, j * CELL)
	return _h[k]


func _physics_process(_dt: float) -> void:
	if who == null:
		return
	_age += 1
	if _age == 2:
		patch[1 - on].shape.disabled = true
	var p := who.global_position
	var under := height(p.x, p.z)
	if p.y < under - 0.35:                                                    # (whatever happened: nobody falls through the desert)
		who.global_position.y = under + 0.01
		who.velocity.y = maxf(who.velocity.y, 0.0)
	var ahead := p + (Vector3(who.velocity.x, 0.0, who.velocity.z) * 0.35).limit_length((HALF - 8) * CELL)      # (never so far that he is off it himself: he may let go of the sword at full speed)
	var m := Vector2i(roundi(ahead.x / CELL), roundi(ahead.z / CELL))
	var d := m - (patch[on].mid as Vector2i)
	if maxi(absi(d.x), absi(d.y)) >= FAR and _age > 3:
		lay(m)
	else:                                                                            # what the next patch will ask for, a little at a time
		var left := 24
		for r in range(HALF - 4, KEEP / 2):
			for q in range(-r, r + 1):
				for c: Vector2i in [Vector2i(q, -r), Vector2i(q, r), Vector2i(-r, q), Vector2i(r, q)]:
					var i := m.x + c.x
					var j := m.y + c.y
					var k := posmod(j, KEEP) * KEEP + posmod(i, KEEP)
					if _c[k * 2] != i or _c[k * 2 + 1] != j:
						_corner(i, j)
						left -= 1
						if left <= 0:
							return


## solid ground round this corner, from the next step on; the old patch stays until the new one carries
func lay(m: Vector2i) -> void:
	var a := PackedFloat32Array()
	a.resize(N * N)
	for j in N:
		for i in N:
			a[j * N + i] = _corner(m.x + i - HALF, m.y + j - HALF)
	on = 1 - on
	var p := patch[on]
	p.mid = m
	(p.body as Node3D).global_position = Vector3(m.x * CELL, 0.0, m.y * CELL)
	(p.body as Node3D).force_update_transform()                               # at once: or in this step the new heights still lie where the patch was before, and throw him up a third of a metre
	(p.map as HeightMapShape3D).map_data = a
	(p.shape as CollisionShape3D).disabled = false
	_age = 0


## he stands here from now on: ground under him at once
func at(p: Vector3) -> void:
	lay(Vector2i(roundi(p.x / CELL), roundi(p.z / CELL)))


## is water there, and he stands in it
func wet(p: Vector2) -> bool:
	if land.place == null:
		return false
	var w: Vector4 = land.place.pond
	return w.w > 0.0 and p.distance_to(Vector2(w.x, w.y)) < w.w and land.height(p) < w.z - 0.02


## (asked by his steps, which sound there otherwise)
func in_water(at_: Vector3) -> bool:
	return wet(to_film(at_))


## rings go out over the water, and drops fly
func _splash(p: Vector2, hard: float) -> void:
	if spray == null or p.distance_to(_wet_at) < 0.12:
		return
	_wet_at = p
	spray.look.ring(p, clampf(0.35 + 0.35 * hard, 0.3, 1.4))
	if hard > 0.4:
		spray.ring(p, 0.10, 0.55 + 0.5 * hard, int(16.0 * hard), 0.0)


var _wet_at := Vector2.INF


## how much gives way: hard on the flat, loose on a slope
func loose(p: Vector3) -> float:
	return lerpf(0.65, 1.0, smoothstep(4.0, 24.0, rad_to_deg(acos(clampf(normal_at(p.x, p.z).y, -1.0, 1.0)))))


func footprint(at_: Vector3, fwd: Vector3, depth := 1.0) -> void:
	if still:
		return
	var f := Vector2(fwd.x, -fwd.z).normalized()
	var p := to_film(at_)
	if wet(p):
		_splash(p, depth * (0.4 + 0.25 * (who.velocity.length() if who else 0.0)))
		return
	var side := 1.0
	if who:
		var o := p - to_film(who.global_position)
		side = 1.0 if f.x * o.y - f.y * o.x > 0.0 else -1.0                      # (his left lies to the left of the way he faces)
		if spray:
			var v := to_film(Vector3(who.velocity.x, 0.0, who.velocity.z))
			var s := v.length()
			if s > 1.6:                                                             # he pushes off: sand flies back from under his toes
				spray.kick(p, Vector3(-v.x, -v.y, 0.0) * 0.20 + Vector3(0, 0, 0.28 + 0.17 * s), int(9.0 * s), 0.055, clampf(0.030 * s, 0.05, 0.25))
	land.press(land.new_print(p, atan2(-f.x, -f.y), side), clampf(0.8 * depth, 0.4, 1.3) * loose(at_))


## a foot that catches him, when he is struck: it goes in deep and pushes the sand up before it
func dig(at_: Vector3, fwd: Vector3, go: Vector3, hard: float) -> void:
	footprint(at_, fwd, 1.0 + 0.5 * hard)
	var p := to_film(at_)
	if still or wet(p) or spray == null:
		return
	var v := to_film(Vector3(go.x, 0.0, go.z))
	if v.length() < 0.2:
		return
	v = v.normalized()
	var s := loose(at_)
	land.trough(p - v * 0.10 * hard, p + v * 0.04, 0.11 * K, 0.030 * hard * K * s, 0.012 * hard * K)
	spray.kick(p + v * 0.06, Vector3(v.x, v.y, 0.0) * (0.5 + 0.9 * hard) + Vector3(0, 0, 0.5 + 0.7 * hard), int(16.0 + 60.0 * hard * s), 0.07, 0.05 + 0.13 * hard)


func groove(a: Vector3, b: Vector3, width := 0.22, depth := 0.8) -> void:
	if wet(to_film(b)):
		_splash(to_film(b), 1.6)
		return
	land.trough(to_film(a), to_film(b), width * K, 0.034 * depth * K * loose(b), 0.0)          # (no rim: every step of it would push up its own)
	if spray and a.distance_to(b) > 0.02:                                       # (a roll)
		var p := to_film(b)
		var v := (p - to_film(a)).normalized()
		_rolls += 1
		spray.kick(p, Vector3(v.x, v.y, 0.0) * 1.3 + Vector3(0, 0, 0.9), 34, width * 0.6, 0.13 if _rolls % 4 == 0 else 0.0)


## a foot that slides: its furrow, and the sand it pushes up before it and out to both sides
func plough(a: Vector3, b: Vector3) -> void:
	var p := to_film(a)
	var q := to_film(b)
	if wet(q):
		if q.distance_to(_wet_at) > 0.5:
			_splash(q, 1.6)
		return
	var s := loose(b)
	land.trail(p, q, 0.15 * K, 0.040 * K * s, 0.022 * K * s)
	if spray and who:
		spray.plough(p, q, to_film(Vector3(who.velocity.x, 0.0, who.velocity.z)), s, get_physics_process_delta_time())


## (what is blown or cut into the sand here is seen from close by, in a low light: deeper than the game has it, and heaped up beside)
func carve(a: Vector3, b: Vector3, width: float, depth: float, berm: float, _side := 0.0) -> void:
	if wet(to_film(b)):
		if to_film(b).distance_to(_wet_at) > 0.7:
			_splash(to_film(b), 1.2)
		return
	var s := loose(b)
	land.trail(to_film(a), to_film(b), width * 0.85 * K, minf(depth * 1.9 + 0.012, 0.085) * K * s, minf(berm * 2.4 + 0.005, 0.04) * K * s)


func crater(at_: Vector3, radius := 0.4, depth := 1.0, rim := 0.7) -> void:
	if wet(to_film(at_)):
		_splash(to_film(at_), 1.0 + 1.6 * depth)
		return
	var s := loose(at_) * 0.05 * depth * K
	land.trough(to_film(at_), to_film(at_), radius * 1.6 * K, s, s * rim * 0.5)
	if spray:
		spray.ring(to_film(at_), radius * 0.6, 1.2 + 1.8 * depth, int(120.0 * depth) + 40, 0.10 + 0.10 * depth)


var _rolls := 0

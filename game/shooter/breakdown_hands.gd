class_name BreakdownHands
extends Node
## The scavenger's hands and eyes in the breakdown when nobody is at the keys:
## for films and tests. They fill the player's `ctl` and turn his camera, and
## can do nothing a player cannot.

var game: Breakdown
var hero: ShooterHero
var cam: ShooterCamera
var foe: Node3D
## Places he goes to while the wave is on: [from this much of the repair, where].
var stations := [[0.0, Vector3(5.6, 0, -17.4)], [0.30, Vector3(3.2, 0, -16.6)], [0.62, Vector3(6.6, 0, -18.6)]]
var steady := 1.0
var immortal := false
var shelter := Vector3(5.35, 0, -10.22)   # behind the hotel's planter: where he goes when four rifles come at him
var watch := Vector3(7.3, 0, -22.9)       # past the pickup's nose: from there he sees them come
var chase := Vector3(12.0, 0, -21.2)      # how far he runs after the pickup
var _place := "UpperChest"
var _look_t := 0.0
var _burst := 0.3
var _gap := 0.4
var _spin := Vector2.ZERO
var _err := Vector3.ZERO
var _t := 0.0
var _fled := 0                            # 1: he has rolled and runs, 2: he is behind it
var _up := 0.0
var _side := 1.0
var _way := PackedVector3Array()
var _way_t := 0.0
var _way_i := 0


func _ready() -> void:
	hero = game.main.hero
	cam = game.main.cam
	hero.autopilot = true
	process_physics_priority = -1          # (his hands before he moves)


func _physics_process(delta: float) -> void:
	_t += delta
	var c := hero.ctl
	for k in ["aim", "fire", "cover", "jump", "sprint", "reload", "walk", "drop", "strike"]:
		c[k] = false
	c["move"] = Vector2.ZERO
	c["roll"] = Vector2.ZERO
	if immortal:
		hero.health = maxf(hero.health, 70.0)
	if hero.dead:
		return
	_look_t -= delta
	if _look_t <= 0.0 or not Fighter._alive(foe):
		_look_t = 0.35
		var was := foe
		foe = _choose()
		if foe != was:
			_aim_anew(0.5)
	match game.phase:
		"wave", "mended":
			_hold(delta)
		"rush":
			_against(delta)
		"away", "over":
			_after(delta)
	if hero.ammo < 9 and hero._reload_t < 0.0 and (foe == null or foe.global_position.distance_to(hero.global_position) > 7.0):
		c["reload"] = true


func _choose() -> Node3D:
	var best: Node3D = null
	var bs := INF
	var look := Basis.from_euler(Vector3(cam.pitch, cam.yaw, 0)) * Vector3.FORWARD
	var all: Array[Node3D] = []
	for z in game.dead:
		if z.visible and not z.dead:
			all.append(z)
	if game.phase in ["rush", "away"]:
		for n in game.robbers:
			var r: Fighter = game.robbers[n]
			if not r.dead and r.visible:
				all.append(r)
	for n: Node3D in all:
		var d := n.global_position.distance_to(hero.global_position)
		if d > 46.0 or (d > 4.0 and not _line(_spot(n))):
			continue
		var s := d + look.angle_to((_spot(n) - cam.global_position).normalized()) * 6.0 - (3.5 if n == foe else 0.0) - (6.0 if n is Fighter else 0.0)
		if s < bs:
			bs = s
			best = n
	return best


func _spot(n: Node3D) -> Vector3:
	if n is Zombie:
		var z := n as Zombie
		return z.model.at_bone("Head" if z.crawling else _place if not z.model.gone.has(_place) else "UpperChest")
	return n.global_position + Vector3.UP * 1.2


func _line(p: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(hero.global_position + Vector3.UP * 1.55, p)
	q.collision_mask = 1
	return hero.get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _aim_anew(wide: float) -> void:
	var k := randi() % 12
	_place = ["UpperChest", "UpperChest", "UpperChest", "Head", "Head", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftUpperLeg", "RightLowerLeg", "Head"][k]
	var d := foe.global_position.distance_to(hero.global_position) if Fighter._alive(foe) else 10.0
	_err = Vector3(randf_range(-1, 1), randf_range(-0.4, 0.6), randf_range(-1, 1)) * wide / steady * clampf(d / 9.0, 0.12, 1.0)


## The camera onto a point, as a hand moves a mouse: a spring, never a snap.
func _look_at(p: Vector3, quick: float, delta: float) -> float:
	var from := cam.global_position
	var d := (p - from).normalized()
	var to := Vector2(atan2(-d.x, -d.z), asin(clampf(d.y, -0.9, 0.6)))
	var off := Vector2(angle_difference(cam.yaw, to.x), to.y - cam.pitch)
	_spin += (off * quick * quick - _spin * 2.0 * quick) * delta
	_spin = _spin.limit_length(4.2)
	cam.yaw = wrapf(cam.yaw + _spin.x * delta, -PI, PI)
	cam.pitch = clampf(cam.pitch + _spin.y * delta, -1.0, 0.7)
	return off.length()


func _stick(dir: Vector3) -> Vector2:
	var f := cam.flat_forward()
	return Vector2(dir.dot(f.cross(Vector3.UP)), dir.dot(f)).limit_length(1.0)


func _go(p: Vector3, delta: float) -> float:
	var left := Fighter._flat(p, hero.global_position)
	if left < 0.3:
		return left
	_way_t -= delta
	if _way.is_empty() or _way_t <= 0.0:
		_way_t = 0.5
		_way = WalkMap.way(hero.get_world_3d(), hero.global_position, p)
		_way_i = 1
	while _way_i < _way.size() - 1 and Fighter._flat(_way[_way_i], hero.global_position) < 0.55:
		_way_i += 1
	var to: Vector3 = _way[mini(_way_i, _way.size() - 1)] - hero.global_position
	to.y = 0.0
	hero.ctl["move"] = _stick(to.normalized())
	return left


## Aim, and a burst while the crosshair is on him.
func _shoot(delta: float) -> void:
	if foe == null:
		return
	var c := hero.ctl
	c["aim"] = true
	_err *= exp(-2.2 * delta)
	var p := _spot(foe) + _err
	var d := p.distance_to(hero.global_position)
	var err := _look_at(p, 9.5 if d > 5.0 else 13.0, delta)
	if _gap > 0.0:
		_gap -= delta
	elif hero.aim_w > 0.9 and (cam.aim_collider == foe or err < maxf(0.012, 0.16 / d)):
		c["fire"] = true
		_burst -= delta
		if _burst <= 0.0:
			_burst = randf_range(0.18, 0.42)
			_gap = randf_range(0.20, 0.42) * (0.45 if d < 5.0 else 1.0)          # (upon him there is no time to breathe)
			_aim_anew(0.12)


func _hold(delta: float) -> void:
	var at: Vector3 = stations[0][1]
	for s: Array in stations:
		if game.progress >= float(s[0]):
			at = s[1]
	var near := 99.0
	for z: Zombie in game.dead:
		if z.visible and not z.dead:
			near = minf(near, z.global_position.distance_to(hero.global_position))
	if near < 1.5 and hero._butt_cd <= 0.0 and hero.state == "MOVE":
		hero.ctl["strike"] = true                    # too near to shoot
	if near < 2.6 and foe:
		# straight back from him, or the crosshair never catches up with him
		var away := hero.global_position - foe.global_position
		away.y = 0.0
		var to := away.normalized().rotated(Vector3.UP, 0.25 * _side)
		if hero.test_move(hero.global_transform, to * 0.6 + Vector3.UP * 0.05):
			_side = -_side
			to = away.normalized().rotated(Vector3.UP, 1.3 * _side)
		hero.ctl["move"] = _stick(to)
	elif Fighter._flat(at, hero.global_position) > 0.6:
		_go(at, delta)
	elif foe:
		# not rooted to the spot: a step this way and that
		var k := sin(_t * 0.9)
		hero.ctl["move"] = Vector2(signf(k) * 0.55 if absf(k) > 0.75 else 0.0, 0.0)
	if foe:
		_shoot(delta)
	else:
		_look_at(hero.global_position + Vector3(20, 0.6, -3), 2.2, delta)


## Four men with rifles: he fires till they hit him, rolls out of their line,
## runs for the planter and fires over it.
func _against(delta: float) -> void:
	var c := hero.ctl
	var pickup := game.truck.global_position + Vector3.UP
	match _fled:
		0:
			if (hero._since_hurt < 0.3 or game._phase_t > 7.0) and hero.state == "MOVE":
				_fled = 1
				c["move"] = _stick((shelter - hero.global_position).slide(Vector3.UP).normalized())
				c["roll"] = c["move"]
			else:
				if _go(watch, delta) < 0.5:
					c["move"] = Vector2.ZERO
				if foe:
					_shoot(delta)
				else:
					_look_at(Vector3(-9.0, 1.2, -33.0), 3.0, delta)
		1:
			_look_at(pickup, 3.4, delta)
			if hero.state == "MOVE":
				var left := _go(shelter, delta)
				c["sprint"] = left > 1.2
				if left < 0.5:
					_fled = 2
					_up = 0.0
		2:
			_up += delta
			if hero.state == "MOVE":
				_look_at(pickup, 5.0, delta)
				c["move"] = _stick(Vector3.FORWARD) * 0.5
				c["cover"] = fmod(_up, 0.4) > 0.3
			elif foe and fmod(_up, 3.2) > 0.8:
				_shoot(delta)
			else:
				_look_at(_spot(foe) if foe else pickup, 4.0, delta)


## After it, firing.
func _after(delta: float) -> void:
	var car := game.truck.global_position + Vector3.UP * 1.1
	var d := car.distance_to(hero.global_position)
	_look_at(car, 6.0, delta)
	if hero.state == "COVER":
		hero.ctl["cover"] = fmod(_t, 0.2) > 0.1
		return
	# out of its way first
	var ahead := game.truck.to_local(hero.global_position)
	if ahead.x > 0.5 and ahead.x < 12.0 and absf(ahead.z) < 2.6:
		hero.ctl["move"] = _stick(game.truck.global_basis.z * (1.0 if ahead.z >= 0.0 else -1.0))
		hero.ctl["sprint"] = true
		return
	var t := game._phase_t if game.phase == "away" else 99.0
	var left := Fighter._flat(chase, hero.global_position)
	if t > 0.7 and t < 7.0 and left > 0.8:
		_go(chase, delta)
		hero.ctl["sprint"] = left > 1.5
	elif t < 6.6:
		hero.ctl["aim"] = true
		hero.ctl["fire"] = fmod(_t, 0.55) < 0.24 and hero.aim_w > 0.9
	elif t < 7.4:
		hero.ctl["aim"] = true

extends Node
## The camera (CameraRig), looked at with every picture while he runs, fights,
## rides over the dunes:
##   godot --headless --path . --fixed-fps 60 res://tests/camera_test.tscn
##  1 the player's hand comes first: what he turns is turned at once, and it
##    is left alone for a while
##  2 left alone it comes round behind him
##  3 in a fight both are in the picture, neither hides the other
##  4 a parry draws it closer and lets it go again
##  5 over the dunes it never goes into the sand and he never leaves the
##    picture: over a crest, down a face on the sword, in a jump
##  6 a wall between them: it goes in front of it
##  7 and in all of that never a jerk (owner: no camera shake)
##  8 a foe that is not a Jinn (the ink spider) is looked at just as well
##  9 through the lanes of the town: it does not go inside the walls
## 10 he falls and wakes at a well far away: a cut, not a flight over the desert
## 11 he looks up at the sky: the lens sinks and tips up; also when he is still
##    running as he is asked to

var passed := 0
var failed := 0
var rig: CameraRig
var player: Player
var watching := false
var seen := []                        ## one entry a picture: see _look()
var foe: Node3D
var ground: Object


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _ready() -> void:
	process_priority = 100              # after the camera
	Juice.enabled_hitstop = false
	var main := Node3D.new()                       # a bare floor
	add_child(main)
	var floor_ := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_.add_child(cs)
	main.add_child(floor_)
	player = Player.new()
	player.journey_mode = true
	player.species_id = "boy"
	main.add_child(player)
	rig = CameraRig.new()
	rig.follow = player
	main.add_child(rig)
	player.camera_rig = rig
	rig.wide = 16.0 / 9.0
	await _frames(20)
	await _the_hand()
	await _wakes_elsewhere()
	await _comes_round()
	await _the_sky()
	await _the_fight(main, 16.0 / 9.0)
	await _the_fight(main, 4.0 / 3.0)
	await _the_wall(main)
	await _the_spider(main)
	for j in get_tree().get_nodes_in_group("jinn"):
		j.queue_free()
	main.queue_free()
	await _frames(5)
	JourneySave.path = "user://camera_test.json"
	JourneySave.clear()
	var journey: Node3D = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(journey)
	await _frames(10)
	journey.get("director").enabled = false
	journey.get("day_night").paused = true
	player = journey.get("player")
	rig = journey.get("camera_rig")
	rig.wide = 16.0 / 9.0
	ground = journey.get("terrain")
	await _the_dunes()
	await _the_face(journey)
	await _the_fall(journey)
	await _the_sky_from_a_face()
	await _the_lanes()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------- helpers

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _tap(what: String, long := 3) -> void:
	GameInput.press(what)
	await _frames(long)
	GameInput.release(what)


func _process(delta: float) -> void:
	if watching and delta > 0.0:
		_look(delta)


## Where a point lies in the picture (-1 .. 1 both ways), and how deep.
func _in_picture(p: Vector3) -> Vector3:
	var c := rig.camera
	var q := c.global_transform.affine_inverse() * p
	var t := tan(deg_to_rad(c.fov) * 0.5)
	var deep := maxf(-q.z, 0.01)
	return Vector3(q.x / deep / t / rig.wide, q.y / deep / t, -q.z)


func _look(dt: float) -> void:
	var c := rig.camera.global_transform
	var at := player.get_global_transform_interpolated().origin
	var e := {"dt": dt, "look": -c.basis.z, "up": c.basis.y, "from": c.origin, "feet": _in_picture(at), "head": _in_picture(at + Vector3(0, 1.40, 0)), "mid": _in_picture(at + Vector3(0, 0.76, 0))}
	if foe and is_instance_valid(foe):
		e["foe"] = _in_picture(foe.get_global_transform_interpolated().origin + Vector3(0, 0.8, 0))
	if ground:
		e["over"] = c.origin.y - float(ground.height(c.origin.x, c.origin.z))
		# is his knee seen, or is there sand between it and the lens
		var knee := at + Vector3(0, 0.45, 0)
		var free := 9.0
		for i in range(1, 12):
			var p := knee.lerp(c.origin, i / 12.0)
			free = minf(free, p.y - float(ground.height(p.x, p.z)))
		e["knee"] = free
	seen.append(e)


func _watch() -> void:
	seen.clear()
	watching = true


## The worst change of its turning from one picture to the next (deg/s), the fastest turn.
func _jerk(skip := 0) -> Dictionary:
	var worst := 0.0
	var fast := 0.0
	var was := Vector3.ZERO
	for i in range(skip + 1, seen.size()):
		var a: Vector3 = seen[i - 1]["look"]
		var b: Vector3 = seen[i]["look"]
		var w := a.cross(b) / float(seen[i]["dt"])
		if i > skip + 1:
			worst = maxf(worst, rad_to_deg((w - was).length()))
		fast = maxf(fast, rad_to_deg(w.length()))
		was = w
	return {"worst": worst, "fast": fast}


func _range(what: String, axis: int, skip := 0) -> String:
	var v := []
	for i in range(skip, seen.size()):
		if seen[i].has(what):
			v.append((seen[i][what] as Vector3)[axis])
	v.sort()
	return "%s.%s %.2f..%.2f..%.2f" % [what, "xyz"[axis], v[int(v.size() * 0.03)], v[v.size() / 2], v[int(v.size() * 0.97)]] if not v.is_empty() else ""


func _share(f: Callable, skip := 0) -> float:
	var n := 0
	for i in range(skip, seen.size()):
		if f.call(seen[i]):
			n += 1
	return float(n) / maxf(seen.size() - skip, 1)


func _yaw() -> float:
	var z := rig.camera.global_transform.basis.z
	return atan2(z.x, z.z)


func _put(at: Vector3, way := 0.0) -> void:
	player.respawn()
	player.global_position = at
	player.velocity = Vector3.ZERO
	player.ground_vel = Vector3.ZERO
	player.rotation = Vector3(0, way, 0)
	player.reset_motion()
	player.reset_physics_interpolation()
	player.stamina = player.max_stamina
	player.hp = player.max_hp


# --------------------------------------------------------------------- tests

func _the_hand() -> void:
	_put(Vector3(0, 0.05, 0))
	rig.yaw = 0.0
	rig.jump_to_him()
	await _frames(30)
	GameInput.touch_move = Vector2(0, -1)
	await _frames(60)
	var was := _yaw()
	GameInput.add_look(Vector2(-100, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	var turned := wrapf(_yaw() - was, -PI, PI)
	_check("the hand turns it at once", absf(turned - 100.0 * CameraRig.TOUCH_SENS) < 0.05, "asked %.2f rad, got %.2f in the next picture" % [100.0 * CameraRig.TOUCH_SENS, turned])
	was = _yaw()
	await _frames(60)
	_check("and then it is left alone for a second", absf(wrapf(_yaw() - was, -PI, PI)) < 0.03, "%.3f rad" % wrapf(_yaw() - was, -PI, PI))
	GameInput.touch_move = Vector2.ZERO
	await _frames(20)


func _wakes_elsewhere() -> void:
	_put(Vector3(0, 0.05, 0))
	rig.jump_to_him()
	await _frames(30)
	player.spawn_point = Vector3(300, 0.05, -200)
	player.respawn()
	await get_tree().physics_frame
	await get_tree().process_frame
	await get_tree().process_frame
	var off := rig.camera.global_position.distance_to(player.global_position)
	var at := _in_picture(player.global_position + Vector3(0, 0.76, 0))
	_check("he wakes far away: the picture is with him at once", off < 6.0 and absf(at.x) < 0.5 and absf(at.y) < 0.5 and at.z > 0.0, "%.1f m from him, at %.2f, %.2f in the picture" % [off, at.x, at.y])
	player.spawn_point = Vector3.ZERO


func _comes_round() -> void:
	_put(Vector3(0, 0.05, 6))
	rig.yaw = 0.0
	rig.jump_to_him()
	await _frames(100)
	_watch()
	# he runs to the right of the picture, whatever the picture shows
	for i in 210:
		var way := Vector3(1, 0, 0)
		var y := rig.yaw
		GameInput.touch_move = Vector2(way.dot(Vector3(cos(y), 0, -sin(y))), -way.dot(Vector3(-sin(y), 0, -cos(y))))
		await _frames(1)
	var off := absf(wrapf(_yaw() - Combat.yaw_for(Vector3(1, 0, 0)), -PI, PI))
	watching = false
	GameInput.touch_move = Vector2.ZERO
	var j := _jerk()
	_check("left alone it comes round behind him", off < 0.45, "%.0f degrees off after 3.5 s" % rad_to_deg(off))
	_check("without a jerk", j.worst < 12.0, "turns at most %.0f deg/s, changes by %.1f deg/s from one picture to the next" % [j.fast, j.worst])
	_check("and he stays in the picture from head to foot", _share(func(e: Dictionary) -> bool: return absf(e.mid.x) < 0.8 and e.head.y < 1.0 and e.feet.y > -1.0) > 0.99, "%s %s %s" % [_range("mid", 0), _range("feet", 1), _range("head", 1)])
	await _frames(30)


func _the_fight(main: Node3D, form: float) -> void:
	rig.wide = form
	_put(Vector3(0, 0.05, 0))
	rig.yaw = 0.0
	rig.jump_to_him()
	var j := Jinn.new()
	j.ai_enabled = false
	j.position = Vector3(0, 0, -3.0)
	main.add_child(j)
	foe = j
	await _frames(10)
	_watch()
	player._set_lock(j)
	var a := PI
	for i in 780:                                     # it goes round him, now this way, now that, near and far, once with a leap
		a += (0.9 if i < 300 else -1.2) / 60.0
		if i == 520:
			a += 1.1
		var far := 2.9 + 0.8 * sin(i / 60.0)
		var to := player.global_position + Vector3(sin(a), 0, cos(a)) * far
		j.global_position = j.global_position.lerp(to, 0.2)
		j.look_at(player.global_position + Vector3(0, j.global_position.y - player.global_position.y, 0))
		if i in [200, 430, 640]:
			GameInput.touch_move = Vector2(1, 0.2)
			GameInput.press("dodge")
		if i in [206, 436, 646]:
			GameInput.release("dodge")
			GameInput.touch_move = Vector2.ZERO
		if i in [330, 372, 700]:
			player.stamina = player.max_stamina
			GameInput.press("attack")
		if i in [334, 376, 704]:
			GameInput.release("attack")
		if i % 90 == 0:
			rig.shake(1.0)
		await _frames(1)
	watching = false
	var both := _share(func(e: Dictionary) -> bool: return absf(e.foe.x) < 1.0 and absf(e.foe.y) < 1.0 and e.foe.z > 0.3 and absf(e.mid.x) < 0.95 and e.feet.y > -1.05, 60)
	var apart := _share(func(e: Dictionary) -> bool: return absf(e.foe.x - e.mid.x) > 0.10, 60)
	var jk := _jerk()
	_check("in a fight both are in the picture (%.2f to 1)" % form, both > 0.97, "%.1f%% of the pictures" % (100.0 * both))
	print("   ", _range("foe", 0, 60), " ", _range("foe", 1, 60), " ", _range("foe", 2, 60), " ", _range("mid", 0, 60), " ", _range("feet", 1, 60), " ", _range("head", 1, 60))
	_check("and neither hides the other", apart > 0.93, "%.1f%%" % (100.0 * apart))
	_check("it never turns faster than an eye likes to follow", jk.fast < rad_to_deg(CameraRig.ROUND) * 1.12, "%.0f deg/s" % jk.fast)
	_check("no jerk and no shake: roll, blows, a leap of the foe, shake(1.0)", jk.worst < 14.0, "changes by at most %.1f deg/s from one picture to the next" % jk.worst)
	# a parry (once the camera has come to rest: it made room for the head of a foe that stood before him)
	await _frames(110)
	var d0 := (rig.camera.global_position - rig.focus).length()
	rig._on_word("PARRY!", Color.WHITE)
	var near := d0
	for i in 60:
		await _frames(1)
		near = minf(near, (rig.camera.global_position - rig.focus).length())
	await _frames(150)
	var d1 := (rig.camera.global_position - rig.focus).length()
	_check("a parry draws it closer, and it lets go again", near < d0 * 0.88 and absf(d1 - d0) < d0 * 0.08, "%.2f m, %.2f, %.2f" % [d0, near, d1])
	player._set_lock(null)
	rig.wide = 16.0 / 9.0
	foe = null
	j.remove_from_group("jinn")
	j.queue_free()
	await _frames(5)


func _the_wall(main: Node3D) -> void:
	_put(Vector3(0, 0.05, 0))
	rig.yaw = 0.0
	rig.jump_to_him()
	await _frames(90)
	var free := (rig.camera.global_position - rig.focus).length()
	var w := StaticBody3D.new()
	w.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(12, 5, 0.4)
	cs.shape = b
	w.add_child(cs)
	main.add_child(w)
	w.global_position = Vector3(0, 2.0, 1.6)
	await _frames(30)
	var z := rig.camera.global_position.z
	_check("a wall behind him: it stands in front of it", z < 1.4 and free > 2.0, "%.2f m from him (free %.2f m), the wall's face at 1.40" % [z, free])
	w.queue_free()
	await _frames(5)


## The ink spider is low, wide and not of the class Jinn.
func _the_spider(main: Node3D) -> void:
	_put(Vector3(0, 0.05, 0))
	rig.yaw = 0.0
	rig.jump_to_him()
	var c := InkCrawler.new()
	c.position = Vector3(0, 0.3, -3.2)
	main.add_child(c)
	c.set_physics_process(false)                       # (it only stands there)
	foe = c
	await _frames(10)
	_watch()
	player._set_lock(c)
	for i in 240:
		if i in [60, 150]:
			player.stamina = player.max_stamina
			GameInput.press("attack")
		if i in [64, 154]:
			GameInput.release("attack")
		player.hp = player.max_hp
		await _frames(1)
	watching = false
	var both := _share(func(e: Dictionary) -> bool: return absf(e.foe.x) < 1.0 and absf(e.foe.y) < 1.0 and e.foe.z > 0.3 and absf(e.mid.x) < 0.95 and e.feet.y > -1.05, 60)
	var jk := _jerk()
	_check("the ink spider: both are in the picture", both > 0.97 and seen.size() > 200, "%.1f%% of %d pictures" % [100.0 * both, seen.size()])
	_check("without a jerk", jk.worst < 14.0, "changes by at most %.1f deg/s from one picture to the next" % jk.worst)
	player._set_lock(null)
	foe = null
	c.remove_from_group("jinn")
	c.queue_free()
	await _frames(5)


## He runs through the lanes of the town, four ways from three places.
func _the_lanes() -> void:
	var pictures := 0
	var inside := 0
	var near := 9.0
	var q := PhysicsPointQueryParameters3D.new()
	q.collision_mask = Combat.LAYER_WORLD
	for c: Vector2 in [Vector2(160, 370), Vector2(150, 360), Vector2(170, 380)]:
		for a in 4:
			var way := Vector3(cos(a * PI / 2 + 0.4), 0, sin(a * PI / 2 + 0.4))
			_put(Vector3(c.x, float(ground.height(c.x, c.y)) + 0.4, c.y))
			rig.yaw = Combat.yaw_for(way)
			rig.jump_to_him()
			await _frames(30)
			for i in 240:
				_stick(way.rotated(Vector3.UP, 0.9 * sin(i / 40.0)))
				await _frames(1)
				q.position = rig.camera.global_position
				pictures += 1
				inside += 0 if rig.get_world_3d().direct_space_state.intersect_point(q, 1).is_empty() else 1
				near = minf(near, (rig.camera.global_position - player.global_position).length())
	GameInput.touch_move = Vector2.ZERO
	_check("through the lanes of the town it does not go inside the walls", inside <= pictures / 500, "%d of %d pictures" % [inside, pictures])
	_check("nor into him", near > 0.45, "nearest %.2f m" % near)


## The steepest face of at least 20 degrees near there: [its brow, the way down].
func _brow(near: Vector2, r: float) -> Array:
	var best := []
	var most := 0.0
	var a := -r
	while a < r:
		var c := -r
		while c < r:
			var x := near.x + a
			var z := near.y + c
			var n: Vector3 = ground.normal_at(x, z)
			var down := Vector3(n.x, 0, n.z)
			var steep := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
			if steep > 20.0 and steep < 34.0:
				down = down.normalized()
				var drop: float = ground.height(x, z) - ground.height(x + down.x * 22.0, z + down.z * 22.0)
				if drop > most:
					most = drop
					best = [Vector3(x, ground.height(x, z), z), down, drop]
			c += 3.0
		a += 3.0
	return best


func _stick(way: Vector3) -> void:
	var y := rig.yaw
	GameInput.touch_move = Vector2(way.dot(Vector3(cos(y), 0, -sin(y))), -way.dot(Vector3(-sin(y), 0, -cos(y))))


func _the_dunes() -> void:
	var b := _brow(Vector2(-60, 400), 90.0)
	var down: Vector3 = b[1]
	# he runs up to the brow from the other side, over it, and rides down on his sword
	var at: Vector3 = b[0] - down * 20.0
	at.y = ground.height(at.x, at.z) + 0.2
	_put(at, Combat.yaw_for(down))
	rig.yaw = Combat.yaw_for(down)
	rig.jump_to_him()
	await _frames(20)
	_watch()
	var mounted := false
	var jumped := false
	for i in 600:
		_stick(down if i < 330 else down.rotated(Vector3.UP, 0.7 * sin((i - 330) / 45.0)))
		if not mounted and (player.global_position - b[0]).dot(down) > 1.0:
			mounted = true
			GameInput.press("special")
			await _frames(3)
			GameInput.release("special")
		if mounted and not jumped and i > 420:
			jumped = true
			GameInput.press("jump")
			await _frames(12)
			GameInput.release("jump")
		await _frames(1)
	watching = false
	GameInput.touch_move = Vector2.ZERO
	var least := 99.0
	var rode := 0
	for e: Dictionary in seen:
		least = minf(least, e.over)
	var jk := _jerk()
	_check("over a crest and down a face it stays over the sand", least > 0.15, "lowest %.2f m over it; the face falls %.0f m" % [least, b[2]])
	_check("he is seen down to the knee", _share(func(e: Dictionary) -> bool: return e.knee > -0.05) > 0.98, "%.1f%%" % (100.0 * _share(func(e: Dictionary) -> bool: return e.knee > -0.05)))
	_check("he never leaves the picture", _share(func(e: Dictionary) -> bool: return absf(e.mid.x) < 0.8 and e.head.y < 1.0 and e.feet.y > -1.05) > 0.98, "%.1f%%" % (100.0 * _share(func(e: Dictionary) -> bool: return absf(e.mid.x) < 0.8 and e.head.y < 1.0 and e.feet.y > -1.05)))
	_check("and it never jerks", jk.worst < 14.0, "turns at most %.0f deg/s, changes by %.1f deg/s from one picture to the next" % [jk.fast, jk.worst])
	_check("(he did ride)", mounted and jumped, "")


## On foot down the face of a dune, with a jump, and a fight there with one who
## stands above him: his feet stay in the picture, and the lens isn't thrown
## down the slope with him.
func _the_face(journey: Node3D) -> void:
	var b := _brow(Vector2(-60, 400), 90.0)
	var down: Vector3 = b[1]
	var at: Vector3 = b[0] + down * 2.0
	at.y = ground.height(at.x, at.z) + 0.2
	_put(at, Combat.yaw_for(down))
	rig.yaw = Combat.yaw_for(down)
	rig.jump_to_him()
	await _frames(20)
	_watch()
	for i in 170:
		_stick(down)
		if i == 60:
			GameInput.press("jump")
		elif i == 72:
			GameInput.release("jump")
		await _frames(1)
	watching = false
	GameInput.touch_move = Vector2.ZERO
	var hard := 0.0
	for i in range(2, seen.size()):
		var a: float = (seen[i - 1].from.y - seen[i - 2].from.y) / seen[i - 1].dt
		var c: float = (seen[i].from.y - seen[i - 1].from.y) / seen[i].dt
		hard = maxf(hard, absf(c - a) / seen[i].dt)
	_check("a jump down the face of a dune does not throw the lens", hard < 80.0, "its speed up and down changes by at most %.0f m/s in a second" % hard)
	var whole := func(e: Dictionary) -> bool: return e.head.y < 1.0 and e.feet.y > -1.0
	_check("... and he is in the picture from head to foot", _share(whole) > 0.99, "%.1f%%, %s %s" % [100.0 * _share(whole), _range("head", 1), _range("feet", 1)])
	await _frames(60)
	var j := Jinn.new()
	j.ai_enabled = false
	journey.add_child(j)
	foe = j
	j.global_position = player.global_position - down * 2.6
	await _frames(5)
	player._set_lock(j)
	_watch()
	for i in 420:
		var to := player.global_position - down * 2.6
		to.y = ground.height(to.x, to.z)
		j.global_position = j.global_position.lerp(to, 0.06)
		if i in [70, 210, 330]:
			var y := rig.camera.global_rotation.y
			GameInput.touch_move = Vector2(down.dot(Vector3(cos(y), 0, -sin(y))), -down.dot(Vector3(-sin(y), 0, -cos(y))))
			player.stamina = player.max_stamina
			GameInput.press("dodge")
		elif i in [76, 216, 336]:
			GameInput.release("dodge")
			GameInput.touch_move = Vector2.ZERO
		elif i in [10, 40, 150, 185, 290]:
			player.stamina = player.max_stamina
			GameInput.press("attack")
		elif i in [14, 44, 154, 189, 294]:
			GameInput.release("attack")
		await _frames(1)
	watching = false
	_check("a fight on it, the foe above him, rolls downhill: his feet stay in the picture", _share(whole) > 0.98, "%.1f%%, %s" % [100.0 * _share(whole), _range("feet", 1)])
	var jk := _jerk()
	_check("without a jerk", jk.worst < 14.0, "%.1f deg/s from one picture to the next" % jk.worst)
	var least := 99.0
	for e: Dictionary in seen:
		least = minf(least, e.over)
	_check("and the lens stays over the sand", least > 0.12, "lowest %.2f m" % least)
	player._set_lock(null)
	foe = null
	j.queue_free()
	await _frames(5)


## He fells one: the picture stays with the two until it lies there, and leans in
## a little (it went to him alone in the moment of the blow).
func _the_fall(journey: Node3D) -> void:
	for locked: bool in [true, false]:
		var at := Vector3(23, 0, 319)
		at.y = ground.height(at.x, at.z) + 0.1
		_put(at, 0.0)
		player.stamina = player.max_stamina
		rig.yaw = 0.0
		rig.jump_to_him()
		var j := Jinn.new()
		j.ai_enabled = false
		j.max_hp = 5.0
		journey.add_child(j)
		j.global_position = Vector3(at.x, ground.height(at.x, at.z - 1.7), at.z - 1.7)
		j.rotation.y = PI
		foe = j
		if locked:
			player._set_lock(j)
		player.last_combat_time = player.now
		await _frames(110)
		var d0 := (rig.camera.global_position - rig.focus).length()
		_watch()
		_tap("attack")
		var near := d0
		var fell := -1
		for i in 150:
			await _frames(1)
			if not is_instance_valid(j) or j.is_queued_for_deletion():
				break
			if j.is_dead():
				fell = i if fell < 0 else fell
				near = minf(near, (rig.camera.global_position - rig.focus).length())
		watching = false
		var both := _share(func(e: Dictionary) -> bool: return not e.has("foe") or absf(e.foe.x) < 0.97 and absf(e.foe.y) < 1.0 and e.foe.z > 0.3 and absf(e.mid.x) < 0.95 and e.feet.y > -1.05)
		var jk := _jerk()
		_check("he fells one%s: both stay in the picture until it is gone" % (" he is locked on to" if locked else ""), fell > 0 and both > 0.99, "falls after %d ticks, %.1f%% of %d pictures" % [fell, 100.0 * both, seen.size()])
		_check("... it leans in a little, without a jerk", near < d0 * 0.96 and near > d0 * 0.75 and jk.worst < 14.0, "%.2f m, then %.2f; %.1f deg/s from one picture to the next" % [d0, near, jk.worst])
		player._set_lock(null)
		foe = null
		if is_instance_valid(j):
			j.queue_free()
		await _frames(30)


## asked to look up while he still runs: he stops, and the lens tips up; as soon as he goes on it comes down again
func _the_sky() -> void:
	GameInput.touch_move = Vector2(0, -1)
	await _frames(90)
	var level := rad_to_deg(rig.camera.global_rotation.x)
	rig.look_up(rig.yaw, 4.0)
	await _frames(12)
	GameInput.touch_move = Vector2.ZERO
	await _frames(100)
	var up := rad_to_deg(rig.camera.global_rotation.x)
	_check("asked for at a run: he stops and the lens looks up", up > level + 12.0 and rig.shot == CameraRig.Shot.SKY, "from %.0f to %.0f degrees" % [level, up])
	GameInput.touch_move = Vector2(0, -1)
	await _frames(120)
	var on := rad_to_deg(rig.camera.global_rotation.x)
	GameInput.touch_move = Vector2.ZERO
	_check("he goes on: it looks ahead again", absf(on - level) < 4.0, "%.0f degrees" % on)
	await _frames(30)


## on the face of a dune the sand rises behind him: the lens comes close, over his shoulder, and sees the sky all the same
func _the_sky_from_a_face() -> void:
	var b := _brow(Vector2(-60, 400), 90.0)
	var down: Vector3 = b[1]
	var at: Vector3 = b[0] + down * 5.0
	at.y = ground.height(at.x, at.z) + 0.2
	_put(at, Combat.yaw_for(down))
	rig.yaw = Combat.yaw_for(down)
	rig.jump_to_him()
	await _frames(60)
	_watch()
	rig.look_up(rig.yaw, 4.0)
	await _frames(150)
	watching = false
	var least := 99.0
	for e: Dictionary in seen:
		least = minf(least, e.over)
	var top := rad_to_deg(rig.camera.global_rotation.x) + rig.camera.fov * 0.5
	var head: Vector3 = seen[-1].head
	var jk := _jerk()
	_check("on the face of a dune too: the sky is in the picture, and his head", top > 14.0 and head.y > -0.9 and head.y < 0.4 and absf(head.x) < 0.7, "it sees %.0f degrees up; his head at %.2f" % [top, head.y])
	_check("... and the lens stays over the sand, without a jerk", least > 0.12 and jk.worst < 14.0, "lowest %.2f m; %.1f deg/s from one picture to the next" % [least, jk.worst])

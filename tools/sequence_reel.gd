extends Node
## One continuous take, no cuts (Movie Maker): run, roll, shoot, take cover,
## leave it, climb the 3 m wall all the way up and stand on top.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/seq.avi res://tools/sequence_reel.tscn
var s: Node
var h: ShooterHero


func _ready() -> void:
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	await _run()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _secs(t: float) -> void:
	await _frames(int(t * Engine.physics_ticks_per_second))


func _press(k: String) -> void:
	h.ctl[k] = true
	await _frames(2)
	h.ctl[k] = false
	await _frames(1)


func _wait(cond: Callable, max_s := 8.0) -> void:
	var n := int(max_s * Engine.physics_ticks_per_second)
	for i in n:
		if cond.call():
			return
		await _frames(1)


## A cut: the hero put at (dx, dz) facing yaw, the camera a quarter turn round.
func _shot(dx: float, dz: float, yaw: float, cam_turn := 0.55) -> void:
	var c: Vector3 = s.ksar_center
	h.climbing.let_go()
	h.climbing.no_grab_until = 0
	h.state = "MOVE"
	h.velocity = Vector3.ZERO
	h.ctl["move"] = Vector2.ZERO
	h.global_position = s._ground(Vector3(c.x + dx, 0, c.z + dz)) + Vector3.UP * 0.05
	h.rotation.y = yaw
	h._face_yaw = yaw
	s.cam.target = h.model
	s.cam.yaw = yaw + cam_turn
	s.cam.pitch = -0.05
	await _frames(6)


func _dist_to_wall(face_z: float) -> float:
	return absf(h.global_position.z - (s.ksar_center as Vector3).z - face_z)


func _run() -> void:
	var w: Array = s.CLIMB_WALL
	var face_z: float = w[1] - w[4] * 0.5
	await _shot(w[0] - 1.5, face_z - 15.0, PI, 0.0)
	await _secs(0.6)
	# run
	h.ctl["move"] = Vector2(0, 1)
	await _secs(1.2)
	# roll on the run
	h.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	await _wait(func(): return h.state == "MOVE")
	await _secs(0.5)
	# stop, aim, shoot
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.3)
	h.ctl["aim"] = true
	await _secs(0.6)
	h.ctl["fire"] = true
	await _secs(0.9)
	h.ctl["fire"] = false
	await _secs(0.3)
	h.ctl["aim"] = false
	# run to the wall and take cover
	h.ctl["move"] = Vector2(0, 1)
	await _wait(func(): return _dist_to_wall(face_z) < 0.8, 8.0)
	print("SEQ at wall dist ", _dist_to_wall(face_z), " pos ", h.global_position, " ksar ", s.ksar_center, " face_z ", face_z, " vel ", h.velocity)
	await _press("cover")
	await _wait(func(): return h.state == "COVER", 3.0)
	print("SEQ cover? ", h.state)
	h.ctl["move"] = Vector2.ZERO
	await _secs(1.2)
	h.ctl["move"] = Vector2(1, 0)       # slide along the wall in cover
	await _secs(0.7)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.5)
	await _press("cover")
	await _wait(func(): return h.state == "MOVE", 3.0)
	# back off for a run-up, then up the wall
	h.ctl["move"] = Vector2(0, -1)
	await _wait(func(): return _dist_to_wall(face_z) > 3.1, 4.0)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.3)
	h.ctl["move"] = Vector2(0, 1)
	await _wait(func(): return _dist_to_wall(face_z) < 0.6, 4.0)
	h.ctl["move"] = Vector2.ZERO
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG")
	print("SEQ hang? ", h.climbing.state, " ", h.climbing.last)
	await _secs(0.9)
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _wait(func(): return h.state == "MOVE")
	h.ctl["move"] = Vector2.ZERO
	await _secs(1.5)
	print("SEQ done ", h.state, " ", h.global_position, " wall top ", s.climb_wall_top, " last ", h.climbing.last)

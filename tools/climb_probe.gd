extends Node
## Stills of AGLS climbing, traversal and rolls in the arena (art checks;
## needs a display):
##   godot --path . --resolution 1280x720 res://tools/climb_probe.tscn
var s: Node
var h: ShooterHero


func _ready() -> void:
	get_tree().create_timer(900.0).timeout.connect(get_tree().quit)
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


func _snap(n: String) -> void:
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("/tmp/c_%s.jpg" % n, 0.88)
	print("snap ", n, " ", h.state, " ", h.climbing.state, " ", h.climbing.last, " ", h.global_position)


func _side(off: Vector3, look_up := 1.2) -> void:
	s.cam.target = null
	s.cam.global_position = h.global_position + off
	s.cam.look_at(h.global_position + Vector3.UP * look_up)


func _follow() -> void:
	s.cam.target = h.model


func _press(k: String) -> void:
	# two physics frames: resumed from a screenshot (idle time), one frame
	# would end before the hero's _physics_process reads it
	h.ctl[k] = true
	await _frames(2)
	h.ctl[k] = false
	await _frames(1)


func _at(dx: float, dz: float, yaw: float) -> void:
	var c: Vector3 = s.ksar_center
	h.climbing.let_go()
	h.climbing.no_grab_until = 0
	h.state = "MOVE"
	h.velocity = Vector3.ZERO
	h.global_position = s._ground(Vector3(c.x + dx, 0, c.z + dz)) + Vector3.UP * 0.05
	h.rotation.y = yaw
	h._face_yaw = yaw
	s.cam.yaw = yaw
	await _frames(20)


## The face of whatever stands south of (dx, dz_from): a level ray at chest
## height; the hero is put `gap` in front of it, facing it.
func _before_face(dx: float, dz_from: float, gap: float) -> bool:
	var c: Vector3 = s.ksar_center
	var p: Vector3 = s._ground(Vector3(c.x + dx, 0, c.z + dz_from)) + Vector3.UP * 1.0
	var q := PhysicsRayQueryParameters3D.create(p, p + Vector3(0, 0, 8.0))
	q.exclude = [h.get_rid()]
	var hit := h.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		print("no face at dx ", dx)
		return false
	var fz: float = (hit["position"] as Vector3).z
	print("face at dx ", dx, " z ", fz - c.z, " normal ", hit["normal"])
	await _at(dx, fz - c.z - gap, PI)
	return true


func _wait(cond: Callable, max_frames: int) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await _frames(1)
	print("timed out waiting")
	return false


func _run() -> void:
	var w: Array = s.CLIMB_WALL
	var t: Array = s.CLIMB_TOWER
	# 1) the 3 m wall: grab, hang, shimmy, corner, climb up
	await _at(w[0] - 1.0, w[1] - w[4] * 0.5 - 0.65, PI)
	await _press("jump")
	await _frames(20)
	_side(Vector3(2.6, 0.4, -2.0), 1.7)
	await _snap("1_grab")
	await _wait(func(): return h.climbing.state == "HANG", 200)
	await _frames(20)
	_side(Vector3(2.2, 0.3, -1.6), 2.0)
	await _snap("2_hang_side")
	_side(Vector3(0.3, 0.4, -3.0), 2.0)
	await _snap("3_hang_back")
	h.ctl["move"] = Vector2(1, 0)
	await _frames(30)
	_side(Vector3(-0.6, 0.6, -3.0), 2.0)
	await _snap("4_shimmy")
	await _wait(func(): return h.climbing.last.begins_with("CMC_Climb_Corner"), 400)
	await _frames(30)
	_side(Vector3(-1.2, 0.6, -3.0), 2.0)
	await _snap("5_corner")
	await _wait(func(): return h.climbing.state == "HANG", 200)
	h.ctl["move"] = Vector2.ZERO
	await _frames(6)
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _frames(40)
	_side(Vector3(-2.4, 0.9, 2.0), 2.4)
	await _snap("6_climb_up")
	await _wait(func(): return h.state == "MOVE", 300)
	h.ctl["move"] = Vector2.ZERO
	await _frames(10)
	_side(Vector3(-3.0, 1.0, -2.0), 1.0)
	await _snap("7_on_top")
	# 2) the tower: the ledge at 2.6 m, then up to the top
	await _at(t[0], t[1] - t[2] * 0.5 - 0.24 - 0.65, PI)
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG", 200)
	await _frames(10)
	_side(Vector3(2.6, 0.2, -2.6), 1.8)
	await _snap("8_tower_ledge")
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _frames(28)
	_side(Vector3(2.8, 0.8, -2.8), 2.3)
	await _snap("9_jump_up")
	await _wait(func(): return h.climbing.state == "HANG", 200)
	await _frames(6)
	_side(Vector3(2.6, 0.6, -2.6), 2.2)
	await _snap("10_tower_top_hang")
	h.ctl["move"] = Vector2.ZERO
	# 3) a mantle onto a camp wall
	await _before_face(-2, -38.0, 0.9)
	_follow()
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _frames(30)
	_side(Vector3(3.0, 0.6, 0.4), 1.0)
	await _snap("11_mantle")
	await _wait(func(): return h.state == "MOVE", 300)
	h.ctl["move"] = Vector2.ZERO
	# 4) a roll on the open sand
	await _at(-6, -46, PI)
	_follow()
	h.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	await _frames(16)
	_side(Vector3(3.0, 0.5, 0.5), 0.7)
	await _snap("12_roll")

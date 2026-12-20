extends Node
## A reel of AGLS climbing, traversal and rolls in the arena (Movie Maker):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/climb.avi res://tools/climb_reel.tscn
var s: Node
var h: ShooterHero
var _log_face := INF
var _log_t := 0.0


## user arg "log": per frame, the body against the tower's face (z) while
## climbing it (penetration < 0)
func _physics_process(dt: float) -> void:
	if _log_face == INF or not OS.get_cmdline_user_args().has("log"):
		return
	_log_t += dt
	var sk := h.model.skel
	var worst := INF
	var wb := ""
	for n in ["Hips", "Chest", "Head", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]:
		var p := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		var gap := _log_face - p.z
		if gap < worst:
			worst = gap
			wb = n
	print("FACE t %.2f %s %s %s capsule gap %.2f  model gap %.2f  worst bone %s %.2f  modelpos %s" % [_log_t, h.state, h.climbing.state, h.climbing.last,
		_log_face - h.global_position.z, _log_face - h.model.global_position.z, wb, worst, h.model.position])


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


## Run along the hero's facing (the camera sits at an angle, and the move
## input is camera-relative) until the wall ahead is within `stop` m.
func _run_to_wall(stop: float, max_s := 4.0, speed := 1.0) -> void:
	var fwd := -h.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var n := int(max_s * Engine.physics_ticks_per_second)
	for i in n:
		var cb: Basis = s.cam.global_transform.basis
		var cf := -cb.z
		cf.y = 0.0
		cf = cf.normalized()
		var cr := cf.cross(Vector3.UP)
		h.ctl["move"] = Vector2(fwd.dot(cr), fwd.dot(cf)).normalized() * speed
		var from := h.global_position + Vector3.UP * 1.2
		var q := PhysicsRayQueryParameters3D.create(from, from + fwd * 6.0)
		q.exclude = [h.get_rid()]
		var hit := h.get_world_3d().direct_space_state.intersect_ray(q)
		if not hit.is_empty() and (hit["position"] - from).length() < stop:
			return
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
	# user arg "behind": the camera nearly behind (as AGLS's footage films it)
	s.cam.yaw = yaw + (0.2 if OS.get_cmdline_user_args().has("behind") else cam_turn)
	s.cam.pitch = -0.05
	await _frames(6)


func _run() -> void:
	if OS.get_cmdline_user_args().has("only=wall"):
		await _ledge_wall()
		return
	if OS.get_cmdline_user_args().has("only=mantle"):
		await _mantle_shot()
		return
	var w: Array = s.CLIMB_WALL
	var t: Array = s.CLIMB_TOWER
	var face_z: float = w[1] - w[4] * 0.5
	# 1) run at the 3 m wall, grab, shimmy round its corner, climb up
	await _shot(w[0] - 1.0, face_z - 3.2, PI)
	await _run_to_wall(0.7)
	h.ctl["move"] = Vector2.ZERO
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG")
	await _secs(0.8)
	h.ctl["move"] = Vector2(1, 0)
	await _wait(func(): return h.climbing.last.begins_with("CMC_Climb_Corner"), 10.0)
	await _wait(func(): return h.climbing.state == "HANG")
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.6)
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _wait(func(): return h.state == "MOVE")
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.8)
	# 2) the tower: its stone ledge, a jump up to the top, over onto it
	await _shot(t[0] - 0.4, t[1] - t[2] * 0.5 - 3.0, PI, 0.6)
	_log_face = s.ksar_center.z + t[1] - t[2] * 0.5
	await _run_to_wall(0.7)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.15)
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG")
	await _secs(0.6)
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG" and h.climbing.last.contains("_U"))
	await _secs(0.5)
	await _press("jump")
	await _wait(func(): return h.state == "MOVE")
	print("WALL top %s %s y %.2f" % [h.state, h.climbing.last, h.global_position.y - s.ledge_wall_base])
	h.ctl["move"] = Vector2.ZERO
	await _secs(1.0)
	if OS.get_cmdline_user_args().has("only=climb"):   # the climbing shots only
		return
	# 3) a mantle onto a camp wall on the run
	await _shot(-2, -38.6, PI, 0.9)
	await _run_to_wall(1.3)
	await _press("jump")
	await _wait(func(): return h.state == "MOVE")
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.7)
	# 4) rolls: forward, then a side roll with the rifle up
	await _shot(-6, -48, PI, 1.2)
	h.ctl["move"] = Vector2(0, 1)
	await _secs(0.6)
	h.ctl["move"] = Vector2.ZERO
	h.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	await _wait(func(): return h.state == "MOVE")
	await _secs(0.4)
	s.cam.yaw = h.rotation.y + 0.25
	h.ctl["aim"] = true
	await _secs(0.6)
	h.ctl["roll"] = Vector2(1, 0)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	await _wait(func(): return h.state == "MOVE")
	await _secs(0.5)
	h.ctl["fire"] = true
	await _secs(0.5)
	h.ctl["fire"] = false
	h.ctl["aim"] = false
	await _secs(0.4)


## user arg "only=mantle": the climb over the top of the 3 m wall (AGLS's
## CheckAndTryStartMantle -> MantleStart), W held through it and on as the
## AGLS video does; the camera behind him (as the video), or "side".
func _mantle_shot() -> void:
	var w: Array = s.CLIMB_WALL
	var face_z: float = w[1] - w[4] * 0.5
	await _shot(w[0] - 1.0, face_z - 1.6, PI)
	var side := OS.get_cmdline_user_args().has("side")
	s.cam.yaw = PI + (1.35 if side else 0.15)
	s.cam.pitch = -0.12 if side else -0.2
	await _run_to_wall(0.7, 3.0, 0.5)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.2)
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG")
	await _secs(1.0)
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	var t0 := Time.get_ticks_msec()
	await _wait(func(): return h.state == "MOVE")
	print("MANTLE done %s after %.2f s, y %.2f" % [h.climbing.last, (Time.get_ticks_msec() - t0) / 1000.0, h.global_position.y])
	await _secs(1.0)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.6)


## user arg "only=wall": the copy of AGLS's demo climbing wall, filmed as the
## AGLS v1.7 video films it (behind him, above, looking down at the wall):
## walk up, grab the first hold, climb hold to hold up the wall with one
## move across, and over the top.
func _ledge_wall() -> void:
	var w: Array = s.LEDGE_WALL
	var face_z: float = w[1] + w[4] * 0.5
	# (as the AGLS video: he walks up to the wall, stops and jumps for the
	# first hold; the camera close behind and above)
	await _shot(w[0] - 0.6, face_z + 3.0, 0.0)
	s.cam.yaw = 0.0
	s.cam.pitch = -0.38
	s.cam.extra_dist = -1.0
	await _secs(0.4)
	await _run_to_wall(0.75, 6.0, 0.35)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.3)
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG")
	print("WALL grab %s %s y %.2f" % [h.climbing.state, h.climbing.last, h.global_position.y - s.ledge_wall_base])
	await _secs(0.6)
	if OS.get_cmdline_user_args().has("grabonly"):   # a still of the hang
		s.cam.pitch = -0.05
		s.cam.yaw = 1.1
		s.cam.extra_dist = -0.8
		if OS.get_cmdline_user_args().has("behind"):   # from behind, as AGLS films it
			s.cam.pitch = -0.3
			s.cam.yaw = 0.0
			s.cam.extra_dist = -1.4
		await _secs(1.2)
		return
	# up, across to the right, up four holds and onto the top edge, then over
	for mv in [Vector2(0, 1), Vector2(1, 0), Vector2(0, 1), Vector2(0, 1), Vector2(0, 1), Vector2(0, 1), Vector2(0, 1)]:
		h.ctl["move"] = mv
		# "hold": the direction held a moment before Space, as the AGLS video's
		# player does (the hang reaches that way: HandDirection)
		if OS.get_cmdline_user_args().has("hold"):
			await _secs(0.8)
		await _press("jump")
		await _wait(func(): return h.climbing.state == "ACTION", 1.0)
		await _wait(func(): return h.climbing.state == "HANG")
		print("WALL move %s -> %s %s y %.2f x %.2f z %.2f" % [mv, h.climbing.state, h.climbing.last, h.global_position.y - s.ledge_wall_base, h.global_position.x - s.ksar_center.x - float(s.LEDGE_WALL[0]), h.global_position.z - s.ksar_center.z])
		h.ctl["move"] = Vector2.ZERO
		s.cam.yaw = 0.0
		# the AGLS video chains its moves; "pause" waits half a second
		await _secs(0.5 if OS.get_cmdline_user_args().has("pause") else 0.08)
	if OS.get_cmdline_user_args().has("walldbg"):
		var L = h.climbing.ledges
		var f: Array = L.finding_origin()
		for k in 9:
			var d := 0.5 + 0.15 * k
			var p: Vector3 = f[0] + Vector3.UP * d - (f[1] as Vector3) * 0.1
			var sph: bool = L.tr.sphere(p, p + f[1] * 0.6, 0.18)["hit"]
			var r: Dictionary = L.find_line(p, f[1], 0.0, 0.6, false)
			var l: Dictionary = L.find_line(p, f[1], 0.0, 0.6, true)
			var v1: bool = L.valid_p1(l, r, 0.25) if r["valid"] and l["valid"] else false
			var v2: bool = L.valid_p2(l, r) if r["valid"] and l["valid"] else false
			print("WALLDBG d %.2f y %.2f sphere %s r %s l %s p1 %s p2 %s" % [d, p.y - s.ledge_wall_base, sph, r["valid"], l["valid"], v1, v2])
	h.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _wait(func(): return h.state == "MOVE")
	print("WALL top %s %s y %.2f" % [h.state, h.climbing.last, h.global_position.y - s.ledge_wall_base])
	# W held through the mantle (its blend out "With Movement Input") and on,
	# as the AGLS video walks away from the edge
	await _secs(0.8)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.8)

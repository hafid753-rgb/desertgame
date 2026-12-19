extends Node
## Tevragh Zeina (FASQ hotel district) take: across the avenue, roll, aim and
## fire, cover at a forecourt planter, then up the valet kiosk to the
## porte-cochère canopy; a cut to the rear scaffold, climbed to the roof.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/z.avi res://tools/zeina_reel.tscn
## Headless (no movie) it prints the climb checkpoints.
var s: Node
var h: ShooterHero


func _ready() -> void:
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	if OS.get_cmdline_user_args().has("stills"):
		await _stills()
	else:
		await _run()
	get_tree().quit()


func _stills() -> void:
	var shots := [[Vector3(4.0, 0.0, -30.0), PI, 0.0], [Vector3(6.0, 0.0, -12.3), PI, 0.5],
		[Vector3(4.0, 2.25, -5.6), PI, 0.9], [Vector3(6.25, 19.6, 24.0), -PI * 0.5, 0.6]]
	for i in shots.size():
		await _place(shots[i][0], shots[i][1], shots[i][2])
		await _frames(45)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("/tmp/zeina_still_%d.jpg" % i, 0.9)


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


func _wait(cond: Callable, max_s := 8.0) -> bool:
	var n := int(max_s * Engine.physics_ticks_per_second)
	for i in n:
		if cond.call():
			return true
		await _frames(1)
	return false


func _place(p: Vector3, yaw: float, cam_turn := 0.0) -> void:
	h.climbing.let_go()
	h.climbing.no_grab_until = 0
	h.state = "MOVE"
	h.velocity = Vector3.ZERO
	h.ctl["move"] = Vector2.ZERO
	h.global_position = p + Vector3.UP * 0.05
	h.rotation.y = yaw
	h._face_yaw = yaw
	s.cam.target = h.model
	s.cam.yaw = yaw + cam_turn
	s.cam.pitch = -0.05
	await _frames(6)


func _log(tag: String) -> void:
	print("ZR %s st %s cl %s pos %s last %s" % [tag, h.state, h.climbing.state, h.global_position, h.climbing.last])


## The stick input that moves him along world direction `dir`.
func _input_for(dir: Vector3) -> Vector2:
	var f: Vector3 = s.cam.flat_forward()
	var r := f.cross(Vector3.UP)
	dir = Vector3(dir.x, 0.0, dir.z).normalized()
	return Vector2(dir.dot(r), dir.dot(f))


## Steer (camera-relative input) toward a world point until within `tol`.
func _go_to(target: Vector3, tol := 0.35, max_s := 8.0) -> bool:
	var n := int(max_s * Engine.physics_ticks_per_second)
	for i in n:
		var d := target - h.global_position
		d.y = 0.0
		if d.length() < tol:
			return true
		var f: Vector3 = s.cam.flat_forward()
		var r := f.cross(Vector3.UP)
		var dir := d.normalized()
		h.ctl["move"] = Vector2(dir.dot(r), dir.dot(f))
		await _frames(1)
	return false


## Run at a ledge until `near` says it's in reach, jump, then hang and climb
## up, or an AGLS traversal (mantle) takes him up by itself.
func _climb_up(near: Callable, tag: String, dir := Vector3.ZERO) -> bool:
	var y0 := h.global_position.y
	if dir == Vector3.ZERO:
		dir = -h.global_basis.z
	var reached := false
	for i in 150:
		h.ctl["move"] = _input_for(dir)
		if near.call():
			reached = true
			break
		await _frames(1)
	if not reached:
		_log(tag + " never reached")
	await _press("jump")
	await _wait(func(): return h.climbing.state == "HANG" or (h.state == "MOVE" and h.global_position.y > y0 + 1.5), 7.0)
	if h.climbing.state == "HANG":
		h.ctl["move"] = Vector2.ZERO
		await _secs(0.5)
		h.ctl["move"] = _input_for(dir)
		await _press("jump")
		await _wait(func(): return h.state == "MOVE", 4.0)
	h.ctl["move"] = Vector2.ZERO
	var up := h.state == "MOVE" and h.global_position.y > y0 + 1.5
	_log(tag + (" up" if up else " FAILED"))
	return up


func _run() -> void:
	# across the avenue toward the kiosk (x 4, front face z -6.5)
	await _place(Vector3(4.0, 0.0, -30.0), PI, 0.0)
	await _secs(0.5)
	h.ctl["move"] = Vector2(0, 1)
	await _secs(1.4)
	h.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	await _wait(func(): return h.state == "MOVE")
	await _secs(0.4)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.3)
	h.ctl["aim"] = true
	await _secs(0.5)
	h.ctl["fire"] = true
	await _secs(0.8)
	h.ctl["fire"] = false
	await _secs(0.3)
	h.ctl["aim"] = false
	# the planter at x 7, z -11 (south face z -11.43)
	await _go_to(Vector3(7.0, 0.0, -12.2), 0.3)
	for k in 8:
		h.ctl["move"] = Vector2(0, 1)
		await _frames(3)
		await _press("cover")
		if h.state == "COVER":
			break
	_log("cover")
	h.ctl["move"] = Vector2.ZERO
	await _secs(1.0)
	h.ctl["move"] = Vector2(1, 0)
	await _secs(0.6)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.4)
	await _press("cover")
	await _wait(func(): return h.state == "MOVE", 2.0)
	# round the planter's west end and on to the kiosk
	await _go_to(Vector3(4.0, 0.0, -12.4), 0.4)
	await _go_to(Vector3(4.0, 0.0, -9.0), 0.4)
	await _climb_up(func(): return h.global_position.z > -7.2, "kiosk", Vector3.BACK)
	h.ctl["move"] = Vector2(0, 1)
	await _climb_up(func(): return h.global_position.z > -4.7, "canopy", Vector3.BACK)
	h.ctl["move"] = Vector2(0, 1)
	await _secs(1.2)
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.8)
	_log("terrace")
	# the rear scaffold: steps 3.5 m long rising 1.9-2.2 m toward +x
	# (headless checks: start=0 climbs all 14 steps; the reel cuts in at 9)
	var first := int(_arg("step", "9"))
	var top := -27.0 + 3.5 * first
	await _place(Vector3(top - 1.2, _step_y(first - 1), 24.0), -PI * 0.5, 0.45)
	await _secs(0.4)
	var ok := 0
	for i in range(first, 14):
		var edge := -27.0 + 3.5 * i
		if await _climb_up(func(): return h.global_position.x > edge - 0.6, "step%d" % i, Vector3.RIGHT):
			ok += 1
		else:
			break
	# off the top landing onto the roof
	await _go_to(Vector3(17.0, 0.0, 15.0), 0.5, 5.0)
	h.ctl["move"] = Vector2.ZERO
	await _secs(1.5)
	_log("roof steps %d" % ok)


## TevraghZeina._service_access: landing heights
func _step_y(k: int) -> float:
	if k < 0:
		return 0.0
	return 2.2 * (k + 1) if k < 2 else 4.4 + (k - 1) * 1.9


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

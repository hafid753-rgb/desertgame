extends Node
## Rifle handling from the side, on Tevragh Zeina's avenue (flat): idle,
## aimed walk, relaxed run, sprint, stop and aim, crouched aimed walk. For
## comparing the hold and the gait against a reference.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/rifle.avi res://tools/rifle_reel.tscn
## -- stills: four frames to /tmp/rifle_still_<n>.jpg
var s: Node
var h: ShooterHero
var side := Camera3D.new()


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
	h.global_position = Vector3(-30.0, 0.05, -21.0)
	h.rotation.y = -PI * 0.5          # facing +x along the avenue
	h._face_yaw = h.rotation.y
	s.cam.yaw = h.rotation.y
	for a in OS.get_cmdline_user_args():
		if a.begins_with("nomod="):
			for c in h.model.skel.get_children():
				if c is SkeletonModifier3D and String(c.name).contains(a.substr(6)):
					(c as SkeletonModifier3D).process_mode = Node.PROCESS_MODE_DISABLED
					(c as SkeletonModifier3D).influence = 0.0
	add_child(side)
	side.fov = 40.0
	side.current = true
	await _frames(10)
	await _run()
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame
		# the gameplay camera stays behind (it defines the stick axes); a
		# reel camera films him from his left, level, 5 m out
		s.cam.yaw = h.rotation.y if absf(h.rotation.y + PI * 0.5) < 0.5 else s.cam.yaw
		var at := h.global_position + Vector3.UP * 1.1
		side.global_position = side.global_position.lerp(at + Vector3(-0.8, 0.25, -5.0), 0.15) if side.global_position != Vector3.ZERO else at + Vector3(-0.8, 0.25, -5.0)
		side.look_at(at, Vector3.UP)


func _secs(t: float) -> void:
	await _frames(int(t * Engine.physics_ticks_per_second))


func _snap(i: int) -> void:
	if OS.get_cmdline_user_args().has("stills"):
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("/tmp/rifle_still_%d.jpg" % i, 0.9)


## Move along +x: the stick input that points the hero there (camera relative).
func _along(v: float) -> Vector2:
	var f: Vector3 = s.cam.flat_forward()
	var r := f.cross(Vector3.UP)
	return Vector2(Vector3.RIGHT.dot(r), Vector3.RIGHT.dot(f)) * v


func _hold(move: float, t: float, snap := -1) -> void:
	var n := int(t * Engine.physics_ticks_per_second)
	for i in n:
		h.ctl["move"] = _along(move)
		if i == n / 2 and snap >= 0:
			await _snap(snap)
		await _frames(1)


func _run() -> void:
	# raise to the ready first (a short aim), as a fight starts
	h.ctl["aim"] = true
	await _secs(0.5)
	h.ctl["aim"] = false
	await _secs(0.8)
	await _snap(0)
	h.ctl["aim"] = true
	await _secs(0.6)
	await _hold(0.45, 2.0, 1)          # aimed walk
	h.ctl["aim"] = false
	await _hold(1.0, 2.0, 2)           # run
	h.ctl["sprint"] = true
	await _hold(1.0, 2.5, 3)           # sprint
	h.ctl["sprint"] = false
	h.ctl["move"] = Vector2.ZERO
	await _secs(0.8)
	h.ctl["aim"] = true
	await _secs(1.0)
	h.ctl["fire"] = true
	await _secs(0.6)
	h.ctl["fire"] = false
	h.ctl["aim"] = false
	await _secs(0.5)

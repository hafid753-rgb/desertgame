extends Node
## Close-ups of the hands on the AK: relaxed, ready, aiming, walking aimed
## (art checks; needs a display):
##   godot --path . --resolution 1280x720 res://tools/grip_probe.tscn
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
	get_viewport().get_texture().get_image().save_jpg("/tmp/g_%s.jpg" % n, 0.88)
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


func _close(name: String, off: Vector3) -> void:
	# camera in the hero's frame, looking at the rifle's middle
	var r: Node3D = h.rifle
	s.cam.target = null
	var b := h.global_basis
	s.cam.global_position = r.global_position + b * off
	s.cam.look_at(r.global_position, Vector3.UP)
	await _snap(name)


func _shots(tag: String) -> void:
	await _close(tag + "_left", Vector3(-0.75, 0.15, -0.35))
	await _close(tag + "_right", Vector3(0.75, 0.1, -0.2))
	await _close(tag + "_top", Vector3(0.05, 0.8, -0.15))
	var sk: Skeleton3D = h.model.skel
	var lh := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand"))).origin
	var rh := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))).origin
	var gl = h.model.skel.get_node("RifleGrip")
	print("GRIPERR ", tag, " err %.3f reach %.3f grip %s" % [gl.grip_error, gl.grip_reach, gl.left_grip().origin])
	print("GRIP ", tag, " left wrist in rifle space ", h.rifle.global_transform.affine_inverse() * lh, " right ", h.rifle.global_transform.affine_inverse() * rh)


func _run() -> void:
	await _at(-6, -52, PI)
	await _frames(30)
	await _shots("1_ready")
	h.ctl["aim"] = true
	await _frames(40)
	await _shots("2_aim")
	h.ctl["move"] = Vector2(0, 0.6)
	await _frames(30)
	await _shots("3_aimwalk")
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = false
	h.ctl["move"] = Vector2(0, 1)
	await _frames(40)
	await _shots("4_run")
	h.ctl["move"] = Vector2.ZERO

extends Node
## Sand deformation evidence: godot --path . res://tools/sand_shots.tscn
## user://shots/sand_*.png — prints on flat reg vs a slip face, a carved S-turn,
## and the same tracks after ~50 s of wind.

var j: Node3D
var p: Player


func _ready() -> void:
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _frames(5)
	j.director.enabled = false
	j.day_night.paused = true
	j.day_night.skip_to(0.36)
	p = j.player
	var t: JourneyTerrain = j.terrain
	# a flat reg spot near the start, and the steepest north-facing face nearby
	var flat := Vector3(10, 0, 470)
	var face := _find_face(t, Vector2(0, 420), 120.0)
	print("flat ", flat, " face ", face)
	# 1. walk on flat ground
	await _walk(flat, 0.0, 2.2)
	await _look(flat + Vector3(0, 0, -1.5), PI * 0.5, -0.55, 3.2)
	await _shot("sand_prints_flat")
	_dump_field("sand_field_flat")
	print("stamps sent ", j.deform.stamps_sent, " player ", p.global_position)
	if "quick" in OS.get_cmdline_user_args():
		get_tree().quit()
		return
	# 2. walk across the slip face
	await _walk(face + Vector3(-1.5, 0, 0), -PI * 0.5, 2.2)
	await _look(face, PI * 0.5 + 0.3, -0.5, 3.4)
	await _shot("sand_prints_slope")
	_dump_field("sand_field_slope")
	# 3. surf an S-turn down the face from its brink
	var top := face + Vector3(0, 0, 9)
	_place(top, 0.0)
	await _frames(5)
	p.ground_vel = Vector3(0, 0, -3.0)
	p._toggle_sword_surf()
	for k in 4:
		GameInput.touch_move = Vector2(0.8 if k % 2 == 0 else -0.8, -0.6)
		await _frames(22)
	GameInput.touch_move = Vector2.ZERO
	await _frames(8)
	var here := p.global_position
	await _look(here + Vector3(0, 0, 5), 0.0, -0.75, 7.5)
	await _shot("sand_carve")
	# 4. wind: run ~50 s of game time quickly (the boy stays where he is)
	_dump_field("sand_field_carve")
	p.set_physics_process(false)
	Engine.time_scale = 10.0
	await get_tree().create_timer(50.0, true, false, false).timeout
	Engine.time_scale = 1.0
	await _look(here + Vector3(0, 0, 5), 0.0, -0.75, 7.5)
	await _shot("sand_carve_50s")
	_dump_field("sand_field_carve_50s")
	get_tree().quit()


func _find_face(t: JourneyTerrain, c: Vector2, r: float) -> Vector3:
	var best := Vector3(c.x, 0, c.y)
	var bs := 0.0
	for x in range(int(c.x - r), int(c.x + r), 3):
		for z in range(int(c.y - r), int(c.y + r), 3):
			var n := t.normal_at(x, z)
			var slope := rad_to_deg(acos(n.y))
			# slip faces look north here (n.z < 0)
			if n.z < -0.3 and slope > bs and slope < 36.0:
				bs = slope
				best = Vector3(x, t.height(x, z), z)
	print("face slope ", bs)
	return best


func _place(at: Vector3, yaw: float) -> void:
	var t: JourneyTerrain = j.terrain
	p.global_position = Vector3(at.x, t.height(at.x, at.z) + 0.3, at.z)
	p.velocity = Vector3.ZERO
	p.ground_vel = Vector3.ZERO
	p.rotation.y = yaw
	p.reset_physics_interpolation()


func _walk(from: Vector3, yaw: float, seconds: float) -> void:
	_place(from, yaw)
	j.camera_rig.yaw = yaw
	await _frames(10)
	GameInput.touch_move = Vector2(0, -0.55)
	await get_tree().create_timer(seconds).timeout
	GameInput.touch_move = Vector2.ZERO
	await _frames(15)


func _look(at: Vector3, yaw: float, pitch: float, dist: float) -> void:
	var rig: CameraRig = j.camera_rig
	rig.follow = null
	var t: JourneyTerrain = j.terrain
	var focus := Vector3(at.x, t.height(at.x, at.z) + 0.2, at.z)
	var b := Basis.from_euler(Vector3(pitch, yaw, 0))
	rig.camera.global_position = focus + b * Vector3(0, 0, dist)
	rig.camera.look_at(focus)
	await _frames(6)


func _dump_field(name: String) -> void:
	var img: Image = j.deform.near.texture().get_image()
	var lo := 0.0
	var hi := 0.0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var r := img.get_pixel(x, y).r
			lo = minf(lo, r)
			hi = maxf(hi, r)
	print("field ", name, " min %.4f max %.4f" % [lo, hi], " format ", img.get_format())
	var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			out.set_pixel(x, y, Color(clampf(-c.r * 20.0, 0, 1), clampf(c.r * 60.0, 0, 1), c.g))
	out.save_png("user://shots/%s.png" % name)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("saved ", name)

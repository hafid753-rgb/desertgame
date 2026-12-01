extends Node
## Journey stills: godot --path . res://tools/journey_shots.tscn
## Saves user://shots/journey_*.png. Each shot teleports the boy, sets the
## time of day and the camera, waits for the scene to settle and grabs a frame.

var j: Node3D


func _ready() -> void:
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _frames(10)
	j.director.enabled = false
	j.day_night.paused = true
	var p: Player = j.player
	# [name, x, z, time, yaw, pitch, distance, extra]
	var shots := [
		["start", 10.0, 470.0, 0.29, 0.0, -0.12, 4.2, ""],
		["vista", 25.0, 395.0, 0.33, 0.25, -0.03, 6.5, "crest"],
		["surf", 25.0, 395.0, 0.36, 0.6, -0.2, 4.6, "surf"],
		["ksar", -36.0, 196.0, 0.42, 0.0, -0.18, 6.0, ""],
		["escarpment", 30.0, 2.0, 0.6, 0.35, -0.08, 9.0, ""],
		["dusk_well", 18.0, -399.5, 0.742, 0.15, -0.28, 3.4, ""],
		["oasis", -36.0, -431.0, 0.62, 0.0, -0.2, 7.0, ""],
		["oasis_close", -33.0, -437.0, 0.36, 0.5, -0.12, 4.2, ""],
		["night", 34.0, -330.0, 0.9, 0.2, 0.18, 5.5, "jinn"],
		["home", 25.0, -470.0, 0.715, 0.0, -0.02, 5.0, ""],
		["golden", 30.0, 30.0, 0.68, 2.6, -0.06, 6.0, ""],
		["golden_surf", 25.0, 395.0, 0.67, 0.6, -0.15, 4.6, "surf"],
	]
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	for s in shots:
		if only != "" and not (s[0] in only.split(",")):
			continue
		p.reset_motion()
		var x: float = s[1]
		var z: float = s[2]
		if s[7] == "crest":
			var best := Vector2(x, z)
			var bh := -INF
			for dz in range(-40, 41, 2):
				var h: float = j.terrain.height(x, z + dz)
				if h > bh:
					bh = h
					best = Vector2(x, z + dz)
			x = best.x
			z = best.y
		p.global_position = Vector3(x, j.terrain.height(x, z) + 0.4, z)
		p.velocity = Vector3.ZERO
		p.rotation.y = float(s[4])
		p.reset_physics_interpolation()
		j.day_night.skip_to(float(s[3]))
		var rig: CameraRig = j.camera_rig
		rig.yaw = float(s[4])
		rig.pitch = float(s[5])
		rig.distance = float(s[6])
		rig.focus = p.global_position + Vector3(0, rig.height, 0)
		if s[7] == "jinn":
			j.director.enabled = true
			j.director._spawn("shade")
			j.director._spawn("walker")
			for jj in j.director._active:
				jj.global_position = p.global_position + Vector3(randf_range(-6, 6), 0, -randf_range(5, 9))
			j.director.enabled = false
		await _frames(25)
		if s[7] == "surf":
			# downhill from the crest: find the steepest face nearby
			var n: Vector3 = j.terrain.normal_at(x, z)
			p.ground_vel = Vector3(n.x, 0, n.z).normalized() * 4.0
			p._toggle_sword_surf()
			GameInput.touch_move = Vector2(0.3, -0.6)
			await _frames(70)
			GameInput.touch_move = Vector2.ZERO
			rig.yaw = p.rotation.y + 1.3
		await _frames(20)
		await _shot("journey_" + s[0])
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)
	print("saved ", name)

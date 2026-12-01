extends Node
## Face lab: the boy's head close up (front, three-quarter, profile), soft
## daylight, for judging the face against the owner's painting.
##   godot --path . --resolution 600x700 res://tools/face_lab.tscn -- out=<dir>
## Writes face_front.png, face_three_quarter.png, face_profile.png.

func _ready() -> void:
	var out := "user://shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-35), deg_to_rad(20), 0)
	sun.light_energy = 1.1
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.8, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.8, 0.75)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var b := BoyModel.new()
	root.add_child(b)
	b.build()
	b.rotation.y = PI
	for f in 30:
		b.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().process_frame
	var cam := Camera3D.new()
	cam.fov = 20
	root.add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(out)
	var head := Vector3(0, 1.38, 0)
	for v in [["face_front", 0.0], ["face_three_quarter", 0.6], ["face_profile", 1.45]]:
		var yaw: float = v[1]
		cam.position = head + Vector3(sin(yaw), 0.03, cos(yaw)) * 1.1
		cam.look_at(head)
		for i in 4:
			b.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(String(v[0]) + ".png"))
	print("saved ", out)
	get_tree().quit()

extends Node
## Pose lab: godot --path . res://tools/pose_lab.tscn -- clips=HeavyIdle:0.3,Heavy1:0.4 flip=1 out=<dir>
## Lines up BoyModels armed, each held at clip:fraction, side view, one PNG.

var models: Array[BoyModel] = []


func _ready() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() == 2:
			args[kv[0]] = kv[1]
	var clips: PackedStringArray = String(args.get("clips", "HeavyIdle:0.3,HeavyWalking:0.3,Heavy1:0.25,Heavy1:0.45,Heavy2:0.4,HeavyRelease:0.4")).split(",")
	var yaw := float(args.get("yaw", "90")) * PI / 180.0
	var out := String(args.get("out", "user://shots"))
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(30), 0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.8, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.76, 0.7)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var x := -float(clips.size() - 1) * 0.5 * 1.6
	for c in clips:
		var parts := c.split(":")
		var m := BoyModel.new()
		root.add_child(m)
		m.build()
		m.position = Vector3(x, 0, 0)
		m.rotation.y = PI + yaw
		m.set_armed(true)
		if args.get("flip", "0") == "1":
			m.sword.transform = m.HAND_SWORD * Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO)
		var clip: String = parts[0]
		var f := float(parts[1]) if parts.size() > 1 else 0.3
		m._scrub(clip, f * m.anim.get_animation(clip).length)
		var lbl := Label3D.new()
		lbl.text = c
		lbl.font_size = 40
		lbl.position = Vector3(x, 2.05, 0)
		lbl.modulate = Color.BLACK
		root.add_child(lbl)
		models.append(m)
		x += 1.6
	var cam := Camera3D.new()
	cam.fov = 30
	root.add_child(cam)
	cam.position = Vector3(0, 1.3, 2.0 + clips.size() * 1.6)
	cam.look_at(Vector3(0, 0.9, 0))
	cam.current = true
	for i in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(out)
	var name := String(args.get("name", "pose_lab"))
	get_viewport().get_texture().get_image().save_png(out.path_join(name + ".png"))
	print("saved ", out.path_join(name + ".png"))
	get_tree().quit()

extends Node
## Prop lab: one of the boy's props close up with the game's toon materials.
##   godot --path . --resolution 1400x700 res://tools/prop_lab.tscn -- glb=res://game/art/boy/takouba2.glb out=<dir>

func _ready() -> void:
	var out := "user://shots"
	var path := "res://game/art/boy/takouba2.glb"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("glb="):
			path = a.substr(4)
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.8, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.85, 0.8, 0.75)
	env.ambient_light_energy = 0.7
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var outline := Color(0.12, 0.08, 0.07)
	var mats := {
		"metal": CharacterArt.toon_material(outline, 0.002, "skin"),
		"leather": CharacterArt.toon_material(outline, 0.002, "skin"),
	}
	(mats["metal"] as ShaderMaterial).set_shader_parameter("spec_strength", 0.9)
	for m in mats.values():
		m.set_shader_parameter("vertex_color_linear", true)
	var scene := (load(path) as PackedScene).instantiate()
	root.add_child(scene)
	var x := -0.25
	for mi in scene.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for si in m.mesh.get_surface_count():
			var nm := m.mesh.surface_get_material(si).resource_name if m.mesh.surface_get_material(si) else ""
			m.set_surface_override_material(si, mats["metal"] if nm.begins_with("metal") else mats["leather"])
		# lay each prop horizontally, side by side
		m.global_transform = Transform3D(Basis(Vector3.BACK, -PI * 0.5), Vector3(-0.5, x, 0))
		x += 0.25
	var cam := Camera3D.new()
	cam.fov = 40
	root.add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(out)
	for v in [["prop_full", Vector3(0.0, 0.0, 2.4), Vector3(0.0, 0.0, 0)], ["prop_hilt", Vector3(-0.75, -0.1, 0.55), Vector3(-0.75, -0.1, 0)]]:
		cam.position = v[1]
		cam.look_at(v[2])
		for i in 4:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join(String(v[0]) + ".png"))
	print("saved ", out)
	get_tree().quit()

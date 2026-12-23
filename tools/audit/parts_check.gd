extends Node3D
## The character's meshes one at a time, front and back.
## godot --path . res://tools/audit/parts_check.tscn -- out=/tmp/parts [only=Scav_cloth,Scav_head]
func _ready() -> void:
	var arg := {}
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("9fb0bd")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-35, 30, 0)
	var man: Node3D = (load(arg.get("glb", "res://game/art/survivor/Scavenger.glb")) as PackedScene).instantiate()
	add_child(man)
	var fin := load("res://game/art/survivor/scav_finish.gd") as GDScript
	if fin.is_him(man):
		fin.apply(man)
	var cam := Camera3D.new()
	add_child(cam)
	cam.fov = 26
	cam.make_current()
	var k := 0
	var ms := man.find_children("*", "MeshInstance3D", true, false)
	for m: MeshInstance3D in ms:
		if arg.has("only") and not String(arg["only"]).split(",").has(String(m.name)):
			continue
		for o: MeshInstance3D in ms:
			o.visible = o == m
		var bb := m.get_aabb()
		print("PART %s verts %d tris %d box %s %s" % [m.name, m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size(), m.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3, bb.position.snapped(Vector3.ONE * 0.01), bb.size.snapped(Vector3.ONE * 0.01)])
		for yaw in [20.0, 200.0]:
			var a := deg_to_rad(yaw)
			cam.position = Vector3(sin(a), 0, cos(a)) * 4.6 + Vector3.UP * 0.95
			cam.look_at(Vector3.UP * 0.92)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("%s_%02d.jpg" % [arg.get("out", "/tmp/parts"), k], 0.9)
			k += 1
	get_tree().quit()

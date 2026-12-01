extends Node
## Boy turnaround + poses: godot --path . res://tools/boy_portrait.tscn
## Saves user://shots/boy_*.png (lineup, face, feet, surf).

var models: Array[BoyModel] = []
var infos: Array[Dictionary] = []


func _process(delta: float) -> void:
	for i in models.size():
		models[i].animate(delta, infos[i])


func _ready() -> void:
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(35), 0)
	sun.light_energy = 1.0
	sun.shadow_enabled = true
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.78, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.7, 0.66)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(30, 30)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.86, 0.66, 0.5)
	floor_mi.material_override = fm
	root.add_child(floor_mi)
	# front, side, back, armed idle, running, attack, surfing
	var poses := [
		[0.0, {"state": "MOVE", "move": 0.0}, false],
		[PI * 0.5, {"state": "MOVE", "move": 0.0}, false],
		[PI, {"state": "MOVE", "move": 0.0}, false],
		[0.4, {"state": "MOVE", "move": 0.0}, true],
		[0.9, {"state": "MOVE", "move": 1.0, "sprinting": true}, false],
		[0.5, {"state": "ATTACK", "t": 0.45, "combo": 0, "windup_frac": 0.3, "active_frac": 0.5}, true],
		[PI * 0.5, {"state": "SURF", "move": 0.0}, false],
	]
	var x := -float(poses.size() - 1) * 0.5 * 1.05
	for p in poses:
		var m := BoyModel.new()
		root.add_child(m)
		m.build()
		m.position = Vector3(x, 0, 0)
		# models face -Z; the camera looks from +Z, so PI faces the camera
		m.rotation.y = PI + p[0]
		if p[2]:
			m.set_armed(true)
		models.append(m)
		infos.append(p[1])
		x += 1.05
	var cam := Camera3D.new()
	cam.fov = 32
	root.add_child(cam)
	cam.position = Vector3(0, 1.2, 9.5)
	cam.look_at(Vector3(0, 0.78, 0))
	cam.current = true
	for i in 40:
		await get_tree().process_frame
	await _shot("boy_lineup")
	cam.position = Vector3(-3.15, 1.35, 2.6)
	cam.look_at(Vector3(-3.15, 1.1, 0))
	for i in 5:
		await get_tree().process_frame
	await _shot("boy_face")
	cam.position = Vector3(-2.6, 0.45, 1.3)
	cam.look_at(Vector3(-3.15, 0.08, 0))
	for i in 5:
		await get_tree().process_frame
	await _shot("boy_feet")
	cam.position = Vector3(-3.15 + 1.1, 0.12, 0.0)
	cam.look_at(Vector3(-3.15, 0.08, 0))
	for i in 5:
		await get_tree().process_frame
	await _shot("boy_feet_side")
	cam.position = Vector3(3.15, 1.1, 3.0)
	cam.look_at(Vector3(3.15, 0.65, 0))
	for i in 5:
		await get_tree().process_frame
	await _shot("boy_surf")
	get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://shots/%s.png" % name)
	print("saved ", ProjectSettings.globalize_path("user://shots/%s.png" % name))

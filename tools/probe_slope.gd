extends Node3D
## Foot planting probe: the boy standing across a 22 deg slope, left with
## planting, right without. Saves user://shots/slope.png and prints offsets.

var models: Array[BoyModel] = []


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(30), 0)
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.78, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.75, 0.7)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# a slope rising toward -X, as a collider and a visible box
	var body := StaticBody3D.new()
	body.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(10, 1, 10)
	cs.shape = bs
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = bs.size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.86, 0.62, 0.45)
	mi.material_override = m
	body.add_child(mi)
	body.rotation.z = deg_to_rad(-22)
	add_child(body)
	for i in 2:
		var bm2 := BoyModel.new()
		add_child(bm2)
		bm2.build()
		var x := -1.0 + i * 2.0
		var z := 0.0
		# surface height at x: top of the rotated box
		var y := 0.5 / cos(deg_to_rad(22)) + x * tan(deg_to_rad(22)) * -1.0
		bm2.position = Vector3(x, y, z)
		bm2.rotation.y = 0.0          # facing -Z: left foot uphill side?
		bm2.foot_plant = i == 0
		models.append(bm2)
	var cam := Camera3D.new()
	cam.fov = 35
	add_child(cam)
	cam.position = Vector3(0, 1.2, -6.5)
	cam.look_at(Vector3(0, 0.75, 0))
	cam.current = true
	for f in 40:
		for mm in models:
			mm.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.0})
		await get_tree().physics_frame
	print("PLANT ", models[0]._plant.debug)
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/slope.png")
	get_tree().quit()

extends Node3D
## Painterly environment lab: godot --path . res://tools/paint_lab.tscn
## Saves user://shots/lab_*.png (rocks, clouds, trees under a low warm sun).

var shots := ["lab_a"]
var rock_mat: ShaderMaterial


func _ready() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.36, 0.40, 0.62)
	sm.sky_horizon_color = Color(0.62, 0.60, 0.74)
	sm.ground_horizon_color = Color(0.62, 0.58, 0.66)
	sm.ground_bottom_color = Color(0.35, 0.33, 0.45)
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.84, 0.66)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.rotation = Vector3(deg_to_rad(-22), deg_to_rad(-60), 0)
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.86, 0.62, 0.45)
	ground.material_override = gm
	add_child(ground)
	rock_mat = ShaderMaterial.new()
	rock_mat.shader = load("res://game/shaders/paint_rock.gdshader")
	# a cliff block, a stack, boulders, an imported rock
	_box(Vector3(0, 5, -6), Vector3(10, 10, 6), 0.2)
	_box(Vector3(-7, 2.5, -3), Vector3(4, 5, 4), 0.6)
	for i in 6:
		var sph := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = 1.0 + i * 0.25
		s.height = s.radius * 1.6
		s.radial_segments = 10
		s.rings = 6
		sph.mesh = s
		sph.material_override = rock_mat
		sph.position = Vector3(3 + i * 2.2, s.radius * 0.6, 1.0 - i * 0.6)
		sph.rotation = Vector3(0.3 * i, 0.7 * i, 0.1)
		add_child(sph)
	var m: Node3D = (load("res://game/art/third_party/polygonal_mind/Mountain01.glb") as PackedScene).instantiate()
	add_child(m)
	m.position = Vector3(-14, 0, -8)
	m.scale = Vector3.ONE * 2.5
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = rock_mat
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	PaintTree.acacia(self, Vector3(-30, 0, 20), 1.2, rng)
	PaintTree.acacia(self, Vector3(-36, 0, 14), 0.9, rng)
	PaintTree.dead(self, Vector3(-25, 0, 13), 1.0, rng)
	var clouds := PaintClouds.new()
	clouds.sun = sun
	clouds.sky = sm
	add_child(clouds)
	var cam := Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.position = Vector3(2, 3.0, 16)
	cam.look_at(Vector3(-1, 3.5, -3))
	cam.current = true
	for i in 30:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/lab_a.png")
	cam.position = Vector3(30, 14, 40)
	cam.look_at(Vector3(150, 30, 160))
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/lab_b.png")
	cam.look_at(Vector3(-150, 30, 160))
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/lab_c.png")
	cam.position = Vector3(-24, 2.2, 28)
	cam.look_at(Vector3(-31, 2.6, 16))
	for i in 5:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("user://shots/lab_d.png")
	get_tree().quit()


func _box(c: Vector3, s: Vector3, yaw: float) -> void:
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	b.mesh = bm
	b.material_override = rock_mat
	b.position = c
	b.rotation.y = yaw
	add_child(b)

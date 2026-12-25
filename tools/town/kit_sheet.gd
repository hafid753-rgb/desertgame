extends SceneTree
## A picture of the 15 houses: godot --path . -s tools/town/kit_sheet.gd -- <out.png>
## (rows: enterable, destroyed, closed; left to right the five types)
const SIZE := [Vector2(6, 6), Vector2(9, 13), Vector2(12, 14), Vector2(17, 18), Vector2(18, 16)]
const NAME := ["1 SHOP / KIOSK", "2 COURTYARD HOUSE", "3 VILLA", "4 LARGE VILLA", "5 APARTMENTS"]

func _initialize() -> void:
	var tris := 0
	for s in 3:
		for t in 5:
			var k := HouseKit.make(SIZE[t].x, SIZE[t].y, t, s, 11 + t * 7)
			var mi := MeshInstance3D.new()
			mi.mesh = k.mesh()
			tris += k.boxes.size() * 12
			mi.position = Vector3((t - 2) * -23.0, 0, s * 30.0)
			root.add_child(mi)
			var l := Label3D.new()
			l.text = NAME[t] + "\n" + ["enterable", "destroyed", "closed"][s]
			l.font_size = 96
			l.pixel_size = 0.018
			l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			l.no_depth_test = true
			l.modulate = Color.BLACK
			l.outline_modulate = Color.WHITE
			l.outline_size = 24
			l.position = mi.position + Vector3(0, 0.6, -13.0)
			root.add_child(l)
	print("triangles for all 15: ", tris)
	var g := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(300, 300)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("cdb184")
	p.material = gm
	g.mesh = p
	g.position.y = -0.05
	root.add_child(g)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -145, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 250.0
	root.add_child(sun)
	var we := WorldEnvironment.new()
	we.environment = Environment.new()
	we.environment.background_mode = Environment.BG_COLOR
	we.environment.background_color = Color("aebfd0")
	we.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	we.environment.ambient_light_color = Color("8f98a6")
	root.add_child(we)
	var c := Camera3D.new()
	c.fov = 45.0
	root.add_child(c)
	c.look_at_from_position(Vector3(0, 62, -70), Vector3(0, 0, 20))
	_shot()

func _shot() -> void:
	for i in 8:
		await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(OS.get_cmdline_user_args()[0])
	quit()

extends Node3D
## The people side by side in plain daylight, on AGLS's idle, a rifle in their hands.
##   godot --path . --rendering-method forward_plus --fixed-fps 60 --resolution 1280x960 res://tools/people/line.tscn -- who=nomad,chief out=/tmp/li
##     [gap=1.1] [ready=1] [aim=1] [turn=0,90,180] [cam=x,y,z,tx,ty,tz,fov] [close=1: the head of each] [secs=1.5] [scav=1: he stands first]
##     [street=x,z: in the avenue there, in the game's own light; bust=1: each from the hips up]
var arg := {}
var men: Array[Man] = []


## One of the dead (who=z_elder ...), shuffling on the spot.
class Dead extends Node3D:
	var model: ZombieModel
	var cut := ""
	var t := 0.0
	func setup(who: String) -> void:
		model = ZombieModel.new()
		add_child(model)
		model.build(who)
		model.layer.posture = 1 + absi(who.hash()) % 8
	func _physics_process(dt: float) -> void:
		t += dt
		if cut != "" and t > 0.3:
			for b in cut.split("+"):
				model.sever(b, Vector3(0, 1.0, 0.4))
			cut = ""
		var v := -global_basis.z * 0.8
		model.animate(dt, {"pos": global_position + v * t, "vel": v, "accel": v, "params": {"max_speed": 0.8, "friction": 4.0, "braking": 2.5, "brake_friction": 0.0}, "capsule_yaw": rotation.y, "control_yaw": rotation.y,
			"gait": AglsZombieCore.Gait.WALK, "movement_state": 1, "colliding": false})


class Man extends CharacterBody3D:
	var model: AglsMan
	var layer: AglsRifleLayer
	var hands: AglsRifleLayer
	var aim := 0.0
	var carry := 0.0
	var state := "MOVE"
	var vel := Vector3.ZERO
	var movement := AglsMovement.new()
	func setup(who: String, armed: bool) -> void:
		model = AglsMan.new()
		add_child(model)
		model.build({"person": who} if who != "scavenger" else {"survivor": true})
		if armed:
			var rifle := Rifle.new()
			model.add_child(rifle)
			AglsMan.ride(rifle)
			var l := AglsRifleLayer.equip(model, rifle)
			layer = l[0]
			hands = l[1]
		model.finish_stack()
	func _physics_process(delta: float) -> void:
		var at := global_position - global_basis.z * 10.0 + Vector3.UP * 1.45
		model.look_target = at
		var yaw := rotation.y
		model.animate(delta, {"state": "MOVE", "move": vel.length() / 3.75, "vel": vel, "sprinting": false, "look_at": at, "want_vel": vel, "want_yaw": yaw, "aiming": aim > 0.15,
			"accel": movement.max_accel, "move_params": movement.params(), "gait": movement.gait, "move_input": vel / 3.75})
		model.position = model.mm_offset
		model.contact_frame(self, {}, false)
		if layer:
			layer.aim_point = at
			layer.aiming = aim
			layer.ready_amount = carry
			layer.legs_weight = 1.0
			layer.tick_action(delta, 0.3)


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	var home := Vector3.ZERO
	if arg.has("street"):
		var at := String(arg["street"]).split_floats(",")
		home = await _street(Vector3(at[0], 0, at[1]))
	else:
		_studio()
	var names: PackedStringArray = String(arg.get("who", "nomad")).split(",")
	if arg.has("scav"):
		names.insert(0, "scavenger")
	var gap := float(arg.get("gap", "1.1"))
	var dead: Array[Dead] = []
	for i in names.size():
		if names[i].begins_with("z_"):
			var z := Dead.new()
			add_child(z)
			var q := names[i].trim_prefix("z_").split(":")
			z.position = home + Vector3((i - (names.size() - 1) * 0.5) * -gap, 0.0, float([0.0, 0.5, 0.15, 0.6, 0.2][i % 5]))
			z.cut = q[1] if q.size() > 1 else ""
			z.setup(q[0])
			dead.append(z)
			continue
		var m := Man.new()
		add_child(m)
		m.position = home + Vector3((i - (names.size() - 1) * 0.5) * -gap, 0.02, float([0.0, 0.28, 0.12, 0.34][i % 4]) if arg.has("loose") else 0.0)
		m.setup(names[i], not arg.has("unarmed"))
		m.aim = 1.0 if arg.has("aim") else 0.0
		m.carry = 1.0 if arg.has("ready") else 0.0
		men.append(m)
	for i in int(float(arg.get("secs", "1.5")) * 60.0):
		await get_tree().physics_frame
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var eye := Camera3D.new()
	add_child(eye)
	eye.make_current()
	var n := 0
	for t in String(arg.get("turn", "0")).split(","):
		for m in men:
			m.rotation.y = deg_to_rad(float(t))
			m._physics_process(1.0 / 60.0)
		for i in 40:
			await get_tree().physics_frame
		if arg.has("close"):
			for m in men:
				for o in men:
					o.visible = o == m
				var hd: Vector3 = m.model.skel.global_transform * m.model.skel.get_bone_global_pose(m.model.skel.find_bone("Head")).origin
				eye.fov = 26.0
				eye.look_at_from_position(Vector3(m.global_position.x - 0.42, hd.y + 0.10, m.global_position.z - 1.35), Vector3(m.global_position.x, hd.y + 0.02, hd.z))
				if arg.has("bust"):
					eye.fov = 30.0
					eye.look_at_from_position(Vector3(m.global_position.x - 0.75, hd.y + 0.02, m.global_position.z - 2.05), Vector3(m.global_position.x - 0.04, hd.y - 0.24, hd.z + 0.12))
				await _shot(n)
				n += 1
		else:
			var w := maxf(names.size() * gap, 1.0)
			var c := String(arg.get("cam", "0,1.25,%f,0,0.95,0,34" % (-1.0 - maxf(w * 0.5 / tan(deg_to_rad(17.0)) / (float(get_viewport().size.x) / get_viewport().size.y), 2.9)))).split_floats(",")
			eye.fov = c[6]
			eye.look_at_from_position(home + Vector3(c[0], c[1], c[2]), home + Vector3(c[3], c[4], c[5]))
			await _shot(n)
			n += 1
	get_tree().quit()


## The level, its own hero and the dead out of the way.
func _street(at: Vector3) -> Vector3:
	var s: Node = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	for r in [s.hero] + s.raiders + s.zombies:
		r.set_physics_process(false)
		r.visible = false
		r.global_position = Vector3(0, -40, 0)
	for c in s.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	s.cam.set_process(false)
	return s._ground(at)


func _studio() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color("6d8fb5")
	sm.sky_horizon_color = Color("d9c9a8")
	sm.ground_bottom_color = Color("8a7354")
	sm.ground_horizon_color = Color("cdb78f")
	sky.sky_material = sm
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.05
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color("ffe6c4")
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 14.0
	add_child(sun)
	sun.look_at_from_position(Vector3(-2.2, 2.6, -3.0), Vector3.ZERO)
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	body.add_child(cs)
	add_child(body)
	var fl := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	fl.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("b89a6c")
	fm.roughness = 1.0
	fl.material_override = fm
	add_child(fl)


func _shot(n: int) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%d.jpg" % [arg.get("out", "/tmp/li"), n], 0.93)
	RenderingServer.render_loop_enabled = false
	print("SHOT ", n)

extends Node3D
## Looks at a zombie in the engine: pictures of the body, or a strip of frames
## of what it does. No AI: the actions are driven from here.
## -- who=worker act=stand|walk|run|sprint|attack|strike|scream|look|hit|crawl|fall|die out=/tmp/z every=0.3 n=8 cam=3q|front|side|face|back
##    [cut=LeftLowerArm,Head: what comes off at the moment the action starts]
var who := "worker"
var act := "stand"
var out := "/tmp/z"
var every := 0.3
var n := 8
var cam := "3q"
var warm := 1.2
var model: ZombieModel
var body: Node3D
var camera: Camera3D
var _t := 0.0
var _shot := 0
var _vel := Vector3.ZERO
var _done := false
var _started := false
var _busy := false


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d


func _ready() -> void:
	who = _arg("who", who)
	act = _arg("act", act)
	out = _arg("out", out)
	every = float(_arg("every", str(every)))
	n = int(_arg("n", str(n)))
	cam = _arg("cam", cam)
	warm = float(_arg("warm", str(warm)))
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.36, 0.40, 0.46)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.72, 0.78, 0.90)
	env.environment.ambient_light_energy = 0.55
	env.environment.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.environment.ssao_enabled = true
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 40, 0)
	sun.light_color = Color(1.0, 0.92, 0.80)
	sun.light_energy = 2.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 12.0
	add_child(sun)
	var fl := StaticBody3D.new()
	fl.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	fl.add_child(cs)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	mi.mesh = pm
	var mt := StandardMaterial3D.new()
	mt.albedo_color = Color(0.34, 0.29, 0.23)
	mt.roughness = 1.0
	mi.material_override = mt
	fl.add_child(mi)
	add_child(fl)
	body = Node3D.new()
	add_child(body)
	model = ZombieModel.new()
	body.add_child(model)
	model.build(who)
	model.layer.posture = int(_arg("posture", "0"))
	camera = Camera3D.new()
	camera.fov = 32.0
	add_child(camera)
	var tris := 0
	for m: MeshInstance3D in model.rig.find_children("*", "MeshInstance3D", true, false):
		for i in m.mesh.get_surface_count():
			tris += (m.mesh.surface_get_arrays(i)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	RenderingServer.render_loop_enabled = false          # only the pictures are drawn
	print("LOOK ", who, " bones ", model.skel.get_bone_count(), " triangles ", tris)


func _process(dt: float) -> void:
	if _done or _busy:
		return
	_t += dt
	var gait := AglsZombieCore.Gait.WALK
	var speed := 0.0
	var state := 1
	match act:
		"walk":
			speed = 0.8
		"run":
			speed = 2.2
			gait = AglsZombieCore.Gait.RUN
		"sprint":
			speed = 4.5
			gait = AglsZombieCore.Gait.SPRINT
		"crawl":
			speed = 0.46
			state = 5
		"attack":
			model.layer.near = 1.0 if _t > warm * 0.5 else 0.0
	if _t < 0.3:
		speed = 0.0
	var go := not _started and _t >= warm * 0.9
	if go:
		_started = true
		for b in _arg("cut", "").split(",", false):
			print("LOOK cut ", b, " ", model.sever(b, Vector3(0.6 if b.begins_with("Left") else -0.6, 2.2, 0.4)))
		match act:
			"strike":
				model.layer.play_strike("Z_Attacking_IdleSingleAttack_HandR_01", 1.15)
			"scream":
				model.play("Z_Screaming_02")
			"look":
				model.play("Z_Looking_LookingAround")
			"fall":
				model.play("Z_StandToCrawl_FallOnFloorFront")
			"hit":
				model.layer.hit(true, float(_arg("hx", "1")), float(_arg("hy", "1")))
			"die":
				model.fall(Vector3.ZERO, model.at_bone("UpperChest") + Vector3(0.05, 0.02, -0.13), 12.0)
	var want := Vector3(0, 0, -1) * speed
	var accel := (want - _vel) / maxf(dt, 1e-3)
	accel = accel.limit_length(1.5 if want.length() > _vel.length() else 2.5)
	_vel += accel * dt
	if (want - _vel).length() < 0.03:
		_vel = want
	body.position += _vel * dt
	model.animate(dt, {"pos": body.position, "vel": _vel, "accel": Vector3(0, 0, -1.5) if speed > 0.0 else Vector3.ZERO,
		"params": {"max_speed": maxf(speed, 0.8), "friction": 4.0, "braking": 2.5, "brake_friction": 0.0}, "capsule_yaw": 0.0, "control_yaw": 0.0,
		"gait": gait, "movement_state": state, "colliding": false})
	_place()
	if _t >= warm + _shot * every:
		_snap()


func _place() -> void:
	var at := body.position + Vector3(0, 0.95, 0)
	var d := 4.6
	var az := 32.0
	match cam:
		"front":
			az = 0.0
		"side":
			az = 90.0
		"back":
			az = 200.0
		"face":
			at = model.at_bone("Head") + Vector3(0, 0.05, 0)
			d = 1.15
			az = 24.0
		"hands":
			at = body.position + Vector3(0, 1.05, 0)
			d = 2.4
			az = 40.0
	if cam.is_valid_float():
		az = float(cam)
	if cam.begins_with("f:"):                # the face from an angle of its own
		at = model.at_bone("Head") + Vector3(0, 0.05, 0)
		d = 1.15
		az = float(cam.substr(2))
	var y := 0.35 if cam == "face" or cam.begins_with("f:") else 0.45
	if act in ["die", "fall", "crawl"]:
		at.y = 0.45
		y = 1.7
		d = 5.4
	camera.position = at + Vector3(sin(deg_to_rad(az)) * d, y * (0.0 if cam.begins_with("f:") else 0.3 if cam == "face" else 1.0), -cos(deg_to_rad(az)) * d)
	camera.look_at(at)


func _snap() -> void:
	_shot += 1
	var k := _shot
	_busy = true
	RenderingServer.render_loop_enabled = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg("%s_%02d.jpg" % [out, k], 0.92)
	RenderingServer.render_loop_enabled = false
	_busy = false
	if k == n:
		_done = true
		var c := model.core
		print("LOOK yaw ", rad_to_deg(c.mesh_yaw), " offset ", c.mesh_offset, " feet locked ", model.feet.debug.get("lock_l"), " ", model.feet.debug.get("lock_r"))
		print("LOOK done; clip ", model.stack.top_clip(), " dbs ", c.dbs, " search ", c.search_us, " us")
		get_tree().quit()

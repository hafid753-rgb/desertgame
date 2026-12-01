extends Node
## Posture lab: the boy walking / idling on flat ground with the procedural
## layers switched on and off, side view, plus measured hip height and knee
## bend after every modifier (sampled on skeleton_updated).
##   godot --path . res://tools/posture_lab.tscn -- out=<dir>

const CASES := [
	# label, layers (inertia, plant, weight), state, speed m/s
	["clip only, idle", [false, false, false], 0.0],
	["all layers, idle", [true, true, true], 0.0],
	["clip only, walk", [false, false, false], 1.3],
	["all layers, walk", [true, true, true], 1.3],
	["clip only, run", [false, false, false], 4.2],
	["all layers, run", [true, true, true], 4.2],
]

var boys: Array[BoyModel] = []
var bodies: Array[Node3D] = []
var stats := {}


func _ready() -> void:
	var out := "user://shots"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
	var root := Node3D.new()
	add_child(root)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-40), deg_to_rad(60), 0)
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
	var fl := StaticBody3D.new()
	fl.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(400, 1, 400)
	cs.shape = bx
	cs.position = Vector3(0, -0.5, 0)
	fl.add_child(cs)
	var fm := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	fm.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.85, 0.62, 0.42)
	fm.material_override = mat
	fl.add_child(fm)
	root.add_child(fl)
	for i in CASES.size():
		var body := Node3D.new()
		body.add_to_group("player")
		root.add_child(body)
		body.position = Vector3(float(i) * 12.0, 0, 0)
		var b := BoyModel.new()
		body.add_child(b)
		b.build()
		var lay: Array = CASES[i][1]
		b.use_inertia = lay[0]
		b.foot_plant = lay[1]
		b.weight.active = lay[2]
		b.skel.skeleton_updated.connect(_measure.bind(i))
		boys.append(b)
		bodies.append(body)
		var lbl := Label3D.new()
		lbl.text = CASES[i][0]
		lbl.font_size = 28
		lbl.modulate = Color.BLACK
		lbl.position = Vector3(0, 1.9, 0)
		body.add_child(lbl)
	var cam := Camera3D.new()
	cam.fov = 34
	root.add_child(cam)
	cam.current = true
	var dt := 1.0 / 60.0
	for f in 150:
		for i in boys.size():
			var sp: float = CASES[i][2]
			bodies[i].position.z -= sp * dt
			var lay: Array = CASES[i][1]
			boys[i].animate(dt, {"state": "MOVE", "move": clampf(sp / 7.1, 0.0, 1.0), "vel": Vector3(0, 0, -sp)})
			if not lay[2]:
				boys[i].weight.active = false
		cam.position = Vector3(1.0, 1.0, bodies[0].position.z - 4.0 + 13.0)
		cam.position = Vector3(10.5, 1.0, -3.0)
		cam.look_at(Vector3(0, 0.8, -3.0))
		await get_tree().physics_frame
		if f in [100, 112, 124]:
			for i in boys.size():
				# line them up side by side across the camera for the shot
				pass
	DirAccess.make_dir_recursive_absolute(out)
	# seq=<i>: a strip of 10 frames (every 3 ticks) of one case
	var seq := -1
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seq="):
			seq = int(a.substr(4))
	if seq >= 0:
		for k in 10:
			for f in 3:
				for i in boys.size():
					var sp: float = CASES[i][2]
					bodies[i].position.z -= sp * dt
					boys[i].animate(dt, {"state": "MOVE", "move": clampf(sp / 7.1, 0.0, 1.0), "vel": Vector3(0, 0, -sp)})
					if not (CASES[i][1] as Array)[2]:
						boys[i].weight.active = false
				await get_tree().physics_frame
			var c := bodies[seq].global_position
			cam.position = c + Vector3(3.6, 0.85, 0)
			cam.look_at(c + Vector3(0, 0.75, 0))
			await get_tree().process_frame
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png(out.path_join("seq%d_%d.png" % [seq, k]))
		get_tree().quit()
		return
	for i in boys.size():
		var c := bodies[i].global_position
		cam.position = c + Vector3(3.6, 0.85, 0)
		cam.look_at(c + Vector3(0, 0.75, 0))
		for k in 2:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("posture_%d.png" % i))
	for i in boys.size():
		var s: Dictionary = stats.get(i, {})
		print("%-18s hips %.3f (min %.3f)  knee bend now L %.0f R %.0f, least %.0f deg (straightest leg)  lowest sole %.3f m" % [CASES[i][0], s.get("hips", 0.0), s.get("hips_min", 0.0), s.get("knee_l", 0.0), s.get("knee_r", 0.0), s.get("bend_min", 0.0), s.get("sole_min", 0.0)])
	get_tree().quit()


func _measure(i: int) -> void:
	var b := boys[i]
	var sk := b.skel
	var g := func(n: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
	var root_y := bodies[i].global_position.y
	var hips: Vector3 = g.call("Hips")
	var s: Dictionary = stats.get(i, {"hips_min": 9.0})
	s["hips"] = hips.y - root_y
	s["frames"] = int(s.get("frames", 0)) + 1
	s["hips_min"] = minf(s["hips_min"], hips.y - root_y)
	for side in [["L", "Left"], ["R", "Right"]]:
		var up: Vector3 = g.call(side[1] + "UpperLeg")
		var kn: Vector3 = g.call(side[1] + "LowerLeg")
		var an: Vector3 = g.call(side[1] + "Foot")
		var bend := 180.0 - rad_to_deg((up - kn).angle_to(an - kn))
		s["knee_" + side[0].to_lower()] = bend
		s["ank_" + side[0].to_lower()] = an.y - root_y - BoyFootPlant.ANKLE_H
		# the lowest a sole comes (after 1 s): it must touch the ground
		if int(s["frames"]) > 60:
			s["sole_min"] = minf(float(s.get("sole_min", 9.0)), an.y - root_y - BoyFootPlant.ANKLE_H)
			s["bend_max_" + side[0].to_lower()] = maxf(float(s.get("bend_max_" + side[0].to_lower(), 0.0)), bend)
			s["bend_min"] = minf(float(s.get("bend_min", 180.0)), bend)
	stats[i] = s

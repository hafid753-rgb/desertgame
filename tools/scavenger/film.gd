extends Node3D
## Films or photographs the hero on a plain floor, moved by his own controls.
##   godot --path . --fixed-fps 30 --write-movie /tmp/a.avi res://tools/scavenger/film.tscn -- do=idle:2,walk:3,run:2 az=35 dist=3.4 h=1.1
## or stills: out=/tmp/s every=20 (physics frames). az: degrees from his front,
## positive to his left; fov, look (height looked at), turn (degrees a second).
const STEPS := {
	"idle": [Vector2.ZERO, false, {}, 0.0], "walk": [Vector2(0, 1), false, {}, 0.0], "run": [Vector2(0, 1), false, {}, 0.0],
	"sprint": [Vector2(0, 1), false, {"sprint": true}, 99.0], "back": [Vector2(0, -1), false, {}, 0.0], "left": [Vector2(-1, 0), true, {}, 0.0],
	"right": [Vector2(1, 0), true, {}, 0.0], "aim": [Vector2.ZERO, true, {}, 0.0], "aimwalk": [Vector2(0, 1), true, {}, 0.0],
	"crouch": [Vector2.ZERO, false, {"drop": true}, 0.1], "crouchwalk": [Vector2(0, 1), false, {}, 0.0],
	"roll": [Vector2(0, 1), false, {"roll": Vector2(0, 1)}, 0.02], "prone": [Vector2.ZERO, false, {"drop": true}, 0.7], "crawl": [Vector2(0, 1), false, {}, 0.0],
	"jump": [Vector2(0, 1), false, {"jump": true}, 0.05], "reload": [Vector2.ZERO, false, {"reload": true}, 0.05], "rise": [Vector2.ZERO, false, {"drop": true}, 0.1],
}
var hero: ShooterHero
var eye: Camera3D
var arg := {}


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _num(k: String, d: float) -> float:
	return float(arg.get(k, d))


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("8f877b")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("b4c2d2")
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if arg.has("agx") else Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	for l in [[Vector3(-2.2, 2.6, -2.6), Color("ffe2bd"), 1.35, true], [Vector3(2.4, 1.6, 2.0), Color("ffc98c"), 0.6, false]]:
		var d := DirectionalLight3D.new()
		add_child(d)
		d.light_color = l[1]
		d.light_energy = l[2]
		d.shadow_enabled = l[3]
		d.directional_shadow_max_distance = 14
		d.position = l[0]
		d.look_at(Vector3.ZERO)
	var floor_ := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	floor_.add_child(cs)
	var fl := MeshInstance3D.new()
	fl.mesh = PlaneMesh.new()
	(fl.mesh as PlaneMesh).size = Vector2(120, 120)
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color("9a8468")
	fm.roughness = 1.0
	fl.material_override = fm
	floor_.add_child(fl)
	add_child(floor_)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	var cam := ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	eye = Camera3D.new()
	eye.fov = _num("fov", 32.0)
	eye.near = 0.03
	add_child(eye)
	if arg.has("joints"):
		hero.model.skel.skeleton_updated.connect(_read_joints)
	var n := 0
	var shot := 0
	RenderingServer.render_loop_enabled = not arg.has("every")
	var every := int(_num("every", 0))
	var spin := 0.0
	for st: String in String(arg.get("do", "idle:2")).split(","):
		var p := st.split(":")
		var s: Array = STEPS[p[0]]
		var held := maxi(int(float(s[3]) * 60.0), 1)
		print("FILM %s %d" % [p[0], Engine.get_frames_drawn()])
		hero.gait = AglsMovement.Gait.WALK if String(p[0]).ends_with("walk") else AglsMovement.Gait.RUN      # his walk key
		for i in int(float(p[1]) * 60.0):
			hero.ctl["move"] = s[0]
			hero.ctl["aim"] = s[1]
			for k in (s[2] as Dictionary):
				hero.ctl[k] = s[2][k] if i < held else (Vector2.ZERO if s[2][k] is Vector2 else false)
			spin += deg_to_rad(_num("turn", 0.0)) / 60.0
			var a := deg_to_rad(_num("az", 35.0)) + spin
			var at := hero.global_position + Vector3.UP * _num("look", 0.95)
			var want := hero.global_position + Vector3(-sin(a), 0, -cos(a)) * _num("dist", 3.6) + Vector3.UP * _num("h", 1.1)
			eye.global_position = want
			eye.look_at(at)
			await get_tree().physics_frame
			n += 1
			if arg.has("trace") and n % int(_num("trace", 10)) == 0:      # what the hold layer is fed
				var l := hero.layer
				var srcs := []
				for x in l._slot_srcs(AglsRifleLayer.Slot.RELAXED if l.ready_amount < 0.5 else AglsRifleLayer.Slot.READY):
					srcs.append("%s@%.3f x%.2f" % [String(x[0]).get_file().right(12), x[1], x[2]])
				print("TRACE %s %4d v %.2f gait %.2f g1 %.2f g2 %.2f ready %.2f aim %.2f %s | %s" % [p[0], n, Vector2(hero.velocity.x, hero.velocity.z).length(), l.gait, l._a_gait1, l._a_gait2, l.ready_amount, l.aiming, (hero.model as AglsMan).stack.top_clip(), srcs])
			if arg.has("joints") and n % int(_num("joints", 20)) == 0:
				print("JOINTS %s %4d %s" % [p[0], n, _drawn])
			if every > 0 and n % every == 0 and n > int(_num("skip", 0)):
				RenderingServer.render_loop_enabled = true          # stills: only these frames are drawn
				await RenderingServer.frame_post_draw
				await RenderingServer.frame_post_draw
				get_viewport().get_texture().get_image().save_jpg("%s_%02d.jpg" % [arg.get("out", "/tmp/s"), shot], 0.94)
				shot += 1
				RenderingServer.render_loop_enabled = false
			for k in ["sprint", "crouch"]:
				if s[2].has(k) and i == int(float(p[1]) * 60.0) - 1:
					hero.ctl[k] = false
	print("FILM end ", Engine.get_frames_drawn())
	get_tree().quit()


## The drawn joints from his head, cm: x to his left, y forward, z up (as AGLS's numbers). Only true inside skeleton_updated.
var _drawn := ""
func _read_joints() -> void:
	var sk: Skeleton3D = hero.model.skel
	var hd := sk.get_bone_global_pose(sk.find_bone("Head")).origin
	_drawn = "head %.1f" % (hd.y * 100.0)
	for bn in ["Neck", "UpperChest", "RightUpperArm", "LeftUpperArm", "RightHand", "LeftHand", "Hips"]:
		var o: Vector3 = (sk.get_bone_global_pose(sk.find_bone(bn)).origin - hd) * 100.0
		_drawn += "  %s (%.1f %.1f %.1f)" % [bn, o.x, o.z, o.y]

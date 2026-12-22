extends Node3D
## A short reel of AGLS's climbing jump back (Movie Maker), on the climb
## test's two facing walls (D, and E 1.6 m behind it, lower):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/jb.avi res://tools/jumpback_reel.tscn
## He grabs D, S is held (he leans back toward E: JumpBackPoseAlphaC), Space
## jumps back onto E. Filmed from the side.

var hero: ShooterHero
var cam: ShooterCamera


func _box(pos: Vector3, size: Vector3, color: Color) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	bm.material = mat
	m.mesh = bm
	b.add_child(m)
	b.position = pos
	add_child(b)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


var side_cam: Camera3D
func _process(_d: float) -> void:
	if side_cam and hero:
		side_cam.make_current()


func _press(key: String, frames := 1) -> void:
	hero.ctl[key] = true
	await _frames(frames)
	hero.ctl[key] = false
	await _frames(1)


func _until(cond: Callable, max_frames := 200) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return false


func _ready() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	e.sky = Sky.new()
	e.sky.sky_material = ProceduralSkyMaterial.new()
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-35.0), 0.0)
	sun.shadow_enabled = true
	sun.light_energy = 0.55
	add_child(sun)
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80), Color(0.42, 0.34, 0.25))
	if OS.get_cmdline_user_args().has("freehang"):
		await _free_hang()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("mantle"):
		await _mantle()
		get_tree().quit()
		return
	_box(Vector3(0, 1.5, -10.5), Vector3(3, 3, 1), Color(0.55, 0.30, 0.18))     # D: face z=-10, top 3
	if OS.get_cmdline_user_args().has("climbover"):
		_box(Vector3(0, 1.5, -13.0), Vector3(3, 3, 4), Color(0.55, 0.30, 0.18))
	else:
		_box(Vector3(0, 1.3, -7.9), Vector3(3, 2.6, 1), Color(0.45, 0.42, 0.40))    # E: face z=-8.4, top 2.6
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	# in the gap facing D, filmed from the side (east): the camera looks along
	# the walls, which is also "away from the wall" for the jump back (its
	# forward against his is under 0.22)
	hero.global_position = Vector3(0, 0, -9.3)
	hero.rotation.y = 0.0
	hero._face_yaw = 0.0
	cam.yaw = PI * 0.5
	cam.pitch = -0.18
	await _frames(30)
	if OS.get_cmdline_user_args().has("climbover"):
		side_cam = Camera3D.new()
		side_cam.fov = 42.0
		add_child(side_cam)
		side_cam.global_position = Vector3(6.2, 3.1, -7.6)
		side_cam.look_at(Vector3(0, 2.55, -10.9))
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(40)
	if OS.get_cmdline_user_args().has("climbover"):
		# over the top, then on across it with W held (climbup=old: the
		# quicker climb without the 2 m mantle)
		cam.pitch = -0.12
		cam.yaw = 0.0
		hero.ctl["move"] = Vector2(0, 1)
		await _press("jump")
		await _frames(170)
		get_tree().quit()
		return
	# S held: he leans back toward E (JumpBackPoseAlphaC), then Space
	hero.ctl["move"] = Vector2(0, -1)
	await _frames(45)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(60)
	get_tree().quit()


## user arg "mantle": walks up to a deep 1 m block and mantles it with the
## rifle in the right hand, from the left side (mantlesling=on: the port before).
func _mantle() -> void:
	_box(Vector3(0, 0.5, -14.0), Vector3(5, 1, 8), Color(0.55, 0.30, 0.18))
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	hero.global_position = Vector3(0, 0, -6.6)
	hero.rotation.y = 0.0
	hero._face_yaw = 0.0
	cam.yaw = 0.0
	side_cam = Camera3D.new()
	side_cam.fov = 40.0
	add_child(side_cam)
	side_cam.global_position = Vector3(-5.0, 1.9, -8.2)
	side_cam.look_at(Vector3(0, 1.25, -9.9))
	await _frames(40)
	hero.ctl["move"] = Vector2(0, 1)
	await _until(func(): return hero.global_position.z < -8.9, 200)
	await _press("jump")
	await _until(func(): return hero.state == "MOVE", 200)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(70)


## user arg "freehang": the climb test's beam F (2.5-3 m, nothing under it):
## he grabs it and hangs free (AGLS's free-hang pose), shimmies along it on
## the free-hang move cycles, and lets go.
func _free_hang() -> void:
	_box(Vector3(0, 2.75, -10.5), Vector3(5, 0.5, 1), Color(0.50, 0.32, 0.20))
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	hero.global_position = Vector3(-1.2, 0, -9.3)
	hero.rotation.y = 0.0
	hero._face_yaw = 0.0
	cam.yaw = 0.55
	cam.pitch = -0.08
	await _frames(30)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(50)
	hero.ctl["move"] = Vector2(1, 0)
	await _frames(110)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(40)
	await _press("drop")
	await _until(func(): return hero.is_on_floor() and hero.state == "MOVE", 120)
	await _frames(30)

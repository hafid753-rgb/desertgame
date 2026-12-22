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
	if OS.get_cmdline_user_args().has("traverse"):
		await _traverse_reel()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("air"):
		await _air_reel()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("ground"):
		await _ground_reel()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("feet"):
		await _feet_reel()
		get_tree().quit()
		return
	if OS.get_cmdline_user_args().has("corner"):
		await _corner()
		return
	if OS.get_cmdline_user_args().has("ledgedrop"):
		await _ledge_drop()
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
		if OS.get_cmdline_user_args().has("draw"):
			# he stops on top: the rifle drawn from the back, from his front right
			await _until(func(): return hero.state == "MOVE", 200)
			hero.ctl["move"] = Vector2.ZERO
			side_cam.fov = 26.0
			side_cam.global_position = Vector3(3.6, 4.6, -16.6)
			side_cam.look_at(Vector3(0, 4.05, -12.2))
			await _frames(110)
			get_tree().quit()
			return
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


## user arg "ledgedrop": from standing on a 3 m top down to hang from its edge,
## let go, land; filmed from the side.
func _ledge_drop() -> void:
	_box(Vector3(0, 1.5, -11.5), Vector3(3, 3, 3), Color(0.55, 0.30, 0.18))
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	side_cam = Camera3D.new()
	side_cam.fov = 36.0
	add_child(side_cam)
	side_cam.global_position = Vector3(6.4, 3.3, -7.6)
	side_cam.look_at(Vector3(0, 2.7, -10.0))
	hero.global_position = Vector3(0, 3.0, -10.25)
	hero.rotation.y = PI
	hero._face_yaw = PI
	cam.yaw = PI
	await _frames(60)
	await _press("drop")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(60)
	await _press("drop")
	await _frames(100)


## user arg "corner": hanging, along a 3 m wall and round its outer corner,
## filmed from outside the corner.
func _corner() -> void:
	_box(Vector3(0, 1.5, -10.5), Vector3(4, 3, 3), Color(0.55, 0.30, 0.18))
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	hero.global_position = Vector3(1.0, 0, -8.6)
	hero.rotation.y = 0.0
	hero._face_yaw = 0.0
	cam.yaw = 0.0
	side_cam = Camera3D.new()
	side_cam.fov = 44.0
	add_child(side_cam)
	side_cam.global_position = Vector3(5.6, 2.7, -5.6)
	side_cam.look_at(Vector3(1.9, 2.0, -9.2))
	await _frames(20)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(30)
	hero.ctl["move"] = Vector2(1, 0)
	await _until(func(): return hero.global_position.x > 2.3 and hero.climbing.state == "HANG", 300)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(50)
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


## user arg "traverse": AGLS's traversal actions one after another, each run
## at with the rifle in hand (the starts from -6 m are still speeding up),
## Space as soon as it is in reach, filmed from his left.
## (traversal=old: the clips before.)
var follow := false
func _physics_process(_d: float) -> void:
	if follow and side_cam and hero:
		var c := Vector3(hero.global_position.x - 5.6, 1.9 + hero.global_position.y * 0.8, hero.global_position.z)
		side_cam.global_position = side_cam.global_position.lerp(c, 0.25) if side_cam.global_position.distance_to(c) < 3.0 else c
		side_cam.look_at(side_cam.global_position + Vector3(5.6, -0.45, 0))


func _traverse_reel() -> void:
	# [height, depth, start z], one obstacle at a time
	var runs := [[1.0, 0.4, -4.0], [1.0, 3.0, -4.0], [1.9, 3.0, -4.0], [1.9, 0.2, -7.4], [1.0, 0.4, -7.4], [2.4, 3.0, -4.0]]
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	side_cam = Camera3D.new()
	side_cam.fov = 42.0
	add_child(side_cam)
	follow = true
	var block: Node = null
	for r in runs:
		if block:
			block.queue_free()
		_box(Vector3(0, r[0] * 0.5, -10.0 - r[1] * 0.5), Vector3(4, r[0], r[1]), Color(0.55, 0.30, 0.18))
		block = get_child(get_child_count() - 1)
		hero.global_position = Vector3(0, 0, r[2])
		hero.rotation.y = 0.0
		hero._face_yaw = 0.0
		hero.velocity = Vector3.ZERO
		cam.yaw = 0.0
		await _frames(30)
		hero.ctl["move"] = Vector2(0, 1)
		# Space as soon as AGLS's reach has it
		await _until(func(): return hero.traversal.check(Vector3.FORWARD)["valid"], 300)
		await _press("jump")
		print("REEL ", hero.climbing.last, " ", hero.velocity.length())
		await _until(func(): return hero.state == "MOVE", 300)
		await _frames(35)
		hero.ctl["move"] = Vector2.ZERO
		await _frames(40)


## user arg "feet": aimed strafes and aimed turns in place (standing,
## crouched, prone) on a 25 cm grid, so a sliding foot shows. The camera
## stands still for a turn and goes along with a strafe.
var _track := false
func _process_track() -> void:
	if _track and side_cam and hero:
		side_cam.global_position.x = hero.global_position.x


func _grid() -> void:
	var im := Image.create(64, 64, true, Image.FORMAT_RGB8)
	im.fill(Color(0.50, 0.42, 0.32))
	for i in 64:
		for k in 2:
			im.set_pixel(i, k, Color(0.25, 0.20, 0.15))
			im.set_pixel(k, i, Color(0.25, 0.20, 0.15))
	im.generate_mipmaps()
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = ImageTexture.create_from_image(im)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.uv1_triplanar = true
	mat.uv1_world_triplanar = true
	mat.uv1_scale = Vector3.ONE * 4.0
	mat.roughness = 0.9
	var m := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	pm.material = mat
	m.mesh = pm
	m.position.y = 0.002
	add_child(m)


func _feet_reel() -> void:
	_grid()
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	side_cam = Camera3D.new()
	side_cam.fov = 38.0
	add_child(side_cam)
	hero.global_position = Vector3.ZERO
	hero.rotation.y = 0.0
	hero._face_yaw = 0.0
	cam.yaw = 0.0
	side_cam.global_position = Vector3(0, 2.1, -4.2)     # in front of him
	side_cam.look_at(Vector3(0, 0.75, 0))
	hero.ctl["aim"] = true
	await _frames(60)
	print("FEET strafe ", Engine.get_frames_drawn())
	_track = true
	for m in [[Vector2(1, 0), 90], [Vector2.ZERO, 60], [Vector2(-1, 0), 90], [Vector2(1, 0), 90], [Vector2.ZERO, 60]]:
		hero.ctl["move"] = m[0]
		for i in int(m[1]):
			_process_track()
			await get_tree().physics_frame
	_track = false
	for stance in ["stand", "crouch", "prone"]:
		if stance != "stand":
			await _press("drop", 3 if stance == "crouch" else 42)
			await _frames(110)
		side_cam.global_position = hero.global_position + Vector3(0.0, 2.6 if stance != "prone" else 3.0, -3.0)
		side_cam.look_at(hero.global_position + Vector3(0, 0.5 if stance != "prone" else 0.1, 0))
		await _frames(20)
		print("FEET turn %s %d" % [stance, Engine.get_frames_drawn()])
		for dir in [1.0, -1.0]:
			for i in 60:
				hero.ctl["look"] = Vector2(2.1 * dir, 0) / 60.0
				await get_tree().physics_frame
			hero.ctl["look"] = Vector2.ZERO
			await _frames(70)
	print("FEET end ", Engine.get_frames_drawn())


## user arg "ground": rolls, then prone (down, crawl, stop, up) on the grid,
## from his left, the camera going along with him.
## The lowest point of the rifle's own mesh, world height.
var _gun_pts := PackedVector3Array()
func _lowest(g: Transform3D) -> float:
	if _gun_pts.is_empty():
		var inv := hero.rifle.global_transform.affine_inverse()
		for m in hero.rifle.find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).visible and (m as MeshInstance3D).mesh is ArrayMesh:
				for v in (m as MeshInstance3D).mesh.get_faces():
					_gun_pts.append(inv * ((m as MeshInstance3D).global_transform * v))
		var lo := Vector3.INF
		var hi := -Vector3.INF
		for v in _gun_pts:
			lo = lo.min(v)
			hi = hi.max(v)
		for z in [[-0.35, -0.2], [-0.2, 0.0], [0.0, 0.08], [0.08, 0.14], [0.14, 0.2], [0.2, 0.3], [0.3, 0.5], [0.5, 0.68]]:
			var b := Vector3.INF
			for v in _gun_pts:
				if v.z >= z[0] and v.z < z[1] and v.y < b.y:
					b = v
			print("GUNLOW ", z, b)
		print("GUNBOX ", lo, hi, " ", _gun_pts.size())
	var low := INF
	for i in range(0, _gun_pts.size(), 7):
		low = minf(low, (g * _gun_pts[i]).y)
	return low


func _ground_reel() -> void:
	_grid()
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	side_cam = Camera3D.new()
	side_cam.fov = 40.0
	add_child(side_cam)
	# [label, seconds, move, aim, extra ctl {key: value}, held for s]
	var steps := [
		["idle", 0.6, Vector2.ZERO, false, {}, 0.0],
		["run", 1.0, Vector2(0, 1), false, {}, 0.0],
		["roll forward", 1.8, Vector2(0, 1), false, {"roll": Vector2(0, 1)}, 0.02],
		["settle", 1.0, Vector2.ZERO, false, {}, 0.0],
		["roll from standing", 1.8, Vector2.ZERO, false, {"roll": Vector2(0, 1)}, 0.02],
		["aim", 0.8, Vector2.ZERO, true, {}, 0.0],
		["roll right", 1.8, Vector2.ZERO, true, {"roll": Vector2(1, 0)}, 0.02],
		["roll left", 1.8, Vector2.ZERO, true, {"roll": Vector2(-1, 0)}, 0.02],
		["roll back", 1.8, Vector2.ZERO, true, {"roll": Vector2(0, -1)}, 0.02],
		["settle 2", 1.0, Vector2.ZERO, false, {}, 0.0],
		["lie down", 2.3, Vector2.ZERO, false, {"drop": true}, 0.7],
		["crawl forward", 2.4, Vector2(0, 1), false, {}, 0.0],
		["crawl stop", 1.2, Vector2.ZERO, false, {}, 0.0],
		["get up", 2.0, Vector2.ZERO, false, {"drop": true}, 0.1],
		["stand", 1.2, Vector2.ZERO, false, {"drop": true}, 0.1],
	]
	hero.global_position = Vector3(0, 0, 8)
	for st in steps:
		print("GROUND %s %d" % [st[0], Engine.get_frames_drawn()])
		hero.ctl["move"] = st[2]
		hero.ctl["aim"] = st[3]
		var n := int(float(st[1]) * 60.0)
		var held := maxi(int(float(st[5]) * 60.0), 1)
		for i in n:
			for k in (st[4] as Dictionary):
				hero.ctl[k] = st[4][k] if i < held else (Vector2.ZERO if st[4][k] is Vector2 else false)
			var c := hero.global_position + Vector3(-3.6, 1.9, -1.2)
			side_cam.global_position = c if i == 0 and st[0] == "idle" else side_cam.global_position.lerp(c, 0.2)
			side_cam.look_at(side_cam.global_position + Vector3(3.6, -1.35, 1.2))
			await get_tree().physics_frame
			if OS.get_cmdline_user_args().has("gundbg"):     # the gun's low points and the hand over the floor, cm
				await get_tree().process_frame
				var g := hero.rifle.global_transform
				var sk := hero.model.skel
				var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))).origin
				print("GUN %s %d muzzle %.1f low %.1f butt %.1f hand %.1f pitch %.0f" % [st[0], i, (g * Rifle.MUZZLE).y * 100.0, _lowest(g) * 100.0,
					(g * Vector3(0.0, 0.0, -0.30)).y * 100.0, hand.y * 100.0, rad_to_deg(asin(clampf(g.basis.z.normalized().y, -1.0, 1.0)))])
	print("GROUND end ", Engine.get_frames_drawn())


## user arg "air": AGLS's mid-air mantles onto a 3 m block, W held: a jump at
## its edge, a fall, a high fall (dropped in at the clip's fall speed).
func _air_reel() -> void:
	_box(Vector3(0, 1.5, -12.0), Vector3(4, 3, 4), Color(0.55, 0.30, 0.18))
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	side_cam = Camera3D.new()
	side_cam.fov = 40.0
	add_child(side_cam)
	side_cam.global_position = Vector3(-6.2, 3.4, -9.4)
	side_cam.look_at(Vector3(0, 2.7, -9.9))
	# [start height, vertical speed, distance from the face]
	for r in [[1.1, 4.8, 1.3], [3.6, -1.6, 0.75], [5.4, 0.0, 0.7]]:
		hero.ctl["move"] = Vector2.ZERO
		hero.velocity = Vector3(0, r[1], -1.5 if float(r[1]) > 0.0 else -0.4)
		hero.global_position = Vector3(0, r[0], -10.0 + r[2])
		hero.rotation.y = 0.0
		hero._face_yaw = 0.0
		cam.yaw = 0.0
		print("AIR drop %d" % Engine.get_frames_drawn())
		await _until(func(): return hero.velocity.y < 4.0, 60)
		hero.ctl["move"] = Vector2(0, 1)
		await _until(func(): return hero.state == "CLIMB", 120)
		print("AIR %s %d vz" % [hero.climbing.last, Engine.get_frames_drawn()])
		await _until(func(): return hero.state == "MOVE", 300)
		hero.ctl["move"] = Vector2.ZERO
		await _frames(50)
	print("AIR end %d" % Engine.get_frames_drawn())

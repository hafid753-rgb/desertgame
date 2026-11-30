extends "res://tools/tech_demo.gd"
## 1920x1080 stills of the world (PNG, straight from the viewport):
##   xvfb-run -s "-screen 0 1920x1080x24" godot --path . --resolution 1920x1080 res://tools/hd_shots.tscn -- out=<dir>

var out_dir := "user://hd"


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out_dir = a.substr(4)
	DirAccess.make_dir_recursive_absolute(out_dir)
	get_window().size = Vector2i(1920, 1080)
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _wait(0.3)
	p = j.player
	rig = j.camera_rig
	cam = rig.camera
	t = j.terrain
	j.hud.visible = false
	j.director.enabled = false
	j.day_night.paused = true
	var tp: TownPlanner = j.world.town
	var c: Vector3 = j.world.town_center()
	var gn: Vector2 = tp.ksar["gn"]
	var g3 := Vector3(gn.x, 0, gn.y)
	var side := Vector3(-gn.y, 0, gn.x)
	var m := _ground(tp.market.x, tp.market.y)
	var gp: Vector2 = tp.ksar["gp"]
	var gate := _ground(gp.x, gp.y)
	var cc: Vector3 = j.world.citadel_center()
	var mosque: Vector2 = tp.ksar.get("mosque", Vector2(c.x, c.z))
	var mo := _ground(mosque.x, mosque.y)
	# [name, day time, boy at (or null), boy faces, camera, look at]
	var shots := [
		["01_town_overview", 0.66, null, null, c + g3 * 95.0 + side * 55.0 + Vector3(0, 42, 0), (c + m) * 0.5 + Vector3(0, 2, 0)],
		["02_market_street", 0.67, m + (gate - m) * 0.35, gate, m - Combat.flat(gate - m).normalized() * 3.0 + side * 2.5 + Vector3(0, 1.8, 0), gate + Vector3(0, 4, 0)],
		["03_ksar_court", 0.66, mo + side * 7.0, mo, mo + side * 16.0 - g3 * 6.0 + Vector3(0, 6, 0), mo + Vector3(0, 4, 0)],
		["04_town_dusk", 0.735, null, null, c - g3 * 70.0 - side * 40.0 + Vector3(0, 12, 0), c + Vector3(0, 6, 0)],
		["05_kasbah", 0.66, null, null, cc + Vector3(36, 16, -58), cc + Vector3(0, 9, 0)],
		["06_kasbah_sunset", 0.74, null, null, cc + Vector3(-26, 8, -62), cc + Vector3(0, 10, 0)],
	]
	for sh in shots:
		j.day_night.skip_to(sh[1])
		if sh[2] != null:
			var at: Vector3 = sh[2]
			_place(at.x, at.z, 0.0)
			if sh[3] != null:
				_face(sh[3])
		else:
			p.global_position = _ground(c.x - 300.0, c.z)
		rig.set_process(false)
		cam.global_position = sh[4]
		cam.look_at(sh[5])
		await _wait(1.2)          # settle: TAA, sway, the boy's idle
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(out_dir.path_join(String(sh[0]) + ".png"))
		print("HD saved %s %dx%d" % [sh[0], img.get_width(), img.get_height()])
	# the boy in a fight: a shade at sword's length, both on guard
	j.day_night.skip_to(0.7)
	var nz := Vector2(40, -150)
	_place(nz.x, nz.y, 0.0)
	var w: Jinn = j.director._spawn("shade")
	w.ai_enabled = false
	w.global_position = _ground(nz.x + 0.2, nz.y - 2.4)
	w.target = p
	_face(w.global_position)
	w.rotation.y = Combat.yaw_for(Combat.flat(p.global_position - w.global_position))
	await _wait(0.5)
	var mid := (p.global_position + w.global_position) * 0.5
	cam.global_position = mid + Vector3(3.6, 1.5, 0.6)
	cam.look_at(mid + Vector3(0, 1.0, 0))
	w.force_attack("swipe")
	await _wait(0.45)
	await RenderingServer.frame_post_draw
	var im2 := get_viewport().get_texture().get_image()
	im2.save_png(out_dir.path_join("07_duel.png"))
	print("HD saved 07_duel %dx%d" % [im2.get_width(), im2.get_height()])
	get_tree().quit()

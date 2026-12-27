extends Control
## plays the scene as a person would, through the window: keys at given moments, and pictures of the window
## plan="4:SPACE;20:W+;24:W-" (seconds after the picture has come up: key, + held down, - let go)  shots=0,2,5  out=PREFIX  to=30

var A := {}
var play: Control


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var q := a.split("=", true, 1)
		if q.size() == 2:
			A[q[0]] = q[1]
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)                  # (from here, inside the tree, the anchors alone would keep it as small as it is)
	play = (load("res://game/film/play.tscn") as PackedScene).instantiate()
	add_child(play)
	var plan := []
	for p: String in str(A.get("plan", "4:SPACE")).split(";"):
		var q := p.split(":")
		plan.append([float(q[0]), q[1]])
	var shots := Array(str(A.get("shots", "0,2,5")).split_floats(","))
	var t0 := Time.get_ticks_msec()
	while not play.running:
		await get_tree().process_frame
	print("ready after %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var was: int = play.level
	while play.dark:
		if play.level != was:
			print("level %d -> %d" % [was, play.level])
			was = play.level
		await get_tree().process_frame
	print("dark until %.1f s, level %d, %s of %s" % [(Time.get_ticks_msec() - t0) / 1000.0, play.level, play.vp.scaling_3d_scale, play.vp.size])
	var t := 0.0
	var from: float = play.night
	while t < float(A.get("to", "30")):
		await RenderingServer.frame_post_draw
		t = play.night - from if play.night >= from else t
		while not shots.is_empty() and t >= shots[0]:
			get_viewport().get_texture().get_image().save_png("%s_%05.1f.png" % [A.get("out", "user://hand"), shots.pop_front()])
			print("%.1f s: state %d, level %d, at %s, sign %s %.2f, %d pictures a second, nodes %d, memory %d MB" % [t, play.state, play.level, play.walk.at, play.sign_, play.signs.modulate.a, Engine.get_frames_per_second(), get_tree().get_node_count(), Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1e6])
		while not plan.is_empty() and t >= plan[0][0]:
			var k: String = plan.pop_front()[1]
			for down: bool in ([true, false] if not (k.ends_with("+") or k.ends_with("-")) else [k.ends_with("+")]):
				var e := InputEventKey.new()
				e.physical_keycode = OS.find_keycode_from_string(k.trim_suffix("+").trim_suffix("-"))
				e.keycode = e.physical_keycode
				e.pressed = down
				Input.parse_input_event(e)
			if k == "R":
				from = 1e9
				await get_tree().process_frame
				await get_tree().process_frame
				from = play.night - t
	print("done")
	get_tree().quit()

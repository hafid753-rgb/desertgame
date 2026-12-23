extends Node
## Films the breakdown as the game plays it: the mode itself runs, its hands on
## the scavenger, and a list of cameras is cut from one to the next. Nothing in
## the scene is staged here except when the clock starts.
##   godot --path . --rendering-method forward_plus --fixed-fps 30 --resolution 1280x720 res://tools/breakdown/film.tscn -- film auto cut=trailer out=/tmp/tr/f
##       With sound=1 and --write-movie x.png --resolution 64x64 it takes down what each camera hears instead (x.wav).
##     only=3,4: these shots alone   every=: one frame in so many   (files: <out>_<shot>_<frame>.jpg; the sound pass: sound=1)
##     log: where everybody is, each second   still=<seconds,...>: only these moments, seen by cam=
## Shots: [from what (a beat's name, or "" for the start), seconds after it, seconds long, the camera].
## Cameras: "game" the player's own; "at" from a place to a place; "on" beside someone or something, turning with him or not.
const CUTS := preload("res://tools/breakdown/cuts.gd")
var arg := {}
var s: Node
var game: Breakdown
var eye: Camera3D
var clock := 0.0
var beats := {"": 0.0}
var drawn := 0
var only := []
var cut: Array = []
var _smooth := {}
var _said := -1.0
var clock_said := -1.0


func _ready() -> void:
	process_priority = 100
	for a in OS.get_cmdline_user_args():
		var p := a.split("=", true, 1)
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	seed(int(arg.get("seed", "7")))
	# (steps that are not filmed are drawn without their 3D: with the render loop
	# stopped instead, the renderer chokes on what the steps send it)
	get_viewport().disable_3d = true
	s = (load("res://game/shooter/breakdown.tscn") as PackedScene).instantiate()
	add_child(s)
	get_tree().current_scene = self
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	game = s.breakdown
	game.beat.connect(func(b: String) -> void:
		beats[b] = clock
		print("BEAT %s %.2f" % [b, clock]))
	if game.hands:
		game.hands.immortal = true
	if arg.has("log"):
		for z in game.dead:
			z.came_off.connect(func(_z: Zombie, b: String, p: Vector3) -> void: _event("off " + b + " of " + _z.who, p))
			z.killed_by_hero.connect(func(_z: Zombie) -> void: _event("dead " + _z.who, _z.global_position))
		for d: Dictionary in [game.crew, game.robbers]:
			for n in d:
				(d[n] as Fighter).took.connect(func(what: String, p: Vector3) -> void: _event(n + " " + what, p))
				(d[n] as Fighter).fell.connect(func(f: Fighter) -> void: _event(n + " falls", f.global_position))
	var env: Environment = s.env
	for o in String(arg.get("less", "")).split(",", false):      # what this machine can do without
		match o:
			"fog":
				env.volumetric_fog_enabled = false
			"ssil":
				env.ssil_enabled = false
			"ssao":
				env.ssao_enabled = false
			"glow":
				env.glow_enabled = false
			"msaa":
				get_viewport().msaa_3d = Viewport.MSAA_DISABLED
			"shadow":
				RenderingServer.directional_shadow_atlas_set_size(2048, true)
	for c in String(arg.get("cut", "")).split("+", false):
		cut.append_array(CUTS.ALL[c])
	print("FILM loaded in %d s, memory %d MB, video %d MB" % [Time.get_ticks_msec() / 1000, OS.get_static_memory_usage() / 1048576, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576])
	for i in String(arg.get("only", "")).split(",", false):
		only.append(int(i))
	if arg.has("sound"):
		AudioServer.set_bus_volume_db(0, -9.0)          # room for four rifles at once; cut.py brings it up again
	get_viewport().mesh_lod_threshold = float(arg.get("lod", "1.6"))
	eye = Camera3D.new()
	eye.near = 0.04
	eye.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF          # (or a cut shows one frame of where it was)
	eye.far = 2600.0
	add_child(eye)
	for c in s.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	seed(int(arg.get("seed", "7")) + 1)
	_run()


## The shots that show this moment, with how far into them it is: [[number, shot, seconds]].
func _shots() -> Array:
	var out := []
	for i in cut.size():
		var c: Array = cut[i]
		if beats.has(c[0]):
			var t := clock - float(beats[c[0]]) - float(c[1])
			if t >= -0.001 and t < float(c[2]) - 0.001 and (only.is_empty() or only.has(i)):
				out.append([i, c, t])
	return out


func _run() -> void:
	var step := 1.0 / 30.0
	print("FILM starts at frame %d" % Engine.get_process_frames())           # (in the sound that --write-movie takes down)
	var stills := String(arg.get("still", "")).split_floats(",", false)
	var every := int(arg.get("every", "1"))
	var out := String(arg.get("out", "/tmp/br"))
	var last := float(arg.get("end", "200"))
	var end: Array = [] if cut.is_empty() else cut[only.max() if not only.is_empty() else -1]
	while clock < last:
		await get_tree().process_frame
		clock += step
		var now_said := floorf(clock * 2.0) * 0.5 if arg.has("where") else floorf(clock)
		if arg.has("log") and now_said != _said:
			_said = now_said
			_say()
		var now := []                        # [camera, k, shot, file]
		if not stills.is_empty() and clock >= stills[0]:
			stills.remove_at(0)
			var c := String(arg.get("cam", "0,3,-14,2,1,-21.5"))
			now.append([{"cam": "game"} if c == "game" else {"cam": "at", "from": _vec(c), "aim": _vec(c, 3), "fov": float(c.split_floats(",")[6]) if c.count(",") > 5 else 50.0}, 0.0, [], "%s_%05d.jpg" % [out, drawn]])
		if every == 1 and now.is_empty() and _shots().is_empty():
			for c: Array in cut:                   # the fog wants a few frames of the new view before it is right
				var ahead := float(beats.get(c[0], 1e9)) + float(c[1]) - clock
				if ahead > 0.0 and ahead < 0.14 and (only.is_empty() or only.has(cut.find(c))):
					now.append([c[3], 0.0, c, ""])
		for q: Array in _shots():
			var f := int(roundf(float(q[2]) * 30.0))
			if f % every == 0:
				now.append([q[1][3], clampf(float(q[2]) / float(q[1][2]), 0.0, 1.0), q[1], "%s_%02d_%04d.jpg" % [out, q[0], f]])
			else:
				_place_eye(q[1][3], clampf(float(q[2]) / float(q[1][2]), 0.0, 1.0), step, q[1])       # (it goes along even so)
		if now.is_empty() or arg.has("sound"):
			get_viewport().disable_3d = true
			if arg.has("sound") and not now.is_empty():
				_place_eye(now.back()[0], now.back()[1], step, now.back()[2])
		else:
			get_viewport().disable_3d = false
			for i in now.size():
				var t0 := Time.get_ticks_msec()
				_place_eye(now[i][0], now[i][1], step, now[i][2])
				if i == 0:
					await RenderingServer.frame_post_draw
				else:
					RenderingServer.force_draw(false, 0.0001)
				if arg.has("times") or drawn == 0:
					print("FILM frame %s: %d ms, %d thousand triangles, %d draws" % [now[i][3], Time.get_ticks_msec() - t0, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
				if now[i][3] != "":
					get_viewport().get_texture().get_image().save_jpg(now[i][3], 0.95)
				drawn += 1
			if every > 1:
				get_viewport().disable_3d = true
		if not end.is_empty() and beats.has(end[0]) and clock > float(beats[end[0]]) + float(end[1]) + float(end[2]):
			break
		if arg.has("still") and stills.is_empty():
			break
	print("FILM done: %d frames, clock %.1f, beats %s" % [drawn, clock, beats])
	get_tree().quit()


func _vec(t: String, i := 0) -> Vector3:
	var v := t.split_floats(",")
	return Vector3(v[i], v[i + 1], v[i + 2])


## Who or what a camera goes by.
func _of(n: String) -> Node3D:
	if n == "truck":
		return game.truck
	if n == "hero":
		return s.hero
	if game.crew.has(n):
		return game.crew[n]
	if game.robbers.has(n):
		return game.robbers[n]
	if n.begins_with("dead"):
		return game.dead[int(n.trim_prefix("dead"))]
	return null


## A camera of a shot at `k` (0..1) of it.
func _place_eye(c: Dictionary, k: float, dt: float, shot: Array = []) -> void:
	var hud := false
	if String(c["cam"]) == "game":
		(s.cam.camera as Camera3D).make_current()
		hud = not c.has("nohud")
	else:
		eye.make_current()
		var e := smoothstep(0.0, 1.0, k) if not c.has("even") else k
		var from: Vector3 = (c["from"] as Vector3).lerp(c.get("to", c["from"]), e)
		var aim: Vector3 = c["aim"] if c["aim"] is Vector3 else (c["aim"][0] as Vector3).lerp(c["aim"][1], e)
		if c.has("on"):
			var o := _of(c["on"])
			var g := o.global_transform
			var yaw := g.basis.get_euler().y if c.get("turn", false) else 0.0
			var b := Basis(Vector3.UP, yaw)
			var pos := g.origin
			if o is Fighter and (o as Fighter).ragdoll and (o as Fighter).ragdoll.started:
				pos = (o as Fighter).ragdoll.hips() - Vector3.UP * 0.9
			var key: int = hash(shot)
			if _smooth.get("key") != key:
				_smooth = {"key": key, "pos": pos}
			_smooth["pos"] = (_smooth["pos"] as Vector3).lerp(pos, 1.0 - exp(-float(c.get("stiff", 9.0)) * dt))
			var base: Vector3 = _smooth["pos"]
			from = from if c.get("fixed", false) else base + b * from
			aim = base + b * aim
		var sh := float(c.get("shake", 0.012))
		var w := Vector3(sin(clock * 1.7) + 0.5 * sin(clock * 4.1 + 1.0), 0.7 * sin(clock * 2.3 + 2.0) + 0.4 * sin(clock * 5.3), 0.6 * sin(clock * 1.9 + 4.0)) * sh
		eye.fov = lerpf(float(c["fov"]) if not c["fov"] is Array else float(c["fov"][0]), float(c["fov"]) if not c["fov"] is Array else float(c["fov"][1]), e)
		eye.look_at_from_position(from + w, aim + w * 0.4)
		eye.force_update_transform()
	s.shud.visible = hud


func _event(what: String, p: Vector3) -> void:
	print("EV %.2f %s (%.1f,%.1f,%.1f) %.0f m" % [clock, what, p.x, p.y, p.z, p.distance_to(game.truck.global_position)])


func _say() -> void:
	var who := []
	for d: Dictionary in [game.crew, game.robbers]:
		for n in d:
			var f: Fighter = d[n]
			if f.visible:
				who.append("%s %s%s %.0f (%.1f,%.1f)" % [String(n).left(4), f.state.left(4), "/down" if f._down else "", f.health, f.global_position.x, f.global_position.z])
	var near := []
	var cut_off := 0
	for i in game.dead.size():
		var d: Zombie = game.dead[i]
		cut_off += 1 if not d.model.gone.is_empty() else 0
		if d.visible and not d.dead:
			near.append(roundi(d.global_position.distance_to(game.truck.global_position)))
	near.sort()
	if arg.has("where"):
		var z := []
		for i in game.dead.size():
			var d: Zombie = game.dead[i]
			if d.visible and not d.dead:
				z.append("%d%s(%.0f,%.0f)" % [i, "c" if d.crawling else "", d.global_position.x, d.global_position.z])
		print("DEAD %.1f %s" % [clock, " ".join(z)])
		if floorf(clock) != clock_said:
			clock_said = floorf(clock)
		else:
			return
	print("LOG %.0f %s %.2f k%d hero %s %.0f (%.1f,%.1f) | %s | dead at %s out %d, limbs %d  [%d s]" % [clock, game.phase, game.progress, s.hero.kills, s.hero.state, s.hero.health, s.hero.global_position.x, s.hero.global_position.z, "; ".join(who), near, game._spawned, cut_off, Time.get_ticks_msec() / 1000])

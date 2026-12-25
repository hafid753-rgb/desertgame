extends Node
## The game as somebody plays it, not as it is filmed: keys go down and up at given moments, everything runs as fast as the machine can, every picture that comes late is
## named with what was new just then, and a few pictures are kept.
## do="SECOND:key,W,down|up;SECOND:hold,BUTTON;SECOND:let,BUTTON;SECOND:tap,BUTTON;SECOND:save,NAME;SECOND:fine,1|2|3|0;SECOND:end"   seconds since he stands, in the game's own time
## out=FOLDER (the pictures as files; without it they go into the log as text, see tools/apple/pictures.py)  late=1.6 (so many times the usual)  each=N (keeps every Nth picture too)
class Mark extends Node:
	var a := 0
	var p := 0
	func _process(_d: float) -> void:
		a = Time.get_ticks_usec()
	func _physics_process(_d: float) -> void:
		p = Time.get_ticks_usec()

const KEYS := {"W": KEY_W, "A": KEY_A, "S": KEY_S, "D": KEY_D, "SHIFT": KEY_SHIFT}
var A := {}
var play: Node
var todo := []
var first := Mark.new()
var at := -1.0
var last := 0
var n := 0
var ticks := 0
var phys := 0.0
var skip := 3                       ## pictures that say nothing (one was kept just now)
var took: Array[float] = []         ## ms, of the last second or two
var all: Array[float] = []
var was := {}
var late := 0
var lost := 0.0
var part := ""
var parts := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		A[a.get_slice("=", 0)] = a.get_slice("=", 1)
	for t: String in str(A["do"]).split(";", false):
		todo.append([float(t.get_slice(":", 0)), t.get_slice(":", 1).split(",")])
	first.process_priority = -100000
	first.process_physics_priority = -100000
	process_priority = 100000
	process_physics_priority = 100000
	add_child(first)
	play = (load("res://game/film/play.tscn") as PackedScene).instantiate()
	add_child(play)


func _physics_process(_d: float) -> void:
	phys += (Time.get_ticks_usec() - first.p) / 1000.0
	ticks += 1


func _now() -> Dictionary:
	var s: Node = play.scene
	var o := {"level": play.level, "size": "%d x %d" % [play.vp.size.x * play.vp.scaling_3d_scale, play.vp.size.y * play.vp.scaling_3d_scale], "every": Engine.max_fps}
	for k: Array in [["mesh", RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH], ["surface", RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE], ["DRAW", RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW], ["special", RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]]:
		o["compiled " + k[0]] = RenderingServer.get_rendering_info(k[1])
	o["nodes"] = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	o["sand"] = (s.land.todo as Array).size()
	o["wide sand"] = (s.land.wide_todo as Array).size()
	if s.place:
		o["from above"] = s.place._above._n
		o["from the moon"] = s.place._from_moon._n
	o["jinn"] = (play.foes.all as Array).size() if play.get("foes") else (play.hero.foes.all as Array).size() if play.hero and play.hero.get("foes") else 0
	return o


func _process(dt: float) -> void:
	var now := Time.get_ticks_usec()
	if play.get("state") == null or play.state != 2 or play.hero == null or play.dark:
		last = now
		phys = 0.0
		ticks = 0
		return
	if at < 0.0:
		at = 0.0
		print("PLAYED he stands after %.1f s; %s, %s, window %s" % [now / 1e6, RenderingServer.get_video_adapter_name(), OS.get_processor_name(), get_window().size])
		was = _now()
	at += dt
	n += 1
	var ms := (now - last) / 1000.0
	last = now
	var is_ := _now()
	if skip > 0:
		skip -= 1
	else:
		var usual := ms
		if took.size() > 10:
			var t := took.duplicate()
			t.sort()
			usual = t[t.size() / 2]
		if not parts.has(part):
			parts[part] = []
		parts[part].append(ms)
		if ms > maxf(usual * float(A.get("late", "1.6")), usual + 6.0):
			late += 1
			lost += ms - usual
			var new := []
			for k: String in is_:
				if is_[k] != was[k]:
					new.append("%s %s>%s" % [k, was[k], is_[k]])
			print("PLAYED LATE %6.2f s  %6.1f ms instead of %5.1f; scripts %5.1f, physics %5.1f (%d steps); %s%s  he at (%.0f, %.0f) %.1f m/s" % [at, ms, usual, (now - first.a) / 1000.0, phys, ticks, "", ", ".join(new) if new else "nothing new", play.him.x, play.him.y, play.him_go.length()])
		took.append(ms)
		if took.size() > 40:
			took.pop_front()
	if is_.level != was.level or is_.size != was.size or is_.every != was.every:
		print("PLAYED %6.2f s  fineness %d>%d, %s, held at %d a second" % [at, was.level, is_.level, is_.size, is_.every])
	was = is_
	phys = 0.0
	ticks = 0
	if A.has("each") and n % int(A.each) == 0:
		_keep("p_%05d" % n)
	while not todo.is_empty() and todo[0][0] <= at:
		var q: PackedStringArray = todo.pop_front()[1]
		match q[0]:
			"key":
				var e := InputEventKey.new()
				e.keycode = KEYS[q[1]]
				e.physical_keycode = KEYS[q[1]]
				e.pressed = q[2] == "down"
				Input.parse_input_event(e)
			"hold": GameInput.press(q[1])
			"let": GameInput.release(q[1])
			"tap":
				GameInput.press(q[1])
				get_tree().create_timer(0.08).timeout.connect(GameInput.release.bind(q[1]))
			"look": GameInput.add_look(Vector2(float(q[1]), float(q[2])))
			"fine":
				play.fixed = q[1] != "0"
				play._level_to([2, 0, 3, 6][int(q[1])])
			"level":                                                           # one of the seven finenesses, and it stays
				play.fixed = true
				play._level_to(int(q[1]))
			"part": part = q[1]
			"jinn": play.hero.foes.rise(play.him + Vector2(float(q[1]), float(q[2])), float(q[3]), 1.0) if play.hero.get("foes") else play.foes.rise(play.him + Vector2(float(q[1]), float(q[2])), float(q[3]), 1.0)
			"save":
				_keep(q[1])
			"end":
				_sum_up()
				get_tree().quit()


func _keep(name_: String) -> void:
	await RenderingServer.frame_post_draw
	var i := get_viewport().get_texture().get_image()
	skip = maxi(skip, 4)
	if A.has("out"):
		i.save_png("%s/%s.png" % [A.out, name_])
		return
	i.convert(Image.FORMAT_RGB8)
	if i.get_width() > 1280:
		i.resize(1280, roundi(i.get_height() * 1280.0 / i.get_width()), Image.INTERPOLATE_LANCZOS)
	var t := Marshalls.raw_to_base64(i.save_jpg_to_buffer(0.86))
	for k in range(0, t.length(), 3000):
		print("PICTURE %s %d %s" % [name_, k / 3000, t.substr(k, 3000)])


func _sum_up() -> void:
	for p: String in parts:
		var a: Array = parts[p]
		if a.size() > 4:
			a.sort()
			print("PLAYED part '%s': %d pictures, half of them under %.1f ms, 9 of 10 under %.1f, 99 of 100 under %.1f, the longest %.1f" % [p, a.size(), a[a.size() / 2], a[int(a.size() * 0.9)], a[int(a.size() * 0.99)], a[-1]])
	print("PLAYED %d pictures came late, %.1f s lost by it in %.1f s" % [late, lost / 1000.0, at])

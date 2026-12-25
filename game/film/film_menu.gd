class_name FilmMenu
extends Control
## Esc: the night stands still, and a few thin words say what one can do. Everything else waits (film_play.gd asks `on`).

var play: Control                    ## film_play.gd
var on := false
var a := 0.0                         ## how far it is there
var at := 0
var rows: Array = []                 ## [the words, what they do]
var _was_captured := false


func _init(p: Control) -> void:
	play = p
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false


func open() -> void:
	on = true
	at = 0
	visible = true
	_was_captured = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	play.vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	AudioServer.set_bus_volume_db(0, -14.0)
	_rows()


func shut() -> void:
	on = false
	Engine.time_scale = 1.0
	play.vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	AudioServer.set_bus_volume_db(0, 0.0)
	if _was_captured:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var hands := get_node_or_null("/root/GameInput")                          # (what was pressed here was not meant for him)
	if hands:
		hands.consume_events()
		hands.consume_look()
		hands.held.clear()


func _rows() -> void:
	rows = [["go on", shut]]
	if play.state == 2:                                                    # (he stands and is free)
		if play.north and play.north.home != Vector3.INF:
			rows.append(["wake at the last well", func() -> void:
				shut()
				play.again(false)])
		rows.append(["from the beginning", func() -> void:
			shut()
			play.again()])
	var fine: String = "as fine as this %s can" % ("phone" if OS.has_feature("mobile") else "computer") if not play.fixed else {0: "finest", 3: "middle", 6: "quickest"}.get(play.level, "")
	rows.append(["picture:  " + fine, func() -> void:
		_finer()
		_rows()])
	rows.append(["how fast it runs:  " + ("shown" if play.info.visible else "hidden"), func() -> void:
		play.show_speed()
		_rows()])
	if not OS.has_feature("mobile"):                                         # (a phone has one size, and its own way to leave)
		rows.append(["whole screen" if get_window().mode != Window.MODE_FULLSCREEN else "in a window", func() -> void:
			var w := get_window()
			w.mode = Window.MODE_WINDOWED if w.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
			_rows()])
		rows.append(["leave", func() -> void: get_tree().quit()])
	at = mini(at, rows.size() - 1)


## by itself -> finest -> middle -> quickest -> by itself
func _finer() -> void:
	if not play.fixed:
		play.fixed = true
		play._level_to(0)
	elif play.level < 6:
		play._level_to(3 if play.level < 3 else 6)
	else:
		play.fixed = false
		play.pace.look(2)
		play._level_to(2)


## with the real clock: the world's stands still
func step(dt: float) -> void:
	if on:
		Engine.time_scale = 0.0
	a = move_toward(a, 1.0 if on else 0.0, dt * 4.0)
	visible = a > 0.0
	queue_redraw()


func _u() -> float:
	return minf(size.y, size.x / play.WIDE) / 540.0 * (1.5 if play.touch else 1.0)      # (a finger is wider than a mouse)


func _line(i: int) -> Vector2:
	return size / 2.0 + Vector2(0.0, (-8.0 + 30.0 * i) * _u())


## a finger on one of its lines
func touched(p: Vector2) -> void:
	for i in rows.size():
		if absf(p.y - _line(i).y) < 15.0 * _u() and absf(p.x - size.x / 2.0) < 170.0 * _u():
			at = i
			(rows[i][1] as Callable).call()
			return


## what it does with a key, a button, the mouse; true: it was meant for the menu
func takes(e: InputEvent) -> bool:
	if not on:
		return false
	var go := 0
	var act := false
	if e is InputEventMouseMotion:
		for i in rows.size():
			if absf((e as InputEventMouseMotion).position.y - _line(i).y) < 15.0 * _u() and absf((e as InputEventMouseMotion).position.x - size.x / 2.0) < 170.0 * _u():
				at = i
	elif e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		act = absf((e as InputEventMouseButton).position.y - _line(at).y) < 15.0 * _u()
	elif e is InputEventKey and e.pressed:
		match (e as InputEventKey).physical_keycode:
			KEY_UP, KEY_W:
				go = -1
			KEY_DOWN, KEY_S:
				go = 1
			KEY_ENTER, KEY_SPACE, KEY_KP_ENTER:
				act = not e.echo
			KEY_ESCAPE, KEY_P:
				if not e.echo:
					shut()
	elif e is InputEventJoypadButton and e.pressed:
		match (e as InputEventJoypadButton).button_index:
			JOY_BUTTON_DPAD_UP:
				go = -1
			JOY_BUTTON_DPAD_DOWN:
				go = 1
			JOY_BUTTON_A:
				act = true
			JOY_BUTTON_B, JOY_BUTTON_START:
				shut()
	at = posmod(at + go, rows.size())
	if act:
		(rows[at][1] as Callable).call()
	return true


func _draw() -> void:
	var u := _u()
	var f := ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.0, 0.002, 0.008, 0.62 * a))
	var s := maxi(8, roundi(30.0 * u))
	var x := size.x / 2.0 - 5 * 0.5 * 44.0 * u
	for c in "HAFID":
		draw_string(f, Vector2(x, size.y / 2.0 - 92.0 * u), c, HORIZONTAL_ALIGNMENT_CENTER, 44.0 * u, s, Color(1, 1, 1, 0.82 * a))
		x += 44.0 * u
	s = maxi(8, roundi(11.0 * u))
	x = size.x / 2.0 - 5 * 0.5 * 21.0 * u
	for c in "NORTH":
		draw_string(f, Vector2(x, size.y / 2.0 - 68.0 * u), c, HORIZONTAL_ALIGNMENT_CENTER, 21.0 * u, s, Color(0.62, 0.78, 1.0, 0.7 * a))
		x += 21.0 * u
	s = maxi(8, roundi(14.0 * u))
	for i in rows.size():
		var p := _line(i)
		var wide := f.get_string_size(rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
		draw_string(f, p + Vector2(-wide / 2.0, 5.0 * u), rows[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(1, 1, 1, (0.92 if i == at else 0.42) * a))
		if i == at:
			for side: float in [-1.0, 1.0]:
				var star := PackedVector2Array()
				for k in 8:
					star.append(p + Vector2(side * (wide / 2.0 + 18.0 * u), 0.0) + Vector2.from_angle(k * PI / 4.0) * (6.0 if k % 2 == 0 else 1.3) * u)
				draw_colored_polygon(star, Color(1, 1, 1, 0.85 * a))

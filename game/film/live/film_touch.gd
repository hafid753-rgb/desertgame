class_name FilmTouch
extends Control
## The hands on a phone's glass. On the left half the thumb has a stick wherever it lands; on the right half it turns the view, and in its corner lie the few things he can do: thin
## rings, faint as the stars, each with its sign drawn in lines. Two fingers on the right half go nearer or farther. (film_play.gd makes it where there is a touch screen; touch=1: tests)

const STICK := 56.0                  ## so far the thumb goes from the middle to a full run (points of the screen, not pixels)
const BIG := 37.0
const SMALL := 26.0
const FAR := 100.0                   ## the small ones lie so far from the big one's middle
const EDGE := Vector2(66.0, 62.0)    ## the big one's middle, from the corner
const FAINT := 0.26
const WORDS := {"attack": "strike", "dodge": "roll, hold: guard", "special": "ride", "lock": "look at one", "element": "faster", "jump": "jump"}

var play: Control
var stick_by := -1                   ## the finger on the stick
var from := Vector2.ZERO
var to := Vector2.ZERO
var stick_a := 0.0
var looks := {}                      ## fingers that turn the view: which -> where
var down := {}                       ## which finger -> which button
var here := {}                       ## button -> how far it is there
var lit := {}                        ## button -> how bright a touch has made it
var words := 0.0                     ## how far the words beside them are there


func _init(p: Control) -> void:
	play = p
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


## one point of the screen in pixels
func u() -> float:
	return maxf(DisplayServer.screen_get_scale(), 1.0) if play.A.get("touch", "") == "" else size.y / 390.0


## where it may draw: not under the camera's island, not under the line at the foot
func _safe() -> Rect2:
	var r := Rect2(Vector2.ZERO, size)
	var s := DisplayServer.get_display_safe_area()
	var w := Vector2(DisplayServer.screen_get_size())
	if play.A.has("touch") or s.size.x <= 0 or w.x <= 0.0 or (Vector2(s.size) - w).length() < 1.0:
		return r
	var k := size / w
	return r.intersection(Rect2(Vector2(s.position) * k, Vector2(s.size) * k))


func _free() -> bool:
	return play.running and not play.dark and not play.holding and not (play.menu and play.menu.on)


func _walks() -> bool:
	return play.state == 2 and play.hero != null and not play.hero.player.is_dead()


func _rides() -> bool:
	return _walks() and play.hero.player.state == Player.State.SURF


## which buttons there are now
func _wanted() -> Array[String]:
	var out: Array[String] = []
	if not _free():
		return out
	out.append("pause")
	if not _walks():
		return out
	var fight: bool = not play.hero.foes.all.is_empty()
	out.append_array(["element", "jump", "special"] if _rides() else ["attack", "dodge", "jump", "special", "sign"])
	if fight:
		out.append("lock")
	elif not _rides():
		out.append("act")
	return out


func _at(b: String) -> Vector2:
	var s := _safe()
	var k := u()
	var big := s.end - EDGE * k
	match b:
		"attack", "element":
			return big
		"dodge":
			return big + Vector2.from_angle(deg_to_rad(183.0)) * FAR * k
		"jump":
			return big + Vector2.from_angle(deg_to_rad(216.0)) * FAR * k
		"special":
			return big + Vector2.from_angle(deg_to_rad(249.0)) * FAR * k
		"sign":
			return big + Vector2.from_angle(deg_to_rad(282.0)) * FAR * k
		"lock", "act":
			return big + Vector2.from_angle(deg_to_rad(265.0)) * (FAR + 62.0) * k
	return Vector2(s.end.x - 34.0 * k, s.position.y + 30.0 * k)                   # the two strokes of the pause


func _wide(b: String) -> float:
	return (BIG if b in ["attack", "element"] else 17.0 if b == "pause" else SMALL) * u()


# ---------------------------------------------------------------- the fingers
func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed and not t.canceled:
			_lands(t.index, t.position)
		else:
			_leaves(t.index)
		get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		_goes(e as InputEventScreenDrag)
		get_viewport().set_input_as_handled()


func _lands(i: int, p: Vector2) -> void:
	if play.menu and play.menu.on:
		play.menu.touched(p)
		return
	for b in _wanted():
		if p.distance_to(_at(b)) < _wide(b) + 9.0 * u():
			down[i] = b
			lit[b] = 1.0
			if b == "pause":
				play._pause()
			else:
				GameInput.press(b)
			return
	if not _walks():
		play.stand_up()
	if p.x < size.x * 0.45:
		if stick_by < 0:
			stick_by = i
			from = p
			to = p
	else:
		looks[i] = p


func _goes(e: InputEventScreenDrag) -> void:
	if e.index == stick_by:
		to = e.position
		var most := STICK * u()
		if to.distance_to(from) > most * 1.35:                                   # the stick's middle comes along with a thumb that goes on
			from = to + (from - to).limit_length(most * 1.35)
	elif looks.has(e.index):
		if looks.size() == 2:
			var other: Vector2 = looks.values()[0] if looks.keys()[1] == e.index else looks.values()[1]
			var was: float = (looks[e.index] as Vector2).distance_to(other)
			play.want_dist = clampf(play.want_dist * was / maxf(e.position.distance_to(other), 1.0), 2.0, 9.0)
		else:
			GameInput.add_look((e.position - (looks[e.index] as Vector2)) / u())
		looks[e.index] = e.position


func _leaves(i: int) -> void:
	if i == stick_by:
		stick_by = -1
	looks.erase(i)
	if down.has(i):
		if down[i] != "pause":
			GameInput.release(down[i])
		down.erase(i)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:      # (somebody rings: no finger is down any more)
		for i: int in down.keys() + looks.keys() + [stick_by]:
			_leaves(i)


## how the thumb pushes: to the right, away from the lens
func push() -> Vector2:
	if stick_by < 0:
		return Vector2.ZERO
	var v := (to - from) / (STICK * u())
	v = v.limit_length(1.0) if v.length() > 0.12 else Vector2.ZERO
	return Vector2(v.x, -v.y)


# ---------------------------------------------------------------- what is seen of it
func step(dt: float) -> void:
	var want := _wanted()
	for b: String in ["attack", "dodge", "jump", "special", "sign", "lock", "act", "element", "pause"]:
		here[b] = move_toward(here.get(b, 0.0), 1.0 if b in want else 0.0, dt * (3.0 if b in want else 5.0))
		lit[b] = 1.0 if b in down.values() else move_toward(lit.get(b, 0.0), 0.0, dt * 3.5)
	stick_a = move_toward(stick_a, 1.0 if stick_by >= 0 and _walks() else 0.0, dt * 5.0)
	words = play.signs.modulate.a if play.signs and play.sign_ in ["ride", "fight", "boost"] else 0.0
	if _free():
		var p := push()
		GameInput.touch_move = Vector2(p.x, -p.y)
	else:
		GameInput.touch_move = Vector2.ZERO
	queue_redraw()


func _draw() -> void:
	var k := u()
	if stick_a > 0.0:
		var most := STICK * k
		draw_arc(from, most, 0.0, TAU, 64, Color(1, 1, 1, 0.20 * stick_a), 1.3 * k, true)
		draw_circle(from + (to - from).limit_length(most), 19.0 * k, Color(1, 1, 1, 0.20 * stick_a), true, -1.0, true)
	for b: String in here:
		if here[b] <= 0.0:
			continue
		var c := Color(1, 1, 1, here[b] * lerpf(FAINT, 0.95, lit[b]))
		var m := _at(b)
		var r := _wide(b)
		if b != "pause":
			draw_circle(m, r, Color(0.0, 0.004, 0.02, 0.22 * here[b]), true, -1.0, true)
			draw_arc(m, r, 0.0, TAU, 64, c, 1.3 * k, true)
		_sign_of(b, m, r / 26.0, c, 1.6 * k)
		if words > 0.0 and WORDS.has(b) and (play.sign_ == "fight") == (b in ["attack", "dodge", "lock"]) and (play.sign_ != "ride" or b == "special"):
			var f := ThemeDB.fallback_font
			var s := roundi(11.0 * k)
			var word: String = "get off" if b == "special" and play.sign_ == "boost" else WORDS[b]
			var w := f.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x
			draw_string(f, m + Vector2(-r - w - 7.0 * k, 4.0 * k) if b != "attack" else m + Vector2(-w / 2.0, -r - 6.0 * k), word, HORIZONTAL_ALIGNMENT_LEFT, -1, s, Color(1, 1, 1, words * 1.6))


## its sign, in lines. s: one unit of it (the ring round it has 26)
func _sign_of(b: String, m: Vector2, s: float, c: Color, w: float) -> void:
	var line := func(p: Array) -> void:
		var q := PackedVector2Array()
		for v: Vector2 in p:
			q.append(m + v * s)
		draw_polyline(q, c, w, true)
	match b:
		"attack":                                                            # the way of a cut, thick in its middle
			var q := PackedVector2Array()
			for i in 25:
				q.append(m + (Vector2.from_angle(lerpf(-2.75, -0.05, i / 24.0)) * 12.5 + Vector2(-0.5, 5.5)) * s)
			for i in 25:
				var t := 1.0 - i / 24.0
				q.append(m + (Vector2.from_angle(lerpf(-2.75, -0.05, t)) * (12.5 - 3.4 * sin(PI * t)) + Vector2(-0.5, 5.5)) * s)
			draw_colored_polygon(q, c)
		"dodge":                                                             # once round
			draw_arc(m, 9.5 * s, -0.4, 4.6, 40, c, w, true)
			line.call([Vector2(4.6, -11.6), Vector2(9.2, -4.0), Vector2(1.2, -5.0)])
		"jump":
			line.call([Vector2(-8.5, 1.0), Vector2(0.0, -8.0), Vector2(8.5, 1.0)])
			line.call([Vector2(-6.0, 8.0), Vector2(6.0, 8.0)])
		"special":                                                           # the sword, flat over the sand
			line.call([Vector2(-12.0, -3.0), Vector2(8.0, -3.0), Vector2(13.0, -4.6)])
			line.call([Vector2(-7.0, -6.6), Vector2(-7.0, 0.6)])
			var q := []
			for i in 21:
				q.append(Vector2(-12.0 + 1.2 * i, 7.0 + 1.9 * sin(i * 0.9)))
			line.call(q)
		"element":                                                           # faster
			for x: float in [-7.0, 1.0]:
				line.call([Vector2(x, -8.0), Vector2(x + 7.0, 0.0), Vector2(x, 8.0)])
		"sign":                                                              # a flame
			var q := []
			for i in 33:
				var t := i / 32.0 * TAU
				q.append(Vector2(8.2 * sin(t) * pow(sin(t * 0.5), 1.5), 3.0 - 12.5 * cos(t) * (0.55 + 0.45 * cos(t * 0.5) * cos(t * 0.5)) - 0.5))
			line.call(q)
		"lock":
			draw_circle(m, 2.6 * s, c, true, -1.0, true)
			for i in 4:
				var a := Vector2.from_angle(PI / 4.0 + i * PI / 2.0)
				line.call([a * 7.0, a * 12.0])
		"act":                                                               # a drop of water, or a star
			if play.sign_ == "drink":
				var q := []
				for i in 33:
					var t := i / 32.0 * TAU
					q.append(Vector2(8.0 * sin(t) * pow(sin(t * 0.5), 1.4), 1.0 - 10.5 * cos(t)))
				line.call(q)
			else:
				var q := PackedVector2Array()
				for i in 8:
					q.append(m + Vector2.from_angle(i * PI / 4.0 - PI / 2.0) * (11.0 if i % 2 == 0 else 2.6) * s)
				draw_colored_polygon(q, c)
		"pause":
			for x: float in [-4.5, 4.5]:
				line.call([Vector2(x, -8.0), Vector2(x, 8.0)])

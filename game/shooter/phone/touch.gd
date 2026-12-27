class_name PhoneTouch
extends CanvasLayer
## The shooter's controls under two thumbs. Left: a stick that begins where
## the thumb lands; pushed to its rim he sprints. Right: the thumb looks
## about, and the buttons lie round where it rests; the fire button looks too
## while it is held. They fill the hero's own `ctl`, as the keys do.
const REACH := 58.0                    # the stick's radius (the display is 592 high)
const TURN := 0.0052                   # radians a point
var hero: ShooterHero
var _pad: Control
var _stick := -1                       # finger
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _eye := -1
var _held := {}                        # finger -> button
var _aim := false
var _turned := Vector2.ZERO
var _roll := Vector2.ZERO
var _tapped := {}                      # button -> ticks it still counts as pressed
var _off := Vector4.ZERO               # what the notch and the rounded corners take: left, top, right, bottom

## from the right lower corner; radius
const BUTTONS := {
	"fire": [Vector2(-112, -150), 47.0], "aim": [Vector2(-212, -92), 35.0], "jump": [Vector2(-60, -254), 33.0], "drop": [Vector2(-52, -62), 33.0],
	"roll": [Vector2(-134, -44), 27.0], "reload": [Vector2(-214, -186), 28.0], "strike": [Vector2(-156, -258), 27.0], "swap": [Vector2(-60, -340), 27.0], "cover": [Vector2(-300, -140), 36.0],
}


func _ready() -> void:
	layer = 5
	_pad = Control.new()
	_pad.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.draw.connect(_draw_pad)
	add_child(_pad)
	hero.touch = self


func _notch() -> void:
	var w := Vector2(DisplayServer.window_get_size())
	var a := DisplayServer.get_display_safe_area()
	if w.x < 1.0 or a.size.x < 1:
		return
	var k := _pad.size.x / w.x
	_off = Vector4(maxf(a.position.x, 0.0), 0.0, maxf(w.x - a.end.x, 0.0), maxf(w.y - a.end.y, 0.0)) * k
	_off = _off.clampf(0.0, 80.0)


func _place(b: String) -> Vector2:
	return _pad.size - Vector2(_off.z, _off.w) + (BUTTONS[b][0] as Vector2)


func _shown(b: String) -> bool:
	if hero.state == "DRIVE":
		return b in ["cover", "jump"]
	if b == "cover":
		return hero.hint != "" or hero.state in ["MOVE", "COVER"]
	return true


func _hit(p: Vector2) -> String:
	var best := ""
	var bd := 1.25
	for b: String in BUTTONS:
		if not _shown(b):
			continue
		var d := p.distance_to(_place(b)) / float(BUTTONS[b][1])
		if d < bd:
			bd = d
			best = b
	return best


func _input(e: InputEvent) -> void:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_down(t.index, t.position)
		else:
			_up(t.index)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		if d.index == _stick:
			_at = d.position
			var v := _at - _from
			if v.length() > REACH * 1.5:                   # (the stick follows a thumb that wanders)
				_from = _at - v.normalized() * REACH * 1.5
		elif d.index == _eye or _held.get(d.index, "") in ["fire", "aim"]:
			_turned += d.relative


func _down(f: int, p: Vector2) -> void:
	var b := _hit(p)
	if b != "":
		_held[f] = b
		if b == "aim":
			_aim = not _aim
		elif b == "roll":
			_roll = _move().normalized() if _move().length() > 0.3 else Vector2(0, 1)
		_tapped[b] = 3
	elif p.x < _pad.size.x * 0.45:
		if _stick < 0:
			_stick = f
			_from = p
			_at = p
	elif _eye < 0:
		_eye = f


func _up(f: int) -> void:
	if f == _stick:
		_stick = -1
	elif f == _eye:
		_eye = -1
	_held.erase(f)


func _notification(what: int) -> void:
	if what in [NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED]:
		_stick = -1
		_eye = -1
		_held.clear()


func _move() -> Vector2:
	if _stick < 0:
		return Vector2.ZERO
	var v := (_at - _from) / REACH
	v = v.limit_length(1.0)
	return Vector2(v.x, -v.y) if v.length() > 0.12 else Vector2.ZERO


## What the hero reads instead of the keys, once a step.
func fill(ctl: Dictionary) -> void:
	var mv := _move()
	var on := func(b: String) -> bool: return _held.values().has(b) or int(_tapped.get(b, 0)) > 0
	# (the PC's keys know only all or nothing; a stick pushed a little walks)
	ctl["walk"] = false
	ctl["sprint"] = mv.length() > 0.97 and mv.y > 0.5 and _stick >= 0 and (_at - _from).length() > REACH * 1.12 and not _aim
	ctl["move"] = mv if mv == Vector2.ZERO else mv.normalized() * (1.0 if mv.length() > 0.55 else 0.5)
	if hero.state in ["DRIVE", "CLIMB"] or hero.dead:
		_aim = false
	ctl["aim"] = _aim
	ctl["fire"] = on.call("fire") and hero.state != "DRIVE"
	for b in ["cover", "jump", "drop", "reload", "strike", "swap"]:
		ctl[b] = on.call(b)
	ctl["light"] = false
	ctl["weapon"] = 0
	ctl["roll"] = _roll
	_roll = Vector2.ZERO
	ctl["look"] = _turned * TURN * (0.55 if _aim else 1.0)
	_turned = Vector2.ZERO
	for b: String in _tapped.keys():
		_tapped[b] -= 1
		if _tapped[b] <= 0:
			_tapped.erase(b)


func _process(_delta: float) -> void:
	_notch()
	visible = not hero.dead
	_pad.queue_redraw()


func _draw_pad() -> void:
	var c := _pad
	var ink := Color(1.0, 0.97, 0.92, 0.72)
	if _stick >= 0:
		c.draw_circle(_from, REACH, Color(0, 0, 0, 0.16))
		c.draw_arc(_from, REACH, 0, TAU, 48, Color(ink, 0.34), 1.6, true)
		var v := (_at - _from).limit_length(REACH * 1.18)
		c.draw_circle(_from + v, 23.0, Color(1.0, 0.97, 0.92, 0.42 if v.length() < REACH * 1.12 else 0.75))
	else:
		var rest := Vector2(120.0 + _off.x, c.size.y - 128.0 - _off.w)
		c.draw_arc(rest, REACH * 0.8, 0, TAU, 48, Color(ink, 0.16), 1.6, true)
		c.draw_circle(rest, 16.0, Color(ink, 0.12))
	for b: String in BUTTONS:
		if not _shown(b):
			continue
		var p := _place(b)
		var r: float = BUTTONS[b][1]
		var lit := _held.values().has(b) or (b == "aim" and _aim) or (b == "cover" and hero.hint != "")
		c.draw_circle(p, r, Color(1.0, 0.95, 0.86, 0.30) if lit else Color(0.03, 0.03, 0.035, 0.30))
		c.draw_arc(p, r, 0, TAU, 40, Color(ink, 0.85 if lit else 0.36), 1.6, true)
		_sign(c, b, p, r * 0.44, ink)


## Plain drawn signs, no pictures.
func _sign(c: Control, b: String, p: Vector2, s: float, k: Color) -> void:
	var w := 2.4
	match b:
		"fire":
			var a := PackedVector2Array([p + Vector2(-s * 0.32, s), p + Vector2(-s * 0.32, -s * 0.25), p + Vector2(0, -s), p + Vector2(s * 0.32, -s * 0.25), p + Vector2(s * 0.32, s)])
			c.draw_colored_polygon(a, k)
			c.draw_line(p + Vector2(-s * 0.42, s * 0.62), p + Vector2(s * 0.42, s * 0.62), Color(0, 0, 0, 0.5), 1.6)
		"aim":
			c.draw_arc(p, s * 0.72, 0, TAU, 32, k, w, true)
			for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
				c.draw_line(p + d * s * 0.35, p + d * s * 1.1, k, w, true)
		"jump":
			c.draw_polyline(PackedVector2Array([p + Vector2(-s * 0.8, s * 0.1), p + Vector2(0, -s * 0.7), p + Vector2(s * 0.8, s * 0.1)]), k, w, true)
			c.draw_line(p + Vector2(0, -s * 0.6), p + Vector2(0, s * 0.8), k, w, true)
		"drop":
			c.draw_polyline(PackedVector2Array([p + Vector2(-s * 0.8, -s * 0.35), p + Vector2(0, s * 0.4), p + Vector2(s * 0.8, -s * 0.35)]), k, w, true)
			c.draw_line(p + Vector2(-s * 0.8, s * 0.8), p + Vector2(s * 0.8, s * 0.8), k, w, true)
		"roll", "reload":
			var from := 0.5 if b == "reload" else -2.6
			c.draw_arc(p, s * 0.78, from, from + 4.9, 28, k, w, true)
			var e := p + Vector2.from_angle(from + 4.9) * s * 0.78
			var t := Vector2.from_angle(from + 4.9 + PI * 0.5)
			var n := Vector2.from_angle(from + 4.9)
			c.draw_colored_polygon(PackedVector2Array([e + t * s * 0.55, e + n * s * 0.38, e - n * s * 0.38]), k)
			if b == "roll":
				c.draw_circle(p, s * 0.2, k)
		"strike":
			c.draw_line(p + Vector2(-s * 0.8, s * 0.8), p + Vector2(s * 0.8, -s * 0.8), k, w + 1.0, true)
			c.draw_line(p + Vector2(-s * 0.75, s * 0.15), p + Vector2(-s * 0.1, s * 0.75), k, w, true)
		"swap":
			for d in [-1.0, 1.0]:
				var y: float = d * s * 0.36
				c.draw_line(p + Vector2(-s * 0.8, y), p + Vector2(s * 0.8, y), k, w, true)
				c.draw_line(p + Vector2(d * s * 0.8, y), p + Vector2(d * s * 0.4, y - s * 0.34), k, w, true)
		"cover":
			# a hand's palm: to take, to open, to get in, to lean on a wall
			c.draw_rect(Rect2(p + Vector2(-s * 0.5, -s * 0.1), Vector2(s, s * 0.85)), k, true)
			for i in 4:
				c.draw_line(p + Vector2(-s * 0.4 + i * s * 0.27, -s * 0.1), p + Vector2(-s * 0.4 + i * s * 0.27, -s * (0.75 if i in [1, 2] else 0.55)), k, s * 0.2)
			c.draw_line(p + Vector2(s * 0.5, s * 0.35), p + Vector2(s * 0.85, -s * 0.05), k, s * 0.22)

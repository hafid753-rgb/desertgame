class_name ShooterTouch
extends CanvasLayer
## The shooter's controls on a touch screen: a stick under the left thumb (past
## its rim he sprints), a drag anywhere on the right half looks about, buttons
## do what the keys do. FIRE and AIM can be dragged to look while they are held.
## ShooterHero._read_input() asks read() once a tick; a tap shorter than a tick
## is kept until it has been read.

## name -> [label, offset from the bottom right corner, radius]; "aim" stays on
const BUTTONS := {
	"fire": ["FIRE", Vector2(-135, -150), 66.0],
	"aim": ["AIM", Vector2(-290, -105), 48.0],
	"jump": ["JUMP", Vector2(-75, -300), 42.0],
	"reload": ["LOAD", Vector2(-185, -290), 40.0],
	"strike": ["HIT", Vector2(-290, -225), 40.0],
	"cover": ["USE", Vector2(-405, -90), 42.0],
	"drop": ["DUCK", Vector2(-400, -195), 36.0],
	"weapon": ["GUN", Vector2(-75, -400), 36.0],
	"light": ["LAMP", Vector2(-170, -385), 32.0],
}
const RIM := 85.0
const SPRINT := 1.35               # of the rim
const LOOK := 0.0048               # radians a pixel of the 1280 x 720 canvas
const LOOK_AIMED := 0.0026

var hero: ShooterHero
var aiming := false
var _canvas: Control
var _font: Font
var _fingers := {}                 # finger -> "stick", "look" or a button
var _held := {}
var _tapped := {}
var _from := Vector2.ZERO
var _at := Vector2.ZERO
var _gun := 0
var _stats := ""                   # (a test build: he tells us what it says)


static func wanted() -> bool:
	return OS.has_feature("mobile") or OS.get_cmdline_user_args().has("touch")


func _ready() -> void:
	layer = 11
	_font = ThemeDB.fallback_font
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_controls)
	add_child(_canvas)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_fingers.clear()
		_held.clear()
		_tapped.clear()


func place(b: String) -> Vector2:
	return _canvas.size + (BUTTONS[b][1] as Vector2)


func _button_at(p: Vector2) -> String:
	for b: String in BUTTONS:
		if p.distance_to(place(b)) <= float(BUTTONS[b][2]) * 1.12:
			return b
	return ""


func _input(e: InputEvent) -> void:
	if hero == null:
		return
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if t.pressed:
			_down(t.index, t.position)
		else:
			_up(t.index)
	elif e is InputEventScreenDrag:
		var d := e as InputEventScreenDrag
		match String(_fingers.get(d.index, "")):
			"stick":
				_at = d.position
			"look", "fire", "aim":
				hero.cam.add_look(d.relative * (LOOK_AIMED if aiming else LOOK))


func _down(finger: int, p: Vector2) -> void:
	if hero.dead:
		if p.distance_to(_canvas.size * Vector2(0.5, 0.72)) < 110.0:
			get_tree().reload_current_scene()
		return
	var b := _button_at(p)
	if b != "":
		_fingers[finger] = b
		_held[b] = true
		_tapped[b] = true
		if b == "aim":
			aiming = not aiming
		elif b == "weapon":
			_gun = _gun % 3 + 1
	elif p.x < _canvas.size.x * 0.45 and not _fingers.values().has("stick"):
		_fingers[finger] = "stick"
		_from = p
		_at = p
	else:
		_fingers[finger] = "look"


func _up(finger: int) -> void:
	_held.erase(_fingers.get(finger, ""))
	_fingers.erase(finger)


func stick() -> Vector2:
	if not _fingers.values().has("stick"):
		return Vector2.ZERO
	var v := (_at - _from) / RIM
	return Vector2(v.x, -v.y) if v.length() > 0.14 else Vector2.ZERO


## Into the hero's controls, over what the keys gave.
func read(ctl: Dictionary) -> void:
	var s := stick()
	if s != Vector2.ZERO:
		ctl["move"] = s.limit_length(1.0)
		if s.length() > SPRINT and s.y > 0.4:
			ctl["sprint"] = true
	for b in ["fire", "jump", "reload", "strike", "cover", "drop", "light"]:
		if _held.has(b) or _tapped.has(b):
			ctl[b] = true
	if aiming:
		ctl["aim"] = true
	if _tapped.has("weapon"):
		ctl["weapon"] = _gun
	_tapped.clear()


func _process(_dt: float) -> void:
	_canvas.queue_redraw()
	if Engine.get_process_frames() % 20 == 0:
		_stats = "%d fps   %d MB free, %d MB video" % [Engine.get_frames_per_second(), int(OS.get_memory_info()["available"]) >> 20, int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)) >> 20]
		if OS.get_cmdline_user_args().has("stats"):
			print("[phone] ", _stats, "  textures %d MB, buffers %d MB, %d triangles, %d draws, tick %.1f ms" % [int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED)) >> 20, int(Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED)) >> 20, int(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)), int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)), Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])


func _draw_controls() -> void:
	if hero == null:
		return
	var c := _canvas
	c.draw_string(_font, Vector2(24, c.size.y - 12), _stats, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.6))
	if hero.dead:
		var m := c.size * Vector2(0.5, 0.72)
		c.draw_circle(m, 70.0, Color(0, 0, 0, 0.45))
		_word("AGAIN", m, 24, Color.WHITE)
		return
	var on := _fingers.values().has("stick")
	var o := _from if on else Vector2(170, c.size.y - 170)
	c.draw_circle(o, RIM, Color(0, 0, 0, 0.16))
	c.draw_arc(o, RIM, 0.0, TAU, 48, Color(1, 1, 1, 0.35), 2.0, true)
	c.draw_circle(o + ((_at - _from).limit_length(RIM * SPRINT) if on else Vector2.ZERO), 34.0, Color(1, 1, 1, 0.35))
	for b: String in BUTTONS:
		var lit: bool = _held.has(b) or (b == "aim" and aiming)
		var r := float(BUTTONS[b][2])
		c.draw_circle(place(b), r, Color(0.85, 0.35, 0.2, 0.45) if lit else Color(0, 0, 0, 0.28))
		c.draw_arc(place(b), r, 0.0, TAU, 40, Color(1, 1, 1, 0.45), 2.0, true)
		_word(BUTTONS[b][0], place(b), 20 if r > 45.0 else 15, Color(1, 1, 1, 0.9))


func _word(t: String, at: Vector2, size: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	_canvas.draw_string(_font, at + Vector2(-w.x * 0.5, size * 0.36), t, HORIZONTAL_ALIGNMENT_LEFT, -1, size, col)

class_name ShooterHud
extends CanvasLayer
## Crosshair (opens with the spread), hit marker (red on a kill), ammo and
## reserve, a red edge when hurt, raiders left, a line of text for events.

var hero: ShooterHero
var main: Node
var mission: Breakdown         # the pickup and how far it is mended
var _canvas: Control
var _marker := 0.0
var _marker_kill := false
var _hurt := 0.0
var _edge: GradientTexture2D
var _msg := ""
var _msg_t := 0.0
var _msg_col := Color.WHITE
var _font: Font


func _ready() -> void:
	_canvas = Control.new()
	_canvas.set_anchors_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_canvas.draw.connect(_draw_hud)
	add_child(_canvas)
	_font = ThemeDB.fallback_font
	hero.shot.connect(func(hit: bool, killed: bool, head: bool) -> void:
		if hit:
			_marker = 0.22
			_marker_kill = killed
		if killed and mission == null:
			announce("HEADSHOT" if head else "ENEMY DOWN", Color(1.0, 0.86, 0.66), 0.9))
	hero.weapon_changed.connect(func(title: String, how: String) -> void: announce(title + ("  ·  " + how if how != "" else ""), Color(1.0, 0.95, 0.88), 1.4))
	hero.hurt.connect(func(_a: float) -> void: _hurt = minf(1.0, _hurt + 0.35))
	hero.no_room.connect(func() -> void: announce("NO ROOM TO GET OUT", Color(1, 0.85, 0.6), 1.2))
	hero.died.connect(func() -> void: announce("YOU DIED", Color(0.9, 0.25, 0.2), 99.0))


func announce(text: String, col: Color = Color.WHITE, secs: float = 1.8) -> void:
	_msg = text
	_msg_t = secs
	_msg_col = col


func _process(delta: float) -> void:
	_marker = maxf(0.0, _marker - delta)
	_hurt = maxf(0.0, _hurt - delta * 0.8)
	_msg_t = maxf(0.0, _msg_t - delta)
	_canvas.queue_redraw()


func _draw_hud() -> void:
	var c := _canvas
	var sz := c.size
	var mid := sz * 0.5
	# hurt: red at the edges
	var hp := 1.0 - hero.health / 100.0
	var red := clampf(maxf(_hurt, hp * 0.6), 0.0, 1.0)
	if red > 0.02:
		if _edge == null:
			_edge = GradientTexture2D.new()
			_edge.width = 256
			_edge.height = 256
			_edge.fill = GradientTexture2D.FILL_RADIAL
			_edge.fill_from = Vector2(0.5, 0.5)
			_edge.fill_to = Vector2(1.0, 1.0)
			_edge.gradient = Gradient.new()
			_edge.gradient.offsets = PackedFloat32Array([0.0, 0.50, 0.72, 1.0])
			_edge.gradient.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 0.38), Color(1, 1, 1, 1)])
		c.draw_texture_rect(_edge, Rect2(Vector2.ZERO, sz), false, Color(0.42, 0.012, 0.0, red * 0.85))
	var driving := hero.state == "DRIVE" and hero.vehicle.phase == "seat"
	var hint := hero.hint.trim_prefix("E    ") if Phone.on else hero.hint          # (the hand on the display lights up instead)
	if hint != "":
		c.draw_string(_font, Vector2(1, mid.y + 131), hint, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 20, Color(0, 0, 0, 0.6))
		c.draw_string(_font, Vector2(0, mid.y + 130), hint, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 20, Color(1, 0.96, 0.9, 0.95))
	if not hero.dead and hero.state != "DRIVE":
		# crosshair
		var aim := hero.aim_w
		var gap := lerpf(22.0, 7.0, aim) + hero._spread * 14.0
		var ln := 8.0
		var cc := Color(1, 1, 1, lerpf(0.45, 0.95, aim))
		var sh := Color(0, 0, 0, 0.5 * cc.a)
		for d in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			c.draw_line(mid + d * gap + Vector2(1, 1), mid + d * (gap + ln) + Vector2(1, 1), sh, 2.0)
			c.draw_line(mid + d * gap, mid + d * (gap + ln), cc, 2.0)
		c.draw_circle(mid, 1.6, cc)
		if _marker > 0.0:
			var mc := Color(0.95, 0.2, 0.15) if _marker_kill else Color(1, 1, 1)
			mc.a = clampf(_marker / 0.22, 0.0, 1.0)
			var r0 := 9.0
			var r1 := 17.0
			for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
				var n := (d as Vector2).normalized()
				c.draw_line(mid + n * r0, mid + n * r1, mc, 2.5)
	# ammo, bottom right
	var ammo_txt := "%d" % hero.ammo
	var res_txt := "/ %d" % hero.reserve
	var name_txt := hero.rifle.title
	if driving:
		var car: DrivenPickup = hero.vehicle.car
		ammo_txt = "%d" % roundi(car.speed_kmh())
		res_txt = "km/h"
		name_txt = "%s    Shift all gears  ·  Space handbrake  ·  F lights  ·  E get out" % ("R" if car.gear < 0 else str(car.gear))
		if Phone.on:
			name_txt = "R" if car.gear < 0 else str(car.gear)
	var base := Vector2(sz.x * 0.5 + 170.0 if Phone.on else sz.x - 60, sz.y - 44)          # (the thumbs lie over the corners)
	c.draw_string(_font, base + Vector2(-110, 0), ammo_txt, HORIZONTAL_ALIGNMENT_RIGHT, 90, 32, Color(1, 0.96, 0.9, 0.92))
	c.draw_string(_font, base + Vector2(-14, 0), res_txt, HORIZONTAL_ALIGNMENT_LEFT, 90, 17, Color(0.9, 0.86, 0.8, 0.7))
	c.draw_string(_font, base + Vector2(-664, 24), name_txt, HORIZONTAL_ALIGNMENT_RIGHT, 700, 14, Color(0.9, 0.86, 0.8, 0.8))
	if hero._reload_t >= 0.0:
		c.draw_string(_font, base + Vector2(-150, -44), "RELOADING", HORIZONTAL_ALIGNMENT_RIGHT, 200, 16, Color(1, 0.85, 0.55))
	# health bar, bottom left
	var hb := Rect2(sz.x * 0.5 - 200.0 if Phone.on else 40.0, sz.y - 48, 180, 4)
	var weak := 0.40 if hero.health > 99.0 else 0.95           # (whole, it needs no attention)
	c.draw_rect(hb.grow(1), Color(0, 0, 0, 0.35 * weak))
	c.draw_rect(Rect2(hb.position, Vector2(hb.size.x * clampf(hero.health / 100.0, 0, 1), hb.size.y)), Color(0.95, 0.9, 0.82, weak))
	if hero.state == "COVER":
		c.draw_string(_font, Vector2(hb.position.x, sz.y - 66), "IN COVER" + (" · LOW" if hero.cover_low else " · HIGH"), HORIZONTAL_ALIGNMENT_LEFT, 300, 14, Color(0.9, 0.86, 0.8, 0.8))
	if mission:
		_draw_mission(sz)
	# raiders left, top
	elif main and main.has_method("alive_raiders"):
		var left: int = main.alive_raiders()
		var line := "RAIDERS  %d" % left
		if main.has_method("alive_zombies") and not main.zombies.is_empty():
			line = ("%s     ZOMBIES  %d" % [line, main.alive_zombies()]) if not main.raiders.is_empty() else "ZOMBIES  %d" % main.alive_zombies()
		elif main.raiders.is_empty():
			line = ""
		if left == 0 and main.has_method("alive_zombies") and main.alive_zombies() == 0:
			line = ""
		c.draw_string(_font, Vector2(0, 42), line, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 15, Color(1, 0.95, 0.88, 0.7))
	if _msg_t > 0.0:
		var a := clampf(_msg_t * 3.0, 0.0, 1.0)
		var col := Color(_msg_col, a)
		var y := sz.y * 0.215 if mission else mid.y + 78.0          # (under the mission's line, clear of him and of the crosshair)
		c.draw_string(_font, Vector2(1, y + 1), _msg, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 19, Color(0, 0, 0, a * 0.5))
		c.draw_string(_font, Vector2(0, y), _msg, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 19, col)


## The breakdown: what there is to do, and how far the mechanic is.
func _draw_mission(sz: Vector2) -> void:
	var c := _canvas
	var m := mission
	var line := ""
	match m.phase:
		"wave":
			line = "KEEP THEM OFF THE MECHANIC"
		"mended":
			line = "THE PICKUP RUNS"
		"rush":
			line = "DON'T LET THEM TAKE IT"
		"away":
			line = "STOP THEM"
	if line == "":
		return
	c.draw_string(_font, Vector2(1, 47), line, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 18, Color(0, 0, 0, 0.5))
	c.draw_string(_font, Vector2(0, 46), line, HORIZONTAL_ALIGNMENT_CENTER, sz.x, 18, Color(1, 0.95, 0.88, 0.95))
	if m.phase == "wave":
		var r := Rect2(sz.x * 0.5 - 130, 60, 260, 7)
		c.draw_rect(r.grow(2), Color(0, 0, 0, 0.45))
		c.draw_rect(Rect2(r.position, Vector2(r.size.x * m.progress, r.size.y)), Color(1.0, 0.72, 0.32))

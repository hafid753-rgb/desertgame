extends Node
## Tech demo recording (scripted tour of the journey demo):
##   godot --path . --write-movie demo.avi --fixed-fps 30 --resolution 1280x720 res://tools/tech_demo.tscn
## Movie Maker renders every frame at a fixed time step, so the simulation is
## exact however slow the machine renders.

var j: Node3D
var p: Player
var rig: CameraRig
var cam: Camera3D
var t: JourneyTerrain
var title: Label
var sub: Label
var _cam_driver: Callable = Callable()


func _ready() -> void:
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _wait(0.2)
	p = j.player
	rig = j.camera_rig
	cam = rig.camera
	t = j.terrain
	j.hud.visible = false
	j.director.enabled = false
	j.day_night.paused = true
	_build_titles()
	if "oasis_only" in OS.get_cmdline_user_args():
		await _oasis_section()
	else:
		await _tour()
	get_tree().quit()


## Re-recordable oasis section (identical to stage 7 of the tour).
func _oasis_section() -> void:
	j.day_night.skip_to(0.66)
	var oc := j.world.oasis_center as Vector3
	_place(oc.x + 2, oc.z + 15, 0.0)
	_caption("The oasis", "painterly palms and acacias, turquoise water")
	await _orbit(oc + Vector3(0, 1.0, 0), 22.0, 6.0, 1.2, 2.6, 6.0)
	await _dolly(oc + Vector3(14, 2.2, 6), oc + Vector3(9, 1.4, 2), oc + Vector3(0, 0.5, 0), oc + Vector3(-4, 2.0, -3), 3.5)


func _process(_delta: float) -> void:
	if _cam_driver.is_valid():
		_cam_driver.call()


# --- helpers ----------------------------------------------------------------------

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, false).timeout


func _build_titles() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	title = Label.new()
	sub = Label.new()
	for l in [title, sub]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.anchor_left = 0.0
		l.anchor_right = 1.0
		l.add_theme_color_override("font_color", Color(1.0, 0.95, 0.86))
		l.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.05, 0.85))
		l.modulate.a = 0.0
		layer.add_child(l)
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_constant_override("outline_size", 8)
	title.anchor_top = 0.78
	title.anchor_bottom = 0.86
	sub.add_theme_font_size_override("font_size", 22)
	sub.add_theme_constant_override("outline_size", 6)
	sub.anchor_top = 0.87
	sub.anchor_bottom = 0.93


func _caption(a: String, b: String = "", hold: float = 3.0) -> void:
	title.text = a
	sub.text = b
	var tw := create_tween()
	tw.tween_property(title, "modulate:a", 1.0, 0.5)
	tw.parallel().tween_property(sub, "modulate:a", 1.0, 0.5)
	tw.tween_interval(hold)
	tw.tween_property(title, "modulate:a", 0.0, 0.6)
	tw.parallel().tween_property(sub, "modulate:a", 0.0, 0.6)


func _place(x: float, z: float, yaw: float) -> void:
	p.reset_motion()
	p.global_position = Vector3(x, t.height(x, z) + 0.3, z)
	p.rotation.y = yaw
	p.reset_physics_interpolation()


func _ground(x: float, z: float, up: float = 0.0) -> Vector3:
	return Vector3(x, t.height(x, z) + up, z)


## Free camera: interpolate position and look target over `seconds`.
func _dolly(from: Vector3, to: Vector3, look_a: Vector3, look_b: Vector3, seconds: float) -> void:
	rig.set_process(false)
	var start := Time.get_ticks_msec()
	var elapsed := [0.0]
	_cam_driver = func() -> void:
		elapsed[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(elapsed[0] / seconds, 0.0, 1.0))
		cam.global_position = from.lerp(to, k)
		cam.look_at(look_a.lerp(look_b, k))
	await _wait(seconds)
	_cam_driver = Callable()


## Orbit a point with the free camera.
func _orbit(center: Vector3, radius: float, height: float, a0: float, a1: float, seconds: float, follow_node: Node3D = null) -> void:
	rig.set_process(false)
	var elapsed := [0.0]
	_cam_driver = func() -> void:
		elapsed[0] += get_process_delta_time()
		var k := clampf(elapsed[0] / seconds, 0.0, 1.0)
		var c := follow_node.global_position + Vector3(0, 1.0, 0) if follow_node else center
		var a := lerpf(a0, a1, k)
		cam.global_position = c + Vector3(cos(a) * radius, height, sin(a) * radius)
		cam.look_at(c)
	await _wait(seconds)
	_cam_driver = Callable()


## Gameplay camera behind the boy.
func _chase(yaw: float, pitch: float, dist: float) -> void:
	_cam_driver = Callable()
	rig.follow = p
	rig.yaw = yaw
	rig.pitch = pitch
	rig.distance = dist
	rig.focus = p.global_position + Vector3(0, rig.height, 0)
	rig.set_process(true)


func _press(action: String) -> void:
	GameInput.press(action)
	await _wait(0.05)
	GameInput.release(action)


## The best slip face nearby for a fast run: the largest drop over the next
## 30 m to the north, starting steep.
func _find_face(c: Vector2, r: float) -> Vector3:
	var best := Vector3(c.x, 0, c.y)
	var bs := -1.0
	for x in range(int(c.x - r), int(c.x + r), 4):
		for z in range(int(c.y - r), int(c.y + r), 4):
			var n := t.normal_at(x, z)
			var slope := rad_to_deg(acos(n.y))
			if n.z > -0.3 or slope < 22.0 or slope > 35.0:
				continue
			var drop := t.height(x, z) - minf(t.height(x, z - 15), t.height(x, z - 30))
			if drop > bs:
				bs = drop
				best = Vector3(x, t.height(x, z), z)
	return best


# --- the tour -----------------------------------------------------------------------

func _tour() -> void:
	# 1. morning over the dune sea
	print("TOUR stage 1")
	j.day_night.skip_to(0.3)
	_place(10, 470, 0.0)
	_caption("NORTH", "a journey through the Mauritanian Sahara  ·  tech demo")
	await _dolly(_ground(60, 560, 38), _ground(14, 478, 4), _ground(-20, 380, 0), p.global_position + Vector3(0, 1, 0), 6.0)

	# the boy: draped daraa, hawli, takouba
	_caption("The boy", "a poncho with the daraa's embroidery and woven bands; hawli, serwal, babouches; a CC0 two-handed takouba", 3.0)
	await _orbit(Vector3.ZERO, 2.6, 0.45, -2.5, -0.65, 5.0, p)   # sweep across his front (he faces -Z)

	# 2. footprints on the reg
	print("TOUR stage 2")
	_caption("Real sand deformation", "footprints press into the sand; subtle on firm flats")
	_chase(0.6, -0.2, 3.8)
	GameInput.touch_move = Vector2(0, -0.6)
	await _wait(4.0)
	GameInput.touch_move = Vector2.ZERO
	var here := p.global_position
	await _dolly(here + Vector3(2.2, 1.3, 1.5), here + Vector3(1.4, 1.0, 4.0), here + Vector3(0, 0, 1.0), here + Vector3(0, 0, 3.5), 3.0)

	# 3. surfing a slip face
	print("TOUR stage 3")
	var face := _find_face(Vector2(-60, 400), 90.0)
	var top := face + Vector3(0, 0, 3.5)
	_place(top.x, top.z, 0.0)
	await _wait(0.6)
	_caption("Sword surfing", "the takouba hovers 50 cm up on a spring-damper field; it glows while it carries him")
	_chase(0.0, -0.22, 4.6)
	var fn := t.normal_at(top.x, top.z)
	p.ground_vel = Vector3(fn.x, 0, fn.z).normalized() * 3.0
	await _press("special")
	GameInput.touch_move = Vector2(0, -0.9)
	await _wait(1.6)
	for k in 5:
		GameInput.touch_move = Vector2(0.38 if k % 2 == 0 else -0.38, -0.9)
		await _wait(0.7)
	GameInput.touch_move = Vector2(0, -0.5)
	print("TOUR wake points ", j.spray._pts.size(), " speed ", p.surf.speed(), " state ", p.state_name())
	await _press("jump")
	await _wait(1.4)
	GameInput.touch_move = Vector2.ZERO
	await _wait(1.0)

	# 4. the carved trail
	print("TOUR stage 4")
	_caption("Carving", "turn radius v\u00b2/a: the keel's grip limits it; skids cost speed; the field's cushion grooves the sand")
	var trail_at := p.global_position
	await _dolly(trail_at + Vector3(4, 4, 8), trail_at + Vector3(-3, 6, 14), trail_at + Vector3(0, 0, 3), trail_at + Vector3(0, 0, 8), 4.0)
	await _press("special")

	# 5. the buried ksar
	print("TOUR stage 5")
	j.day_night.skip_to(0.42)
	var k0 := j.world.empty_ksar_center as Vector3
	_place(k0.x + 6, k0.z + 26, 0.0)
	_caption("An empty ksar", "wind-deposited sand, angle-of-repose relaxation: ramps onto the roofs")
	_chase(0.4, -0.25, 5.0)
	GameInput.touch_move = Vector2(0, -0.8)
	await _wait(4.5)
	GameInput.touch_move = Vector2.ZERO
	await _orbit(Vector3.ZERO, 9.0, 4.0, 0.5, 2.2, 4.0, p)

	# 6. the Adrar escarpment
	print("TOUR stage 6")
	j.day_night.skip_to(0.55)
	_place(30, -12, 0.0)
	_caption("The Adrar escarpment", "sandstone strata, ledges and talus")
	await _dolly(_ground(-10, 25, 6), _ground(45, 10, 3), _ground(0, -30, 12), _ground(32, -24, 6), 4.0)
	_chase(0.3, -0.15, 4.5)
	GameInput.touch_move = Vector2(0, -0.9)
	await _wait(4.0)
	GameInput.touch_move = Vector2.ZERO

	# 7. the oasis
	print("TOUR stage 7")
	j.day_night.skip_to(0.66)
	var oc := j.world.oasis_center as Vector3
	_place(oc.x + 2, oc.z + 15, 0.0)
	_caption("The oasis", "painterly palms and acacias, turquoise water")
	await _orbit(oc + Vector3(0, 1.0, 0), 22.0, 6.0, 1.2, 2.6, 6.0)
	await _dolly(oc + Vector3(14, 2.2, 6), oc + Vector3(9, 1.4, 2), oc + Vector3(0, 0.5, 0), oc + Vector3(-4, 2.0, -3), 3.5)

	# 8. sunset surf
	# 7b. climbing a house of the living ksar
	print("TOUR stage 7b")
	var best := {}
	for hh in (j.terrain.layout["ksars"][1]["houses"] as Array):
		if not bool(hh.get("fallen", false)) and (best.is_empty() or float(hh["h"]) > float(best["h"])):
			best = hh
	if not best.is_empty():
		j.day_night.skip_to(0.66)
		var hx := float(best["x"])
		var hz := float(best["z"]) + float(best["d"]) * 0.5 + 1.4
		_place(hx, hz, 0.0)
		_caption("Climbing", "push into a wall to grab it; mantle over the top", 3.0)
		_chase(0.3, -0.12, 5.2)
		await _wait(0.5)
		GameInput.touch_move = Vector2(0, -1.0)
		var mantled := false
		for k in 80:
			await _wait(0.1)
			if p.state_name() == "MANTLE":
				mantled = true
			elif mantled:
				break
		GameInput.touch_move = Vector2.ZERO
		print("TOUR climb state ", p.state_name(), " mantled ", mantled, " y ", p.global_position.y)
		await _wait(1.2)
		await _orbit(Vector3.ZERO, 6.5, 2.5, -2.3, -0.9, 3.0, p)

	print("TOUR stage 8")
	var face2 := _find_face(Vector2(30, -300), 90.0)
	var top2 := face2 + Vector3(0, 0, 1.0)   # start on the face itself, not the flat above the brink
	_place(top2.x, top2.z, 0.0)
	j.day_night.skip_to(0.728)
	_caption("Golden hour", "warm low sun through a thin volumetric haze")
	_chase(0.0, -0.2, 5.0)   # steer down the fall line (yaw 0.5 sent him across the face and he stalled)
	var fn2 := t.normal_at(top2.x, top2.z)
	p.ground_vel = Vector3(fn2.x, 0, fn2.z).normalized() * 3.0
	await _wait(0.3)
	await _press("special")
	GameInput.touch_move = Vector2(0, -0.9)
	await _wait(1.4)
	for k in 4:
		GameInput.touch_move = Vector2(-0.35 if k % 2 == 0 else 0.35, -0.9)
		await _wait(0.8)
		j.day_night.skip_to(j.day_night.time + 0.002)
	GameInput.touch_move = Vector2.ZERO
	await _press("special")

	# 9. night: the jinn
	print("TOUR stage 9")
	j.day_night.skip_to(0.88)
	var nz := Vector2(40, -150)
	_place(nz.x, nz.y, 0.0)
	_caption("Night", "stars wheel around the Pole Star; the jinn hunt")
	await _dolly(_ground(nz.x, nz.y + 6, 2.0), _ground(nz.x, nz.y + 4, 1.6), _ground(nz.x, nz.y - 40, 12.0), _ground(nz.x, nz.y - 20, 3.0), 3.5)
	j.director.enabled = false
	var fwd := Vector3(0, 0, -1)
	var shade: Jinn = j.director._spawn("shade")
	shade.global_position = _ground(nz.x + 0.6, nz.y - 2.6)
	var walker: Jinn = j.director._spawn("walker")
	walker.global_position = _ground(nz.x - 2.5, nz.y - 6.0)
	_chase(0.25, -0.2, 4.6)
	await _wait(0.8)
	await _press("lock")
	await _wait(0.4)
	# parry -> counter
	_caption("Parry, then counter", "guard in the last instant: the jinn reels, the blade answers", 2.5)
	shade.force_attack("swipe")
	await _wait(shade.telegraph_time("swipe") - 0.08)
	GameInput.press("dodge")
	await _wait(0.4)
	GameInput.release("dodge")
	for k in 3:
		await _press("attack")
		await _wait(0.42)
	await _wait(0.6)
	# roll through the tall walker's lunge
	if is_instance_valid(walker):
		_caption("Roll", "through the lunge: the roll's invulnerable frames", 2.2)
		walker.global_position = _ground(p.global_position.x - 1.0, p.global_position.z - 4.0)
		walker.force_attack("lunge")
		await _wait(walker.telegraph_time("lunge") - 0.02)
		GameInput.touch_move = Vector2(1, 0)
		await _press("dodge")
		await _wait(0.6)
		GameInput.touch_move = Vector2.ZERO
	# charged heavy blow
	_caption("Charged blow", "hold to wind the oversized takouba up, release to bring it down", 2.5)
	await _press("lock")
	await _press("lock")
	GameInput.press("attack")
	await _wait(1.0)
	GameInput.release("attack")
	await _wait(1.0)
	for k in 6:
		await _press("attack")
		await _wait(0.42)
	await _wait(0.8)
	# a pack: three shades share one attack token; the rest hold a ring
	_caption("A pack, one at a time", "an attack token: one jinn strikes, the others circle and wait their turn", 3.0)
	var pack: Array[Jinn] = []
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		var sj: Jinn = j.director._spawn("shade")
		sj.global_position = _ground(p.global_position.x + cos(a) * 6.0, p.global_position.z + sin(a) * 6.0)
		pack.append(sj)
	_chase(0.6, -0.42, 7.5)
	await _wait(2.2)
	var t_end := 9.0
	var tt := 0.0
	while tt < t_end:
		var acted := false
		for sj in pack:
			if not is_instance_valid(sj) or sj.is_dead():
				continue
			if sj.state == Jinn.S.TELEGRAPH and sj.state_time >= sj.telegraph_time(sj.current) - 0.1:
				p.look_at(Vector3(sj.global_position.x, p.global_position.y, sj.global_position.z))
				GameInput.press("dodge")
				await _wait(0.35)
				GameInput.release("dodge")
				for c in 2:
					await _press("attack")
					await _wait(0.4)
				tt += 1.15
				acted = true
				break
		if not acted:
			await _wait(0.05)
			tt += 0.05
	print("TOUR fight stats ", p.stats, " kills ", j.director.jinn_kills, " hp ", p.hp)
	for jj in j.director._active:
		if is_instance_valid(jj) and not jj.is_dead():
			jj._die()
	await _wait(1.0)

	# 10. the well: drink, rest until dawn
	print("TOUR stage 10")
	var well: Well = null
	for w in j.world.wells:
		if w.working:
			well = w
	var wp := well.global_position + Vector3(0, 0, 1.9)
	_place(wp.x, wp.z, 0.0)
	_caption("The well", "drink, save, rest by the lantern until dawn")
	_chase(0.6, -0.25, 4.0)
	await _wait(1.0)
	await _press("act")
	await _wait(3.5)
	_cam_driver = Callable()
	await _orbit(Vector3.ZERO, 6.0, 2.5, 0.6, 1.8, 4.0, p)
	await _wait(1.0)

	# end
	print("TOUR end")
	_caption("NORTH", "Godot 4.7 · Forward+ · baked barchan dunes · GPU sand deformation", 3.0)
	await _dolly(well.global_position + Vector3(6, 3, 8), well.global_position + Vector3(10, 18, 30),
		well.global_position + Vector3(0, 1, 0), well.global_position + Vector3(0, 6, -80), 4.5)

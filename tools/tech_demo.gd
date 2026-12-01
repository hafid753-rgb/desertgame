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
var speedo: Label
var _speedo_on := false
var _top_speed := 0.0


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
	elif "speed_only" in OS.get_cmdline_user_args():
		j.day_night.skip_to(0.67)
		await _speed_section()
		await _wait(0.5)
	elif "surf_only" in OS.get_cmdline_user_args():
		j.day_night.skip_to(0.67)
		await _surf_section(true)
		await _wait(0.5)
		await _env_section()
	elif "fight_only" in OS.get_cmdline_user_args():
		await _night_fight()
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
	if _speedo_on and p:
		var kmh := p.surf.v3.length() * 3.6 if p.hovering() else Combat.flat(p.velocity).length() * 3.6
		_top_speed = maxf(_top_speed, kmh)
		speedo.text = "%d km/h%s" % [roundi(kmh), "  BOOST" if p.surf.boosting() else ""]
	if OS.has_environment("MESH_WATCH") and p:
		for mi in j.find_children("*", "MeshInstance3D", true, false):
			var m := (mi as MeshInstance3D).mesh
			if m is ImmediateMesh and m.get_surface_count() > 0:
				var bb := (m as ImmediateMesh).get_aabb()
				var far := maxf(absf(bb.position.distance_to(p.global_position)), absf(bb.end.distance_to(p.global_position)))
				if bb.size.length() > 25.0 or far > 40.0:
					print("MESHWATCH f%d %s parent %s size %s far %.1f" % [Engine.get_process_frames(), mi.name, mi.get_parent().name, bb.size, far])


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
	speedo = Label.new()
	speedo.add_theme_font_size_override("font_size", 40)
	speedo.add_theme_constant_override("outline_size", 8)
	speedo.add_theme_color_override("font_color", Color(1.0, 0.95, 0.86))
	speedo.add_theme_color_override("font_outline_color", Color(0.15, 0.08, 0.05, 0.85))
	speedo.anchor_left = 0.74
	speedo.anchor_right = 0.98
	speedo.anchor_top = 0.05
	speedo.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speedo.visible = false
	layer.add_child(speedo)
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

	await _surf_section()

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

	await _night_fight()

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


# --- 9. night fight: a reactive fighter ---------------------------------------

## The boy fights like a player would: watch every tell, guard in the last
## 0.1 s before a blow or a fireball lands (= parry), punish the staggered
## jinn, otherwise close in and press with the combo.
var _bot_counter := 0
var _bot_foe: Jinn = null


func _night_fight() -> void:
	print("TOUR stage 9")
	j.day_night.skip_to(0.88)
	var nz := Vector2(40, -150)
	_place(nz.x, nz.y, 0.0)
	_caption("Night", "stars wheel around the Pole Star; the jinn hunt")
	await _dolly(_ground(nz.x, nz.y + 6, 2.0), _ground(nz.x, nz.y + 4, 1.6), _ground(nz.x, nz.y - 40, 12.0), _ground(nz.x, nz.y - 20, 3.0), 3.5)
	j.director.enabled = false
	_chase(0.25, -0.2, 4.6)
	# parry -> counter
	var shade: Jinn = j.director._spawn("shade")
	shade.global_position = _ground(p.global_position.x + 0.6, p.global_position.z - 2.6)
	_caption("Parry, then counter", "guard in the last instant: the jinn reels, the blade answers", 2.5)
	await _wait(0.5)
	shade.force_attack("swipe")
	await _fight([shade], 6.0)
	# roll through the tall walker's lunge
	var walker: Jinn = j.director._spawn("walker")
	walker.global_position = _ground(p.global_position.x - 1.0, p.global_position.z - 4.0)
	await _wait(0.3)
	_caption("Roll", "through the lunge: the roll's invulnerable frames", 2.2)
	walker.force_attack("lunge")
	await _wait(walker.telegraph_time("lunge") - 0.14)
	GameInput.touch_move = Vector2(1, 0)
	await _press("dodge")
	await _wait(0.7)
	GameInput.touch_move = Vector2.ZERO
	_caption("Charged blow", "hold to wind the oversized takouba up, release to bring it down", 2.5)
	await _fight([walker], 9.0, true)
	# a pack: three shades share one attack token; the rest hold a ring
	_caption("A pack, one at a time", "an attack token: one jinn strikes, the others circle and wait their turn", 3.0)
	var pack: Array = []
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		var sj: Jinn = j.director._spawn("shade")
		sj.global_position = _ground(p.global_position.x + cos(a) * 6.0, p.global_position.z + sin(a) * 6.0)
		pack.append(sj)
	_chase(0.6, -0.42, 7.5)
	await _fight(pack, 14.0)
	print("TOUR fight stats ", p.stats, " kills ", j.director.jinn_kills, " hp ", p.hp)
	for jj in j.director._active:
		if is_instance_valid(jj) and not jj.is_dead():
			jj._die()
	GameInput.touch_move = Vector2.ZERO
	await _wait(1.0)


## Seconds until the earliest blow lands on the boy, and who throws it.
func _next_threat() -> Array:
	var best := 99.0
	var src: Node3D = null
	for jj in get_tree().get_nodes_in_group("jinn"):
		var jn := jj as Jinn
		if jn == null or jn.is_dead() or jn.state != Jinn.S.TELEGRAPH or jn.current == "fireball":
			continue
		var atk: Dictionary = jn.attacks[jn.current]
		var d := Combat.flat(jn.global_position - p.global_position).length()
		if d > float(atk["range"]) + 2.5 and jn.current != "lunge":
			continue
		var rem := jn.telegraph_time(jn.current) - jn.state_time
		if jn.current == "lunge":
			rem += maxf(0.0, d - 1.8) / float(atk.get("dash_speed", 14.0))
		if rem < best:
			best = rem
			src = jn
	for fb in get_tree().get_nodes_in_group("fireball"):
		var f := fb as Node3D
		var d := f.global_position.distance_to(p.global_position + Vector3(0, 0.9, 0)) - Fireball.HIT_RADIUS
		var rem := d / Fireball.SPEED
		if rem < best:
			best = rem
			src = f
	return [best, src]


func _face(at: Vector3) -> void:
	var to := Combat.flat(at - p.global_position)
	if to.length() > 0.05:
		p.rotation.y = Combat.yaw_for(to)


func _steer(dir: Vector3) -> void:
	var f := Combat.flat(-cam.global_basis.z).normalized()
	var r := Combat.flat(cam.global_basis.x).normalized()
	dir = Combat.flat(dir).normalized()
	GameInput.touch_move = Vector2(dir.dot(r), -dir.dot(f)) if dir.length() > 0.1 else Vector2.ZERO


func _fight(foes: Array, seconds: float, heavy_opener: bool = false) -> void:
	var t_end := seconds
	var tt := 0.0
	var guard_t := -1.0
	var swing_cd := 0.0
	var heavy_done := not heavy_opener
	while tt < t_end:
		var alive: Array = foes.filter(func(x): return is_instance_valid(x) and not x.is_dead())
		if alive.is_empty() or p.is_dead():
			break
		var th := _next_threat()
		var rem: float = th[0]
		var src: Node3D = th[1]
		if guard_t >= 0.0:
			guard_t += get_physics_process_delta_time()
			if src:
				_face(src.global_position)
			if (p.guard_absorbed and guard_t > 0.22) or guard_t > 0.7:
				GameInput.release("dodge")
				guard_t = -1.0
				if p.counter_window > 0.0:
					_bot_counter = 4
		elif rem <= 0.1 and (p.state == Player.State.MOVE or p.state == Player.State.ATTACK and p.state_time > 0.3):
			GameInput.touch_move = Vector2.ZERO
			if src:
				_face(src.global_position)
			GameInput.press("dodge")
			guard_t = 0.0
		else:
			# offense: punish the staggered first, else the nearest
			var foe: Jinn = null
			var bd := 1e9
			for x in alive:
				var d := Combat.flat(x.global_position - p.global_position).length() - (6.0 if x.state == Jinn.S.STAGGER else 0.0)
				if d < bd:
					bd = d
					foe = x
			# duel framing: the camera swings behind the boy toward the foe
			# (keeps the giant walker from walling off the shot)
			if foes.size() == 1:
				rig.lock_target = foe
			var dist := Combat.flat(foe.global_position - p.global_position).length()
			# the takouba really reaches ~1.3 m (swept blade): close in first
			var reach := 0.65 + foe.radius
			swing_cd -= get_physics_process_delta_time()
			var safe := rem > 0.75 or _bot_counter > 0 or foe.state == Jinn.S.STAGGER
			if dist > reach and safe:
				_steer(foe.global_position - p.global_position)
			elif dist > reach + 2.5:
				_steer(foe.global_position - p.global_position)
			else:
				GameInput.touch_move = Vector2.ZERO
				if safe and swing_cd <= 0.0 and (p.state == Player.State.MOVE or p.state == Player.State.ATTACK):
					_face(foe.global_position)
					if not heavy_done and foe.state != Jinn.S.TELEGRAPH:
						heavy_done = true
						GameInput.press("attack")
						await _wait(0.9)
						GameInput.release("attack")
						swing_cd = 0.6
					else:
						GameInput.press("attack")
						await get_tree().physics_frame
						GameInput.release("attack")
						swing_cd = 0.2
						_bot_counter = maxi(0, _bot_counter - 1)
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	GameInput.touch_move = Vector2.ZERO
	rig.lock_target = null
	if guard_t >= 0.0:
		GameInput.release("dodge")
	print("TOUR fight %.1fs alive %d parries %d hits %d" % [tt, foes.filter(func(x): return is_instance_valid(x) and not x.is_dead()).size(), p.stats["parries"], p.stats["hits_taken"]])


## 3. surfing a slip face (also recordable alone: -- surf_only)
func _surf_section(showcase: bool = false) -> void:
	print("TOUR stage 3")
	var face := _find_face(Vector2(-60, 400), 90.0)
	var top := face + Vector3(0, 0, 3.5)
	_place(top.x, top.z, 0.0)
	await _wait(0.6)
	if showcase:
		_caption("The boy", "poncho daraa embroidered at the neck, tagelmust, leather sandals, amulet and bangles")
		# sweep across his front (models face -Z)
		var f := -p.global_basis.z
		var af := atan2(f.z, f.x)
		await _orbit(p.global_position + Vector3(0, 0.85, 0), 2.3, 0.2, af - 1.3, af + 1.1, 5.5, p)
	_caption("Sword surfing", "the takouba hovers 50 cm up on a spring-damper field; it glows while it carries him")
	# camera (and so the stick's "forward") down the fall line of the face
	var fn := t.normal_at(face.x, face.z)
	var dn := Vector3(fn.x, 0, fn.z).normalized()
	_chase(atan2(-dn.x, -dn.z), -0.22, 4.6)
	p.ground_vel = dn * 3.0
	await _press("special")
	GameInput.touch_move = Vector2(0, -0.9)
	await _wait(1.6 if not showcase else 2.8)
	_log_surf("straight")
	if showcase:
		_caption("Speed", "above 6 m/s the blade paints a streak of light; the sand cloud rolls up behind")
	for k in 5:
		GameInput.touch_move = Vector2(0.38 if k % 2 == 0 else -0.38, -0.9) if not showcase else Vector2(0.2 if k % 2 == 0 else -0.2, -1.0)
		await _wait(0.7)
		_log_surf("carve %d" % k)
	GameInput.touch_move = Vector2(0, -0.5)
	print("TOUR wake points ", j.spray._pts.size(), " speed ", p.surf.speed(), " state ", p.state_name())
	await _press("jump")
	await _wait(1.4)
	GameInput.touch_move = Vector2.ZERO
	await _wait(1.0)



func _log_surf(tag: String) -> void:
	var n := t.normal_at(p.global_position.x, p.global_position.z)
	var down := Vector3(n.x, 0, n.z).normalized()
	print("SURF %-8s spd %.1f slope %.0f deg  heading.down %.2f ride %.2f load %.2f" % [tag, p.surf.speed(), rad_to_deg(acos(clampf(n.y, -1, 1))), p.surf.heading.dot(down), p.surf.ride, p.surf.hover_load], " dir.down %.2f yaw %.2f" % [p._move_vector().normalized().dot(down), rig.yaw], " vel ", p.surf.v3)


## The painterly environment (owner's paintings): palette-knife rock, brush
## tuft trees and scrub, rectangular-dab cumulus.
func _env_section() -> void:
	print("TOUR env")
	GameInput.touch_move = Vector2.ZERO
	j.day_night.skip_to(0.68)
	# escarpment
	var ex := 30.0
	var ez := 4.0
	_place(ex, ez, 0.0)
	await _wait(0.3)
	_caption("Painted rock", "palette-knife strokes: flat planes, light breaking along the stroke edges, purple shadow")
	var g := _ground(ex, ez)
	await _dolly(g + Vector3(-9, 2.5, 7), g + Vector3(7, 3.5, 5), g + Vector3(-4, 7, -14), g + Vector3(3, 6, -14), 6.0)
	# the nearest painted acacia
	var tree: Node3D = null
	var best := INF
	for c in j.world.get_children():
		if c is Node3D and c.has_meta("tuft_count") and int(c.get_meta("tuft_count")) > 80:
			var d := (c as Node3D).global_position.distance_to(Vector3(0, 0, 300))
			if d < best:
				best = d
				tree = c
	if tree:
		var tp := tree.global_position
		_place(tp.x + 4.5, tp.z + 3.0, 0.0)
		await _wait(0.3)
		_caption("Painted trees", "brush-stroke tufts: dark inside, sunlit tips, blue-teal shade; painted bark plates")
		await _orbit(tp + Vector3(0, 2.4, 0), 8.0, 0.6, 0.2, 1.9, 7.0)
	# clouds from a dune crest
	var cx := 25.0
	var cz := 395.0
	_place(cx, cz, 0.0)
	await _wait(0.3)
	_caption("Painted sky", "cumulus built from rectangular brush dabs: pink-white tops, lavender undersides")
	var c0 := _ground(cx, cz) + Vector3(0, 2.0, 0)
	await _dolly(c0, c0 + Vector3(0, 0.3, 0), c0 + Vector3(150, 22, -90), c0 + Vector3(40, 24, -170), 7.0)
	print("TOUR env end")


## 120 km/h: down the steepest face on the fall line, then the takouba's
## boost. The speed is pure physics: gravity along the slope, thrust 14 m/s^2,
## air drag c v^2 and the cushion; the speedo reads the board's |v|.
func _speed_section() -> void:
	print("TOUR speed")
	var face := _find_face(Vector2(-60, 400), 90.0)
	var top := face + Vector3(0, 0, 3.5)
	_place(top.x, top.z, 0.0)
	await _wait(0.5)
	var fn := t.normal_at(face.x, face.z)
	var dn := Vector3(fn.x, 0, fn.z).normalized()
	_chase(atan2(-dn.x, -dn.z), -0.16, 5.2)
	p.ground_vel = dn * 4.0
	speedo.visible = true
	_speedo_on = true
	_caption("120 km/h", "gravity down the slip face, then the takouba's boost: 14 m/s\u00b2 against drag c\u00b7v\u00b2")
	await _press("special")
	GameInput.touch_move = Vector2(0, -1.0)
	await _wait(1.0)
	await _press("element")          # BOOST
	await _wait(2.6)
	_log_surf("boosted")
	for k in 4:
		GameInput.touch_move = Vector2(0.22 if k % 2 == 0 else -0.22, -1.0)
		await _wait(0.8)
	GameInput.touch_move = Vector2(0, -0.7)
	await _press("jump")
	await _wait(1.6)
	GameInput.touch_move = Vector2.ZERO
	await _wait(1.0)
	print("TOUR top speed %.0f km/h" % _top_speed)
	_speedo_on = false
	speedo.visible = false

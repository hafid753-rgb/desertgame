extends "res://tools/tech_demo.gd"
## Systems showcase (final video of the combat/cities/traversal pass). The
## boy is driven through the REAL controls (GameInput) by a bot, so every
## system shown is the shipping code: surf physics, swept blade hits,
## flinches, the Fire sign, LimboAI jinn, the ink crawlers, the kasbah town.
##   godot --path . --write-movie showcase.avi --fixed-fps 30 res://tools/showcase.tscn

var fade: ColorRect


func _ready() -> void:
	seed(7)          # one reproducible take
	# black before the first frame: nothing (the HUD, the default camera) shows
	var fl := CanvasLayer.new()
	fl.layer = 60
	add_child(fl)
	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 1)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.add_child(fade)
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
	# `-- only=crawlers,duel` renders chosen sections (previews)
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("only="):
			only = a.substr(5)
	var on := func(n: String) -> bool: return only == "" or n in only.split(",")
	if on.call("kasbah"):
		await _kasbah()
	if on.call("surf"):
		await _surf()
	if on.call("town"):
		await _town()
	if on.call("gait"):
		await _gait()
	if on.call("crawlers"):
		await _crawlers()
	if on.call("duel"):
		await _duel()
	if on.call("ending"):
		await _ending()
	get_tree().quit()


func _fade(to: float, s: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", to, s)
	await _wait(s)


# 1. the kasbah and its town
func _kasbah() -> void:
	j.day_night.skip_to(0.66)
	var cc: Vector3 = j.world.citadel_center()
	_place(cc.x + 40, cc.z - 60, 0.0)
	_orbit(cc + Vector3(0, 9, 0), 52.0, 14.0, -2.2, -1.2, 8.4)
	await _wait(0.4)                # the orbit camera owns the frame first
	_fade(0.0, 1.0)
	_caption("The kasbah", "a town climbing its hill, mud brick on eroded sandstone")
	await _wait(8.0)
	await _fade(1.0, 0.5)


# 2. 120 km/h on real surf physics
func _surf() -> void:
	j.day_night.skip_to(0.67)
	var face := _find_face(Vector2(-60, 400), 90.0)
	var top := face + Vector3(0, 0, 3.5)
	_place(top.x, top.z, 0.0)
	await _wait(0.3)
	var fn := t.normal_at(face.x, face.z)
	var dn := Vector3(fn.x, 0, fn.z).normalized()
	_chase(atan2(-dn.x, -dn.z), -0.16, 5.2)
	p.ground_vel = dn * 4.0
	_fade(0.0, 0.5)
	_caption("120 km/h", "gravity, a boost against air drag, the blade's own light")
	await _press("special")
	GameInput.touch_move = Vector2(0, -1.0)
	await _wait(1.0)
	await _press("element")
	await _wait(2.6)
	for k in 4:
		GameInput.touch_move = Vector2(0.22 if k % 2 == 0 else -0.22, -1.0)
		await _wait(0.8)
	GameInput.touch_move = Vector2.ZERO
	await _wait(1.0)
	await _fade(1.0, 0.5)


# 2b. the lowland ksar and its town (OpenCastle's planner): over the roofs,
# then the boy walks the market street up to the gate
func _town() -> void:
	j.day_night.skip_to(0.68)
	var tp: TownPlanner = j.world.town
	var c: Vector3 = j.world.town_center()
	var m := _ground(tp.market.x, tp.market.y)
	var gp: Vector2 = tp.ksar["gp"]
	var gate := _ground(gp.x, gp.y)
	var mid := (c + m) * 0.5
	_place(m.x, m.z, 0.0)
	_orbit(mid + Vector3(0, 4, 0), 62.0, 30.0, PI * 0.55, PI * 1.05, 8.0)
	await _wait(0.2)
	_fade(0.0, 0.6)
	_caption("A lowland ksar", "laid out by OpenCastle's planner: walls, agadir, mosque, market, courtyard houses")
	await _wait(7.8)
	await _fade(1.0, 0.4)
	# the market street, on foot, toward the gate
	var to_gate := Combat.flat(gate - m).normalized()
	var start := m - to_gate * 6.0
	_place(start.x, start.z, Combat.yaw_for(to_gate))
	_chase(Combat.yaw_for(to_gate), -0.12, 4.6)
	await _wait(0.3)
	_fade(0.0, 0.5)
	var tt := 0.0
	while tt < 6.5 and Combat.flat(gate - p.global_position).length() > 9.0:
		_steer(gate - p.global_position)
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	GameInput.touch_move = Vector2.ZERO
	await _wait(0.8)
	await _fade(1.0, 0.5)


## Stick at a fraction of full deflection toward a world direction, through
## the frame the player reads it in (the rig's yaw, whatever the camera does).
func _steer_k(dir: Vector3, k: float) -> void:
	var local := Basis(Vector3.UP, rig.yaw).inverse() * Combat.flat(dir).normalized()
	GameInput.touch_move = Vector2(local.x, local.z) * k


## A free camera tracking the boy from a fixed world offset (side-on).
func _track(offset: Vector3, look_up: float) -> void:
	rig.set_process(false)
	_cam_driver = func() -> void:
		var c := p.global_position
		cam.global_position = c + offset
		cam.look_at(c + Vector3(0, look_up, 0))


func _drive(dir: Vector3, k: float, seconds: float) -> void:
	var tt := 0.0
	while tt < seconds:
		_steer_k(dir, k)
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()


# 2b. weight: a walk, a run, a hard turn, a stop, a glance and a cut (side
# tracking shot so the lean, the planted feet and the prints read)
func _gait() -> void:
	j.day_night.skip_to(0.7)
	var base := _clear_spot(Vector3(40, 0, -110))
	_place(base.x, base.z, 0.0)
	p.stamina = p.max_stamina
	# side-on from +x, low, so the feet and the lean read (he runs along -z)
	rig.yaw = 0.0
	_track(Vector3(4.6, 0.9, 0.0), 0.75)
	await _wait(0.3)
	_fade(0.0, 0.5)
	_caption("Weight", "inertialized clips, feet pinned where they land, a body that leans into its speed")
	await _wait(1.6)
	var fwd := Vector3(0, 0, -1)
	await _drive(fwd, 0.28, 2.6)                       # walk
	await _drive(fwd, 1.0, 2.2)                        # run
	await _drive(Vector3(-1, 0, -0.35), 1.0, 1.1)      # hard turn
	await _drive(Vector3(-0.2, 0, -1), 1.0, 0.9)
	GameInput.touch_move = Vector2.ZERO                # brake
	await _wait(1.4)
	# a shade off to his left: he glances, draws and cuts
	var w: Jinn = j.director._spawn("shade")
	w.ai_enabled = false
	var at := p.global_position + Combat.flat(-p.global_basis.z).normalized().rotated(Vector3.UP, 1.0) * 3.4
	w.global_position = _ground(at.x, at.z)
	w.target = p
	await _wait(1.6)
	var tt := 0.0
	while tt < 2.0 and Combat.flat(w.global_position - p.global_position).length() > 1.5:
		_steer_k(w.global_position - p.global_position, 0.5)
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	GameInput.touch_move = Vector2.ZERO
	_face(w.global_position)
	await _wait(0.3)
	await _press("attack")
	await _wait(1.0)
	await _press("attack")
	await _wait(1.6)
	w._die()
	await _wait(1.0)
	await _fade(1.0, 0.5)
	_cam_driver = Callable()


# 3. the abandoned ksar: crawlers, one at a time (their own AI; the boy
# answers each leap: roll and punish, or the Fire sign to break the crouch)
func _crawlers() -> void:
	j.day_night.skip_to(0.69)
	var k0: Dictionary = t.layout["ksars"][0]
	var kc := Vector3(float(k0["center"][0]), 0, float(k0["center"][1]))
	# open sand south of the walls, with nothing standing between the side
	# camera (+x, 8 m) and the fight
	var spot := _clear_spot(kc + Vector3(0, 0, -32))
	_place(spot.x, spot.z, 0.0)
	var cr: Array = []
	for c in j.crawlers:
		if is_instance_valid(c):
			cr.append(c)
			# the others wait far off (they sleep beyond 40 m)
			(c as InkCrawler).place(_ground(kc.x + 200.0, kc.z, 0.4))
	# side-on and high: the leaps cross the frame, never the lens
	_chase(PI * 0.5, -0.42, 8.0)
	_fade(0.0, 0.5)
	_caption("Ink crawlers", "procedural legs; they throw themselves at you")
	for i in mini(2, cr.size()):
		var c: InkCrawler = cr[i]
		if i > 0:
			await _wait(0.8)
		var at := p.global_position + Vector3(0.0, 0, -7.0)
		c.place(_ground(at.x, at.z, 0.4))
		await _one_crawler(c, i == 1)
	await _wait(0.6)
	await _fade(1.0, 0.5)


## The nearest spot to `base` with no prop (tree, rock) within 7 m of the
## fight line or of the camera's side of it.
func _clear_spot(base: Vector3) -> Vector3:
	var props: Array = []
	for n in j.world.get_children():
		if n is Node3D and not (n is MeshInstance3D and str(n.name).begins_with("Batch")) and not n is StaticBody3D and not n is MultiMeshInstance3D:
			var q: Vector3 = (n as Node3D).global_position
			if q.distance_to(base) < 40.0 and q.length() > 1.0:
				props.append(q)
	for ring in 6:
		for k in 8:
			var o := Vector3.ZERO if ring == 0 else Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * ring * 5.0
			var c := base + o
			var ok := true
			for q in props:
				var d: Vector3 = q - c
				# the fight runs along z (0..-8), the camera sits at +x 8 m
				if d.x > -4.0 and d.x < 11.0 and d.z > -12.0 and d.z < 4.0:
					ok = false
					break
			if ok:
				return _ground(c.x, c.z)
			if ring == 0:
				break
	return _ground(base.x, base.z)


func _one_crawler(c: InkCrawler, use_sign: bool) -> void:
	# a reactive bot on the real controls: answer every crouch (roll out of
	# the leap's line, or the Fire sign), punish only while it lies open,
	# otherwise keep a leap's length away
	var tt := 0.0
	var signed := false
	while tt < 16.0 and is_instance_valid(c) and not c.is_dead():
		var bd: float = Combat.flat(c.global_position - p.global_position).length()
		_face(c.global_position)
		if c.mode == InkCrawler.C.CROUCH and p.state == Player.State.MOVE:
			if use_sign and not signed and bd < 5.0:
				signed = true
				await _press("sign")            # breaks the crouch
				await _wait(0.9)
			else:
				await _wait(0.2)
				GameInput.touch_move = Vector2(0, -1)   # across the leap, away from the lens
				await _press("dodge")
				await _wait(0.5)
				GameInput.touch_move = Vector2.ZERO
		elif c.mode == InkCrawler.C.RECOVER or (c.mode == InkCrawler.C.STALK and c._cool > 0.6 and bd < 3.0):
			# it lies open: close in and cut
			if bd > 1.2:
				_steer(c.global_position - p.global_position)
			else:
				GameInput.touch_move = Vector2.ZERO
				if p.state == Player.State.MOVE:
					await _press("attack")
		elif bd < 3.2 and c.mode == InkCrawler.C.STALK:
			_steer(p.global_position - c.global_position)   # give it room
		elif bd > 6.0:
			_steer(c.global_position - p.global_position)
		else:
			GameInput.touch_move = Vector2.ZERO
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	GameInput.touch_move = Vector2.ZERO


# 4. dusk duel: a shade's attacks paced (its decisions), everything else real
# (a shade stands the boy's height; the walker's horizontal swipe passes over
# a child's head and needs its own overhead/sweep attacks: a design TODO)
func _duel() -> void:
	j.day_night.skip_to(0.74)
	var nz := Vector2(40, -150)
	_place(nz.x, nz.y, 0.0)
	p.stamina = p.max_stamina
	var w: Jinn = j.director._spawn("shade")
	w.ai_enabled = false
	# staged: enough health to last the whole choreography (the guard counter
	# alone can fell a shade); it is dispatched at the end
	w.max_hp = 2000.0
	w.hp = 2000.0
	w.global_position = _ground(nz.x + 0.3, nz.y - 3.2)
	w.target = p
	_chase(0.25, -0.22, 5.4)
	rig.lock_target = w
	p.lock_target = w
	_fade(0.0, 0.5)
	_caption("A shade", "hits from the sword's real path; it flinches where the blade lands")
	await _wait(0.8)
	# 1. its swipe: parried, then two cuts
	await _parry_then_cut(w, "swipe")
	# 2. its lunge: rolled through
	w.force_attack("lunge")
	await _wait(w.telegraph_time("lunge") - 0.15)
	GameInput.touch_move = Vector2(1, 0)
	await _press("dodge")
	await _wait(0.6)
	GameInput.touch_move = Vector2.ZERO
	await _wait(0.6)
	# 3. it presses in: the Fire sign makes space
	_caption("The Fire sign", "fire passes through smokeless fire: it throws them back", 2.2)
	w.global_position = _ground(p.global_position.x, p.global_position.z - 1.6)
	_face(w.global_position)
	await _press("sign")
	await _wait(1.4)
	# 4. a swipe blocked (guard held early) and answered with a guard counter
	_caption("Guard counter", "block, then strike from the guard: a fast heavy that breaks a stance", 2.6)
	await _close_to(w, 1.6)
	GameInput.press("dodge")
	await _wait(0.35)
	w.force_attack("swipe")
	await _wait(w.telegraph_time("swipe") + 0.12)
	GameInput.release("dodge")
	await _press("attack")
	await _wait(1.3)
	# 5. another swipe parried, and a charged heavy to finish
	await _parry_then_cut(w, "swipe")
	await _close_to(w, 1.4)
	GameInput.press("attack")
	await _wait(0.4)
	await _wait(1.2)
	GameInput.release("attack")
	await _wait(1.4)
	rig.lock_target = null
	p.lock_target = null
	for jj in j.director._active:
		if is_instance_valid(jj) and not jj.is_dead():
			jj._die()
	await _wait(1.2)
	await _fade(1.0, 0.5)


func _close_to(w: Node3D, d: float) -> void:
	var tt := 0.0
	while tt < 2.0 and Combat.flat(w.global_position - p.global_position).length() > d:
		_steer(w.global_position - p.global_position)
		await get_tree().physics_frame
		tt += get_physics_process_delta_time()
	GameInput.touch_move = Vector2.ZERO
	_face(w.global_position)


func _parry_then_cut(w: Jinn, atk: String) -> void:
	await _close_to(w, 1.6)
	w.force_attack(atk)
	# guard so the parry window (0.15 s) covers the blow's arrival
	await _wait(maxf(w.telegraph_time(atk) - 0.02, 0.05))
	GameInput.press("dodge")
	await _wait(0.3)
	GameInput.release("dodge")
	await _wait(0.2)
	for k in 2:
		await _close_to(w, 1.3)
		await _press("attack")
		await _wait(0.62)
	await _wait(0.5)


# 5. sunset over the kasbah
func _ending() -> void:
	j.day_night.skip_to(0.735)
	var cc: Vector3 = j.world.citadel_center()
	_place(cc.x - 10, cc.z - 46, 0.0)
	_fade(0.0, 0.8)
	await _dolly(cc + Vector3(-30, 6, -70), cc + Vector3(-12, 10, -48), cc + Vector3(0, 8, 0), cc + Vector3(0, 12, 0), 6.0)
	await _fade(1.0, 1.2)

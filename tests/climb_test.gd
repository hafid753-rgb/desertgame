extends Node3D
## AGLS climbing, traversal and rolls on the shooter hero (headless):
##   godot --headless --path . --fixed-fps 30 res://tests/climb_test.tscn
## A course of plain boxes: a 3 m wall (grab, hang, shimmy, corner, climb up,
## drop back to its ledge), a 4.2 m wall with a 2.6 m stone strip (jump up a
## ledge), a thin 1 m wall (hurdle), a deep 1 m block (mantle), a 1.9 m block.

var passed := 0
var failed := 0
var hero: ShooterHero
var cam: ShooterCamera


func _check(what: String, ok: bool, info := "") -> void:
	if ok:
		passed += 1
		print("PASS ", what, ("  (" + info + ")") if info != "" else "")
	else:
		failed += 1
		print("FAIL ", what, ("  (" + info + ")") if info != "" else "")


func _box(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
	b.collision_layer = 1
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	c.shape = s
	b.add_child(c)
	b.position = pos
	add_child(b)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _press(key: String, frames := 1) -> void:
	hero.ctl[key] = true
	await _frames(frames)
	hero.ctl[key] = false
	await _frames(1)


## Up from a ledge he draws the rifle from his back (AGLS's equip clip): how
## near the barrel's line comes to his spine, and whether it ends in his hand.
var _draw_near := INF
func _read_draw() -> void:
	if hero.model.inertia.last_dt <= 1e-6 or not hero.hands.active:
		return
	var sk: Skeleton3D = hero.model.skel
	var chest := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperChest"))).origin
	var a := hero.rifle.global_transform * Vector3(0, 0, -0.25)
	var b := hero.rifle.muzzle.global_position
	_draw_near = minf(_draw_near, Geometry3D.get_closest_point_to_segment(chest, a, b).distance_to(chest))


## Grabbing a ledge the rifle swings to his back round his side, not through him.
func _stow() -> void:
	await _place(Vector3(0, 0, -9.1), 0.0)
	await _frames(30)
	_draw_near = INF
	hero.model.skel.skeleton_updated.connect(_read_draw)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	hero.model.skel.skeleton_updated.disconnect(_read_draw)
	_check("grabbing a ledge, the rifle never passes through his chest", _draw_near > 0.12, "%.0f cm at the nearest" % (_draw_near * 100.0))
	hero.climbing.let_go()
	await _frames(90)
	_draw_near = INF


func _draw() -> void:
	hero.model.skel.skeleton_updated.connect(_read_draw)
	var started := false
	for i in 100:
		started = started or hero.layer.equipping()
		if started and not hero.layer.equipping():
			break
		await _frames(1)
	await _frames(12)
	hero.model.skel.skeleton_updated.disconnect(_read_draw)
	_check("up from the ledge he draws the rifle from his back", started)
	_check("it never passes through his chest", _draw_near > 0.12, "%.0f cm at the nearest" % (_draw_near * 100.0))
	_check("and it ends in both hands", hero.hands.rifle_to_w < 0.001 and hero.get("_act_w") < 0.001)


## The drawn wrists against the hand goals (Retarget_Hand_X_BlendToSource,
## while fully on; the hang's IdleHandIK), as the last modifier leaves them.
## From 0.12 s after a hand is on (the body still rises to his shorter arms'
## reach), and not the left hand once it is back on the rifle.
var _palms := 0.0
var _palm_on := [0.0, 0.0]
var _palm_wait := 0.12         # a running hurdle, mantle or vault: 0.05, the touch is that short
var _palms_n := 0
func _read_palms() -> void:
	var m := hero.model as AglsMan
	if m.inertia.last_dt <= 1e-6:
		return
	for i in 2:
		var g := Vector3.INF
		_palm_on[i] = float(_palm_on[i]) + m.inertia.last_dt if m.source_hands.source_w[i] > 0.99 else 0.0
		if i == 0 and hero.state == "CLIMB" and (m.skel.get_node("RifleGrip") as AglsRifleLayer)._grip_w > 0.01:
			continue
		if float(_palm_on[i]) > _palm_wait:
			g = hero.global_transform * (m.source_hands.source_goals[i] as Vector3)
		elif hero.climbing.state == "HANG" and hero.climbing.moving == 0 and m.climb_hands.alpha[i] > 0.98:
			g = m.climb_hands.targets[i]
		if g != Vector3.INF:
			var h := m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(["LeftHand", "RightHand"][i])).origin
			_palms = maxf(_palms, h.distance_to(g))
			_palms_n += 1


## Runs at the block at `x` with this speed and jumps. The montage's attach
## point at the end of its first FrontLedge window against the ledge itself.
func _traverse(at: Vector3, speed: float) -> Dictionary:
	await _place(at + Vector3(0, 0, -5.2 if speed > 0.0 else -9.0), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	for i in (220 if speed > 0.0 else 0):
		await get_tree().physics_frame
		hero.velocity = Vector3(0, hero.velocity.y, -speed)
		if hero.global_position.z < at.z - 8.3:
			break
	hero.velocity = Vector3(0, hero.velocity.y, -speed)
	await _press("jump")
	var out := {"clip": hero.climbing.last, "miss": 9.0, "done": false, "y": hero.global_position.y}
	var a: Dictionary = hero.climbing.action
	if hero.state != "CLIMB" or not a.has("targets"):
		hero.ctl["move"] = Vector2.ZERO
		return out
	var we := -1.0
	for w in a["warps"]:
		if w["target"] == "FrontLedge" and we < 0.0:
			we = float(w["end"])
	_palms = 0.0
	_palms_n = 0
	_palm_wait = 0.05 if String(out["clip"]).contains("_1_0_run") else 0.12
	hero.model.skel.skeleton_updated.connect(_read_palms)
	for i in 300:
		await get_tree().physics_frame
		if hero.state != "CLIMB":
			break
		var t := float(a["t"])
		if t >= we and out["miss"] > 8.0:
			var p: Vector3 = hero.global_position + hero.global_basis * hero.climbing.bone_at(a["clip"], "attach", t)
			out["miss"] = p.distance_to(a["targets"]["FrontLedge"])
	hero.model.skel.skeleton_updated.disconnect(_read_palms)
	_check("the hands hold the ledge where AGLS's do (%s)" % String(out["clip"]).get_file(), _palms_n > 0 and _palms < 0.02,
		"%.1f cm off at most in %d readings" % [_palms * 100.0, _palms_n])
	out["done"] = hero.state == "MOVE"
	out["y"] = hero.global_position.y
	hero.ctl["move"] = Vector2.ZERO
	return out


func _until(cond: Callable, max_frames := 200) -> bool:
	for i in max_frames:
		if cond.call():
			return true
		await get_tree().physics_frame
	return false


func _place(p: Vector3, yaw: float) -> void:
	hero.climbing.let_go()
	hero.climbing.no_grab_until = 0
	hero.state = "MOVE"
	hero.velocity = Vector3.ZERO
	hero.global_position = p
	hero.rotation.y = yaw
	hero._face_yaw = yaw
	cam.yaw = yaw
	hero.ctl["move"] = Vector2.ZERO
	await _frames(4)


func _ready() -> void:
	get_tree().create_timer(240.0).timeout.connect(func(): print("TIMEOUT"); get_tree().quit(1))
	_box(Vector3(0, -0.5, 0), Vector3(80, 1, 80))                  # floor, top y=0
	_box(Vector3(0, 1.5, -10.5), Vector3(6, 3, 1))                # A: face z=-10, top 3, x -3..3
	_box(Vector3(12, 2.1, -10.5), Vector3(4, 4.2, 1))             # B: face z=-10, top 4.2
	_box(Vector3(12, 2.55, -9.88), Vector3(3, 0.1, 0.24))         # B's strip: top 2.6, face z=-9.76
	_box(Vector3(-12, 0.5, -10.2), Vector3(3, 1.0, 0.4))          # thin 1 m wall
	_box(Vector3(-20, 0.5, -11), Vector3(3, 1.0, 2.0))            # deep 1 m block
	_box(Vector3(-28, 0.95, -11), Vector3(3, 1.9, 2.0))           # 1.9 m block
	_box(Vector3(24, 2.1, -10.5), Vector3(6, 4.2, 1))             # C: face z=-10, top 4.2
	_box(Vector3(22.4, 2.55, -9.88), Vector3(2.4, 0.1, 0.24))     # C's left strip, x 21.2..23.6
	_box(Vector3(25.3, 2.55, -9.88), Vector3(2.4, 0.1, 0.24))     # C's right strip, x 24.1..26.5
	_box(Vector3(36, 1.5, -10.5), Vector3(6, 3, 1))               # D: face z=-10, top 3
	_box(Vector3(36, 1.3, -7.9), Vector3(6, 2.6, 1))              # E behind it: face z=-8.4 (facing D), top 2.6
	_box(Vector3(-6.5, 0.95, -10.1), Vector3(2, 1.9, 0.2))        # G: a 1.9 m wall 20 cm thick (high vault)
	_box(Vector3(6.5, 1.25, -11), Vector3(3, 2.5, 2.0))           # H: 2.5 m block
	_box(Vector3(-20, 2, 15), Vector3(6, 4, 11))                  # I: a 4 m deck, z 9.5..20.5, with
	_box(Vector3(-20, 4.5, 9.8), Vector3(6, 1.0, 0.4))            #    a 1 m wall on its edge (vault)
	_box(Vector3(-36, 2.75, -10.5), Vector3(4, 0.5, 1))           # F: a beam at 2.5-3 m, nothing under it (free hang)
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)

	# --- traversal: the obstacle ahead measured as AGLS does --------------------------
	await _place(Vector3(-12, 0, -8.6), 0.0)
	var r := hero.traversal.check(Vector3.FORWARD)
	_check("thin 1 m wall: a hurdle", r["valid"] and r["action"] == AglsTraversal.HURDLE,
		"h %.2f depth %.2f back %s floor %s act %d" % [r.get("height", 0), r.get("depth", 0), r.get("has_back"), r.get("has_floor"), r.get("action", -1)])
	# NormalizeLedgeToObjectCenter: 20 cm from the wall's end (x -10.5), the
	# ledge is taken between that end and 50 cm the other way
	await _place(Vector3(-10.7, 0, -8.6), 0.0)
	r = hero.traversal.check(Vector3.FORWARD)
	_check("... near its end the ledge point moves in to the middle", r["valid"] and absf((r["front"] as Vector3).x - (-10.85)) < 0.02, str(r.get("front")))
	await _place(Vector3(-20, 0, -8.6), 0.0)
	r = hero.traversal.check(Vector3.FORWARD)
	_check("deep 1 m block: a mantle", r["valid"] and r["action"] == AglsTraversal.MANTLE,
		"h %.2f depth %.2f act %d" % [r.get("height", 0), r.get("depth", 0), r.get("action", -1)])
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	_check("Space mantles onto it", hero.state == "CLIMB", hero.climbing.last)
	# TryActivateTraversalAction: the ALS_TraversalAnims row for the height and
	# the speed, one of its two feet by motion matching
	_check("... with AGLS's 1 m mantle from a stand", hero.climbing.last.contains("MM_Neutral_Traversal_Mantle_1_0_stand_F_"), hero.climbing.last)
	var off_socket := 0.0
	var grip_min := 1.0
	for i in 40:
		await get_tree().process_frame
		if hero.state != "CLIMB":
			break
		var gl = hero.model.skel.get_node("RifleGrip")
		off_socket = maxf(off_socket, absf((hero.rifle.global_position - gl.solved_hand).length() - hero.hands.socket.origin.length()))
		grip_min = minf(grip_min, gl.left_ik_weight())
	_check("... the rifle stays in the right hand, the left lets go to plant", off_socket < 0.02 and grip_min < 0.05 and hero._act_w < 0.01,
		"%.1f cm off the socket, left grip down to %.2f, sling %.2f" % [off_socket * 100.0, grip_min, hero._act_w])
	var ok := await _until(func(): return hero.state == "MOVE", 150)
	_check("on top of the 1 m block", ok and absf(hero.global_position.y - 1.0) < 0.12 and hero.global_position.z < -10.0,
		str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO
	await _place(Vector3(-28, 0, -8.7), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	ok = await _until(func(): return hero.state == "MOVE", 200)
	_check("mantles the 1.9 m block", ok and absf(hero.global_position.y - 1.9) < 0.12, hero.climbing.last + " " + str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO
	await _place(Vector3(-12, 0, -8.8), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	ok = await _until(func(): return hero.state == "MOVE", 150)
	_check("hurdles the thin wall to the far side", ok and hero.global_position.z < -10.5 and hero.global_position.y < 0.2, str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO

	# from every distance in reach (1.0 m exactly was a miss: a sweep that ends
	# just touching the face)
	var misses := []
	for cm in range(40, 160, 5):
		for x in [-20.0, -28.0, 6.5]:
			await _place(Vector3(x, 0, -10.0 + cm * 0.01), 0.0)
			if not hero.traversal.check(Vector3.FORWARD)["valid"]:
				misses.append([x, cm])
	_check("finds the blocks from 0.4 to 1.55 m away", misses.is_empty(), str(misses))
	# every approach speed: the chooser's row, the hands on the ledge where the
	# clip has them (attach), and through to the far side / the top
	for c in [[Vector3(-12, 0, 0), 1.6, "Hurdle_1_0_walk", 0.0], [Vector3(-12, 0, 0), 3.5, "Hurdle_1_0_run", 0.0],
			[Vector3(-20, 0, 0), 1.6, "Mantle_1_0_walk", 1.0], [Vector3(-20, 0, 0), 3.5, "Mantle_1_0_run", 1.0],
			[Vector3(-28, 0, 0), 1.6, "Climb_Mid_2_0_walk", 1.9], [Vector3(-28, 0, 0), 3.5, "Climb_Mid_2_0_run", 1.9]]:
		var res := await _traverse(c[0], c[1])
		var p0 := hero.global_position
		var v0 := Vector2(hero.velocity.x, hero.velocity.z).length()
		var n := 0
		while Vector2(hero.velocity.x, hero.velocity.z).length() > 0.05 and n < 90:
			await get_tree().physics_frame
			n += 1
		print("COAST %s from %.2f m/s: %.2f m in %.2f s" % [c[2], v0, p0.distance_to(hero.global_position), n / 60.0])
		if String(c[2]) == "Hurdle_1_0_run":
			_check("let go after the hurdle he stops in step (Modify_Deceleration)", p0.distance_to(hero.global_position) < 0.45, "%.2f m" % p0.distance_to(hero.global_position))
		_check("%s at %.1f m/s" % [c[2], c[1]], String(res["clip"]).contains(c[2]) and res["done"] and absf(float(res["y"]) - float(c[3])) < 0.12
			and float(res["miss"]) < 0.03, "%s, ends y %.2f, ledge missed by %.1f cm" % [String(res["clip"]).get_file(), res["y"], float(res["miss"]) * 100.0])

	for c in [[Vector3(-6.5, 0, 0), 0.0, "HighVaultClimb_2_0_stand", 0.0], [Vector3(-6.5, 0, 0), 1.6, "HighVaultClimb_2_0_walk", 0.0],
			[Vector3(-6.5, 0, 0), 4.5, "HighVaultClimb_2_0_run", 0.0],
			[Vector3(6.5, 0, 0), 0.0, "Climb_Start_2_5_stand", 2.5], [Vector3(6.5, 0, 0), 1.6, "Climb_Start_2_5_walk", 2.5],
			[Vector3(6.5, 0, 0), 3.5, "Climb_Start_2_5_run", 2.5],
			[Vector3(-20, 4, 20), 0.0, "Vault_1_0_stand", 0.0], [Vector3(-20, 4, 20), 1.6, "Vault_1_0_walk", 0.0],
			[Vector3(-20, 4, 20), 3.5, "Vault_1_0_run", 0.0]]:
		var res := await _traverse(c[0], c[1])
		var y := float(res["y"])
		await _frames(4)      # (the floor flag is the one from before the move)
		await _until(func(): return hero.is_on_floor(), 150)
		_check("%s at %.1f m/s" % [c[2], c[1]], String(res["clip"]).contains(c[2]) and res["done"] and absf(hero.global_position.y - float(c[3])) < 0.12
			and float(res["miss"]) < 0.03, "%s, hands back at y %.2f, stands at %s, ledge missed by %.1f cm" % [String(res["clip"]).get_file(), y, hero.global_position, float(res["miss"]) * 100.0])

	# --- ledge climbing -------------------------------------------------------------------
	await _place(Vector3(0, 0, -9.3), 0.0)
	await _press("jump")
	_check("Space at the 3 m wall: grabs its ledge", hero.state == "CLIMB" and hero.climbing.last.begins_with("MM_Climb_FromGroundToLedge"), hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 120)
	var hp := hero.global_position
	_check("hangs from it (feet 1.5 m under the ledge, 0.3 m off the face)", ok and absf(hp.y - 1.5) < 0.05 and absf(hp.z - (-9.7)) < 0.05,
		str(hp) + " free=" + str(hero.climbing.free_hang))
	_check("braced: the wall is under his feet", not hero.climbing.free_hang)
	await _frames(15)
	_check("the hands meet the ledge", absf(hero.climbing.hand_fit) < 0.4, "fit %.2f" % hero.climbing.hand_fit)
	await _frames(45)
	_palms = 0.0
	_palms_n = 0
	hero.model.skel.skeleton_updated.connect(_read_palms)
	await _frames(20)
	hero.model.skel.skeleton_updated.disconnect(_read_palms)
	_check("hanging, the hands hold still where AGLS's do", _palms_n > 3 and _palms < 0.02, "%.1f cm off at most in %d readings" % [_palms * 100.0, _palms_n])
	hero.ctl["move"] = Vector2(1, 0)
	await _frames(45)
	var moved := hero.global_position.x - hp.x
	_check("shimmies right along it", moved > 0.4 and hero.climbing.state == "HANG" and hero.climbing.moving == 1, "%.2f m" % moved)
	ok = await _until(func(): return hero.climbing.state == "ACTION" and hero.climbing.last.begins_with("CMC_Climb_Corner"), 400)
	_check("turns the corner at the end", ok, hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 120)
	var f := -hero.global_basis.z
	_check("hangs on the wall's end face, turned 90 degrees", ok and f.dot(Vector3.LEFT) > 0.9 and hero.global_position.x > 3.0,
		"fwd " + str(f.snapped(Vector3.ONE * 0.01)) + " at " + str(hero.global_position.snapped(Vector3.ONE * 0.01)))
	hero.ctl["move"] = Vector2.ZERO
	await _frames(4)
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	# AGLS: CheckAndTryStartMantle -> MantleStart (a hang is a HighMantle: the 2 m mantle montage)
	_check("Space + W climbs up (AGLS mantle)", hero.climbing.last.ends_with("MM_Neutral_Mantle_2m"), hero.climbing.last)
	ok = await _until(func(): return hero.state == "MOVE", 150)
	_check("stands on the top", ok and absf(hero.global_position.y - 3.0) < 0.1, str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO
	await _draw()
	await _stow()
	# back off the edge onto the ledge
	await _place(Vector3(0, 3.0, -10.25), PI)
	await _press("drop")
	_check("Left Alt at the edge: drops to hang from it", hero.state == "CLIMB" and hero.climbing.last == "CMC_Climb_Drop_To_Ledge_01", hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 120)
	_check("hangs below the edge, facing the wall", ok and absf(hero.global_position.y - 1.5) < 0.06 and (-hero.global_basis.z).dot(Vector3.FORWARD) > 0.95,
		str(hero.global_position))
	await _press("drop")
	ok = await _until(func(): return hero.is_on_floor() and hero.state == "MOVE", 90)
	_check("lets go and lands", ok and hero.global_position.y < 0.1)

	# --- jumps between ledges ---------------------------------------------------------------
	await _place(Vector3(12, 0, -9.1), 0.0)
	await _press("jump")
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	var y0 := hero.global_position.y
	_check("grabs the strip at 2.6 m", ok and absf(y0 - 1.1) < 0.06, str(hero.global_position))
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	_check("Space + W: jumps up to the ledge above", hero.climbing.state == "ACTION" and hero.climbing.last.contains("_U"), hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 120)
	_check("hangs from the top at 4.2 m", ok and absf(hero.global_position.y - 2.7) < 0.06, str(hero.global_position))
	hero.ctl["move"] = Vector2(0, -1)
	await _press("jump")
	ok = await _until(func(): return hero.climbing.state == "HANG" and hero.global_position.y < 2.0, 150)
	_check("Space + S: back down to the strip", ok, hero.climbing.last + " " + str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO

	# a short sideways leap across a 0.5 m gap: AGLS's short jump, whose
	# reaching hand is pulled onto the new ledge (CMC_HandsIK_Global)
	await _place(Vector3(23.45, 0, -9.1), 0.0)
	await _press("jump")
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	_check("grabs C's left strip", ok and absf(hero.global_position.y - 1.1) < 0.06, str(hero.global_position))
	hero.ctl["move"] = Vector2(1, 0)
	await _press("jump")
	_check("Space + D across the gap: a short leap", hero.climbing.state == "ACTION" and hero.climbing.last.contains("Short_Leap"), hero.climbing.last)
	var hik_max := 0.0
	for _i in 90:
		await _frames(1)
		var hik: AglsHandsIK = hero.model.get("hands_ik")
		if hik:
			hik_max = maxf(hik_max, hik.alpha)
		if hero.climbing.state == "HANG":
			break
	_check("the reaching hand's IK runs (CMC-Hands_IK)", hik_max > 0.5, "max alpha %.2f" % hik_max)
	_check("hangs on the right strip", hero.climbing.state == "HANG" and hero.global_position.x > 24.0, str(hero.global_position))
	hero.ctl["move"] = Vector2.ZERO
	await _press("drop")
	await _until(func(): return hero.is_on_floor(), 90)

	# a jump back across a 1.6 m gap (AGLS StartJumpBack): the camera turned
	# away from the wall, S held, Space, onto the facing wall's lower ledge
	await _place(Vector3(36, 0, -9.3), 0.0)
	await _press("jump")
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	_check("grabs D's ledge", ok and absf(hero.global_position.y - 1.5) < 0.06, str(hero.global_position))
	cam.yaw = PI
	hero.ctl["move"] = Vector2(0, -1)
	await _frames(20)
	_check("looking away with S held, he leans toward the wall behind (JumpBackPoseAlphaC)", hero.climbing.jump_back_alpha.x > 0.5,
		str(hero.climbing.jump_back_alpha))
	await _press("jump")
	_check("Space: jumps back (AGLS StartJumpBack)", hero.climbing.state == "ACTION" and String(hero.climbing.action.get("jump", "")) == "back",
		hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	var fb := -hero.global_basis.z
	_check("hangs on the wall behind, turned round", ok and fb.dot(Vector3.BACK) > 0.9 and absf(hero.global_position.z - (-8.7)) < 0.08
		and absf(hero.global_position.y - 1.1) < 0.08, "fwd " + str(fb.snapped(Vector3.ONE * 0.01)) + " at " + str(hero.global_position.snapped(Vector3.ONE * 0.01)))
	hero.ctl["move"] = Vector2.ZERO
	cam.yaw = 0.0
	await _press("drop")
	await _until(func(): return hero.is_on_floor(), 90)

	# a free hang: F's face is only 0.5 m deep, his feet find no wall
	await _place(Vector3(-36.8, 0, -9.3), 0.0)
	await _press("jump")
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	_check("grabs the beam and hangs free (no wall under his feet)", ok and hero.climbing.free_hang and absf(hero.global_position.y - 1.5) < 0.08,
		str(hero.global_position) + " free=" + str(hero.climbing.free_hang))
	await _frames(20)
	var hx := hero.global_position.x
	hero.ctl["move"] = Vector2(1, 0)
	await _frames(45)
	_check("shimmies along it hanging free (AGLS's free-hang move cycles)", hero.climbing.state == "HANG" and hero.global_position.x - hx > 0.3
		and hero.climbing.free_hang, "%.2f m" % (hero.global_position.x - hx))
	hero.ctl["move"] = Vector2.ZERO
	await _press("drop")
	ok = await _until(func(): return hero.is_on_floor() and hero.state == "MOVE", 120)
	_check("lets go of the beam and lands", ok)

	# --- walking at the wall: AGLS's traversal montage, motion-matched start,
	# Motion Warping (SkewWarp to FrontLedge), the capsule swept outside the
	# montage's DisableCollision window ------------------------------------------------
	await _place(Vector3(0, 0, -7.0), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	await _until(func(): return hero.global_position.z < -9.2, 120)
	await _press("jump")
	var walk_clip: String = hero.climbing.last
	var deepest := INF
	var n_act := 0
	var deep_bone := ""
	var feet_deep := INF
	var sk: Skeleton3D = hero.model.skel
	while hero.climbing.state == "ACTION" and n_act < 200:
		await sk.skeleton_updated
		for bn in ["Hips", "Chest", "Head", "LeftFoot", "RightFoot"]:   # (the hands go onto the top)
			var bz := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(bn)).origin).z - (-10.0)
			if bn.ends_with("Foot"):
				feet_deep = minf(feet_deep, bz)
				if OS.get_cmdline_user_args().has("climbfeet_log"):
					print("FEETDEPTH %s n=%d z=%.3f w=%.2f" % [bn, n_act, bz, hero.model.climb_feet.weight])
			elif bz < deepest:
				deepest = bz
				deep_bone = bn
		n_act += 1
		await _frames(1)
	hero.ctl["move"] = Vector2.ZERO
	_check("walking at the wall: AGLS's walk/run ledge montage, started where the pose matches",
		walk_clip.begins_with("MM_Climb_FromGroundToLedge_Mid_Walk") or walk_clip.begins_with("MM_Climb_FromGroundToLedge_Mid_Run"),
		"%s from %.2f s" % [walk_clip, hero.climbing.last_match_t])
	_check("the body stays out of the wall (hips, chest, head)", deepest > -0.02,
		"closest: %s %.2f m from the face; the feet step to %.2f m" % [deep_bone, deepest, feet_deep])
	_check("the warp lands the root on the hang", hero.climbing.warp_end_error < 0.05 and hero.climbing.state == "HANG",
		"%.3f m off, state %s" % [hero.climbing.warp_end_error, hero.climbing.state])
	await _press("drop")
	await _until(func(): return hero.is_on_floor(), 90)

	# --- in the air: catch a ledge ---------------------------------------------------------
	await _place(Vector3(0, 0, -8.2), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	hero.velocity = Vector3(0, 6.5, -3.2)
	await _frames(2)
	ok = await _until(func(): return hero.state == "CLIMB", 60)
	_check("a jump at the wall catches its ledge in the air", ok and hero.climbing.last.begins_with("CMC_Climb_Transition_Fall_To_Climb"), hero.climbing.last)
	await _until(func(): return hero.climbing.state == "HANG", 90)
	hero.ctl["move"] = Vector2.ZERO
	await _press("drop")
	await _until(func(): return hero.is_on_floor(), 90)

	# AGLS catches a ledge only while a direction is held
	await _place(Vector3(0, 0, -8.2), 0.0)
	hero.velocity = Vector3(0, 6.5, -3.2)
	var caught := false
	for i in 90:
		await get_tree().physics_frame
		caught = caught or hero.state == "CLIMB"
	_check("the same jump with no direction held falls past the ledge", not caught and hero.is_on_floor(), "state %s" % hero.state)
	# in the air with a direction held, a top 0.75..1.9 m over his feet is
	# mantled (ChooseAndRunInAirTraversalActionMode), the clip by fall speed
	for c in [[1.0, "MM_Neutral_Mantle_2m"], [-3.0, "MM_MantleFromFall_01"], [-6.0, "MM_MantleFromHighFall_01"]]:
		await _place(Vector3(0, 1.95 if float(c[0]) < 0.0 else 1.3, -9.4), 0.0)
		hero.velocity = Vector3(0, c[0], -0.5)
		hero.ctl["move"] = Vector2(0, 1)
		ok = await _until(func(): return hero.state == "CLIMB", 20)
		var am: Dictionary = hero.climbing.action
		var right := ok and hero.climbing.last.ends_with(c[1])
		var we := -1.0
		if right:
			for w in am["warps"]:
				we = float(w["end"])
		var miss := 9.0
		for i in 200:
			await get_tree().physics_frame
			if hero.state != "CLIMB":
				break
			if right and float(am["t"]) >= we and miss > 8.0:
				miss = (hero.global_position + hero.global_basis * hero.climbing.bone_at(am["clip"], "attach", float(am["t"]))).distance_to(am["targets"]["FrontLedge"])
		_check("in the air at %.0f m/s he mantles the ledge: %s" % [c[0], c[1]], right and miss < 0.03 and absf(hero.global_position.y - 3.0) < 0.12,
			"%s, missed by %.1f cm, at %s" % [hero.climbing.last.get_file(), miss * 100.0, hero.global_position])
		hero.ctl["move"] = Vector2.ZERO
	# Space in the air: the traversal check, with a longer reach at speed than
	# the mantle's (1.0 m + 0.75 against + 0.15)
	await _place(Vector3(-12, 0, -8.6), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	hero.velocity = Vector3(0, 1.2, -3.5)
	hero.global_position = Vector3(-12, 0.1, -8.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var aloft := not hero.is_on_floor() and hero.state == "MOVE"
	await _press("jump")
	_check("Space in the air at the thin wall: a hurdle", aloft and hero.state == "CLIMB" and hero.climbing.last.contains("Hurdle"), "%s %s %s" % [aloft, hero.global_position, hero.climbing.last])
	await _until(func(): return hero.state == "MOVE", 200)
	hero.ctl["move"] = Vector2.ZERO
	await _until(func(): return hero.is_on_floor(), 90)
	# straight down along the wall (no speed across), the top out of the
	# mantle's reach: the traversal SafeLand rows
	await _place(Vector3(0, 1.0, -9.698), 0.0)
	hero.climbing.no_mm_grab_until = 0
	hero.ctl["move"] = Vector2(0, 1)
	ok = await _until(func(): return hero.state == "CLIMB", 60)
	_check("falling straight down a wall, he catches the ledge with AGLS's safe landing", ok and hero.climbing.last.contains("LedgeHold_SafeLand"), hero.climbing.last)
	ok = await _until(func(): return hero.climbing.state == "HANG", 150)
	var hung: Dictionary = hero.climbing.ledge
	_check("... and hangs from it", ok and not hung.is_empty() and absf((hung["origin"]["location"] as Vector3).y - hero.global_position.y - 1.5) < 0.25,
		"ledge %.2f m over the feet" % ((hung["origin"]["location"] as Vector3).y - hero.global_position.y if not hung.is_empty() else -1.0))
	hero.ctl["move"] = Vector2.ZERO
	await _press("drop")
	ok = await _until(func(): return hero.is_on_floor() and hero.state == "MOVE", 120)
	_check("letting go with no direction held, he drops to the ground", ok, hero.state)

	# --- rolls --------------------------------------------------------------------------------
	await _place(Vector3(0, 0, 10), 0.0)
	hero.ctl["roll"] = Vector2(0, 1)
	await _frames(1)
	hero.ctl["roll"] = Vector2.ZERO
	_check("double-tap: a roll", hero.state == "ROLL" and hero.climbing.last == "MM_Neutral_Roll_Run_F", hero.climbing.last)
	var p0 := hero.global_position
	ok = await _until(func(): return hero.state == "MOVE", 90)
	var dist := Vector2(hero.global_position.x - p0.x, hero.global_position.z - p0.z).length()
	_check("rolls forward 2 to 5 m and gets up", ok and dist > 2.0 and dist < 5.0 and (hero.global_position - p0).dot(Vector3.FORWARD) > 1.5, "%.2f m" % dist)
	await _place(Vector3(0, 0, 10), 0.0)
	hero.ctl["aim"] = true
	await _frames(8)
	hero.ctl["roll"] = Vector2(1, 0)
	await _frames(1)
	hero.ctl["roll"] = Vector2.ZERO
	_check("aiming, a sideways tap rolls right still facing ahead", hero.climbing.last == "MM_Neutral_Roll_Run_RL", hero.climbing.last)
	p0 = hero.global_position
	await _until(func(): return hero.state == "MOVE", 90)
	_check("and moves him to the right", hero.global_position.x - p0.x > 1.5 and absf(hero.rotation.y) < 0.05, str(hero.global_position - p0))
	hero.ctl["aim"] = false

	print("climb: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)

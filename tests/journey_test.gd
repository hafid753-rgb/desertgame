extends Node
## Journey demo acceptance checks (headless):
##   godot --headless --path . --fixed-fps 60 res://tests/journey_test.tscn
## Terrain bake, surf physics (owner rule 4), sand deformation API and
## prominence, wells/checkpoints, day-night astronomy, jinn night and dawn.

var passed := 0
var failed := 0
var j: Node3D


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, ("  (" + detail + ")") if detail != "" else "")
	else:
		failed += 1
		print("FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _ready() -> void:
	JourneySave.path = "user://journey_test.json"
	JourneySave.clear()
	_surf_unit()
	_hover_unit()
	_flight_unit()
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _stands()
	j.director.enabled = false
	j.day_night.paused = true
	await _terrain()
	await _player_and_sand()
	await _blade_and_world()
	await _wells()
	_astronomy()
	await _jinn()
	await _jinn_limbs()
	await _jinn_rakes()
	await _combo_follows()
	await _has_weight()
	await _is_struck()
	await _steps_round()
	await _steps_in()
	await _gathers()
	await _begins_anew()
	await _blow_from_run()
	await _skids_off()
	await _turns_round()
	await _rolls_on()
	await _hops_back()
	await _runs_into_the_roll()
	await _stabs_from_behind()
	await _throws_his_fire()
	await _stops_running()
	await _jumps_with_weight()
	await _guiding_wind()
	await _climb_walker()
	await _no_jolts()
	_pacing()
	print("RESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


## The first thing one sees: he stands there. (He used to be dropped in from
## 30 cm: a deep landing, and the scarf shot up over his head.)
func _stands() -> void:
	var off := 0.0
	var fell := false
	for i in 40:
		await get_tree().physics_frame
		var p: Vector3 = j.player.global_position
		off = maxf(off, absf(p.y - j.terrain.height(p.x, p.z)))
		fell = fell or j.player.state != Player.State.MOVE
	_check("he stands on the sand from the first moment", off < 0.03 and not fell, "%.1f cm off it at most%s" % [off * 100.0, ", in the air" if fell else ""])


## The sword on its way from his hand under his feet, wherever his hand holds it
## and while the slope under him changes: it never turns over in one tick.
func _flight_unit() -> void:
	var m := BoyModel.new()
	var most := 0.0
	var worst := ""
	var low := INF
	for way in range(-180, 60, 15):                    # (its bearing, - = to his right)
		for up in [-30, 0, 30]:
			for roll in [0, 90, 180, 270]:
				var b := Vector3(0, 0, -1).rotated(Vector3.RIGHT, deg_to_rad(up)).rotated(Vector3.UP, deg_to_rad(way))
				var q := BoySwordPath.toward(Quaternion(Vector3.UP, deg_to_rad(roll)), b)
				m._send(Transform3D(Basis(q), Vector3(0.3, 0.75, 0.1)), Vector3(0.10, 0.18, -0.30))
				var was := b
				for i in 15:
					var x := m._flown(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5 - 0.035 * i), Vector3(0, 0.035, 0.8)), 0.24, 1.0 / 60.0)
					var now := x.basis.y.normalized()
					if rad_to_deg(was.angle_to(now)) > most:
						most = rad_to_deg(was.angle_to(now))
						worst = "held %d round, %d up, turned %d, tick %d" % [way, up, roll, i]
					if way <= -60 and up == 0:
						low = minf(low, now.y)
					was = now
	_check("the sword flies under his feet without a jump (< 36 degrees a tick)", most < 36.0, "%.0f degrees: %s" % [most, worst])
	_check("... and never points into the sand on the way", low > -0.55, "%.2f" % low)
	m.free()


## Hover takouba (SwordSurf.hover_step) on analytic ground: a plane of slope
## theta, and a crest that falls away.
func _hover_sim(slope_deg: float, seconds: float, v0: Vector3, crest_at: float = INF) -> Dictionary:
	var s := SwordSurf.new()
	s.hover_start(v0, Vector3.FORWARD)
	var t := tan(deg_to_rad(slope_deg))
	var ground := func(z: float) -> float:
		# downhill toward -z; past the crest the ground drops at 60 degrees
		var y := z * t
		if -z > crest_at:
			y -= (-z - crest_at) * tan(deg_to_rad(60.0))
		return y
	var n := Vector3(0, cos(deg_to_rad(slope_deg)), -sin(deg_to_rad(slope_deg))).normalized()   # plane y = z tan(theta)
	var p := Vector3(0, 0.1, 0)
	var dt := 1.0 / 60.0
	var max_ride := 0.0
	var flew := false
	for i in int(seconds / dt):
		var r: Dictionary = s.hover_step(p, ground.call(p.z), n, Vector3.ZERO, false, false, dt)
		p = r["pos"]
		max_ride = maxf(max_ride, s.ride)
		flew = flew or s.airborne
	return {"ride": s.ride, "speed": s.v3.length(), "max_ride": max_ride, "flew": flew, "load": s.hover_load}


func _board_unit() -> void:
	# on a 25 deg slope the blade lies in the sand plane
	var s := SwordSurf.new()
	s.hover_start(Vector3(0, 0, -3), Vector3.FORWARD)
	var th := deg_to_rad(25.0)
	var n := Vector3(0, cos(th), -sin(th))      # falls toward -z
	var p := Vector3(0, 0.5, 0)
	for i in 90:
		var gy := p.z * tan(th)
		var r: Dictionary = s.hover_step(p, gy, n, Vector3(0, 0, -0.5), false, false, 1.0 / 60.0)
		p = r["pos"]
	_check("board lies on the slope (blade normal = sand normal)", s.board.y.dot(n) > 0.99, "dot %.3f" % s.board.y.dot(n))
	_check("board nose points down the fall line", (-s.board.z).dot(Vector3(0, -sin(th), -cos(th))) > 0.97,
		"dot %.3f" % (-s.board.z).dot(Vector3(0, -sin(th), -cos(th))))
	# airborne: the nose weathervanes into the velocity
	s.airborne = true
	s.v3 = Vector3(0, -6, -12)
	s.board = Basis.IDENTITY
	s.board_w = Vector3.ZERO
	for i in 40:
		s._board_step(Vector3.UP, 1.0 / 60.0)
	_check("in the air the nose turns into the airflow (weathervane)", (-s.board.z).dot(s.v3.normalized()) > 0.97,
		"dot %.3f" % (-s.board.z).dot(s.v3.normalized()))


func _boost_unit() -> void:
	var s := SwordSurf.new()
	s.hover_start(Vector3(0, 0, -8), Vector3.FORWARD)
	var p := Vector3(0, 0.5, 0)
	var v0 := s.v3.length()
	_check("boost fires, then is on cooldown", s.try_boost() and not s.try_boost(), "")
	for i in int(SwordSurf.BOOST_TIME * 60.0):
		var r: Dictionary = s.hover_step(p, 0.0, Vector3.UP, Vector3(0, 0, -1), false, false, 1.0 / 60.0)
		p = r["pos"]
	var v1 := s.v3.length()
	# expected from the physics: dv ~ (14 - drag) * t; a lower bound with the
	# drag at the end speed
	_check("boost adds ~a*t of speed (thrust minus drag)", v1 - v0 > 20.0 and v1 < 40.0, "%.1f -> %.1f m/s" % [v0, v1])
	for i in int((SwordSurf.BOOST_COOLDOWN - SwordSurf.BOOST_TIME) * 60.0) + 2:
		s.hover_step(p, 0.0, Vector3.UP, Vector3.ZERO, false, false, 1.0 / 60.0)
	_check("boost is ready again after its cooldown", s.try_boost(), "cd %.2f" % s.boost_cd)


func _hover_unit() -> void:
	_board_unit()
	_boost_unit()
	var flat := _hover_sim(0.0, 4.0, Vector3.ZERO)
	_check("hover: settles at ~0.5 m on flat sand", absf(float(flat["ride"]) - 0.5) < 0.05, "ride %.3f m" % flat["ride"])
	_check("hover: field carries the weight (load ~1 g)", absf(float(flat["load"]) - 1.0) < 0.08, "load %.2f g" % flat["load"])
	var slope := _hover_sim(25.0, 3.0, Vector3.ZERO)
	_check("hover: the field's lean drives the board downhill", float(slope["speed"]) > 9.0, "%.1f m/s after 3 s on 25 deg" % slope["speed"])
	var glide := _hover_sim(0.0, 3.0, Vector3(0, 0, -10))
	_check("hover: the air cushion keeps momentum on flats", float(glide["speed"]) > 8.0, "10 -> %.1f m/s in 3 s" % glide["speed"])
	var crest := _hover_sim(8.0, 4.0, Vector3(0, 0, -16), 12.0)
	_check("hover: a crest that drops away launches the board", bool(crest["flew"]), "peak ride %.2f m" % crest["max_ride"])


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# --- surf physics, no scene ------------------------------------------------------

func _slope_n(deg: float, downhill: Vector3 = Vector3.FORWARD) -> Vector3:
	# normal of a plane descending along `downhill`
	var a := deg_to_rad(deg)
	return (Vector3.UP * cos(a) + downhill.normalized() * sin(a)).normalized()


func _run(s: SwordSurf, n: Vector3, dir: Vector3, brake: bool, seconds: float) -> Dictionary:
	var res := {}
	for i in int(seconds * 60.0):
		res = s.step(n, dir, brake, 9.81, 1.0 / 60.0)
	return res


func _surf_unit() -> void:
	var s := SwordSurf.new()
	s.start(Vector3.ZERO, Vector3.FORWARD)
	_run(s, Vector3.UP, Vector3.ZERO, false, 1.0)
	_check("static friction: a resting board stays still on flat sand", s.speed() < 0.01, "%.3f m/s" % s.speed())
	s.start(Vector3.ZERO, Vector3.FORWARD)
	_run(s, _slope_n(5.0), Vector3.ZERO, false, 1.0)
	_check("static friction holds on a gentle 5 deg slope", s.speed() < 0.01, "%.3f m/s" % s.speed())
	s.start(Vector3.ZERO, Vector3.FORWARD)
	_run(s, _slope_n(30.0), Vector3.ZERO, false, 1.0)
	var v30 := s.speed()
	_check("gravity along a 30 deg slip face accelerates the board", v30 > 3.0 and v30 < 6.0, "%.2f m/s after 1 s" % v30)
	s.start(Vector3(0, 0, -8), Vector3.FORWARD)
	var exit := false
	var t := 0.0
	while t < 30.0 and not exit:
		exit = _run(s, Vector3.UP, Vector3.ZERO, false, 0.5)["exit"]
		t += 0.5
	_check("flat sand slows the board gradually and the rider steps off", exit and t > 4.0, "stopped after %.1f s" % t)
	var a := SwordSurf.new()
	var b := SwordSurf.new()
	a.start(Vector3(0, 0, -10), Vector3.FORWARD)
	b.start(Vector3(0, 0, -10), Vector3.FORWARD)
	for i in 120:
		a.step(_slope_n(12.0), Vector3.ZERO, false, 9.81, 1.0 / 60.0)
		b.step(_slope_n(12.0), Vector3(1.0 if (i / 30) % 2 == 0 else -1.0, 0, -0.2).normalized(), false, 9.81, 1.0 / 60.0)
	_check("aggressive turning costs speed", b.speed() < a.speed() - 0.5, "straight %.1f vs carving %.1f m/s" % [a.speed(), b.speed()])
	var c := SwordSurf.new()
	c.start(Vector3(0, 0, -6), Vector3.FORWARD)
	_run(c, _slope_n(25.0), Vector3.ZERO, true, 1.0)
	var braked := c.speed()
	c.start(Vector3(0, 0, -6), Vector3.FORWARD)
	_run(c, _slope_n(25.0), Vector3.ZERO, false, 1.0)
	_check("sword braking drags the speed down", braked < c.speed() - 2.0, "%.1f vs %.1f m/s" % [braked, c.speed()])
	# crest: uphill at speed, then the surface drops away steeply
	var k := SwordSurf.new()
	k.start(Vector3(0, 0, -14), Vector3.FORWARD)
	_run(k, _slope_n(-12.0), Vector3.ZERO, false, 0.2)
	var launch: bool = k.step(_slope_n(32.0), Vector3.ZERO, false, 9.81, 1.0 / 60.0)["launch"]
	_check("crossing a crest at speed launches the rider", launch)
	var l := SwordSurf.new()
	l.start(Vector3(0, 0, -10), Vector3.FORWARD)
	var v1 := l.land(6.0, Vector3(0, 0, -10))
	var v2 := l.land(13.0, Vector3(0, 0, -10))
	var v3 := l.land(19.0, Vector3(0, 0, -10))
	l.heading = Vector3.RIGHT
	var v4 := l.land(4.0, Vector3(0, 0, -10))
	_check("landings depend on impact speed and board alignment", v1 == "clean" and v2 == "rough" and v3 == "fall" and v4 == "fall",
		"%s %s %s %s" % [v1, v2, v3, v4])


# --- terrain ----------------------------------------------------------------------

func _terrain() -> void:
	var t: JourneyTerrain = j.terrain
	_check("baked heightfield loaded", t.heights.size() == t.n * t.n and t.n == 1101, "%d samples" % t.heights.size())
	var space := (j as Node3D).get_world_3d().direct_space_state
	var worst := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in 24:
		var x := rng.randf_range(-400, 400)
		var z := rng.randf_range(-400, 400)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -200, z), 1)
		q.collide_with_areas = false
		var hit := space.intersect_ray(q)
		if hit.is_empty() or not (hit["collider"] as Node).is_in_group("sand"):
			continue
		worst = maxf(worst, absf((hit["position"] as Vector3).y - t.height(x, z)))
	_check("height() agrees with the collision surface", worst < 0.06, "worst %.3f m" % worst)
	var stats: Dictionary = t.layout["stats"]
	var hist: Array = stats.get("slope_hist", [])
	var lee := 0
	for b in range(28, 37):
		lee += int(hist[b]) if b < hist.size() else 0
	_check("slip faces at the angle of repose exist (28-36 deg)", lee > 2000, "%d cells" % lee)
	var kinds: Dictionary = t.layout["kinds"]
	_check("barchans dominate, with transverse and seif ridges", int(kinds["barchan"]) > int(kinds["transverse"]) and int(kinds["seif"]) > 0, str(kinds))
	_check("main route keeps momentum (few stalls after descents)", int(stats["route_stalls"]) <= 4, "%d stalls" % int(stats["route_stalls"]))
	var spheres := 0
	for mi in j.world.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).mesh is SphereMesh and (mi as Node).owner == null and not str((mi as Node).get_path()).contains("Oasis") and (mi as MeshInstance3D).scale.y < (mi as MeshInstance3D).scale.x:
			spheres += 1
	_check("no sphere sand mounds: sand comes from the heightfield", spheres == 0, "%d" % spheres)
	var k0: Dictionary = t.layout["ksars"][0]
	# (two wells from the baked ksour, a third in the planned town's ksar)
	_check("ksar layout from the bake", k0["houses"].size() >= 15 and j.world.wells.size() == 3, "%d houses, %d wells" % [k0["houses"].size(), j.world.wells.size()])
	await _frames(1)


# --- player, surfing in the scene, sand ---------------------------------------------

func _player_and_sand() -> void:
	var p: Player = j.player
	_check("journey player uses the boy model", p.journey_mode and p.model is BoyModel and (p.model as BoyModel).anim.get_animation_list().size() >= 70)
	var d: SandDeform = j.deform
	var flat_p := d.prominence(Vector3(10, 0, 470))
	var face := _find_face(j.terrain, Vector2(-60, 400), 90.0)
	var face_p := d.prominence(face)
	_check("prints are subtle on flat reg and prominent on slip faces", flat_p < 0.4 and face_p > 0.8, "flat %.2f, face %.2f" % [flat_p, face_p])
	# walk: footprints stamp
	var t: JourneyTerrain = j.terrain
	p.global_position = Vector3(10, t.height(10, 470) + 0.3, 470)
	p.velocity = Vector3.ZERO
	await _frames(10)
	var before := d.stamps_sent
	GameInput.touch_move = Vector2(0, -0.6)
	await _frames(150)
	GameInput.touch_move = Vector2.ZERO
	_check("walking presses footprints into the sand", d.stamps_sent - before >= 4, "%d prints" % (d.stamps_sent - before))
	# surf down the slip face from above
	var top := face + Vector3(0, 0, 1.5)
	p.global_position = Vector3(top.x, t.height(top.x, top.z) + 0.3, top.z)
	p.velocity = Vector3.ZERO
	var fn := t.normal_at(top.x, top.z)
	p.ground_vel = Vector3(fn.x, 0, fn.z).normalized() * 2.0
	p.reset_motion()
	await _frames(45)
	p.ground_vel = Vector3(fn.x, 0, fn.z).normalized() * 2.0
	GameInput.press("special")
	await _frames(2)
	GameInput.release("special")
	await _frames(6)
	_check("SPECIAL drops the sword under the feet (surf)", p.state == Player.State.SURF, p.state_name())
	before = d.stamps_sent
	# both his feet stay on the blade, down the slope as well. (He leaned back
	# from it, and the front one hung in the air at the end of a straight leg)
	var m := p.model as BoyModel
	var feet := {"off": 0.0, "n": 0, "on": 0}
	var see := func() -> void:
		if m._mount_t >= 0.0 or m._on_blade < 1.0:
			return
		feet["on"] += 1
		if feet["on"] < 12:                        # (he has just come down on it and gives in his knees)
			return
		var flat: Vector3 = m.foot_keep.board_up
		for n: String in ["LeftFoot", "RightFoot"]:
			var at := (m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(n))).origin
			feet["off"] = maxf(feet["off"], absf((at - m.sword.global_position).dot(flat) - (BoyModel.FOOT_Y - BoyModel.BOARD_AT.y)))
			feet["n"] += 1
	m.skel.skeleton_updated.connect(see)
	await _frames(60)
	m.skel.skeleton_updated.disconnect(see)
	_check("the sword carves a continuous trail", d.stamps_sent - before >= 8, "%d segments" % (d.stamps_sent - before))
	_check("both feet stay on the blade as he rides down (< 1.5 cm off it)", feet["off"] < 0.015 and feet["n"] > 40, "%.1f cm, %d looks" % [feet["off"] * 100.0, feet["n"]])
	GameInput.press("dodge")
	await _frames(20)
	var braking: bool = p.surf.braking
	GameInput.release("dodge")
	_check("holding DODGE while surfing brakes", braking)
	GameInput.press("special")
	await _frames(2)
	GameInput.release("special")
	await _frames(30)


## The live blade and the world: a chop bites into the sand (a spray and a
## gash), a swing into a wall rebounds (sparks, recoil, the swing lost).
func _blade_and_world() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var home := p.global_position
	var home_yaw := p.rotation.y
	var at := Vector3(10, t.height(10, 470) + 0.3, 470)
	p.global_position = at
	p.rotation.y = 0.0
	p.reset_motion()
	p.stamina = p.max_stamina
	p.combo_step = 0
	await _frames(20)
	# on flat reg the chop's tip passes ~10 cm over the sand; on a rise it
	# bites: a low mound (12 cm proud) where the cut comes down, front-right
	var mound := StaticBody3D.new()
	mound.collision_layer = Combat.LAYER_WORLD
	var ms := CollisionShape3D.new()
	var mb := BoxShape3D.new()
	mb.size = Vector3(1.6, 0.24, 1.6)
	ms.shape = mb
	mound.add_child(ms)
	j.add_child(mound)
	var g := p.global_position
	mound.global_position = Vector3(g.x + 1.3, t.height(g.x + 1.3, g.z - 1.3) + 0.0, g.z - 1.3)
	await _frames(2)
	var s0 := int(p.stats.get("sand_strikes", 0))
	GameInput.press("attack")
	await _frames(2)
	GameInput.release("attack")
	await _frames(70)
	_check("a chop bites into the sand (spray + gash)", int(p.stats.get("sand_strikes", 0)) > s0, "%d" % (int(p.stats.get("sand_strikes", 0)) - s0))
	mound.queue_free()
	# a wall 0.9 m ahead
	var wall := StaticBody3D.new()
	wall.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(4, 4, 0.4)
	cs.shape = bx
	wall.add_child(cs)
	j.add_child(wall)
	p.global_position = at
	p.rotation.y = 0.0
	p.reset_motion()
	await _frames(30)
	wall.global_position = p.global_position + Vector3(0, 1.5, -1.1)
	p.stamina = p.max_stamina
	p.combo_step = 0
	await _frames(4)
	var w0 := int(p.stats.get("wall_bounces", 0))
	GameInput.press("attack")
	await _frames(2)
	GameInput.release("attack")
	var recoiled := false
	for i in 70:
		await _frames(1)
		if int(p.stats.get("wall_bounces", 0)) > w0:
			recoiled = p.state == Player.State.HITSTUN
			break
	_check("a swing into a wall rebounds (Dark Souls wall bounce)", recoiled, "%d bounces, %s" % [int(p.stats.get("wall_bounces", 0)) - w0, p.state_name()])
	wall.queue_free()
	await _frames(40)
	p.global_position = home
	p.rotation.y = home_yaw
	p.reset_motion()
	await _frames(10)


func _find_face(t: JourneyTerrain, c: Vector2, r: float) -> Vector3:
	var best := Vector3(c.x, 0, c.y)
	var bs := 0.0
	for x in range(int(c.x - r), int(c.x + r), 3):
		for z in range(int(c.y - r), int(c.y + r), 3):
			var n := t.normal_at(x, z)
			var slope := rad_to_deg(acos(n.y))
			if n.z < -0.3 and slope > bs and slope < 36.0:
				bs = slope
				best = Vector3(x, t.height(x, z), z)
	return best


# --- wells ---------------------------------------------------------------------------

func _wells() -> void:
	var p: Player = j.player
	var working: Well = null
	var dry: Well = null
	for w in j.world.wells:
		if w.working:
			working = w
		else:
			dry = w
	_check("one working well and one dry well", working != null and dry != null)
	_check("the dry well cannot be used", not dry.can_interact() and dry.prompt_text() == "Dry well")
	p.reset_motion()
	var wp := working.global_position + Vector3(0, 0, 1.9)
	p.global_position = Vector3(wp.x, j.terrain.height(wp.x, wp.z) + 0.3, wp.z)
	p.hp = 20.0
	j.day_night.skip_to(0.9)
	await _frames(45)
	_check("standing at the well offers it", p.current_interactable == working, working.prompt_text())
	GameInput.press("act")
	await _frames(2)
	GameInput.release("act")
	# up to the rim, and his hand goes into the bucket (which comes to his side)
	var sk: Skeleton3D = (p.model as BoyModel).skel
	var least := INF
	for i in 424:
		await get_tree().physics_frame
		var hand := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftMiddleProximal")).origin
		least = minf(least, hand.distance_to(working.bucket.global_position + Vector3(0, 0.15, 0)))
	var off := Combat.flat(p.global_position - working.global_position).length()
	_check("he steps up to the rim and takes his water out of the bucket", absf(off - Well.RIM) < 0.1 and least < 0.25, "%.2f m from the middle, hand %.2f m from the bucket's mouth" % [off, least])
	_check("drinking restores health", p.hp == p.max_hp, "%.0f" % p.hp)
	_check("resting at night skips to dawn", not j.day_night.is_night(), "time %.3f" % j.day_night.time)
	var save := JourneySave.load_checkpoint()
	_check("the well saves progress (checkpoint + respawn point)", save.get("well", "") != "" and p.spawn_point.distance_to(working.global_position) < 4.0)


# --- day and night -------------------------------------------------------------------

func _astronomy() -> void:
	var dn: DayNight = j.day_night
	dn.skip_to(0.0)
	var night := dn.night_amount()
	dn.skip_to(0.5)
	var noon := dn.night_amount()
	var noon_dir := dn.sun_direction()
	dn.skip_to(0.25)
	var rise := dn.sun_direction()
	_check("midnight is night, noon is day", night > 0.95 and noon < 0.05)
	_check("the sun rises in the east and crosses the southern sky", rise.x > 0.95 and noon_dir.z > 0.2 and noon_dir.y > 0.85)
	var pole := dn.pole_direction()
	var el := rad_to_deg(asin(pole.y))
	_check("the Pole Star hangs due north at the latitude angle", pole.z < -0.9 and absf(el - 20.5) < 1.0, "elevation %.1f" % el)


# --- jinn ----------------------------------------------------------------------------

func _jinn() -> void:
	var p: Player = j.player
	var dir: JinnDirector = j.director
	var t: JourneyTerrain = j.terrain
	p.global_position = Vector3(40, t.height(40, -150) + 0.3, -150)
	await _frames(5)
	j.day_night.skip_to(0.95)
	dir.enabled = true
	dir._spawn_cd = 0.0
	dir._night_t = 45.0
	await _frames(30)
	var kinds := dir.active_kinds()
	_check("at night the jinn come (shades and a tall walker)", "shade" in kinds and "walker" in kinds, str(kinds))
	var w: Jinn = null
	for jj in dir._active:
		if jj.get_meta("kind", "") == "watcher":
			w = jj
	if w == null:
		w = dir._spawn("watcher")
	await _frames(2)
	var hp := w.hp
	w.take_damage({"amount": 100.0, "element": Combat.Element.WATER, "from": p.global_position})
	_check("the watcher cannot be harmed: avoid it", w.hp == hp)
	j.day_night.skip_to(0.27)
	await _frames(100)
	_check("at dawn the jinn come apart", dir.active_kinds().is_empty(), str(dir.active_kinds()))
	dir.enabled = false


## The jinn's limbs use the swept system: a swipe lands on the boy's
## hurtboxes when he is within reach, never when he is out of it.
func _jinn_limbs() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	_check("the boy has bone hurtboxes", p.hurtboxes.size() >= 8, "%d" % p.hurtboxes.size())
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var results := []
	for behind in [false, true]:
		var c := Vector3(60, 0, -170)
		p.respawn()          # (respawn moves him to the well: place him after)
		p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
		p.rotation.y = 0.0
		var jn: Jinn = j.director._spawn("shade")
		jn.ai_enabled = false
		# within reach, or 4 m away (beyond what the strike's step and the
		# claws can cover in its active frames)
		var at := c + Vector3(0, 0, 1.25 if not behind else 4.0)
		jn.global_position = Vector3(at.x, t.height(at.x, at.z), at.z)
		jn.rotation.y = Combat.yaw_for(Vector3(0, 0, -1))
		jn.target = p
		await _frames(3)
		var hits0: int = p.stats["hits_taken"]
		jn.force_attack("swipe")
		for f in int((jn.telegraph_time("swipe") + 0.4) * 60.0):
			await _frames(1)
		results.append(int(p.stats["hits_taken"]) - hits0)
		jn.queue_free()
		await _frames(2)
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)
	_check("a jinn's swipe lands on the boy in front of it", results[0] >= 1, "%d hits" % results[0])
	_check("and never on him out of its reach", results[1] == 0, "%d hits" % results[1])


## A jinn that means to rake him comes near enough first and has a step in the
## blow: it used to rake the air before a boy who only stood there. And a blade
## held up to it stops the claws: they went through blade and boy.
func _jinn_rakes() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	for size: float in [0.75, 1.05]:
		for guards in [false, true]:
			var c := Vector3(60, 0, -170)
			p.respawn()
			p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
			p.rotation.y = 0.0
			var jn := Jinn.new()
			jn.ai_enabled = false
			jn.visual_scale = size
			jn.max_hp = 500.0
			j.add_child(jn)
			var at := c + Vector3(0, 0, -3.2)
			jn.global_position = Vector3(at.x, t.height(at.x, at.z) + 0.05, at.z)
			jn.rotation.y = Combat.yaw_for(Vector3(0, 0, 1))
			jn.target = p
			await _frames(5)
			if guards:
				p._set_lock(jn)
				GameInput.press("dodge")
				await _frames(35)
			var hits0: int = p.stats["hits_taken"]
			var blocks0: int = p.stats["blocks"]
			jn._enter(Jinn.S.CIRCLE)
			jn.go_for("swipe")
			var goes_first := jn.means == "swipe" and jn.state == Jinn.S.CIRCLE
			var from := -1.0
			var through := 9.0
			for f in 240:
				await _frames(1)
				if jn.state == Jinn.S.TELEGRAPH and from < 0.0:
					from = Combat.flat(jn.global_position - p.global_position).length()
				if from >= 0.0 and (jn.state == Jinn.S.ATTACK or jn.state == Jinn.S.RECOVER):
					var claws: Vector3 = jn._limb_segment(Jinn.LIMBS_ARMS[1])[1]
					through = minf(through, (claws - p.global_position).dot(p._forward()))
				if jn.state == Jinn.S.RECOVER and jn.state_time > 0.35:
					break
			var how := "%.2f high, it struck from %.2f m, %s" % [size / 0.75, from, jn.last_result]
			_check("a jinn comes near enough before it rakes", goes_first and from > 0.5 and from <= jn.blow_from("swipe") + 0.05, how)
			if not guards:
				_check("and its claws reach a boy who only stands there", int(p.stats["hits_taken"]) == hits0 + 1, how)
			else:
				_check("a raised blade takes the claws", int(p.stats["blocks"]) == blocks0 + 1 and int(p.stats["hits_taken"]) == hits0 and not jn.clash.is_empty(), how)
				_check("they stop there and do not come out behind him", through > 0.1, "%.2f m before his middle" % through)
				var line: Array = p.blade_in_the_way()
				_check("they meet on the steel", not line.is_empty() and jn.clash.size() == 4 and Geometry3D.get_closest_point_to_segment(jn.clash[0], line[0], line[1]).distance_to(jn.clash[0]) < 0.45, "")
				GameInput.release("dodge")
			p._set_lock(null)
			jn.queue_free()
			await _frames(10)
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## A cut throws a jinn back by almost a metre. The second and the third go
## after it and land too (they used to cut the air before it).
func _combo_follows() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var c := Vector3(60, 0, -170)
	p.respawn()
	p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
	p.rotation.y = 0.0
	p.combo_step = 0
	var jn: Jinn = j.director._spawn("shade")
	jn.ai_enabled = false
	jn.max_hp = 500.0
	jn.hp = 500.0
	jn.global_position = Vector3(c.x, t.height(c.x, c.z - 1.7), c.z - 1.7)
	jn.rotation.y = Combat.yaw_for(Vector3(0, 0, 1))
	await _frames(20)
	p.stamina = p.max_stamina
	var landed := []
	var hp := jn.hp
	var thrown := 0.0
	for f in 200:
		if f % 12 == 0 and landed.size() < 3 and p.combo_step < 2:
			GameInput.press("attack")
		elif f % 12 == 2:
			GameInput.release("attack")
		await _frames(1)
		if jn.hp < hp:
			hp = jn.hp
			landed.append(p.combo_step)
			if landed.size() == 1:                     # (met at a run, and stepping back itself, it is so far off)
				jn.knock_velocity = Combat.flat(jn.global_position - p.global_position).normalized() * 10.0
		thrown = maxf(thrown, Combat.flat(jn.global_position - c).length() - 1.7)
	_check("the second and the third cut go after whom the first threw back", landed == [0, 1, 2], "landed: %s, it was driven %.1f m" % [landed, thrown])
	jn.queue_free()
	await _frames(2)
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## His cuts have weight (owner: "I don't feel any weight to the hits of the
## character on the enemies"): whom they meet is folded over the blade or spun
## round and driven off, on its own feet, the way the blade goes; blade and body
## hold each other for a moment while the rest of the world goes on. Even what is
## about to strike is stopped, unless a heavy one has thrown it just before.
func _has_weight() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var held := {}
	var blade: BladeTracker = p.model.blade
	for what: String in ["first", "second", "third", "heavy", "late", "firm", "fells", "far"]:
		p.respawn()
		p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
		p.rotation.y = 0.0
		p.stamina = p.max_stamina
		var jn: Jinn = j.director._spawn("shade")
		jn.ai_enabled = false
		jn.max_hp = 500.0 if what != "fells" else 5.0
		jn.hp = jn.max_hp
		var z := -170.0 - (1.5 if what != "far" else 2.9)
		jn.global_position = Vector3(60, t.height(60, z), z)
		jn.rotation.y = PI
		await _frames(20)
		var sk := jn._skel
		var now := {}
		var see := func() -> void:
			for b: String in ["head", "hips"]:
				now[b] = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b))).origin
		sk.skeleton_updated.connect(see)
		await _frames(3)
		var n: int = {"second": 1, "third": 2}.get(what, 0)
		p.combo_step = n
		p._start_attack(Player.HEAVY_ATTACK if what == "heavy" else Player.COMBO[n], what == "heavy")
		var hp := jn.hp
		var head: Vector3 = now["head"]
		var at := jn.global_position
		var hit := -1
		var stuck := 0
		var lean := 0.0
		var back := 0.0
		var world := 1.0
		var clip := ""
		var way := Vector3.ZERO
		var said := [Vector3.ZERO]
		jn.struck.connect(func(info: Dictionary) -> void: said[0] = Combat.flat(info["velocity"]).normalized())
		var tip := blade.t1
		for i in 170:
			if (what == "late" or what == "firm") and hit < 0:                # (its arm is nearly up as he meets it)
				if what == "firm":
					jn._steady = 1.0
				jn.current = "swipe"
				jn.state = Jinn.S.TELEGRAPH
				jn.state_time = jn.telegraph_time("swipe") * 0.8
			await _frames(1)
			if not is_instance_valid(jn) or jn.is_queued_for_deletion():
				break
			if hit < 0 and jn.hp < hp:
				hit = i
				clip = jn._anim_clip
				at = jn.global_position
			if hit >= 0:
				world = minf(world, Engine.time_scale)
				if i > hit + 1 and stuck == i - hit - 2 and blade.t1.distance_to(tip) * 60.0 < 6.0:
					stuck += 1
				if i == hit + 4:
					clip = jn._anim_clip
				if i < hit + 30:
					lean = maxf(lean, rad_to_deg((now["head"] - now["hips"]).angle_to(Vector3.UP)))
				if i == hit + 26:
					back = Combat.flat((now["head"] as Vector3) - head).length()
				if i == hit + 80:
					way = Combat.flat(jn.global_position - at)
			tip = blade.t1
		var off := Vector3(0, 0, -1) * 0.7 + (said[0] as Vector3) * 0.7
		held[what] = stuck
		match what:
			"first", "second":
				_check("the %s cut folds it over the blade" % what, clip.begins_with("ink/InkFold") and lean > 35.0 and back > 0.35, "%s, leans %.0f degrees, its head goes %.2f m" % [clip, lean, back])
				_check("... and drives it back a step, the way the blade goes", way.length() > 0.45 and way.length() < 1.2 and way.normalized().dot(off.normalized()) > 0.8, "%.2f m" % way.length())
			"third", "heavy":
				_check("the %s one spins it round and sends it staggering off" % what, clip.begins_with("ink/InkSpin") and lean > 45.0 and way.length() > 1.0 and way.normalized().dot(off.normalized()) > 0.8, "%s, leans %.0f degrees, goes %.2f m" % [clip, lean, way.length()])
			"far":
				_check("he steps in to one that stands nearly three metres off", hit >= 0, "%d ticks" % hit)
			"late":
				_check("a light cut breaks off a blow that is on its way", hit >= 0 and clip.begins_with("ink/InkFold"), clip)
			"firm":
				_check("... but not that of one who stands firm again after a heavy one", hit >= 0 and not clip.begins_with("ink/InkFold") and jn.state != Jinn.S.STAGGER, "%s, %s" % [clip, jn.state_name()])
			"fells":
				_check("when one falls the world goes slowly for a moment, then on again", world < 0.5 and Engine.time_scale > 0.99, "%.2f of its pace, then %.2f" % [world, Engine.time_scale])
		if what == "first":
			_check("the blade is held in it, and the world does not stand still for that", stuck >= 4 and stuck < 14 and world > 0.99, "%d ticks" % stuck)
		if is_instance_valid(jn):
			jn.queue_free()
		await _frames(2)
	_check("a heavy one is held longer", held["heavy"] > held["first"] + 3, "%d ticks, %d" % [held["heavy"], held["first"]])
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## A blow that meets him throws him the way it goes, and his feet catch him.
## (He used to duck on the spot, whichever side it came from, and his feet were
## pushed up to 90 cm along the sand.)
func _is_struck() -> void:
	var p: Player = j.player
	var yaw: float = p.camera_rig.yaw
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var m := p.model as BoyModel
	var over := func(at: Vector3) -> float:                                    # (how high over the sand, as his feet find it: the physics' ground)
		var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at - Vector3.UP * 3.0, Combat.LAYER_WORLD))
		return at.y - (hit["position"] as Vector3).y if not hit.is_empty() else 9.9
	for c: Array in [["ahead", 0.0, false, "Back"], ["ahead", 0.0, true, "Back"], ["his left", 90.0, true, "Right"], ["his right", -90.0, true, "Left"], ["behind", 180.0, false, "Fore"]]:
		p.respawn()
		p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
		p.rotation.y = 0.0
		var jn: Jinn = j.director._spawn("shade")
		jn.ai_enabled = false
		var off := Vector3.FORWARD.rotated(Vector3.UP, deg_to_rad(c[1])) * 1.6
		jn.global_position = Vector3(60, t.height(60, -110), -110)              # (so far off he does not turn to it)
		await _frames(60)
		var now := {}
		var see := func() -> void:
			for b: String in ["LeftFoot", "RightFoot"]:
				now[b] = (m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(b))).origin
		m.skel.skeleton_updated.connect(see)
		await _frames(2)
		var at := p.global_position
		var was := now.duplicate()
		var slid := {"LeftFoot": 0.0, "RightFoot": 0.0}
		var low := {}                                                          # (how high each ankle is over the sand as he stands)
		for f: String in slid:
			low[f] = over.call(now[f])
		var free := -1
		var hard: bool = c[2]
		jn.global_position = at + off
		p.receive_attack({"damage": 1.0, "knockback": 6.0 if hard else 3.0, "stun": 0.5 if hard else 0.35}, jn)
		var clip := ""
		var held := jn.held
		for i in 60:
			await _frames(1)
			if i == 3:
				clip = m.anim_name
			for f: String in slid:                                            # (as long as he reels: then he turns to it)
				if free < 0 and over.call(now[f]) < low[f] + 0.02:
					slid[f] += Combat.flat(now[f] - was[f]).length() if was.has(f + "low") else 0.0
					was[f + "low"] = true
				else:
					was.erase(f + "low")
				was[f] = now[f]
			if free < 0 and p.state == Player.State.MOVE:
				free = i
		m.skel.skeleton_updated.disconnect(see)
		var way := Combat.flat(p.global_position - at)
		var what: String = "%s blow from %s" % ["a hard" if hard else "a light", c[0]]
		_check("%s throws him away from it" % what, clip == "moves/Struck" + String(c[3]) + ("Hard" if hard else "") and way.normalized().dot(-off.normalized()) > 0.95 and way.length() > (0.55 if hard else 0.20) and way.length() < (1.0 if hard else 0.5), "%s, %.2f m" % [clip, way.length()])
		_check("... and his feet catch him, they are not pushed along the sand", maxf(slid["LeftFoot"], slid["RightFoot"]) < 0.25, "%.2f m and %.2f m, at rest %.3f and %.3f over it" % [slid["LeftFoot"], slid["RightFoot"], low["LeftFoot"], low["RightFoot"]])
		_check("... he answers again soon", free > 20 and free < (52 if hard else 34), "%d ticks" % free)
		if c[1] == 0.0:
			_check("... and it holds both of them where it meets him", held > (0.09 if hard else 0.04), "%.2f s" % held)
			# once more while he still reels: it begins anew
			p.receive_attack({"damage": 1.0, "knockback": 3.0, "stun": 0.35}, jn)
			await _frames(16)
			var first := m.anim.current_animation_position
			p.receive_attack({"damage": 1.0, "knockback": 3.0, "stun": 0.35}, jn)
			await _frames(4)
			_check("... struck again he is thrown again", m.anim_name == "moves/StruckBack" and m.anim.current_animation_position < first - 0.05, "%.2f s, then %.2f s" % [first, m.anim.current_animation_position])
			await _frames(30)
			GameInput.touch_move = Vector2(0, 1)
			await _frames(8)
			_check("... and as soon as he wants to go on he goes", not m.anim_name.begins_with("moves/Struck") and Combat.flat(p.velocity).length() > 0.4, "%s, %.1f m/s" % [m.anim_name, Combat.flat(p.velocity).length()])
			GameInput.touch_move = Vector2.ZERO
		jn.queue_free()
		await _frames(2)
	p.camera_rig.yaw = yaw
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Round to a jinn that is suddenly beside or behind him he goes on his feet, one
## after the other. (His hips spun at 1200 degrees a second, he was round in a
## quarter of a second, and one foot was dragged 63 cm over the sand.)
func _steps_round() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var m := p.model as BoyModel
	var over := func(at: Vector3) -> float:
		var hit := p.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at - Vector3.UP * 3.0, Combat.LAYER_WORLD))
		return at.y - (hit["position"] as Vector3).y if not hit.is_empty() else 9.9
	for deg: float in [90.0, -90.0, 180.0]:
		p.respawn()
		p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
		p.rotation.y = 0.0
		var jn: Jinn = j.director._spawn("shade")
		jn.ai_enabled = false
		jn.global_position = Vector3(60, t.height(60, -172.6), -172.6)
		await _frames(90)
		var now := {}
		var see := func() -> void:
			for b: String in ["Hips", "LeftFoot", "RightFoot"]:
				now[b] = m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(b))
		m.skel.skeleton_updated.connect(see)
		await _frames(3)
		var from := p.rotation.y
		var off := Vector3.FORWARD.rotated(Vector3.UP, from + deg_to_rad(deg)) * 2.6
		jn.global_position = Vector3(p.global_position.x + off.x, t.height(p.global_position.x + off.x, p.global_position.z + off.z), p.global_position.z + off.z)
		var was := now.duplicate()
		var low := {}
		var slid := {"LeftFoot": 0.0, "RightFoot": 0.0}
		var steps := {"LeftFoot": 0, "RightFoot": 0}
		var up := {}
		for f: String in slid:
			low[f] = over.call(now[f].origin)
		var both := 0
		var most := 0.0
		var there := -1
		for i in 90:
			await _frames(1)
			most = maxf(most, absf(rad_to_deg(angle_difference((was["Hips"].basis as Basis).get_euler().y, (now["Hips"].basis as Basis).get_euler().y))) * 60.0)
			if there < 0 and absf(rad_to_deg(angle_difference(from, p.rotation.y))) > absf(deg) * 0.95:
				there = i
			for f: String in slid:
				if over.call(now[f].origin) < low[f] + 0.012:
					slid[f] += Combat.flat(now[f].origin - was[f].origin).length()
					up[f] = false
				elif not up.get(f, false):
					up[f] = true
					steps[f] += 1
			both += 1 if up["LeftFoot"] and up["RightFoot"] else 0
			was = now.duplicate()
		m.skel.skeleton_updated.disconnect(see)
		_check("round by %d degrees he goes on his feet" % int(deg), steps["LeftFoot"] >= 1 and steps["RightFoot"] >= 1 and both == 0 and maxf(slid["LeftFoot"], slid["RightFoot"]) < 0.14, "%d and %d steps, slides %.2f and %.2f m, both off the sand %d ticks" % [steps["LeftFoot"], steps["RightFoot"], slid["LeftFoot"], slid["RightFoot"], both])
		_check("... no quicker than they carry him, and soon enough", most < 330.0 and there > 0 and there < (36 if absf(deg) < 100.0 else 54), "%.0f degrees a second at most, there after %d ticks" % [most, there])
		jn.queue_free()
		await _frames(2)
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Into a cut he steps: the foot that carries him to the jinn is off the sand and
## comes down with the blow. (It glided there flat, 2 m long.)
func _steps_in() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var m := p.model as BoyModel
	for n in 3:
		p.respawn()
		p.global_position = Vector3(23, t.height(23, 319) + 0.05, 319)
		p.rotation.y = 0.0
		p.stamina = p.max_stamina
		var jn: Jinn = j.director._spawn("shade")
		jn.ai_enabled = false
		jn.max_hp = 500.0
		jn.hp = 500.0
		jn.global_position = Vector3(23, t.height(23, 316.1), 316.1)
		await _frames(60)
		var now := {}
		var see := func() -> void:
			for b: String in ["LeftFoot", "RightFoot"]:
				now[b] = (m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(b))).origin
		m.skel.skeleton_updated.connect(see)
		await _frames(3)
		var space := p.get_world_3d().direct_space_state
		var over := func(at: Vector3) -> float:
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at + Vector3.UP * 3.0, at - Vector3.UP * 3.0, Combat.LAYER_WORLD))
			return at.y - (hit["position"] as Vector3).y if not hit.is_empty() else 9.9
		p.combo_step = n
		p._start_attack(Player.COMBO[n], false)
		var was := now.duplicate()
		var low := {"LeftFoot": over.call(now["LeftFoot"]), "RightFoot": over.call(now["RightFoot"])}
		var slid := {"LeftFoot": 0.0, "RightFoot": 0.0}
		var went := {"LeftFoot": 0.0, "RightFoot": 0.0}
		var high := 0.0
		for i in 80:
			await _frames(1)
			for f: String in slid:
				var go := Combat.flat(now[f] - was[f]).length()
				var h: float = over.call(now[f]) - low[f]
				went[f] += go
				if h < 0.012:
					slid[f] += go
				if f == "RightFoot":
					high = maxf(high, h)
			was = now.duplicate()
		m.skel.skeleton_updated.disconnect(see)
		_check("into cut %d he steps, no foot glides there" % (n + 1), went["RightFoot"] > 1.0 and maxf(slid["LeftFoot"], slid["RightFoot"]) < 0.35 and high > 0.04, "his right foot goes %.2f m, up to %.0f cm high; on the sand slide %.2f and %.2f m" % [went["RightFoot"], high * 100.0, slid["LeftFoot"], slid["RightFoot"]])
		jn.queue_free()
		await _frames(2)
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Three cuts in a row: he gathers for each slower than he strikes. (Into the
## first he folded up at 3.5 m/s, his head over his hips, into the second at 2.8,
## and struck at 2.)
func _gathers() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var m := p.model as BoyModel
	p.respawn()
	p.global_position = Vector3(23, t.height(23, 319) + 0.05, 319)
	p.rotation.y = 0.0
	var jn: Jinn = j.director._spawn("shade")
	jn.ai_enabled = false
	jn.max_hp = 900.0
	jn.hp = 900.0
	jn.global_position = Vector3(23, t.height(23, 317.3), 317.3)
	await _frames(90)
	var now := [Vector3.ZERO]
	var see := func() -> void:
		now[0] = m.skel.global_basis * (m.skel.get_bone_global_pose(m.skel.find_bone("Head")).origin - m.skel.get_bone_global_pose(m.skel.find_bone("Hips")).origin)
	m.skel.skeleton_updated.connect(see)
	await _frames(3)
	p.combo_step = 0
	p.stamina = p.max_stamina
	p._start_attack(Player.COMBO[0], false)
	var most := [[0.0, 0.0], [0.0, 0.0], [0.0, 0.0]]          # each cut: before it, in it
	var was: Vector3 = now[0]
	for i in 240:
		if p.state == Player.State.ATTACK and p.state_time > float(p.current_attack["windup"]) + float(p.current_attack["active"]) and p.combo_step < 2:
			p.queued_attack = true
			p.stamina = p.max_stamina
		await _frames(1)
		var v: float = (now[0] - was).length() * 60.0
		was = now[0]
		if p.state != Player.State.ATTACK:
			continue
		var clip := m.attack_clip(false, p.combo_step)
		var cut := BoyBlow.thrown(float(p.current_attack["windup"]), m.cut_of(clip), m.way_of(clip))
		if p.state_time < cut.x:
			most[p.combo_step][0] = maxf(most[p.combo_step][0], v)
		elif p.state_time < cut.x + cut.y:
			most[p.combo_step][1] = maxf(most[p.combo_step][1], v)
	m.skel.skeleton_updated.disconnect(see)
	_check("before a cut he gathers, slower than he strikes", most[0][0] < 1.7 and most[1][0] < 2.0 and most[2][0] < 2.4 and most[0][0] > 0.2 and most[2][0] > 0.2 and most[0][0] < most[0][1] and most[1][0] < most[1][1], "his head over his hips goes %.1f / %.1f / %.1f m/s before the cuts, %.1f / %.1f / %.1f in them" % [most[0][0], most[1][0], most[2][0], most[0][1], most[1][1], most[2][1]])
	jn.queue_free()
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Struck in the middle of a row with the next cut already pressed, he begins
## again with the first one, in its own time. (He showed the spinning cut in the
## first one's: 2 s of moving in 1.5.)
func _begins_anew() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var m := p.model as BoyModel
	p.respawn()
	p.global_position = Vector3(23, t.height(23, 319) + 0.05, 319)
	p.rotation.y = 0.0
	var jn: Jinn = j.director._spawn("shade")
	jn.ai_enabled = false
	jn.max_hp = 900.0
	jn.hp = 900.0
	jn.global_position = Vector3(23, t.height(23, 317.3), 317.3)
	await _frames(60)
	p.combo_step = 0
	p.stamina = p.max_stamina
	p._start_attack(Player.COMBO[0], false)
	for i in 120:
		await _frames(1)
		if p.combo_step == 1 and p.state_time > 0.3:
			break
		p.queued_attack = p.combo_step == 0
	var second := m.anim_name
	p.queued_attack = true
	p.receive_attack({"damage": 1.0, "knockback": 3.0, "stun": 0.35}, jn)
	await _frames(3)
	var struck := p.state == Player.State.HITSTUN
	for i in 90:
		await _frames(1)
		if p.state == Player.State.MOVE:
			break
	p.stamina = p.max_stamina
	GameInput.press("attack")
	await _frames(1)
	GameInput.release("attack")
	for i in 30:
		await _frames(1)
		if p.state == Player.State.ATTACK:
			break
	await _frames(2)
	_check("struck in the middle of a row he begins again with the first cut", second == m.attack_clip(false, 1) and struck and p.state == Player.State.ATTACK and m.anim_name == m.attack_clip(false, 0) and p.combo_step == 0, "from %s, struck %s, then %s (step %d)" % [second, struck, m.anim_name, p.combo_step])
	jn.queue_free()
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Out of a run a blow does not nail him to the spot: his speed runs out under
## it. And he never slides into the one he aims at.
func _blow_from_run() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var c := Vector3(60, 0, -170)
	for foe in [false, true]:
		p.respawn()
		p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
		p.rotation.y = 0.0
		p.combo_step = 0
		var jn: Jinn = null
		await _frames(10)
		p.stamina = p.max_stamina
		var way := Vector3(0, 0, -1)
		if foe:                                    # he comes flying, as off the riding sword
			jn = j.director._spawn("shade")
			jn.ai_enabled = false
			jn.max_hp = 500.0
			jn.hp = 500.0
			jn.global_position = Vector3(c.x, t.height(c.x, c.z - 4.0), c.z - 4.0)
			await _frames(5)
		p.ground_vel = way * (28.0 if foe else p.move_speed * 1.5)
		p.velocity = p.ground_vel
		var was := p.ground_vel.length()
		GameInput.press("attack")
		await _frames(2)
		GameInput.release("attack")
		var after := Combat.flat(p.velocity).length()
		var from := p.global_position
		var near := INF
		for f in 45:
			await _frames(1)
			if foe:
				near = minf(near, Combat.flat(jn.global_position - p.global_position).length() - jn.radius)
		var far := Combat.flat(p.global_position - from).length()
		if foe:
			_check("he does not slide into the one he strikes at", near > 0.3 and near < 1.6, "%.2f m from its body at the nearest" % near)
			jn.queue_free()
			await _frames(2)
		else:
			_check("a blow out of a run lets his speed run out", after > was * 0.75 and far > 0.6 and far < 2.2 and Combat.flat(p.velocity).length() < 0.3, "%.1f m/s, then %.1f; he goes %.2f m on" % [was, after, far])
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Off the riding sword faster than he can run, he does not glide upright over
## the sand (he did): he slides on it, low, one foot out before him, until he
## has his pace; and comes to stand if nobody pushes him on.
func _skids_off() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var m := p.model as BoyModel
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var c := Vector3(60, 0, -170)
	# (a sound that is not on Juice's list is silent, and nothing says so)
	var dumb := []
	for f in DirAccess.get_files_at("res://game/audio"):
		if f.ends_with(".wav") and not Juice._streams.has(f.get_basename()):
			dumb.append(f)
	_check("every sound there is can be heard", dumb.is_empty() and Juice._streams.size() == Juice.SOUNDS.size(), "%d sounds, silent: %s" % [Juice._streams.size(), dumb])
	for on in [true, false]:
		p.respawn()
		p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
		p.rotation.y = 0.0
		await _frames(20)
		GameInput.touch_move = Vector2(0, -1)
		GameInput.press("special")
		await _frames(2)
		GameInput.release("special")
		await _frames(40)
		GameInput.press("element")
		await _frames(70)
		GameInput.release("element")
		var v := Combat.flat(p.velocity).length()
		if not on:
			GameInput.touch_move = Vector2.ZERO
		GameInput.press("special")
		await _frames(2)
		GameInput.release("special")
		var turned := 0.0
		var caught := false
		var blade := m.sword.global_basis.y.normalized()
		var low := INF
		var slid := 0
		var ahead := 0.0
		var hips := 0.0
		var first := 0.0
		var last := 0.0
		for f in 100:
			await _frames(1)
			if f < 30:
				turned = maxf(turned, rad_to_deg(blade.angle_to(m.sword.global_basis.y.normalized())))
				blade = m.sword.global_basis.y.normalized()
				caught = caught or m.in_hand
			var sk := m.skel
			var at := func(n: String) -> Vector3: return p.global_basis.inverse() * (sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin - p.global_position)
			hips = (at.call("Hips") as Vector3).y
			if m.skids:
				slid += 1
				if slid == 1:
					first = Combat.flat(p.velocity).length()
				last = Combat.flat(p.velocity).length()
				low = minf(low, hips)
				ahead = maxf(ahead, absf((at.call("LeftFoot") as Vector3).z - (at.call("RightFoot") as Vector3).z))
		_check("the sword comes up into his hand without a jump (< 18 degrees a tick)", turned > 3.0 and turned < 18.0 and caught, "%.0f degrees" % turned)
		var end := Combat.flat(p.velocity).length()
		var up := hips > low + 0.10 and not m.skids and (end > 4.0 if on else end < 0.2)
		_check("off the sword at speed he slides low, then %s" % ("runs on" if on else "stands"), v > 16.0 and slid > 8 and low < 0.62 and ahead > 0.35 and up, "%.0f m/s: %d steps from %.1f to %.1f m/s, hips %.2f m high, feet %.2f m apart; then %.1f m/s, hips %.2f" % [v, slid, first, last, low, ahead, end, hips])
	GameInput.touch_move = Vector2.ZERO
	p.air_horizontal = Vector3.ZERO
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## The stick thrown back at a run: he plants the foot that comes forward, goes
## round on it and runs off the other way. No joint is suddenly elsewhere, seen
## in the world's axes (with his body spun round over a foot held out before
## him, that foot went 30 cm in a step).
func _turns_round() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var m := p.model as BoyModel
	var sk := m.skel
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var hips := sk.find_bone("Hips")
	var way := {}
	for n in ["LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "Head"]:
		way[n] = PackedVector3Array()
	var now := {}
	var note := func() -> void:
		for n: String in way:
			now[n] = sk.global_basis * (sk.get_bone_global_pose(sk.find_bone(n)).origin - sk.get_bone_global_pose(hips).origin)
	sk.skeleton_updated.connect(note)
	p.respawn()
	p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
	p.rotation.y = 0.0
	await _frames(20)
	var did := 0
	var off := 0.0
	var slowest := INF
	for q: Vector2 in [Vector2(0, -1), Vector2(0, 1), Vector2(1, 0), Vector2(-1, 0), Vector2(0.5, -0.5)]:
		GameInput.touch_move = q
		var turned := false
		for f in 60:
			await _frames(1)
			for n: String in now:
				way[n].append(now[n])
			turned = turned or m.anim_name.begins_with("moves/TurnBack")
		did += 1 if turned else 0
		var v := Combat.flat(p.velocity)
		slowest = minf(slowest, v.length() / (p.move_speed * minf(q.length(), 1.0)))         # (of the pace he is asked for)
		off = maxf(off, rad_to_deg((-m.global_basis.z).angle_to(v.normalized())))
	GameInput.touch_move = Vector2.ZERO
	sk.skeleton_updated.disconnect(note)
	var worst := 0.0
	var where := ""
	for n: String in way:
		var w: PackedVector3Array = way[n]
		for i in range(3, w.size()):
			var k := (w[i] - 3.0 * w[i - 1] + 3.0 * w[i - 2] - w[i - 3]).length()
			if k > worst:
				worst = k
				where = "%s in step %d of %d" % [n, i, w.size()]
	_check("turned back at a run he goes round on his foot and runs on", did == 3 and slowest > 0.93 and off < 15.0, "%d times, then at %.2f of his pace at least, %.0f degrees off his way at most" % [did, slowest, off])
	_check("... and no joint of his jumps on the way", worst < 0.15, "kink %.2f m (%s)" % [worst, where])
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## The stab from behind: he raises the sword over the jinn in his own time (it was
## up over his head within a tenth of a second), and the jinn, which has not
## noticed him, stands where it is until it has landed.
func _stabs_from_behind() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var sk := (p.model as BoyModel).skel
	var hand := [Vector3.ZERO]
	var see := func() -> void:
		hand[0] = sk.get_bone_global_pose(sk.find_bone("RightHand")).origin - sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	sk.skeleton_updated.connect(see)
	p.respawn()
	p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
	p.rotation.y = 0.0
	p.stamina = p.max_stamina
	p.last_combat_time = p.now         # (with the sword in his hand, hanging down)
	await _frames(60)
	var jn: Jinn = j.director._spawn("shade")
	jn.global_position = p.global_position + Vector3(0, 0, -1.3)
	jn.max_hp = 900.0
	jn.hp = 900.0
	jn._enter(Jinn.S.CIRCLE)
	jn.rotation.y = 0.0
	var began := p._try_critical()
	var faces := jn.rotation.y
	var stood := jn.global_position
	var fast := 0.0
	var turned := 0.0
	var went := 0.0
	var at := 0.0
	await _frames(2)
	var was: Vector3 = hand[0]
	for i in 90:
		await _frames(1)
		if jn.hp < 900.0:
			at = p.state_time
			break
		if p.state_time < 0.45:
			fast = maxf(fast, was.distance_to(hand[0]) * 60.0)
		was = hand[0]
		turned = maxf(turned, absf(angle_difference(faces, jn.rotation.y)))
		went = maxf(went, stood.distance_to(jn.global_position))
	sk.skeleton_updated.disconnect(see)
	jn.queue_free()
	await _frames(70)
	p.respawn()
	_check("the stab from behind: he raises the sword in his own time (< 4 m/s), then it lands", began and at > 0.5 and fast < 4.0, "%.1f m/s, lands after %.2f s" % [fast, at])
	_check("... and the jinn that has not noticed him stands still for it", began and turned < 0.05 and went < 0.25, "turned %.0f degrees, went %.2f m" % [rad_to_deg(turned), went])


## The fire of his sign comes out of his open hand: the arm is out when it
## bursts (it was thrown .4 s after that), and nothing of him is flung about for
## it (his hips shot ahead at 8 m/s, the hand at 17).
func _throws_his_fire() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var sk := (p.model as BoyModel).skel
	var now := {}
	var see := func() -> void:
		var f := (sk.global_transform.affine_inverse() * (p.global_position))
		for n: String in ["LeftHand", "Head"]:
			now[n] = sk.global_basis * (sk.get_bone_global_pose(sk.find_bone(n)).origin - f)
	sk.skeleton_updated.connect(see)
	p.respawn()
	p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
	p.rotation.y = 0.0
	p.stamina = p.max_stamina
	await _frames(30)
	GameInput.press("sign")
	await _frames(2)
	GameInput.release("sign")
	var began := p.state == Player.State.SIGN
	var was := now.duplicate()
	var fast := {"LeftHand": 0.0, "Head": 0.0}
	var off := INF
	for i in 120:
		await _frames(1)
		for n: String in fast:
			fast[n] = maxf(fast[n], (now[n] as Vector3).distance_to(was[n]) * 60.0)
		was = now.duplicate()
		if off == INF and p.state_time >= float(Player.SIGN["windup"]):
			off = (now["LeftHand"] as Vector3).distance_to(p.sign_hand() - p.global_position)
		if p.state != Player.State.SIGN:
			break
	sk.skeleton_updated.disconnect(see)
	await _frames(20)
	_check("the fire of his sign bursts out of his open hand (< 15 cm off)", began and off < 0.15, "%.0f cm off" % (100.0 * off))
	_check("... thrown calmly: the hand < 8 m/s, his head < 2", fast["LeftHand"] < 8.0 and fast["Head"] < 2.0, "hand %.1f, head %.1f m/s" % [fast["LeftHand"], fast["Head"]])


## He lets go of the key at a run and at a sprint, in four places of his stride:
## he sinks over the braking foot while he is still going, and not on to his
## haunches after he has come to rest (he was there in a fifth of a second).
func _stops_running() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var sk := (p.model as BoyModel).skel
	var now := {}
	var see := func() -> void:
		now["hips"] = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin).y - p.global_position.y
	sk.skeleton_updated.connect(see)
	var slowest := INF
	var deepest := INF
	for steps: int in [60, 66, 72, 78]:
		p.respawn()
		p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
		p.rotation.y = 0.0
		p.stamina = p.max_stamina
		await _frames(30)
		GameInput.touch_move = Vector2(0, -1)
		await _frames(steps)
		GameInput.touch_move = Vector2.ZERO
		var low := INF
		var v := 0.0
		for i in 60:
			await _frames(1)
			if float(now["hips"]) < low:
				low = now["hips"]
				v = Combat.flat(p.velocity).length()
		slowest = minf(slowest, v)
		deepest = minf(deepest, low / float(now["hips"]))
	sk.skeleton_updated.disconnect(see)
	_check("he lets go at a run: he sinks over the braking foot while he still goes (> 0.8 m/s)", slowest > 0.8, "%.1f m/s" % slowest)
	_check("... and not on to his haunches (> 0.76 of his height)", deepest > 0.76, "%.2f" % deepest)


## On the spot he goes into his knees and pushes himself off, and when he comes
## down he gives deep and gets up slowly; on the run the step does that, he is off
## at once. (He was in the air in one step, hung there in one pose and stood upright
## again .15 s after he had touched down, as if he weighed nothing.)
func _jumps_with_weight() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var sk := (p.model as BoyModel).skel
	var now := {"hips": 0.0}
	var see := func() -> void:
		now["hips"] = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin).y - p.global_position.y
	sk.skeleton_updated.connect(see)
	p.respawn()
	p.global_position = Vector3(23, t.height(23, 319) + 0.05, 319)
	p.rotation.y = 0.0
	await _frames(60)
	var stood: float = now["hips"]
	GameInput.press("jump")
	var dip := INF
	var waits := 0
	while p.state != Player.State.AIR and waits < 60:
		await _frames(1)
		waits += 1
		dip = minf(dip, now["hips"])
	GameInput.release("jump")
	var flew := 0
	while p.state == Player.State.AIR and flew < 120:
		await _frames(1)
		flew += 1
	var low := INF
	var down := 0
	for i in 90:
		await _frames(1)
		low = minf(low, now["hips"])
		if float(now["hips"]) < stood - 0.10:
			down = i
	_check("on the spot he goes into his knees (> 12 cm) and pushes himself off (.3 s)", stood - dip > 0.12 and waits >= 15 and waits <= 22, "%.0f cm, %.2f s" % [(stood - dip) * 100.0, waits / 60.0])
	_check("... comes down, gives deep (> 15 cm) and is not up again at once (> .4 s)", flew > 20 and stood - low > 0.15 and down > 24, "%.0f cm, %.2f s" % [(stood - low) * 100.0, down / 60.0])
	p.respawn()
	p.global_position = Vector3(23, t.height(23, 319) + 0.05, 319)
	p.rotation.y = 0.0
	p.stamina = p.max_stamina
	await _frames(20)
	GameInput.touch_move = Vector2(0, -1)
	await _frames(70)
	GameInput.press("jump")
	await _frames(2)
	GameInput.release("jump")
	_check("on the run he leaps at once", p.state == Player.State.AIR, "%s, %.1f m/s" % [p.state_name(), Combat.flat(p.velocity).length()])
	GameInput.touch_move = Vector2.ZERO
	sk.skeleton_updated.disconnect(see)
	await _frames(90)


## Out of a run into a roll to every side: he keeps his speed while the key is
## down (he stood still for as long, 1.2 m/s), and neither a knee nor a foot is
## thrown about (by up to 36 cm from one step to the next).
func _runs_into_the_roll() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var sk := (p.model as BoyModel).skel
	var joints := ["LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]
	var now := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	var see := func() -> void:
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
		for i in joints.size():
			now[i] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(joints[i])).origin - hips
	sk.skeleton_updated.connect(see)
	var slowest := INF
	var worst := 0.0
	var where := ""
	for deg: int in [0, 60, 90, 150]:
		for extra in range(0, 24, 8):
			p.respawn()
			p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
			p.rotation.y = 0.0
			GameInput.touch_move = Vector2.ZERO
			await _frames(20)
			p.stamina = p.max_stamina
			GameInput.touch_move = Vector2(0, -1)
			await _frames(40 + extra)
			GameInput.press("dodge")
			var way := [[], [], [], []]
			for f in 34:
				GameInput.touch_move = Vector2(0, -1).rotated(deg_to_rad(deg))
				if f == 4:
					GameInput.release("dodge")
				await _frames(1)
				if p.state == Player.State.GUARD:
					slowest = minf(slowest, Combat.flat(p.velocity).length())
				for i in joints.size():
					(way[i] as Array).append(now[i])
					var w: Array = way[i]
					if f >= 3:
						var kink: float = (w[f] - 3.0 * w[f - 1] + 3.0 * w[f - 2] - w[f - 3]).length()
						if kink > worst:
							worst = kink
							where = "%s, %d degrees, step %d" % [joints[i], deg, f]
	sk.skeleton_updated.disconnect(see)
	GameInput.touch_move = Vector2.ZERO
	_check("running he goes into the roll at his pace", slowest > 3.0, "%.1f m/s at the slowest" % slowest)
	_check("... and no leg is thrown about on the way (< 18 cm)", worst < 0.18, "%.0f cm: %s" % [100.0 * worst, where])


## Rolled on the run with the stick held he comes up running (he stood dead
## still at the end of every roll), and neither foot is thrown round for a single
## picture. Out of breath he runs on, he does not twitch into a sprint and out.
## The key alone, with no way given: he used to fly round by 180 degrees in a
## tenth of a second and roll off with his back to the enemy. He hops back on
## his feet, looks where he looked, and his feet stand where they come down.
func _hops_back() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var m := p.model as BoyModel
	GameInput.touch_move = Vector2.ZERO
	p.respawn()
	p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
	p.rotation.y = 0.4
	p.stamina = p.max_stamina
	p.last_combat_time = p.now
	await _frames(70)
	var from := p.global_position
	var ahead := -p.global_transform.basis.z
	var foot := [Vector3.INF, Vector3.INF, 0.0]
	var see := func() -> void:
		for i in 2:
			var at: Vector3 = m.skel.global_transform * m.skel.get_bone_global_pose(m.skel.find_bone(["LeftFoot", "RightFoot"][i])).origin
			at.y = 0.0
			if p.state == Player.State.DODGE and p.state_time > 0.50 and foot[i] != Vector3.INF:
				foot[2] = maxf(foot[2], (foot[i] as Vector3).distance_to(at))
			foot[i] = at
	m.skel.skeleton_updated.connect(see)
	GameInput.press("dodge")
	await _frames(3)
	GameInput.release("dodge")
	var turned := 0.0
	var clips := []
	for f in 50:
		await _frames(1)
		turned = maxf(turned, absf(angle_difference(m.global_rotation.y, p.rotation.y)) + absf(angle_difference(p.rotation.y, 0.4)))
		if p.state == Player.State.DODGE and not m.anim_name in clips:
			clips.append(m.anim_name)
	m.skel.skeleton_updated.disconnect(see)
	var back := (from - p.global_position).dot(ahead)
	_check("the dodge key alone: he hops back, his face to the enemy", back > 1.1 and back < 1.6 and turned < 0.1 and clips.size() == 1 and str(clips[0]).begins_with("moves/HopBack"), "%.2f m back, turned %.0f degrees, %s" % [back, rad_to_deg(turned), clips])
	_check("... and once they are down his feet stand", foot[2] < 0.012, "%.1f cm in a step" % (foot[2] * 100.0))
	# (let go of the stick on the run and tapped the key: he rolls on, not back)
	GameInput.touch_move = Vector2(0, -0.9)
	await _frames(50)
	var way := Combat.flat(p.velocity).normalized()
	GameInput.touch_move = Vector2.ZERO
	GameInput.press("dodge")
	await _frames(3)
	GameInput.release("dodge")
	await _frames(20)
	_check("... but on the run he rolls on the way he went", p.state == Player.State.DODGE and m.anim_name == "Roll" and Combat.flat(p.velocity).normalized().dot(way) > 0.95, "%s, %.1f m/s" % [m.anim_name, Combat.flat(p.velocity).dot(way)])
	await _frames(70)
	p.respawn()


func _rolls_on() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var m := p.model as BoyModel
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	p.respawn()
	p.global_position = Vector3(60, t.height(60, -170) + 0.05, -170)
	p.rotation.y = 0.0
	p.last_combat_time = p.now          # (with the sword in his hand)
	await _frames(40)
	GameInput.touch_move = Vector2(0, -0.9)
	await _frames(50)
	GameInput.press("dodge")
	await _frames(3)
	GameInput.release("dodge")
	var slowest := INF
	var rolled := 0
	var paces := []
	var thrown := 0.0
	var whirls := 0.0
	var tip := Vector3.INF
	var was := [Quaternion.IDENTITY, Quaternion.IDENTITY]
	for f in 80:
		await _frames(1)
		rolled += 1 if p.state == Player.State.DODGE else 0
		if rolled == 0:
			continue
		slowest = minf(slowest, Combat.flat(p.velocity).length())
		if m.anim_name == "Roll" and m.blade.valid > 0:
			if tip != Vector3.INF:
				whirls = maxf(whirls, tip.distance_to(m.blade.t1 - p.global_position) * 60.0)
			tip = m.blade.t1 - p.global_position
		if p.state == Player.State.MOVE and not m.anim_name in paces:
			paces.append(m.anim_name)
		for i in 2:
			var q := m.skel.get_bone_pose_rotation(m.skel.find_bone(["LeftFoot", "RightFoot"][i]))
			if rolled > 1 and m.anim_name == "Roll":
				thrown = maxf(thrown, rad_to_deg(q.angle_to(was[i])))
			was[i] = q
	_check("rolled at a run he comes up running", rolled > 40 and slowest > 1.5 and paces.size() == 1, "%d steps rolled, slowest %.2f m/s, then %s" % [rolled, slowest, paces])
	_check("... and his feet are not thrown round on the way", thrown < 40.0, "%.0f degrees in a step" % thrown)
	_check("... and the sword lies out at his side, it does not whirl round him (30 m/s)", tip != Vector3.INF and whirls < 12.0, "%.1f m/s" % whirls)
	# from standing at ease into the block, and into a roll: both feet were 17 cm
	# further out in one step
	GameInput.touch_move = Vector2.ZERO
	await _frames(90)
	var foot := [Vector3.INF, Vector3.INF, 0.0]
	var see := func() -> void:
		for i in 2:
			var at := m.skel.get_bone_global_pose(m.skel.find_bone(["LeftFoot", "RightFoot"][i])).origin - m.skel.get_bone_global_pose(m.skel.find_bone("Hips")).origin
			if foot[i] != Vector3.INF:
				foot[2] = maxf(foot[2], (foot[i] as Vector3).distance_to(at))
			foot[i] = at
	m.skel.skeleton_updated.connect(see)
	p.stamina = p.max_stamina
	GameInput.press("dodge")
	await _frames(40)
	GameInput.release("dodge")
	m.skel.skeleton_updated.disconnect(see)
	_check("into the block his feet go, they do not jump", foot[2] < 0.09, "%.0f cm in a step" % (foot[2] * 100.0))
	# ... and his sword hand: it sprang 8 cm aside as the blade was up, and once
	# more as he let it down
	var at_ := {"hand": Vector3.ZERO}
	var look := func() -> void:
		at_.hand = m.skel.get_bone_global_pose(m.skel.find_bone("RightHand")).origin - m.skel.get_bone_global_pose(m.skel.find_bone("Hips")).origin
	m.skel.skeleton_updated.connect(look)
	var hands := PackedVector3Array()
	for f in 200:
		p.last_combat_time = p.now
		if f == 70:
			GameInput.press("dodge")
		if f == 130:
			GameInput.release("dodge")
		await _frames(1)
		if f > 60:
			hands.append(at_.hand)
	m.skel.skeleton_updated.disconnect(look)
	var aside_ := 0.0
	for i in range(3, hands.size()):
		aside_ = maxf(aside_, (hands[i] - 3.0 * hands[i - 1] + 3.0 * hands[i - 2] - hands[i - 3]).length())
	_check("... and his hand does not spring aside when the blade is up or comes down", aside_ < 0.07, "%.1f cm" % (aside_ * 100.0))
	# a key held down (a full stick) from standing: a run first, then the sprint
	GameInput.touch_move = Vector2.ZERO
	await _frames(60)
	p.stamina = p.max_stamina
	GameInput.touch_move = Vector2(0, -1)
	await _frames(54)
	var ran := Combat.flat(p.velocity).length()
	await _frames(66)
	var sprang := Combat.flat(p.velocity).length()
	_check("with the key held he runs for a second before he sprints", ran > 3.4 and ran < 4.2 and sprang > 4.9, "%.1f m/s after 0.9 s, %.1f after 2" % [ran, sprang])
	p.stamina = 3.0
	var changed := 0
	var sprints := p.sprinting
	for f in 140:
		await _frames(1)
		changed += 1 if p.sprinting != sprints else 0
		sprints = p.sprinting
	_check("out of breath he runs on steadily", changed <= 2, "%d changes between run and sprint in 2.3 s" % changed)
	GameInput.touch_move = Vector2.ZERO
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


## Run, leap on to the riding sword, ride, leave it with a blow, cut three
## times, walk sideways: seen from his hips no hand, elbow, knee or ankle is
## suddenly elsewhere. (Measured by the kink of its way: the third difference
## of three steps. A fast swing has little of it, a jump has all of it.)
func _no_jolts() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var keep_pos := p.global_position
	var keep_rot := p.rotation
	var c := Vector3(60, 0, -170)
	p.respawn()
	p.global_position = Vector3(c.x, t.height(c.x, c.z) + 0.05, c.z)
	p.rotation.y = 0.0
	p.combo_step = 0
	await _frames(20)
	p.stamina = p.max_stamina
	var sk: Skeleton3D = (p.model as BoyModel).skel
	var way := {}
	for n in ["LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "Head"]:
		way[n] = PackedVector3Array()
	var hips := sk.find_bone("Hips")
	var now := {}
	var note := func() -> void:
		for n: String in way:
			now[n] = p.global_basis.inverse() * (sk.global_basis * (sk.get_bone_global_pose(sk.find_bone(n)).origin - sk.get_bone_global_pose(hips).origin))
	sk.skeleton_updated.connect(note)
	var did := []
	var tap := func(action: String) -> void:
		GameInput.press(action)
		await _frames(2)
		GameInput.release(action)
	GameInput.touch_move = Vector2(0, -1)
	for f in 360:
		match f:
			30, 110: tap.call("special")              # on to it, and off again
			135, 165, 195: tap.call("attack")
			136: GameInput.touch_move = Vector2.ZERO
			290: GameInput.touch_move = Vector2(-1, 0)
			345: GameInput.touch_move = Vector2.ZERO
		await _frames(1)
		for n: String in now:
			way[n].append(now[n])
		if did.is_empty() or did[-1] != p.state:
			did.append(p.state)
	sk.skeleton_updated.disconnect(note)
	var worst := 0.0
	var where := ""
	for n: String in way:
		var w: PackedVector3Array = way[n]
		for i in range(3, w.size()):
			var k := (w[i] - 3.0 * w[i - 1] + 3.0 * w[i - 2] - w[i - 3]).length()
			if k > worst:
				worst = k
				where = "%s in step %d of %d" % [n, i, w.size()]
	_check("no joint of his jumps from one step to the next", worst < 0.15 and way["LeftHand"].size() > 300 and Player.State.SURF in did and Player.State.ATTACK in did, "kink %.2f m (%s), states %s" % [worst, where, did])
	p.respawn()
	p.global_position = keep_pos
	p.rotation = keep_rot
	await _frames(3)


func _guiding_wind() -> void:
	var p: Node3D = j.player
	var home: Vector2 = Wind.direction
	j.player.read_sky.emit()
	_check("reading the sky starts a guiding wind", Wind.guiding(), "")
	var goal: Vector3 = Wind.guide_target
	await _frames(240)
	var to := Vector2(goal.x - p.global_position.x, goal.z - p.global_position.z).normalized()
	_check("guiding wind blows toward the well", Wind.direction.normalized().dot(to) > 0.97, "dot %.3f" % Wind.direction.normalized().dot(to))
	Wind.guide_time = 0.0
	await _frames(300)
	_check("wind eases back home after the guide lapses", not Wind.guiding() and Wind.direction.is_equal_approx(home), str(Wind.direction))


## Celeste wall-kick grace against a plain wall (the climb on the jinn is
## off for now, owner).
func _climb_walker() -> void:
	var p: Player = j.player
	var t: JourneyTerrain = j.terrain
	var base := Vector3(60, 0, 120)
	base.y = t.height(base.x, base.z)
	var wall := StaticBody3D.new()
	wall.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4, 6, 0.5)
	cs.shape = bs
	wall.add_child(cs)
	j.add_child(wall)
	wall.global_position = base + Vector3(0, 3, 0)
	await _frames(2)
	p.global_position = base + Vector3(0, 1.2, 1.05)
	p.reset_motion()
	p.rotation.y = 0.0
	p.stamina = p.max_stamina
	p.regrab_at = 0.0
	p._enter(Player.State.AIR)
	var kicked: bool = p._wall_kick()
	_check("a wall within reach gives an air kick (no grab needed)", kicked and p.velocity.y > 4.0 and p.air_horizontal.z > 3.0,
		"kicked %s vy %.1f az %.1f" % [kicked, p.velocity.y, p.air_horizontal.z])
	wall.queue_free()
	await _frames(2)


## Left 4 Dead pacing: hurt -> peak -> relax (no spawns) -> build again.
func _pacing() -> void:
	var dir: JinnDirector = j.director
	var p: Player = j.player
	for jj in dir._active:
		if is_instance_valid(jj):
			jj.queue_free()
	dir._active.clear()
	dir.pace = JinnDirector.Pace.BUILD
	dir.intensity = 0.0
	dir._last_hp = p.hp
	p.hp -= p.max_hp * 0.45          # a bad exchange
	dir.update_pacing(0.1)
	dir.update_pacing(0.1)
	_check("taking a beating drives the night to its peak", dir.pace == JinnDirector.Pace.PEAK, "intensity %.2f pace %d" % [dir.intensity, dir.pace])
	for i in 40:
		dir.update_pacing(0.1)
	_check("after the peak comes a breather (no spawns)", dir.pace == JinnDirector.Pace.RELAX, str(dir.pace))
	for i in 400:
		dir.update_pacing(0.1)
	_check("the breather ends once the stress has faded", dir.pace == JinnDirector.Pace.BUILD and dir.intensity < 0.4, "pace %d intensity %.2f" % [dir.pace, dir.intensity])
	p.hp = p.max_hp

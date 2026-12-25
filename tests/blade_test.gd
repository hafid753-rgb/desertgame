extends Node3D
## Swept blade collision (BladeSweep / BladeTracker / Hurtbox), plan step 2.
##   godot --headless --path . --fixed-fps 60 res://tests/blade_test.tscn
var passed := 0
var failed := 0


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _hurt(at: Vector3, r: float, tag: String) -> Hurtbox:
	var hb := Hurtbox.new()
	hb.region = tag
	hb.collision_layer = Combat.LAYER_HURTBOX
	hb.collision_mask = 0
	hb.monitoring = false
	var cs := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	cs.shape = sp
	hb.add_child(cs)
	add_child(hb)
	hb.global_position = at
	return hb


## Blade of length L at the grip `g`, pointing at yaw `a` (rad, 0 = +X).
func _blade(g: Vector3, a: float, l: float = 1.1) -> Array:
	return [g, g + Vector3(cos(a), 0, -sin(a)) * l]


func _sweep(a0: float, a1: float) -> Array:
	var g := Vector3(0, 1, 0)
	var p0 := _blade(g, a0)
	var p1 := _blade(g, a1)
	return BladeSweep.sweep(get_world_3d().direct_space_state, p0[0], p0[1], p1[0], p1[1], 1.0 / 60.0, [], Combat.LAYER_WORLD)


func _clear() -> void:
	for c in get_children():
		if c is Hurtbox or c is StaticBody3D:
			c.queue_free()
	await get_tree().physics_frame
	await get_tree().physics_frame


func _ready() -> void:
	await get_tree().physics_frame
	# 1. a fast cut (150 deg in ONE tick) still meets a small target mid-arc
	_hurt(Vector3(0, 1, -0.9), 0.12, "mid")
	await get_tree().physics_frame
	await get_tree().physics_frame
	var h := _sweep(deg_to_rad(10.0), deg_to_rad(160.0))
	_check("no tunnelling: a 150 deg one-tick cut hits a 12 cm target", h.size() == 1, "%d hits, N=%d" % [h.size(), BladeSweep.subdivisions(Vector3(0,1,0), _blade(Vector3(0,1,0), 0.17)[1], Vector3(0,1,0), _blade(Vector3(0,1,0), 2.79)[1])])
	await _clear()
	# 2. nothing outside the blade's path
	_hurt(Vector3(0, 1.6, -0.9), 0.12, "above")
	_hurt(Vector3(0, 1, 0.9), 0.12, "behind")
	await get_tree().physics_frame
	await get_tree().physics_frame
	h = _sweep(deg_to_rad(10.0), deg_to_rad(160.0))
	_check("no hit above the swing plane or behind the arc", h.is_empty(), "%d hits" % h.size())
	await _clear()
	# 3. a wall between the grip and the target
	_hurt(Vector3(0, 1, -0.9), 0.12, "mid")
	var wall := StaticBody3D.new()
	wall.collision_layer = Combat.LAYER_WORLD
	var wc := CollisionShape3D.new()
	var wb := BoxShape3D.new()
	wb.size = Vector3(1.0, 1.0, 0.1)
	wc.shape = wb
	wall.add_child(wc)
	add_child(wall)
	wall.global_position = Vector3(0, 1, -0.5)
	await get_tree().physics_frame
	await get_tree().physics_frame
	h = _sweep(deg_to_rad(10.0), deg_to_rad(160.0))
	_check("no damage through a wall", h.is_empty(), "%d hits" % h.size())
	await _clear()
	# 4. two enemies in one legitimate swing; each once
	_hurt(Vector3(0.6, 1, -0.6), 0.12, "a")
	_hurt(Vector3(-0.6, 1, -0.6), 0.12, "b")
	await get_tree().physics_frame
	await get_tree().physics_frame
	h = _sweep(deg_to_rad(10.0), deg_to_rad(170.0))
	_check("one swing hits two enemies, once each", h.size() == 2, "%d hits" % h.size())
	await _clear()
	# 5. handle vs tip, and the tip is faster
	_hurt(Vector3(0, 1, -0.12), 0.05, "near")
	_hurt(Vector3(0, 1, -1.05), 0.05, "far")
	await get_tree().physics_frame
	await get_tree().physics_frame
	h = _sweep(deg_to_rad(60.0), deg_to_rad(120.0))
	var near_s := -1.0
	var far_s := -1.0
	var near_v := 0.0
	var far_v := 0.0
	for e in h:
		if (e["hurtbox"] as Hurtbox).region == "near":
			near_s = e["s"]
			near_v = (e["v"] as Vector3).length()
		else:
			far_s = e["s"]
			far_v = (e["v"] as Vector3).length()
	_check("contact near the grip is the handle end (s < 0.2)", near_s >= 0.0 and near_s < 0.2, "s %.2f" % near_s)
	_check("contact at the far end is the tip (s > 0.8)", far_s > 0.8, "s %.2f" % far_s)
	_check("the tip moves faster than the handle", far_v > 3.0 * near_v, "%.1f vs %.1f m/s" % [far_v, near_v])
	await _clear()
	# 6. subdivision grows with the angle swept
	var g := Vector3(0, 1, 0)
	var n_small := BladeSweep.subdivisions(g, _blade(g, 0.0)[1], g, _blade(g, deg_to_rad(5.0))[1])
	var n_big := BladeSweep.subdivisions(g, _blade(g, 0.0)[1], g, _blade(g, deg_to_rad(90.0))[1])
	_check("subdivision N = ceil(max(dx/eps, dtheta/theta_max)) grows with the cut", n_big > n_small and n_big >= 13, "%d vs %d" % [n_small, n_big])
	# 7. the boy's real animated swing: hits a jinn in front, not one behind
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Combat.LAYER_WORLD
	var fc := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(30, 1, 30)
	fc.shape = fb
	fc.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fc)
	add_child(floor_body)
	var front := await _swing_at(Vector3(0, 0, -1.25))
	_check("the boy's real swing hits a jinn in front of him", front > 0, "%d contacts" % front)
	# how fast it is there: as in a fight, the jinn facing him, as far off as he
	# strikes from (he stops 0.55 m before its body, player._tick_attack)
	swing_speeds.clear()
	await _swing_at(Vector3(0, 0, -1.5), true)
	var back := await _swing_at(Vector3(0, 0, 2.0))
	_check("and never one behind him", back == 0, "%d contacts" % back)
	await _grip_tests()
	await _blow_tests()
	await _eyes_test()
	await _slope_test()
	await _two_hand_test()
	_math_tests()
	await _flinch_test()
	_weight_tests()
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


var swing_speeds: Array[float] = []


func _weight_tests() -> void:
	_check("blade inertia I = m L^2 / 3", is_equal_approx(SwingWeight.INERTIA, 1.6 * 1.1 * 1.1 / 3.0), "%.3f kg m^2" % SwingWeight.INERTIA)
	_check("the pelvis counter-rotates against the blade's acceleration", SwingWeight.pelvis_target(150.0) < 0.0 and SwingWeight.pelvis_target(-150.0) > 0.0, "%.3f rad" % SwingWeight.pelvis_target(150.0))
	_check("and the reaction is bounded", absf(SwingWeight.pelvis_target(1e6)) <= SwingWeight.MAX_ANGLE, "")
	var st := Vector2(0.15, 0.0)
	for i in 40:
		st = SwingWeight.spring(st, 0.0, 1.0 / 60.0)
	_check("the weight settles back (damped) within 0.7 s", absf(st.x) < 0.01, "%.4f rad" % st.x)


func _math_tests() -> void:
	# hitstop grows with the hit (Melee hitlag floor(d/3 + 3) frames)
	_check("hitstop: a light cut (10) freezes 6 frames, a heavy (32) 13", CombatMath.hitstop_frames(10.0) == 6 and CombatMath.hitstop_frames(32.0) == 13, "%d / %d" % [CombatMath.hitstop_frames(10.0), CombatMath.hitstop_frames(32.0)])
	_check("hitstop: criticals hold longer, clamped at 16 frames", CombatMath.hitstop_frames(32.0, true) == 16 and CombatMath.hitstop_frames(5.0, true) > CombatMath.hitstop_frames(5.0), "%d" % CombatMath.hitstop_frames(32.0, true))
	# cut resistance: heavier bodies hold the blade longer; full speed after
	var lost_light := CombatMath.bite_depth(20.0) * CombatMath.BITE_TAU
	var lost_heavy := CombatMath.bite_depth(200.0) * CombatMath.BITE_TAU
	_check("the blade bites deeper into heavier bodies (5-35 ms lost)", lost_heavy > lost_light and lost_light > 0.005 and lost_heavy < 0.035, "%.0f / %.0f ms" % [lost_light * 1000.0, lost_heavy * 1000.0])
	_check("the swing recovers its speed after the cut", CombatMath.bite_rate(0.35, 0.45) > 0.99 and CombatMath.bite_rate(0.0, 0.45) < 0.6, "")
	_check("K = 1 at the reference cut speed", is_equal_approx(CombatMath.impact_strength(CombatMath.V_REF), 1.0), "")
	_check("K is bounded (no absurd damage from freak velocities)", CombatMath.impact_strength(500.0) == CombatMath.K_MAX and CombatMath.impact_strength(0.0) == CombatMath.K_MIN, "")
	var d := Vector3.RIGHT
	_check("slash: only the velocity across the blade cuts", is_equal_approx(CombatMath.cut_speed(Vector3(3, 0, 4), d, false), 4.0), "")
	_check("thrust: the velocity along the blade", is_equal_approx(CombatMath.cut_speed(Vector3(3, 0, 4), d, true), 3.0), "")
	_check("a clean cut has full edge alignment", is_equal_approx(CombatMath.alignment(Vector3(0, 0, 5), 5.0), 1.0), "")
	_check("a dragging contact is half as effective", is_equal_approx(CombatMath.alignment(Vector3(5, 0, 0), 0.0), 0.5), "")
	_check("resistance is bounded: D^2/(D+R) < D, never negative", CombatMath.resisted(20.0, 10.0) < 20.0 and CombatMath.resisted(20.0, 10.0) > 0.0 and is_equal_approx(CombatMath.resisted(20.0, 0.0), 20.0), "")
	var shade := CombatMath.mass_for_scale(1.0)
	var big := CombatMath.mass_for_scale(2.0)
	_check("mass grows with size^3 (twice the size, 8x the mass)", is_equal_approx(big / shade, 8.0), "")
	_check("a heavy jinn barely moves under the same blow", CombatMath.knockback(8.0, false, big) < CombatMath.knockback(8.0, false, shade) * 0.2, "")
	if not swing_speeds.is_empty():
		var mx := 0.0
		for v in swing_speeds:
			mx = maxf(mx, v)
		_check("the real light cut's contact speed is near V_REF (K ~ 1)", mx > CombatMath.V_REF * 0.5 and mx < CombatMath.V_REF * 3.0, "max %.1f m/s at contact" % mx)


func _flinch_test() -> void:
	var f := Flinch.new()
	f.hit(Vector3(0, 0, -1), 1.0)
	var peak := 0.0
	var t := 0.0
	var dt := 1.0 / 60.0
	var at_half := 0.0
	while t < 0.6:
		var acc := -2.0 * Flinch.ZETA * Flinch.W0 * f.v - Flinch.W0 * Flinch.W0 * f.x
		f.v += acc * dt
		f.x += f.v * dt
		peak = maxf(peak, f.x.length())
		t += dt
		if absf(t - 0.5) < dt * 0.5:
			at_half = f.x.length()
	_check("a flinch kicks the torso back from the blow", peak > 0.1, "peak %.2f rad" % peak)
	_check("and settles (damped spring) within half a second", at_half < peak * 0.1, "%.3f rad left" % at_half)
	f.free()


func _swing_at(jinn_at: Vector3, facing := false) -> int:
	var j := Jinn.new()
	j.ai_enabled = false
	add_child(j)
	j.global_position = jinn_at
	if facing:
		j.rotation.y = PI
	var boy := BoyModel.new()
	add_child(boy)
	boy.build()
	boy.set_armed(true, true)
	# he swings at -Z, faced as the player does (player._tick_attack): left
	# of the aim by the clip's cut bearing, so the cut line crosses it
	var to := Vector3(0, 0, -1)
	boy.rotation.y = Combat.yaw_for(to.rotated(Vector3.UP, boy.impact_bearing(boy.attack_clip(false, 0))))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var contacts := 0
	var dur := 0.78
	var tt := 0.0
	while tt < dur:
		var dt := get_physics_process_delta_time()
		tt += dt
		boy.animate(dt, {"state": "ATTACK", "t": tt / dur, "combo": 0, "windup_frac": 0.36, "active_frac": 0.54})
		boy.blade.armed = tt / dur > 0.3 and tt / dur < 0.6
		if OS.has_environment("BLADE_DEBUG") and int(tt * 60.0) % 6 == 0:
			print("DBG t=%.2f B=%s T=%s valid=%d" % [tt, boy.blade.b1, boy.blade.t1, boy.blade.valid])
		for hit in boy.blade.take_hits():
			if (hit["hurtbox"] as Hurtbox).target == j:
				contacts += 1
				# (the damage counts the speed as the player does: _blade_hit)
				swing_speeds.append(CombatMath.cut_speed(hit["v"], (boy.blade.t1 - boy.blade.b1).normalized(), false) * boy.blow_tempo())
		await get_tree().physics_frame
	boy.queue_free()
	j.queue_free()
	await get_tree().physics_frame
	return contacts


## The two-handed grip and the cut bearings (BoyModel.HAND_SWORD,
## impact_bearing): at rest the blade lies back over the shoulder, never level
## at the enemy like a rifle; the diagonal chops land front-right.
func _grip_tests() -> void:
	var boy := BoyModel.new()
	add_child(boy)
	boy.build()
	boy.set_armed(true, true)
	var mx := boy._model_xform(boy.skel)
	var hb := boy.skel.find_bone("RightHand")
	var worst := -1.0
	for f in [0.0, 0.25, 0.5, 0.75]:
		boy.anim.play("HeavyIdle", 0.0)
		boy.anim.seek(f * boy.anim.get_animation("HeavyIdle").length, true)
		var hx := mx * boy.skel.get_bone_global_pose(hb) * boy.HAND_SWORD
		var d := (hx * boy.blade.tip_local - hx * boy.blade.base_local).normalized()
		worst = maxf(worst, -d.z)     # model faces -Z: forward component
	_check("armed idle: the blade does not point at the enemy (forward < 0.3)", worst < 0.3, "forward %.2f" % worst)
	# with the mount fitted to the clips, every cut lands in front of him (he
	# faces what he strikes; the old mount threw the chops ~55 deg right)
	var bears := []
	var widest := 0.0
	for c in boy.ATTACK_CLIPS + [boy.HEAVY_CLIP]:
		var bb := rad_to_deg(boy.impact_bearing(c))
		bears.append("%s %+.0f" % [c, bb])
		widest = maxf(widest, absf(bb))
	_check("every cut lands in front of him (|bearing| < 40 deg)", widest < 40.0, ", ".join(bears))
	# the blade follows the swing: in the swing plane during the fast frames
	_check("the blade travels in its swing plane (mean < 20 deg out of it)", _swing_plane_error(boy) < 20.0, "%.1f deg" % _swing_plane_error(boy))
	var imp := boy.impact_of(boy.ATTACK_CLIPS[1])
	_check("hit frames fall inside the clip's body (0.12..0.88)", imp > 0.12 and imp < 0.88, "%.2f" % imp)
	boy.queue_free()
	await get_tree().physics_frame


## The blows play as one continuous swing (BoyBlow). For that the cut has to lie
## in the recordings where BoyModel.BLOWS says, and the timing must neither jump
## nor run backwards, and be at the hit when the game has the hit.
func _blow_tests() -> void:
	var boy := BoyModel.new()
	add_child(boy)
	boy.build()
	boy.set_armed(true, true)
	var sk := boy.skel
	var mx := boy._model_xform(sk)
	var hand := sk.find_bone("RightHand")
	var where := []
	var fits := true
	for c: String in BoyModel.BLOWS:
		var w: Array = BoyModel.BLOWS[c]
		boy.anim.play(c, 0.0)
		var prev := Vector3.INF
		var fastest := 0.0
		var at := 0.0
		var i := 0
		while i / 240.0 < float(w[3]):
			boy.anim.seek(i / 240.0, true)
			var tip: Vector3 = (mx * sk.get_bone_global_pose(hand) * boy.HAND_SWORD) * boy.blade.tip_local
			if prev != Vector3.INF and tip.distance_to(prev) > fastest:
				fastest = tip.distance_to(prev)
				at = (i - 0.5) / 240.0
			prev = tip
			i += 1
		where.append("%s %.3f in %.3f..%.3f" % [c.get_file(), at, w[0], w[2]])
		fits = fits and at > float(w[0]) and at < float(w[2]) and float(w[1]) > float(w[0]) and float(w[1]) < float(w[2])
	_check("the fastest moment of every recorded blow lies in its cut", fits, ", ".join(where))
	var runs := true
	var lands := 0.0
	var step := 0.0
	var late := ""                                 # what he does after the cut: he holds it .3 s at least and is back in the guard when the attack is over
	var back := true
	var game := []                                 # [the game's blow, its recording]
	for i in Player.COMBO.size():
		game.append([Player.COMBO[i], boy.attack_clip(false, i)])
	for g: Dictionary in [Player.HEAVY_ATTACK, Player.GUARD_COUNTER, Player.RIPOSTE, Player.BACKSTAB]:
		game.append([g, boy.attack_clip(true, 0)])
	for q: Array in game:
		var g: Dictionary = q[0]
		var c: String = q[1]
		var cut := boy.cut_of(c)
		var way := boy.way_of(c)
		var wind := _slowed(g, "windup")
		var whole := wind + _slowed(g, "active") + _slowed(g, "recovery") + Player.ATTACK_HOLD
		lands = maxf(lands, absf(BoyBlow.at(wind, wind, whole, cut, way, boy.rise_of(c), boy.home_of(c)) - cut[1]))
		var go := BoyBlow.thrown(wind, cut, way)
		var back_from := BoyBlow.gets_up(wind, whole, cut, way)
		var was := BoyBlow.at(0.0, wind, whole, cut, way, boy.rise_of(c), boy.home_of(c))
		for i in range(1, int(whole * 240.0) + 1):
			var now := BoyBlow.at(i / 240.0, wind, whole, cut, way, boy.rise_of(c), boy.home_of(c))
			runs = runs and now >= was - 1e-5
			# (while he holds the blow the recording stands still, however fast it is played)
			if i / 240.0 < go.x + go.y or i / 240.0 > back_from:
				step = maxf(step, (now - was) * 240.0)
			was = now
		var held := BoyBlow.at(back_from, wind, whole, cut, way, boy.rise_of(c), boy.home_of(c))
		back = back and back_from - go.x - go.y > BoyBlow.HOLD - 0.001 and absf(held - cut[3]) < 0.01 and was > lerpf(cut[3], cut[5], 0.75)
		late += "%s %.2f of the way back; " % [c.get_file(), (was - cut[3]) / (cut[5] - cut[3])]
	_check("a blow runs through in one piece: never back, never at more than twice its recorded pace", runs and step < 2.1, "at most %.2f times its pace" % step)
	_check("he holds the follow-through for .3 s at least and is back in the guard when the blow is over", back, late)
	_check("and the blade is at the hit when the game has the hit", lands < 0.002, "%.4f s off" % lands)
	# how far the blade turns from tick to tick in the cut itself: the
	# recordings start and stop at full speed (6 degrees, then 56)
	var most := 0.0
	var leap := 0.0
	for q: Array in game:
		var c: String = q[1]
		var cut := boy.cut_of(c)
		var way := boy.way_of(c)
		var wind := _slowed(q[0], "windup")
		var whole := wind + _slowed(q[0], "active") + _slowed(q[0], "recovery") + Player.ATTACK_HOLD
		var go := BoyBlow.thrown(wind, cut, way)
		boy.anim.play(c, 0.0)
		var was := Vector3.ZERO
		var turned := -1.0
		var t := go.x - 0.034
		while t < go.x + go.y + 0.05:
			boy.anim.seek(BoyBlow.at(t, wind, whole, cut, way, boy.rise_of(c), boy.home_of(c)), true)
			var h := mx * sk.get_bone_global_pose(hand) * boy.HAND_SWORD
			var d: Vector3 = (h * boy.blade.tip_local - h * boy.blade.base_local).normalized()
			if was != Vector3.ZERO:
				var by := rad_to_deg(was.angle_to(d))
				most = maxf(most, by)
				if turned >= 0.0:
					leap = maxf(leap, absf(by - turned))
				turned = by
			was = d
			t += 1.0 / 60.0
	_check("the blade gathers speed and runs out, it never snaps", most < 42.0 and leap < 24.0, "at most %.0f degrees a tick, %.0f more or less than in the tick before" % [most, leap])
	# he faces another way at once in the game, his body turns into it
	boy.turns(1.0)
	var widest := 0.0
	var yaw := -1.0
	var ticks := 0
	while ticks < 60 and (ticks == 0 or absf(boy.rotation.y) > 0.02):
		boy.animate(1.0 / 60.0, {"state": "DODGE", "t": ticks / 60.0, "vel": Vector3.ZERO})
		widest = maxf(widest, absf(angle_difference(yaw, boy.rotation.y)))
		yaw = boy.rotation.y
		ticks += 1
	_check("he turns into a roll and does not snap round", widest < deg_to_rad(14.0) and ticks < 24, "57 degrees in %d ticks, at most %.0f in one" % [ticks, rad_to_deg(widest)])
	boy.queue_free()
	await get_tree().physics_frame


## Whatever his body does in the three cuts, his face stays on the enemy (it
## was bowed to the sand with the recordings, 60 degrees too low), and his head
## comes up again out of the last one before the blow is over.
func _eyes_test() -> void:
	var boy := BoyModel.new()
	add_child(boy)
	boy.build()
	boy.set_armed(true, true)
	var foe := Vector3(0, 1.2, -1.8)
	var sk := boy.skel
	var head := sk.find_bone("Head")
	var seen := [0.0, 0.0]                          # how far off (rad), how high his head is
	sk.skeleton_updated.connect(func() -> void:
		var h := sk.global_transform * sk.get_bone_global_pose(head)
		seen[0] = (h.basis.get_rotation_quaternion() * Vector3(0, 0, 1)).angle_to(foe - h.origin)
		seen[1] = h.origin.y)
	var dt := 1.0 / 60.0
	var stands := 0.0
	for i in 60:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO, "fight": true, "on_floor": true, "look_at": foe})
		await get_tree().physics_frame
	await get_tree().process_frame
	stands = seen[1]
	var on := 0
	var all := 0
	var worst := 0.0
	var up := 0.0
	for k in 3:
		var a: Dictionary = Player.COMBO[k]
		var w := _slowed(a, "windup")
		var act := _slowed(a, "active")
		var whole := w + act + _slowed(a, "recovery") + Player.ATTACK_HOLD
		var till: float = whole if k == 2 else w + act + (whole - w - act) * float(a["combo_open"])
		var t := 0.0
		while t < till:
			t += dt
			boy.animate(dt, {"state": "ATTACK", "t": minf(t / whole, 1.0), "combo": k, "windup_frac": w / whole, "active_frac": (w + act) / whole, "windup": w, "vel": Vector3.ZERO, "on_floor": true, "look_at": foe})
			await get_tree().process_frame
			await get_tree().physics_frame
			all += 1
			on += 1 if seen[0] < deg_to_rad(35.0) else 0
			worst = maxf(worst, seen[0])
		up = seen[1]
	_check("his face stays on the enemy through three cuts", on > all * 0.8, "within 35 degrees %.0f %% of the time, at most %.0f off" % [100.0 * on / all, rad_to_deg(worst)])
	_check("and he has come up out of the last one when it is over", up > stands - 0.12, "his head %.2f m up, on guard %.2f" % [up, stands])
	boy.queue_free()
	await get_tree().physics_frame


var _on_hill: BoyModel
var _hill_up := Vector3.UP
var _hill_low := 9.0
var _hill_turn := 0.0
var _hill_way := Vector3.ZERO


func _on_hill_updated() -> void:
	var sk := _on_hill.skel
	var h := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))
	_hill_low = minf(_hill_low, _hill_up.dot(h.origin - _on_hill.global_position))
	h = h * _on_hill.HAND_SWORD
	_hill_way = (h * _on_hill.blade.tip_local - h * _on_hill.blade.base_local).normalized()


## A phase of a blow as long as it takes in the journey (Player._heavy_sword).
func _slowed(blow: Dictionary, phase: String) -> float:
	return float(Player.slowly(blow)[phase]) - (Player.ATTACK_HOLD if phase == "recovery" else 0.0)


## On the side of a dune the first cut, the lowest, neither puts his hand in the
## sand nor is thrown off its way by it: the trunk tilts with the ground
## (BoyWeight.along), the arm lifts the sword over it (BoyBladeGround).
func _slope_test() -> void:
	var hill := StaticBody3D.new()
	hill.collision_layer = Combat.LAYER_WORLD
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(12, 1, 12)
	c.shape = b
	c.position = Vector3(0, -0.5, 0)
	hill.add_child(c)
	add_child(hill)
	hill.global_position = Vector3(60, 0, 0)
	hill.rotation.z = deg_to_rad(17.0)             # (it rises to his right)
	_hill_up = hill.global_basis.y
	var lows := []
	for tilts: bool in [false, true]:
		_on_hill = BoyModel.new()
		add_child(_on_hill)
		_on_hill.build()
		_on_hill.set_armed(true, true)
		_on_hill.global_position = Vector3(60, 0, 0)
		_on_hill.weight.tilts = tilts
		for i in 30:
			_on_hill.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
			await get_tree().physics_frame
		_hill_low = 9.0
		_hill_turn = 0.0
		_on_hill.skel.skeleton_updated.connect(_on_hill_updated)
		var was := Vector3.ZERO
		for i in 30:
			_on_hill.animate(1.0 / 60.0, {"state": "ATTACK", "t": i / 66.0, "combo": 0, "windup_frac": 0.26, "active_frac": 0.4, "windup": 0.287, "vel": Vector3.ZERO})
			await get_tree().process_frame
			await get_tree().physics_frame
			if i > 8:
				_hill_turn = maxf(_hill_turn, rad_to_deg(was.angle_to(_hill_way)))
			was = _hill_way
		lows.append([_hill_low, _hill_turn])
		_on_hill.queue_free()
		await get_tree().physics_frame
	hill.queue_free()
	_check("on a hillside the lowest cut stays over the sand and even", float(lows[1][0]) > 0.15 and float(lows[1][1]) < 48.0, "his hand %.2f m over it, at most %.0f degrees a tick (without the tilt %.2f m, %.0f)" % [lows[1][0], lows[1][1], lows[0][0], lows[0][1]])


## Mean angle between the blade and the swing plane (shoulder->hand and the
## hand's velocity) over the fast frames of the attack clips the boy uses.
func _swing_plane_error(boy: BoyModel) -> float:
	var sk := boy.skel
	var mx := boy._model_xform(sk)
	var hand := sk.find_bone("RightHand")
	var sh := sk.find_bone("RightUpperArm")
	var total := 0.0
	var count := 0
	for c in boy.ATTACK_CLIPS + [boy.HEAVY_CLIP]:
		var a := boy.anim.get_animation(c)
		boy.anim.play(c, 0.0)
		var rows: Array = []
		var peak := 0.0
		var prev := Vector3.INF
		for i in 121:
			boy.anim.seek(a.length * float(i) / 120.0, true)
			var hx := mx * sk.get_bone_global_pose(hand)
			if prev != Vector3.INF:
				var v := (hx.origin - prev) * 120.0 / a.length
				var radial := (hx.origin - mx * sk.get_bone_global_pose(sh).origin).normalized()
				var bd := ((hx * boy.HAND_SWORD).basis * Vector3.UP).normalized()
				if v.length() > 0.5:
					rows.append([v.length(), rad_to_deg(asin(clampf(absf(bd.dot(radial.cross(v).normalized())), 0.0, 1.0)))])
					peak = maxf(peak, v.length())
			prev = hx.origin
		for r in rows:
			if r[0] > peak * 0.5:
				total += r[1]
				count += 1
	return total / maxf(1.0, float(count))


var _hands_gap: Array[float] = []
var _th_boy: BoyModel


var _tip_low := 9.0
var _held_off: Array[float] = []
var _landed := 0


func _on_th_updated() -> void:
	var sk := _th_boy.skel
	var hx := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))
	_tip_low = minf(_tip_low, ((hx * _th_boy.HAND_SWORD) * _th_boy.blade.tip_local).y)
	var r := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand")).origin
	var l := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin
	_hands_gap.append(r.distance_to(l))
	if _th_boy.off_weight > 0.99:
		_held_off.append(_th_boy.off_align.reach_error)


## Both hands on the grip through the swings (BoyOffHand + the left-arm IK):
## the clips alone keep the hands 0.6-1.25 m apart.
func _two_hand_test() -> void:
	_th_boy = BoyModel.new()
	add_child(_th_boy)
	_th_boy.build()
	_th_boy.set_armed(true, true)
	await get_tree().physics_frame
	_th_boy.skel.skeleton_updated.connect(_on_th_updated)
	var dt := 1.0 / 60.0
	for k in 4:
		var dur := 1.35 if k == 3 else 0.9
		var tt := 0.0
		while tt < dur:
			tt += dt
			_th_boy.animate(dt, {"state": "HEAVY" if k == 3 else "ATTACK", "t": tt / dur, "combo": k, "windup_frac": 0.26 if k == 3 else 0.36, "active_frac": 0.42 if k == 3 else 0.54})
			await get_tree().physics_frame
			var lands := dur * (0.26 if k == 3 else 0.36)
			if tt >= lands and tt - dt < lands and _hands_gap[-1] < 0.13:
				_landed += 1
	_th_boy.skel.skeleton_updated.disconnect(_on_th_updated)
	var g := _hands_gap.duplicate()
	g.sort()
	var med: float = g[g.size() / 2]
	var p90: float = g[int(g.size() * 0.9)]
	_check("two hands on the grip through the swings (median hand gap < 0.2 m)", med < 0.2, "median %.2f m, 90th pct %.2f m, left-hand miss %.2f m" % [med, p90, _th_boy.off_align.reach_error])
	# a thrust or a dash ends at arm's length: there the left hand lets go and
	# goes out behind him, as the swordsman of the clip has it (it used to hang
	# in the air 20-25 cm beside the grip). So: on the grip or off it, never
	# beside it, and on it when the blow lands
	_held_off.sort()
	var off := _held_off[int(_held_off.size() * 0.9)] if _held_off.size() > 60 else 9.0
	_check("the left hand is on the grip as long as it holds (90th pct < 1 cm off its place)", off < 0.01, "%.3f m over %d frames" % [off, _held_off.size()])
	_check("both hands are on the grip when each blow lands", _landed == 4, "%d of 4" % _landed)
	# the floor is at y = 0 (section 7's box): the sand stops the blade
	_check("the ground stops the blade: the tip bites at most ~3 cm into the sand", _tip_low > -0.05, "lowest tip %.3f m" % _tip_low)
	_th_boy.queue_free()
	await get_tree().physics_frame

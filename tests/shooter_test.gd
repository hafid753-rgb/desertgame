extends Node
## Shooter proof-of-concept checks (headless):
##   godot --headless --path . --fixed-fps 30 res://tests/shooter_test.tscn
## Arena and cover generation, the rifle stance (muzzle on the aim, hands on
## the gun), taking cover (snap, gap, low/high, wall ends), exposure behind a
## low wall, damage rules, the raiders' cover AI, and the scripted fight.

var passed := 0
var failed := 0
var s: Node


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, ("  (" + detail + ")") if detail != "" else "")
	else:
		failed += 1
		print("FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _ready() -> void:
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	var waited := 0
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
		waited += 1
		if waited > 600:
			print("FAIL the arena never became ready")
			get_tree().quit(1)
			return
	await _frames(5)
	_arena()
	await _stance()
	await _aimed_feet()
	await _arms_follow_aim()
	await _aimed_roll_back()
	await _reversal_feet()
	await _crawl()
	await _roll()
	await _cover()
	await _damage()
	await _ai()
	s.queue_free()
	await _frames(3)
	await _demo()
	print("\nshooter: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _arena() -> void:
	var pts: Array = s.covers.points
	_check("cover points generated along the walls", pts.size() > 120, "%d" % pts.size())
	var low := 0
	var high := 0
	var camp := 0
	for p in pts:
		if s.covers.is_low(p):
			low += 1
		else:
			high += 1
		var d: Vector3 = p["pos"] - s.ksar_center
		if d.z < -20.0:
			camp += 1
	_check("both low and high cover exist", low > 10 and high > 10, "low %d high %d" % [low, high])
	_check("the camp walls give cover", camp >= 20, "%d" % camp)
	var bad := 0
	for p in pts:
		var gy: float = s.terrain.height(p["pos"].x, p["pos"].z)
		if absf(p["pos"].y - gy) > 0.05:
			bad += 1
	_check("cover points sit on the sand", bad == 0, "%d off" % bad)


func _stance() -> void:
	var h: ShooterHero = s.hero
	for r in s.raiders:
		r.set_physics_process(false)
	h.autopilot = true
	h.ctl["aim"] = true
	await _frames(40)
	var aim: Vector3 = s.cam.aim_point
	var mz := h.rifle.muzzle.global_position
	var fwd := h.rifle.forward()
	var ang := rad_to_deg(fwd.angle_to((aim - mz).normalized()))
	# AGLS's aim-sweep frame holds the barrel a little low and right of the
	# line; rounds go from the muzzle to the crosshair regardless
	_check("shouldered (AGLS aim sweep): the muzzle points near the crosshair", ang < 20.0, "%.2f deg" % ang)
	var sk := h.model.skel
	var grip = sk.get_node("RifleGrip")   # the last rifle layer (AglsRifleLayer GRIP)
	var rh: Vector3 = grip.solved_hand   # the pose inside the modifier pass
	var on_socket := (h.rifle.global_transform.origin - rh).length()
	_check("the AK sits on AGLS's hand_RifleSocket", absf(on_socket - h.hands.socket.origin.length()) < 0.03, "%.3f m" % on_socket)
	_check("the support hand is on AGLS's AK grip (handguard)", grip.grip_error < 0.05, "%.3f m off" % grip.grip_error)
	# the left wrist on the weapon: near its bore line, ahead of the grip
	var o := h.rifle.global_position
	var ax := h.rifle.forward()
	var lw: Vector3 = grip.solved_left - o
	var along := lw.dot(ax)
	var off := (lw - ax * along).length()
	_check("left hand on the weapon (ALS hand IK on ik_hand_l)", off < 0.15 and along > -0.05 and along < 0.55, "%.2f m off the bore, %.2f m ahead" % [off, along])
	var sweep := remap(clampf(h.layer.aiming_angle().y, -90, 90), -90, 90, 1, 0)
	_check("aim sweep time from the pitch (AGLS UpdateAimingValues)", sweep > 0.0 and sweep < 1.0, "%.2f" % sweep)
	h.ctl["aim"] = false
	await _frames(30)
	var aim2: Vector3 = s.cam.aim_point
	var off_line := rad_to_deg(h.rifle.forward().angle_to((aim2 - h.rifle.muzzle.global_position).normalized()))
	_check("ready (AGLS rifle pose): the gun comes off the line", off_line > 20.0, "%.1f deg off the crosshair" % off_line)


## AGLS's crawl IK layer (ALS_IK_Control_Crawl / ALS_CrawlingFullBodyIK):
## linked while BasePose_Crawl > 0.5, its feet and spine effectors reached,
## the old contact layer standing down; unlinked again once up.
var _step_max := 0.0

func _read_step() -> void:
	var h: ShooterHero = s.hero
	if h.model.inertia.last_dt <= 1e-6:
		return
	var sk: Skeleton3D = h.model.skel
	for i in 2:
		var f := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftToes", "RightToes"][i])).origin
		if not (_trail[i] as Array).is_empty():
			_step_max = maxf(_step_max, (_trail[i][0] as Vector3).y - f.y)
		_trail[i] = [f]


var _foot_in := INF

func _read_foot_in() -> void:
	var sk: Skeleton3D = s.hero.model.skel
	var hp := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	for n in ["LeftToes", "RightToes"]:
		var f := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
		_foot_in = minf(_foot_in, Vector2(f.x - hp.x, f.z - hp.z).length())


func _crawl() -> void:
	var h: ShooterHero = s.hero
	var m: AglsMan = h.model
	h.ctl["aim"] = false
	h.ctl["drop"] = true            # a 0.5 s hold (physics runs at 60 Hz)
	await _frames(40)
	h.ctl["drop"] = false
	await _frames(150)
	var c := m.crawl_ik
	_check("crawling: AGLS's crawl IK layer is linked (BasePose_Crawl > 0.5)", h.crawling and c.alpha == 1.0, "crawling %s alpha %.1f" % [h.crawling, c.alpha])
	_check("the contact layer stands down under it", m.contact.crawl_weight == 1.0, "%.1f" % m.contact.crawl_weight)
	var worst := 0.0
	for k in ["foot_l", "foot_r", "spine"]:
		worst = maxf(worst, float(c.debug[k][3]) if (c.debug[k] as Array).size() > 3 else INF)
	_check("Full Body IK puts the feet and spine on the rig's goals", worst < 0.01, "worst %.1f cm" % (worst * 100.0))
	# stopping a crawl: AGLS stride-warps only while Grounded, so the stop
	# must not draw the feet in under the body (audit crawlstride=on)
	h.ctl["move"] = Vector2(0, 1)
	await _frames(120)
	h.ctl["move"] = Vector2.ZERO
	_foot_in = INF
	h.model.skel.skeleton_updated.connect(_read_foot_in)
	await _frames(60)
	h.model.skel.skeleton_updated.disconnect(_read_foot_in)
	_check("stopping a crawl leaves the feet out behind him", _foot_in > 0.40, "nearest foot %.0f cm from the hips" % (_foot_in * 100.0))
	await _frames(60)
	_trail = [[], []]
	_step_max = 0.0
	h.model.skel.skeleton_updated.connect(_read_step)
	h.ctl["drop"] = true
	await _frames(4)
	h.ctl["drop"] = false
	await _frames(12)
	_check("the get-up plays AGLS's crawl-to-crouch clip from its start",
		m.stack.top_clip() == "MM_Crawling_Transition_CrawlToCrouch_Idle" and m.stack.top_time() < 0.6,
		"%s at %.2f s" % [m.stack.top_clip(), m.stack.top_time()])
	await _frames(168)
	h.model.skel.skeleton_updated.disconnect(_read_step)
	# the crawl IK layer blends out over 0.2 s (audit ikswap=cut)
	_check("getting up, no foot drops in one frame as the IK layer changes", _step_max < 0.08, "largest drop %.0f cm" % (_step_max * 100.0))
	_check("up again: the default IK layer is back (crawl IK unlinked)", not h.crawling and c.alpha == 0.0 and m.contact.crawl_weight == 0.0, "crawling %s alpha %.1f" % [h.crawling, c.alpha])
	h.ctl["drop"] = true
	await _frames(4)
	h.ctl["drop"] = false
	await _frames(80)



## Aiming, the overlay's legs swing the FK feet; AGLS puts them back on the
## layered IK foot bones (ik_foot_l / _r), which stay on the ground. The
## planted balls' height over the sand, from the final pose.
var _ball_hi := -INF
var _ball_lo := INF
var _ball_n := 0
var _ball_ok := 0
## Aiming, the camera turned 120 deg in a second: the rifle turns with the
## chest and the head (the owner, 2026-12-22: "shouldn't the arms follow the
## head?"). It used to stay on the hips' heading, up to 114 deg off the aim.
var _gun_off := 0.0
var _head_off := 0.0
var _head_ref := []
func _arms_drawn() -> void:
	var h: ShooterHero = s.hero
	if h.model.inertia.last_dt <= 1e-6:
		return
	var aim: Vector3 = s.cam.flat_forward()
	var gun: Vector3 = h.rifle.global_basis.z
	_gun_off = maxf(_gun_off, absf(rad_to_deg(Vector2(gun.x, gun.z).angle_to(Vector2(aim.x, aim.z)))))
	var sk: Skeleton3D = h.model.skel
	var head: Basis = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).basis.orthonormalized()
	var yaw := atan2(-aim.x, -aim.z)
	if _head_ref.is_empty():
		_head_ref = [head, yaw]
	var turned := (head * (_head_ref[0] as Basis).inverse()).get_euler(EULER_ORDER_YXZ).y
	_head_off = maxf(_head_off, absf(rad_to_deg(angle_difference(turned, yaw - float(_head_ref[1])))))


func _arms_follow_aim() -> void:
	var h: ShooterHero = s.hero
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = true
	await _frames(70)
	_gun_off = 0.0
	_head_off = 0.0
	_head_ref = []
	h.model.skel.skeleton_updated.connect(_arms_drawn)
	for dir in [1.0, -1.0]:
		for i in 60:
			h.ctl["look"] = Vector2(2.1 * dir, 0) / 60.0
			await get_tree().physics_frame
		h.ctl["look"] = Vector2.ZERO
		await _frames(50)
	h.model.skel.skeleton_updated.disconnect(_arms_drawn)
	h.ctl["aim"] = false
	_check("turning while aiming, the rifle follows the aim with the head", _gun_off < 20.0 and _head_off < 20.0,
		"gun up to %.0f deg off the aim, head %.0f" % [_gun_off, _head_off])


## Out of the roll back he spins round to his target: the body must turn, not
## jump (the turn in place dropped the offset root in one frame, 34 deg), the
## left hand stay on the gun, and the gun be drawn with the pose (its own
## physics interpolation drew it half a turn behind the hands).
var _grip_worst := 0.0
func _grip_drawn() -> void:
	var h: ShooterHero = s.hero
	if h.model.inertia.last_dt <= 1e-6 or h.state != "MOVE":
		return
	for c in h.model.skel.get_children():
		if c.name == "RifleGrip":
			_grip_worst = maxf(_grip_worst, c.grip_error)


func _aimed_roll_back() -> void:
	var h: ShooterHero = s.hero
	h.ctl["aim"] = true
	await _frames(40)
	_check("the rifle is drawn with the hands", not h.rifle.top_level and h.rifle.physics_interpolation_mode == Node.PHYSICS_INTERPOLATION_MODE_OFF)
	h.ctl["roll"] = Vector2(0, -1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	var rolled := h.state == "ROLL"
	_grip_worst = 0.0
	h.model.skel.skeleton_updated.connect(_grip_drawn)
	var yaw := h.model.global_rotation.y
	var worst := 0.0
	var turned := 0.0
	for i in 150:
		await get_tree().physics_frame
		var now := h.model.global_rotation.y
		if h.state == "MOVE":
			worst = maxf(worst, absf(rad_to_deg(angle_difference(yaw, now))))
			turned += absf(rad_to_deg(angle_difference(yaw, now)))
		yaw = now
	h.model.skel.skeleton_updated.disconnect(_grip_drawn)
	h.ctl["aim"] = false
	_check("up from the roll back he turns round without a jump", rolled and turned > 90.0 and worst < 15.0,
		"at most %.1f deg in a step (%.0f in all)" % [worst, turned])
	_check("and the left hand stays on the rifle", _grip_worst < 0.08, "%.1f cm off at most" % [_grip_worst * 100.0])
	await _frames(40)


func _aimed_feet() -> void:
	var h: ShooterHero = s.hero
	h.model.skel.skeleton_updated.connect(_read_balls)
	h.ctl["aim"] = true
	await _frames(60)
	for mv in [["aim idle", Vector2.ZERO], ["aimed strafe left", Vector2(-1, 0)], ["aimed strafe right", Vector2(1, 0)], ["aimed back-pedal", Vector2(0, -1)]]:
		h.ctl["move"] = mv[1]
		_ball_hi = -INF
		_ball_lo = INF
		_ball_n = 0
		_ball_ok = 0
		await _frames(90)
		_check("%s: the planted feet are on the ground" % mv[0], _ball_n > 20 and _ball_ok >= 0.9 * _ball_n,
			"%d of %d readings within -3 .. 10 cm; %.1f .. %.1f cm over the sand" % [_ball_ok, _ball_n, _ball_lo * 100.0, _ball_hi * 100.0])
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = false
	h.model.skel.skeleton_updated.disconnect(_read_balls)
	await _frames(60)


## Reversing an aimed strafe: the clip's root motion passes through zero at
## the turnaround, and the stride warp has to ease across it. Cut off there it
## threw both feet ~15 cm out and back in one frame (audit stridesnap=old).
var _spike := 0.0
var _trail := [[], []]

func _reversal_feet() -> void:
	var h: ShooterHero = s.hero
	h.ctl["aim"] = true
	h.ctl["move"] = Vector2(-1, 0)
	await _frames(90)
	_spike = 0.0
	_trail = [[], []]
	h.model.skel.skeleton_updated.connect(_read_spike)
	for x in [1, -1, 1, -1]:
		h.ctl["move"] = Vector2(x, 0)
		await _frames(100)
	h.model.skel.skeleton_updated.disconnect(_read_spike)
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = false
	await _frames(60)
	_check("aimed strafe reversals: no foot jumps out and back in a frame", _trail[0].size() == 3 and _spike < 0.06,
		"largest one-frame spike %.1f cm" % (_spike * 100.0))


func _read_spike() -> void:
	var h: ShooterHero = s.hero
	if h.model.inertia.last_dt <= 1e-6:
		return
	var sk: Skeleton3D = h.model.skel
	for i in 2:
		var tr: Array = _trail[i]
		tr.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftToes", "RightToes"][i])).origin)
		if tr.size() > 3:
			tr.pop_front()
		if tr.size() == 3 and (tr[1] - tr[0]).dot(tr[2] - tr[1]) < 0.0:
			_spike = maxf(_spike, ((tr[2] - tr[1]) - (tr[1] - tr[0])).length() * 0.5)


func _read_balls() -> void:
	var h: ShooterHero = s.hero
	var pl = h.model._plant
	if not (pl is AglsFootPlacement) or not pl.active:
		return
	var sk: Skeleton3D = h.model.skel
	for i in 2:
		if float(pl.foot_speed[i]) >= 30.0:
			continue
		var f := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftToes", "RightToes"][i])).origin
		var hit := h.get_world_3d().direct_space_state.intersect_ray(
			PhysicsRayQueryParameters3D.create(f + Vector3.UP, f + Vector3.DOWN * 2.0, Combat.LAYER_WORLD))
		if hit.is_empty():
			continue
		var up: float = f.y - (hit["position"] as Vector3).y
		_ball_hi = maxf(_ball_hi, up)
		_ball_lo = minf(_ball_lo, up)
		_ball_n += 1
		if up > -0.03 and up < 0.10:
			_ball_ok += 1


## AGLS plays rolls in BaseLayer-LowerPriority under the rifle overlay: the
## rifle stays in the right hand through the roll (not slung).
func _roll() -> void:
	var h: ShooterHero = s.hero
	h.ctl["aim"] = false
	await _frames(20)
	h.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	h.ctl["roll"] = Vector2.ZERO
	var rolled := false
	var worst := 0.0
	var ovr := 0.0
	var n := 0
	while h.state == "ROLL" and n < 240:
		rolled = true
		ovr = maxf(ovr, h.layer._ovr_w)
		var grip = h.model.skel.get_node("RifleGrip")
		var rh: Vector3 = grip.solved_hand
		worst = maxf(worst, absf((h.rifle.global_transform.origin - rh).length() - h.hands.socket.origin.length()))
		n += 1
		await _frames(1)
	_check("a roll keeps the rifle in the right hand (AGLS: the overlay stays layered)", rolled and worst < 0.05,
		"rolled %s, worst %.3f m off the socket" % [rolled, worst])
	_check("the roll's OverlayOverride window switches the rifle overlay to its override pose", ovr > 0.95, "weight %.2f" % ovr)
	var am := h.model as AglsMan
	var w0 := am.montage_out_weight()
	await _frames(3)
	var w1 := am.montage_out_weight()
	await _frames(int(0.25 * Engine.physics_ticks_per_second))
	_check("the roll blends out as UE's Montage_Stop does (0.25 s linear crossfade into the locomotion)",
		w0 > 0.85 and w1 < w0 and w1 > 0.4 and am.montage_out_weight() == 0.0 and am.clip_mix.groups.is_empty(),
		"weights %.2f, %.2f, then %.2f" % [w0, w1, am.montage_out_weight()])
	await _frames(29)
	_check("... and back after the window", h.layer._ovr_w == 0.0 and h.layer.override_state == 0, "weight %.2f state %d" % [h.layer._ovr_w, h.layer.override_state])


func _cover() -> void:
	var h: ShooterHero = s.hero
	# the first camp wall, from its north side
	var w: Array = s.CAMP_WALLS[0]
	var wall: Vector3 = s.ksar_center + Vector3(w[0], 0, w[1])
	h.global_position = Vector3(wall.x, s.terrain.height(wall.x, wall.z - 0.8) + 0.1, wall.z - 0.8)
	h.velocity = Vector3.ZERO
	s.cam.yaw = PI
	await _frames(10)
	h.ctl["move"] = Vector2(0, 1)
	h.ctl["cover"] = true
	await _frames(2)
	h.ctl["cover"] = false
	h.ctl["move"] = Vector2.ZERO
	await _frames(30)
	_check("takes cover at the wall", h.state == "COVER", h.state)
	_check("a chest-high wall reads as low cover", h.cover_low)
	var gap := (wall.z - 0.4) - h.global_position.z
	_check("held against the wall at the capsule radius (AGLS MoveCharToWall)", absf(gap - ShooterHero.RADIUS) < 0.12, "%.2f m" % gap)
	var facing := (-h.global_basis.z).dot(Vector3(0, 0, 1))
	_check("faces the wall", facing > 0.9, "%.2f" % facing)
	await _frames(30)
	_check("crouched behind it (AGLS cover clip)", h._crouch > 0.5 and h.model.clip_override.begins_with("agls_cover/MM_Cover_Crouch"), h.model.clip_override)
	h.model.skel.skeleton_updated.connect(_read_balls)
	_ball_hi = -INF
	_ball_lo = INF
	_ball_n = 0
	_ball_ok = 0
	await _frames(40)
	h.model.skel.skeleton_updated.disconnect(_read_balls)
	_check("in low cover the feet are on the ground (AGLS keeps Foot Placement on)", _ball_n > 20 and _ball_ok >= 0.9 * _ball_n,
		"%.1f .. %.1f cm over the sand" % [_ball_lo * 100.0, _ball_hi * 100.0])
	var spot := h.global_position + Vector3(0, 0, 14)
	spot.y = s.terrain.height(spot.x, spot.z)
	_check("hidden from the far side while crouched", not h.is_exposed_to(spot + Vector3.UP * 1.5))
	h.ctl["aim"] = true
	await _frames(30)
	_check("pops up to aim over it", h.is_exposed_to(spot + Vector3.UP * 1.5) and h._crouch < 0.5)
	h.ctl["aim"] = false
	# slide along to the wall's end: it stops there, still in cover
	h.ctl["move"] = Vector2(1, 0)
	await _frames(150)
	h.ctl["move"] = Vector2.ZERO
	await _frames(5)
	var off := absf(h.global_position.x - wall.x)
	_check("stops at the wall's end (AGLS CheckCanStartMove)", h.state == "COVER" and off < float(w[2]) * 0.5 + 0.25, "edge %d, %.2f m from centre" % [h.cover_edge, off])
	# pushing away from the wall leaves cover
	h.ctl["move"] = Vector2(0, -1)
	await _frames(20)
	h.ctl["move"] = Vector2.ZERO
	_check("pulling away leaves cover", h.state == "MOVE", h.state)


func _damage() -> void:
	var r: Raider = s.raiders[0]
	var from := r.global_position + Vector3(0, 1.3, -10)
	r.take_hit(ShooterHero.DAMAGE, from, r.global_position + Vector3.UP, Vector3.BACK)
	_check("a hit plays an AGLS hit reaction", r._react_clip.begins_with("agls_react/AGLS_HitReaction"), r._react_clip)
	r.take_hit(ShooterHero.DAMAGE, from, r.global_position + Vector3.UP, Vector3.BACK)
	_check("two body hits do not kill", not r.dead, "%.0f hp" % r.health)
	r.take_hit(ShooterHero.DAMAGE, from, r.global_position + Vector3.UP, Vector3.BACK)
	_check("the third does", r.dead)
	var r2: Raider = s.raiders[1]
	r2.take_hit(ShooterHero.HEAD_DAMAGE, from, r2.global_position + Vector3.UP * 1.6, Vector3.BACK, true)
	_check("a headshot kills, with AGLS's head death", r2.dead and r2._death_clip == Raider.HEAD_DEATH)
	await _frames(2)
	_check("dead raiders stop bullets no more", r.collision_layer == 0 and r2.collision_layer == 0)


func _ai() -> void:
	var h: ShooterHero = s.hero
	h.global_position = s.ksar_center + Vector3(3, 0, -36)
	h.global_position.y = s.terrain.height(h.global_position.x, h.global_position.z) + 0.1
	var alive: Array = []
	for r in s.raiders:
		if not r.dead:
			r.set_physics_process(true)
			alive.append(r)
	alive[0].alert()
	alive[0]._alert_all()
	await _frames(30 * 9)
	var in_cover := 0
	var claimed := {}
	var dup := false
	for r in alive:
		if r.reached_cover:
			in_cover += 1
		if not r.cover.is_empty():
			var key := str(r.cover["pos"])
			if claimed.has(key):
				dup = true
			claimed[key] = true
	_check("raiders reach cover within 9 s", in_cover >= alive.size() - 1, "%d of %d" % [in_cover, alive.size()])
	_check("no two raiders share a cover point", not dup)
	var protected := 0
	for r in alive:
		if r.state in ["COVER", "PEEK"] and r._cover_protects():
			protected += 1
	_check("their covers protect them from the hero", protected >= 3, "%d" % protected)


func _demo() -> void:
	var d := (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	# the demo flag comes from the command line; set it up by hand here
	add_child(d)
	while d.get("ready_for_play") != true:
		await get_tree().process_frame
	d.hero.autopilot = true
	var demo := ShooterDemo.new()
	demo.main = d
	d.add_child(demo)
	var t := 0
	# past the demo's own 95 s timeout, in physics frames (60 Hz, not 30)
	while not demo.finished and t < Engine.physics_ticks_per_second * 100:
		await get_tree().physics_frame
		t += 1
	var sm: Dictionary = demo.summary
	_check("the scripted fight clears the camp", sm.get("result", "") == "cleared", JSON.stringify(sm))
	_check("from cover (two walls)", int(sm.get("covers", 0)) >= 2)
	_check("the boy survives it", float(sm.get("health", 0)) > 0.0)

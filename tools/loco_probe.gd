extends Node
## AGLS motion matching on the hero: a scripted run (idle, start, run, 90 deg
## turn, 180 deg reversal, stop, a turn in place, aimed strafe, stop). Logs
## each database/clip the matcher picks, search cost and time, foot slide.
##   godot --headless --path . --fixed-fps 30 res://tools/loco_probe.tscn
## Video (needs a display):
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/loco.avi res://tools/loco_probe.tscn
var s: Node
var h: ShooterHero
var t := 0.0
var last := ""
var worst_us := 0
var sum_us := 0
var n_search := 0
## user arg trace=a-b: every frame between a and b seconds
var _trace := Vector2(INF, INF)
## rifle vs chest motion per scripted step: [n, sum, sumsq] of heights
var _gun := {}
var _step := ""
## hands on the gun, read from the final pose (skeleton_updated): per step
## [n, sum_r, max_r, sum_l, max_l] wrist error in cm
var _hands := {}
var _last_hands := Vector2.ZERO
var _slide := {}               # step -> max planted-foot slide (cm)
var _slide2 := {}              # step -> summed frame-to-frame drift of planted balls (cm)
var _lift := {}                # step -> [min, max] height of planted balls over the ground (m)
var _prev_ball := [Vector3.INF, Vector3.INF]
var _raw_slide := {}           # same on the blend stack's output, before IK
var _raw_at := [Vector3.INF, Vector3.INF]
var _plant_at := [Vector3.INF, Vector3.INF]
var _warp := {}                # step -> [n, sum |angle|, max |angle|] (deg)
var _last_st := ""
var _last_mont := ""
const SCRIPT := [
	[1.5, Vector2.ZERO, false, "idle"],
	[2.5, Vector2(0, 1), false, "start + run forward"],
	[1.6, Vector2(1, 0), false, "turn right 90"],
	[1.6, Vector2(-1, 0), false, "reverse 180"],
	[1.6, Vector2.ZERO, false, "stop"],
	[0.2, Vector2(0, -1), false, "tap back"],
	[2.0, Vector2.ZERO, false, "settle / turn in place"],
	[2.0, Vector2(-1, 0), true, "aimed strafe left"],
	[1.0, Vector2(0, -1), true, "aimed back-pedal"],
	[1.5, Vector2.ZERO, true, "stop aimed"],
]

## user arg script=crawl: into the crawl, forward, a turn, get up (a short
## reel for the crawl IK layer)
const CRAWL_SCRIPT := [
	[1.0, Vector2.ZERO, false, "idle"],
	[0.7, Vector2.ZERO, false, "alt hold: crawl", {"drop": true}],
	[1.6, Vector2.ZERO, false, "crawl in / idle"],
	[2.4, Vector2(0, 1), false, "crawl forward"],
	[1.4, Vector2(1, 0), false, "crawl turn right"],
	[0.6, Vector2.ZERO, false, "crawl stop"],
	[0.1, Vector2.ZERO, false, "alt tap: get up", {"drop": true}],
	[1.8, Vector2.ZERO, false, "crawl out to crouch"],
]

## user arg script=aim: aimed movement, aimed turns in place, rolls (a reel
## for the owner's review)
const AIM_SCRIPT := [
	[1.0, Vector2.ZERO, false, "idle"],
	[1.2, Vector2.ZERO, true, "aim idle"],
	[1.8, Vector2(-1, 0), true, "aimed strafe left"],
	[1.8, Vector2(1, 0), true, "aimed strafe right"],
	[1.0, Vector2.ZERO, true, "stop aimed"],
	[2.2, Vector2.ZERO, true, "aim turn stand", {"look": Vector2(1.6, 0)}],
	[0.1, Vector2.ZERO, false, "alt tap: crouch", {"drop": true}],
	[1.0, Vector2.ZERO, true, "crouch aim idle"],
	[2.2, Vector2.ZERO, true, "aim turn crouch", {"look": Vector2(-1.6, 0)}],
	[0.1, Vector2.ZERO, false, "alt tap: stand", {"drop": true}],
	[1.0, Vector2(0, 1), false, "run"],
	[1.6, Vector2(0, 1), false, "roll forward", {"roll": Vector2(0, 1)}],
	[1.8, Vector2(1, 0), true, "aimed roll right", {"roll": Vector2(1, 0)}],
	[1.0, Vector2.ZERO, false, "settle"],
]

## user arg script=strafe: each aimed strafe from standing, then both
## reversals (a reversal's slide is not the strafe's)
const STRAFE_SCRIPT := [
	[1.0, Vector2.ZERO, false, "idle"],
	[1.2, Vector2.ZERO, true, "aim idle"],
	[1.8, Vector2(1, 0), true, "strafe right from idle"],
	[1.6, Vector2.ZERO, true, "stop from right"],
	[1.8, Vector2(-1, 0), true, "strafe left from idle"],
	[1.6, Vector2.ZERO, true, "stop from left"],
	[1.8, Vector2(1, 0), true, "strafe right again"],
	[1.8, Vector2(-1, 0), true, "reverse right to left"],
	[1.8, Vector2(1, 0), true, "reverse left to right"],
	[1.6, Vector2.ZERO, true, "stop"],
]

## user arg script=roll: rolls with the rifle (a short reel for the owner)
const ROLL_SCRIPT := [
	[1.0, Vector2.ZERO, false, "idle"],
	[1.0, Vector2(0, 1), false, "run"],
	[1.8, Vector2(0, 1), false, "roll forward", {"roll": Vector2(0, 1)}],
	[1.0, Vector2.ZERO, false, "settle"],
	[1.8, Vector2(1, 0), true, "aimed roll right", {"roll": Vector2(1, 0)}],
	[1.8, Vector2(0, -1), true, "aimed roll back", {"roll": Vector2(0, -1)}],
	[1.0, Vector2.ZERO, false, "settle"],
]

## user arg script=prone: down, forward, stop, aim, an aimed turn, up (the
## owner's prone review reel; with sidecam)
const PRONE_SCRIPT := [
	[0.6, Vector2.ZERO, false, "idle"],
	[0.6, Vector2.ZERO, false, "alt hold: crawl", {"drop": true}],
	[1.7, Vector2.ZERO, false, "crawl in"],
	[2.0, Vector2(0, 1), false, "crawl forward"],
	[1.0, Vector2.ZERO, false, "crawl stop"],
	[0.8, Vector2.ZERO, true, "crawl aim idle"],
	[1.5, Vector2.ZERO, true, "aim turn crawl", {"look_rate": Vector2(1.6, 0)}],
	[0.8, Vector2.ZERO, false, "settle crawl"],
	[0.1, Vector2.ZERO, false, "alt tap: get up", {"drop": true}],
	[1.9, Vector2.ZERO, false, "crawl out to crouch"],
]

## user arg script=aimturn: aimed turns in place standing, crouched and
## prone, the camera turned at a steady 120 deg/s (as a player turns), seen
## from above to show the feet
const AIMTURN_SCRIPT := [
	[1.0, Vector2.ZERO, true, "aim idle", {"pitch": -0.8, "dist": 1.8}],
	[1.5, Vector2.ZERO, true, "aim turn stand", {"look_rate": Vector2(2.1, 0)}],
	[1.2, Vector2.ZERO, true, "settle"],
	[0.1, Vector2.ZERO, false, "alt tap: crouch", {"drop": true}],
	[1.2, Vector2.ZERO, true, "crouch aim idle", {"pitch": -0.8, "dist": 1.8}],
	[1.5, Vector2.ZERO, true, "aim turn crouch", {"look_rate": Vector2(-2.1, 0)}],
	[1.2, Vector2.ZERO, true, "settle crouch"],
	[0.7, Vector2.ZERO, false, "alt hold: crawl", {"drop": true}],
	[2.0, Vector2.ZERO, true, "crawl aim idle", {"pitch": -0.8, "dist": 1.8}],
	[1.5, Vector2.ZERO, true, "aim turn crawl", {"look_rate": Vector2(2.1, 0)}],
	[1.5, Vector2.ZERO, true, "settle crawl"],
]

## user arg script=stance: crouch and crawl (Left Alt taps and holds)
const ALT := {"drop": true}
const STANCE_SCRIPT := [
	[1.0, Vector2.ZERO, false, "idle"],
	[0.1, Vector2.ZERO, false, "alt tap: crouch", ALT],
	[1.5, Vector2.ZERO, false, "crouch idle"],
	[2.5, Vector2(0, 1), false, "crouch walk forward"],
	[1.4, Vector2(1, 0), false, "crouch turn right 90"],
	[1.5, Vector2.ZERO, false, "crouch stop"],
	[2.0, Vector2(-1, 0), true, "crouch aimed strafe"],
	[1.2, Vector2.ZERO, true, "crouch stop aimed"],
	[0.1, Vector2.ZERO, false, "alt tap: stand", ALT],
	[1.5, Vector2.ZERO, false, "stand up"],
	[0.7, Vector2.ZERO, false, "alt hold: crawl", ALT],
	[2.3, Vector2.ZERO, false, "crawl in / idle"],
	[3.0, Vector2(0, 1), false, "crawl forward"],
	[2.0, Vector2(1, 0), false, "crawl turn right"],
	[1.5, Vector2.ZERO, false, "crawl stop"],
	[0.1, Vector2.ZERO, false, "alt tap: get up", ALT],
	[2.5, Vector2.ZERO, false, "crawl out to crouch"],
	[0.7, Vector2.ZERO, false, "alt hold: crawl again", ALT],
	[2.0, Vector2(0, 1), false, "crawl forward 2"],
	[0.1, Vector2(0, 1), false, "alt tap: get up moving", ALT],
	[2.0, Vector2(0, 1), false, "crawl out moving"],
	[0.1, Vector2.ZERO, false, "alt tap: stand", ALT],
	[2.0, Vector2.ZERO, false, "stand up 2"],
	[2.0, Vector2(0, 1), false, "roll forward", {"roll": Vector2(0, 1)}],
	[1.0, Vector2.ZERO, false, "settle after roll"],
	[2.0, Vector2(1, 0), true, "aimed roll right", {"roll": Vector2(1, 0)}],
	[2.0, Vector2(0, -1), true, "aimed roll back", {"roll": Vector2(0, -1)}],
	[1.5, Vector2.ZERO, false, "settle"],
	[1.5, Vector2.ZERO, true, "aim idle"],
	[2.5, Vector2.ZERO, true, "aim turn stand", {"look": Vector2(1.6, 0)}],
	[0.1, Vector2.ZERO, false, "alt tap: crouch 2", ALT],
	[1.5, Vector2.ZERO, true, "crouch aim idle"],
	[2.5, Vector2.ZERO, true, "aim turn crouch", {"look": Vector2(-1.6, 0)}],
	[0.7, Vector2.ZERO, false, "alt hold: crawl 3", ALT],
	[2.5, Vector2.ZERO, true, "crawl aim idle"],
	[3.0, Vector2.ZERO, true, "aim turn crawl", {"look": Vector2(1.3, 0)}],
	[0.1, Vector2.ZERO, false, "alt tap: get up 3", ALT],
	[2.0, Vector2.ZERO, false, "end"],
]


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("trace="):
			var p := a.trim_prefix("trace=").split("-")
			_trace = Vector2(float(p[0]), float(p[1]))
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	if OS.get_cmdline_user_args().has("driftlog"):
		var names := []
		for c in h.model.skel.get_children():
			if c is SkeletonModifier3D:
				names.append("%s(%s)" % [c.name, c.get_script().get_global_name() if c.get_script() else c.get_class()])
		print("MODIFIERS ", " > ".join(names))
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	s.cam.yaw = h.rotation.y
	h.model.skel.skeleton_updated.connect(_on_pose)
	# nomod=<Name>: switch a skeleton modifier off for the whole run (isolates
	# which layer causes a measured artifact); its influence is held at 0
	if OS.get_cmdline_user_args().has("listmods"):
		for c in h.model.skel.get_children():
			print("mod: ", c.name, " ", c.get_class(), " ", c.get_script().resource_path if c.get_script() else "")
	var nomod := _arg_or("nomod", "")
	if nomod != "":
		for c in h.model.skel.get_children():
			if c is SkeletonModifier3D and String(c.name).contains(nomod):
				print("nomod: ", c.name)
				(c as SkeletonModifier3D).process_mode = Node.PROCESS_MODE_DISABLED
				(c as SkeletonModifier3D).influence = 0.0
	if OS.get_cmdline_user_args().has("drawn"):
		h.model.skel.skeleton_updated.connect(_on_drawn_pass)
		get_tree().process_frame.connect(_on_frame)
	if OS.get_cmdline_user_args().has("layers"):
		_hook_layers(h.model.skel)
	if OS.get_cmdline_user_args().has("crawlik") and h.model.get("crawl_ik"):
		(h.model.crawl_ik as SkeletonModifier3D).modification_processed.connect(_on_crawl_ik)
	if s.cam.has_method("set"):
		s.cam.target = h.model
	await get_tree().create_timer(0.5).timeout
	var total := 0.0
	# user arg steps=1,4,7: only those script steps (shorter videos)
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("steps="):
			for x in a.trim_prefix("steps=").split(","):
				only.append(int(x))
	var script: Array = STANCE_SCRIPT if OS.get_cmdline_user_args().has("script=stance") else SCRIPT
	if OS.get_cmdline_user_args().has("script=aimturn"):
		script = AIMTURN_SCRIPT
	if OS.get_cmdline_user_args().has("script=roll"):
		script = ROLL_SCRIPT
	if OS.get_cmdline_user_args().has("script=aim"):
		script = AIM_SCRIPT
	if OS.get_cmdline_user_args().has("script=strafe"):
		script = STRAFE_SCRIPT
	if OS.get_cmdline_user_args().has("script=prone"):
		script = PRONE_SCRIPT
	if OS.get_cmdline_user_args().has("script=crawl"):
		script = CRAWL_SCRIPT
	for si in script.size():
		var step: Array = script[si]
		if not only.is_empty() and not only.has(si):
			continue
		print("--- ", step[3])
		_step = step[3]
		h.ctl["move"] = step[1]
		h.ctl["aim"] = step[2]
		h.ctl["drop"] = step.size() > 4 and bool((step[4] as Dictionary).get("drop", false))
		var end := total + float(step[0])
		if step.size() > 4 and (step[4] as Dictionary).has("look"):
			h.ctl["look"] = step[4]["look"]
		if step.size() > 4 and (step[4] as Dictionary).has("roll"):
			await get_tree().physics_frame
			h.ctl["roll"] = step[4]["roll"]
			await get_tree().physics_frame
			h.ctl["roll"] = Vector2.ZERO
		var lr: Vector2 = (step[4] as Dictionary).get("look_rate", Vector2.ZERO) if step.size() > 4 else Vector2.ZERO
		if OS.get_cmdline_user_args().has("sidecam") and get_node_or_null("SideCam") == null:
			# beside the hero at knee height, moving with him: feet on the ground
			var sc := Camera3D.new()
			sc.name = "SideCam"
			sc.fov = 44.0
			add_child(sc)
			sc.make_current()
		if OS.get_cmdline_user_args().has("topcam"):
			# a fixed camera straight above the hero (the turns seen against
			# the ground, not from the turning aim camera)
			var tc: Camera3D = get_node_or_null("TopCam")
			if tc == null:
				tc = Camera3D.new()
				tc.name = "TopCam"
				tc.fov = 40.0
				add_child(tc)
			tc.global_transform = Transform3D(Basis.from_euler(Vector3(-PI / 2.0 + 0.35, 0.0, 0.0)), h.global_position + Vector3(0, 3.4, 1.2))
			tc.make_current()
		if step.size() > 4 and (step[4] as Dictionary).has("pitch"):
			s.cam.pitch = float(step[4]["pitch"])
			s.cam.extra_dist = float((step[4] as Dictionary).get("dist", 0.0))
		while t < end:
			if lr != Vector2.ZERO:
				h.ctl["look"] = lr / Engine.physics_ticks_per_second   # a steady turn (rad/s)
			await get_tree().physics_frame
		total = end
	for k in _gun:
		var g: Dictionary = _gun[k]
		var n: float = g["n"]
		var sd := func(a: String) -> float: return sqrt(maxf(g[a + "2"] / n - pow(g[a] / n, 2), 0.0)) * 100.0
		print("GUN %-24s chest bob %4.1f cm  gun bob %4.1f cm  gun-vs-chest %4.1f cm  gun yaw vs hips %4.1f deg" % [k, sd.call("c"), sd.call("g"), sd.call("r"), sd.call("y") / 100.0])
	for k in _hands:
		var e: Array = _hands[k]
		print("HANDS %-24s right wrist off gun: mean %4.1f max %4.1f cm   left: mean %4.1f max %4.1f cm" % [k, e[1] / e[0], e[2], e[3] / e[0], e[4]])
	var tot := 0.0
	var tot_raw := 0.0
	for k in _slide:
		print("SLIDE %-24s max planted-foot slide %4.1f cm   (matching output, before IK: %4.1f cm)" % [k, _slide[k], _raw_slide.get(k, -1.0)])
		tot += _slide[k]
		tot_raw += _raw_slide.get(k, 0.0)
	print("SLIDE total %.1f cm (before IK %.1f cm)" % [tot, tot_raw])
	for k in _slide2:
		print("DRIFT %-24s planted balls moved %5.1f cm in all (frame to frame)" % [k, _slide2[k]])
	for k in _lift:
		print("LIFT  %-24s planted balls %5.1f .. %5.1f cm over the ground" % [k, _lift[k][0] * 100.0, _lift[k][1] * 100.0])
	for k in _warp:
		var wa: Array = _warp[k]
		print("WARP %-24s mean %4.1f deg  max %4.1f deg" % [k, wa[1] / wa[0], wa[2]])
	print("searches %d, mean %d us, worst %d us" % [n_search, sum_us / maxi(n_search, 1), worst_us])
	_print_layers()
	for k in _cik:
		var e: Dictionary = _cik[k]
		var line := "CRAWLIK %-22s frames %3d alpha %.2f" % [k, e["n"], e["alpha"] / e["n"]]
		for l in AglsCrawlIK.LIMBS:
			line += " | %s w%.2f ground %4.1f applied %4.1f reach %3.1f" % [l, e[l + "_w"] / e["n"], e[l + "_in"] / e["n"] * 100.0, e[l + "_ap"] / e["n"] * 100.0, e[l + "_re"] / e["n"] * 100.0]
		print(line)
	var fo: Array = AglsRifleLayer.dbg_fk_off
	if fo[0] > 0:
		print("HANDGOALS FK hand vs retarget goal: right %.1f cm, left %.1f cm (mean over %d frames)" % [fo[1] / fo[0] * 100.0, fo[2] / fo[0] * 100.0, fo[0]])
	get_tree().quit()


func _physics_process(delta: float) -> void:
	if h == null:
		return
	t += delta
	var side: Camera3D = get_node_or_null("SideCam")
	if side:
		side.make_current()
		side.global_position = h.global_position + Vector3(2.6, 0.9, 3.0)
		side.look_at(h.global_position + Vector3.UP * 0.62)
	var core: AglsAnimCore = h.model.get("core")
	if core:
		_probe_v2(core)
		return
	var mm: AglsMotionMatching = h.model.mm
	if mm == null:
		return
	mm.debug_explain = OS.get_cmdline_user_args().has("explain")
	if mm.debug_us > 0:
		n_search += 1
		sum_us += mm.debug_us
		worst_us = maxi(worst_us, mm.debug_us)
		mm.debug_us = 0
	if _step != "" and h.rifle:
		var sk: Skeleton3D = h.model.skel
		var uc := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperChest"))
		var hips := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))
		var gun: Transform3D = h.rifle.global_transform
		var vals := {"c": uc.origin.y - h.global_position.y, "g": gun.origin.y - h.global_position.y,
			"r": (uc.affine_inverse() * gun.origin).y,
			"y": rad_to_deg(angle_difference(hips.basis.get_euler().y, gun.basis.get_euler().y)) * 100.0}
		var g: Dictionary = _gun.get(_step, {"n": 0.0, "c": 0.0, "c2": 0.0, "g": 0.0, "g2": 0.0, "r": 0.0, "r2": 0.0, "y": 0.0, "y2": 0.0})
		g["n"] += 1.0
		for k in vals:
			g[k] += vals[k]
			g[k + "2"] += vals[k] * vals[k]
		_gun[_step] = g
	if _step.begins_with("aimed") and h.rifle and int(t * 30) % 10 == 0:
		var ap: Vector3 = s.cam.aim_point
		var la = h.model.skel.get_node_or_null("RifleGrip")
		print("AIM %s t=%.2f barrel-vs-aim %.1f deg  aim_w %.2f grip.aiming %.2f  aim_point %s" % [_step, t, rad_to_deg(h.rifle.forward().angle_to(ap - h.rifle.muzzle.global_position)), h.aim_w, la.aiming if la else -1.0, (h.global_transform.affine_inverse() * ap).snapped(Vector3.ONE * 0.1)])
	if t >= _trace.x and t <= _trace.y:
		print("   %5.2f %-10s %-34s t=%.2f yaw_off=%4.0f cap=%4.0f vis=%4.0f v=%.2f" % [t, mm.group, mm.clip.trim_prefix("MM_Neutral_"), mm.time,
			rad_to_deg(mm.yaw_offset), rad_to_deg(h.rotation.y), rad_to_deg(h.rotation.y + mm.yaw_offset), Vector2(h.velocity.x, h.velocity.z).length()])
	var key := mm.group + " " + mm.clip
	if key != last:
		last = key
		var v := Vector2(h.velocity.x, h.velocity.z).length()
		print("%5.2f %-11s %-44s t=%.2f cost=%.2f v=%.2f yaw_off=%.0f" % [t, mm.group, mm.clip.trim_prefix("MM_Neutral_"), mm.time, mm.debug_cost, v, rad_to_deg(mm.yaw_offset)])



func _probe_v2(core: AglsAnimCore) -> void:
	core.matcher.debug_explain = t >= _trace.x and t <= _trace.y
	if core.last.is_empty():
		return
	if h.model.anim_name == AglsMan.V2:
		n_search += 1
		sum_us += core.search_us
		worst_us = maxi(worst_us, core.search_us)
	var r: Dictionary = core.last
	var v := Vector2(h.velocity.x, h.velocity.z).length()
	var p: Dictionary = core.pred
	var flags := ""
	for k in [["is_starting", "S"], ["is_stopping", "T"], ["is_pivoting", "P"], ["is_pivoting_small_delta", "p"], ["should_spin", "N"], ["should_turn_in_place", "I"], ["is_circling", "C"]]:
		flags += k[1] if p.get(k[0], false) else "."
	if t >= _trace.x and t <= _trace.y:
		print("   %5.2f %-42s t=%.2f r=%.2f cost=%.2f v=%.2f %s turn=%4.0f ffd=%4.0f blends=%d off=%.0f err=%.0f warp10=%.0f wa=%.2f cv=%.2f dbs=%s" % [t, String(r["clip"]).trim_prefix("MM_"), float(r["time"]), float(r["rate"]), float(r["cost"]), v, flags, float(p["turn_angle"]), float(p["future_facing_delta"]), core.stack.players.size(), rad_to_deg(h.model.rotation.y), rad_to_deg(core.offset.last_err), rad_to_deg(h.model.warp.target if h.model.warp else 0.0) * 10.0, h.model.warp.angle if h.model.warp else 0.0, core.stack.root_velocity.length(), str(core.dbs).replace("PSD_Dense_Stand_", "")])
	if not core.montage.is_empty() and String(core.montage["clip"]) != _last_mont:
		print("%5.2f MONTAGE %s rate=%.2f end=%.2f cap=%.0f" % [t, core.montage["clip"], core.montage["rate"], core.montage["end"], rad_to_deg(h.rotation.y)])
	_last_mont = String(core.montage["clip"]) if not core.montage.is_empty() else ""
	var key := String(r["db"]) + " " + String(r["clip"])
	var st := "st%d ms%d%s cap%.2f" % [core.stance, core.movement_state, " TR" if core.stance_transition else "", h._half]
	if st.left(8) != _last_st.left(8):
		print("%5.2f STATE %s  dbs=%s" % [t, st, str(core.dbs)])
	_last_st = st
	if key != last and r["jump"]:
		last = key
		print("%5.2f %-34s %-40s t=%.2f cost=%.2f v=%.2f %s n=%d %dus off=%.0f %s" % [t, String(r["db"]).trim_prefix("PSD_Dense_Stand_"), String(r["clip"]).trim_prefix("MM_"), float(r["time"]), float(r["cost"]), v, flags, core.matcher.searched, core.search_us, rad_to_deg(h.model.rotation.y), st])


## Planted-foot slide from the final pose (read in skeleton_updated: after
## the modifiers; outside it Godot has restored the pre-modifier pose).
func _measure_slide() -> void:
	# planted-foot slide: a foot the clip says is in contact should not move
	var pl = h.model.get("_plant")
	if pl:
		var sk: Skeleton3D = h.model.skel
		for i in 2:
			# the ball (toes bone): AGLS's lock type is PivotAroundBall, so the
			# ankle swings about a fixed ball by design
			var f := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftToes", "RightToes"][i])).origin
			if h.state == "MOVE" and pl.active and float(pl.contact_curve[i]) > 0.5 and pl.get("foot_speed") != null and float(pl.foot_speed[i]) < 30.0:
				var q := PhysicsRayQueryParameters3D.create(f + Vector3.UP, f + Vector3.DOWN * 2.0, Combat.LAYER_WORLD)
				var hit := h.get_world_3d().direct_space_state.intersect_ray(q)
				if not hit.is_empty():
					var up: float = f.y - (hit["position"] as Vector3).y
					var lm: Array = _lift.get(_step, [INF, -INF])
					_lift[_step] = [minf(lm[0], up), maxf(lm[1], up)]
			# ta=<s> tb=<s>: each drawn planted/swinging ball in that window
			if t > float(_arg_or("ta", "1e9")) and t < float(_arg_or("tb", "0")):
				var hc: AglsAnimCore = h.model.get("core")
				var kk: String = ["ball_l", "ball_r"][i]
				var rawp: Vector3 = h.model.global_transform * Vector3(hc.history.pose["pos"].get(kk, Vector3.ZERO)) if hc.history.pose.has("pos") else Vector3.ZERO
				print("TT %.3f foot %d ball (%.3f %.3f %.3f) raw (%.3f %.3f %.3f) contact %.2f speed %.0f lock %s v %.2f idt %.4f" % [t, i, f.x, f.y, f.z, rawp.x, rawp.y, rawp.z, pl.contact_curve[i], pl.foot_speed[i] if pl.get("foot_speed") != null else -1.0, pl._lock[i], Vector2(h.velocity.x, h.velocity.z).length(), h.model.inertia.last_dt])
			if float(pl.contact_curve[i]) > 0.5 and _prev_ball[i] != Vector3.INF:
				var dd := Vector2(f.x - _prev_ball[i].x, f.z - _prev_ball[i].z).length() * 100.0
				_slide2[_step] = float(_slide2.get(_step, 0.0)) + dd
				if dd > 0.4 and OS.get_cmdline_user_args().has("driftlog"):
					var c3: AglsAnimCore = h.model.get("core")
					var ank := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftFoot", "RightFoot"][i])).origin
					var tg: Vector3 = (pl.targets[i] as Node3D).global_position
					var hipb := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftUpperLeg", "RightUpperLeg"][i])).origin
					var kneb := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftLowerLeg", "RightLowerLeg"][i])).origin
					var reach := hipb.distance_to(kneb) + kneb.distance_to(ank)
					print("   DRIFT+ %.2f foot %d %.2f cm clip %s face %.1f lock %s fade %.2f ik_off %.1f cm hip->tgt %.1f / leg %.1f cm  pel %s post %.3f crawlik %s/%.2f" % [t, i, dd, c3.stack.top_clip() if c3 else "", rad_to_deg(h._face_yaw), pl._lock[i], h._fade_ground.weight, ank.distance_to(tg) * 100.0, hipb.distance_to(tg) * 100.0, reach * 100.0, (pl.debug.get("pelvis", Vector3.ZERO) as Vector3).snappedf(0.001), h._post_inertia.debug_offset, h.model.crawl_ik.active, h.model.crawl_ik.alpha])
			_prev_ball[i] = f if float(pl.contact_curve[i]) > 0.5 else Vector3.INF
			if float(pl.contact_curve[i]) > 0.5:
				if _plant_at[i] == Vector3.INF:
					_plant_at[i] = f
				var d := Vector2(f.x - _plant_at[i].x, f.z - _plant_at[i].z).length() * 100.0
				if d > float(_arg_or("slidemin", "20")) and d > _slide.get(_step, 0.0) and OS.get_cmdline_user_args().has("slidelog"):
					var c2: AglsAnimCore = h.model.get("core")
					var tb := sk.find_bone(["LeftToes", "RightToes"][i])
					var ballw := sk.global_transform * sk.get_bone_global_pose(tb).origin
					print("   SLIDE+ %.2f foot %d %.1f cm clip %s v=%.2f lock %s ball_lock %s final_ball %s model_pos %s roty %.1f hero %s" % [t, i, d, c2.stack.top_clip() if c2 else "", Vector2(h.velocity.x, h.velocity.z).length(), pl._lock[i], (pl._ball_lock[i] as Vector3).snappedf(0.01), ballw.snappedf(0.01), h.model.position.snappedf(0.01), rad_to_deg(h.model.rotation.y), h.global_position.snappedf(0.01)])
				_slide[_step] = maxf(_slide.get(_step, 0.0), d)
			else:
				_plant_at[i] = Vector3.INF
	var core: AglsAnimCore = h.model.get("core")
	if pl and core and h.model.anim_name == AglsMan.V2:
		var ps: Dictionary = core.history.pose.get("pos", {})
		for i in 2:
			var key: String = ["ball_l", "ball_r"][i] if ps.has("ball_l") else ["foot_l", "foot_r"][i]
			if not ps.has(key):
				continue
			var f: Vector3 = h.model.global_transform * Vector3(ps[key])
			if float(pl.contact_curve[i]) > 0.5:
				if _raw_at[i] == Vector3.INF:
					_raw_at[i] = f
				_raw_slide[_step] = maxf(_raw_slide.get(_step, 0.0), Vector2(f.x - _raw_at[i].x, f.z - _raw_at[i].z).length() * 100.0)
			else:
				_raw_at[i] = Vector3.INF


## Where the wrists are against the gun, from the final pose: the right
## should sit at the socket (rifle = hand * socket), the left at the grip
## (left = right * left_grip). Keeps the frame's last reading.
func _on_pose() -> void:
	if _step == "" or h == null:
		return
	_measure_slide()
	if h.rifle == null:
		return
	var sk: Skeleton3D = h.model.skel
	var grip = sk.get_node_or_null("RifleGrip")
	if grip == null or not grip.active:
		return
	var rh := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))
	var lh := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("LeftHand"))
	var gun: Transform3D = h.rifle.global_transform
	var want_r: Transform3D = gun * (grip.source.socket as Transform3D).affine_inverse()
	var want_l: Transform3D = want_r * (grip.left_grip() as Transform3D)
	_last_hands = Vector2(rh.origin.distance_to(want_r.origin), lh.origin.distance_to(want_l.origin) * grip.left_ik_weight()) * 100.0


func _process(_d: float) -> void:
	if _step == "" or h == null:
		return
	var wp = h.model.get("warp")
	if wp:
		var wa: Array = _warp.get(_step, [0.0, 0.0, 0.0])
		var deg := absf(rad_to_deg(wp.angle))
		wa[0] += 1.0
		wa[1] += deg
		wa[2] = maxf(wa[2], deg)
		_warp[_step] = wa
	var e: Array = _hands.get(_step, [0.0, 0.0, 0.0, 0.0, 0.0])
	e[0] += 1.0
	e[1] += _last_hands.x
	e[2] = maxf(e[2], _last_hands.x)
	e[3] += _last_hands.y
	e[4] = maxf(e[4], _last_hands.y)
	_hands[_step] = e


# --- per-layer audit (user arg "layers") -----------------------------------
# Each modifier's change to the pose it was given: summed bone rotation
# change per frame (deg), and its largest single-bone change, per script step.
var _lay_prev := []
var _lay_frame := -1
var _post := {}
var _lay := {}      # step -> {modifier: [frames, sum_total, max_bone_deg, bone]}
var _lay_order := []

func _hook_layers(sk: Skeleton3D) -> void:
	for c in sk.get_children():
		if c is SkeletonModifier3D:
			var sc: Script = c.get_script()
			var nm := "%s(%s)" % [c.name, sc.resource_path.get_file().get_basename() if sc else ""]
			_lay_order.append(nm)
			(c as SkeletonModifier3D).modification_processed.connect(_on_layer.bind(sk, nm, c))

## user arg drawn: one line per drawn frame (its pass with time elapsed;
## clips scrubbed in physics ticks make passes that are never seen)
var _drawn := {}
func _on_drawn_pass() -> void:
	if h.model.inertia.last_dt <= 1e-6:   # a physics tick's pass, before process_frame
		return
	var sk: Skeleton3D = h.model.skel
	var g := sk.global_transform
	for b in ["Hips", "LeftToes", "RightToes", "Head", "LeftHand", "RightHand"]:
		_drawn[b] = (g * sk.get_bone_global_pose(sk.find_bone(b)).origin).snappedf(0.001)
	_drawn["rifle"] = h.rifle.global_position.snappedf(0.001)
	_drawn["body"] = h.global_position.snappedf(0.001)

func _on_frame() -> void:
	if not _drawn.is_empty():
		var l := "DR %d|%s|%s" % [Engine.get_process_frames(), h.state, _step]
		for b in _drawn:
			l += "|%s %s" % [b, _drawn[b]]
		print(l)


func _on_layer(sk: Skeleton3D, nm: String, m: SkeletonModifier3D) -> void:
	# with `layers`: hips, toes and head after every modifier in the ta..tb window
	if t > float(_arg_or("ta", "1e9")) and t < float(_arg_or("tb", "0")):
		var q := sk.global_transform
		var o := {}
		for b in ["Hips", "LeftToes", "RightToes", "Head"]:
			o[b] = (q * AglsPoseHistory.global_pose(sk, sk.find_bone(b)).origin).snappedf(0.001)
		print("LL %.3f %-34s hips %s Lt %s Rt %s head %s" % [t, nm, o["Hips"], o["LeftToes"], o["RightToes"], o["Head"]])
	var cur := []
	for i in sk.get_bone_count():
		cur.append(sk.get_bone_pose_rotation(i))
	# only against an earlier modifier of the same skeleton update
	var fr := Engine.get_process_frames()
	var same := fr == _lay_frame
	_lay_frame = fr
	if same and _lay_prev.size() == cur.size() and m.active:
		var tot := 0.0
		var mx := 0.0
		var mb := ""
		for i in cur.size():
			var d := rad_to_deg((_lay_prev[i] as Quaternion).angle_to(cur[i]))
			tot += d
			if d > mx:
				mx = d
				mb = sk.get_bone_name(i)
		if not _lay.has(_step):
			_lay[_step] = {}
		var e: Array = _lay[_step].get(nm, [0, 0.0, 0.0, ""])
		e[0] += 1
		e[1] += tot
		if mx > e[2]:
			e[2] = mx
			e[3] = mb
		_lay[_step][nm] = e
	_lay_prev = cur
	if OS.get_cmdline_user_args().has("posture") and _step.begins_with("crawl forward"):
		var hy := AglsPoseHistory.global_pose(sk, sk.find_bone("Hips")).origin
		var fy := AglsPoseHistory.global_pose(sk, sk.find_bone("LeftFoot")).origin
		var hd := AglsPoseHistory.global_pose(sk, sk.find_bone("Head")).origin
		var e: Array = _post.get(nm, [0, 0.0, 0.0])
		e[0] += 1
		e[1] += fy.y - hy.y
		e[2] += hd.y - hy.y
		_post[nm] = e

func _print_layers() -> void:
	if _lay.is_empty():
		return
	var all := {}
	for st in _lay:
		for nm in _lay[st]:
			var e: Array = _lay[st][nm]
			var a: Array = all.get(nm, [0, 0.0, 0.0, "", ""])
			a[0] += e[0]
			a[1] += e[1]
			if e[2] > a[2]:
				a[2] = e[2]
				a[3] = e[3]
				a[4] = st
			all[nm] = a
	for nm in _lay_order:
		if _post.has(nm):
			var e: Array = _post[nm]
			print("POSTURE %-50s foot-hips %5.1f cm  head-hips %5.1f cm" % [nm, e[1] / e[0] * 100.0, e[2] / e[0] * 100.0])
	print("LAYERS (each modifier's change to its input pose)")
	for nm in _lay_order:
		if all.has(nm):
			var a: Array = all[nm]
			print("  %-52s mean %6.1f deg/frame (all bones)  max %5.1f deg on %s during '%s'" % [nm, a[1] / a[0], a[2], a[3], a[4]])


# --- crawl IK audit (user arg "crawlik") ------------------------------------
# Per step and limb: the rig's weight, the ground offset it finds on its
# input pose (|NewOffset|: the ground under the limb against the root's
# plane, cm), the sprung offset it applies (|off| x weight), and how far the
# Full Body IK left the bone from its goal (cm).
var _cik := {}

func _on_crawl_ik() -> void:
	var c: AglsCrawlIK = h.model.crawl_ik
	if c.alpha < 0.5 or c.debug.is_empty():
		return
	var e: Dictionary = _cik.get(_step, {"n": 0, "alpha": 0.0})
	e["n"] += 1
	e["alpha"] += c.alpha
	for k in AglsCrawlIK.LIMBS:
		var d: Array = c.debug[k]
		e[k + "_w"] = e.get(k + "_w", 0.0) + float(d[2])
		e[k + "_in"] = e.get(k + "_in", 0.0) + absf(float(d[0]))
		e[k + "_ap"] = e.get(k + "_ap", 0.0) + absf(float(d[1])) * float(d[2])
		e[k + "_re"] = e.get(k + "_re", 0.0) + (float(d[3]) if d.size() > 3 else 0.0)
	_cik[_step] = e
	if OS.get_cmdline_user_args().has("crawlik_root") and Engine.get_process_frames() % 5 == 0:
		var o := h.model.skel.global_position
		var hit := c.trace.line(o + Vector3.UP, o + Vector3.DOWN)
		print("CRAWLROOT %-22s root above ground %.1f cm  capsule-bottom above ground %.1f cm  fl %.1f fr %.1f" % [_step,
			(o.y - (hit["impact"] as Vector3).y) * 100.0, (h.global_position.y - (hit["impact"] as Vector3).y) * 100.0, c.debug["foot_l"][0] * 100.0, c.debug["foot_r"][0] * 100.0])


func _arg_or(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d

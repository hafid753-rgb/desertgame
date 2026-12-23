extends Node3D
## Animation transition audit (headless):
##   godot --headless --path . --fixed-fps 30 res://tools/anim_audit.tscn
## Runs the hero through every move on a course of boxes and records the key
## bones after each skeleton update. A pop is a spike in the second
## difference (|p[t] - 2 p[t-1] + p[t-2]|): smooth motion keeps it small, a
## snap between poses makes it jump. Measured in the body's frame (pose pops)
## and in the world (hands, feet and rifle: teleports, slides). Prints the
## worst frames per segment and a summary line per segment.

const BONES := ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot", "LeftLowerArm", "RightLowerArm"]      # (the elbows since 2026-12-23: they flipped unseen)
var hero: ShooterHero
var cam: ShooterCamera
var seg := ""
var hist := {}          # key -> [p2, p1]
var worst := {}         # seg -> Array of [value, key, frame, label]
var seg_max := {}       # seg -> {key: max}
var frame := 0
var pending := {}       # the latest skeleton update this frame (the one drawn)
## Contact quality (the IK correction layer's job), per segment:
##   slide  : the most a foot moved over the ground during one stance (a
##            contact of 4+ frames: a planted foot should not travel)
##   pen    : how deep a sole went under the ground
##   gap    : hanging, how far a hand was from the ledge top (above or below)
##   wall   : frames with a hand or foot inside a wall
var contact := {}       # seg -> {slide, pen, gap, wall}
var _foot_prev := {}    # foot -> [pos, in_contact]
const ANKLE := 0.085    # ankle above the sole (the man's bind pose)


func _box(pos: Vector3, size: Vector3) -> void:
	var b := StaticBody3D.new()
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


func _press(key: String) -> void:
	hero.ctl[key] = true
	await _frames(2)
	hero.ctl[key] = false
	await _frames(1)


func _until(cond: Callable, max_frames := 300) -> void:
	for i in max_frames:
		if cond.call():
			return
		await get_tree().physics_frame


func _segment(name: String) -> void:
	seg = name
	contact[seg] = {"slide": 0.0, "pen": 0.0, "gap": 0.0, "wall": 0}
	_foot_prev.clear()
	hist.clear()
	worst[seg] = []
	seg_max[seg] = {}


func _place(p: Vector3, yaw: float) -> void:
	seg = ""                 # a teleport is not a transition: off until the next segment
	hero.climbing.let_go()
	hero.climbing.no_grab_until = 0
	hero.state = "MOVE"
	hero.velocity = Vector3.ZERO
	hero.global_position = p
	hero.rotation.y = yaw
	hero._face_yaw = yaw
	cam.yaw = yaw
	hero.ctl["move"] = Vector2.ZERO
	hero.ctl["aim"] = false
	hist.clear()
	await _frames(30)


## Godot exposes the MODIFIED pose (inertia, IK, layers) only during
## skeleton_updated: afterwards the bones read back as the raw clip. The
## signal can also fire twice a frame (a physics-time update without the
## modifiers, then the real one), so the pose is read inside the signal, the
## frame's last reading kept, and committed once per frame.
func _record() -> void:
	if seg == "" or hero == null:
		return
	var sk := hero.model.skel
	var inv := hero.global_transform.affine_inverse()
	var vals := {}
	for b in BONES:
		vals[b] = sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin
	pending = {"inv": inv, "vals": vals, "rifle": hero.rifle.global_position,
		"label": "%s/%s/%s" % [hero.state, hero.climbing.state, hero.model.anim_name.get_file()]}


## Last node to process each frame; the commit is deferred past the
## skeleton's own deferred update (headless has no frame_pre_draw).
func _process(_d: float) -> void:
	if seg != "" and hero and DisplayServer.get_name() == "headless":
		call_deferred("_commit")


func _commit() -> void:
	if seg == "" or pending.is_empty():
		return
	var pd := pending
	frame += 1
	var inv: Transform3D = pd["inv"]
	var label: String = pd["label"]
	for b in BONES:
		var w: Vector3 = pd["vals"][b]
		_sample(b + "@body", inv * w, label)
		if b.ends_with("Hand") or b.ends_with("Foot"):
			_sample(b + "@world", w, label)
	_sample("Rifle@world", pd["rifle"], label)
	_contact(pd, label)
	if OS.get_cmdline_user_args().has("rifle") and seg.begins_with("hang > jump"):
		print("R f%d %s rifle %s hero %s handsact %s" % [frame, label, (pd["rifle"] as Vector3).snapped(Vector3.ONE * 0.01), hero.global_position.snapped(Vector3.ONE * 0.01), hero.hands.active])
	if OS.get_cmdline_user_args().has("verbose=" + seg.get_slice(" ", 0)):
		var rf: Vector3 = inv * (pd["vals"]["RightFoot"] as Vector3)
		var rh: Vector3 = inv * (pd["vals"]["LeftHand"] as Vector3)
		var pl = hero.model._plant
		if pl and pl.targets.size() == 2:
			var tl: Vector3 = inv * (pl.targets[0] as Node3D).global_position
			print("   ap %s @%.2f blend? %s | stride %.2f dir %s vel %s | plant act %s lock %s h_l %.2f off_l %.2f raise %.2f pelvis %.2f tgtL %s over %s fade %.2f" % [hero.model.anim.current_animation, hero.model.anim.current_animation_position, hero.model.anim.get_playing_speed(), pl.stride, pl.stride_dir.snapped(Vector3.ONE * 0.01), Vector2(hero.velocity.x, hero.velocity.z).snapped(Vector2.ONE * 0.01), pl.active, pl.debug.get("lock_l"), pl.debug.get("h_l", 0.0), pl.debug.get("off_l", 0.0), pl.debug.get("raise", 0.0), pl.debug.get("pelvis", 0.0), tl.snapped(Vector3.ONE * 0.01), pl._over, hero._fade_ground.weight])
		print("V f%d %s rf %s rh %s inert %.3f t %.3f model %s yaw %.0f" % [frame, label, rf.snapped(Vector3.ONE * 0.01), rh.snapped(Vector3.ONE * 0.01),
			hero.model.inertia.debug_offset, float(hero._roll.get("t", -1.0)) if hero.state == "ROLL" else -1.0,
			hero.model.position.snapped(Vector3.ONE * 0.01), rad_to_deg(hero.model.rotation.y)])


func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = [hero.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q)


func _inside(p: Vector3, r: float) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var sp := SphereShape3D.new()
	sp.radius = r
	q.shape = sp
	q.transform = Transform3D(Basis.IDENTITY, p)
	q.exclude = [hero.get_rid()]
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _contact(pd: Dictionary, label: String) -> void:
	if not contact.has(seg):
		return
	var c: Dictionary = contact[seg]
	var hanging := label.begins_with("CLIMB/HANG")
	for f in ["LeftFoot", "RightFoot"]:
		var p: Vector3 = pd["vals"][f]
		# from just above the ankle: a ray from higher catches a ledge top the
		# foot is merely beside (a foot braced on a wall under its edge)
		var hit := _ray(p + Vector3.UP * 0.06, p + Vector3.DOWN * 0.4)
		if _inside(p, 0.02):
			c["wall"] += 1
			if OS.get_cmdline_user_args().has("walldbg"):
				print("WALL f%d %s %s %s" % [frame, label, f, p.snapped(Vector3.ONE * 0.01)])
		var touching := false
		if not hit.is_empty():
			var sole: float = p.y - ANKLE - (hit["position"] as Vector3).y
			if not hanging:
				c["pen"] = maxf(c["pen"], -sole)
				if -sole > 0.03 and OS.get_cmdline_user_args().has("pendbg=" + seg.get_slice(" ", 0)):
					print("PEN f%d %s %s %.1f cm under %s (hit %s)" % [frame, label, f, -sole * 100.0, p.snapped(Vector3.ONE * 0.01), (hit["position"] as Vector3).snapped(Vector3.ONE * 0.01)])
			touching = sole < 0.012
		# a stance: consecutive frames in contact; its travel is the slide
		var pv: Array = _foot_prev.get(f, [])
		if touching:
			if pv.is_empty() or not pv[1]:
				pv = [p, true, 0]
			pv[2] = int(pv[2]) + 1
			if OS.get_cmdline_user_args().has("slidedbg=" + seg.get_slice(" ", 0)):
				print("SL f%d %s %s n%d hero %s vel %s" % [frame, f, p.snapped(Vector3.ONE * 0.01), int(pv[2]), hero.global_position.snapped(Vector3.ONE * 0.01), hero.velocity.snapped(Vector3.ONE * 0.01)])
			if int(pv[2]) >= 4:
				var start: Vector3 = pv[0]
				c["slide"] = maxf(c["slide"], Vector2(p.x - start.x, p.z - start.z).length())
			_foot_prev[f] = pv
		else:
			_foot_prev[f] = [p, false, 0]
	for h in ["LeftHand", "RightHand"]:
		var p: Vector3 = pd["vals"][h]
		if _inside(p, 0.02):
			c["wall"] += 1
			if OS.get_cmdline_user_args().has("walldbg"):
				print("WALL f%d %s %s %s" % [frame, label, h, p.snapped(Vector3.ONE * 0.01)])
		if hanging:
			# the ledge edge in front of the hand: the wall face (a level ray
			# along the body's forward), then the top just past it
			var fwd := -hero.global_basis.z
			var face := _ray(p - fwd * 0.4, p + fwd * 0.8)
			if not face.is_empty():
				var fp: Vector3 = face["position"]
				var top := _ray(Vector3(fp.x, p.y + 0.4, fp.z) + fwd * 0.04, Vector3(fp.x, p.y - 0.4, fp.z) + fwd * 0.04)
				if not top.is_empty():
					var horiz := Vector2(p.x - fp.x, p.z - fp.z).dot(Vector2(fwd.x, fwd.z))
					var g := Vector2(minf(horiz, 0.0), p.y - (top["position"] as Vector3).y).length()
					if OS.get_cmdline_user_args().has("gapdbg"):
						print("GAP ", h, " horiz %.3f dy %.3f hand %s face %s hero %s fwd %s modelpos %s att %s" % [horiz, p.y - (top["position"] as Vector3).y, p.snapped(Vector3.ONE*0.01), fp.snapped(Vector3.ONE*0.01), hero.global_position.snapped(Vector3.ONE*0.01), fwd.snapped(Vector3.ONE*0.01), hero.model.position.snapped(Vector3.ONE*0.01), (hero.model.hand_r.global_position if h == "RightHand" else hero.model.hand_l.global_position).snapped(Vector3.ONE*0.01)])
					c["gap"] = maxf(c["gap"], g)


func _sample(key: String, p: Vector3, label: String) -> void:
	var h: Array = hist.get(key, [])
	if h.size() == 2:
		var acc := (p - 2.0 * (h[1] as Vector3) + (h[0] as Vector3)).length()
		var m: Dictionary = seg_max[seg]
		m[key] = maxf(float(m.get(key, 0.0)), acc)
		(worst[seg] as Array).append([acc, key, frame, label])
		h = [h[1], p]
	else:
		h.append(p)
	hist[key] = h


func _report() -> void:
	print("\n=== per segment: max second difference, cm (body pose | world hands/feet | rifle) ===")
	var total := 0.0
	for s in seg_max:
		var m: Dictionary = seg_max[s]
		var body := 0.0
		var world := 0.0
		for k in m:
			if str(k).ends_with("@body"):
				body = maxf(body, m[k])
			elif str(k).begins_with("Rifle"):
				pass
			else:
				world = maxf(world, m[k])
		print("%-26s body %6.1f   world %6.1f   rifle %6.1f" % [s, body * 100.0, world * 100.0, float(m.get("Rifle@world", 0.0)) * 100.0])
		total += body
	print("\n=== worst frames ===")
	for s in worst:
		var arr: Array = worst[s]
		arr.sort_custom(func(a, b): return a[0] > b[0])
		var shown := 0
		var seen := {}
		for e in arr:
			if shown >= 3:
				break
			if seen.has(e[2]):
				continue
			seen[e[2]] = true
			print("%-26s %6.1f cm  %-16s f%d  %s" % [s, e[0] * 100.0, e[1], e[2], e[3]])
			shown += 1
	print("\n=== contact: foot slide over a stance (cm), sole under ground (cm), hand-ledge gap hanging (cm), limbs in walls (frames) ===")
	var cs := {"slide": 0.0, "pen": 0.0, "gap": 0.0, "wall": 0}
	for s2 in contact:
		var c: Dictionary = contact[s2]
		print("%-26s slide %5.1f   pen %5.1f   gap %5.1f   wall %4d" % [s2, c["slide"] * 100.0, c["pen"] * 100.0, c["gap"] * 100.0, c["wall"]])
		cs["slide"] = maxf(cs["slide"], c["slide"]); cs["pen"] = maxf(cs["pen"], c["pen"])
		cs["gap"] = maxf(cs["gap"], c["gap"]); cs["wall"] += c["wall"]
	print("AUDIT contact slide %.1f pen %.1f gap %.1f wall %d" % [cs["slide"] * 100.0, cs["pen"] * 100.0, cs["gap"] * 100.0, cs["wall"]])
	print("AUDIT body-sum %.1f" % (total * 100.0))


func _ready() -> void:
	get_tree().create_timer(400.0).timeout.connect(func(): print("TIMEOUT"); get_tree().quit(1))
	_box(Vector3(0, -0.5, 0), Vector3(120, 1, 120))
	_box(Vector3(0, 1.5, -10.5), Vector3(6, 3, 1))                # 3 m wall
	_box(Vector3(12, 2.1, -10.5), Vector3(4, 4.2, 1))             # 4.2 m wall
	_box(Vector3(12, 2.55, -9.88), Vector3(3, 0.1, 0.24))         # its strip at 2.6 m
	_box(Vector3(-12, 0.5, -10.2), Vector3(3, 1.0, 0.4))          # thin 1 m wall
	_box(Vector3(-20, 0.5, -11), Vector3(3, 1.0, 2.0))            # deep 1 m block
	_box(Vector3(30, 0.6, 0), Vector3(1, 1.2, 4))                 # a cover wall
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	cam = ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	cam.exclude = [hero.get_rid()]
	await _frames(10)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("stages="):           # stages=<first>-<last>: the right arm (legs: with stagelegs) after every modifier
			var span := a.substr(7).split("-")
			for c in hero.model.skel.get_children():
				if c is SkeletonModifier3D:
					(c as SkeletonModifier3D).modification_processed.connect(func():
						if frame < int(span[0]) or frame > int(span[1]) or hero.model.inertia.last_dt < 1e-6:
							return
						var sk: Skeleton3D = hero.model.skel
						var o := []
						for b in (["Hips", "RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftFoot"] if OS.get_cmdline_user_args().has("stagelegs") else ["Hips", "Chest", "RightUpperArm", "RightLowerArm", "RightHand"]):
							o.append((sk.get_bone_global_pose(sk.find_bone(b)).origin * 100.0).snapped(Vector3.ONE * 0.1))
						print("ST f%d t%.2f %s %s" % [frame, float(hero._roll.get("t", -1.0)) if hero.state == "ROLL" else -1.0, c.name if not String(c.name).begins_with("@") else c.get_script().get_global_name(), o]))
		if a.begins_with("off="):
			var cls := a.substr(4)
			for c in hero.model.skel.get_children():
				if c.get_script() and c.get_script().get_global_name() == cls:
					var mod: SkeletonModifier3D = c
					get_tree().physics_frame.connect(func(): mod.active = false)
					get_tree().process_frame.connect(func(): mod.active = false)
	if OS.get_cmdline_user_args().has("nofade"):
		get_tree().physics_frame.connect(func(): hero._ground_w = 1.0)
	if OS.get_cmdline_user_args().has("noik"):
		get_tree().physics_frame.connect(func(): hero._ground_w = -1000.0)
	hero.model.skel.skeleton_updated.connect(_record)
	process_priority = 100000
	if DisplayServer.get_name() != "headless":
		RenderingServer.frame_pre_draw.connect(_commit)    # the pose actually drawn
	seg = ""
	await _run()
	_report()
	get_tree().quit()


func _run() -> void:
	# locomotion baseline: idle, run, stop
	await _place(Vector3(0, 0, 20), 0.0)
	_segment("run (baseline)")
	hero.ctl["move"] = Vector2(0, 1)
	await _frames(90)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(40)
	# aim in / out, fire
	_segment("aim in/out")
	hero.ctl["aim"] = true
	await _frames(40)
	hero.ctl["fire"] = true
	await _frames(20)
	hero.ctl["fire"] = false
	hero.ctl["aim"] = false
	await _frames(40)
	# roll from a run, back to the run
	await _place(Vector3(0, 0, 30), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	await _frames(40)
	_segment("run > roll > run")
	hero.ctl["roll"] = Vector2(0, 1)
	await _frames(2)
	hero.ctl["roll"] = Vector2.ZERO
	await _until(func(): return hero.state == "MOVE", 120)
	await _frames(40)
	hero.ctl["move"] = Vector2.ZERO
	# aimed side roll
	await _place(Vector3(0, 0, 30), 0.0)
	hero.ctl["aim"] = true
	await _frames(30)
	_segment("aim > side roll > aim")
	hero.ctl["roll"] = Vector2(1, 0)
	await _frames(2)
	hero.ctl["roll"] = Vector2.ZERO
	await _until(func(): return hero.state == "MOVE", 120)
	await _frames(30)
	hero.ctl["aim"] = false
	if OS.get_cmdline_user_args().has("rolls_only"):   # user arg: stop after the rolls
		return
	# jump and land
	await _place(Vector3(0, 0, 40), 0.0)
	_segment("jump > land")
	await _press("jump")
	await _frames(70)
	# grab, hang, shimmy, stop, corner, climb up, walk off
	await _place(Vector3(0, 0, -9.3), 0.0)
	_segment("stand > grab > hang")
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(30)
	_segment("hang > shimmy > stop")
	hero.ctl["move"] = Vector2(1, 0)
	await _frames(40)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(30)
	_segment("shimmy > corner > hang")
	hero.ctl["move"] = Vector2(1, 0)
	await _until(func(): return hero.climbing.last.begins_with("CMC_Climb_Corner"), 300)
	await _until(func(): return hero.climbing.state == "HANG", 120)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(20)
	_segment("hang > climb up > stand")
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _until(func(): return hero.state == "MOVE", 200)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(40)
	# drop to the ledge, let go, land
	await _place(Vector3(0, 3.0, -10.25), PI)
	_segment("top > drop to ledge")
	await _press("drop")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(20)
	_segment("hang > let go > land")
	await _press("drop")
	await _frames(60)
	# ledge to ledge
	await _place(Vector3(12, 0, -9.1), 0.0)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG", 150)
	await _frames(20)
	_segment("hang > jump up > hang")
	hero.ctl["move"] = Vector2(0, 1)
	await _press("jump")
	await _until(func(): return hero.climbing.state == "HANG" and hero.global_position.y > 2.0, 150)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(20)
	# traversal
	await _place(Vector3(-20, 0, -8.6), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	_segment("walk > mantle > stand")
	await _frames(10)
	await _press("jump")
	await _until(func(): return hero.state == "MOVE", 200)
	hero.ctl["move"] = Vector2.ZERO
	await _frames(30)
	await _place(Vector3(-12, 0, -8.8), 0.0)
	hero.ctl["move"] = Vector2(0, 1)
	_segment("run > hurdle > run")
	await _frames(10)
	await _press("jump")
	await _until(func(): return hero.state == "MOVE", 200)
	await _frames(30)
	hero.ctl["move"] = Vector2.ZERO
	# cover in / out
	await _place(Vector3(28.6, 0, 0), -PI / 2)
	_segment("cover in > out")
	await _press("cover")
	await _frames(40)
	await _press("cover")
	await _frames(40)
	seg = ""

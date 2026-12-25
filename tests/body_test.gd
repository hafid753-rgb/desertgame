extends Node
## The boy's body, five pillars, each measured on the displayed pose (after
## every modifier, sampled on skeleton_updated):
##  1 SKELETON   the humanoid profile's bones all present; left and right
##               mirror each other (positions, lengths, axes); every bone's
##               +Y points down its chain (one orientation convention); a
##               child's proportions (heads tall, leg and arm ratios)
##  2 LOCOMOTION walk, run, sprint, stop, turn, strafe left/right, walk back:
##               planted feet do not slide; the swinging foot travels the
##               way the body goes (no moonwalk); a stop settles on both feet
##  3 UPPER BODY arms swing against the legs; the gaze turns head, neck and
##               chest together; strafing, the chest keeps to the target
##               while the hips follow the legs
##  4 FEET       soles on the sand and flat, on level ground and on a slope
##  5 WEAPON     through every state the sword is armed in: the grip stays
##               in the right fist, the left hand on the handle when two-
##               handed, the blade never through his own body or the ground
##  6 TIED TO HIM the scarf and the light behind the blade are drawn in the
##               world by themselves: they begin where the picture shows him
## godot --path . --fixed-fps 60 res://tests/body_test.tscn  (needs a display)

var passed := 0
var failed := 0
var body: Node3D
var boy: BoyModel
var _cb := Callable()


func _check(name: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", name, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", name, "  (", detail, ")")


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Combat.LAYER_WORLD
	var fc := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(400, 1, 400)
	fc.shape = fb
	fc.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fc)
	add_child(floor_body)
	body = Node3D.new()
	body.add_to_group("player")
	add_child(body)
	boy = BoyModel.new()
	body.add_child(boy)
	boy.build()
	boy.skel.skeleton_updated.connect(_on_updated)
	await get_tree().physics_frame
	_skeleton_test()
	if "ONLY_SKEL" in OS.get_cmdline_user_args():
		get_tree().quit(1)
		return
	await _locomotion_test()
	if "ONLY_LOCO" in OS.get_cmdline_user_args():
		get_tree().quit(1)
		return
	await _upper_body_test()
	await _feet_test()
	await _weapon_test()
	await _standing_test()
	await _put_down_test()
	await _gets_up_test()
	await _swing_test()
	await _smooth_test()
	await _tied_test()
	await _beaten_test()
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


func _on_updated() -> void:
	if _cb.is_valid():
		_cb.call()


# --- helpers ------------------------------------------------------------------

func _bone(n: String) -> int:
	return boy.skel.find_bone(n)


## World position of a bone as displayed (call from the skeleton_updated hook).
func _gp(n: String) -> Vector3:
	var sk := boy.skel
	return sk.global_transform * sk.get_bone_global_pose(_bone(n)).origin


func _gx(n: String) -> Transform3D:
	var sk := boy.skel
	return sk.global_transform * sk.get_bone_global_pose(_bone(n))


func _rest_g(n: String) -> Transform3D:
	return boy.skel.get_bone_global_rest(_bone(n))


func _settle(frames: int, info: Dictionary) -> void:
	for i in frames:
		boy.animate(1.0 / 60.0, info)
		await get_tree().physics_frame


# --- 1 skeleton ------------------------------------------------------------------

func _skeleton_test() -> void:
	var sk := boy.skel
	var prof := SkeletonProfileHumanoid.new()
	var missing: Array[String] = []
	for i in prof.bone_size:
		if sk.find_bone(prof.get_bone_name(i)) < 0:
			missing.append(prof.get_bone_name(i))
	_check("skeleton: every bone of the humanoid profile is there (%d)" % prof.bone_size, missing.is_empty(), "missing %s" % [missing])
	# mirror symmetry of the rest
	var worst_p := 0.0
	var worst_len := 0.0
	var worst_ax := 0.0
	var worst_ax_n := ""
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i)
		if not n.begins_with("Left"):
			continue
		var rn := "Right" + n.substr(4)
		if sk.find_bone(rn) < 0:
			continue
		var l := _rest_g(n)
		var r := _rest_g(rn)
		worst_p = maxf(worst_p, Vector3(-l.origin.x, l.origin.y, l.origin.z).distance_to(r.origin))
		var ll := sk.get_bone_rest(_bone(n)).origin.length()
		var rl := sk.get_bone_rest(_bone(rn)).origin.length()
		if maxf(ll, rl) > 0.01:
			worst_len = maxf(worst_len, absf(ll - rl) / maxf(ll, rl))
		var m := func(v: Vector3) -> Vector3: return Vector3(-v.x, v.y, v.z)
		var a := maxf((m.call(l.basis.y) as Vector3).angle_to(r.basis.y), 0.0)
		# the mirror of a right-handed frame: x flips sign twice (y, z mirrored)
		a = maxf(a, (m.call(l.basis.z) as Vector3).angle_to(r.basis.z))
		if a > worst_ax:
			worst_ax = a
			worst_ax_n = n
	_check("skeleton: left and right joints mirror (< 5 mm)", worst_p < 0.005, "%.4f m" % worst_p)
	_check("skeleton: left and right bones are the same length (< 2 %)", worst_len < 0.02, "%.2f %%" % (worst_len * 100.0))
	_check("skeleton: left and right bone axes mirror (< 3 deg)", worst_ax < deg_to_rad(3.0), "%.1f deg at %s" % [rad_to_deg(worst_ax), worst_ax_n])
	# One orientation convention, Godot's humanoid profile (the retarget's
	# rest fixer): the torso and head bones are aligned with the body (+Y up,
	# +X to his right, +Z forward); every limb bone's +Y runs down its chain
	# to the profile's tail bone. (The hip-to-spine and neck-to-head lines
	# lean 11-14 deg: the lumbar and cervical curves, not the bones' axes.)
	const TORSO := ["Root", "Hips", "Spine", "Chest", "UpperChest", "Neck", "Head"]
	var t_worst := 0.0
	for n in TORSO:
		if sk.find_bone(n) < 0:
			continue
		var g := _rest_g(n)
		t_worst = maxf(t_worst, maxf(g.basis.y.normalized().angle_to(Vector3.UP), g.basis.x.normalized().angle_to(Vector3.RIGHT)))
	_check("skeleton: torso and head axes square with the body (< 1 deg)", t_worst < deg_to_rad(1.0), "%.2f deg" % rad_to_deg(t_worst))
	var worst := 0.0
	var worst_n := ""
	var bad := []
	var limbs := 0
	for i in prof.bone_size:
		var n := prof.get_bone_name(i)
		if n in TORSO or sk.find_bone(n) < 0:
			continue
		# the profile's tail rule: a named child, or the children's average
		var g := _rest_g(n)
		var d := Vector3.ZERO
		match prof.get_tail_direction(i):
			SkeletonProfile.TAIL_DIRECTION_SPECIFIC_CHILD:
				var tail := prof.get_bone_tail(i)
				if sk.find_bone(tail) >= 0:
					d = _rest_g(tail).origin - g.origin
			SkeletonProfile.TAIL_DIRECTION_AVERAGE_CHILDREN:
				var kids := sk.get_bone_children(sk.find_bone(n))
				for c in kids:
					d += sk.get_bone_global_rest(c).origin - g.origin
		if d.length() < 0.005:
			continue
		limbs += 1
		var a := g.basis.y.normalized().angle_to(d.normalized())
		if a > deg_to_rad(5.0):
			bad.append("%s %.0f" % [n, rad_to_deg(a)])
		if a > worst:
			worst = a
			worst_n = n
	_check("skeleton: every limb bone's +Y runs down its chain (%d bones, < 5 deg; the shins carry the rest pose's slight knee flex)" % limbs, bad.is_empty(), "worst %.2f deg at %s; %s" % [rad_to_deg(worst), worst_n, ", ".join(bad.slice(0, 6))])
	# proportions in the rest pose (feet at y = 0)
	var mesh := _body_mesh()
	var crown := 0.0
	var chin := INF
	if mesh:
		var arr := mesh.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bones = arr[Mesh.ARRAY_BONES]
		var ws = arr[Mesh.ARRAY_WEIGHTS]
		var per: int = bones.size() / vs.size()
		var head_binds := []
		for b in mesh.skin.get_bind_count():
			var bn := mesh.skin.get_bind_name(b)
			if bn in ["Head", "Jaw", "LeftEye", "RightEye"]:
				head_binds.append(b)
		var rest_xf := func(v: Vector3) -> Vector3: return mesh.transform * v
		for vi in vs.size():
			var p: Vector3 = rest_xf.call(vs[vi])
			crown = maxf(crown, p.y)
			var hw := 0.0
			for k in per:
				if int(bones[vi * per + k]) in head_binds:
					hw += float(ws[vi * per + k])
			if hw > 0.9:
				chin = minf(chin, p.y)
	var foot_y := minf(_rest_g("LeftFoot").origin.y, _rest_g("RightFoot").origin.y) - BoyFootPlant.ANKLE_H
	var stature := crown - foot_y
	var heads := stature / maxf(crown - chin, 0.01)
	var hip := (_rest_g("LeftUpperLeg").origin.y + _rest_g("RightUpperLeg").origin.y) * 0.5 - foot_y
	var arm := _rest_g("LeftUpperArm").origin.distance_to(_rest_g("LeftLowerArm").origin) + _rest_g("LeftLowerArm").origin.distance_to(_rest_g("LeftHand").origin)
	var thigh := _rest_g("LeftUpperLeg").origin.distance_to(_rest_g("LeftLowerLeg").origin)
	var shin := _rest_g("LeftLowerLeg").origin.distance_to(_rest_g("LeftFoot").origin)
	print("PROPORTIONS stature %.3f m, head %.3f m (%.2f heads), hip height %.3f (%.2f H), arm %.3f (%.2f H), thigh/shin %.2f" % [stature, crown - chin, heads, hip, hip / stature, arm, arm / stature, thigh / shin])
	# One age, read two ways (CDC 2000 stature-for-age, boys' 50th
	# percentile: 11 y 1.43 m, 12 y 1.49, 13 y 1.56, 14 y 1.64; head count
	# from art anatomy: ~6 heads at 10, ~6.5 at 12-13, 7-7.5 adult): the
	# stature and the head must give the same age (11-14), so the head is
	# neither a toddler's nor an adult's on that body.
	var age_h := 11.0 + (stature - 1.43) / (1.64 - 1.43) * 3.0
	var age_k := 10.0 + (heads - 6.0) / 0.5 * 2.5
	print("AGE from stature %.1f y, from head count %.1f y" % [age_h, age_k])
	_check("skeleton: a boy of 11-14 by his stature (1.43-1.64 m)", stature > 1.43 and stature < 1.64, "%.2f m, ~%.0f y" % [stature, age_h])
	_check("skeleton: his head fits the same age (6.0-7.0 heads, within 2 y)", heads > 6.0 and heads < 7.0 and absf(age_h - age_k) < 2.0, "%.2f heads, ~%.0f y" % [heads, age_k])
	_check("skeleton: hip height ~ half the stature (0.44-0.54)", hip / stature > 0.44 and hip / stature < 0.54, "%.2f" % (hip / stature))
	_check("skeleton: shoulder-to-wrist 0.29-0.37 of stature", arm / stature > 0.29 and arm / stature < 0.37, "%.2f" % (arm / stature))
	_check("skeleton: thigh and shin balanced (0.85-1.25)", thigh / shin > 0.85 and thigh / shin < 1.25, "%.2f" % (thigh / shin))


func _body_mesh() -> MeshInstance3D:
	for mi in boy.skel.find_children("*", "MeshInstance3D", true, false):
		if (mi as MeshInstance3D).skin and mi.name == "MannyQuinn":
			return mi
	return null


# --- 2 locomotion --------------------------------------------------------------

var _lk := {}


## Per foot: slide while locked, swing-foot direction vs the body's travel.
func _track_feet() -> void:
	_lk["n"] = _lk.get("n", 0) + 1
	if _lk["n"] < 20:
		return
	var p := boy._plant
	for i in 2:
		var f := _gp(["LeftFoot", "RightFoot"][i])
		var locked: bool = p._c_lock[i]
		var key := "f%d" % i
		if locked:
			var tg: Vector3 = (boy._foot_l if i == 0 else boy._foot_r).global_position
			_lk["reach"] = maxf(_lk.get("reach", 0.0), f.distance_to(tg))
			if not _lk.has(key + "_at"):
				_lk[key + "_at"] = f
			_lk["slide"] = maxf(_lk.get("slide", 0.0), Vector2(f.x - _lk[key + "_at"].x, f.z - _lk[key + "_at"].z).length())
		else:
			_lk.erase(key + "_at")
			# swing: world velocity of the foot vs the body's velocity
			# a swinging foot overtakes the body along the way he travels (a
			# side-stepping clip played forward swings it diagonally, a
			# moonwalk backward); counted only in true swing (faster than him)
			if _lk.has(key + "_prev"):
				var bv: Vector3 = _lk.get("body_v", Vector3.ZERO)
				var v: Vector3 = (f - _lk[key + "_prev"]) * 60.0
				v.y = 0.0
				if v.length() > bv.length() * 1.2 and bv.length() > 0.3:
					_lk["sw_n"] = _lk.get("sw_n", 0) + 1
					_lk["sw_ang"] = _lk.get("sw_ang", 0.0) + rad_to_deg(v.angle_to(bv))
		_lk[key + "_prev"] = f
	var hl := _gp("LeftFoot")
	var hr := _gp("RightFoot")
	var right := body.global_basis.x
	_lk["cross"] = minf(_lk.get("cross", 9.0), (hl - hr).dot(-right))


## Move at speed along `dir` (body frame: -Z forward, +X right) while facing
## `face` (world yaw, null = face the way he moves) for `secs`.
func _move(speed: float, dir_local: Vector3, secs: float, armed: bool, face_target := false) -> Dictionary:
	_lk = {}
	boy.set_armed(armed)
	boy._plant.reset_contacts()
	_cb = _track_feet
	var dt := 1.0 / 60.0
	for i in int(secs * 60.0):
		var v: Vector3 = (body.global_basis * dir_local).normalized() * speed
		v.y = 0.0
		if not face_target:
			body.rotation.y = Combat.yaw_for(v)
		_lk["body_v"] = v
		body.global_position += v * dt
		boy.animate(dt, {"state": "MOVE", "move": clampf(speed / 7.1, 0.0, 1.0), "vel": v, "look_at": body.global_position + body.global_basis * Vector3(0, 1.3, -5)})
		await get_tree().physics_frame
	_cb = Callable()
	var out := _lk.duplicate()
	out["sw_mean"] = float(out.get("sw_ang", 0.0)) / maxf(float(out.get("sw_n", 0)), 1.0)
	return out


func _locomotion_test() -> void:
	body.rotation.y = 0.0
	await _settle(30, {"state": "MOVE", "move": 0.0})
	for c in [["walk", 1.3, false], ["run", 3.8, false], ["walk, sword drawn", 1.3, true], ["run, sword drawn", 3.8, true]]:
		var r := await _move(c[1], Vector3(0, 0, -1), 2.5, c[2])
		_check("locomotion %s: planted feet hold (< 3 cm)" % c[0], r.get("slide", 0.0) < 0.03, "%.3f m, foot off its target %.3f m" % [r.get("slide", 0.0), r.get("reach", 0.0)])
		_check("locomotion %s: the swinging foot goes his way (< 25 deg)" % c[0], r["sw_mean"] < 25.0, "%.0f deg over %d frames" % [r["sw_mean"], r.get("sw_n", 0)])
	# directional: he faces ahead (the lock target) and moves left / right / back
	for c in [["strafe left", Vector3(-1, 0, 0)], ["strafe right", Vector3(1, 0, 0)], ["walk back", Vector3(0, 0, 1)], ["diagonal fwd-left", Vector3(-1, 0, -1)], ["diagonal back-right", Vector3(1, 0, 1)]]:
		body.rotation.y = 0.0
		await _settle(20, {"state": "MOVE", "move": 0.0})
		var r := await _move(1.3, c[1], 2.5, true, true)
		_check("locomotion %s: planted feet hold (< 3 cm)" % c[0], r.get("slide", 0.0) < 0.03, "%.3f m" % r.get("slide", 0.0))
		_check("locomotion %s: the swinging foot goes his way (< 30 deg)" % c[0], r["sw_mean"] < 30.0, "%.0f deg over %d frames" % [r["sw_mean"], r.get("sw_n", 0)])
	# on guard he steps ahead, circles and changes his mind: one foot is always
	# on the sand, and while it stands it does not slide (what the lock itself
	# does not see: it had let go of a foot that still stood)
	for c in [["ahead", 0.0, 0.0, 1.0, 0.10], ["to his right", 90.0, 90.0, 1.0, 0.18], ["to his left, back", -135.0, -135.0, 1.0, 0.15], ["to his left and ahead by turns", -90.0, -43.0, 0.28, 0.20], ["to his right and ahead by turns", 91.0, 43.0, 0.6, 0.32]]:
		body.rotation.y = 0.0
		boy.set_armed(true)
		await _settle(40, {"state": "MOVE", "move": 0.0, "foe": 2.6})
		var g := {"up": 0.0, "slid": 0.0, "way": 0.0}
		_cb = func() -> void:
			var now := [_gp("LeftFoot"), _gp("RightFoot"), _gp("LeftToes"), _gp("RightToes")]
			var least := minf(now[2].y, now[3].y)
			g["up"] = maxf(g["up"], least - body.global_position.y)
			if g.has("was"):
				var best := INF
				for k in 2:
					if now[k + 2].y < least + 0.01:
						for f in [k, k + 2]:
							best = minf(best, Combat.flat(now[f] - g["was"][f]).length())
				g["slid"] += best
			g["was"] = now
		var dir := Vector3.ZERO
		for i in 300:
			var way := deg_to_rad(c[1] if fposmod(i / 60.0, c[3]) < c[3] * 0.5 else c[2])
			dir = dir.move_toward(Vector3(sin(way), 0, -cos(way)) * 1.35, 8.0 / 60.0)
			body.global_position += dir / 60.0
			g["way"] += dir.length() / 60.0
			boy.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.2, "vel": dir, "foe": 2.6, "look_at": body.global_position + Vector3(0, 1.3, -5)})
			await get_tree().physics_frame
		_cb = Callable()
		_check("on guard, %s: a foot is always on the ground (its toes < 5 cm)" % c[0], g["up"] < 0.05, "%.3f m" % g["up"])
		_check("on guard, %s: the foot he stands on does not slide (< %.0f %% of the way)" % [c[0], c[4] * 100.0], g["slid"] < c[4] * g["way"], "%.2f m of %.2f" % [g["slid"], g["way"]])
	# turning: a 180 while walking
	body.rotation.y = 0.0
	_lk = {}
	_cb = _track_feet
	for i in 90:
		var yaw := PI * clampf(float(i) / 60.0, 0.0, 1.0)
		var v := Vector3(-sin(yaw), 0, -cos(yaw)) * 1.3
		body.rotation.y = yaw
		_lk["body_v"] = v
		body.global_position += v / 60.0
		boy.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.2, "vel": v})
		await get_tree().physics_frame
	_cb = Callable()
	_check("locomotion turn 180 while walking: planted feet hold (< 4 cm)", _lk.get("slide", 0.0) < 0.04, "%.3f m" % _lk.get("slide", 0.0))
	# stopping from a run
	await _move(3.8, Vector3(0, 0, -1), 1.5, false)
	_lk = {}
	_cb = _track_feet
	var sp := 3.8
	for i in 90:
		sp = maxf(0.0, sp - 9.0 / 60.0)
		var v := -body.global_basis.z * sp
		_lk["body_v"] = v
		body.global_position += v / 60.0
		boy.animate(1.0 / 60.0, {"state": "MOVE", "move": sp / 7.1, "vel": v})
		await get_tree().physics_frame
	_cb = Callable()
	var stop_slide: float = _lk.get("slide", 0.0)
	var st := {}
	_cb = func() -> void:
		st["l"] = _gp("LeftFoot")
		st["r"] = _gp("RightFoot")
	await _settle(30, {"state": "MOVE", "move": 0.0})
	_cb = Callable()
	var y0 := body.global_position.y + BoyFootPlant.ANKLE_H
	var width := Vector2(st["l"].x - st["r"].x, st["l"].z - st["r"].z).length()
	_check("locomotion stop from a run: planted feet hold (< 4 cm)", stop_slide < 0.04, "%.3f m" % stop_slide)
	_check("locomotion stop: he ends on both feet (soles within 2 cm)", absf(st["l"].y - y0) < 0.02 and absf(st["r"].y - y0) < 0.02, "%.3f / %.3f m" % [st["l"].y - y0, st["r"].y - y0])
	_check("locomotion stop: a natural stance width (0.10-0.40 m)", width > 0.1 and width < 0.4, "%.2f m" % width)


# --- 3 upper body --------------------------------------------------------------

func _upper_body_test() -> void:
	body.rotation.y = 0.0
	boy.set_armed(false)
	# arm swing against the legs (walk): left hand forward when left foot back
	var hs: Array[float] = []
	var fs: Array[float] = []
	_cb = func() -> void:
		var fwd := -body.global_basis.z
		var hips := _gp("Hips")
		hs.append((_gp("LeftHand") - hips).dot(fwd))
		fs.append((_gp("LeftFoot") - hips).dot(fwd))
	for i in 150:
		var v := -body.global_basis.z * 1.3
		body.global_position += v / 60.0
		boy.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.18, "vel": v})
		await get_tree().physics_frame
	_cb = Callable()
	var corr := _corr(hs, fs)
	_check("upper body: the arms swing against the legs (r < -0.3)", corr < -0.3, "r = %.2f" % corr)
	# gaze 70 deg to the left: head, neck and chest share the turn
	await _settle(30, {"state": "MOVE", "move": 0.0})
	var tw := {}
	var tgt := body.global_position + Vector3(-sin(deg_to_rad(70)), 0, -cos(deg_to_rad(70))) * 4.0 + Vector3(0, 1.2, 0)
	_cb = func() -> void:
		var fwd := -body.global_basis.z
		var yaw_of := func(b: String) -> float:
			var z: Vector3 = -_gx(b).basis.z if false else _gx(b).basis.z
			var f := Vector3(z.x, 0, z.z).normalized()
			return f.signed_angle_to(Vector3(fwd.x, 0, fwd.z).normalized(), Vector3.UP)
		tw["head"] = yaw_of.call("Head")
		tw["chest"] = yaw_of.call("UpperChest")
		tw["hips"] = yaw_of.call("Hips")
	var base := {}
	await _settle(10, {"state": "MOVE", "move": 0.0})
	base = tw.duplicate()
	await _settle(90, {"state": "MOVE", "move": 0.0, "look_at": tgt})
	_cb = Callable()
	var head := rad_to_deg(absf(angle_difference(tw["head"], base["head"])))
	var chest := rad_to_deg(absf(angle_difference(tw["chest"], base["chest"])))
	print("GAZE head %.0f deg, chest %.0f deg" % [head, chest])
	_check("upper body: a 70 deg gaze turns the head most of the way (> 45 deg)", head > 45.0, "%.0f deg" % head)
	_check("upper body: the chest joins a wide gaze (5-35 deg)", chest > 5.0 and chest < 35.0, "%.0f deg" % chest)
	# strafing, sword drawn: the chest keeps to the target, the hips follow
	body.rotation.y = 0.0
	boy.set_armed(true, true)
	await _settle(40, {"state": "MOVE", "move": 0.0, "foe": 3.0})          # (on guard: someone is there)
	var cf := {}
	var chest_yaw := func() -> float:
		var z: Vector3 = _gx("UpperChest").basis.z
		return Vector2(z.x, z.z).angle()
	_cb = func() -> void:
		cf["now"] = chest_yaw.call()
	await _settle(5, {"state": "MOVE", "move": 0.0, "foe": 3.0, "look_at": body.global_position + Vector3(0, 1.3, -5)})
	var c0: float = cf["now"]
	_cb = func() -> void:
		cf["dev"] = maxf(cf.get("dev", 0.0), rad_to_deg(absf(angle_difference(chest_yaw.call(), c0))))
	for i in 150:
		var v := Vector3(-1.3, 0, 0)
		body.global_position += v / 60.0
		boy.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.18, "vel": v, "foe": 3.0, "look_at": body.global_position + Vector3(0, 1.3, -5)})
		await get_tree().physics_frame
	_cb = Callable()
	_check("upper body: strafing, the chest stays square to the target (< 30 deg)", cf.get("dev", 99.0) < 30.0, "%.0f deg" % cf.get("dev", 99.0))


func _corr(a: Array[float], b: Array[float]) -> float:
	var n := mini(a.size(), b.size())
	if n < 3:
		return 0.0
	var ma := 0.0
	var mb := 0.0
	for i in n:
		ma += a[i]
		mb += b[i]
	ma /= n
	mb /= n
	var sab := 0.0
	var saa := 0.0
	var sbb := 0.0
	for i in n:
		sab += (a[i] - ma) * (b[i] - mb)
		saa += (a[i] - ma) ** 2
		sbb += (b[i] - mb) ** 2
	return sab / sqrt(maxf(saa * sbb, 1e-12))


# --- 4 feet ----------------------------------------------------------------------

func _sole_pitch(i: int) -> float:
	var sk := boy.skel
	var skq := sk.global_basis.get_rotation_quaternion()
	var b := _bone(["LeftFoot", "RightFoot"][i])
	var s: Quaternion = skq * sk.get_bone_global_pose(b).basis.get_rotation_quaternion() * boy.foot_keep._bind[i]
	return rad_to_deg(asin(clampf((s * Vector3(0, 0, 1)).y, -1.0, 1.0)))


func _feet_test() -> void:
	boy.set_armed(false)
	# another body can be drawn over these bones (the film's boy), with its soles
	# level where the skeleton rests: laid by the bind of this mesh he stood on the
	# balls of his feet, 31 deg toe-down
	boy.foot_keep.level_at_rest = true
	var tip := [0.0, 0]
	_cb = func() -> void:
		for n: String in ["LeftFoot", "RightFoot", "LeftToes", "RightToes"]:
			var fwd := boy.skel.global_basis * (boy.skel.get_bone_global_pose(_bone(n)).basis * _rest_g(n).basis.inverse() * Vector3(0, 0, 1))
			tip[0] = maxf(tip[0], rad_to_deg(asin(clampf(absf(fwd.normalized().y), 0.0, 1.0))))
			tip[1] += 1
	await _settle(40, {"state": "MOVE", "move": 0.0})
	tip[0] = 0.0
	await _settle(60, {"state": "MOVE", "move": 0.0})
	_cb = Callable()
	_check("feet: a body whose soles are level at rest stands on flat feet (< 2 deg)", tip[0] < 2.0 and tip[1] > 100, "%.1f deg" % tip[0])
	boy.foot_keep.level_at_rest = false
	await _settle(30, {"state": "MOVE", "move": 0.0})
	# a 12 deg ramp rising ahead (+Z of the ramp = -Z of the boy), clear of
	# the flat floor: where it dipped under that, the foot behind him stood on
	# the floor and was judged by the ramp
	var ramp := StaticBody3D.new()
	ramp.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(6, 0.2, 12)
	cs.shape = bx
	ramp.add_child(cs)
	add_child(ramp)
	var slope := deg_to_rad(12.0)
	var at := body.global_position + Vector3(30, 3, 0)
	ramp.global_transform = Transform3D(Basis(Vector3.RIGHT, slope), at + Vector3(0, 0, 0) + Vector3(0, -0.1 / cos(slope), 0))
	await get_tree().physics_frame
	body.global_position = at
	body.rotation.y = 0.0
	boy._plant.reset_contacts()
	var m := {}
	_cb = func() -> void:
		var space := boy.skel.get_world_3d().direct_space_state
		for i in 2:
			var f := _gp(["LeftFoot", "RightFoot"][i])
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(f + Vector3.UP, f + Vector3.DOWN, Combat.LAYER_WORLD))
			var sy: float = (hit["position"] as Vector3).y if not hit.is_empty() else -9.0
			# the ankle stands ANKLE_H above the sole, along the slope's normal
			m["gap%d" % i] = f.y - BoyFootPlant.ANKLE_H / cos(slope) - sy
			m["pitch%d" % i] = _sole_pitch(i)
	await _settle(90, {"state": "MOVE", "move": 0.0})
	_cb = Callable()
	var gap := maxf(absf(m["gap0"]), absf(m["gap1"]))
	var pitch_err := maxf(absf(m["pitch0"] - rad_to_deg(slope)), absf(m["pitch1"] - rad_to_deg(slope)))
	_check("feet on a 12 deg slope: both soles on the sand (+-2.5 cm)", gap < 0.025, "%.3f / %.3f m" % [m["gap0"], m["gap1"]])
	_check("feet on a 12 deg slope: the soles follow the slope (< 4 deg)", pitch_err < 4.0, "pitch %.1f / %.1f deg" % [m["pitch0"], m["pitch1"]])
	ramp.queue_free()
	body.global_position = Vector3(0, 0, 0)
	boy._plant.reset_contacts()
	await _settle(30, {"state": "MOVE", "move": 0.0})


# --- 5 weapon --------------------------------------------------------------------

## Body capsules (bone a -> bone b, radius) the blade must stay out of.
const BODY_CAPS := [["Hips", "UpperChest", 0.11], ["Neck", "Head", 0.07], ["Head", "Head", 0.1],
	["LeftUpperLeg", "LeftLowerLeg", 0.065], ["RightUpperLeg", "RightLowerLeg", 0.065],
	["LeftLowerLeg", "LeftFoot", 0.05], ["RightLowerLeg", "RightFoot", 0.05],
	["LeftUpperArm", "LeftLowerArm", 0.045]]


func _seg_seg(p1: Vector3, q1: Vector3, p2: Vector3, q2: Vector3) -> float:
	var pts := Geometry3D.get_closest_points_between_segments(p1, q1, p2, q2)
	return (pts[0] as Vector3).distance_to(pts[1])


func _weapon_test() -> void:
	body.rotation.y = 0.0
	body.global_position = Vector3.ZERO
	boy.set_armed(true, true)          # in his hand at once (he takes a moment to draw it)
	var blade: Node = boy.blade
	var w := {"grip": 0.0, "off": 0.0, "off_n": 0, "pen": 0.0, "pen_at": "", "ground": 0.0, "ground_at": "", "fist": INF, "fist_at": ""}
	var label := [""]
	_cb = func() -> void:
		var sx: Transform3D = boy.sword.global_transform
		var want := _gx("RightHand") * boy.HAND_SWORD
		w["grip"] = maxf(w["grip"], sx.origin.distance_to(want.origin) + rad_to_deg(sx.basis.get_rotation_quaternion().angle_to(want.basis.get_rotation_quaternion())) * 0.001)
		var base: Vector3 = sx * blade.base_local
		var tip: Vector3 = sx * blade.tip_local
		# guard -> tip: the cutting length (the hilt lives in the hands)
		var g0 := base.lerp(tip, 0.08)
		for c in BODY_CAPS:
			var a := _gp(c[0])
			var b := _gp(c[1])
			if c[0] == "Head" and c[1] == "Head":
				b = a + Vector3(0, 0.12, 0)
			var pen: float = c[2] - _seg_seg(g0, tip, a, b)
			if pen > w["pen"]:
				w["pen"] = pen
				w["pen_at"] = "%s into %s" % [label[0], c[0]]
		var near := _gp("RightHand").distance_to(_gp("RightUpperArm"))
		if near < w["fist"] and (label[0].begins_with("attack") or label[0] == "heavy"):
			w["fist"] = near
			w["fist_at"] = label[0]
		var under := body.global_position.y - tip.y
		if under > w["ground"]:
			w["ground"] = under
			w["ground_at"] = label[0]
		if boy.off_place and boy.off_place.weight > 0.99:          # he holds it (not: he reaches for it)
			# the middle of the fist, as far from the wrist as the right hand's
			var lh := _gx("LeftHand") * Vector3(0, boy.HAND_SWORD.origin.y, 0)
			var gp := Geometry3D.get_closest_point_to_segment(lh, sx * Vector3(0, -0.21, 0), sx * Vector3(0, 0.03, 0))
			if lh.distance_to(gp) > w["off"]:
				w["off"] = lh.distance_to(gp)
				w["off_at"] = label[0]
			w["off_n"] += 1
	var dt := 1.0 / 60.0
	var cases := []
	for s in [["idle", {"state": "MOVE", "move": 0.0}], ["guard", {"state": "GUARD"}], ["roll", {"state": "DODGE"}],
			["hurt", {"state": "HITSTUN"}], ["charge", {"state": "HEAVY_CHARGE"}], ["jump", {"state": "AIR", "rising": true}],
			["sign", {"state": "SIGN"}], ["drink", {"state": "DRINK"}], ["rest", {"state": "REST"}]]:
		cases.append(s)
	for s in cases:
		label[0] = s[0]
		boy.animate(dt, {"state": "MOVE", "move": 0.0})
		for i in 70:
			var info: Dictionary = (s[1] as Dictionary).duplicate()
			info["t"] = float(i) / 70.0
			boy.animate(dt, info)
			await get_tree().physics_frame
	# gaits
	for g in [["walk", 1.3], ["run", 3.8], ["sprint", 6.0]]:
		label[0] = g[0]
		for i in 90:
			var v: Vector3 = -body.global_basis.z * float(g[1])
			body.global_position += v * dt
			boy.animate(dt, {"state": "MOVE", "move": g[1] / 7.1, "vel": v, "sprinting": g[0] == "sprint"})
			await get_tree().physics_frame
	# attacks: every combo step and the heavy, t through 0..1
	for k in 4:
		label[0] = "heavy" if k == 3 else "attack %d (%s)" % [k, boy.ATTACK_CLIPS[k]]
		boy.animate(dt, {"state": "MOVE", "move": 0.0})
		await get_tree().physics_frame
		for i in 60:
			boy.animate(dt, {"state": "HEAVY" if k == 3 else "ATTACK", "combo": k, "t": float(i) / 59.0, "windup_frac": 0.3, "active_frac": 0.5})
			await get_tree().physics_frame
	# and the journey's own: from his guard, before a foe, at its pace
	for k in 3:
		label[0] = "guard"
		for i in 40:
			boy.animate(dt, {"state": "MOVE", "move": 0.0, "foe": 1.6})
			await get_tree().physics_frame
		label[0] = "attack %d (%s) from the guard" % [k, boy.ATTACK_CLIPS[k]]
		var c: Dictionary = Player.COMBO[k]
		var wind: float = Player.slowly(c)["windup"]
		var live: float = c["active"] * Player.ATTACK_SLOW["active"]
		var whole: float = wind + live + c["recovery"] * Player.ATTACK_SLOW["recovery"] + Player.ATTACK_HOLD
		for i in int(whole * 60.0):
			boy.animate(dt, {"state": "ATTACK", "combo": k, "t": i / 60.0 / whole, "windup": wind, "windup_frac": wind / whole, "active_frac": (wind + live) / whole, "foe": 1.6})
			await get_tree().physics_frame
	_cb = Callable()
	print("WEAPON off hand worst at ", w.get("off_at", ""))
	print("WEAPON grip %.4f, off hand %.3f m over %d frames, blade into body %.3f m (%s), tip under ground %.3f m (%s)" % [w["grip"], w["off"], w["off_n"], w["pen"], w["pen_at"], w["ground"], w["ground_at"]])
	_check("weapon: the grip never leaves the right fist (< 1 mm)", w["grip"] < 0.001, "%.4f" % w["grip"])
	_check("weapon: two-handed, the left hand stays on the handle (< 4 cm)", w["off"] < 0.04 and w["off_n"] > 30, "%.3f m over %d frames" % [w["off"], w["off_n"]])
	_check("weapon: the blade never passes through his own body (< 1 cm)", w["pen"] < 0.01, "%.3f m, %s" % [w["pen"], w["pen_at"]])
	_check("weapon: the tip never goes deeper than its bite in the sand (< 4 cm)", w["ground"] < 0.04, "%.3f m, %s" % [w["ground"], w["ground_at"]])
	_check("weapon: his fist goes round his own shoulder in a blow, not through it (> 16 cm from the joint)", w["fist"] > 0.16 and w["fist"] < 1.0, "%.3f m, %s" % [w["fist"], w["fist_at"]])


# --- standing still -----------------------------------------------------------

## He stands as one who waits: a sway with every breath, not a boxer's bounce;
## on guard the blade is quiet and now and then goes over, slowly. (His guard
## was a loop of a swordsman's feint: 80 cm across and back in 0.9 s, every
## 2.5 s, at 3.2 m/s.)
func _standing_test() -> void:
	for c in [["at ease", {"state": "MOVE", "move": 0.0}], ["on guard", {"state": "MOVE", "move": 0.0, "foe": 2.4}]]:
		await _settle(300, c[1])
		var tip := PackedVector3Array()
		var hips := PackedFloat32Array()
		_cb = func() -> void:
			tip.append(boy.sword.global_transform * boy.blade.tip_local)
			hips.append(_gp("Hips").y)
		await _settle(1200, c[1])
		_cb = Callable()
		var top := 0.0
		var way := 0.0
		for i in range(1, tip.size()):
			var v := (tip[i] - tip[i - 1]).length() * 60.0
			top = maxf(top, v)
			way += v / tip.size()
		var sway := 0
		var mid := (_least(hips) + _most(hips)) * 0.5
		for i in range(1, hips.size()):
			if hips[i - 1] <= mid and hips[i] > mid:
				sway += 1
		_check("standing %s, the tip of his blade is quiet (at most 1.6 m/s, 0.3 on the whole)" % c[0], top < 1.6 and way < 0.3 and tip.size() > 1000, "at most %.2f m/s, on the whole %.2f" % [top, way])
		if c[0] == "at ease":
			_check("standing %s, he sways as he breathes (10 to 24 times a minute)" % c[0], sway >= 3 and sway <= 8, "%d times in 20 s" % sway)


## A cut is fast, what comes after it is not: he brings the blade back and lets
## it down. (It was whirled round once in the recording and once more into the
## rest, its tip at 15 and 17 m/s.)
func _put_down_test() -> void:
	var dt := 1.0 / 60.0
	for c: Array in [["the finishing blow", "HEAVY", 0, Player.FINISH_WINDUP, Player.RIPOSTE], ["the last cut", "ATTACK", 2, Player.slowly(Player.COMBO[2])["windup"], Player.COMBO[2]]]:
		var wind: float = c[3]
		var live: float = c[4]["active"] * Player.ATTACK_SLOW["active"]
		var whole: float = wind + live + c[4]["recovery"] * Player.ATTACK_SLOW["recovery"] + Player.ATTACK_HOLD + (Player.FINISH_REST if c[1] == "HEAVY" else 0.0)
		var clip: String = boy.attack_clip(c[1] == "HEAVY", c[2])
		var held := BoyBlow.goes_back(wind, whole, boy.cut_of(clip), boy.way_of(clip)) - 0.1      # (the swing has run out, he holds it)
		var at := 0.0
		await _settle(90, {"state": "MOVE", "move": 0.0})
		var tip := [Vector3.ZERO, Vector3.INF]     # (as the step leaves it: where a clip begins, his modifiers run twice)
		var cut := 0.0
		var after := 0.0
		_cb = func() -> void: tip[0] = boy.sword.global_transform * boy.blade.tip_local
		for i in int((whole + 1.6) * 60.0):
			var t := i * dt
			boy.animate(dt, {"state": c[1], "combo": c[2], "t": t / whole, "windup": wind, "windup_frac": wind / whole, "active_frac": (wind + live) / whole} if t < whole else {"state": "MOVE", "move": 0.0})
			await get_tree().physics_frame
			if tip[1] != Vector3.INF:
				var v := (tip[0] as Vector3).distance_to(tip[1]) * 60.0
				if t < held:
					cut = maxf(cut, v)
				elif v > after:
					after = v
					at = t
			tip[1] = tip[0]
		_cb = Callable()
		_check("after %s he lets the blade down, he does not whirl it (< 13.5 m/s)" % c[0], after < 13.5 and cut > 20.0, "%.1f m/s at %.2f s, after a cut of %.1f; he holds it from %.2f s, the blow lasts %.2f" % [after, at, cut, held, whole])


## Down in a deep lunge he is hit; he kneels after the finishing blow: either way
## he comes up in his own time. (His head went up at 3.5 and at 3.9 m/s: struck,
## he stood upright a tenth of a second later.)
func _gets_up_test() -> void:
	var dt := 1.0 / 60.0
	var sk := boy.skel
	var head := sk.find_bone("Head")
	var y := [0.0, INF]
	for c: String in ["hit in a lunge", "after the finishing blow"]:
		var hit := c.begins_with("hit")
		var wind: float = Player.slowly(Player.COMBO[1])["windup"] if hit else Player.FINISH_WINDUP
		var from: Dictionary = Player.COMBO[1] if hit else Player.RIPOSTE
		var live: float = from["active"] * Player.ATTACK_SLOW["active"]
		var whole: float = wind + live + from["recovery"] * Player.ATTACK_SLOW["recovery"] + Player.ATTACK_HOLD + (0.0 if hit else Player.FINISH_REST)
		await _settle(90, {"state": "MOVE", "move": 0.0})
		y[1] = INF
		_cb = func() -> void: y[0] = (sk.global_transform * sk.get_bone_global_pose(head)).origin.y
		var most := 0.0
		var up := 0.0
		var low := INF
		for i in int((wind + live + (0.9 if hit else 1.7)) * 60.0):
			var t := i * dt
			var struck := hit and t > wind + live + 0.1
			boy.animate(dt, {"state": "HITSTUN"} if struck else {"state": "ATTACK" if hit else "HEAVY", "combo": 1 if hit else 0, "t": t / whole, "windup": wind, "windup_frac": wind / whole, "active_frac": (wind + live) / whole})
			await get_tree().physics_frame
			if t > wind + live and y[1] != INF:
				most = maxf(most, (y[0] - y[1]) * 60.0)
				low = minf(low, y[0])
				up = maxf(up, y[0] - low)
			y[1] = y[0]
		_cb = Callable()
		_check("%s he comes up in his own time (< 3 m/s)" % c, up > 0.3 and most < 3.0, "%.1f m/s, %.2f m up" % [most, up])


## Three cuts out of one another as the journey plays them: into each the sword
## is raised, and that slower than it cuts; and the cut itself gathers speed.
## (Between the second and the third it was whirled right round in front of him,
## its tip at 30 m/s; and every cut was off at full speed from one step to the
## next, 9 to 29 m/s.)
func _swing_test() -> void:
	var dt := 1.0 / 60.0
	var tip := [Vector3.ZERO, Vector3.INF]
	await _settle(90, {"state": "MOVE", "move": 0.0})
	_cb = func() -> void: tip[0] = boy.sword.global_transform * boy.blade.tip_local
	var raised := PackedFloat32Array()
	var jerk := PackedFloat32Array()
	var cuts := PackedFloat32Array()
	for k in 3:
		var c: Dictionary = Player.COMBO[k]
		var wind: float = Player.slowly(c)["windup"]
		var live: float = c["active"] * Player.ATTACK_SLOW["active"]
		var rest: float = c["recovery"] * Player.ATTACK_SLOW["recovery"] + Player.ATTACK_HOLD
		var whole := wind + live + rest
		var clip := boy.attack_clip(false, k)
		var go := BoyBlow.thrown(wind, boy.cut_of(clip), boy.way_of(clip))
		var most := [0.0, 0.0, 0.0]
		var was := 0.0
		for i in int((wind + live + rest * float(c["combo_open"])) * 60.0):
			var t := i * dt
			boy.animate(dt, {"state": "ATTACK", "combo": k, "t": t / whole, "windup": wind, "windup_frac": wind / whole, "active_frac": (wind + live) / whole})
			await get_tree().physics_frame
			var v := (tip[0] as Vector3).distance_to(tip[1]) * 60.0 if tip[1] != Vector3.INF else 0.0
			tip[1] = tip[0]
			if t < go.x:
				most[0] = maxf(most[0], v)
			elif t < go.x + go.y:
				most[1] = maxf(most[1], v - was)
				most[2] = maxf(most[2], v)
			was = v
		raised.append(most[0])
		jerk.append(most[1])
		cuts.append(most[2])
	_cb = Callable()
	_check("into each cut he raises the sword, he does not whirl it (< 21 m/s)", _most(raised) < 21.0, "%.0f, %.0f and %.0f m/s" % [raised[0], raised[1], raised[2]])
	_check("... and the cut gathers speed (< 11 m/s more from step to step)", _most(jerk) < 11.0 and _least(cuts) > 22.0, "%.0f, %.0f and %.0f; at its fastest %.0f, %.0f and %.0f m/s" % [jerk[0], jerk[1], jerk[2], cuts[0], cuts[1], cuts[2]])


## No joint of his is thrown about from one step to the next: not in the moves
## as they are recorded (in the roll a foot changed its way by 36 cm between
## two steps, in the parry the sword hand by 25, getting on the sword by 27),
## and not when his left hand is called back on its way to the grip.
func _smooth_test() -> void:
	var sk := boy.skel
	var layers := {}
	for c in sk.get_children():
		if c is SkeletonModifier3D:
			layers[c] = c.active
			c.active = false
	var worst := 0.0
	var where := ""
	for clip: String in ["Roll", "GuardParry", "Parried", "Hurt1", "Hurt2", "Jump", "LandSoft", "LandHard", "moves/Mount", "moves/Dismount", "moves/Leap", "moves/RunStopL", "moves/TurnBackL"]:
		boy.anim.play(clip, 0.0)
		var long := boy.anim.get_animation(clip).length
		for b: String in ["Hips", "Head", "LeftHand", "RightHand", "LeftFoot", "RightFoot"]:
			for shift: float in [0.0, 0.5]:
				var p := PackedVector3Array()
				for k in int(long * 60.0):
					boy.anim.seek((k + shift) / 60.0, true)
					p.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin)
					var n := p.size() - 1
					var jerk := (p[n] - 3.0 * p[n - 1] + 3.0 * p[n - 2] - p[n - 3]).length() if n > 2 else 0.0
					if jerk > worst:
						worst = jerk
						where = "%s in %s at %.2f s" % [b, clip, k / 60.0]
	_check("no move throws a joint about from one step to the next (< 11 cm)", worst < 0.11, "%.1f cm: %s" % [worst * 100.0, where])
	for c: SkeletonModifier3D in layers:
		c.active = layers[c]
	# the guard is only touched: his left hand is on its way to the grip and goes back
	var at := [Vector3.ZERO]
	worst = 0.0
	var was_armed := boy.armed
	boy.set_armed(true, true)
	for held: int in [16, 18, 20, 22, 24]:
		_cb = Callable()
		await _settle(60, {"state": "MOVE", "move": 0.0})
		_cb = func() -> void: at[0] = _gp("LeftHand")
		var p := PackedVector3Array()
		for k in 40:
			boy.animate(1.0 / 60.0, {"state": "GUARD" if k < held else "MOVE", "move": 0.6, "vel": Vector3(0, 0, -2.0)})
			await get_tree().physics_frame
			p.append(at[0])
			if k > 3:
				worst = maxf(worst, (p[k] - 3.0 * p[k - 1] + 3.0 * p[k - 2] - p[k - 3]).length())
	_cb = Callable()
	boy.set_armed(was_armed, true)
	_check("... nor does his left hand, called back on its way to the grip (< 6 cm)", worst < 0.06, "%.1f cm" % (worst * 100.0))


func _least(a: PackedFloat32Array) -> float:
	var m := INF
	for x in a:
		m = minf(m, x)
	return m


func _most(a: PackedFloat32Array) -> float:
	var m := -INF
	for x in a:
		m = maxf(m, x)
	return m


# --- 6 tied to him -------------------------------------------------------------

## His body moves in physics steps, the picture shows him between two of them:
## what starts at the place of the last step is loose from him, by 14 cm in a
## sprint and by 30 cm at the tip of the blade.
func _tied_test() -> void:
	var w := {"scarf": 0.0, "blade": 0.0, "scarf_n": 0, "blade_n": 0}
	_cb = func() -> void:
		if Engine.is_in_physics_frame():
			return
		var shown := boy.get_global_transform_interpolated() * boy.global_transform.affine_inverse()
		if boy.scarf._q.size() > 0:
			w["scarf"] = maxf(w["scarf"], boy.scarf._q[0].distance_to(shown * boy.scarf.anchor.global_position))
			w["scarf_n"] += 1
		if boy._trail_on and boy._trail.points() > 1:
			w["blade"] = maxf(w["blade"], boy._trail.head().distance_to(shown * boy.sword.global_transform * Vector3(0, 1.3, 0)))
			w["blade_n"] += 1
	var dt := 1.0 / 60.0
	var v := -body.global_basis.z * 8.2
	boy.set_armed(true)
	for i in 60:
		body.global_position += v * dt
		boy.animate(dt, {"state": "MOVE", "move": 1.0, "vel": v, "sprinting": true})
		await get_tree().physics_frame
	for i in 60:
		body.global_position += v * dt * (1.0 - i / 60.0)
		boy.animate(dt, {"state": "ATTACK", "combo": 0, "t": float(i) / 59.0, "windup_frac": 0.3, "active_frac": 0.5})
		await get_tree().physics_frame
	_cb = Callable()
	_check("tied to him: the scarf starts at his neck, sprinting (< 1 cm)", w["scarf"] < 0.01 and w["scarf_n"] > 60, "%.4f m over %d pictures" % [w["scarf"], w["scarf_n"]])
	_check("tied to him: the light behind the blade starts at its tip (< 1 cm)", w["blade"] < 0.01 and w["blade_n"] > 6, "%.4f m over %d pictures" % [w["blade"], w["blade_n"]])


## Beaten he falls once and stays down (the clip began anew when it was over:
## he lay, and was on his knees again), along the hill he is on, and so does
## his blade; and a stun longer than the move of it throws him once.
func _beaten_test() -> void:
	var joints := ["Hips", "UpperChest", "Head", "LeftHand", "RightHand", "LeftLowerArm", "RightLowerArm", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot"]
	var dt := 1.0 / 60.0
	for hill: float in [0.0, 20.0]:
		var ramp := StaticBody3D.new()
		ramp.collision_layer = Combat.LAYER_WORLD
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = Vector3(8, 0.2, 12)
		cs.shape = bx
		ramp.add_child(cs)
		add_child(ramp)
		var slope := deg_to_rad(hill)
		var at := Vector3(60, 4, 0)
		ramp.global_transform = Transform3D(Basis(Vector3.RIGHT, slope), at + Vector3(0, -0.1 / cos(slope), 0))
		var n := Vector3(0, cos(slope), sin(slope))
		await get_tree().physics_frame
		for way: float in [0.0, 90.0, 180.0] if hill > 0.0 else [0.0]:
			body.global_position = at
			body.rotation.y = deg_to_rad(way)
			boy.set_armed(true, true)
			boy._plant.reset_contacts()
			await _settle(40, {"state": "MOVE", "move": 0.0})
			var w := {"low": 9.0, "high": -9.0, "tip": -9.0, "tip_low": 9.0, "up": 0.0, "was": 9.0, "t": 0.0}
			_cb = func() -> void:
				var head := (_gp("Head") - at).dot(n)
				if w["t"] > 2.2:
					w["up"] = maxf(w["up"], head - float(w["was"]))
					for b: String in joints:
						var h := (_gp(b) - at).dot(n)
						w["low"] = minf(w["low"], h)
						w["high"] = maxf(w["high"], h)
					var tip := (boy.sword.global_transform * boy.blade.tip_local - at).dot(n)
					w["tip"] = maxf(w["tip"], tip)
					w["tip_low"] = minf(w["tip_low"], tip)
				else:
					w["was"] = head
			for i in 230:
				w["t"] = i * dt
				boy.animate(dt, {"state": "DEAD", "move": 0.0})
				await get_tree().physics_frame
			_cb = Callable()
			var where := "on the level" if hill == 0.0 else "on a hill of 20 deg, %s" % ["up it", "across it", "down it"][int(way / 90.0)]
			_check("beaten %s: he stays down" % where, w["up"] < 0.03, "his head rises by %.3f m" % w["up"])
			_check("... and lies along the sand", w["low"] > -0.10 and w["high"] < 0.30, "his joints are %.2f .. %.2f m over it" % [w["low"], w["high"]])
			_check("... and so does his blade", w["tip"] < 0.12 and w["tip_low"] > -0.08, "its tip %.2f .. %.2f m" % [w["tip_low"], w["tip"]])
			await _settle(20, {"state": "MOVE", "move": 0.0})
		ramp.queue_free()
	body.global_position = Vector3.ZERO
	body.rotation.y = 0.0
	boy._plant.reset_contacts()
	await _settle(40, {"state": "MOVE", "move": 0.0, "foe": 2.0})
	var v := {"late": 0.0, "head": Vector3.ZERO}
	_cb = func() -> void:
		v["head"] = _gp("Head")                      # (twice in the step a move begins in: the last one counts)
	for k in 2:
		for i in 54:
			var was: Vector3 = v["head"]
			boy.animate(dt, {"state": "HITSTUN", "move": 0.0, "foe": 2.0})
			await get_tree().physics_frame
			if i > 36:                                 # (the longer of the two moves is over)
				v["late"] = maxf(v["late"], ((v["head"] as Vector3) - was).length() / dt)
		await _settle(30, {"state": "MOVE", "move": 0.0, "foe": 2.0})
	_cb = Callable()
	_check("a stun longer than its move throws him once", v["late"] < 1.0, "his head goes at most %.2f m/s after it" % v["late"])
	boy.set_armed(false)
	await _settle(10, {"state": "MOVE", "move": 0.0})

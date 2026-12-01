extends Node
## Weight and footsteps (BoyInertia, BoyFootPlant foot locking):
##   * a planted foot does not slide while it is locked
##   * heel strikes come at a human cadence (stride per step 0.4..1.1 m)
##   * a clip change has no pose discontinuity (inertialized), while a plain
##     cut would jump
##   * a teleport drops the locks
## godot --headless --path . --fixed-fps 60 res://tests/locomotion_test.tscn

var passed := 0
var failed := 0
var body: Node3D
var boy: BoyModel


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
	fb.size = Vector3(200, 1, 200)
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
	await get_tree().physics_frame
	await _walk_test(1.6, 0.35, "walk")
	await _walk_test(4.2, 0.9, "run")
	await _transition_test()
	await _teleport_test()
	await _turn_test()
	await _posture_test()
	await _weight_test()
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)


## Where the leg IK puts the foot (BoyFootPlant's target): the bone pose read
## from script is the clip's, before the modifiers.
func _foot(i: int) -> Vector3:
	return boy._foot_l.global_position if i == 0 else boy._foot_r.global_position


func _step(dt: float, speed: float, move: float) -> void:
	body.global_position += Vector3(0, 0, -speed * dt)
	boy.animate(dt, {"state": "MOVE", "move": move, "vel": Vector3(0, 0, -speed)})


func _walk_test(speed: float, move: float, label: String) -> void:
	var plant := boy._plant
	var dt := 1.0 / 60.0
	# settle into the gait
	for i in 60:
		_step(dt, speed, move)
		await get_tree().physics_frame
	var locks0 := plant.locks
	var start := body.global_position
	var lock_at: Array = [null, null]
	var lock_n := [0, 0]
	var worst := 0.0
	for i in 240:
		_step(dt, speed, move)
		await get_tree().physics_frame
		for f in 2:
			var locked: bool = plant.debug.get("lock_l" if f == 0 else "lock_r", false)
			var p := _foot(f)
			if locked:
				# the heel strike settles over the 0.1 s halflife (it carries
				# the foot's landing velocity); from then on the foot stays
				lock_n[f] += 1
				if lock_n[f] == 9:
					lock_at[f] = p
				elif lock_n[f] > 9:
					worst = maxf(worst, Vector2(p.x - lock_at[f].x, p.z - lock_at[f].z).length())
			else:
				lock_n[f] = 0
	var dist := body.global_position.distance_to(start)
	var n := plant.locks - locks0
	var per := dist / maxf(1.0, float(n))
	# step length for a child: walk 0.4-0.8 m, run up to ~1.4 m
	var hi := 0.85 if speed < 2.0 else 1.45
	_check(label + ": heel strikes at a human cadence (0.4..%.2f m per step)" % hi, n >= 4 and per > 0.4 and per < hi, "%d steps over %.1f m, %.2f m/step" % [n, dist, per])
	_check(label + ": a locked foot stays planted after its heel strike (< 3 cm)", worst < 0.03, "%.3f m" % worst)


var _seen_q := Quaternion.IDENTITY


## The forearm as displayed: sampled when the skeleton has run its modifiers
## (a bone read from script otherwise returns the clip's pose).
func _on_skel_updated() -> void:
	var sk := boy.skel
	_seen_q = sk.get_bone_global_pose(sk.find_bone("RightLowerArm")).basis.get_rotation_quaternion()


func _bone_q(_name: String) -> Quaternion:
	return _seen_q


func _transition_test() -> void:
	var dt := 1.0 / 60.0
	# a run, then an abrupt cut to the guard: the biggest frame-to-frame
	# rotation of the forearm across the change
	var biggest := [0.0, 0.0]
	boy.skel.skeleton_updated.connect(_on_skel_updated)
	for mode in 2:
		boy.use_inertia = mode == 0
		for i in 40:
			_step(dt, 4.2, 0.9)
			await get_tree().physics_frame
		var prev := _bone_q("RightLowerArm")
		var jump := 0.0
		for i in 12:
			boy.animate(dt, {"state": "GUARD", "move": 0.0, "vel": Vector3.ZERO})
			await get_tree().physics_frame
			var q := _bone_q("RightLowerArm")
			jump = maxf(jump, prev.angle_to(q))
			prev = q
		biggest[mode] = jump
		for i in 30:
			boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
			await get_tree().physics_frame
	boy.use_inertia = true
	_check("inertialized clip change: no pose jump (< 15 deg per frame)", biggest[0] < deg_to_rad(15.0), "%.1f deg" % rad_to_deg(biggest[0]))
	_check("no rougher than the crossfade it replaces", biggest[0] <= biggest[1] * 1.15 + 0.01, "crossfade %.1f deg" % rad_to_deg(biggest[1]))
	_check("the inertializer decays its offset (halflife ~ 0.1 s)", boy.inertia.debug_offset < 0.05, "%.3f rad left" % boy.inertia.debug_offset)


func _teleport_test() -> void:
	var dt := 1.0 / 60.0
	for i in 30:
		_step(dt, 1.6, 0.35)
		await get_tree().physics_frame
	body.global_position += Vector3(40, 0, 0)
	for i in 3:
		_step(dt, 1.6, 0.35)
		await get_tree().physics_frame
	var far := maxf(_foot(0).distance_to(body.global_position), _foot(1).distance_to(body.global_position))
	_check("a teleport drops the foot locks (feet stay under him)", far < 1.2, "%.2f m" % far)


## BoyWeight: leans into acceleration and turns, compresses on heel strikes,
## glances at a target, gets out of breath.
func _weight_test() -> void:
	var w := boy.weight
	var dt := 1.0 / 60.0
	body.rotation.y = 0.0
	for i in 60:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
	# accelerate 0 -> 4.2 m/s over 0.5 s (a = 8.4 m/s^2): lean forward
	var peak := 0.0
	var spd := 0.0
	for i in 40:
		spd = minf(4.2, spd + 8.4 * dt)
		_step(dt, spd, clampf(spd / 7.1, 0.0, 1.0))
		await get_tree().physics_frame
		peak = maxf(peak, w.debug["lean"].x)
	_check("leans into acceleration (atan(a/g) ~ 0.2 rad)", peak > 0.08, "%.2f rad" % peak)
	# heel strikes at a run push the pelvis down
	var low := 0.0
	for i in 90:
		_step(dt, 4.2, 0.6)
		await get_tree().physics_frame
		low = minf(low, w.debug["bob"])
	_check("heel strikes compress the pelvis at a run (1-6 cm)", low < -0.01 and low > -0.061, "%.3f m" % low)
	# brake hard: lean back
	var back := 0.0
	for i in 30:
		spd = maxf(0.0, spd - 10.0 * dt)
		_step(dt, spd, clampf(spd / 7.1, 0.0, 1.0))
		await get_tree().physics_frame
		back = minf(back, w.debug["lean"].x)
	_check("leans back when braking", back < -0.06, "%.2f rad" % back)
	# a left turn at 4 m/s, 1.5 rad/s: a_lat = v w = 6 m/s^2 to the left
	var roll := 0.0
	var yaw := 0.0
	for i in 90:
		yaw += 1.5 * dt
		body.rotation.y = yaw
		var fwd := -body.global_basis.z
		body.global_position += fwd * 4.0 * dt
		boy.animate(dt, {"state": "MOVE", "move": 0.56, "vel": fwd * 4.0})
		await get_tree().physics_frame
		roll = minf(roll, w.debug["lean"].y)
	_check("leans into a turn (left turn: roll to the left)", roll < -0.08, "%.2f rad" % roll)
	# the glance: a target off to his left
	body.rotation.y = 0.0
	for i in 60:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO, "look_at": body.global_position + Vector3(-3, 1.2, -1)})
		await get_tree().physics_frame
	_check("turns his head toward what he looks at (left = +yaw)", w.debug["look"].x > 0.6, "%.2f rad" % w.debug["look"].x)
	_check("he is out of breath after the run", w.exertion > 0.1, "%.2f" % w.exertion)
	# at rest: the carriage settles (shoulders round, head bows) and, with
	# nothing to look at, he glances around; moving lifts him at once
	var glanced := 0.0
	for i in 420:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
		if i > 150:     # after the previous test's look has died away
			glanced = maxf(glanced, absf(w.debug["look"].x))
	_check("standing still, his carriage settles", w.settle > 0.7, "%.2f" % w.settle)
	_check("with nothing to look at, he glances around (Ico)", glanced > 0.15, "%.2f rad" % glanced)
	for i in 30:
		_step(dt, 1.6, 0.3)
		await get_tree().physics_frame
	_check("moving lifts him out of it", w.settle < 0.25, "%.2f" % w.settle)


## Turning on the spot: planted feet let go past ~35 deg and re-plant, so
## the legs never cross (left foot stays on his left).
func _turn_test() -> void:
	var dt := 1.0 / 60.0
	for i in 60:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
	var crossed := false
	var twist := 0.0
	# the idle clip's own stance is staggered: measure the twist it GAINS
	var base_line := Combat.flat(_foot(1) - _foot(0)).normalized()
	var twist0 := base_line.angle_to(Combat.flat(body.global_basis.x).normalized())
	var y0 := body.rotation.y
	for i in 90:
		body.rotation.y = y0 + PI * 0.5 * float(i + 1) / 90.0
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
		var right := body.global_basis.x
		var l := (_foot(0) - body.global_position).dot(right)
		var r := (_foot(1) - body.global_position).dot(right)
		if l > r + 0.02:
			crossed = true
		# the stance line (left -> right foot) against his side axis
		var line := Combat.flat(_foot(1) - _foot(0))
		if line.length() > 0.05:
			twist = maxf(twist, line.normalized().angle_to(Combat.flat(right).normalized()))
	for i in 30:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
	var right2 := body.global_basis.x
	var sep := (_foot(1) - _foot(0)).dot(right2)
	_check("a 90 deg turn on the spot: the feet re-plant, the legs never cross", not crossed and sep > 0.05, "separation %.2f m" % sep)
	_check("and the stance twists < 40 deg past its own before he steps round", twist - twist0 < deg_to_rad(40.0), "+%.0f deg" % rad_to_deg(twist - twist0))
	body.rotation.y = y0


var _post := {}


## As displayed (after every modifier): the straightest weight-bearing knee
## and the lowest sole.
func _on_posture() -> void:
	var sk := boy.skel
	var g := func(n: String) -> Vector3: return sk.global_transform * sk.get_bone_global_pose(sk.find_bone(n)).origin
	var y0 := body.global_position.y
	var best := 180.0
	var low := 9.0
	var flat := 0.0
	var skq := sk.global_basis.get_rotation_quaternion()
	for i in 2:
		# the modelled sole (bind space, toe along +Z) as skinned: pitch of
		# the planted foot's heel-to-toe line (the ankle height alone passed
		# while the soles stood 29 deg toe-up, heels in the sand)
		var b := sk.find_bone(["LeftFoot", "RightFoot"][i])
		var s: Quaternion = skq * sk.get_bone_global_pose(b).basis.get_rotation_quaternion() * boy.foot_keep._bind[i]
		var f := s * Vector3(0, 0, 1)
		if float(boy._plant.planted[i]) > 0.95:
			flat = maxf(flat, absf(rad_to_deg(atan2(f.y, Vector2(f.x, f.z).length()))))
	for side in ["Left", "Right"]:
		var up: Vector3 = g.call(side + "UpperLeg")
		var kn: Vector3 = g.call(side + "LowerLeg")
		var an: Vector3 = g.call(side + "Foot")
		var sole := an.y - y0 - BoyFootPlant.ANKLE_H
		low = minf(low, sole)
		if sole < 0.03:
			best = minf(best, 180.0 - rad_to_deg((up - kn).angle_to(an - kn)))
	_post = {"knee": best, "sole": low, "flat": flat}


## A child standing and walking out of a fight stands nearly straight (the
## clips' fighter crouch is ~30 deg at rest), and his soles meet the ground.
func _posture_test() -> void:
	var dt := 1.0 / 60.0
	boy.skel.skeleton_updated.connect(_on_posture)
	for i in 120:
		boy.animate(dt, {"state": "MOVE", "move": 0.0, "vel": Vector3.ZERO})
		await get_tree().physics_frame
	_check("standing, unarmed: the weight-bearing knee is nearly straight (< 15 deg)", float(_post["knee"]) < 15.0, "%.0f deg" % float(_post["knee"]))
	_check("standing: the soles are on the ground (+-1.5 cm)", absf(float(_post["sole"])) < 0.015, "%.3f m" % float(_post["sole"]))
	_check("standing: a planted sole lies flat, heel and toe on the sand (< 4 deg)", float(_post["flat"]) < 4.0, "%.1f deg" % float(_post["flat"]))
	var lows: Array[float] = []
	var tilt := 0.0
	for i in 120:
		_step(dt, 1.3, 0.3)
		await get_tree().physics_frame
		lows.append(float(_post["sole"]))
		tilt = maxf(tilt, float(_post["flat"]))
	lows.sort()
	_check("walking: the lowest sole meets the ground every step (+-1.5 cm)", absf(lows[0]) < 0.015, "%.3f m" % lows[0])
	_check("walking: a fully planted sole lies flat (< 6 deg)", tilt < 6.0, "%.1f deg" % tilt)
	boy.skel.skeleton_updated.disconnect(_on_posture)

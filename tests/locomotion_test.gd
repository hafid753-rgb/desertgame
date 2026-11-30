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

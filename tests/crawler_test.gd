extends Node3D
## Ink crawler (spider jinn): procedural legs, the leap, the hit, death.
##   godot --headless --path . res://tests/crawler_test.tscn
var passed := 0
var failed := 0
var hits := 0


class FakePlayer extends Node3D:
	var test: Node
	func _ready() -> void:
		add_to_group("player")
	func receive_attack(_atk: Dictionary, _from: Node3D) -> String:
		test.hits += 1
		return "hit"


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
		print("PASS ", label, "  (", detail, ")")
	else:
		failed += 1
		print("FAIL ", label, "  (", detail, ")")


func _ready() -> void:
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(60, 1, 60)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	floor_body.add_child(cs)
	add_child(floor_body)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 4, 8)
	add_child(cam)
	cam.current = true
	# exact leap: lands where the player stood
	var a := Vector3(0, 0.3, 0)
	var b := Vector3(3.0, 0.0, -2.0)
	var v := InkCrawler.leap_velocity(a, b)
	var tt := Ballistic.flight_time(a, b, InkCrawler.LEAP_ANGLE)
	_check("leap lands on the target", Ballistic.at(a, v, tt).distance_to(b) < 0.01, "%.3f m" % Ballistic.at(a, v, tt).distance_to(b))
	var player := FakePlayer.new()
	player.test = self
	add_child(player)
	player.global_position = Vector3(0, 0, -12)
	var cr := InkCrawler.new()
	add_child(cr)
	cr.global_position = Vector3(0, 0.4, 0)
	await get_tree().create_timer(0.3).timeout
	_check("joins the jinn group (the blade can hit it)", cr.is_in_group("jinn") and cr.has_method("take_damage"), "")
	# the player comes within sensing range: watch one encounter from the start
	player.global_position = Vector3(0, 0, -9)
	var stepped := 0
	var both := false
	var max_planted_y := 0.0
	var saw_crouch := false
	var saw_leap := false
	var stalk_z := 0.0
	var t := 0.0
	while t < 6.0 and hits == 0:
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
		if t < 1.0:
			stalk_z = cr.global_position.z
		var a_busy := false
		var b_busy := false
		for i in InkCrawler.LEGS:
			if cr._step_k[i] >= 0.0:
				stepped += 1
				if InkCrawler.leg_set(i) == 0:
					a_busy = true
				else:
					b_busy = true
			elif cr.mode in [InkCrawler.C.IDLE, InkCrawler.C.STALK]:
				max_planted_y = maxf(max_planted_y, absf((cr._feet[i] as Vector3).y))
		if a_busy and b_busy:
			both = true
		if cr.mode == InkCrawler.C.CROUCH:
			saw_crouch = true
		if cr.mode == InkCrawler.C.LEAP:
			saw_leap = true
	_check("it stalks toward the boy", stalk_z < -0.8, "z %.2f" % stalk_z)
	_check("its legs step (procedural gait)", stepped > 5, "%d step-frames" % stepped)
	_check("alternating gait: the two leg sets never lift together", not both, "")
	_check("planted feet stand on the ground", max_planted_y < 0.08, "max |y| %.3f" % max_planted_y)
	# spider knees arch ABOVE the line from hip to ankle (not under the body)
	var bx: Transform3D = cr._body.global_transform
	var hip: Vector3 = bx * cr._hips[0]
	var foot: Vector3 = cr._feet[0]
	var mid_y := (hip.y + foot.y) * 0.5
	var to := foot - hip
	var dist := clampf(to.length(), 0.05, InkCrawler.THIGH + InkCrawler.SHIN - 0.01)
	var ca := clampf((InkCrawler.THIGH * InkCrawler.THIGH + dist * dist - InkCrawler.SHIN * InkCrawler.SHIN) / (2.0 * InkCrawler.THIGH * dist), -1.0, 1.0)
	var out := Vector3(foot.x - cr.global_position.x, 0, foot.z - cr.global_position.z).normalized()
	var axis := to.normalized().cross((cr._up + out * 0.25).normalized()).normalized()
	var knee := hip + to.normalized().rotated(axis, acos(ca)) * InkCrawler.THIGH
	_check("spider knees arch above the hip-foot line", knee.y > mid_y, "knee y %.2f vs mid %.2f" % [knee.y, mid_y])
	_check("it crouches first (readable anticipation)", saw_crouch, "")
	_check("then throws itself at the boy", saw_leap, "")
	_check("the leap hits a boy who stays put", hits >= 1, "%d hits" % hits)
	_check("after landing it lies open (recover)", cr.mode == InkCrawler.C.RECOVER, "mode %d" % cr.mode)
	cr.take_damage({"amount": 40.0, "from": player.global_position, "knockback": 2.0})
	_check("two cuts' worth of damage kills it", cr.is_dead(), "")
	await get_tree().create_timer(1.2).timeout
	_check("it comes apart and is freed", not is_instance_valid(cr), "")
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

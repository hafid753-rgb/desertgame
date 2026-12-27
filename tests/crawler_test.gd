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


## A blade that goes into it is held there for a moment, then flings it off its
## feet: the first cut tips it up, the one that fells it throws it over and over,
## and it comes apart where it has come down.
func _is_flung(player: Node3D) -> void:
	for last: bool in [false, true]:
		var cr := InkCrawler.new()
		add_child(cr)
		cr.place(Vector3(20, 0.26, 0))
		await get_tree().create_timer(0.3).timeout
		var from := cr.global_position
		var he := from + Vector3(0, 0, 1.4)
		cr.hp = 1.0 if last else 16.0
		var gone := []
		cr.defeated.connect(func(_who: Node3D) -> void: gone.append(1))
		cr.take_damage({"amount": 6.0, "from": he, "velocity": Vector3(6, 0, -14), "point": from, "stagger": 0})
		cr.hold(0.10)
		var dead_at_once: bool = cr.is_dead()
		var stuck := 0
		var high := 0.0
		var tip := 0.0
		var turned := 0.0
		var was := cr._body.global_basis.y
		var in_air := 0
		for i in 60:
			var p0 := cr.global_position
			await get_tree().physics_frame
			if not is_instance_valid(cr):
				break
			stuck += int(cr.global_position.distance_to(p0) < 0.012 and i < 12)
			high = maxf(high, cr.global_position.y - from.y)
			tip = maxf(tip, cr._body.global_basis.y.angle_to(Vector3.UP))
			turned += cr._body.global_basis.y.angle_to(was)
			was = cr._body.global_basis.y
			in_air += int(cr.mode == InkCrawler.C.THROWN)
		var far := Combat.flat(cr.global_position - from).length() if is_instance_valid(cr) else 9.0
		if last:
			_check("the cut that fells it throws it over and over", far > 1.6 and high > 0.3 and turned > 5.5, "%.1f m, %.2f m up, turns by %.0f degrees" % [far, high, rad_to_deg(turned)])
			_check("... beaten at once, it comes apart only where it has come down", dead_at_once and in_air > 20 and gone.size() == 1, "%d ticks in the air" % in_air)
		else:
			_check("a cut holds it for a moment, then flings it off its feet", stuck > 4 and far > 0.8 and tip > 0.7, "held %d ticks, flung %.1f m, tipped up %.0f degrees" % [stuck, far, rad_to_deg(tip)])
			_check("... and it is on its feet again after that", cr.mode == InkCrawler.C.RECOVER and cr._body.global_basis.y.y > 0.95, "mode %d, its back is %.2f up" % [cr.mode, cr._body.global_basis.y.y])
		if is_instance_valid(cr):
			cr.queue_free()
	await get_tree().physics_frame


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
	await _is_flung(player)
	cr.take_damage({"amount": 40.0, "from": player.global_position, "knockback": 2.0})
	_check("two cuts' worth of damage kills it", cr.is_dead(), "")
	await get_tree().create_timer(1.2).timeout
	_check("it comes apart and is freed", not is_instance_valid(cr), "")
	print("\nRESULT: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

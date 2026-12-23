extends Node3D
## The pickup on a plain floor (headless; needs the private AGLS export, else it
## only says so): getting in by his own key, the door, the wheel, driving,
## stopping, getting out.
##   godot --headless --path . --fixed-fps 60 res://tests/pickup_test.tscn

var passed := 0
var failed := 0
var hero: ShooterHero
var car: DrivenPickup
var _reads := []             # each drawn frame: phase, clip time, the outermost and the innermost of his left hand from the door's skin (m, + outside), the door (deg, + outwards)


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("PASS " if ok else "FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _key(k: String) -> void:
	hero.ctl[k] = true
	await _frames(3)
	hero.ctl[k] = false


## Runs until his phase in the vehicle is `p`; false after `limit` seconds.
func _until(p: String, limit: float) -> bool:
	for i in int(limit * 60.0):
		if hero.vehicle.phase == p:
			return true
		await _frames(1)
	return false


func _read() -> void:
	if not hero.vehicle.active() or car == null:
		return
	var sk: Skeleton3D = hero.model.skel
	var at := []
	for b in AglsVehicle.HAND:
		if sk.find_bone(b) >= 0:
			at.append(sk.global_transform * sk.get_bone_global_pose(sk.find_bone(b)).origin)
	_against.call_deferred(at)


## (Later in the same frame: the door follows the drawn hand.)
func _against(at: Array) -> void:
	var d: Node3D = car._door
	var most := -9.0
	var least := 9.0
	for p: Vector3 in at:
		var z := -(d.global_transform.affine_inverse() * p).z
		most = maxf(most, z)
		least = minf(least, z)
	_reads.append([hero.vehicle.phase, hero.vehicle.t, most, least, rad_to_deg(-d.rotation.y)])


func _ready() -> void:
	if not AglsVehicle.available():
		print("(no pickup here: the private AGLS export is not installed)")
		get_tree().quit(0)
		return
	var ground := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	cs.shape = WorldBoundaryShape3D.new()
	ground.add_child(cs)
	add_child(ground)
	hero = ShooterHero.new()
	hero.autopilot = true
	add_child(hero)
	var cam := ShooterCamera.new()
	cam.target = hero.model
	add_child(cam)
	hero.cam = cam
	car = DrivenPickup.new()
	car.add_to_group("vehicles")
	add_child(car)
	car.global_transform = Transform3D(Basis(Vector3.UP, PI), Vector3.UP * 0.02) * Transform3D(Basis.IDENTITY, -DrivenPickup.DOOR_AT)
	car.global_position += Vector3(-0.25, 0, -0.35)
	await _frames(40)
	hero.model.skel.skeleton_updated.connect(_read)

	_check("the prompt is there", hero.vehicle.at_door() == car)
	await _key("cover")
	_check("E: he starts to get in", hero.state == "DRIVE" and hero.vehicle.phase == "in", hero.state)
	var seated: bool = await _until("seat", 6.0)
	_check("he sits at the wheel", seated and car.driver == hero and car.engine_on)
	var widest := 0.0
	var through := -1.0
	for r: Array in _reads:
		widest = maxf(widest, r[4])
		if r[0] == "in" and r[1] > 2.2 and r[4] > 1.0:
			through = maxf(through, r[2])
	_check("the door opens outwards", widest > 45.0, "%.0f degrees" % widest)
	_check("he pulls it shut from inside", through < -0.035, "his fingers %.0f cm inside its skin at the nearest" % (-through * 100.0))
	await _frames(30)
	_check("and it is shut", absf(car._door.rotation.y) < 0.001)

	var at := car.global_position
	hero.ctl["move"] = Vector2(0, 1)
	await _frames(150)
	_check("W: he drives off", car.speed_kmh() > 18.0 and car.global_position.distance_to(at) > 5.0, "%.0f km/h after 2.5 s, %.0f m" % [car.speed_kmh(), car.global_position.distance_to(at)])
	_check("nose first", (car.global_position - at).normalized().dot(car.global_basis.x) > 0.9)
	var yaw := car.global_rotation.y
	hero.ctl["move"] = Vector2(-1, 1)
	await _frames(60)
	_check("A: to the left", wrapf(car.global_rotation.y - yaw, -PI, PI) > 0.15, "%.0f degrees in a second" % rad_to_deg(wrapf(car.global_rotation.y - yaw, -PI, PI)))
	await get_tree().process_frame
	_check("he moves with it", hero.global_position.distance_to(car.seat_place().origin) < 0.1, "%.2f m from his seat" % hero.global_position.distance_to(car.seat_place().origin))
	await _key("cover")
	_check("no getting out at speed", hero.vehicle.phase == "seat")
	hero.ctl["move"] = Vector2(0, 0)
	hero.ctl["jump"] = true
	await _frames(200)
	hero.ctl["jump"] = false
	_check("Space: it stops", car.speed_kmh() < 1.0, "%.1f km/h" % car.speed_kmh())

	_reads.clear()
	await _key("cover")
	_check("E: he starts to get out", hero.vehicle.phase == "out")
	var out: bool = await _until("", 6.0)
	_check("he is out", out and hero.state == "MOVE" and car.driver == null and not car.engine_on, hero.state)
	through = -1.0
	var into := 1.0
	for r: Array in _reads:
		if r[0] == "out" and r[1] < 1.95 and r[4] > 1.0:
			through = maxf(through, r[2])
		if r[0] == "out" and r[1] > 3.55 and r[4] > 1.0:
			into = minf(into, r[3])
	_check("he pushes the door open from inside", through < -0.035, "his fingers %.0f cm inside its skin at the nearest" % (-through * 100.0))
	_check("and shut from outside", into > 0.0, "%.0f cm outside it at the nearest" % (into * 100.0))
	await _frames(40)
	var beside := car.global_transform.affine_inverse() * hero.global_position
	_check("he stands beside the door, on the ground", hero.is_on_floor() and beside.z < -1.1 and absf(beside.x) < 1.2, "%.1f m from the middle of the car" % -beside.z)
	at = car.global_position
	await _frames(60)
	_check("the pickup stays where he left it", car.global_position.distance_to(at) < 0.05, "%.2f m" % car.global_position.distance_to(at))
	print("PICKUP TEST: %d passed, %d failed" % [passed, failed])
	get_tree().quit(1 if failed > 0 else 0)

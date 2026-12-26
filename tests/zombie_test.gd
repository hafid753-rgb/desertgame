extends Node
## The dead in the street (headless; needs the private AGLS export and the
## zombies' models, else it only says so):
##   godot --headless --path . --fixed-fps 60 res://tests/zombie_test.tscn
## The walkable mesh, his rounds, hearing, sight, the run at him, the claws,
## what a hit is worth, the leg that lays him down, the ragdoll, the pickup.

var passed := 0
var failed := 0
var s: Node
var hero: ShooterHero


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("PASS " if ok else "FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## A new one at a place, looking somewhere; the last one goes.
var z: Zombie
func _another(at: Vector3, towards: Vector3, seed_v := 5) -> void:
	s.zombies.clear()
	for o in get_tree().get_nodes_in_group("zombies"):
		o.remove_from_group("zombies")
		o.queue_free()
	await _frames(2)
	z = Zombie.new()
	z.seed_value = seed_v
	z.target = hero
	z.position = s._ground(at) + Vector3.UP * 0.05
	z.rotation.y = AglsMovement.yaw_of(towards - at)
	s.add_child(z)
	s.zombies.append(z)
	s.cam.exclude.append(z.get_rid())
	hero.dead = false
	hero.health = 100.0
	hero.state = "MOVE"
	await _frames(20)


func _hero_to(at: Vector3) -> void:
	hero.global_position = s._ground(at) + Vector3.UP * 0.05
	hero.velocity = Vector3.ZERO
	await _frames(2)


func _ready() -> void:
	if not ZombieModel.available():
		print("(no zombies here: the private AGLS export and game/art/zombie are not installed)")
		get_tree().quit(0)
		return
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	var waited := 0
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
		waited += 1
		if waited > 900:
			print("FAIL the street never became ready")
			get_tree().quit(1)
			return
	hero = s.hero
	hero.autopilot = true
	for r in s.raiders:
		r.queue_free()
	s.raiders.clear()
	_check("two of them walk the avenue", s.zombies.size() == 2, "%d" % s.zombies.size())
	await _hero_to(Vector3(-62, 0, -40))
	await _rounds()
	await _hearing()
	await _sight()
	await _claws()
	await _worth()
	await _leg()
	await _death()
	await _car()
	print("\nzombies: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _rounds() -> void:
	var w := WalkMap.way(s.get_world_3d(), s._ground(Vector3(1, 0, -31)), s._ground(Vector3(20, 0, -20)))
	_check("the walkable mesh leads across the avenue", w.size() >= 2 and _flat(w[w.size() - 1], Vector3(20, 0, -20)) < 1.0, "%d corners" % w.size())
	var a: Zombie = s.zombies[0]
	var from := a.global_position
	await _frames(420)
	_check("he walks his rounds at AGLS's 0.8 m/s", absf(Vector2(a.velocity.x, a.velocity.z).length() - 0.8) < 0.06 and _flat(from, a.global_position) > 2.5,
		"%.2f m/s, %.1f m in 7 s, %s" % [Vector2(a.velocity.x, a.velocity.z).length(), _flat(from, a.global_position), a.model.stack.top_clip()])
	_check("out of the picture he is not posed", not a.model.seen and a.model._rested and a.model.stack.players.is_empty())
	AglsDetail.spare = false
	await _frames(60)
	_check("with the matcher's walking clips", a.model.stack.top_clip().contains("WalkSlow"), a.model.stack.top_clip())
	AglsDetail.spare = true


func _hearing() -> void:
	await _hero_to(Vector3(-62, 0, -40))
	await _another(Vector3(10, 0, -20), Vector3(20, 0, -20))
	var at: Vector3 = s._ground(Vector3(-2, 0, -20))
	z.hear(at)
	await _frames(10)
	_check("one shot is not enough", z.mind == Zombie.Mind.ROUNDS)
	z.hear(at)
	await _frames(10)
	_check("two are: he looks that way", z.mind == Zombie.Mind.HEARD and z.model.playing().contains("Looking"), "%s, %s" % [Zombie.Mind.keys()[z.mind], z.model.playing()])
	var near := 99.0
	var after := ""
	for i in 900:
		await _frames(1)
		near = minf(near, _flat(z.global_position, at))
		if z._phase == 3 and after == "":
			after = z.model.playing()
	_check("then he goes there", near < 1.3, "%.1f m" % near)
	_check("and screams or looks about", after.begins_with("Z_Screaming") or after.begins_with("Z_Looking"), after)
	await _another(Vector3(10, 0, -20), Vector3(20, 0, -20))
	for i in 4:
		z.hear(s._ground(Vector3(-18, 0, -20)))
	_check("28 m is too far to hear", z.mind == Zombie.Mind.ROUNDS)


func _sight() -> void:
	await _hero_to(Vector3(2, 0, -21))
	await _another(Vector3(18, 0, -21), Vector3(28, 0, -21))
	await _frames(60)
	_check("behind his back he sees nothing", z.detection == 0.0, "%.2f" % z.detection)
	await _another(Vector3(18, 0, -21), Vector3(0, 0, -21))
	await _frames(45)
	_check("16 m ahead he sees him within a second", z.mind == Zombie.Mind.SIGHT, "%s %.2f" % [Zombie.Mind.keys()[z.mind], z.detection])
	var top := 0.0
	for i in 180:
		await _frames(1)
		top = maxf(top, Vector2(z.velocity.x, z.velocity.z).length())
	_check("and sprints at him, 4.5 m/s", absf(top - 4.5) < 0.1, "%.2f" % top)
	await _frames(150)
	_check("until he is upon him", _flat(z.global_position, hero.global_position) < 1.1, "%.2f m" % _flat(z.global_position, hero.global_position))


func _claws() -> void:
	await _hero_to(Vector3(2, 0, -21))
	await _another(Vector3(3.0, 0, -21), Vector3(0, 0, -21))
	var hits: Array = []
	hero.hurt.connect(func(a: float) -> void: hits.append(a))
	var t := 0
	while not hero.dead and t < 420:
		await _frames(1)
		t += 1
	_check("his claws land blow after blow", hits.size() >= 7 and hits.all(func(a: float) -> bool: return a == Zombie.DAMAGE), "%d of %.0f" % [hits.size(), Zombie.DAMAGE])
	_check("and kill, not at once", hero.dead and t > 120, "%.1f s" % (t / 60.0))
	await _frames(60)
	_check("then he lets go", z.model.layer.near == 0.0 and z.mind != Zombie.Mind.SIGHT, Zombie.Mind.keys()[z.mind])


func _worth() -> void:
	await _hero_to(Vector3(-62, 0, -40))
	await _another(Vector3(10, 0, -20), Vector3(20, 0, -20))
	z.set_physics_process(false)
	var head := z.model.at_bone("Head") + Vector3.UP * 0.05
	var from := head + Vector3(0, 0, 6)
	var h := Zombie.first_on(get_tree(), from, (head - from).normalized(), 50.0)
	_check("a ray at his head meets the head", h.get("bone", "") == "Head", str(h.get("bone", "")))
	var knee := z.model.at_bone("LeftLowerLeg") + Vector3.DOWN * 0.12
	from = knee + Vector3(0, 0, 6)
	h = Zombie.first_on(get_tree(), from, (knee - from).normalized(), 50.0)
	_check("one at his shin a shin", String(h.get("bone", "")).ends_with("LowerLeg"), str(h.get("bone", "")))
	h = Zombie.first_on(get_tree(), head + Vector3(0.9, 0, 6), Vector3(0, 0, -1), 50.0)
	_check("one past his shoulder nothing", h.is_empty(), str(h.get("bone", "")))
	z.take_hit(20.0, Vector3(20, 1, -20), z.model.at_bone("UpperChest"), Vector3.LEFT, false, "UpperChest")
	_check("the chest counts 1.1", absf(z.health - 78.0) < 0.01, "%.1f" % z.health)
	z.take_hit(20.0, Vector3(20, 1, -20), z.model.at_bone("LeftUpperLeg"), Vector3.LEFT, false, "LeftUpperLeg")
	_check("the thigh half", absf(z.health - 68.0) < 0.01, "%.1f" % z.health)
	_check("the head seven times", z.take_hit(20.0, Vector3(20, 1, -20), head, Vector3.LEFT, true, "Head") and z.dead, "%.1f" % z.health)


func _leg() -> void:
	await _hero_to(Vector3(2, 0, -21))
	await _another(Vector3(14, 0, -21), Vector3(0, 0, -21), 9)
	await _frames(90)
	for i in 3:
		if not z._fall_down:
			z.take_hit(34.0, hero.global_position, z.model.at_bone("LeftLowerLeg"), Vector3.RIGHT, false, "LeftLowerLeg")
			await _frames(6)
	_check("a leg shot through brings him down", z._fall_down and z.model.playing().contains("StandToCrawl"), z.model.playing())
	for i in 260:
		await _frames(1)
		if z.crawling:
			break
	_check("then he crawls", z.crawling)
	await _frames(150)
	var from := z.global_position
	await _frames(120)
	var v := _flat(from, z.global_position) / 2.0
	_check("at AGLS's 0.46 m/s, on the crawling clips", v > 0.3 and v < 0.6 and z.model.stack.top_clip().contains("Crawl"), "%.2f m/s, %s" % [v, z.model.stack.top_clip()])
	_check("towards him", (z.global_position - from).normalized().dot((hero.global_position - from).normalized()) > 0.8)


func _death() -> void:
	await _hero_to(Vector3(2, 0, -21))
	for how in [["running", 100, "UpperChest"], ["standing", 0, "Head"]]:
		await _another(Vector3(16, 0, -21), Vector3(0, 0, -21) if how[1] > 0 else Vector3(30, 0, -21), 3)
		await _frames(int(how[1]))
		var before := z.model.at_bone("Hips")
		z.take_hit(200.0, hero.global_position, z.model.at_bone(how[2]) + Vector3(-0.1, 0, 0), Vector3.RIGHT, false, how[2])
		await _frames(3)
		var rag := z.model.ragdoll
		_check("%s: he falls as a ragdoll, from where he was" % how[0], rag != null and rag.started and rag.hips().distance_to(before) < 0.5, "%.2f m" % (rag.hips().distance_to(before) if rag and rag.started else -1.0))
		var worst := 0.0
		for i in 240:
			await _frames(1)
			for j: Dictionary in ZombieRagdoll.data()["joints"]:
				if not (rag.bodies.has(j["parent"]) and rag.bodies.has(j["child"])):
					continue                              # (shot off)
				var a: PhysicalBone3D = rag.bodies[j["parent"]]
				var b: PhysicalBone3D = rag.bodies[j["child"]]
				var bone := z.model.skel.find_bone(j["child"])
				var rest := z.model.skel.get_bone_rest(bone).origin
				worst = maxf(worst, (a.global_transform * rest).distance_to(b.global_position))
		_check("%s: the joints hold" % how[0], worst < 0.12, "%.3f m at most" % worst)
		_check("%s: he lies on the ground" % how[0], rag.hips().y - s._ground(rag.hips()).y < 0.35 and rag.hips().y - s._ground(rag.hips()).y > 0.0, "%.2f m" % (rag.hips().y - s._ground(rag.hips()).y))
		_check("%s: and keeps still" % how[0], (rag.bodies["Hips"] as PhysicalBone3D).linear_velocity.length() < 0.15, "%.3f m/s" % (rag.bodies["Hips"] as PhysicalBone3D).linear_velocity.length())


func _car() -> void:
	await _hero_to(Vector3(-62, 0, -40))
	await _another(Vector3(24, 0, -22), Vector3(30, 0, -22))
	var car: DrivenPickup = get_tree().get_nodes_in_group("vehicles")[0]
	car.freeze = false
	car.global_transform = Transform3D(Basis.IDENTITY, s._ground(Vector3(16, 0, -22)) + Vector3.UP * 0.3)
	car.linear_velocity = Vector3(12, 0, 0)
	var x0 := z.global_position.x
	for i in 90:
		await _frames(1)
		if not z.dead:
			car.linear_velocity.x = 12.0
	_check("the pickup runs him over", z.dead, "%.0f" % z.health)
	await _frames(60)
	_check("and takes him along", z.model.ragdoll != null and z.model.ragdoll.started and z.model.ragdoll.hips().x - x0 > 1.5, "%.1f m" % (z.model.ragdoll.hips().x - x0 if z.model.ragdoll and z.model.ragdoll.started else -1.0))

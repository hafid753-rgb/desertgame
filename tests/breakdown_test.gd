extends Node3D
## The breakdown (headless; needs the local people, the dead and AGLS's clips,
## else it only says so): how it stands at the start, the mending, the bonnet,
## the four who come, what becomes of the mechanic and the pickup, taken and
## kept; then limbs coming off and the blow with the rifle.
##   godot --headless --path . --fixed-fps 60 res://tests/breakdown_test.tscn

var passed := 0
var failed := 0
var s: Node
var game: Breakdown
var hero: ShooterHero
var beats := {}
var _t := 0.0


func _check(label: String, ok: bool, detail: String = "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("PASS " if ok else "FAIL ", label, ("  (" + detail + ")") if detail != "" else "")


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _open(with: Dictionary) -> bool:
	beats = {}
	s = (load("res://game/shooter/breakdown.tscn") as PackedScene).instantiate()
	s.with = with
	add_child(s)
	get_tree().current_scene = self
	for i in 900:
		if s.get("ready_for_play") == true:
			break
		await get_tree().process_frame
	if s.get("ready_for_play") != true:
		_check("the street became ready", false)
		return false
	game = s.breakdown
	hero = s.hero
	game.hands.immortal = true                 # (his death ends it)
	game.beat.connect(func(b: String) -> void: beats[b] = game.t)
	return true


## Until this happens; the seconds it took, or -1 after `limit`.
func _until(b: String, limit: float) -> float:
	var from := game.t
	while not beats.has(b):
		if game.t - from > limit:
			return -1.0
		await _frames(1)
	return game.t - from


func _ready() -> void:
	if not Breakdown.available():
		print("(no breakdown here: the people, the dead or the private AGLS export are not installed)")
		get_tree().quit(0)
		return
	seed(9)
	if await _open({"film": "", "auto": "", "repair": "14", "wave": "8", "seed": "9"}):
		await _taken()
		s.queue_free()
		await _frames(4)
	seed(9)
	if await _open({"film": "", "auto": "", "repair": "3", "wave": "2", "seed": "9"}):
		await _kept()
		await _limbs()
		await _blow()
	print("\nbreakdown: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _taken() -> void:
	var truck := game.truck
	_check("three stand with him at the pickup, four are out of sight", game.crew.size() == 3 and game.robbers.size() == 4 and game.robbers.values().all(func(r: Fighter) -> bool: return not r.visible))
	_check("eight different people", ([hero.person] + game.crew.keys() + game.robbers.keys()).size() == 8 and game.crew.values().all(func(f: Fighter) -> bool: return f.model is AglsMan))
	_check("it stands broken with its bonnet up", truck.broken and truck.hood > 0.97 and not truck.engine_on)
	_check("it is the only car that can run", get_tree().get_nodes_in_group("vehicles").size() == 1)
	var secs := await _until("mended", 60.0)
	_check("mended while the wave comes", secs > 0.0 and game._spawned == 8, "%.1f s, %d of the dead came" % [secs, game._spawned])
	await _frames(int(3.0 * 60))
	_check("he has let the bonnet down", truck.hood == 0.0 and beats.has("shut") and (game.crew["mechanic"] as Fighter).state == "MOVE")
	_check("the lookout is off the bed", (game.crew["nomad"] as Fighter).state != "RIDE")
	await _until("rush", 5.0)
	_check("then four come", game.robbers.values().all(func(r: Fighter) -> bool: return r.visible and not r.dead))
	secs = await _until("aboard", 35.0)
	var seats := game.robbers.values().map(func(r: Fighter) -> String: return r.state)
	_check("one takes the wheel, three the bed", secs > 0.0 and seats.count("DRIVE") == 1 and seats.count("RIDE") == 3, "%.1f s, %s" % [secs, seats])
	var me: Fighter = game.crew["mechanic"]
	var hips := me.model.skel.global_transform * me.model.skel.get_bone_global_pose(me.model.skel.find_bone("Hips")).origin
	_check("the mechanic lies where he was struck down", me.felled and not me.dead and hips.y - me.global_position.y < 0.30, "hips %.2f m" % (hips.y - me.global_position.y))
	secs = await _until("taken", 20.0)
	_check("and they are gone with it", secs > 0.0 and game.result == "taken" and truck.global_position.distance_to(Breakdown.TRUCK_AT) > 60.0, "%.1f s, %.0f m" % [secs, truck.global_position.distance_to(Breakdown.TRUCK_AT)])
	for r: Fighter in game.robbers.values():
		if r.state == "RIDE":
			var at := truck.to_local(r.global_position)
			_check(r.person + " is still on its bed", at.x > -2.5 and at.x < -0.4 and absf(at.z) < 0.8 and absf(at.y - DrivenPickup.BED) < 0.12, str(at))


func _kept() -> void:
	await _until("rush", 30.0)
	var at := game.truck.global_position
	await _frames(120)
	for r: Fighter in game.robbers.values():
		r.take_shot(5000.0, hero.global_position, r.global_position + Vector3.UP * 1.3, Vector3.FORWARD)
	await _frames(30)
	_check("with the four down the pickup is kept", game.result == "kept" and game.truck.global_position.distance_to(at) < 0.3, game.result)
	_check("a man falls by AGLS's physics asset", game.robbers.values().all(func(r: Fighter) -> bool: return r.dead and r.ragdoll != null))


func _another(who: String, at: Vector3) -> Zombie:
	for o in get_tree().get_nodes_in_group("zombies"):
		o.remove_from_group("zombies")
		o.queue_free()
	s.zombies.clear()
	await _frames(2)
	var z := Zombie.new()
	z.who = who
	z.seed_value = 5
	z.target = hero
	z.position = s._ground(at) + Vector3.UP * 0.05
	s.add_child(z)
	s.zombies.append(z)
	await _frames(20)
	return z


func _shoot(z: Zombie, bone: String, n := 1) -> void:
	for i in n:
		if not z.dead and not z.model.gone.has(bone):
			z.health = 1000.0                                 # (his head is worth seven: he would die before it is off)
			z.take_hit(34.0, hero.global_position, z.model.at_bone(bone), Vector3.RIGHT, false, bone)
			await _frames(3)


func _limbs() -> void:
	game.process_mode = Node.PROCESS_MODE_DISABLED          # nobody plays from here on
	hero.global_position = s._ground(Vector3(-62, 0, -40))
	for f: Fighter in game.crew.values():
		f.process_mode = Node.PROCESS_MODE_DISABLED
		f.remove_from_group("people")
	var z := await _another("elder", Vector3(30, 0, -21))
	var lying := ZombieModel._pieces.size()
	await _shoot(z, "LeftLowerArm", 4)
	_check("an arm shot through comes off below the elbow's cut, and he goes on", z.model.gone.has("LeftHand") and not z.model.gone.has("LeftUpperArm") and not z.dead)
	await _frames(3)
	_check("what came off falls by itself", ZombieModel._pieces.size() == lying + 1)
	await _shoot(z, "LeftUpperArm", 4)
	_check("the rest of it by the shoulder", z.model.gone.has("LeftUpperArm") and z.model.ends[0] < 0.2, str(z.model.ends))
	await _shoot(z, "RightLowerLeg", 4)
	for i in 300:
		if z.crawling:
			break
		await _frames(1)
	_check("with a leg gone he falls and crawls", z.model.gone.has("RightFoot") and z.crawling)
	await _shoot(z, "Head", 6)
	await _frames(5)
	_check("without a head he is dead", z.model.gone.has("Head") and z.dead)


func _blow() -> void:
	hero.dead = false
	hero.state = "MOVE"
	hero.global_position = s._ground(Vector3(30, 0, -21)) + Vector3.UP * 0.05
	await _frames(20)
	var z := await _another("worker", Vector3(31.2, 0, -21))
	z.hunts = true
	z.global_position = hero.global_position + Vector3(1.15, 0, 0)
	var was := z.health
	var got := []
	hero.took.connect(func(what: String, _at: Vector3) -> void: got.append(what))
	for k in hero.ctl:
		if hero.ctl[k] is bool:
			hero.ctl[k] = false
	hero.ctl["move"] = Vector2.ZERO
	hero.ctl["strike"] = true
	await _frames(3)
	hero.ctl["strike"] = false
	_check("the blow is AGLS's own with the rifle", hero._clip.contains("MeleeFight_Rifle"), hero._clip)
	await _frames(45)
	_check("it lands and throws him back", got == ["butt"] and z.health < was and z.global_position.distance_to(hero.global_position) > 1.1, "%.0f to %.0f, %.2f m" % [was, z.health, z.global_position.distance_to(hero.global_position)])
	await _frames(60)
	_check("and he is his own again", hero._clip == "")

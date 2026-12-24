extends Node
## The phone's controls, by fingers on the screen, and the stand-in dead.
##   godot --headless --path . --fixed-fps 30 res://tests/touch_test.tscn -- touch
## With a display and shots=<folder> it saves pictures too.
var main: Node3D
var hero: ShooterHero
var pad: ShooterTouch
var good := 0
var bad := 0
var shots := ""


func ok(what: String, yes: bool, more := "") -> void:
	if yes: good += 1
	else: bad += 1
	print("[touch] %s %s %s" % ["ok  " if yes else "FAIL", what, more])


func finger(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = p
	e.pressed = down
	pad._input(e)


func drag(i: int, p: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = i
	e.position = p
	e.relative = by
	pad._input(e)


func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func shot(name_: String) -> void:
	if shots != "":
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(shots + "/" + name_ + ".png")


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("shots="):
			shots = a.trim_prefix("shots=")
	main = preload("res://game/shooter/tevragh_zeina.tscn").instantiate()
	main.with = {"seed": "7", "dead": "0"}
	add_child(main)
	while not main.ready_for_play:
		await get_tree().process_frame
	hero = main.hero
	pad = hero.touch
	ok("the pad is there", pad != null)
	ok("no raiders, two dead", main.raiders.is_empty() and main.zombies.size() == 2)
	await ticks(20)
	var gun := hero.rifle
	ok("the rifle is in his hands", gun.is_visible_in_tree() and gun.global_position.distance_to(hero.model.hand_r.global_position) < 0.4, "%.2f m" % gun.global_position.distance_to(hero.model.hand_r.global_position))
	var at := hero.global_position
	finger(0, Vector2(170, 500), true)
	drag(0, Vector2(170, 430), Vector2(0, -70))
	await ticks(60)
	var walked := hero.global_position.distance_to(at)
	ok("the stick moves him", walked > 1.0, "%.1f m" % walked)
	drag(0, Vector2(170, 340), Vector2(0, -90))
	await ticks(50)
	ok("past the rim he sprints", Vector2(hero.velocity.x, hero.velocity.z).length() > 4.0, "%.1f m/s" % hero.velocity.length())
	await shot("run")
	finger(0, Vector2.ZERO, false)
	await ticks(30)
	ok("he stops", hero.velocity.length() < 0.3)
	var yaw := hero.cam.yaw
	finger(1, Vector2(700, 200), true)
	drag(1, Vector2(600, 200), Vector2(-100, 0))
	finger(1, Vector2.ZERO, false)
	await ticks(2)
	ok("a drag looks about", absf(angle_difference(yaw, hero.cam.yaw)) > 0.2)
	# one of the dead before him
	var z: Zombie = main.zombies[0]
	var fwd := hero.cam.flat_forward()
	z.global_position = hero.global_position + fwd * 5.0 + Vector3.UP * 0.2
	z.hunts = true
	finger(2, pad.place("aim"), true)
	finger(2, Vector2.ZERO, false)
	await ticks(25)
	ok("AIM stays on", hero.aim_w > 0.8)
	await shot("aim")
	var ammo := hero.ammo
	finger(3, pad.place("fire"), true)
	for i in 90:
		var to: Vector3 = z.model.at_bone("UpperChest") - hero.cam.camera.global_position
		hero.cam.yaw += angle_difference(hero.cam.yaw, atan2(-to.x, -to.z))
		hero.cam.pitch = atan2(to.y, Vector2(to.x, to.z).length())
		await get_tree().physics_frame
		if i == 12:
			await shot("fire")
		if z.dead:
			break
	finger(3, Vector2.ZERO, false)
	ok("FIRE fires", hero.ammo < ammo, "%d -> %d" % [ammo, hero.ammo])
	ok("the dead man falls", z.dead)
	await ticks(30)
	await shot("fallen")
	finger(2, pad.place("aim"), true)
	finger(2, Vector2.ZERO, false)
	finger(2, pad.place("reload"), true)
	finger(2, Vector2.ZERO, false)
	await ticks(280)
	ok("LOAD fills it", hero.ammo == 30, str(hero.ammo))
	finger(2, pad.place("jump"), true)
	finger(2, Vector2.ZERO, false)
	var top := 0.0
	var y := hero.global_position.y
	for i in 30:
		await get_tree().physics_frame
		top = maxf(top, hero.global_position.y - y)
	ok("JUMP jumps", top > 0.3 or hero.state != "MOVE", "%.2f m" % top)
	print("touch: %d passed, %d failed" % [good, bad])
	get_tree().quit(1 if bad else 0)

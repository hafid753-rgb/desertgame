extends Node
## The phone's game (run with `-- phone`): the thumbs' controls reach the
## hero, the town comes and goes with him, and what he did in a block is
## still so when he comes back.
##   godot --headless --path . --fixed-fps 60 res://tests/phone_test.tscn -- phone
var passed := 0
var failed := 0
var main: Node3D
var h: ShooterHero


func _check(what: String, ok: bool, more := "") -> void:
	passed += 1 if ok else 0
	failed += 0 if ok else 1
	print("  %s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % more if more != "" else ""])


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func _touch(f: int, at: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = f
	e.position = get_viewport().get_final_transform() * at          # (events come in the window's own points)
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _drag(f: int, at: Vector2, by: Vector2) -> void:
	var e := InputEventScreenDrag.new()
	e.index = f
	e.position = get_viewport().get_final_transform() * at
	e.relative = get_viewport().get_final_transform().basis_xform(by)
	Input.parse_input_event(e)
	Input.flush_buffered_events()


func _ready() -> void:
	_check("this is the phone's game", Phone.on)
	main = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	main.with = {"seed": "7", "enemies": "0", "zombies": "0", "dead": "0"}
	add_child(main)
	while not main.ready_for_play:
		await get_tree().process_frame
	h = main.hero
	await _steps(30)
	await _thumbs()
	await _town()
	print("\nphone: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _thumbs() -> void:
	var pad: PhoneTouch = h.touch
	_check("he has the thumbs' controls", pad != null)
	var sz := pad._pad.size
	var from := h.global_position
	var at := Vector2(150, sz.y - 150)
	_touch(0, at, true)
	_drag(0, at + Vector2(0, -50), Vector2(0, -50))
	await _steps(70)
	var v := Vector2(h.velocity.x, h.velocity.z).length()
	_check("the stick runs him", v > 2.5, "%.1f m/s, %.1f m" % [v, from.distance_to(h.global_position)])
	_drag(0, at + Vector2(0, -84), Vector2(0, -34))
	await _steps(70)
	var s := Vector2(h.velocity.x, h.velocity.z).length()
	_check("pushed to its rim he sprints", s > v + 0.8, "%.1f m/s" % s)
	_touch(0, at, false)
	await _steps(60)
	_check("let go he stands", Vector2(h.velocity.x, h.velocity.z).length() < 0.2)
	var yaw := h.cam.yaw
	var free := Vector2(sz.x * 0.62, sz.y * 0.35)
	_touch(1, free, true)
	_drag(1, free + Vector2(100, 0), Vector2(100, 0))
	await _steps(4)
	_check("the right thumb looks about", absf(h.cam.yaw - yaw) > 0.3, "%.2f" % (h.cam.yaw - yaw))
	_touch(1, free, false)
	_touch(2, pad._place("aim"), true)
	_touch(2, pad._place("aim"), false)
	await _steps(40)
	_check("aim stays on after a tap", h.aim_w > 0.8, "%.2f" % h.aim_w)
	var ammo := h.ammo
	_touch(3, pad._place("fire"), true)
	await _steps(30)
	_touch(3, pad._place("fire"), false)
	_check("fire fires", h.ammo < ammo, "%d -> %d" % [ammo, h.ammo])
	_touch(2, pad._place("aim"), true)
	_touch(2, pad._place("aim"), false)
	await _steps(40)
	_check("and a second tap lowers it", h.aim_w < 0.3, "%.2f" % h.aim_w)
	_touch(4, pad._place("reload"), true)
	_touch(4, pad._place("reload"), false)
	await _steps(8)
	_check("reload reloads", h._reload_t >= 0.0)
	await _steps(200)
	_touch(5, pad._place("drop"), true)
	await _steps(3)
	_touch(5, pad._place("drop"), false)
	await _steps(30)
	_check("the low button crouches him", h.crouched)
	_touch(5, pad._place("drop"), true)
	await _steps(3)
	_touch(5, pad._place("drop"), false)
	await _steps(40)
	_check("and lets him stand again", not h.crouched)


func _go(p: Vector3) -> void:
	h.velocity = Vector3.ZERO
	h.global_position = Vector3(p.x, main.district.height_at(p.x, p.z) + 0.05, p.z)
	h.reset_physics_interpolation()


func _town() -> void:
	var c: LastCity = main.district.city
	var st := c.stream
	var stood := c.blocks.size()
	_check("only what is near stands", stood > 6 and stood < 45, "%d of %d blocks, %d far shapes" % [stood, st._all.size(), st._far.size()])
	var ok := true
	for k: Vector2i in c.blocks:
		ok = ok and (not st._far.has(k) or not (st._far[k] as Node3D).visible) and c.blocks[k].solid.get_child_count() == 0 or (c.blocks[k].solid.get_child(0) as CollisionShape3D).shape != null
	_check("one shape or the other of each, and it can be walked on", ok)
	# he opens a door and takes something, goes far off and comes back
	var door: RuinDoor = null
	var home: RuinBlock = null
	for b: RuinBlock in c.blocks.values():
		for d in b.doors:
			if not d.gone and absf(d.opened) < 0.05 and door == null:
				door = d
				home = b
	var where := door.global_position if door else Vector3.ZERO
	var key := StringName(home.name) if home else &""
	var no := home.doors.find(door) if home else -1
	if door:
		door.opened = 1.0
		door._want = 1.0
		door._place()
	var had: int = main.loot.things.filter(func(e: Dictionary) -> bool: return e["of"] == key and e["kind"] == "item").size()
	if had > 0:
		for e: Dictionary in main.loot.things:
			if e["of"] == key and e["kind"] == "item":
				main.loot.give(e, h)
				break
	var here := h.global_position
	var mem := OS.get_static_memory_usage()
	var away := Vector3(-200, 0, 200) if where.x > 0 else Vector3(260, 0, 220)
	_go(away)
	var n := 0
	while n < 3000 and (c.blocks.values().any(func(b: RuinBlock) -> bool: return b.name == key) or not st._job.is_empty() or st._put != null):
		await get_tree().process_frame
		n += 1
	await _steps(120)
	_check("the block he left is gone", not c.blocks.values().any(func(b: RuinBlock) -> bool: return b.name == key), "after %d pictures; %d blocks stand" % [n, c.blocks.size()])
	_check("its loot with it", not main.loot.things.any(func(e: Dictionary) -> bool: return e["of"] == key))
	_check("the others came", c.blocks.size() > 4)
	_go(here)
	n = 0
	var again: RuinBlock = null
	while n < 3000 and again == null:
		await get_tree().process_frame
		n += 1
		for b: RuinBlock in c.blocks.values():
			if b.name == key:
				again = b
	await _steps(200)
	_check("it is there again when he comes back", again != null, "after %d pictures" % n)
	if again and no >= 0:
		_check("the door he opened stands open", again.doors[no].opened > 0.9, "%.2f" % again.doors[no].opened)
	if had > 0:
		var now: int = main.loot.things.filter(func(e: Dictionary) -> bool: return e["of"] == key and e["kind"] == "item").size()
		_check("what he took is not there twice", now == had - 1, "%d, then %d" % [had, now])
	_check("and nothing piles up", OS.get_static_memory_usage() - mem < 30 << 20, "%+d MB" % ((OS.get_static_memory_usage() - mem) / 1048576))

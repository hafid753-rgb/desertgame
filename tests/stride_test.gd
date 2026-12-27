extends Node
## Steady movement (headless):
##   godot --headless --path . --fixed-fps 60 res://tests/stride_test.tscn          (and with --fixed-fps 30)
## Whoever keeps going the same way at the same speed plays one loop. Seen on
## 24 December 2026: the matcher jumped thirty times a second from one cycle
## of the run to the next, the blend stack never blended anything in, and at
## thirty pictures a second his feet travelled 22 cm instead of 77 ("tip toe",
## the owner). So: hardly a jump while he goes on, and the feet travel as far
## as the playing clip's own do. And no gait is played at another gait's
## speed: Stride Warping would shorten its steps to a trot on the spot (the
## marsh did that to him, over his knees).
const CASES := [
	["run", {"move": Vector2(0, 1)}],
	["walk", {"move": Vector2(0, 1), "walk": true}],
	["sprint", {"move": Vector2(0, 1), "sprint": true}],
	["aimed run forward", {"move": Vector2(0, 1), "aim": true}],
	["aimed run left", {"move": Vector2(-1, 0), "aim": true}],
	["aimed run right", {"move": Vector2(1, 0), "aim": true}],
	["aimed run back", {"move": Vector2(0, -1), "aim": true}],
	["crouched walk", {"move": Vector2(0, 1), "crouch": true}],
	["aimed walk left", {"move": Vector2(-1, 0), "aim": true, "walk": true}],
	["run, water to his shins", {"move": Vector2(0, 1), "water": 0.25}],
	["run, water to his thighs", {"move": Vector2(0, 1), "water": 0.60}],
]
const SETTLE := 2.2          # seconds until he goes steadily
const LOOK := 2.6            # so long he is watched
var passed := 0
var failed := 0
var s: Node
var h: ShooterHero
var _feet: Array = []
var _watch := false


func _check(label: String, ok: bool, detail := "") -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print("PASS " if ok else "FAIL ", label, "  (", detail, ")")


func _ready() -> void:
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	if not (h.model is AglsMan) or (h.model as AglsMan).core == null:
		print("AGLS's own animation is not here (game/art/third_party/agls): nothing to test")
		get_tree().quit(0)
		return
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
	var ground := StaticBody3D.new()
	ground.collision_layer = Combat.LAYER_WORLD
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(900, 1, 900)
	c.shape = b
	ground.add_child(c)
	add_child(ground)
	ground.global_position = Vector3(1200, 39.5, 0)
	h.model.skel.skeleton_updated.connect(_seen)
	for q: Array in CASES:
		await _go(q[0], q[1])
	await _dead()
	print("\nstride: %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)


func _seen() -> void:
	if not _watch:
		return
	var sk: Skeleton3D = h.model.skel
	var way := h.velocity * Vector3(1, 0, 1)
	if way.length() < 0.5:
		return
	way = way.normalized()
	var hip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips")).origin
	for i in 2:
		var f := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(["LeftFoot", "RightFoot"][i])).origin
		_feet[i].append((f - hip).dot(way))


static func _travel(v: Array) -> float:
	return float(v.max()) - float(v.min()) if not v.is_empty() else 0.0


## How far the feet of a clip travel by themselves, along its root's way.
func _own(clip: String) -> float:
	var am := h.model as AglsMan
	var d := am.core.data
	var sk := am.skel
	var keep := []
	for i in sk.get_bone_count():
		keep.append(sk.get_bone_pose(i))
	var one := AglsBlendStack.new()
	one.data = d
	one.push(clip, 0.0, 0.0)
	var n := int(d.clip(clip).get("frames", 1))
	var way := Vector3.ZERO
	for k in range(0, n, 3):
		way += d.root_velocity(clip, k / 30.0)
	way = (way * Vector3(1, 0, 1)).normalized()
	way = (sk.global_basis.inverse() * am.global_basis) * way
	var z := [[], []]
	for k in n:
		one.players[0]["time"] = k / 30.0
		one._weights()
		one.apply_to(sk)
		var hip := sk.get_bone_global_pose(sk.find_bone("Hips")).origin
		for i in 2:
			z[i].append((sk.get_bone_global_pose(sk.find_bone(["LeftFoot", "RightFoot"][i])).origin - hip).dot(way))
	one.free()
	for i in sk.get_bone_count():
		sk.set_bone_pose(i, keep[i])
	return (_travel(z[0]) + _travel(z[1])) * 0.5


func _go(label: String, how: Dictionary) -> void:
	for k in h.ctl:
		if h.ctl[k] is bool:
			h.ctl[k] = false
	h.ctl["move"] = Vector2.ZERO
	h.global_position = Vector3(1200, 40.02, 0)
	h.velocity = Vector3.ZERO
	h.gait = AglsMovement.Gait.WALK if how.has("walk") else AglsMovement.Gait.RUN
	for i in 40:
		await get_tree().physics_frame
	if h.crouched != how.has("crouch"):
		h.ctl["drop"] = true                 # a tap: down, or up again
		await get_tree().physics_frame
		await get_tree().physics_frame
		h.ctl["drop"] = false
		for i in 60:
			await get_tree().physics_frame
	h.ctl["aim"] = how.has("aim")
	h.ctl["sprint"] = how.has("sprint")
	for i in 20:
		await get_tree().physics_frame
	h.ctl["move"] = how["move"]
	h.wading = float(how.get("water", 0.0))
	var hz := float(Engine.physics_ticks_per_second)
	for i in int(SETTLE * hz):
		await get_tree().physics_frame
	var am := h.model as AglsMan
	_feet = [[], []]
	_watch = true
	var jumps := 0
	var scale := 0.0
	var speed := 0.0
	var played := {}
	var most := 0
	var n := int(LOOK * hz)
	for i in n:
		await get_tree().physics_frame
		if am.core.last.get("jump", false):
			jumps += 1
		scale += am.stride.stride_scale if am.stride else 1.0
		speed += Vector2(h.velocity.x, h.velocity.z).length()
		most = maxi(most, am.stack.players.size())
		var tc := am.stack.top_clip()
		played[tc] = int(played.get(tc, 0)) + 1
	_watch = false
	var clip := ""
	for k: String in played:
		if clip == "" or played[k] > played[clip]:
			clip = k
	var is_ := (_travel(_feet[0]) + _travel(_feet[1])) * 0.5
	var own := _own(clip)
	scale /= n
	speed /= n
	h.wading = 0.0
	_check(label + ": no run played at a walk's pace", scale > 0.78, "stride %.2f" % scale)
	_check(label + ": he keeps to the loop he is in", jumps / LOOK <= 2.0, "%.1f jumps a second, %d blends at most, %s" % [jumps / LOOK, most, clip])
	_check(label + ": his feet travel as far as the clip's", is_ > own * scale * 0.85 and is_ < own * scale * 1.20, "%.2f m, the clip %.2f x stride %.2f, at %.2f m/s" % [is_, own, scale, speed])


## One of the dead, after him over the open ground.
func _dead() -> void:
	if not ZombieModel.available():
		print("(no zombies here: the private AGLS export and game/art/zombie are not installed)")
		return
	h.ctl["move"] = Vector2.ZERO
	h.global_position = Vector3(1200, 40.02, 0)
	h.velocity = Vector3.ZERO
	var z := Zombie.new()
	z.who = "worker"
	z.seed_value = 5
	z.target = h
	z.position = Vector3(1200, 40.05, 70)
	s.add_child(z)
	for i in 30:
		await get_tree().physics_frame
	z.alerted(h.global_position)
	z.detection = 1.0
	z._heard_at = h.global_position
	z._set_mind(Zombie.Mind.HEARD)
	var jumps := 0
	var n := 0
	var speed := 0.0
	for i in int(9.0 * Engine.physics_ticks_per_second):
		await get_tree().physics_frame
		var v := Vector2(z.velocity.x, z.velocity.z).length()
		if i < 3 * Engine.physics_ticks_per_second or v < 0.5:
			continue
		n += 1
		speed += v
		if z.model.core.last.get("jump", false):
			jumps += 1
	var secs := n / float(Engine.physics_ticks_per_second)
	_check("one of the dead keeps to the loop he is in", n > 100 and jumps / maxf(secs, 0.01) <= 3.0, "%.1f jumps a second in %.1f s at %.2f m/s, %s" % [jumps / maxf(secs, 0.01), secs, speed / maxi(n, 1), z.model.stack.top_clip()])
	z.queue_free()

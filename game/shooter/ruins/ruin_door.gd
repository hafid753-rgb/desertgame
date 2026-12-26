class_name RuinDoor
extends Node3D
## What turns on hinges in the ruins: the street door and the doors between
## rooms, a wardrobe's two leaves, a trunk's lid. How it hangs when the game
## begins (torn out, ajar, shut) comes from the game's own seed.
const REACH := {"street": 1.75, "room": 1.65, "wardrobe": 1.75, "trunk": 1.72}      # how far it opens, radians
var kind := ""
var gone := false
var opened := 0.0                    # 0 shut .. 1 wide open (a door also .. -1, the other way)
var size := Vector2(1.0, 2.1)
var out := Vector3.BACK              # the side one stands on to open it (a street door: outside)
var light := 0.3
var tint := Color.WHITE
var _leaves: Array[Node3D] = []
var _turn: Array[float] = []         # which way each leaf turns
var _want := 0.0
var _speed := 0.0
var body: AnimatableBody3D


static func hang(d: Dictionary) -> RuinDoor:
	var n := RuinDoor.new()
	n.kind = d["kind"]
	n.out = _v(d["out"])
	n.position = _v(d["at"])
	n.size = Vector2(float(d.get("w", 1.0)), float(d.get("h", 2.1)))
	n.gone = bool(d.get("hit", false))
	n.light = float(d.get("light", 0.3))
	if d.has("tint"):
		n.tint = Color(d["tint"][0], d["tint"][1], d["tint"][2])
	n.basis = Basis(Vector3.UP.cross(n.out), Vector3.UP, n.out)      # (its front along +z)
	return n


static func _v(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


func _leaf(mesh_name: String, at: Vector3, turn: float, scale_ := Vector3.ONE, colour := Color.WHITE) -> void:
	var hinge := Node3D.new()
	hinge.position = at
	add_child(hinge)
	var n := ZeinaProps.one(hinge, mesh_name, Transform3D(Basis.from_scale(scale_), Vector3.ZERO), Color(colour.r, colour.g, colour.b, light), 60.0)
	if n and get_parent() is RuinBlock:
		(get_parent() as RuinBlock)._near_shade(n, position)
	_leaves.append(hinge)
	_turn.append(turn)


func stand(open_: float, seed_: int) -> void:
	if gone:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_
	match kind:
		"street", "room":
			var steel := kind == "street"
			var w := 1.10 if steel else 1.02
			var h := 2.14 if steel else 2.08
			# (its hinge to the left of who comes in: AGLS's clip pushes with the left hand)
			var side := 1.0
			var col := Color(["5f7d9a", "4d7058", "8a4a3a", "7a7466", "9a8f78"][rng.randi() % 5]) if steel else Color(["8f7a62", "7d6650", "6f7c78", "85604a"][rng.randi() % 4])
			# hung on one side of the opening, turning inwards
			_leaf("leaf_steel" if steel else "leaf_wood", Vector3(-side * (size.x * 0.5 - 0.015), 0.01, -0.05), side, Vector3(side * (size.x - 0.03) / w, (size.y - 0.03) / h, side), col)
			body = AnimatableBody3D.new()
			body.sync_to_physics = false
			body.name = "Leaf"
			var sh := BoxShape3D.new()
			sh.size = Vector3(size.x - 0.05, size.y - 0.04, 0.05)
			var cs := CollisionShape3D.new()
			cs.shape = sh
			cs.position = Vector3(side * size.x * 0.5, size.y * 0.5, 0)
			body.add_child(cs)
			_leaves[0].add_child(body)
		"wardrobe":
			_leaf("wardrobe_l", Vector3(-0.638, 0, 0.29), -1.0)
			_leaf("wardrobe_r", Vector3(0.638, 0, 0.29), 1.0)
		"trunk":
			_leaf("trunk_lid", Vector3(0, 0.40, -0.25), -1.0, Vector3.ONE, tint)
	opened = open_
	_want = open_
	_place()


func _place() -> void:
	for i in _leaves.size():
		var a := opened * float(REACH[kind]) * _turn[i]
		_leaves[i].rotation = Vector3(a, 0, 0) if kind == "trunk" else Vector3(0, a, 0)


## Opens (or shuts) it within `seconds`.
func swing(to: float, seconds := 0.7) -> void:
	_want = to
	_speed = absf(to - opened) / maxf(seconds, 0.05)
	set_physics_process(true)


## Wide open and away from who stands at `from` (its hinges let it turn both ways).
func away(from: Vector3) -> float:
	return 1.0 if kind in ["wardrobe", "trunk"] or (from - global_position).dot(out) > 0.0 else -1.0


## Somebody leans on it from either side: it gives way (the dead come in like this).
func shove(from: Vector3) -> void:
	if not gone and absf(opened) < 0.75 and absf(_want) < 0.9:
		swing(away(from), 0.45)
		creak(-7.0)


## A leaf that hangs open goes aside before whoever walks into it at `at`
## with the speed `v`; a shut one stays shut.
func lean(at: Vector3, v: Vector3, delta: float) -> void:
	if gone or absf(opened) < 0.04 or is_physics_processing():
		return
	var arm := at - _leaves[0].global_position
	arm.y = 0.0
	if arm.length() < 0.12:
		return
	var turn := arm.cross(v).y / maxf(arm.length_squared(), 0.16)        # radians a second, about its hinge
	opened = clampf(opened + signf(turn * _turn[0]) * clampf(absf(turn) * 1.25, 0.6, 5.0) * delta / float(REACH[kind]), -1.0, 1.0)
	if absf(opened) < 0.05:
		opened = 0.05 * signf(turn * _turn[0])
	_want = opened
	_place()
	creak(-13.0)


var _creaked := -9000
func creak(db: float) -> void:
	if Engine.get_physics_frames() - _creaked > 150 and ShooterFx.sound("leaf", global_position + Vector3.UP, db):
		_creaked = Engine.get_physics_frames()


## Whoever walked against leaves with his last step pushes them aside.
static func pushed_by(body: CharacterBody3D, v: Vector3, delta: float) -> void:
	if Vector2(v.x, v.z).length() < 0.2:
		return
	for i in body.get_slide_collision_count():
		var hit := body.get_slide_collision(i)
		var leaf := hit.get_collider() as Node
		if leaf and leaf.name == &"Leaf":
			(leaf.get_parent().get_parent() as RuinDoor).lean(hit.get_position(), Vector3(v.x, 0, v.z), delta)


func _ready() -> void:
	set_physics_process(false)


func _physics_process(delta: float) -> void:
	opened = move_toward(opened, _want, _speed * delta)
	_place()
	if is_equal_approx(opened, _want):
		set_physics_process(false)

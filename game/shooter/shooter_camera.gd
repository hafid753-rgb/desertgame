class_name ShooterCamera
extends Node3D
## Over-the-shoulder camera: orbits the hero on yaw/pitch, the pivot over the
## right shoulder (swappable), pulls in and narrows when aiming, never goes
## through a wall (sphere sweep from the pivot), shakes on hits and shots. The aim
## point is the first thing under the screen centre (the hero excluded).

var target: Node3D
var camera: Camera3D
var yaw := 0.0         # 0 = looking north (-Z); see flat_forward()
var pitch := -0.12
var aim_amount := 0.0
var shoulder := 1.0    # +1 right, -1 left
var crouch_amount := 0.0
var crawl_amount := 0.0       # prone: the pivot drops further
var aim_point := Vector3.ZERO
var aim_collider: Object = null
var _shoulder_s := 1.0
var _shake := 0.0
var _shake_phase := 0.0
var _speed_zoom := 0.0
var _clearance := INF
var _sweep := PhysicsShapeQueryParameters3D.new()
var _pivot_s := Vector3.INF
var exclude: Array[RID] = []
## Extra pull-back (m) for review reels (tools/climb_reel.gd); 0 in play.
var extra_dist := 0.0
## The body's own move of the pivot (AGLS: the pivot is the average of the
## head and root sockets); the hero sets it in a roll.
var body_offset := Vector3.ZERO

const DIST := 3.4
const DIST_AIM := 1.55
const SIDE := 0.62
const SIDE_AIM := 0.58
const FOV := 62.0
const FOV_AIM := 44.0


func _ready() -> void:
	var probe := SphereShape3D.new()
	probe.radius = 0.16
	_sweep.shape = probe
	_sweep.collision_mask = 1
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	add_child(camera)
	camera.make_current()
	top_level = true
	# moved in _process from the interpolated body: no second interpolation
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## The camera's flat forward (where "forward" on the stick goes).
func flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


func add_look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.05, 0.75)


func _process(delta: float) -> void:
	if target == null:
		return
	_shoulder_s = lerpf(_shoulder_s, shoulder, 1.0 - exp(-10.0 * delta))
	var b := _basis()
	var pivot := target.get_global_transform_interpolated().origin + Vector3.UP * lerpf(lerpf(1.58, 1.05, crouch_amount), 0.6, crawl_amount) + body_offset
	if _pivot_s == Vector3.INF:
		_pivot_s = pivot
	# a soft follow (no jitter from the foot planting), tighter when aiming
	_pivot_s = _pivot_s.lerp(pivot, 1.0 - exp(-lerpf(14.0, 30.0, aim_amount) * delta))
	var side := lerpf(SIDE, SIDE_AIM, aim_amount) * _shoulder_s
	var dist := lerpf(DIST, DIST_AIM, aim_amount) + extra_dist
	var shoulder_pt := _pivot_s + b.x * side
	var want := shoulder_pt + b.z * dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_pivot_s, want)
	q.exclude = exclude
	q.collision_mask = 1
	# Keep the near plane off door frames even if the centre ray misses.
	# Retain the ray for a pivot already overlapping the sweep volume.
	var arm := want - _pivot_s
	_sweep.transform = Transform3D(Basis.IDENTITY, _pivot_s)
	_sweep.motion = arm
	_sweep.exclude = exclude
	var limit := arm.length() * space.cast_motion(_sweep)[0]
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		limit = minf(limit, maxf(0.0, _pivot_s.distance_to(hit.position) - 0.16))
	_clearance = minf(_clearance, limit)
	want = _pivot_s + arm.normalized() * _clearance
	_clearance = lerpf(_clearance, arm.length(), 1.0 - exp(-12.0 * delta))
	var speed := 0.0
	var body := target.get_parent() as CharacterBody3D
	if body:
		speed = Vector2(body.velocity.x, body.velocity.z).length()
	_speed_zoom = lerpf(_speed_zoom, smoothstep(3.3, 5.0, speed), 1.0 - exp(-5.0 * delta))
	var sh := Vector3.ZERO
	if _shake > 0.0:
		_shake_phase += delta * 48.0
		sh = Vector3(sin(_shake_phase), cos(1.37 * _shake_phase), 0.0) * _shake * 0.06
		_shake = maxf(0.0, _shake - delta * 3.5)
	global_transform = Transform3D(b, want)
	camera.transform = Transform3D(Basis.from_euler(Vector3(sh.y * 0.5, sh.x * 0.5, 0.0)), Vector3.ZERO)
	camera.fov = lerpf(FOV + 4.0 * _speed_zoom, FOV_AIM, aim_amount)
	# what the crosshair is on
	var from := camera.global_position
	var dir := -camera.global_basis.z
	var aq := PhysicsRayQueryParameters3D.create(from, from + dir * 400.0)
	aq.exclude = exclude
	aq.collide_with_areas = false
	var ah := space.intersect_ray(aq)
	if ah.is_empty():
		aim_point = from + dir * 400.0
		aim_collider = null
	else:
		aim_point = ah["position"]
		aim_collider = ah["collider"]
		# never aim at a point behind the shoulder (a wall between camera and hero)
		if (aim_point - from).dot(dir) < dist + 0.5:
			aim_point = from + dir * 60.0

class_name ShooterCamera
extends Node3D
## Over-the-shoulder camera: orbits the hero on yaw/pitch, the pivot over the
## right shoulder (swappable), pulls in and narrows when aiming, never goes
## through a wall (ray from the pivot), shakes on hits and shots. The aim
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
var _pivot_s := Vector3.INF
var exclude: Array[RID] = []
## Extra pull-back (m) for review reels (tools/climb_reel.gd); 0 in play.
var extra_dist := 0.0
## The body's own move of the pivot (AGLS: the pivot is the average of the
## head and root sockets); the hero sets it in a roll.
var body_offset := Vector3.ZERO

## In a vehicle: behind it, over the middle, turning in behind the nose again
## when the mouse has been still for a while (AGLS's spring arm: 6 m behind a
## point 1.2 m back and 75 cm up; ours sits higher, over the cab).
var vehicle: Node3D
var _veh := 0.0
var _look_still := 99.0
const DIST_VEHICLE := 6.6
const FOV_VEHICLE := 68.0
const DIST := 3.4
const DIST_AIM := 1.55
const SIDE := 0.62
const SIDE_AIM := 0.58
const FOV := 62.0
const FOV_AIM := 44.0


func _ready() -> void:
	camera = Camera3D.new()
	camera.fov = FOV
	camera.near = 0.05
	add_child(camera)
	camera.make_current()
	top_level = true
	# moved in _process from the interpolated body: no second interpolation
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


var _car_pivot := Vector3.ZERO
var _fov_v := FOV


func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)


## The camera's flat forward (where "forward" on the stick goes).
func flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))


func _basis() -> Basis:
	return Basis.from_euler(Vector3(pitch, yaw, 0.0))


func add_look(d: Vector2) -> void:
	if d.length() > 0.0005:
		_look_still = 0.0
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.05, 0.75)


func _process(delta: float) -> void:
	if target == null:
		return
	_shoulder_s = lerpf(_shoulder_s, shoulder, 1.0 - exp(-10.0 * delta))
	_veh = move_toward(_veh, 1.0 if vehicle else 0.0, delta / 0.9)
	var fast := 0.0
	if vehicle:
		_look_still += delta
		var vel: Vector3 = vehicle.get("linear_velocity")
		fast = vel.length()
		if _look_still > 1.1 and _veh > 0.6:
			var nose := vehicle.get_global_transform_interpolated().basis.x
			if vel.dot(nose) < -2.0 and fast > 3.0:
				nose = -nose
			var back := 1.0 - exp(-clampf(0.8 + fast * 0.22, 0.8, 4.0) * delta)
			yaw = lerp_angle(yaw, atan2(-nose.x, -nose.z), back)
			pitch = lerpf(pitch, -0.17, back * 0.6)
	var w := smoothstep(0.0, 1.0, _veh)
	var b := _basis()
	var pivot := target.get_global_transform_interpolated().origin + Vector3.UP * lerpf(lerpf(1.58, 1.05, crouch_amount), 0.6, crawl_amount) + body_offset
	if vehicle:
		_car_pivot = vehicle.get_global_transform_interpolated() * Vector3(-0.2, 1.55, 0)
	if w > 0.0:
		pivot = pivot.lerp(_car_pivot, w)
	if _pivot_s == Vector3.INF:
		_pivot_s = pivot
	# a soft follow (no jitter from the foot planting), tighter when aiming
	_pivot_s = _pivot_s.lerp(pivot, 1.0 - exp(-lerpf(lerpf(14.0, 30.0, aim_amount), 26.0, w) * delta))
	var side := lerpf(SIDE, SIDE_AIM, aim_amount) * _shoulder_s * (1.0 - w)
	var dist := lerpf(lerpf(DIST, DIST_AIM, aim_amount), DIST_VEHICLE + clampf(fast * 0.05, 0.0, 1.2), w) + extra_dist
	var shoulder_pt := _pivot_s + b.x * side
	var want := shoulder_pt + b.z * dist
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(_pivot_s, want)
	q.exclude = exclude
	q.collision_mask = 1 | DrivenPickup.CAMERA_ONLY
	var hit := space.intersect_ray(q)
	if not hit.is_empty():
		want = (hit["position"] as Vector3) + (_pivot_s - want).normalized() * 0.2
	var sh := Vector3.ZERO
	if _shake > 0.0:
		sh = Vector3(randf_range(-1, 1), randf_range(-1, 1), 0.0) * _shake * 0.06
		_shake = maxf(0.0, _shake - delta * 3.5)
	global_transform = Transform3D(b, want)
	camera.transform = Transform3D(Basis.from_euler(Vector3(sh.y * 0.5, sh.x * 0.5, 0.0)), Vector3.ZERO)
	_fov_v = lerpf(_fov_v, FOV_VEHICLE + clampf(fast * 0.5, 0.0, 9.0), 1.0 - exp(-3.0 * delta))
	camera.fov = lerpf(lerpf(FOV, FOV_AIM, aim_amount), _fov_v, w)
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
	var dead_man := Zombie.first_on(get_tree(), from, dir, 400.0 if ah.is_empty() else from.distance_to(ah["position"]))
	if not dead_man.is_empty() and float(dead_man["dist"]) > dist + 0.3:
		aim_point = dead_man["at"]
		aim_collider = dead_man["zombie"]

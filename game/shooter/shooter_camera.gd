class_name ShooterCamera
extends Node3D
## The player's camera: AGLS's rig (AglsCamera: pivot, lag, a rig for each
## stance and gait, the shoulder's swap; AglsCameraShake), its swept ball so
## that no wall comes between, the kick of a shot, and the lens. The aim point
## is the first thing under the screen's centre (the hero excluded).

var target: Node3D
var camera: Camera3D
var yaw := 0.0         # 0 = looking north (-Z); see flat_forward()
var pitch := -0.12
var aim_amount := 0.0
var shoulder := 1.0    # +1 right, -1 left
var aim_point := Vector3.ZERO
var aim_collider: Object = null
var exclude: Array[RID] = []

## What he does (the hero sets it): AGLS's director picks its rig by these.
var aiming := false
var stance := "stand"          # "crouch", "crawl"
var gait := 0                  # AglsMovement.Gait
var covering := false
var climbing := false
var middle := Vector3(0, 0.81, 0)     # half way between his head and the ground, in the model's frame
var half := 0.9                # his capsule's half height
var tight := 0.0               # 1 in a room (RoomLight.under)
## Extra pull-back (m) for review reels (tools/climb_reel.gd); 0 in play.
var extra_dist := 0.0
## Something else's picture (a film's own camera): this one only follows.
var lens_blur := true          # soft near him while he aims (Look)

var rig := AglsCamera.new()
var shakes := AglsCameraShake.new()
var _tight := 0.0
var _push := 0.0               # how much of the way to its place something keeps it back
var _push_v := 0.0
var _ball := SphereShape3D.new()
var _kick := Vector2.ZERO      # up, to the side (radians), and its speed: the shot's own
var _kick_v := Vector2.ZERO

## In a vehicle: behind it, over the middle, turning in behind the nose again
## when the mouse has been still for a while (AGLS's spring arm: 6 m behind a
## point 1.2 m back and 75 cm up; ours sits higher, over the cab).
var vehicle: Node3D
var _veh := 0.0
var _look_still := 99.0
var _car_pivot := Vector3.INF
var _fov_v := 58.0
const DIST_VEHICLE := 6.6
const FOV_VEHICLE := 58.0
## CollisionPushCameraNode: safe is a place 15 cm to his right and 65 cm over
## his middle; the way from there to the camera's place is swept with a ball.
const SAFE := Vector3(0.15, 0.65, 0.0)
const BALL := 0.12
const PULL := 10.0
## Under a roof nearer to him still, or doors and walls stand between.
const ROOM := Vector2(0.80, 0.80)
## A shot throws the view up by this much and it swings back (critically
## damped): measured in the reference, 1.4 degrees for its carbine, back in a
## quarter of a second. AGLS's own shake goes over it.
const KICK := 1.3
const KICK_BACK := 14.0


func _ready() -> void:
	_ball.radius = BALL
	camera = Camera3D.new()
	camera.fov = AglsCamera.LENS
	camera.near = 0.05
	add_child(camera)
	camera.make_current()
	top_level = true
	# moved in _process from the interpolated body: no second interpolation
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF


## Something struck him, or went off near him: AGLS's hit shake.
func shake(amount: float) -> void:
	shakes.play("hit", clampf(amount * 2.0, 0.2, 1.6))


## One of AGLS's shakes by its name (AglsCameraShake.S).
func jolt(what: String, much := 1.0) -> void:
	shakes.play(what, much)


## A shot of his own.
func kick(much := 1.0) -> void:
	# (the peak of a critically damped spring thrown off at speed v is v / (e w))
	var v := deg_to_rad(KICK) * much * exp(1.0) * KICK_BACK
	_kick_v += Vector2(v, v * randf_range(-0.35, 0.35))
	shakes.play("shot", 0.8)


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
	_tight = lerpf(_tight, tight, 1.0 - exp(-3.5 * delta))
	# his own rig
	var him := target.get_global_transform_interpolated()
	var at := him * middle
	if climbing:
		at = at.lerp(him.origin + Vector3.UP * half, 0.75)          # (BCN_PivotInitialPosition does so on a ledge)
	rig.tick(delta, AglsCamera.pick(aiming, stance, gait, covering), at, Vector2(yaw, pitch), shoulder > 0.0)
	var b := rig.basis()
	var hip := 1.0 - aim_amount
	var want := rig.place(lerpf(1.0, ROOM.x, _tight * hip), lerpf(1.0, ROOM.y, _tight * hip)) + b.z * extra_dist
	var from := him.origin + Vector3.UP * half + Basis(Vector3.UP, rig.yaw) * Vector3(SAFE.x * rig.swap, SAFE.y, 0.0)
	var w := smoothstep(0.0, 1.0, _veh)
	if vehicle:
		_car_pivot = vehicle.get_global_transform_interpolated() * Vector3(-0.2, 1.55, 0)
	if w > 0.0 and _car_pivot != Vector3.INF:
		want = want.lerp(_car_pivot + b.z * (DIST_VEHICLE + clampf(fast * 0.05, 0.0, 1.2)), w)
		from = from.lerp(_car_pivot, w)
	# a ball is swept from beside his head to the camera's place, and stops it
	# before what it meets: back at once, out again softly
	var space := get_world_3d().direct_space_state
	var bq := PhysicsShapeQueryParameters3D.new()
	bq.shape = _ball
	bq.transform = Transform3D(Basis(), from)
	bq.motion = want - from
	bq.exclude = exclude
	bq.collision_mask = 1 | DrivenPickup.CAMERA_ONLY
	var held := 1.0 - space.cast_motion(bq)[0]
	if held >= _push:
		_push = held
		_push_v = 0.0
	else:
		var q := AglsCamera.damp(_push, _push_v, held, PULL, delta)
		_push = maxf(q.x, held)
		_push_v = q.y
	want = from.lerp(want, 1.0 - _push)
	global_transform = Transform3D(b, want)
	shakes.tick(delta)
	var kx := AglsCamera.damp(_kick.x, _kick_v.x, 0.0, KICK_BACK, delta)
	var ky := AglsCamera.damp(_kick.y, _kick_v.y, 0.0, KICK_BACK, delta)
	_kick = Vector2(kx.x, ky.x)
	_kick_v = Vector2(kx.y, ky.y)
	camera.transform = Transform3D(Basis.from_euler(shakes.turn + Vector3(_kick.x, _kick.y, 0.0)), shakes.move * (1.0 - _push))
	_fov_v = lerpf(_fov_v, FOV_VEHICLE + clampf(fast * 0.5, 0.0, 9.0), 1.0 - exp(-3.0 * delta))
	camera.fov = lerpf(rig.lens, _fov_v, w) + shakes.lens
	_focus()
	# what the crosshair is on
	from = camera.global_position
	var dir := -camera.global_basis.z
	var dist := from.distance_to(him.origin + Vector3.UP * half * 1.6)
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


## While he aims, what is near the lens goes soft and what he aims at stays
## sharp (as in the reference); by the quality (Look).
func _focus() -> void:
	var a := camera.attributes as CameraAttributesPractical
	if a == null:
		return
	var much := aim_amount if lens_blur and _veh <= 0.0 else 0.0
	a.dof_blur_near_enabled = much > 0.02
	a.dof_blur_near_distance = 1.25
	a.dof_blur_near_transition = 0.85
	a.dof_blur_amount = 0.055 * much

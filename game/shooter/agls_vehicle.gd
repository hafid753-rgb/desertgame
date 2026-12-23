class_name AglsVehicle
extends RefCounted
## Getting into a vehicle, driving it and getting out: AGLS's
## BP_DynamicVehicleBase (TryStartEnteringCar, EnteringCarUpdate,
## CheckAndStartExitingCar, ExitingCarUpdate, ExitingCarFinish), decoded with
## tools/agls/study/kismet.py. He is drawn to the place beside the door; from
## there the clip's own curves carry his root to the seat, axis by axis
## (Functions_Library_01.ExtractedTransformsInterpolation), and swing the door.
## Seated he keeps the clip's last pose with ALSv2_DivingAdditive over it
## (AGLS_PlayerAnimBP, ShotRecoilAndVehicleLayer).

const ENTER := "agls_vehicle/ALSv2_Entering_PickupVehicle_OtherRoot"
const EXIT := "agls_vehicle/ALSv2_Exiting_PickupVehicle"
const SWAY := "agls_vehicle/ALSv2_DivingAdditive"
const SEATED := 4.23
const NEAR := 1.5             # m from the trigger beside the door
const FACING := 0.45          # and looking about at the seat
const LEAVE_KMH := 10.0
const APPROACH := 0.25
const TRIGGER := Vector3(-0.155, 0.79, -1.083)
## Ours, for our own door: how far his wrist and the last joints of his fingers
## stay from its skin (m) when he moves it, from inside (it is 5 cm thick) and
## from outside.
const HAND := {"LeftHand": [0.085, 0.04], "LeftThumbDistal": [0.065, 0.015], "LeftIndexDistal": [0.065, 0.015], "LeftMiddleDistal": [0.065, 0.015], "LeftRingDistal": [0.065, 0.015], "LeftLittleDistal": [0.065, 0.015]}

var hero: ShooterHero
var car: DrivenPickup
var phase := ""               # "", in, seat, out
var t := 0.0
var _a := Transform3D.IDENTITY      # where he starts from and goes to, in the car's frame
var _b := Transform3D.IDENTITY
var _open := 0.0             # the door, as the clip's curve has it
var _near: DrivenPickup
var _scan := 0.0


func _init(h: ShooterHero) -> void:
	hero = h


static func available() -> bool:
	return AglsLibrary.has_set("agls_vehicle")


func active() -> bool:
	return phase != ""


## The vehicle he could get into from here, or null (TryStartEnteringCar's
## conditions: on the ground, standing, not aiming, nothing under way).
func at_door() -> DrivenPickup:
	if hero.state != "MOVE" or hero.crouched or hero.crawling or hero.aim_w > 0.15 or not hero.is_on_floor() or hero.layer.equipping():
		return null
	for c: DrivenPickup in hero.get_tree().get_nodes_in_group("vehicles"):
		if c.driver != null or c.broken or c.global_basis.y.y < 0.8 or c.speed_kmh() > LEAVE_KMH:
			continue
		var me := hero.global_position + Vector3.UP * 0.9
		if me.distance_to(c.global_transform * TRIGGER) > NEAR:
			continue
		var to := c.seat_place().origin - hero.global_position
		to.y = 0.0
		if to.normalized().dot(-hero.global_basis.z) > FACING:
			return c
	return null


## For the prompt on the screen, a few times a second.
func prompt(delta: float) -> String:
	if phase == "seat":
		return ""
	_scan -= delta
	if _scan <= 0.0:
		_scan = 0.15
		_near = at_door()
	return "E   DRIVE" if _near and phase == "" else ""


func try_enter() -> bool:
	var c := at_door()
	if c == null:
		return false
	car = c
	phase = "in"
	t = 0.0
	hero.state = "DRIVE"
	hero.velocity = Vector3.ZERO
	hero._col.disabled = true
	_a = car.global_transform.affine_inverse() * hero.global_transform
	_b = _a
	if not hero.model.skel.skeleton_updated.is_connected(_fit_door):
		hero.model.skel.skeleton_updated.connect(_fit_door)
	if hero.model is AglsMan:
		(hero.model as AglsMan).next_blend = 0.25
	return true


func tick(delta: float) -> void:
	if car == null or not is_instance_valid(car):
		_done(hero.global_transform)
		return
	match phase:
		"in":
			t += delta
			_pose(ENTER, minf(t, SEATED))
			var start := car.global_transform.affine_inverse() * car.start_place()
			if t < APPROACH:
				# (his own height is kept: the place may be the kerb)
				var to := start
				to.origin.y = _a.origin.y
				_put(_a.interpolate_with(to, smoothstep(0.0, 1.0, t / APPROACH)))
			else:
				var from := start
				from.origin.y = _a.origin.y
				_put(_between(from, car.global_transform.affine_inverse() * car.seat_place(), ENTER, t))
			_open = _curve(ENTER, "modify_overlay_transform", t)
			car.set_door(_open)
			_door_sounds(ENTER, delta)
			if t >= SEATED:
				phase = "seat"
				t = 0.0
				car.set_door(0.0)
				car.board(hero)
		"seat":
			t += delta
			_pose(ENTER, SEATED)
			_put(car.global_transform.affine_inverse() * car.seat_place())
			var mv: Vector2 = hero.ctl["move"]
			car.throttle = clampf(mv.y, -1.0, 1.0)
			car.steer_in = clampf(mv.x, -1.0, 1.0)
			car.hand = bool(hero.ctl.get("jump", false))
			car.fast = bool(hero.ctl.get("sprint", false))
			if hero._pressed("light"):
				car.toggle_lights()
			if hero._pressed("cover"):
				_try_leave()
		"out":
			t += delta
			var clip_end := hero._clip_length(EXIT)
			_pose(EXIT, minf(t, clip_end))
			_put(_between(_a, _b, EXIT, t))
			_open = _curve(EXIT, "modify_overlay_transform", t)
			car.set_door(_open)
			_door_sounds(EXIT, delta)
			if t >= clip_end - 0.25:
				car.set_door(0.0)
				_done(car.global_transform * _b)


## CheckAndStartExitingCar: slower than 10 km/h, ground to stand on beside the
## door (tried in four steps, 60 cm forward) and room for him there.
func _try_leave() -> void:
	if car.speed_kmh() > LEAVE_KMH:
		return
	var space := hero.get_world_3d().direct_space_state
	for i in 4:
		var p := car.start_place()
		p.origin += car.global_basis.x * (0.6 * i / 3.0)
		var q := PhysicsRayQueryParameters3D.create(p.origin + Vector3.UP * 0.9, p.origin + Vector3.DOWN * 0.9, 1)
		q.exclude = [car.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit["normal"] as Vector3).y < 0.7:
			continue
		p.origin.y = (hit["position"] as Vector3).y
		if not _room(p.origin):
			continue
		var f := -p.basis.z
		f.y = 0.0
		p.basis = Basis.looking_at(f.normalized(), Vector3.UP)
		var inv := car.global_transform.affine_inverse()
		_a = inv * car.seat_place()
		_b = inv * p
		phase = "out"
		t = 0.0
		car.leave()
		return
	hero.no_room.emit()


func _room(p: Vector3) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = ShooterHero.RADIUS * 0.98
	sh.height = ShooterHero.HALF_HEIGHT * 2.0 * 0.9
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * (ShooterHero.HALF_HEIGHT + 0.06))
	q.collision_mask = 1 | 4
	q.exclude = [car.get_rid(), hero.get_rid()]
	return hero.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _done(at: Transform3D) -> void:
	phase = ""
	if hero.model.skel.skeleton_updated.is_connected(_fit_door):
		hero.model.skel.skeleton_updated.disconnect(_fit_door)
	var f := -at.basis.z
	f.y = 0.0
	hero.global_transform = Transform3D(Basis.looking_at(f.normalized() if f.length() > 0.01 else Vector3.FORWARD, Vector3.UP), at.origin)
	hero._col.disabled = false
	hero.velocity = Vector3.ZERO
	hero.state = "MOVE"
	hero._face_yaw = hero.rotation.y
	hero.movement.target_yaw = hero._face_yaw
	hero.model.clip_override = ""
	hero.model.clip_time = -1.0
	if hero.model is AglsMan:
		(hero.model as AglsMan).next_blend = 0.25
	car = null


## Killed at the wheel: he lies beside the door.
func drop_out() -> void:
	if phase == "":
		return
	var at := car.start_place()
	if car.driver == hero:
		car.leave()
	car.set_door(1.0)
	_done(at)
	hero.state = "DEAD"


## The two ends, joined as the clip's curves say: along his own first facing by
## Extract_Root-Loc_Y, sideways by _X, up by _Z, turning by Extract_Root-Rot_Yaw.
func _between(a: Transform3D, b: Transform3D, clip: String, at: float) -> Transform3D:
	var fr := a.basis.orthonormalized()
	var la := fr.inverse() * a.origin
	var lb := fr.inverse() * b.origin
	var l := Vector3(lerpf(la.x, lb.x, _curve(clip, "extract_root-loc_x", at)), lerpf(la.y, lb.y, _curve(clip, "extract_root-loc_z", at)), lerpf(la.z, lb.z, _curve(clip, "extract_root-loc_y", at)))
	var q := a.basis.get_rotation_quaternion().slerp(b.basis.get_rotation_quaternion(), clampf(_curve(clip, "extract_root-rot_yaw", at), 0.0, 1.0))
	return Transform3D(Basis(q), fr * l)


func _put(local: Transform3D) -> void:
	hero.global_transform = car.global_transform * local
	hero._face_yaw = hero.global_rotation.y


func _curve(clip: String, c: String, at: float) -> float:
	return AglsLibrary.curve_ci(clip, c, at * 30.0)


func _pose(clip: String, at: float) -> void:
	hero.model.clip_override = clip
	hero.model.clip_time = at


## Our door is not AGLS's: where he pushes or pulls it, it keeps to the drawn
## hand, up to 20 degrees before or behind the clip's curve, or his fingers come
## through it.
func _fit_door() -> void:
	var inside := (phase == "in" and t > 2.15) or (phase == "out" and t < 2.0)
	if car == null or not (inside or (phase == "out" and t > 3.2)):
		return
	var sk: Skeleton3D = hero.model.skel
	var to_car := car.global_transform.affine_inverse() * sk.global_transform
	var full := deg_to_rad(DrivenPickup.DOOR_OPEN)
	var curve := _open * full
	var open := curve
	for b in HAND:
		var i := sk.find_bone(b)
		if i < 0:
			continue
		var h := to_car * sk.get_bone_global_pose(i).origin
		var from := Vector2(DrivenPickup.HINGE.x - h.x, DrivenPickup.HINGE.z - h.z)      # back along the shut door, out from it
		var r := maxf(from.length(), 0.3)
		if inside:
			open = maxf(open, from.angle() + asin(float(HAND[b][0]) / r))
		else:
			open = minf(open, from.angle() - asin(float(HAND[b][1]) / r))
	car.set_door(clampf(open, maxf(curve - 0.35, 0.0), minf(curve + 0.35, full * 1.2)) / full)


## The door is heard when it starts to open and when it is shut.
func _door_sounds(clip: String, delta: float) -> void:
	var now := _curve(clip, "modify_overlay_transform", t)
	var was := _curve(clip, "modify_overlay_transform", maxf(t - delta, 0.0))
	var at := car.global_transform * Vector3(0.1, 0.9, -0.85)
	if was <= 0.02 and now > 0.02:
		ShooterFx.sound("door_open", at, 2.0)
	elif was > 0.03 and now <= 0.03:
		ShooterFx.sound("door_shut", at, 4.0)


## How far his hands are on the wheel (ours): from when he reaches for it.
func hands_on() -> float:
	match phase:
		"in":
			return smoothstep(3.75, SEATED, t)
		"seat":
			return 1.0
		"out":
			return 1.0 - smoothstep(0.15, 0.55, t)
	return 0.0


## Inside, the slung weapons are out of sight.
func guns_hidden() -> bool:
	return phase == "seat" or (phase == "in" and t > 2.9) or (phase == "out" and t < 1.5)

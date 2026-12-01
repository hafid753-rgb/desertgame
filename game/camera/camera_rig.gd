class_name CameraRig
extends Node3D
## Third-person orbit camera with Z-target style lock-on.
## Free: swipe / mouse (right button) / right stick orbits the player.
## Locked: yaw swings behind the player toward the target and frames both.

const TOUCH_SENS := 0.0055
const STICK_RATE := 2.6
const MIN_PITCH := -1.05
const MAX_PITCH := 0.30

var follow: Node3D
var lock_target: Node3D
var camera: Camera3D
var yaw: float = 0.0
## Closer and lower than before (owner: "everything feels small"): the
## character fills ~40% of a phone screen instead of under a quarter.
var pitch: float = -0.24
var distance: float = 3.6
var height: float = 1.15
var focus: Vector3 = Vector3.ZERO
var _current_distance: float = 3.6
## Trauma model (Eiserloh, GDC 2016 "Juicing Your Cameras With Math"):
## hits ADD trauma (0..1), it decays linearly, the visible shake is trauma²
## so small hits barely move the frame and big ones land hard. Offsets come
## from smooth noise sampled over time, not per-frame random, so the shake
## reads as a jolt instead of jitter. Rotation (incl. roll) carries most of it.
var _shake: float = 0.0
var _combat_extra: float = 0.0
## Speed feel (surf): the lens widens with speed and the camera drops back a
## little when the boy accelerates and catches up when he slows; it reads
## acceleration without any shake.
const BASE_FOV := 55.0
var _cam_v_prev := Vector3.INF
var _cam_acc := 0.0
var _speed_lag := 0.0
const CROWD_RADIUS := 8.0
var _shake_t: float = 0.0
var _noise := FastNoiseLite.new()
const SHAKE_DECAY := 1.6        # trauma per second
const SHAKE_FREQ := 22.0        # noise samples per second
const SHAKE_MAX_ANGLE := 0.07   # rad at full trauma
const SHAKE_MAX_OFFSET := 0.18  # m at full trauma


## Owner: no camera shake. Hits sell through hitstop, flashes, sparks and
## sound instead. The trauma model stays in place behind this switch.
var shake_enabled := false
var speed_blur: SpeedBlur
var _flick_armed := true
var _swipe_acc := 0.0
## blur ramps in between these speeds (m/s): a run (~6) stays sharp, the
## surf at 30 km/h starts streaking, 120 km/h is the full shutter
const BLUR_FROM := 8.0
const BLUR_FULL := 30.0


func shake(amount: float) -> void:
	if not shake_enabled:
		return
	_shake = clampf(_shake + amount, 0.0, 1.0)


func _ready() -> void:
	_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_noise.frequency = 1.0
	top_level = true
	camera = Camera3D.new()
	camera.fov = 55.0
	camera.near = 0.1
	camera.far = 250.0
	add_child(camera)
	camera.current = true
	# speed blur: a shutter on the HDR buffer, driven by the boy's speed
	speed_blur = SpeedBlur.new()
	var comp := Compositor.new()
	comp.compositor_effects = [speed_blur]
	camera.compositor = comp
	if follow:
		focus = follow.global_position + Vector3(0, height, 0)


func _process(delta: float) -> void:
	if follow == null:
		return
	var look := GameInput.consume_look()
	var stick := GameInput.get_look_stick()
	var locked := lock_target != null and is_instance_valid(lock_target)
	var player_pos := follow.get_global_transform_interpolated().origin

	if locked:
		var to := Combat.flat(lock_target.global_position - player_pos)
		if to.length() > 0.3:
			yaw = lerp_angle(yaw, Combat.yaw_for(to), 1.0 - exp(-7.0 * delta))
		pitch = lerpf(pitch, -0.32, 1.0 - exp(-4.0 * delta))
		pitch -= look.y * TOUCH_SENS * 0.3
		# switch target: a flick of the camera stick or a sideways swipe
		# picks the next enemy on that side of the screen
		var flick := 0.0
		if absf(stick.x) > 0.8 and _flick_armed:
			flick = signf(stick.x)
			_flick_armed = false
		elif absf(stick.x) < 0.3:
			_flick_armed = true
		_swipe_acc += look.x
		if absf(_swipe_acc) > 70.0:
			flick = signf(_swipe_acc)
			_swipe_acc = 0.0
		_swipe_acc = move_toward(_swipe_acc, 0.0, 120.0 * delta)
		if flick != 0.0 and follow.has_method("switch_target"):
			follow.switch_target(flick)
	else:
		yaw -= look.x * TOUCH_SENS + stick.x * STICK_RATE * delta
		pitch -= look.y * TOUCH_SENS + stick.y * STICK_RATE * 0.6 * delta
	pitch = clampf(pitch, MIN_PITCH, MAX_PITCH)

	focus = focus.lerp(player_pos + Vector3(0, height, 0), 1.0 - exp(-14.0 * delta))
	var basis := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	# combat framing (God of War): pull back for a pack, a touch closer
	# than the old lock offset for a one-on-one duel
	var crowd := 0
	if follow:
		for jn in get_tree().get_nodes_in_group("jinn"):
			if not jn.is_dead() and Combat.flat(jn.global_position - follow.global_position).length() < CROWD_RADIUS:
				crowd += 1
	var want_extra := 1.6 if crowd >= 3 else (0.6 if locked else (0.5 if crowd >= 2 else 0.0))
	_combat_extra = lerpf(_combat_extra, want_extra, 1.0 - exp(-2.0 * delta))
	var spd := 0.0
	var a_fwd := 0.0
	if follow is CharacterBody3D:
		var fv := Combat.flat((follow as CharacterBody3D).velocity)
		spd = fv.length()
		if _cam_v_prev != Vector3.INF and delta > 0.0 and spd > 0.5:
			a_fwd = (fv - _cam_v_prev).dot(fv / spd) / delta
		_cam_v_prev = fv
	_cam_acc = lerpf(_cam_acc, clampf(a_fwd, -15.0, 15.0), 1.0 - exp(-4.0 * delta))
	_speed_lag = lerpf(_speed_lag, clampf(_cam_acc * 0.09, -0.35, 0.7), 1.0 - exp(-3.0 * delta))
	if speed_blur and delta > 0.0:
		speed_blur.set_speed(smoothstep(BLUR_FROM, BLUR_FULL, spd), 1.0 / delta)
	camera.fov = lerpf(camera.fov, BASE_FOV + clampf((spd - 5.0) * 0.75, 0.0, 13.0), 1.0 - exp(-2.5 * delta))
	var dist := distance + _combat_extra + _speed_lag
	var desired := focus + basis * Vector3(0.0, 0.0, dist)

	# Pull in when a wall is between the player and the camera.
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(focus, desired, Combat.LAYER_WORLD)
	var hit := space.intersect_ray(q)
	var target_dist := dist
	if not hit.is_empty():
		target_dist = maxf(0.8, focus.distance_to(hit["position"]) - 0.3)
	_current_distance = lerpf(_current_distance, target_dist, 1.0 - exp(-(25.0 if target_dist < _current_distance else 5.0) * delta))
	camera.global_position = focus + basis * Vector3(0.0, 0.0, _current_distance)

	var look_at_point := focus
	if locked:
		look_at_point = focus.lerp(lock_target.global_position + Vector3(0, 1.1, 0), 0.35)
	if camera.global_position.distance_to(look_at_point) > 0.01:
		camera.look_at(look_at_point, Vector3.UP)
	if _shake > 0.001:
		var s := _shake * _shake
		_shake_t += delta * SHAKE_FREQ
		var n := func(ch: int) -> float: return _noise.get_noise_2d(_shake_t, ch * 97.0)
		camera.rotate_object_local(Vector3.RIGHT, n.call(0) * s * SHAKE_MAX_ANGLE)
		camera.rotate_object_local(Vector3.UP, n.call(1) * s * SHAKE_MAX_ANGLE)
		camera.rotate_object_local(Vector3.FORWARD, n.call(2) * s * SHAKE_MAX_ANGLE * 0.8)
		camera.global_position += camera.global_basis * Vector3(n.call(3), n.call(4), 0) * s * SHAKE_MAX_OFFSET
		_shake = maxf(0.0, _shake - delta * SHAKE_DECAY)

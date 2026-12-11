class_name ShooterHero
extends CharacterBody3D
## A Mauritanian man (AglsMan) with AGLS's AK-47, cover and rifle animations.
##
## Keyboard and mouse: WASD move, mouse look, right button aim, left button
## fire, Space take/leave cover, R reload, Shift sprint, Tab swap shoulder.
## A demo or a test drives the same `ctl` dictionary (autopilot = true).
##
## AGLS parts: the cover component (AglsCover, a port of Cpp_CoverSystemV2),
## the Rifle overlay state (AglsRifleLayer: AGLS's rifle pose / aim sweep
## clips, ALS v4 aiming values, hand_RifleSocket), AGLS's cover, reload and
## shot-recoil clips. Base locomotion is the boy's own (BoyModel).

signal shot(hit: bool, killed: bool, headshot: bool)
signal hurt(amount: float)
signal died

const RUN := 3.75     # AGLS MovementPreset_Relaxed run (fwd)
const SPRINT := 5.0   # AGLS sprint (fwd)
const COVER_SPEED_LOW := 1.3
const COVER_SPEED_HIGH := 1.7
const GRAVITY := 18.0
const FIRE_INTERVAL := 0.11
const DAMAGE := 34.0
const HEAD_DAMAGE := 100.0
const RADIUS := 0.3
const HALF_HEIGHT := 0.85
const LOW_WALL := 1.35
const RELOAD_CLIP := "agls_rifle/ALSP2_Reloading_Rifle_AK47"
const RECOIL_CLIP := "agls_rifle/ALS_Props_Rifle_AK-47_ShotRecoil_Normal"
const COVER_CLIPS := {
	"low_idle": "agls_cover/MM_Cover_Crouch_Idle_%s",
	"low_move": "agls_cover/MM_Cover_Crouch_Walk_%s",
	"high_idle": "agls_cover/MM_Cover_Stand_Idle_%s",
	"high_move": "agls_cover/MM_Cover_Stand_Walk_Loop_%s",
	"high_aim": "agls_cover/MM_Cover_Aiming_Stand_%s_Rifle_01",
}

var cam: ShooterCamera
var enemies: Array = []
var model: BoyModel
var rifle: Rifle
var layer: AglsRifleLayer
var hands: AglsRifleLayer
var cover: AglsCover
var climbing: AglsClimbing
var traversal: AglsTraversal

var ctl := {"move": Vector2.ZERO, "look": Vector2.ZERO, "aim": false, "fire": false, "cover": false,
	"reload": false, "sprint": false, "swap": false}
var autopilot := false
var state := "MOVE"           # MOVE, COVER, CLIMB (ledges, traversal), ROLL, DEAD
var health := 100.0
var ammo := Rifle.MAG_SIZE
var reserve := 150
var dead := false
var kills := 0
var shots_fired := 0
var shots_hit := 0
var aim_w := 0.0
var cover_normal := Vector3.ZERO
var cover_low := false
var cover_side := "R"         # AGLS LeftSideCover: which way he looks along the wall
var cover_edge := 0           # +1 / -1: the wall ends on that side (facing it)
var _cover_wall := {}
var _cover_moving := false
var _peek := 0.0
var _crouch := 0.0            # 0..1 crouched (cover); the camera drops with it
var _fire_cd := 0.0
var _reload_t := -1.0
var _spread := 0.0
var _since_hurt := 99.0
var _prev := {}
var _away_t := 0.0
var _face_yaw := 0.0
## What the controls ask for (AGLS motion matching's trajectory goal).
var _want_vel := Vector3.ZERO
var _want_yaw := 0.0
var _accel := 14.0
var movement := AglsMovement.new()
## AGLS rifle overlay state machine (ALS_OverlayState_Rifle transitions):
## Relaxed -> Aiming when the rotation mode is Aiming; Aiming -> Ready when it
## isn't; Ready -> Relaxed after 3 s once Enable_Transition is 1 (standing) or
## speed > 10 cm/s, or at once when sprinting or in the air.
enum RifleState { RELAXED, READY, AIMING }
const RIFLE_STATE_BLEND := 0.2      # UE state machine default crossfade
var _rifle_state := RifleState.RELAXED
var _rifle_state_t := 0.0
var _rifle_state_init := false
var _reload_time := 3.0
var _roll := {}
var _taps := {}               # key -> last press time (double-tap rolls)
var _roll_windows := {}
var _air_t := 0.0
var _act_w := 0.0             # 0 normal, 1 climbing / rolling: the rifle layers fade by it
var _ground_w := 1.0          # the leg layers ease back in after a move
var _fade_overlay: PoseFade   # PoseFade pairs: fading by influence would strip
var _fade_hands: PoseFade     # the earlier modifiers (BoyInertia) mid-fade
var _fade_ground: PoseFade
var _sling_xf := Transform3D.IDENTITY   # the slung rifle, from the drawn pose
## A second BoyInertia at the END of the modifier stack: the layers after the
## first one switch on and off by state (foot plant and leg IK when a move
## starts or the feet leave the ground); this one carries the difference
## across such a switch and lets it settle, as the first does for clips.
var _post_inertia: BoyInertia
var _was := {}


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HALF_HEIGHT * 2.0
	col.shape = cap
	col.position.y = HALF_HEIGHT
	add_child(col)
	# a Mauritanian man in a T-shirt, AGLS animation only (AglsMan)
	model = AglsMan.new()
	(model as AglsMan).mm_v2 = true
	add_child(model)
	model.build()
	rifle = Rifle.new()
	model.add_child(rifle)
	rifle.top_level = true
	var l := AglsRifleLayer.equip(model, rifle)
	layer = l[0]
	hands = l[1]
	_fade_overlay = PoseFade.bracket(model.skel, layer, layer)
	_fade_hands = PoseFade.bracket(model.skel, hands, hands)
	_fade_ground = PoseFade.bracket(model.skel, model._plant, model.foot_keep)
	model.skel.skeleton_updated.connect(_on_pose)
	_post_inertia = BoyInertia.new()
	_post_inertia.name = "PostInertia"
	model.skel.add_child(_post_inertia)
	# before the blade tracker, which must stay last
	for c in model.skel.get_children():
		if c.get_script() and c.get_script().get_global_name() == "BladeTracker":
			model.skel.move_child(_post_inertia, c.get_index())
	model.finish_stack()
	if model.anim.has_animation(RELOAD_CLIP):
		_reload_time = model.anim.get_animation(RELOAD_CLIP).length
	cover = AglsCover.new(self, RADIUS, HALF_HEIGHT)
	climbing = AglsClimbing.new(self, model)
	traversal = AglsTraversal.new(self, RADIUS, HALF_HEIGHT)
	_face_yaw = rotation.y
	if cam:
		cam.exclude = [get_rid()]
	if not autopilot and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The takouba rides the back with its hilt over the LEFT shoulder: the
## right one is the rifle's (and the camera's).
func _unhandled_input(e: InputEvent) -> void:
	if autopilot:
		return
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		cam.add_look((e as InputEventMouseMotion).relative * 0.0022)
	if e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _read_input() -> void:
	var mv := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_W)) - float(Input.is_key_pressed(KEY_S)))
	ctl["move"] = mv.limit_length(1.0)
	ctl["aim"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)
	ctl["fire"] = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	# AGLS's keys: Space jumps / climbs / vaults, Left Alt (stance) lets go of a
	# ledge or drops onto one, E (interact) takes cover; a double-tap rolls
	ctl["cover"] = Input.is_key_pressed(KEY_E)
	ctl["jump"] = Input.is_key_pressed(KEY_SPACE)
	ctl["drop"] = Input.is_key_pressed(KEY_ALT)
	var now := Time.get_ticks_msec() / 1000.0
	ctl["roll"] = Vector2.ZERO
	for k in [[KEY_W, Vector2(0, 1)], [KEY_S, Vector2(0, -1)], [KEY_A, Vector2(-1, 0)], [KEY_D, Vector2(1, 0)]]:
		var down := Input.is_key_pressed(k[0])
		var was: bool = _taps.get(str(k[0]) + "_down", false)
		if down and not was:
			if now - float(_taps.get(k[0], -9.0)) < 0.28:
				ctl["roll"] = k[1]
			_taps[k[0]] = now
		_taps[str(k[0]) + "_down"] = down
	ctl["reload"] = Input.is_key_pressed(KEY_R)
	ctl["sprint"] = Input.is_key_pressed(KEY_SHIFT)
	ctl["swap"] = Input.is_key_pressed(KEY_TAB)


func _pressed(k: String) -> bool:
	return bool(ctl.get(k, false)) and not bool(_prev.get(k, false))


func _physics_process(delta: float) -> void:
	if cam == null:
		return
	if not autopilot:
		_read_input()
	var look: Vector2 = ctl.get("look", Vector2.ZERO)
	if look != Vector2.ZERO:
		cam.add_look(look)
		if autopilot:
			ctl["look"] = Vector2.ZERO
	_since_hurt += delta
	if not dead and _since_hurt > 4.0:
		health = minf(100.0, health + 22.0 * delta)
	if dead:
		velocity.x = 0.0
		velocity.z = 0.0
		velocity.y -= GRAVITY * delta
		move_and_slide()
		_animate(delta)
		_prev = ctl.duplicate()
		return
	if _pressed("swap"):
		cam.shoulder = -cam.shoulder
	var want_aim := bool(ctl["aim"]) or bool(ctl["fire"])
	# raising the aim waits on the rifle coming back round from the back
	# after a climb or a roll (the grip would swing between relaxed and aimed)
	var raise_rate := lerpf(7.0, 2.5, smoothstep(0.0, 1.0, _act_w))
	aim_w = move_toward(aim_w, 1.0 if want_aim and _reload_t < 0.0 else 0.0, delta * (raise_rate if want_aim else 5.0))
	cam.aim_amount = smoothstep(0.0, 1.0, aim_w)
	if state in ["CLIMB", "ROLL"]:
		aim_w = 0.0
		cam.aim_amount = 0.0
	if _pressed("cover") and state in ["MOVE", "COVER"]:
		if state == "COVER":
			_leave_cover()
		else:
			_try_cover()
	if state == "MOVE":
		var roll: Vector2 = ctl.get("roll", Vector2.ZERO)
		if roll != Vector2.ZERO and is_on_floor():
			_start_roll(roll)
		elif _pressed("jump"):
			_jump()
		elif _pressed("drop") and is_on_floor() and climbing.try_drop_to_ledge():
			state = "CLIMB"
		elif not is_on_floor() and _air_t > 0.12 and climbing.try_grab_in_air(_cam_basis_move() if _cam_basis_move().length() > 0.3 else -global_basis.z):
			state = "CLIMB"
	match state:
		"MOVE":
			_move(delta)
		"COVER":
			_cover(delta)
		"CLIMB":
			_climb(delta)
		"ROLL":
			_roll_tick(delta)
	if state not in ["CLIMB", "ROLL"]:
		_weapon(delta)
	_animate(delta)
	_prev = ctl.duplicate()


## Space: an AGLS traversal action if the obstacle ahead fits one, else a
## ledge to jump up and hang from, else a plain jump.
func _jump() -> void:
	if not is_on_floor():
		return
	var dir := _cam_basis_move()
	if dir.length() < 0.3:
		dir = -global_basis.z
	var r := traversal.check(dir)
	if r["valid"] and int(r.get("action", 0)) != 0:
		var p := traversal.plan(r)
		if not p.is_empty():
			rotation.y = atan2(-(r["into"] as Vector3).x, -(r["into"] as Vector3).z)
			climbing._start(p["clip"], p["to"], "")
			state = "CLIMB"
			return
	var keep := rotation.y
	rotation.y = atan2(-dir.x, -dir.z)
	if climbing.try_grab_from_ground():
		state = "CLIMB"
		return
	rotation.y = keep
	velocity.y = 4.8


func _climb(delta: float) -> void:
	var mv: Vector2 = ctl["move"]
	climbing.tick(delta, Vector2(mv.y, mv.x), _pressed("jump"), _pressed("drop"), cam.flat_forward())
	if not climbing.active():
		state = "MOVE"
		_face_yaw = rotation.y
		velocity = Vector3(velocity.x, 0.0, velocity.z)


## The roll's own window of a GASP roll clip: where the hips drop (the clips
## carry a run in and out for motion matching).
func _roll_window(clip: String) -> Vector2:
	if _roll_windows.has(clip):
		return _roll_windows[clip]
	var a := model.anim.get_animation(clip)
	var hip := -1
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D and str(a.track_get_path(i).get_concatenated_subnames()) == "Hips":
			hip = i
	var w := Vector2(0.0, a.length)
	if hip >= 0:
		var top := a.position_track_interpolate(hip, 0.0).y
		var t0 := -1.0
		var t1 := -1.0
		var t := 0.0
		while t <= a.length:
			if a.position_track_interpolate(hip, t).y < top * 0.7:
				if t0 < 0.0:
					t0 = t
				t1 = t
			t += 1.0 / 30.0
		if t0 >= 0.0:
			w = Vector2(maxf(0.0, t0 - 0.25), minf(a.length, t1 + 0.3))
	_roll_windows[clip] = w
	return w


## A double-tap: AGLS's GASP rolls. Aiming, he rolls that way still facing
## the aim (the directional clip); otherwise he turns and rolls forward.
func _start_roll(input: Vector2) -> void:
	var f := cam.flat_forward()
	var r := f.cross(Vector3.UP)
	var world := (f * input.y + r * input.x).normalized()
	var clip := "agls_react/MM_Neutral_Roll_Run_F"
	if aim_w > 0.15 or bool(ctl["aim"]):
		var local := global_basis.inverse() * world
		var ang := rad_to_deg(atan2(local.x, -local.z))      # 0 ahead, +90 right
		if absf(ang) < 25.0:
			clip = "agls_react/MM_Neutral_Roll_Run_F"
		elif ang >= 25.0 and ang < 70.0:
			clip = "agls_react/MM_Neutral_Roll_Run_FR"
		elif ang <= -25.0 and ang > -70.0:
			clip = "agls_react/MM_Neutral_Roll_Run_FL"
		elif ang >= 70.0 and ang < 135.0:
			clip = "agls_react/MM_Neutral_Roll_Run_RL"
		elif ang <= -70.0 and ang > -135.0:
			clip = "agls_react/MM_Neutral_Roll_Run_LL"
		else:
			clip = "agls_react/MM_Neutral_Roll_Run_B"
	else:
		rotation.y = atan2(-world.x, -world.z)
		_face_yaw = rotation.y
	if model.anim.get_animation(clip) == null:
		return
	var w := _roll_window(clip)
	_roll = {"clip": clip, "t": w.x, "end": w.y}
	climbing.last = clip.get_file()
	state = "ROLL"


func _roll_tick(delta: float) -> void:
	var t0: float = _roll["t"]
	var t1 := minf(t0 + delta, float(_roll["end"]))
	var d := climbing.root_at(_roll["clip"], t1) - climbing.root_at(_roll["clip"], t0)
	var world := global_basis * d
	velocity.x = world.x / maxf(delta, 0.001)
	velocity.z = world.z / maxf(delta, 0.001)
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_roll["t"] = t1
	model.clip_override = _roll["clip"]
	model.clip_time = t1
	if t1 >= float(_roll["end"]) - 0.0001:
		state = "MOVE"
		model.clip_override = ""
		model.clip_time = -1.0
		var keep := Vector2(velocity.x, velocity.z).normalized() * minf(Vector2(velocity.x, velocity.z).length(), RUN)
		velocity = Vector3(keep.x, 0.0, keep.y)


func _rifle_overlay_state(delta: float, speed: float, info: Dictionary) -> void:
	_rifle_state_t += delta
	var aiming_mode := movement.rotation_mode == AglsMovement.Mode.AIMING
	var next := _rifle_state
	match _rifle_state:
		RifleState.RELAXED:
			if aiming_mode:
				next = RifleState.AIMING
		RifleState.AIMING:
			if not aiming_mode:
				next = RifleState.READY
		RifleState.READY:
			var am := model as AglsMan
			var enable_transition := 1.0
			if am and am.stack and am.stack.active:
				enable_transition = am.stack.curve("enable_transition")
			if aiming_mode:
				next = RifleState.AIMING
			elif info.get("sprinting", false) or info.get("state", "MOVE") == "AIR":
				next = RifleState.RELAXED
			elif _rifle_state_t > 3.0 and (enable_transition >= 0.999 or speed > 0.1):
				next = RifleState.RELAXED
	if next != _rifle_state:
		_rifle_state = next
		_rifle_state_t = 0.0


func _cam_basis_move() -> Vector3:
	var mv: Vector2 = ctl["move"]
	var f := cam.flat_forward()
	var r := f.cross(Vector3.UP)
	return (f * mv.y + r * mv.x)


func _move(delta: float) -> void:
	var dir := _cam_basis_move().limit_length(1.0)
	var aiming := aim_w > 0.15 or bool(ctl["aim"])
	var cam_yaw := AglsMovement.yaw_of(cam.flat_forward())
	movement.rotation_mode = AglsMovement.Mode.AIMING if aiming else AglsMovement.Mode.VELOCITY
	movement.desired_gait = AglsMovement.Gait.SPRINT if bool(ctl["sprint"]) else AglsMovement.Gait.RUN
	var am := model as AglsMan
	var mods := am.curve_mods() if am else {}
	# AGLS: MovementParamsControl tick, then the CMC (spec 4.1)
	movement.tick(delta, velocity, dir, _face_yaw, cam_yaw, is_on_floor(), mods)
	var hv := movement.calc_velocity(velocity, dir, delta)
	velocity.x = hv.x
	velocity.z = hv.z
	_want_vel = dir * movement.max_speed
	_want_yaw = cam_yaw if aiming else (AglsMovement.yaw_of(dir) if dir.length() > 0.1 else _face_yaw)
	_accel = movement.max_accel
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
		_air_t = 0.0
	else:
		velocity.y -= GRAVITY * delta
		_air_t += delta
	move_and_slide()
	# AGLS grounded rotation (spec 4.2)
	var mesh_yaw := _face_yaw
	if am and am.core and not is_nan(am.core.mesh_yaw):
		mesh_yaw = am.core.mesh_yaw
	elif am and am.mm:
		mesh_yaw = _face_yaw + am.mm.yaw_offset
	_face_yaw = movement.update_rotation(delta, _face_yaw, velocity, dir, cam_yaw,
			Vector2(velocity.x, velocity.z).length() > 0.01, mesh_yaw)
	rotation.y = _face_yaw
	_crouch = move_toward(_crouch, 0.0, delta * 3.0)
	_peek = move_toward(_peek, 0.0, delta * 3.0)


## AGLS TryStartCoverSystemC along the way he faces: moving, that is the
## way he runs; standing, he turns to the camera's line first.
func _try_cover() -> bool:
	var dir := _cam_basis_move()
	if dir.length() < 0.3:
		dir = cam.flat_forward()
	rotation.y = atan2(-dir.x, -dir.z)
	var wall := cover.try_start()
	if wall.is_empty():
		rotation.y = _face_yaw
		return false
	_face_yaw = rotation.y
	cover_normal = Vector3(cover.cached_wall_normal.x, 0, cover.cached_wall_normal.z).normalized()
	cover_low = _wall_height(wall["position"]) < LOW_WALL
	# AGLS LeftSideCover: the side the camera looks along the wall
	var right := AglsCover.right_of(AglsCover.normal_to_vector(cover_normal))
	cover_side = "R" if cam.flat_forward().dot(right) >= 0.0 else "L"
	state = "COVER"
	_away_t = 0.0
	return true


func _leave_cover() -> void:
	state = "MOVE"
	cover_edge = 0
	_cover_moving = false
	model.clip_override = ""


## Top of the wall above a point on its face (a ray down from above).
func _wall_height(p: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var top := p + AglsCover.normal_to_vector(cover_normal) * 0.25 + Vector3.UP * 4.0
	var q := PhysicsRayQueryParameters3D.create(top, top + Vector3.DOWN * 6.0)
	q.exclude = [get_rid()]
	q.collision_mask = 1
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return (hit["position"] as Vector3).y - global_position.y


func _cover(delta: float) -> void:
	var aiming := aim_w > 0.15
	# Axis2d relative to the body (facing the wall): x toward it, y right
	var dir := _cam_basis_move()
	var fwd := -global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var right := fwd.cross(Vector3.UP)
	cover.axis = Vector2(dir.dot(fwd), dir.dot(right))
	if aiming:
		cover.axis = Vector2.ZERO
	# pulling away from the wall for a moment leaves it (AGLS: Axis2d.X < 0)
	if cover.axis.x < -0.7:
		_away_t += delta
		if _away_t > 0.2:
			_leave_cover()
			return
	else:
		_away_t = 0.0
	if not aiming:
		_cover_wall = cover.move_to_wall(1.0, delta)
		if _cover_wall.is_empty():
			_leave_cover()
			return
		cover_normal = Vector3(cover.cached_wall_normal.x, 0, cover.cached_wall_normal.z).normalized()
		_face_yaw = rotation.y
	# sliding along the wall (AGLS CheckCanStartMoveC)
	var res := cover.check_can_start_move(_cover_wall)
	var can_move: bool = res[0]
	var desired: float = res[1]
	_cover_moving = can_move and absf(cover.axis.y) > 0.3
	cover_edge = 0
	if absf(cover.axis.y) > 0.3 and not can_move:
		cover_edge = 1 if desired > 0.0 else -1
	elif not aiming:
		# the wall's ends, probed both ways (for the peek)
		for side in [1.0, -1.0]:
			var saved := cover.axis
			cover.axis = Vector2(0, side)
			if not cover.check_can_start_move(_cover_wall)[0]:
				cover_edge = int(side) if cover_edge == 0 else cover_edge
			cover.axis = saved
	cover.move_direction_axis = lerpf(cover.move_direction_axis, desired if _cover_moving else 0.0, clampf(8.0 * delta, 0.0, 1.0))
	if _cover_moving:
		cover_side = "R" if desired > 0.0 else "L"
	cover.update_direction_values(cover_low, 1 if cover_side == "R" else 2, 8.0, 6.0, 6.0, delta)
	var speed := COVER_SPEED_LOW if cover_low else COVER_SPEED_HIGH
	var tv := right * desired * speed if _cover_moving else Vector3.ZERO
	velocity.x = tv.x
	velocity.z = tv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	# aiming out of cover: over a low wall he turns to the aim; at a high
	# wall's end he steps out on that side
	var want_peek := 0.0
	if aiming:
		var face := cam.flat_forward()
		_face_yaw = lerp_angle(_face_yaw, atan2(-face.x, -face.z), 1.0 - exp(-14.0 * delta))
		rotation.y = _face_yaw
		if not cover_low and cover_edge != 0:
			want_peek = float(cover_edge)
	_peek = move_toward(_peek, want_peek, delta * 3.5)
	_crouch = move_toward(_crouch, 1.0 if cover_low and not aiming else 0.0, delta * 3.0)


func _weapon(delta: float) -> void:
	_fire_cd -= delta
	_spread = move_toward(_spread, 0.0, delta * 2.5)
	layer.tick_action(delta, 0.3 if layer.action == RECOIL_CLIP else INF)
	if _reload_t >= 0.0:
		_reload_t += delta
		if _reload_t >= _reload_time:
			var take := mini(Rifle.MAG_SIZE - ammo, reserve)
			ammo += take
			reserve -= take
			_reload_t = -1.0
	if (_pressed("reload") or (ammo == 0 and bool(ctl["fire"]))) and _reload_t < 0.0 and ammo < Rifle.MAG_SIZE and reserve > 0:
		_reload_t = 0.0
		layer.play_action(RELOAD_CLIP)
	if bool(ctl["fire"]) and _fire_cd <= 0.0 and ammo > 0 and _reload_t < 0.0 and aim_w > 0.55:
		_fire_cd = FIRE_INTERVAL
		_shoot()


func _shoot() -> void:
	ammo -= 1
	shots_fired += 1
	layer.play_action(RECOIL_CLIP)
	var space := get_world_3d().direct_space_state
	var target := cam.aim_point
	var from := rifle.muzzle.global_position
	var dir := (target - from).normalized()
	var spread := 0.004 + _spread * 0.02 + (0.0 if Vector2(velocity.x, velocity.z).length() < 0.5 else 0.008)
	dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	_spread = minf(_spread + 0.25, 1.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 300.0)
	q.exclude = [get_rid()]
	q.collision_mask = 1 | 4
	var hit := space.intersect_ray(q)
	var end := from + dir * 300.0
	var hit_enemy := false
	var killed := false
	var head := false
	if not hit.is_empty():
		end = hit["position"]
		var col = hit["collider"]
		if col is Raider and not (col as Raider).dead:
			var r := col as Raider
			head = end.y - r.global_position.y > r.head_height()
			killed = r.take_hit(HEAD_DAMAGE if head else DAMAGE, from, end, dir, head)
			hit_enemy = true
			shots_hit += 1
			if killed:
				kills += 1
		else:
			ShooterFx.impact(get_tree().current_scene, end, hit["normal"])
	rifle.fire_fx(end)
	cam.shake(0.22)
	ShooterFx.shot_sound(rifle.muzzle.global_position, true)
	shot.emit(hit_enemy, killed, head)


func take_hit(amount: float, from: Vector3) -> void:
	if dead:
		return
	health -= amount
	_since_hurt = 0.0
	cam.shake(0.5)
	model.flash(Color(1, 0.3, 0.2), 0.6)
	hurt.emit(amount)
	if health <= 0.0:
		dead = true
		state = "DEAD"
		model.clip_override = "agls_react/ALSP2_Deaths_Idle_chest_02"
		died.emit()


func is_exposed_to(p: Vector3) -> bool:
	# a crouched body behind a low wall is hidden; standing or aiming is not
	var space := get_world_3d().direct_space_state
	var h := 0.9 if _crouch > 0.5 else 1.45
	var q := PhysicsRayQueryParameters3D.create(p, global_position + Vector3.UP * h)
	q.collision_mask = 1
	return space.intersect_ray(q).is_empty()


func _cover_clip() -> String:
	if state != "COVER":
		return ""
	var aiming := aim_w > 0.15
	if aiming:
		if cover_low:
			return ""       # stands up behind the low wall: the base idle
		return COVER_CLIPS["high_aim"] % cover_side if cover_edge != 0 else COVER_CLIPS["high_idle"] % cover_side
	var key := ("low_" if cover_low else "high_") + ("move" if _cover_moving else "idle")
	return COVER_CLIPS[key] % cover_side


func _animate(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var acting := state in ["CLIMB", "ROLL"]
	if not dead and not acting:
		model.clip_override = _cover_clip()
		model.clip_time = -1.0
	var info := {
		"state": "CLIMB" if acting else ("AIR" if not is_on_floor() and _air_t > 0.15 and state == "MOVE" else "MOVE"),
		"move": speed / RUN,
		"vel": velocity,
		"sprinting": bool(ctl["sprint"]) and aim_w < 0.2 and speed > RUN,
		"look_at": cam.aim_point,
		"want_vel": _want_vel if state == "MOVE" else velocity,
		"want_yaw": _want_yaw if _want_vel.length() > 0.1 or aim_w > 0.15 else _face_yaw,
		"aiming": aim_w > 0.15 or bool(ctl["aim"]),
		"accel": _accel,
		"move_params": movement.params() if state == "MOVE" else {},
		"gait": movement.gait if state == "MOVE" else -1, "move_input": _cam_basis_move().limit_length(1.0) if state == "MOVE" else Vector3.ZERO,
		"capsule_yaw": _face_yaw, "cam_yaw": AglsMovement.yaw_of(cam.flat_forward()),
		"rotation_mode": movement.rotation_mode, "direction": movement.direction,
		"aim_yaw_rate": movement.aim_yaw_rate,
	}
	model.look_target = cam.aim_point
	model.animate(delta, info)
	model.contact_frame(self, climbing.ledge if climbing.state == "HANG" else {}, not climbing.free_hang)
	var aim_now := smoothstep(0.0, 1.0, aim_w)
	layer.aim_point = cam.aim_point
	layer.aiming = aim_now
	_rifle_overlay_state(delta, speed, info)
	if not _rifle_state_init:
		_rifle_state_init = true      # spawn in Relaxed, no blend from Ready
		layer.ready_amount = 0.0
	layer.ready_amount = move_toward(layer.ready_amount, 1.0 if _rifle_state == RifleState.READY else 0.0, delta / RIFLE_STATE_BLEND)
	layer.crouched = 0.0
	# AGLS keeps the overlay's legs (Layering_Legs 1) and its FootPlacement
	# (pelvis offset) holds the planted feet under them. TEMPORARY, not AGLS,
	# until that FootPlacement is ported (spec phase 7): the overlay's legs
	# fade out while moving, or the aim stance's bent knees slide the feet.
	layer.legs_weight = move_toward(layer.legs_weight, 1.0 - smoothstep(0.2, 1.2, speed), delta * 3.0)
	# in cover the AGLS cover clip keeps the trunk; aiming takes it back
	layer.spine_weight = lerpf(0.0, 1.0, aim_now) if state == "COVER" else 1.0
	hands.left_ik = 0.0 if _reload_t >= 0.0 else 1.0
	cam.crouch_amount = _crouch
	# the step out past a high wall's end (the capsule stays in cover)
	var along := AglsCover.right_of(AglsCover.normal_to_vector(cover_normal)) if cover_normal != Vector3.ZERO else Vector3.ZERO
	model.position = model.mm_offset + global_basis.inverse() * (along * _peek * 0.65) + Vector3.UP * climbing.fit_hands(delta) + Vector3.FORWARD * climbing.hand_fit_fwd
	# a move fades the rifle layers out (and the rifle onto the back) and back
	# in after; the grounded leg layers return more slowly, so the feet
	# settle onto the sand instead of snapping to it
	# slung fast (0.22 s), drawn back steadier (0.35 s): the support hand
	# follows the rifle round from the back
	_act_w = move_toward(_act_w, 1.0 if acting else 0.0, delta / (0.22 if acting else 0.35))
	var fade := smoothstep(0.0, 1.0, _act_w)
	# (in the air too: landing, the planted feet ease onto the sand)
	var airborne := not is_on_floor() and _air_t > 0.1
	# a layer switched by state: inertialize the whole pose across it
	var now := {"acting": acting, "air": airborne, "dead": dead}
	if not _was.is_empty() and now != _was:
		_post_inertia.transition(0.12)
	_was = now
	_ground_w = 0.0 if acting or airborne else move_toward(_ground_w, 1.0, delta / 0.35)
	_fade_ground.weight = smoothstep(0.0, 1.0, _ground_w)
	var on := not dead and _act_w < 0.999
	layer.active = on
	hands.active = on
	_fade_overlay.weight = 1.0 - fade
	_fade_hands.weight = 1.0 - fade
	rifle.visible = not dead
	hands.rifle_to = _sling_xf
	hands.rifle_to_w = fade


## The modified pose (inertia, IK, layers) is only readable during
## skeleton_updated; outside it the bones read back as the raw clip, which
## jumps at every clip change. The sling is placed from the drawn pose.
func _on_pose() -> void:
	_sling_xf = _sling()
	if not hands.active and not dead:
		rifle.global_transform = _sling_xf


## Climbing and rolling: the AK slung across his back (muzzle up over the
## right shoulder; the takouba's hilt is over the left).
func _sling() -> Transform3D:
	var sk := model.skel
	var chest := sk.global_transform * sk.get_bone_global_pose(sk.find_bone("UpperChest"))
	var b := global_basis
	var back := b.z
	var z := (b.y * 0.85 + b.x * 0.5).normalized()
	var y := back
	var x := y.cross(z).normalized()
	y = z.cross(x).normalized()
	return Transform3D(Basis(x, y, z), chest.origin + back * 0.2 - z * 0.05)

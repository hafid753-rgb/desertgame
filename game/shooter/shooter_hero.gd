class_name ShooterHero
extends CharacterBody3D
## The boy in his daraa with AGLS's AK-47, cover and rifle animations.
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

const RUN := 4.2
const WALK_AIM := 2.1
const SPRINT := 6.2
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

var ctl := {"move": Vector2.ZERO, "look": Vector2.ZERO, "aim": false, "fire": false, "cover": false,
	"reload": false, "sprint": false, "swap": false}
var autopilot := false
var state := "MOVE"           # MOVE, COVER, DEAD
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
var _reload_time := 3.0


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
	model = BoyModel.new()
	add_child(model)
	model.build()
	model.set_armed(false, true)
	_sword_left()
	# a shorter hawli tail for the close shoulder camera
	if model.scarf:
		model.scarf.segments = 6
	if get_parent().get("realistic"):
		CharacterRealism.apply(model)
	rifle = Rifle.new()
	model.add_child(rifle)
	rifle.top_level = true
	var l := AglsRifleLayer.equip(model, rifle)
	layer = l[0]
	hands = l[1]
	if model.anim.has_animation(RELOAD_CLIP):
		_reload_time = model.anim.get_animation(RELOAD_CLIP).length
	cover = AglsCover.new(self, RADIUS, HALF_HEIGHT)
	_face_yaw = rotation.y
	if cam:
		cam.exclude = [get_rid()]
	if not autopilot and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## The takouba rides the back with its hilt over the LEFT shoulder: the
## right one is the rifle's (and the camera's).
func _sword_left() -> void:
	var desired := Transform3D(Basis(Vector3.BACK, -(PI - BoyModel.BACK_ANGLE)), Vector3(-BoyModel.BACK_GRIP.x, BoyModel.BACK_GRIP.y, BoyModel.BACK_GRIP.z))
	var chest_rest := model._model_xform(model.skel) * model.skel.get_bone_global_rest(model.skel.find_bone("UpperChest"))
	var back := chest_rest.affine_inverse() * desired
	model.BACK_SWORD = back
	if model.sword:
		model.sword.transform = back
	if model.scabbard:
		model.scabbard.transform = back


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
	ctl["cover"] = Input.is_key_pressed(KEY_SPACE)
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
	aim_w = move_toward(aim_w, 1.0 if want_aim and _reload_t < 0.0 else 0.0, delta * (7.0 if want_aim else 5.0))
	cam.aim_amount = smoothstep(0.0, 1.0, aim_w)
	if _pressed("cover"):
		if state == "COVER":
			_leave_cover()
		else:
			_try_cover()
	match state:
		"MOVE":
			_move(delta)
		"COVER":
			_cover(delta)
	_weapon(delta)
	_animate(delta)
	_prev = ctl.duplicate()


func _cam_basis_move() -> Vector3:
	var mv: Vector2 = ctl["move"]
	var f := cam.flat_forward()
	var r := f.cross(Vector3.UP)
	return (f * mv.y + r * mv.x)


func _move(delta: float) -> void:
	var dir := _cam_basis_move()
	var sprint := bool(ctl["sprint"]) and aim_w < 0.2 and dir.length() > 0.5
	var speed := lerpf(SPRINT if sprint else RUN, WALK_AIM, aim_w)
	var want := dir * speed
	var acc := 14.0 if dir.length() > 0.1 else 18.0
	velocity.x = move_toward(velocity.x, want.x, acc * delta)
	velocity.z = move_toward(velocity.z, want.z, acc * delta)
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	var face := Vector3.ZERO
	if aim_w > 0.15:
		face = cam.flat_forward()
	elif Vector2(velocity.x, velocity.z).length() > 0.4:
		face = Vector3(velocity.x, 0, velocity.z).normalized()
	if face != Vector3.ZERO:
		var y := atan2(-face.x, -face.z)
		_face_yaw = lerp_angle(_face_yaw, y, 1.0 - exp(-(16.0 if aim_w > 0.15 else 10.0) * delta))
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
	if not dead:
		model.clip_override = _cover_clip()
	var info := {
		"state": "MOVE",
		"move": speed / RUN,
		"vel": velocity,
		"sprinting": bool(ctl["sprint"]) and aim_w < 0.2 and speed > RUN,
		"look_at": cam.aim_point,
	}
	model.look_target = cam.aim_point
	model.animate(delta, info)
	var aim_now := smoothstep(0.0, 1.0, aim_w)
	layer.aim_point = cam.aim_point
	layer.aiming = aim_now
	layer.ready_amount = 1.0
	layer.crouched = 0.0
	# in cover the AGLS cover clip keeps the trunk; aiming takes it back
	layer.spine_weight = lerpf(0.0, 1.0, aim_now) if state == "COVER" else 1.0
	hands.left_ik = 0.0 if _reload_t >= 0.0 else 1.0
	cam.crouch_amount = _crouch
	# the step out past a high wall's end (the capsule stays in cover)
	var along := AglsCover.right_of(AglsCover.normal_to_vector(cover_normal)) if cover_normal != Vector3.ZERO else Vector3.ZERO
	model.position = global_basis.inverse() * (along * _peek * 0.65)
	var on := not dead
	layer.active = on
	hands.active = on
	rifle.visible = on

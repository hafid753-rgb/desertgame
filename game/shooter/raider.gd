class_name Raider
extends CharacterBody3D
## A desert raider with an AK-47: the man (AglsMan) in a dark shirt with AGLS's
## rifle layers (AglsRifleLayer), cover clips, hit reactions and deaths.
## Cover AI as in AGLS's human AI: a cover query against the hero
## (CoverPoints, the EQS part), the spot checked with FindCoverFast (wall
## ahead, its height, its width), run there, crouch facing the wall, pop up
## and fire a burst, duck; move on when the cover stops protecting him.

signal killed_by_hero(r: Raider)

const RUN := 3.75   # AGLS MovementPreset_Relaxed run
const GRAVITY := 18.0
const ALERT_RANGE := 30.0

var target: ShooterHero
var covers: CoverPoints
var seed_value := 0
var model: BoyModel
## Where the AI wants to go and face (motion matching's trajectory goal).
var _want_vel := Vector3.ZERO
var _want_yaw := 0.0
var movement := AglsMovement.new()
var _move_input := Vector3.ZERO
var rifle: Rifle
var layer: AglsRifleLayer
var hands: AglsRifleLayer
var _react_t := 0.0
var _react_clip := ""
const HIT_CLIPS := {"B": "agls_react/AGLS_HitReactionInPlace_Spine03_B", "LB": "agls_react/AGLS_HitReactionInPlace_Spine03_LB",
	"RB": "agls_react/AGLS_HitReactionInPlace_Spine03_RB", "HL": "agls_react/AGLS_HitReactionInPlace_Head_LB",
	"HR": "agls_react/AGLS_HitReactionInPlace_Head_RB"}
## AGLS's in-place falls (1.7-3.5 s); the *_Dynamic ones hand over to a
## ragdoll in AGLS and take 6-8 s on their own
const DEATH_CLIPS := ["agls_react/ALSP2_Deaths_Idle_back_01", "agls_react/ALSP2_Deaths_Idle_back_02",
	"agls_react/ALSP2_Deaths_Idle_chest_02"]
const HEAD_DEATH := "agls_react/ALSP2_Deaths_Idle_Head_01"
const COVER_IDLE := "agls_cover/MM_Cover_Crouch_Idle_%s"
const RECOIL_CLIP := "agls_rifle/ALS_Props_Rifle_AK-47_ShotRecoil_Normal"
var health := 100.0
var dead := false
var alerted := false
var state := "IDLE"        # IDLE, MOVE, COVER, PEEK, EXPOSED, DEAD
var cover := {}
var damage := 5.0
var accuracy := 0.27       # chance a well-aimed round finds an exposed target at 15 m
var reached_cover := false
var _t := 0.0
var _wait := 1.0
var _burst := 0
var _fire_cd := 0.0
var _aim := 0.0
## The rifle between shots, AGLS's rule for its AI (AGLS_AI_AnimInstanceBase,
## CreateOverlayPosesModeState): Ready for ReadyStateDuration after aiming, half
## of it if he moves, then Relaxed.
const READY_TIME := 3.0
var _ready_t := 0.0
var _ready_fade := OverlayFade.new()
var _crouch := 0.0
var _hurt_t := 0.0
var _face_yaw := 0.0
var _rng := RandomNumberGenerator.new()
var _aim_point := Vector3.INF
var _cycles := 0
var _death_clip := ""


func _ready() -> void:
	_rng.seed = seed_value
	add_to_group("raiders")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.5
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	col.shape = cap
	col.position.y = 0.875
	add_child(col)
	# the same man (AglsMan) in a dark shirt: not the player
	model = AglsMan.new()
	model.shirt_color = Color(0.2, 0.19, 0.18)
	model.pants_color = Color(0.3, 0.26, 0.2)
	add_child(model)
	model.build()
	rifle = Rifle.new()
	model.add_child(rifle)
	AglsMan.ride(rifle)
	var l := AglsRifleLayer.equip(model, rifle)
	layer = l[0]
	hands = l[1]
	model.finish_stack()
	_face_yaw = _rng.randf() * TAU
	_want_yaw = _face_yaw
	rotation.y = _face_yaw
	_wait = _rng.randf_range(0.2, 0.9)


func head_height() -> float:
	return 1.42 - _crouch


func _chest() -> Vector3:
	return global_position + Vector3.UP * (1.2 - _crouch)


func _sees_hero() -> bool:
	if target == null or target.dead:
		return false
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.5, target.global_position + Vector3.UP * 1.3)
	q.collision_mask = 1
	return space.intersect_ray(q).is_empty()


func alert() -> void:
	if not alerted and not dead:
		alerted = true
		_t = 0.0
		_wait = _rng.randf_range(0.1, 0.6)


func _physics_process(delta: float) -> void:
	if target == null:
		return
	_t += delta
	_hurt_t = maxf(0.0, _hurt_t - delta)
	_fire_cd -= delta
	var to_hero := target.global_position - global_position
	var dist := Vector2(to_hero.x, to_hero.z).length()
	if not alerted and dist < ALERT_RANGE and (_sees_hero() or dist < 12.0):
		_alert_all()
	var move := Vector3.ZERO
	var want_aim := false
	var want_crouch := 0.0
	if dead:
		state = "DEAD"
	elif not alerted:
		state = "IDLE"
	else:
		match state:
			"IDLE":
				if _t > _wait:
					_pick_cover()
			"MOVE":
				var p: Vector3 = cover["pos"]
				var d := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
				if d.length() < 0.35 or _t > 7.0:
					state = "COVER"
					reached_cover = reached_cover or d.length() < 0.6
					_t = 0.0
					_wait = _rng.randf_range(0.9, 2.2)
				else:
					move = d.normalized() * RUN
			"COVER":
				want_crouch = 0.45 if covers.is_low(cover) else 0.0
				_hold_cover_gap(delta)
				if _t > _wait and _hurt_t <= 0.0:
					# still safe here? the hero may have flanked
					if not _cover_protects():
						_pick_cover()
					else:
						state = "PEEK"
						_t = 0.0
						_burst = _rng.randi_range(3, 6)
						_wait = _rng.randf_range(1.3, 2.3)
			"PEEK":
				want_aim = true
				want_crouch = 0.0
				if _aim > 0.8 and _burst > 0 and _fire_cd <= 0.0 and _t > 0.45:
					_fire()
				if _t > _wait or _hurt_t > 0.0:
					_cycles += 1
					state = "COVER"
					_t = 0.0
					_wait = _rng.randf_range(1.0, 2.4)
					if _cycles % 3 == 0:
						_pick_cover()
			"EXPOSED":
				want_aim = true
				if _aim > 0.8 and _fire_cd <= 0.0:
					if _burst <= 0:
						_burst = _rng.randi_range(3, 5)
						_fire_cd = _rng.randf_range(0.6, 1.2)
					else:
						_fire()
				if _t > 3.0:
					_pick_cover()
	_want_vel = Vector3(move.x, 0, move.z)
	# AGLS movement component + CMC (spec 4.1); the AI's wanted speed becomes
	# the analog input against the preset's run speed
	movement.desired_gait = AglsMovement.Gait.RUN
	movement.rotation_mode = AglsMovement.Mode.AIMING if want_aim else AglsMovement.Mode.VELOCITY
	var run_sp := AglsMovement.strafe_speed(AglsMovement.PRESET_RELAXED["stand"][movement.rotation_mode]["run"], _face_yaw, velocity)
	_move_input = _want_vel / maxf(run_sp, 0.01)
	_move_input = _move_input.limit_length(1.0)
	movement.tick(delta, velocity, _move_input, _face_yaw, _face_yaw, is_on_floor())
	var hv := movement.calc_velocity(velocity, _move_input, delta)
	velocity.x = hv.x
	velocity.z = hv.z
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	# facing: the way he runs, else the hero
	var face := Vector3.ZERO
	if move.length() > 0.5 and not want_aim:
		face = move.normalized()
	elif state == "COVER" and not cover.is_empty():
		face = AglsCover.normal_to_vector(cover["normal"])   # AGLS: facing the wall
	elif alerted and not dead:
		face = Vector3(to_hero.x, 0, to_hero.z).normalized()
	if face != Vector3.ZERO:
		_want_yaw = atan2(-face.x, -face.z)
		_face_yaw = lerp_angle(_face_yaw, atan2(-face.x, -face.z), 1.0 - exp(-9.0 * delta))
	rotation.y = _face_yaw
	_aim = move_toward(_aim, 1.0 if want_aim else 0.0, delta * 4.0)
	_crouch = move_toward(_crouch, want_crouch, delta * 2.0)
	if want_crouch > 0.0 and state == "COVER":
		_crouch = 0.45
	_animate(delta)


func _alert_all() -> void:
	for n in get_tree().get_nodes_in_group("raiders"):
		(n as Raider).alert()
	alert()


func _pick_cover() -> void:
	if covers == null:
		state = "EXPOSED"
		_t = 0.0
		return
	var cp := covers.query(self, target.global_position, _rng.randf_range(12.0, 20.0), 20.0, [cover])
	if cp.is_empty():
		cp = covers.query(self, target.global_position, 16.0, 30.0)
	if cp.is_empty():
		state = "EXPOSED"
		_t = 0.0
		return
	covers.claim(cp, self)
	cover = cp
	state = "MOVE"
	_t = 0.0


func _cover_protects() -> bool:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(target.global_position + Vector3.UP * 1.5, global_position + Vector3.UP * (0.9 if covers.is_low(cover) else 1.3))
	q.collision_mask = 1
	return not space.intersect_ray(q).is_empty()


func _hold_cover_gap(delta: float) -> void:
	if cover.is_empty():
		return
	var p: Vector3 = cover["pos"]
	var d := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
	if d.length() > 0.05:
		global_position += d.limit_length(delta * 1.5)


func _fire() -> void:
	_burst -= 1
	_fire_cd = 0.13
	var space := get_world_3d().direct_space_state
	var from := rifle.muzzle.global_position
	var aim_at := target.global_position + Vector3.UP * (1.25 if target._crouch < 0.25 else 0.9)
	var dist := from.distance_to(aim_at)
	var exposed := target.is_exposed_to(from)
	var chance := accuracy * clampf(15.0 / maxf(dist, 4.0), 0.35, 1.4)
	if Vector2(target.velocity.x, target.velocity.z).length() > 3.0:
		chance *= 0.55
	var hits := exposed and _rng.randf() < chance
	var dir := (aim_at - from).normalized()
	if not hits:
		# a near miss: past the shoulder or into the wall in front of him
		var right := dir.cross(Vector3.UP).normalized()
		var off := right * _rng.randf_range(-1, 1) * 0.9 + Vector3.UP * _rng.randf_range(-0.3, 0.8)
		dir = (aim_at + off - from).normalized()
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 200.0)
	q.exclude = [get_rid()]
	q.collision_mask = 1 | 2
	var hit := space.intersect_ray(q)
	var end := from + dir * 200.0
	if not hit.is_empty():
		end = hit["position"]
		if hit["collider"] == target and hits:
			target.take_hit(damage, from)
		elif hit["collider"] != target:
			ShooterFx.impact(get_tree().current_scene, end, hit["normal"])
	rifle.fire_fx(end)
	layer.kick(RECOIL_CLIP)
	ShooterFx.shot_sound(from, false)


## A round from the hero. Returns true if it killed him.
func take_hit(amount: float, from: Vector3, at: Vector3, dir: Vector3, head: bool = false) -> bool:
	if dead:
		return false
	_alert_all()
	health -= amount
	_hurt_t = 0.35
	# AGLS hit reaction by where the round came from (in place, upper body)
	var local := global_basis.inverse() * (-dir)
	var key := "B"
	if head:
		key = "HL" if local.x < 0.0 else "HR"
	elif local.x < -0.3:
		key = "LB"
	elif local.x > 0.3:
		key = "RB"
	_react_clip = HIT_CLIPS[key]
	_react_t = 0.45
	if health <= 0.0:
		_death_clip = HEAD_DEATH if head else DEATH_CLIPS[_rng.randi() % DEATH_CLIPS.size()]
	model.flash(Color(1, 0.85, 0.7), 0.8)
	ShooterFx.hit_puff(get_tree().current_scene, at, -dir)
	if health <= 0.0:
		_die()
		return true
	# hit in the open: get to cover
	if state in ["EXPOSED", "IDLE"]:
		_pick_cover()
	return false


func _die() -> void:
	dead = true
	state = "DEAD"
	collision_layer = 0
	collision_mask = 1
	covers.claim({}, self)
	rifle.visible = false
	layer.active = false
	hands.active = false
	killed_by_hero.emit(self)


func _animate(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	_react_t = maxf(0.0, _react_t - delta)
	if dead:
		model.clip_override = _death_clip
	elif _react_t > 0.0:
		model.clip_override = _react_clip
	elif state == "COVER" and covers.is_low(cover):
		# crouched beside the wall, looking along it toward the hero
		var right := AglsCover.right_of(AglsCover.normal_to_vector(cover["normal"]))
		model.clip_override = COVER_IDLE % ("R" if (target.global_position - global_position).dot(right) >= 0.0 else "L")
	else:
		model.clip_override = ""
	var aim_at := target.global_position + Vector3.UP * 1.2 if alerted else global_position - global_basis.z * 10.0 + Vector3.UP * 1.2
	_aim_point = aim_at if _aim_point == Vector3.INF else _aim_point.lerp(aim_at, 1.0 - exp(-8.0 * delta))
	model.look_target = _aim_point
	model.animate(delta, {"state": "MOVE", "move": speed / RUN, "vel": velocity, "sprinting": false, "look_at": _aim_point,
		"want_vel": _want_vel, "want_yaw": _want_yaw, "aiming": _aim > 0.15, "accel": movement.max_accel,
		"move_params": movement.params(), "gait": movement.gait, "move_input": _move_input})
	model.position = (model as AglsMan).mm_offset if model is AglsMan else Vector3.ZERO
	model.contact_frame(self, {}, false)
	if dead:
		return
	layer.aim_point = _aim_point
	layer.aiming = smoothstep(0.0, 1.0, _aim)
	if movement.rotation_mode == AglsMovement.Mode.AIMING:
		_ready_t = READY_TIME
	else:
		_ready_t = maxf(_ready_t - delta, 0.0)
		if _ready_t < 0.2 or (_ready_t < READY_TIME * 0.5 and speed > 0.1):
			_ready_t = 0.0
	_ready_fade.go(1.0 if _ready_t > 0.0 else 0.0, OverlayFade.TIMES["rifle"]["ready" if _ready_t > 0.0 else "relax"])
	layer.ready_amount = _ready_fade.tick(delta)
	# behind a low wall the cover clip is a crouched one (BasePose_CLF)
	var bp: Dictionary = (model as AglsMan).base_pose_curves() if model is AglsMan else {}
	var clf := clampf(float(bp.get("clf", 0.0)), 0.0, 1.0)
	layer.crouched = clf
	layer.base_clf = clf
	layer.base_n = 1.0 - clf
	layer.legs_weight = move_toward(layer.legs_weight, 1.0 - smoothstep(0.2, 1.2, Vector2(velocity.x, velocity.z).length()), delta * 3.0)
	layer.spine_weight = 1.0 if state != "COVER" else _aim
	layer.tick_action(delta, 0.3)

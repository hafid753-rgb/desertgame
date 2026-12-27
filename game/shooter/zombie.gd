class_name Zombie
extends CharacterBody3D
## AGLS's zombie (AGLS_ZombieCharacter_Base, its AI controller, its sight and
## its attacks component), rule for rule on Godot's character body; the body
## and its animation are ZombieModel's.
##
## He walks his rounds. Two shots within 24 m make him look round and go
## there; what he sees within 22 m and 45 degrees he runs down, and tells the
## others within 12 m; when he loses it he runs to where it was last and looks
## about. Close by he tears with both hands, on the way in he may strike once.
## A leg shot through puts him on the ground: he crawls on. He dies as a
## ragdoll. Numbers in comments are AGLS's, in its centimetres.

signal killed_by_hero(z: Zombie)
signal came_off(z: Zombie, bone: String, at: Vector3)

enum Mind { ROUNDS, HEARD, SIGHT, LOST }

# --- AGLS_ZombieMovementSettings, the default model "VerySlow": forward, side, back
const SPEEDS := {AglsZombieCore.Gait.WALK: [80.0, 70.0, 60.0], AglsZombieCore.Gait.RUN: [220.0, 200.0, 180.0], AglsZombieCore.Gait.SPRINT: [450.0, 240.0, 200.0]}      # cm/s
const CRAWL := [46.0, 60.0, 50.0]
## by mapped speed (0 standing, 1 walking, 2 running, 3 sprinting)
const ACCEL := [[0.0, 3.0], [1.0, 3.0], [2.0, 2.2], [3.0, 1.5]]
const BRAKING := [[0.0, 2.5], [0.7, 2.5], [2.0, 2.8], [3.0, 2.4]]
const FRICTION := [[0.0, 4.0], [1.0, 4.0], [2.0, 3.0], [3.0, 1.0]]
const TURNING := [[0.0, 0.5], [1.0, 3.0], [2.0, 5.0], [3.0, 15.0]]          # RInterpTo to the controller's yaw
const TURNING_STILL := 16.0
const CONTROL_TURN := 8.0          # the controller's yaw towards its focus or its way
const CONTROL_TURN_HURT := 4.0
const RADIUS := 0.25
const HEIGHT := 1.76
const GRAVITY := 18.0
# --- STE_HumanAI_SightPerceptionCore
const SIGHT := 22.0
const SIGHT_LOST := 26.0
const HALF_ANGLE := 45.0
const HEARING := 24.0
const HEARD_ENOUGH := 1.95         # accumulated loudness
const ALERT := 12.0
const FULLY := 0.98                # detection
# --- AGLS_ZombieAttacksComponentCore: [clip, rate, hand, from, for]
const STRIKES := [["Z_Attacking_IdleSingleAttack_HandL_01", 1.10, "Left", 0.64, 0.28], ["Z_Attacking_IdleSingleAttack_HandR_01", 1.15, "Right", 0.50, 0.27],
	["Z_Attacking_IdleSingleAttack_HandR_02", 1.20, "Right", 0.62, 0.22], ["Z_Attacking_IdleSingleAttack_HandR_03", 1.00, "Right", 0.98, 0.33]]
const LOOP_STRIKES := [["Right", 0.26, 0.11], ["Left", 0.42, 0.10], ["Right", 0.84, 0.10], ["Left", 1.08, 0.10], ["Right", 1.79, 0.11]]
const HAND := 0.20                 # the sphere at the hand
const DAMAGE := 12.0                # (AGLS: 25, which is four blows, 1.5 s; here he has twice that to get away)
# --- what a hit is worth, by the body it meets (CalculateNewHealthPoints)
const WORTH := {"Head": 7.0, "Neck": 5.0, "UpperChest": 1.1, "LeftShoulder": 1.1, "RightShoulder": 1.1, "LeftUpperArm": 0.6, "RightUpperArm": 0.6,
	"LeftLowerArm": 0.4, "RightLowerArm": 0.4, "LeftLowerLeg": 0.4, "RightLowerLeg": 0.4, "LeftUpperLeg": 0.5, "RightUpperLeg": 0.5, "LeftFoot": 0.25, "RightFoot": 0.25}
const LIMB := 0.04                 # of a body's own health (1), a point of damage
const PUNCH := {"rifle": 12.0, "pistol": 16.0}
## [clip, from, until (its early blend-out once he sees someone), growl from, to]
const SCREAMS := [["Z_Screaming_01", -1.0, 0.18, 1.54], ["Z_Screaming_02", 0.81, 0.57, 2.99], ["Z_Screaming_03", 1.02, 0.60, 2.81]]
const LOOKS := ["Z_Looking_LookingAround", "Z_Looking_OverShoulder"]
const LOOKS_LEFT := ["Z_Looking_Idle_L_01", "Z_Looking_Idle_L_02"]
const LOOKS_RIGHT := ["Z_Looking_Idle_R_01", "Z_Looking_Idle_TurnInPlace_R_01"]
const FALLS := ["Z_StandToCrawl_FallOnFloorFront", "Z_StandToCrawl_FallOnFloorFrontMiddle", "Z_StandToCrawl_FallOnFloorOnBack"]

var target: ShooterHero
var who := "worker"
var seed_value := 0
## One of a wave: he knows where people are, comes at `pace`, and goes for the
## nearest of them.
var hunts := false
var pace := AglsZombieCore.Gait.SPRINT
var _choice := 0.0
## The rounds he walks: places, one after the other.
var rounds := PackedVector3Array()
var model: ZombieModel
var health := 100.0
var dead := false
var crawling := false
var mind := Mind.ROUNDS
var detection := 0.0
var gait := AglsZombieCore.Gait.WALK
var control_yaw := 0.0
var last_seen := Vector3.INF

var _yaw := 0.0
var _limbs := {}                   # body -> what is left of it, 0..1
var _sees := false
var _seen_since := 0.0
var _heard := 0.0
var _heard_at := Vector3.INF
var _deaf := 0.0
var _focus := Vector3.INF          # what the controller turns to
var _focus_t := 0.0
var _hurt := 0.0
var _goal := Vector3.INF
var _way := PackedVector3Array()
var _way_i := 0
var _way_t := 0.0
var _round := 0
var _wait := 0.0
var _phase := 0
var _since := 0.0
var _gait_t := 0.0
var _check := 0.0
var _struck := {}                  # strike windows that have already hit
var _early := -1.0
var _growl := Vector2(-1, -1)
var _bump_lock := 0.0
var _fall_down := false
var _voice := 2.0
var _input := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _shape: CollisionShape3D
var _look := 0.0
var _pressed := 0.0                # against something it cannot pass
var _detail_t := 0.0
var _detail_every := 0.6


func _ready() -> void:
	_rng.seed = seed_value
	add_to_group("zombies")
	collision_layer = 4
	collision_mask = 1 | 2 | 4
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	_shape = CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HEIGHT
	_shape.shape = cap
	_shape.position.y = HEIGHT * 0.5
	add_child(_shape)
	model = ZombieModel.new()
	add_child(model)
	model.stepped.connect(_trod)
	model.build(who)
	PhoneLite.spot(self)
	model.layer.posture = _rng.randi_range(1, 8)          # AddtivePostureFrameIndex: each his own
	_yaw = rotation.y
	model.core.mesh_yaw = _yaw                            # (a clip may carry him before he is first posed)
	control_yaw = _yaw
	_check = _rng.randf_range(0.6, 1.0)
	_wait = _rng.randf_range(0.0, 1.5)
	_voice = _rng.randf_range(1.0, 5.0)
	_detail_every = 0.4 + 0.4 * fmod(seed_value * 0.618, 1.0)          # (AGLS: 0.4 to 0.8 s, each his own)


func head_height() -> float:
	return 1.50 if not crawling else 0.45


# --- senses ----------------------------------------------------------------------------------

func _chest(h: ShooterHero) -> Vector3:
	return h.global_position + Vector3.UP * (1.25 if not h.crawling else 0.35)


## The nearest of those alive, if there are several; the one he is after has
## a little in hand.
func _choose(dt: float) -> void:
	_choice -= dt
	if _choice > 0.0 and target and not target.dead:
		return
	_choice = _rng.randf_range(0.4, 0.8) if hunts else 0.6          # (those in the street keep their own luck: hearing, waiting)
	var best := target
	var bs := INF
	for p: ShooterHero in get_tree().get_nodes_in_group("people"):
		if p.dead or not p.visible or p.state == "DRIVE":
			continue
		var d := p.global_position.distance_to(global_position) + (0.0 if p == target else 1.2) + (2.5 if p.state == "RIDE" else 0.0)
		if d < bs and (hunts or p == target or d < SIGHT):
			bs = d
			best = p
	target = best


func _senses(dt: float) -> void:
	_choose(dt)
	_deaf = maxf(0.0, _deaf - dt)
	_heard = maxf(0.0, _heard - dt * 0.25)
	var sees := false
	var far := 99.0
	if target and not target.dead:
		var eye := model.at_bone("Head")
		var to := _chest(target) - eye
		far = to.length()
		var reach := SIGHT_LOST if _sees else SIGHT
		var ahead := AglsMovement.dir_of(control_yaw)
		if not AglsDetail.looks_now(model.lod):
			sees = _sees                                   # as he last saw it
		elif far < reach and (rad_to_deg(ahead.angle_to(Vector3(to.x, 0, to.z).normalized())) < HALF_ANGLE or far < 1.2):
			var q := PhysicsRayQueryParameters3D.create(eye, eye + to)
			q.collision_mask = 1
			sees = get_world_3d().direct_space_state.intersect_ray(q).is_empty()
	if hunts and target and not target.dead:
		sees = true
		detection = 1.0
	_sees = sees
	_seen_since = 0.0 if sees else _seen_since + dt
	if sees:
		last_seen = target.global_position
		var bias := 0.0
		if model.playing() != "":
			bias = model.core.data.curve(model.playing(), "whenseedetectionspeedbias", float(model.core.montage.get("t", 0.0)))
		var before := detection
		detection = minf(1.0, detection + dt * (2.0 + AglsMovement.map_range_clamped(far, 0.3, 3.0, 3.0, 0.0) + bias))
		if before < 0.2 and detection >= 0.2:
			model.layer.jiggle = 1.0                     # RandomJiggle, when he notices someone
	else:
		detection = maxf(0.0, detection - dt * 0.4)          # WhenLostSightReactionSpeed


## His steps, heard from near by.
func _trod(_side: int, at: Vector3) -> void:
	var c := get_viewport().get_camera_3d()
	if c and c.global_position.distance_to(at) < 22.0 and not dead:
		Footfalls.step(at, get_world_3d(), 1 if Vector2(velocity.x, velocity.z).length() > 2.0 else 0, false, null, -2.0)


## A noise (a shot, a step on a floor): about two shots and he goes to look.
func hear(at: Vector3, loudness := 1.0) -> void:
	if dead or _deaf > 0.0 or mind == Mind.SIGHT:
		return
	var d := global_position.distance_to(at)
	if d > HEARING:
		return
	_heard += loudness * AglsMovement.map_range_clamped(d, 3.0, 20.0, 1.0, 0.75) * _rng.randf_range(1.0, 1.25)
	if _heard < HEARD_ENOUGH:
		return
	_heard = 0.0
	_heard_at = at
	if mind != Mind.HEARD:
		_set_mind(Mind.HEARD)


## Another one has seen him.
func alerted(at: Vector3) -> void:
	if dead or mind == Mind.SIGHT:
		return
	_focus = at
	_focus_t = 6.0


# --- mind ------------------------------------------------------------------------------------

func _set_mind(m: Mind) -> void:
	mind = m
	_phase = 0
	_since = 0.0
	_goal = Vector3.INF
	_gait_t = 0.0


func _busy() -> bool:
	return model.playing() != "" and not model.playing().begins_with("MM_Zombie_BumpHit")


func _play(clip: String, rate: float, early := -1.0, growl := Vector2(-1, -1)) -> void:
	model.play(clip, 0.0, rate, -1.0, 0.35, 0.35)
	_early = early
	_growl = growl


func _think(dt: float) -> void:
	_since += dt
	_focus_t = maxf(0.0, _focus_t - dt)
	_hurt = maxf(0.0, _hurt - dt)
	if _fall_down:
		return
	if detection >= FULLY and _sees and mind != Mind.SIGHT:
		# a scream runs to its early blend-out, looking about stops at once
		var t := float(model.core.montage.get("t", 0.0))
		if not _busy() or _growl.x < 0.0 or (_early > 0.0 and t >= _early):
			if _busy():
				model.core.stop_montage(0.35)
			_set_mind(Mind.SIGHT)
			ShooterFx.sound("scream", model.at_bone("Head"), 2.0, 9.0)
			_voice = _rng.randf_range(1.2, 2.5)
			for z in get_tree().get_nodes_in_group("zombies"):
				if z != self and (z as Node3D).global_position.distance_to(global_position) < ALERT:
					(z as Zombie).alerted(target.global_position)
	match mind:
		Mind.ROUNDS:
			gait = AglsZombieCore.Gait.WALK
			if rounds.is_empty() or _focus_t > 0.0:
				_goal = Vector3.INF
			elif _wait > 0.0:
				_wait -= dt
				_goal = Vector3.INF
			else:
				_goal = rounds[_round]
				if _off(global_position, _goal) < 0.6 or _since > 60.0:
					_round = (_round + 1) % rounds.size()
					_wait = _rng.randf_range(1.0, 4.0)
					_since = 0.0
		Mind.HEARD:
			_hearing()
		Mind.SIGHT:
			_gait_t -= dt
			if _gait_t <= 0.0:                                  # decided once a second: always at a sprint
				_gait_t = 1.0
				gait = pace
			_goal = target.global_position
			if _off(global_position, _goal) < 0.30 + RADIUS + ShooterHero.RADIUS:
				_goal = Vector3.INF
			_focus = target.global_position
			_focus_t = 0.2
			if target.dead:
				detection = 0.0
				_set_mind(Mind.LOST)
				_phase = 1
			elif _seen_since > 0.3:
				_set_mind(Mind.LOST)
		Mind.LOST:
			_losing()


## Heard something: he looks that way, goes there, and screams or looks about.
func _hearing() -> void:
	match _phase:
		0:
			var to := _heard_at - global_position
			if Vector2(to.x, to.z).length() > 1.2:
				var left := (Basis(Vector3.UP, _yaw).inverse() * to).x < 0.0
				_play((LOOKS_LEFT if left else LOOKS_RIGHT)[_rng.randi() % 2], _rng.randf_range(1.1, 1.3))
			_phase = 1
			_since = 0.0
		1:
			if not _busy() or _since > 2.6:
				if _busy():
					model.core.stop_montage(0.35)
				gait = AglsZombieCore.Gait.SPRINT if _off(global_position, _heard_at) > 4.0 else AglsZombieCore.Gait.RUN
				_goal = _heard_at
				_phase = 2
				_since = 0.0
		2:
			if _off(global_position, _heard_at) < 1.0 or _since > 14.0 or _stuck():
				_goal = Vector3.INF
				if _rng.randf() < 0.6:
					var s: Array = SCREAMS[_rng.randi() % SCREAMS.size()]
					_play(s[0], _rng.randf_range(0.95, 1.25), s[1], Vector2(s[2], s[3]))
				else:
					_play(LOOKS[_rng.randi() % 2], _rng.randf_range(0.95, 1.25))
				_phase = 3
		3:
			if not _busy():
				_set_mind(Mind.ROUNDS)


## Lost sight of him: to the last place, then he looks about.
func _losing() -> void:
	match _phase:
		0:
			gait = AglsZombieCore.Gait.SPRINT
			_goal = last_seen
			if _off(global_position, last_seen) < 0.8 or _since > 12.0 or _stuck():
				_phase = 1
		1:
			_goal = Vector3.INF
			_play(LOOKS[_rng.randi() % 2], _rng.randf_range(0.85, 1.05))
			_phase = 2
		2:
			if not _busy():
				_set_mind(Mind.ROUNDS)


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## How far a place is still off: straight under it, on the floor below, he is not there.
static func _off(a: Vector3, b: Vector3) -> float:
	return _flat(a, b) + maxf(absf(a.y - b.y) - 1.2, 0.0) * 2.0


func _stuck() -> bool:
	return _pressed > 1.5


# --- moving ----------------------------------------------------------------------------------

func _mapped(speed: float) -> float:
	var w: float = SPEEDS[AglsZombieCore.Gait.WALK][0] * 0.01
	var r: float = SPEEDS[AglsZombieCore.Gait.RUN][0] * 0.01
	var s: float = SPEEDS[AglsZombieCore.Gait.SPRINT][0] * 0.01
	if speed > r:
		return AglsMovement.map_range_clamped(speed, r, s, 2.0, 3.0)
	if speed > w:
		return AglsMovement.map_range_clamped(speed, w, r, 1.0, 2.0)
	return AglsMovement.map_range_clamped(speed, 0.0, w, 0.0, 1.0)


## The next corner of the way to his goal, asked for anew twice a second.
func _steer(dt: float) -> Vector3:
	if _goal == Vector3.INF:
		_way = PackedVector3Array()
		return Vector3.ZERO
	_way_t -= dt
	if _way.is_empty() or _way_t <= 0.0:
		_way_t = 0.5
		_way = WalkMap.way(get_world_3d(), global_position, _goal)
		_way_i = 1
	while _way_i < _way.size() - 1 and WalkMap.past(global_position, _way, _way_i):
		_way_i += 1
	var to := _way[mini(_way_i, _way.size() - 1)] - global_position
	to.y = 0.0
	return to.normalized() if to.length() > 0.05 else Vector3.ZERO


func _params(speed: float) -> Dictionary:
	var m := _mapped(speed)
	var s: Array = CRAWL if crawling else SPEEDS[gait]
	return {"max_speed": AglsMovement.strafe_speed(s, _yaw, velocity), "max_accel": AglsMovement.eval_curve(ACCEL, m), "friction": AglsMovement.eval_curve(FRICTION, m),
		"braking": AglsMovement.eval_curve(BRAKING, m), "brake_friction": 0.0}


func _move(dt: float) -> Dictionary:
	var busy := _busy()
	_input = Vector3.ZERO if busy else _steer(dt)
	var speed := Vector2(velocity.x, velocity.z).length()
	var p := _params(speed)
	var fall := velocity.y - GRAVITY * dt if not is_on_floor() else 0.0
	if busy:
		# root motion from montages: the clip carries him
		var rv := Basis(Vector3.UP, model.core.mesh_yaw) * model.stack.root_velocity
		velocity = Vector3(rv.x, fall, rv.z)
	else:
		var v := AglsMovement.step(velocity, _input, dt, p)
		velocity = Vector3(v.x, fall, v.z)
	var before := global_position
	var lift := AglsStepUp.slide(self, dt)
	if lift != 0.0 and model.feet:
		model.feet.lifted(lift)
	RuinDoor.pushed_by(self, _input * 1.4, dt)
	var went := _flat(before, global_position) / maxf(dt, 1e-4)
	_pressed = _pressed + dt if _input != Vector3.ZERO and went < 0.12 else 0.0
	if _pressed > 0.7:                                # a door in his way
		for i in get_slide_collision_count():
			var c := get_slide_collision(i).get_collider() as Node
			if c and c.name == &"Leaf":
				(c.get_parent().get_parent() as RuinDoor).shove(global_position)
				_pressed = 0.0
	# the controller's yaw: what it is focused on, or the way it goes
	var want := control_yaw
	var rate := CONTROL_TURN
	if _focus_t > 0.0 and _focus != Vector3.INF:
		want = AglsMovement.yaw_of(_focus - global_position)
		if _hurt > 0.0 and mind != Mind.SIGHT:
			rate = CONTROL_TURN_HURT
	elif _input != Vector3.ZERO:
		want = AglsMovement.yaw_of(_input)
	control_yaw = _turn(control_yaw, want, dt, rate)
	if busy:
		var c := model.core.data.curve(model.playing(), "controlrotationfromhead", float(model.core.montage.get("t", 0.0)))
		if c > 0.01:
			var face := model.facing()
			if face != Vector3.ZERO:
				control_yaw = lerp_angle(control_yaw, AglsMovement.yaw_of(face), c)
		_yaw = wrapf(_yaw + model.stack.root_dyaw, -PI, PI)
	else:
		speed = Vector2(velocity.x, velocity.z).length()
		_yaw = _turn(_yaw, control_yaw, dt, AglsMovement.eval_curve(TURNING, _mapped(speed)) if speed > 0.05 else TURNING_STILL)
	rotation.y = _yaw
	return p


static func _turn(yaw: float, to: float, dt: float, rate: float) -> float:
	return wrapf(yaw + angle_difference(yaw, to) * clampf(dt * rate, 0.0, 1.0), -PI, PI)


# --- attacks ---------------------------------------------------------------------------------

func _attack(dt: float) -> void:
	var l := model.layer
	l.near = 0.0
	if target == null or target.dead or _fall_down or not (_armed("Left") or _armed("Right")):
		return
	var to := target.global_position - global_position
	var d := Vector2(to.x, to.z).length()
	if absf(to.y) > 1.6:
		return
	if not _busy():
		l.near = AglsMovement.map_range_clamped(detection, 0.4, 0.8, 0.0, 1.0) * AglsMovement.map_range_clamped(d, 1.4, 2.2, 1.0, 0.0)
	var speed := Vector2(velocity.x, velocity.z).length()
	_check -= dt
	if _check <= 0.0:
		_check = 0.6 + _rng.randf_range(0.0, 0.4)
		if detection > 0.65 and l.strike == "" and not _busy() and not crawling and d > 1.6 \
				and d < RADIUS + ShooterHero.RADIUS + AglsMovement.map_range_clamped(speed, 0.5, 2.5, 0.8, 1.5) + 0.1:
			var a := angle_difference(_yaw, AglsMovement.yaw_of(to))          # + to his left
			var may: Array = STRIKES
			if absf(rad_to_deg(a)) > 20.0:
				may = STRIKES.filter(func(s: Array) -> bool: return s[2] == ("Left" if a > 0.0 else "Right"))
			if not (_armed("Left") and _armed("Right")):
				may = STRIKES.filter(func(s: Array) -> bool: return _armed(s[2]))
			var s: Array = may[_rng.randi() % may.size()]
			l.play_strike(s[0], float(s[1]) * _rng.randf_range(0.95, 1.1))
			_struck.erase("strike")
			ShooterFx.sound("attack", model.at_bone("Head"), 0.0, 6.0)
	# the hands, while a blow lands
	if l.strike != "":
		for s: Array in STRIKES:
			if s[0] == l.strike:
				_blow("strike", s[2], l.strike_t, s[3], s[4])
	elif l.near > 0.5 and l.attack > 0.5:
		for i in LOOP_STRIKES.size():
			_blow(i, LOOP_STRIKES[i][0], l.loop_t, LOOP_STRIKES[i][1], LOOP_STRIKES[i][2])


func _blow(id: Variant, hand: String, t: float, from: float, long: float) -> void:
	if t < from or t > from + long:
		if t < from:
			_struck.erase(id)
		return
	if _struck.has(id) or not _armed(hand):
		return
	var at := model.at_bone(hand + "Hand")
	var half := maxf(target._half - ShooterHero.RADIUS, 0.0)
	var mid := target.global_position + Vector3.UP * target._half
	var near := Geometry3D.get_closest_point_to_segment(at, mid - Vector3.UP * half, mid + Vector3.UP * half)
	if at.distance_to(near) < HAND + ShooterHero.RADIUS:
		_struck[id] = true
		if target.state == "DRIVE":
			ShooterFx.sound("hit_heavy", at, -4.0)                # on the car
			return
		target.take_hit(DAMAGE, global_position)
		ShooterFx.sound("hit_heavy", at, 0.0)


# --- being hit -------------------------------------------------------------------------------

## A bullet's way through him: the first of his bodies it meets.
func ray(from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var mid := model.at_bone("Hips") if not dead else model.ragdoll.hips() if model.ragdoll and model.ragdoll.started else global_position
	var near := Geometry3D.get_closest_point_to_segment(mid, from, from + dir * length)
	return model.ray(from, dir, length) if near.distance_to(mid) < 1.4 else {}


## The first zombie a ray meets: {zombie, bone, at, normal, dist}, or {}.
static func first_on(tree: SceneTree, from: Vector3, dir: Vector3, length: float) -> Dictionary:
	var best := {}
	for z: Zombie in tree.get_nodes_in_group("zombies"):
		var h := z.ray(from, dir, float(best.get("dist", length)))
		if not h.is_empty():
			h["zombie"] = z
			best = h
	return best


## A round into one who lies there.
func shot_body(bone: String, at: Vector3, dir: Vector3) -> void:
	ShooterFx.blood_puff(get_tree().current_scene, at, -dir, dir)
	if model.ragdoll and model.ragdoll.started:
		var b: PhysicalBone3D = model.ragdoll.bodies[bone]
		b.apply_impulse(dir * 6.0, at - b.global_position)


## A round. Returns true if it killed him.
func take_hit(amount: float, from: Vector3, at: Vector3, dir: Vector3, head := false, bone := "", punch := 12.0) -> bool:
	if dead:
		return false
	if bone == "":
		bone = "Head" if head else "UpperChest"
	# AI-CallWhenAppliedDamage: he turns to whoever it was, 4 s, and hears nothing for 3
	_focus = from
	_focus_t = 4.0
	_hurt = 4.0
	_deaf = 3.0
	_react(at, bone, dir)
	health -= amount * float(WORTH.get(bone, 1.0))
	_limbs[bone] = clampf(float(_limbs.get(bone, 1.0)) - clampf(amount * LIMB * _rng.randf_range(0.6, 1.0), 0.0, 1.0), 0.0, 1.0)
	_push(dir)
	ShooterFx.blood_puff(get_tree().current_scene, at, -dir, dir)
	_splash(at, dir)
	if float(_limbs[bone]) <= 0.01:
		_break(bone, at, dir)
	if health <= 0.0:
		_die(velocity, at, punch)
		return true
	ShooterFx.sound("hurt", model.at_bone("Head"), 0.0, 6.0)
	_voice = maxf(_voice, 1.0)
	# still on his feet at a walk or a run: every other time he is thrown back a step
	if _bump_lock <= 0.0 and not crawling and not _busy() and gait != AglsZombieCore.Gait.SPRINT and velocity.length() > 0.05 and _rng.randf() < 0.5:
		_bump_lock = 1.0
		model.play("MM_Zombie_BumpHit_FF_to_BF", 0.0, 1.0, 1.28, 0.2, 0.3)
	for side in ["Left", "Right"]:
		if float(_limbs.get(side + "LowerLeg", 1.0)) * float(_limbs.get(side + "UpperLeg", 1.0)) <= 0.01:
			_go_down()
			break
	return false


## BreakPhysicAssetBodies: what is shot through comes off, with all below it.
## Without a head he is dead; without arms he cannot tear, and one who already
## crawls lies still.
func _break(bone: String, at: Vector3, dir: Vector3) -> void:
	var v := velocity * 0.6 + dir * _rng.randf_range(1.6, 3.0) + Vector3.UP * _rng.randf_range(1.0, 2.4)
	if not model.sever(bone, v):
		return
	came_off.emit(self, bone, at)
	ShooterFx.sound("hit_heavy", at, 2.0)
	for i in 2:
		ShooterFx.blood_puff(get_tree().current_scene, at + dir * 0.05 * i, (Vector3.UP * 0.7 - dir * 0.4).normalized(), dir)
		_splash(at, (dir + Vector3(_rng.randf_range(-0.5, 0.5), -0.3, _rng.randf_range(-0.5, 0.5))).normalized())
	if model.gone.has("Head") or (crawling and model.gone.has("LeftHand") and model.gone.has("RightHand")):
		health = 0.0


func _armed(hand: String) -> bool:
	return not model.gone.has(hand + "Hand")


## CalculateHitDirection: the small hit's place in the additive blend space.
func _react(at: Vector3, bone: String, _dir: Vector3) -> void:
	var local := Basis(Vector3.UP, model.core.mesh_yaw).inverse() * (at - global_position)          # -X his left, -Z ahead
	var x := AglsMovement.map_range_clamped(absf(local.x), 0.12, 0.28, 0.0, 1.0) * (-1.0 if local.x < 0.0 else 1.0)
	var y := AglsMovement.map_range_clamped(local.y, 0.25, 1.0, -1.0, 0.0) if local.y < 1.0 else AglsMovement.map_range_clamped(local.y, 1.2, 1.6, 0.0, 1.0)
	var of := Basis(Vector3.UP, model.core.mesh_yaw).inverse() * (at - model.at_bone(bone))
	model.layer.hit(of.z < 0.001, x, y)


## ApplyMovementImpulseWhenHit: back along the shot, the more the slower he goes.
func _push(dir: Vector3) -> void:
	var back := Vector3(dir.x, 0, dir.z).normalized()
	var scale_ := 0.4 if crawling else 1.0
	var speed := Vector2(velocity.x, velocity.z).length()
	if speed < 0.05:
		velocity += back * 0.8 * scale_
		return
	var against := AglsMovement.map_range_clamped(velocity.normalized().dot(back), -1.0, 1.0, 3.0, 1.0)
	var least: float = {AglsZombieCore.Gait.WALK: 0.01, AglsZombieCore.Gait.RUN: 0.10, AglsZombieCore.Gait.SPRINT: 0.30}[gait]
	velocity += back * against * AglsMovement.map_range_clamped(speed, 0.2, 4.0, 1.0, least) * scale_


## What the round carries on, on whatever is behind him.
func _splash(at: Vector3, dir: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	var d := (dir + Vector3.DOWN * _rng.randf_range(0.25, 0.9)).normalized()
	var q := PhysicsRayQueryParameters3D.create(at, at + d * 4.0)
	q.collision_mask = 1
	var h := space.intersect_ray(q)
	if not h.is_empty():
		ShooterFx.stain(get_tree().current_scene, h["position"], h["normal"], _rng.randf_range(0.35, 0.8))


## A leg shot through: down on the front if he was going forward (or by
## chance) and there is a metre to fall into, else on the back; then he crawls.
func _go_down() -> void:
	if crawling or _fall_down:
		return
	var ahead := AglsMovement.dir_of(control_yaw)
	var front := velocity.dot(ahead) > 1.0 or _rng.randf() < 0.5
	if front and _blocked(ahead):
		front = false
	elif not front and _blocked(-ahead):
		front = true
	_fall_down = true
	_play(FALLS[_rng.randi() % 2] if front else FALLS[2], _rng.randf_range(0.95, 1.05))


func _blocked(way: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.UP * 0.6 + way * 1.3)
	q.collision_mask = 1
	return not get_world_3d().direct_space_state.intersect_ray(q).is_empty()


func _start_crawling() -> void:
	_fall_down = false
	crawling = true
	var cap := _shape.shape as CapsuleShape3D
	cap.height = RADIUS * 2.0 + 0.02
	_shape.position.y = cap.height * 0.5


func _die(v: Vector3, at := Vector3.INF, punch := 0.0) -> void:
	dead = true
	collision_layer = 0
	_shape.set_deferred("disabled", true)
	model.fall(v, at, punch)
	ShooterFx.sound("death", model.at_bone("Head"), 1.0, 7.0)
	killed_by_hero.emit(self)
	_since = 0.0


## The pickup: it takes him along.
func run_over(v: Vector3, at: Vector3, amount: float) -> bool:
	if dead:
		return false
	health -= amount
	if health > 0.0:
		velocity += v * 0.6
		_react(at, "Hips", v.normalized())
		ShooterFx.sound("hurt", model.at_bone("Head"), 0.0, 6.0)
		return false
	_die(v * 1.05 + Vector3.UP * clampf(v.length() * 0.22, 0.5, 3.0))
	return true


# --- every frame -----------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if dead:
		_lie(dt)
		return
	_bump_lock = maxf(0.0, _bump_lock - dt)
	_senses(dt)
	_think(dt)
	var p := _move(dt)
	_attack(dt)
	_speak(dt)
	var l := model.layer
	l.look_alpha = AglsMovement.map_range_clamped(detection, 0.2, 0.5, 0.0, 1.0)
	l.look_at_point = target.global_position + Vector3.UP * 1.5 if target else Vector3.INF
	if target:
		var to := (target.global_position - global_position).normalized()
		l.enemy_side = AglsMovement.map_range_clamped(to.dot(Basis(Vector3.UP, model.core.mesh_yaw).x if not is_nan(model.core.mesh_yaw) else Vector3.RIGHT), -1.0, 1.0, 1.0, 0.0)
	if _fall_down:
		var m := model.core.montage
		if m.is_empty() or float(m["t"]) + dt * float(m["rate"]) >= float(m["end"]):
			_start_crawling()                 # (before the matching takes over again, so that it lies already)
	_detail_t -= dt
	if _detail_t <= 0.0:
		_detail_t = _detail_every
		model.lod = AglsDetail.state(self)
	model.seen = AglsDetail.in_view(self)
	l.look_alpha = l.look_alpha if model.lod < 2 else 0.0
	model.animate(dt, {"pos": global_position, "vel": Vector3(velocity.x, 0, velocity.z), "accel": _input * float(p["max_accel"]), "params": p,
		"capsule_yaw": _yaw, "control_yaw": control_yaw, "gait": gait, "movement_state": AglsZombieCore.STATE_CRAWL if crawling else AglsZombieCore.STATE_GROUNDED,
		"colliding": _pressed > 0.15})


## Growls and groans: AGLS's own are not to be read from its files, these are
## artisticdude's (CC0).
func _speak(dt: float) -> void:
	_voice -= dt
	var at := model.at_bone("Head")
	if _growl.x >= 0.0:
		var t := float(model.core.montage.get("t", -1.0))
		if t >= _growl.x:
			ShooterFx.sound("scream", at, 3.0, 10.0)
			_growl.x = -1.0
			_voice = 3.0
	if _voice <= 0.0:
		if mind == Mind.SIGHT:
			ShooterFx.sound("attack", at, -2.0, 6.0)
			_voice = _rng.randf_range(1.2, 2.8)
		else:
			ShooterFx.sound("groan", at, -6.0, 5.0)
			_voice = _rng.randf_range(3.5, 8.0)


## Dead: the body lies; the pool under him spreads once.
func _lie(dt: float) -> void:
	_since += dt
	if _since > 1.6 and _since - dt <= 1.6:
		var at := model.at_bone("UpperChest")
		if model.ragdoll:
			at = (model.ragdoll.bodies["UpperChest"] as Node3D).global_position
		var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * 0.3, at + Vector3.DOWN * 1.5)
		q.collision_mask = 1
		var h := get_world_3d().direct_space_state.intersect_ray(q)
		if not h.is_empty():
			ShooterFx.stain(get_tree().current_scene, h["position"], h["normal"], 1.5, 9.0)

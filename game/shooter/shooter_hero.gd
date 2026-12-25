class_name ShooterHero
extends CharacterBody3D
## A Mauritanian man (AglsMan) with AGLS's AK-47, cover and rifle animations.
##
## Keyboard and mouse: WASD move, mouse look, right button aim, left button
## fire, E take/leave cover, R reload, Shift sprint, Ctrl walk, Tab swap
## shoulder, 1 the rifle, 2 the M9, 3 the Desert Eagle (its key again: one hand
## or two), V a blow with the rifle's butt.
## A demo or a test drives the same `ctl` dictionary (autopilot = true).
##
## AGLS parts: the cover component (AglsCover, a port of Cpp_CoverSystemV2),
## the Rifle overlay state (AglsRifleLayer: AGLS's rifle pose / aim sweep
## clips, ALS v4 aiming values, hand_RifleSocket), AGLS's cover, reload and
## shot-recoil clips. Base locomotion is the boy's own (BoyModel).

signal shot(hit: bool, killed: bool, headshot: bool)
signal weapon_changed(title: String, how: String)
signal no_room
signal hurt(amount: float)
signal took(what: String, at: Vector3)     # a blow given, a man thrown down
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
## AGLS stance (ALS_Base_CharacterBP): CMC CrouchedHalfHeight 60 cm (UE's
## Crouch: the capsule shrinks at once); the crawl capsule eases to 40 cm
## (Crawl-DoEveryFrame: FInterpTo, speed 4).
const CROUCH_HALF := 0.60
const CRAWL_HALF := 0.40
const CRAWL_CAPSULE_INTERP := 4.0
## IMC_GDCMotionMatching: Left Alt is IA_Crouch with InputTriggerTap
## (released within 0.4 s) and IA_Crawling with InputTriggerHold (0.5 s, once).
const STANCE_TAP := 0.4
const CRAWL_HOLD := 0.5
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
var rifle: Rifle              # the weapon in his hands (the AK or a pistol)
## All he carries: the rifle on his back, AGLS's pistols in the holster. _put is
## how far each is put away (0 in his hands, 1 on its place), _mags what is in
## each and what is left for it.
var guns: Array[Rifle] = []
var gun := 0
var _put: Array[float] = []
var _mags: Array = []
var _swap := {}               # a change of weapon under way
var _empty: Node3D            # what the layers hold while both hands are free
var layer: AglsRifleLayer
var hands: AglsRifleLayer
var cover: AglsCover
var climbing: AglsClimbing
var traversal: AglsTraversal
var vehicle: AglsVehicle
var drive_hands: DriveHands
var wading := 0.0                # how deep he stands in water, metres (the level sets it)
var _deep := false               # over his knees
var looting: AglsLooting         # taking things and opening what holds them (the ruined city)
var hint := ""                # what E would do here

## Who he is (tools/people/cast.py; "" the scavenger) and whom he does not shoot at.
var person := ""
var side := "crew"

var ctl := {"move": Vector2.ZERO, "look": Vector2.ZERO, "aim": false, "fire": false, "cover": false,
	"reload": false, "sprint": false, "swap": false, "walk": false, "weapon": 0}
var autopilot := false
## AGLS DesiredGait (ALS_Base_CharacterBP): the walk key toggles walking and
## running (from a sprint it walks), sprint overrides it, and letting go of
## sprint returns to the run.
var gait: int = AglsMovement.Gait.RUN
var state := "MOVE"           # MOVE, COVER, CLIMB (ledges, traversal), ROLL, DRIVE, DEAD; and for the others WORK, RIDE (on a truck's bed)
var health := 100.0
var ammo := Rifle.MAG_SIZE
var reserve := 150
var dead := false
var kills := 0
var shots_fired := 0
var shots_hit := 0
var aim_w := 0.0
var climbs := true            # takes hold of what is before him when his feet leave the ground
var bite := 1.0               # what of a round's worth his do to people (the dead take all of it)
var cover_normal := Vector3.ZERO
var cover_low := false
var cover_side := "R"         # AGLS LeftSideCover: which way he looks along the wall
var cover_edge := 0           # +1 / -1: the wall ends on that side (facing it)
var _cover_wall := {}
var _cover_moving := false
var _peek := 0.0
var _crouch := 0.0            # 0..1 crouched (cover); the camera drops with it
var crouched := false         # Stance Crouching (CMC crouch)
var crawling := false         # MovementState Crawl
var _alt_t := -1.0            # how long Left Alt has been held (-1 up)
var _alt_used := false        # this press already did something
var _half := HALF_HEIGHT      # the capsule's half height now
var _half_target := HALF_HEIGHT
var _cap: CapsuleShape3D
var _col: CollisionShape3D
var _last_vel_yaw := 0.0      # LastVelocityRotation (yaw)
var _crawl_cam := 0.0
var _cam_aim := 0.0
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
var _aim_fade := OverlayFade.new()    # the Aiming state's weight
var _ready_fade := OverlayFade.new()  # Ready over Relaxed
static var _OLD_FADES := OS.get_cmdline_user_args().has("fades=old")   # audit: raised and lowered in 0.2 s
var _aim_on := false                  # what the overlay's rotation mode is told
var _rifle_state := RifleState.RELAXED
var _rifle_state_t := 0.0
var _reload_time := 3.0
var _roll := {}
## AGLS's OverlayOverride_NotifyState (every MMAM_Neutral_Roll_* montage:
## OverlayOverrideState 2 over its window) switches the rifle overlay to its
## override pose. The montage keeps playing through its blend out, so the
## window can close after the roll has handed back to locomotion.
const ROLL_OVERLAY_OVERRIDE := 2
var _ovr_left := 0.0
var _taps := {}               # key -> last press time (double-tap rolls)
var _air_t := 0.0
var _montage := {}             # the traversal montage whose curves are in the pose: {clip, t, w}
static var _HARD_CURVES := OS.get_cmdline_user_args().has("montagecurves=hard")   # audit
var _carry := false            # a mantle with the rifle in the right hand
static var _OLD_SLING := OS.get_cmdline_user_args().has("sling=old")   # audit: muzzle up, placed by eye
static var _NO_EQUIP := OS.get_cmdline_user_args().has("equip=off")
var _was_slung := false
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
	add_to_group("people")
	collision_layer = 2
	collision_mask = 1 | 4
	floor_snap_length = 0.5
	floor_max_angle = deg_to_rad(50.0)
	wall_min_slide_angle = 0.0                    # (UE's SlideAlongSurface has no least angle: he slips in at a door's edge)
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RADIUS
	cap.height = HALF_HEIGHT * 2.0
	col.shape = cap
	col.position.y = HALF_HEIGHT
	add_child(col)
	_cap = cap
	_col = col
	# a Mauritanian man in a T-shirt, AGLS animation only (AglsMan)
	model = AglsMan.new()
	(model as AglsMan).mm_v2 = true
	add_child(model)
	model.build({"person": person} if person != "" else {"survivor": not OS.get_cmdline_user_args().has("classic_hero")})
	(model as AglsMan).trod.connect(_trod)
	rifle = Rifle.new()
	guns = [rifle]
	if Pistol.available() and person == "":
		guns.append(Pistol.make("m9"))
		guns.append(Pistol.make("deagle"))
	for g in guns:
		model.add_child(g)
		AglsMan.ride(g)
		_put.append(0.0 if g == rifle else 1.0)
		_mags.append([g.mag_size, g.mag_size * (5 if g == rifle else 4)])
	_empty = Node3D.new()
	model.add_child(_empty)
	if guns.size() > 1:
		_holster = _make_holster()
		model.add_child(_holster)
		AglsMan.ride(_holster)
	var l := AglsRifleLayer.equip(model, rifle)
	layer = l[0]
	hands = l[1]
	_fade_overlay = PoseFade.bracket(model.skel, layer, layer)
	_fade_hands = PoseFade.bracket(model.skel, hands, hands)
	_fade_ground = PoseFade.bracket(model.skel, model._plant, model._ik)
	model.skel.skeleton_updated.connect(_on_pose)
	_post_inertia = BoyInertia.new()
	_post_inertia.name = "PostInertia"
	model.skel.add_child(_post_inertia)
	# before the blade tracker, which must stay last
	for c in model.skel.get_children():
		if c.get_script() and c.get_script().get_global_name() == "BladeTracker":
			model.skel.move_child(_post_inertia, c.get_index())
	drive_hands = DriveHands.new()
	drive_hands.name = "DriveHands"
	drive_hands.model = model
	model.skel.add_child(drive_hands)
	drive_hands.active = false
	if AglsLooting.available():
		looting = AglsLooting.new()
		looting.name = "Looting"
		looting.hero = self
		model.skel.add_child(looting)
	model.finish_stack()
	_reload_time = _clip_length(rifle.reload_clip)
	cover = AglsCover.new(self, RADIUS, HALF_HEIGHT)
	climbing = AglsClimbing.new(self, model)
	traversal = AglsTraversal.new(self, RADIUS, HALF_HEIGHT)
	vehicle = AglsVehicle.new(self)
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
	ctl["strike"] = Input.is_key_pressed(KEY_V)
	ctl["sprint"] = Input.is_key_pressed(KEY_SHIFT)
	ctl["swap"] = Input.is_key_pressed(KEY_TAB)
	ctl["walk"] = Input.is_key_pressed(KEY_CTRL)      # IA_Walk
	ctl["light"] = Input.is_key_pressed(KEY_F)
	ctl["weapon"] = 1 if Input.is_key_pressed(KEY_1) else (2 if Input.is_key_pressed(KEY_2) else (3 if Input.is_key_pressed(KEY_3) else 0))      # IA_FastEquip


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
	_butt_cd = maxf(0.0, _butt_cd - delta)
	if looting and looting.busy():
		looting.tick(delta)
	if not dead:
		_clip_tick(delta)
		if _clip != "" and state == "MOVE":
			ctl["move"] = Vector2.ZERO                             # (a blow takes all of him)
			ctl["aim"] = false
			ctl["fire"] = false
		elif _pressed("strike"):
			_try_strike()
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
	_hip_t = maxf(0.0, _hip_t - delta)
	var want_aim := (bool(ctl["aim"]) or bool(ctl["fire"]) or _hip_t > 0.0) and state != "DRIVE"
	# raising the aim waits on the rifle coming back round from the back
	# after a climb or a roll (the grip would swing between relaxed and aimed)
	var raise_rate := lerpf(7.0, 2.5, smoothstep(0.0, 1.0, _act_w))
	aim_w = move_toward(aim_w, 1.0 if want_aim and _reload_t < 0.0 and not layer.equipping() else 0.0, delta * (raise_rate if want_aim else 5.0))
	# a roll keeps AGLS's rotation mode, so the rifle overlay stays in its aim
	# state while the aim is held: the roll's OverlayOverride window (0.33 to
	# 1.17 s) is what takes the arms, blending in and back out over 0.3 s.
	# Climbing slings the rifle. Audit: -- rollaim=off (aim dropped for rolls).
	if state == "CLIMB" or (state == "ROLL" and OS.get_cmdline_user_args().has("rollaim=off")):
		aim_w = 0.0
	_aim_on = want_aim and _reload_t < 0.0 and not layer.equipping() and state != "CLIMB"
	_aim_slower = 7.0 / raise_rate
	# the camera eases between the aim and the normal view (it used to snap
	# out at a roll's start and back at its end). AGLS's camera director picks
	# its rig by the rotation mode (GCR_Aiming_* while Aiming), which a roll
	# does not change: an aimed roll keeps the aiming camera while the aim is
	# held (it pulled out and back in). Audit: -- rollcam=out.
	var cam_aim := smoothstep(0.0, 1.0, aim_w)
	if state == "ROLL" and want_aim and _reload_t < 0.0 and not OS.get_cmdline_user_args().has("rollcam=out"):
		cam_aim = 1.0
	_cam_aim = move_toward(_cam_aim, cam_aim, delta * 4.0)
	cam.aim_amount = _cam_aim
	hint = vehicle.prompt(delta) if AglsVehicle.available() else ""
	if looting and hint == "":
		hint = looting.prompt(delta)
	if _pressed("cover") and state == "MOVE" and AglsVehicle.available() and vehicle.try_enter():
		_enter_drive()
	elif _pressed("cover") and state == "MOVE" and looting and not looting.busy() and looting.try_use():
		pass
	elif _pressed("cover") and state in ["MOVE", "COVER"] and not crawling and (not crouched or _try_uncrouch()):
		if state == "COVER":
			_leave_cover()
		else:
			_try_cover()
	if state == "MOVE":
		var roll: Vector2 = ctl.get("roll", Vector2.ZERO)
		if _stance_input(delta):
			pass
		elif crawling:
			pass                  # no roll, jump or ledges from the crawl
		elif roll != Vector2.ZERO and is_on_floor() and (not crouched or _try_uncrouch()):
			_start_roll(roll)
		elif _pressed("jump"):
			if crouched:
				_try_uncrouch()   # ALS JumpAction: crouching, the jump stands him up
			else:
				_jump()
		elif climbs and not is_on_floor() and not _NO_AIR_TRAVERSAL and climbing.try_traversal_in_air(_cam_basis_move(), test_move(global_transform, Vector3.DOWN * 0.04)):
			state = "CLIMB"
			_carry = true
		elif climbs and not is_on_floor() and _air_t > 0.12 and climbing.try_grab_in_air(_cam_basis_move() if _cam_basis_move().length() > 0.3 else -global_basis.z):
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
		"WORK":
			_work(delta)
		"RIDE":
			_ride(delta)
		"DRIVE":
			vehicle.tick(delta)
			if not vehicle.active():
				cam.vehicle = null
				cam.exclude = [get_rid()]
	if state not in ["CLIMB", "ROLL", "DRIVE", "WORK"]:
		_weapon(delta)
	_animate(delta)
	_prev = ctl.duplicate()


## What he has found goes where it is of use: rounds to the guns, medicine and
## food to him; the rest is counted (CityLoot.bag).
func gain(what: String, n: int) -> void:
	match what:
		"rounds", "magazine":
			if gun == 0:
				reserve += n
			else:
				_mags[0][1] += n
		"pistol":
			if gun > 0:
				reserve += n
			elif _mags.size() > 1:
				_mags[_last_pistol][1] += n
		"medicine":
			health = minf(100.0, health + 45.0)
		"food":
			health = minf(100.0, health + 18.0)
		"water", "tea":
			health = minf(100.0, health + 10.0)


## What only the others do (Fighter).
func _work(_delta: float) -> void:
	pass


func _ride(_delta: float) -> void:
	pass


## Into the vehicle: the camera backs off behind it (AGLS's own spring arm).
func _enter_drive() -> void:
	_reload_t = -1.0
	cam.vehicle = vehicle.car
	cam.exclude = [get_rid(), vehicle.car.get_rid()]


var _armed := true            # false: his rifle lies on the ground
var _hip_t := 0.0             # a click without aiming keeps the pistol up this long
var _aim_slower := 1.0


func _clip_length(clip: String) -> float:
	return model.anim.get_animation(clip).length if model.anim.has_animation(clip) else 3.0


# --- a blow with the rifle ----------------------------------------------------------

const BUTT := 1.55            # how near for it
const BUTT_AGAIN := 1.35
## [clip, when it lands, how long]: AGLS's own.
const BUTTS := [["agls_melee/AGLS_MeleeFight_Rifle_AttackSingle_01", 0.42, 1.30], ["agls_melee/AGLS_MeleeFight_Rifle_AttackSingle_02", 0.42, 1.33]]
var _clip := ""               # a whole-body clip of the moment
var _clip_t := 0.0
var _clip_end := 0.0
var _then := ""
var _butt := {}
var _butt_cd := 0.0
var _blows := 0


## A clip that takes all of him (a blow, a fall, getting up).
func play(clip: String, secs := -1.0, then := "", from := 0.0) -> void:
	_clip = clip
	_clip_t = from
	_clip_end = from + (secs if secs > 0.0 else _clip_length(clip))
	_then = then


func _clip_tick(delta: float) -> void:
	if _clip == "":
		return
	_clip_t += delta
	if not _butt.is_empty() and _clip_t >= float(_butt["at"]):
		_land()
	if _clip_t >= _clip_end - 0.12:
		var next := _then
		_clip = ""
		_then = ""
		if next != "":
			_clip_over(next)


func _clip_over(_next: String) -> void:
	pass


## V: at the nearest of the dead before him or upon him, or at the air.
func _try_strike() -> void:
	if state != "MOVE" or crawling or crouched or _clip != "" or _butt_cd > 0.0 or rifle.hold != "rifle" or not _armed or layer.equipping() or not is_on_floor():
		return
	var best: Node3D = null
	var bs := BUTT + 0.35
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		if z.dead or z.crawling or absf(z.global_position.y - global_position.y) > 0.9:
			continue
		var to := z.global_position - global_position
		var s := to.length() + (0.0 if to.normalized().dot(cam.flat_forward()) > 0.0 else 0.5)
		if s < bs:
			bs = s
			best = z
	if side != "":
		for p: ShooterHero in get_tree().get_nodes_in_group("people"):
			if p.side != side and not p.dead and p.global_position.distance_to(global_position) < bs:
				bs = p.global_position.distance_to(global_position)
				best = p
	_reload_t = -1.0
	_strike(best)


## The butt of the rifle, AGLS's own clip; it throws him back a step.
func _strike(z: Node3D) -> void:
	var b: Array = BUTTS[_blows % BUTTS.size()]
	_blows += 1
	if not model.anim.has_animation(b[0]):
		_butt_cd = 3.0
		return
	var to := z.global_position - global_position if z else cam.flat_forward()
	_face_yaw = atan2(-to.x, -to.z)
	rotation.y = _face_yaw
	movement.target_yaw = _face_yaw
	_butt = {"on": z, "at": b[1]}
	_butt_cd = BUTT_AGAIN
	play(b[0], float(b[2]))
	layer.play_action(b[0], 0.12)


## A foot of his has come down: it is heard (Footfalls).
func _trod(at: Vector3) -> void:
	if state == "MOVE" and is_on_floor() and Vector2(velocity.x, velocity.z).length() > 0.5:
		Footfalls.step(at, get_world_3d(), movement.gait, crouched, self if person == "" else null)


func _land() -> void:
	var z: Node3D = _butt["on"]
	_butt = {}
	if z == null or not is_instance_valid(z) or z.global_position.distance_to(global_position) > BUTT + 0.55:
		return
	var dir := (z.global_position - global_position)
	dir.y = 0.0
	dir = dir.normalized()
	var at := z.global_position + Vector3.UP * 1.45
	ShooterFx.sound("hit_heavy", at, 2.0)
	took.emit("butt", at)
	if z is Zombie:
		var q := z as Zombie
		if not q.dead:
			q.take_hit(9.0, global_position, q.model.at_bone("Head"), dir, false, "UpperChest")
			if not q.dead:
				q.velocity += dir * 3.2
				if not q.crawling and not q._fall_down:
					q.model.play("MM_Zombie_BumpHit_FF_to_BF", 0.0, 1.0, 1.28, 0.12, 0.3)
	elif z is Fighter:
		(z as Fighter).knock_down(global_position)


# --- changing weapons ---------------------------------------------------------------

const TO_RIFLE := "agls_pistol/ALSv2_UnEquipPistol1H_EquipRifle_Stand"
const PUT_TIME := 0.08        # AGLS snaps a weapon to its place at the notify; eased here


## AGLS's FastEquip: weapon i to his hands (0 the rifle). The clip that puts one
## away and draws the other is AGLS's own; from one pistol to the other it is
## the holstering clip up to the holster and the drawing clip from there. The
## weapon in his hands already, a pistol, goes from two hands to one or back.
func take_weapon(i: int) -> void:
	if i < 0 or i >= guns.size() or dead or state not in ["MOVE", "COVER"] or not _swap.is_empty() or layer.equipping():
		return
	if i == gun:
		if rifle is Pistol and _reload_t < 0.0:
			rifle.hold = "1h" if rifle.hold == "2h" else "2h"
			layer.set_hold(rifle.hold, rifle.pose_set, true)
			weapon_changed.emit(rifle.title, "one hand" if rifle.hold == "1h" else "two hands")
		return
	_reload_t = -1.0
	var to := guns[i]
	var clip := ""
	var low := "Crouch" if crouched else "Stand"
	if to.hold == "rifle":
		clip = TO_RIFLE
	elif rifle.hold == "rifle":
		clip = "agls_pistol/ALSv2_UnEquipRifle_EquipPistol_%s_Stand" % to.hold.to_upper()
	else:
		clip = "agls_pistol/ALSv2_UnEquipPistol%s_%s" % [rifle.hold.to_upper(), low if rifle.hold == "1h" else "Stand"]
	_swap = {"to": i, "from": gun, "gone": false, "socket": Transform3D.IDENTITY, "draw": ""}
	if to.hold != "rifle" and rifle.hold != "rifle":
		_swap["draw"] = "agls_pistol/ALSv2_Equip_Pistol_%s_%s" % [to.hold.to_upper(), low]
	_post_inertia.transition(0.2)
	if crawling or not model.anim.has_animation(clip):       # lying down AGLS has no clip for it
		_let_go()
		_take()
		return
	layer.play_action(clip)
	ShooterFx.sound("swap", global_position + Vector3.UP * 1.2, -4.0)


## The weapon leaves his hand for its place ...
func _let_go() -> void:
	_swap["socket"] = hands.held_socket()
	_swap["gone"] = true
	_mags[gun] = [ammo, reserve]
	_hold_node(_empty)


## ... and the other one comes to it: the overlay is that weapon's from here on.
func _take() -> void:
	gun = _swap["to"]
	rifle = guns[gun]
	ammo = _mags[gun][0]
	reserve = _mags[gun][1]
	_reload_time = _clip_length(rifle.reload_clip)
	layer.holding = rifle.hold
	_hold_node(rifle)
	_swap = {}
	weapon_changed.emit(rifle.title, "" if rifle.hold == "rifle" else ("one hand" if rifle.hold == "1h" else "two hands"))


func _hold_node(n: Node3D) -> void:
	for l in model.skel.get_children():
		if l is AglsRifleLayer:
			(l as AglsRifleLayer).rifle = n


func _swap_tick(delta: float) -> void:
	for i in guns.size():
		var away := i != gun or (not _swap.is_empty() and bool(_swap["gone"]))
		_put[i] = move_toward(_put[i], 1.0 if away else 0.0, delta / PUT_TIME)
		# only one pistol fits the holster: the other is in the pack
		guns[i].visible = not dead and (not away or i == 0 or i == _holstered() or _put[i] < 1.0) and not vehicle.guns_hidden()
	if _holster:
		_holster.visible = not dead
	if _swap.is_empty():
		return
	var d: Array = AglsRifleLayer.DRAWS.get(layer.action, [])
	var to := guns[int(_swap["to"])]
	if d.is_empty():                       # stopped by something else (a climb, a fall): straight to the new weapon
		if not _swap["gone"]:
			_let_go()
		layer.set_hold(to.hold, to.pose_set)
		_take()
		return
	if layer.hold != to.hold or layer.pose_set != to.pose_set:
		layer.set_hold(to.hold, to.pose_set)       # what the clip will fade into (hidden under it)
		_rifle_state = RifleState.RELAXED          # (the overlay state machines' entry state)
		_rifle_state_t = 0.0
		_ready_fade.set_now(0.0)
		_aim_fade.set_now(0.0)
	if not _swap["gone"] and layer.action_t >= float(d[0]):
		_let_go()
		if _swap["draw"] != "":
			var next: String = _swap["draw"]
			layer.play_action(next)
			layer.action_t = float(AglsRifleLayer.DRAWS[next][1]) - 0.02
			return
	if layer.action_t >= float(d[1]):
		_take()


## Which pistol is in the holster (or came out of it last).
func _holstered() -> int:
	if gun > 0:
		return gun
	return _last_pistol


var _last_pistol := 1


## Where a weapon is kept: the rifle on the pack, the pistol on the right hip,
## where AGLS's drawing clip reaches for it.
var _hip_rel := Transform3D.IDENTITY
var _hip_set := false
func _kept_at(i: int) -> Transform3D:
	if guns[i].hold == "rifle":
		return _sling()
	return (model.skel.global_transform * model.skel.get_bone_global_pose(model.skel.find_bone("Hips"))).orthonormalized() * _hip()


## (his hips are not the mannequin's: out from the coat, in the gun's own frame)
const HIP_OUT := Vector3(-0.022, 0.0, 0.0)
func _hip() -> Transform3D:
	if not _hip_set:
		_hip_set = true
		_hip_rel = layer.hip_rest() * Transform3D(Basis.IDENTITY, HIP_OUT)
	return _hip_rel


## The leather one the pistols hang in (tools/zeina/holster.py, modelled in the
## gun's own frame).
var _holster: Node3D
func _make_holster() -> Node3D:
	const DIR := "res://game/art/shooter/"
	var n := (load(DIR + "holster.glb") as PackedScene).instantiate() as Node3D
	var mats := {}
	for k in ["leather", "thread", "brass"]:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		mats[k] = m
	var le: StandardMaterial3D = mats["leather"]
	le.albedo_texture = load(DIR + "leather_colour.jpg")
	le.albedo_color = Color(0.62, 0.5, 0.42)
	le.normal_enabled = true
	le.normal_texture = load(DIR + "leather_normal.jpg")
	le.normal_scale = 1.2
	le.roughness_texture = load(DIR + "leather_orm.jpg")
	le.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	le.ao_enabled = true
	le.ao_texture = load(DIR + "leather_orm.jpg")
	le.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	(mats["thread"] as StandardMaterial3D).albedo_color = Color(0.62, 0.52, 0.36)
	(mats["thread"] as StandardMaterial3D).roughness = 0.95
	(mats["brass"] as StandardMaterial3D).albedo_color = Color(0.55, 0.42, 0.2)
	(mats["brass"] as StandardMaterial3D).metallic = 0.9
	(mats["brass"] as StandardMaterial3D).roughness = 0.45
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var nm := mi.mesh.surface_get_material(i).resource_name
			mi.set_surface_override_material(i, mats.get(nm, le))
	return n


func _place_kept() -> void:
	var sk := model.skel
	if _holster:
		_holster.global_transform = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Hips"))).orthonormalized() * _hip()
	for i in guns.size():
		if _put[i] <= 0.0 or not guns[i].visible or (guns[i] == rifle and _swap.is_empty()):
			continue
		var at := _kept_at(i)
		if _put[i] < 1.0 and not _swap.is_empty() and int(_swap["from"]) == i:
			var hand := (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("RightHand"))).orthonormalized() * (_swap["socket"] as Transform3D)
			at = hand.interpolate_with(at, smoothstep(0.0, 1.0, _put[i]))
		guns[i].global_transform = at


## AGLS_PlayerAnimBP.TurnInPlaceWhenAiming (called when not ShouldMoveC):
## aiming, not in cover, the aim more than 42 deg off the visual root, the
## clip not already turning (|RotationAmount| / slot weight < 0.5): a turn
## montage from ALS_TurnsInPlaceData by side, DeltaAngle = |delta| + 30
## (clamped 0..180), stance and MovementState, played at
## MapRangeClamped(|aim yaw rate|, 150, 500, 1.2, 2.4).
const AIM_TURNS := {
	"stand": [[80.0, "045"], [145.0, "090"], [180.0, "135"]],
	"crouch": [[75.0, "045"], [180.0, "090"]],
	"crawl": [[70.0, "045"], [180.0, "090"]],
}
var _aim_turn := {}
var _aim_turn_t := 0.0      # TurnInPlaceRetrigger timer (s left)
static var _AIMTURN_LOG := OS.get_cmdline_user_args().has("aimturnlog")


func _try_aim_turn(dir: Vector3, cam_yaw: float, mesh_yaw: float) -> bool:
	var am := model as AglsMan
	if am == null or am.core == null or am.stack == null or not am.stack.active:
		return false
	# IsTurnInPlaceAimingC: set on a trigger, cleared by the TurnInPlaceRetrigger
	# timer 0.6 / play rate later (not at the montage's end: a turn can follow
	# while the last one's tail still plays)
	if _aim_turn_t > 0.0:
		return false
	if movement.rotation_mode != AglsMovement.Mode.AIMING or state != "MOVE" or not is_on_floor():
		return false
	if dir.length() > 0.01 or Vector2(velocity.x, velocity.z).length() > 0.1:
		return false
	var delta := -rad_to_deg(angle_difference(mesh_yaw, cam_yaw))   # UE sign: + right
	# |RotationAmount| / clamp(Grounded Slot montage weight, 0.05, 1) < 0.5
	var slot_w := clampf(1.0 if not am.core.montage.is_empty() else 0.0, 0.05, 1.0)
	if absf(delta) <= 42.0 or absf(am.stack.curve("rotationamount")) / slot_w >= 0.5:
		return false
	var kind := "crawl" if crawling else ("crouch" if crouched else "stand")
	var ang := clampf(absf(delta) + 30.0, 0.0, 180.0)
	var tag := ""
	for row in AIM_TURNS[kind]:
		if ang <= float(row[0]):
			tag = row[1]
			break
	var side := "L" if delta < 0.0 else "R"
	var mname: String = {"stand": "MMAM_Neutral_Stand_Turn_%s_%s", "crouch": "MMAM_Neutral_Crouch_Turn_%s_%s",
		"crawl": "MMAM_Crawling_TurnInPlace_%s_%s"}[kind] % [tag, side]
	var mi := AglsMMData.get_data().montage(mname)
	if mi.is_empty():
		return false
	var rate := AglsMovement.map_range_clamped(absf(movement.aim_yaw_rate), 150.0, 500.0, 1.2, 2.4)
	# UE auto blend-out: the default 0.25 s before the end
	var length: float = mi["length"]
	_aim_turn = {"montage": mname, "early": mi["windows"].get("EarlyBlendOut_NotifyState_C", [])}
	am.core.play_montage(String(mi["sequence"]), 0.0, rate, maxf(length - 0.25, 0.05), 0.25, 0.25)
	_aim_turn_t = 0.6 / rate
	return true


## Left Alt (AGLS IMC_GDCMotionMatching): a press at a ledge's edge drops
## onto it (as before); a tap (released within 0.4 s) is IA_Crouch: stand
## <-> crouch, or out of the crawl; a 0.5 s hold is IA_Crawling: into the
## crawl, or out of it. Returns true when the press did something this frame.
func _stance_input(delta: float) -> bool:
	var down := bool(ctl.get("drop", false))
	var did := false
	if down and _alt_t < 0.0:
		_alt_t = 0.0
		_alt_used = false
		if not crawling and is_on_floor() and climbing.try_drop_to_ledge():
			state = "CLIMB"
			_alt_used = true
			return true
	elif down:
		_alt_t += delta
		if _alt_t >= CRAWL_HOLD and not _alt_used:
			_alt_used = true
			did = _end_crawl() if crawling else _start_crawl()
	elif _alt_t >= 0.0:
		if not _alt_used and _alt_t < STANCE_TAP:
			if crawling:
				did = _end_crawl()
			elif crouched:
				did = _try_uncrouch()
			else:
				did = _crouch_down()
		_alt_t = -1.0
	return did


## Crouch (CMC Crouch): the capsule shrinks to CrouchedHalfHeight at once.
func _crouch_down() -> bool:
	if not is_on_floor():
		return false
	crouched = true
	movement.stance = AglsMovement.Stance.CROUCH
	_set_half(CROUCH_HALF, true)
	return true


## UnCrouch (CMC): only where the standing capsule fits.
func _try_uncrouch() -> bool:
	if not crouched:
		return true
	if not _capsule_fits(RADIUS, HALF_HEIGHT, 0.0):
		return false
	crouched = false
	movement.stance = AglsMovement.Stance.STAND
	_set_half(HALF_HEIGHT, true)
	return true


## BPI_Crawl -> CheckCanCrawl: on the ground (the blocking-tag checks of
## AGLS have no counterpart here). MovementState Crawl swaps in the crawl
## preset; the capsule eases down to 40 cm.
func _start_crawl() -> bool:
	if not is_on_floor() or state != "MOVE":
		return false
	crawling = true
	movement.set_crawling(true)
	movement.target_yaw = _face_yaw
	_half_target = CRAWL_HALF
	return true


## BPI_UnCrawl -> CheckCanEndCrawl: a capsule trace at the floor, the
## standing size first (DefCapsuleSize x 0.85, centre half height + 12 cm
## up), then the crouched one (radius, CrouchedHalfHeight + 15 cm, x 0.85);
## if either is clear the crawl ends in Crouching (Stance = Crouching,
## MovementState Grounded: AGLS's get-up clips are crawl -> crouch); if
## neither is, he stays down.
func _end_crawl() -> bool:
	if not _capsule_fits(RADIUS * 0.85, HALF_HEIGHT * 0.85, HALF_HEIGHT + 0.12 - HALF_HEIGHT * 0.85) \
			and not _capsule_fits(RADIUS * 0.85, (CROUCH_HALF + 0.15) * 0.85, CROUCH_HALF + 0.12 - (CROUCH_HALF + 0.15) * 0.85):
		return false
	_leave_crawl(AglsMovement.Stance.CROUCH)
	return true


func _leave_crawl(stance: int) -> void:
	crawling = false
	movement.set_crawling(false)
	crouched = stance == AglsMovement.Stance.CROUCH
	movement.stance = stance
	_half_target = CROUCH_HALF if crouched else HALF_HEIGHT


## Whether a capsule (radius, half height) standing `lift` above the floor
## at his feet is clear of the world.
func _capsule_fits(radius: float, half: float, lift: float) -> bool:
	var sh := CapsuleShape3D.new()
	sh.radius = radius
	sh.height = maxf(half * 2.0, radius * 2.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = sh
	q.transform = Transform3D(Basis.IDENTITY, global_position + Vector3.UP * (half + lift + 0.02))
	q.collision_mask = collision_mask
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _set_half(h: float, now: bool) -> void:
	_half_target = h
	if now:
		_half = h
		_cap.height = h * 2.0
		_col.position.y = h


## The capsule follows its target: the crawl's FInterpTo (speed 4) both
## ways; crouching is immediate (set by _set_half). Airborne, the crawl ends
## (DoOnCrawlingPostCMC: CheckCanCrawl fails -> MovementState Grounded).
func _stance_tick(delta: float) -> void:
	if crawling and not is_on_floor() and _air_t > 0.15:
		_leave_crawl(AglsMovement.Stance.STAND)
	if not is_equal_approx(_half, _half_target):
		var d := _half_target - _half
		_half = _half_target if absf(d) < 0.002 else _half + d * clampf(delta * CRAWL_CAPSULE_INTERP, 0.0, 1.0)
		_cap.height = maxf(_half * 2.0, RADIUS * 2.0)
		_col.position.y = _half


## Space: an AGLS traversal action if the obstacle ahead fits one, else a
## ledge to jump up and hang from, else a plain jump.
static var _NO_AIR_TRAVERSAL := OS.get_cmdline_user_args().has("airtraversal=off")  # audit
static var _OLD_TRAVERSAL := OS.get_cmdline_user_args().has("traversal=old")  # audit
func _jump() -> void:
	if not is_on_floor():
		# BaseJumpFunction, MovementState InAir:
		# CheckAndStartTraversalAction(InAirTraceSettings)
		var ad := _cam_basis_move()
		if ad.length() >= 0.3 and not _NO_AIR_TRAVERSAL:
			var ar := traversal.check(ad)
			if ar["valid"] and int(ar.get("action", 0)) != 0 and climbing.start_traversal(ar):
				state = "CLIMB"
				_carry = true
		return
	var dir := _cam_basis_move()
	if dir.length() < 0.3:
		dir = -global_basis.z
	var r := traversal.check(dir)
	if r["valid"] and int(r.get("action", 0)) != 0:
		if not _OLD_TRAVERSAL and climbing.start_traversal(r):
			state = "CLIMB"
			_carry = true
			return
		var p := traversal.plan(r)
		if not p.is_empty():
			rotation.y = atan2(-(r["into"] as Vector3).x, -(r["into"] as Vector3).z)
			climbing._start(p["clip"], p["to"], "")
			state = "CLIMB"
			_carry = String(p["clip"]).ends_with("AGLS_N_Mantle_1m_RH") and not AglsTraversal._SLING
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
## AGLS roll (ALS_AnimMan_CharacterBP.GetRollAnimation ->
## AGLS_Player_RollMontagesResult -> ALS_Base_CharacterBP.TryPlayRollMontage).
## GetRollAnimation: in the Velocity rotation mode DirectionState stays F;
## Looking / Aiming match the move axes (Forward, Right; no rotation) to
## these vectors with tolerance 0.2 (UE Vector Equals).
const ROLL_DB := "PSD_Dense_Rolls"
const ROLL_DIRS := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(1, -1), Vector2(0, 1),
	Vector2(0, -1), Vector2(-1, 0), Vector2(-1, 1), Vector2(-1, -1)]
## DirectionState per vector: F F FR FL R L B BR BL. (AGLS's BL vector is a
## copy of BR, (-1, 1), so back-left would fall through to F: corrected.)
const ROLL_STATE := [0, 0, 1, 2, 3, 4, 5, 6, 7]
## AGLS_Player_RollMontagesResult: DirectionDiagonal -> montages (row masks
## 1 2 4 8 16 16 224).
const ROLL_CHOOSER := {0: ["MMAM_Neutral_Roll_Run_F"], 1: ["MMAM_Neutral_Roll_Run_FR"],
	2: ["MMAM_Neutral_Roll_Run_FL"], 3: ["MMAM_Neutral_Roll_Run_RL"],
	4: ["MMAM_Neutral_Roll_Run_LL", "MMAM_Neutral_Roll_Run_LR"],
	5: ["MMAM_Neutral_Roll_Run_B"], 6: ["MMAM_Neutral_Roll_Run_B"], 7: ["MMAM_Neutral_Roll_Run_B"]}


func _roll_direction_state(axes: Vector2) -> int:
	if movement.rotation_mode == AglsMovement.Mode.VELOCITY:
		return 0
	for i in ROLL_DIRS.size():
		var d: Vector2 = ROLL_DIRS[i]
		if absf(axes.x - d.x) <= 0.2 and absf(axes.y - d.y) <= 0.2:
			return ROLL_STATE[i]
	return 0


## A double-tap. The montages for the direction are motion matched against
## the pose history inside their PoseSearchBranchIn windows (start clip and
## time); the roll then plays from there with root motion, its
## RootMotionModifier_SkewWarp (rotation only, RollWarping window) turning
## him so the clip's travel (root 0.1 -> 0.3 s) lines up with the input
## (camera-relative; none: the camera's forward); it hands back to
## locomotion at its BP_NotifyState_MontageBlendOut (0.25 s blend).
func _start_roll(_input: Vector2) -> void:
	var mv: Vector2 = ctl["move"]
	if mv.length() < 0.1:
		mv = _input           # the tapped key (held, it is the move input too)
	# Move_Forward / Move_Right axes as UE's keyboard 2D axis gives them
	var axes := Vector2(mv.y, mv.x)
	var m := maxf(absf(axes.x), absf(axes.y))
	if m > 1e-3:
		axes /= m
	var data := AglsMMData.get_data()
	var montages: Array = ROLL_CHOOSER[_roll_direction_state(axes)]
	var windows := {}
	var info := {}
	for mn in montages:
		var mi := data.montage(mn)
		if mi.is_empty():
			continue
		var bi: Array = mi["windows"].get("AnimNotifyState_PoseSearchBranchIn", [0.0, 0.0])
		windows[String(mi["sequence"])] = Vector2(bi[0], bi[1])
		info[String(mi["sequence"])] = mi
	if windows.is_empty():
		return
	var seq := String(windows.keys()[0])
	var t0: float = (windows[seq] as Vector2).x
	var am := model as AglsMan
	if am and am.core and not am.core.last.is_empty() and am.core.traj.times.size() >= 2 \
			and not am.core.history.pose.is_empty():
		var c := am.core
		var r := c.matcher.branch_in(ROLL_DB, windows, {"traj": c.traj, "pose": c.history.pose,
			"mesh_yaw": c.mesh_yaw if not is_nan(c.mesh_yaw) else _face_yaw, "origin": c.traj.position_at(0.0),
			"interaction": c.interaction})
		if not r.is_empty():
			seq = String(r["clip"])
			t0 = float(r["time"])
	var clip := "agls_react/" + seq
	if model.anim.get_animation(clip) == null:
		return
	var mi: Dictionary = info[seq]
	# the warp target: InputsValue (Forward, Right) by the control yaw
	var cf := cam.flat_forward()
	var cr := cf.cross(Vector3.UP)
	var want := (cf * axes.x + cr * axes.y) if axes.length() > 1e-3 else cf
	var travel := climbing.root_at(clip, 0.3) - climbing.root_at(clip, 0.1)
	var target := AglsMovement.yaw_of(want) - AglsMovement.yaw_of(travel)
	var warp: Array = mi["windows"].get("AnimNotifyState_MotionWarping", [0.0, 0.0])
	var bo: Array = mi["windows"].get("BP_NotifyState_MontageBlendOut_C", [mi["length"], mi["length"]])
	var ov: Array = mi["windows"].get("OverlayOverride_AnimNotify_C", [INF, INF])
	# the notify's Montage_Stop takes its BlendOutTime (0.25 s on every roll)
	# with the montage's own BlendOut option
	var bo_opt: Array = mi.get("blend_out", [0.25, "Linear"])
	_roll = {"clip": clip, "seq": seq, "t": t0, "end": float(bo[0]), "warp_end": float(warp[1]),
		"target": target, "blend_out": 0.25, "blend_opt": String(bo_opt[1]), "ovr": Vector2(ov[0], ov[1])}
	climbing.last = clip.get_file()
	model.set("clip_blend", float((mi.get("blend_in", [0.25]) as Array)[0]))   # the montage's BlendIn
	if model is AglsMan:
		var bi: Array = mi.get("blend_in", [0.25, "Linear"])
		(model as AglsMan).blend_in_montage(clip, float(bi[0]), String(bi[1]) if bi.size() > 1 else "Linear")
	state = "ROLL"
	_roll["p0"] = global_position
	_roll["yaw0"] = data.root_yaw_at(seq, t0)
	if OS.get_cmdline_user_args().has("rolllog"):
		print("ROLL start %s t0 %.2f end %.2f axes %s want(cam fwd,right)=%s" % [seq, t0, float(bo[0]), axes, Vector2(want.dot(cf), want.dot(cr))])


func _roll_tick(delta: float) -> void:
	var t0: float = _roll["t"]
	var t1 := minf(t0 + delta, float(_roll["end"]))
	# SkewWarp, rotation only: what is left of the turn to the target is
	# spread over what is left of the window, on top of the clip's own turn
	var data := AglsMMData.get_data()
	var seq := String(_roll["seq"])
	var anim_turn := data.root_yaw_at(seq, t1) - data.root_yaw_at(seq, t0)
	var we: float = _roll["warp_end"]
	if t0 < we:
		var left := data.root_yaw_at(seq, we) - data.root_yaw_at(seq, t0)
		var err := angle_difference(_face_yaw + anim_turn + left, float(_roll["target"]))
		_face_yaw += err * clampf((t1 - t0) / maxf(we - t0, 1e-4), 0.0, 1.0)
	_face_yaw = wrapf(_face_yaw + anim_turn, -PI, PI)
	rotation.y = _face_yaw
	# UE root motion: the step is taken in the clip root's own frame at t0
	# (ExtractRootMotion: Inverse(Prev) * Curr), then turned by the actor,
	# which already carries the clip's turn so far. Without this a clip that
	# turns (Run_B turns 180 deg mid-roll) walked its path back on itself.
	var d := climbing.root_at(_roll["clip"], t1) - climbing.root_at(_roll["clip"], t0)
	d = Basis(Vector3.UP, data.root_yaw_at(seq, t0) - float(_roll["yaw0"])).inverse() * d
	var world := global_basis * d
	velocity.x = world.x / maxf(delta, 0.001)
	velocity.z = world.z / maxf(delta, 0.001)
	velocity.y = 0.0 if is_on_floor() else velocity.y - GRAVITY * delta
	move_and_slide()
	_roll["t"] = t1
	model.clip_override = _roll["clip"]
	model.clip_time = t1
	if model is AglsMan:
		(model as AglsMan).roll_seq = seq
	var ovw: Vector2 = _roll["ovr"]
	layer.override_state = ROLL_OVERLAY_OVERRIDE if t1 >= ovw.x and t1 < ovw.y else 0
	if t1 >= float(_roll["end"]) - 0.0001:
		_ovr_left = ovw.y - t1 if t1 >= ovw.x else 0.0
		if OS.get_cmdline_user_args().has("rolllog"):
			var mv := global_position - (_roll["p0"] as Vector3)
			var cf2 := cam.flat_forward()
			print("ROLL end moved %.2f m (cam fwd %.2f, right %.2f) facing %.0f deg from cam" % [Vector2(mv.x, mv.z).length(), mv.dot(cf2), mv.dot(cf2.cross(Vector3.UP)), rad_to_deg(angle_difference(AglsMovement.yaw_of(cf2), _face_yaw))])
		state = "MOVE"
		model.clip_override = ""
		model.clip_time = -1.0
		# BP_NotifyState_MontageBlendOut (BlendOutCondition 0, Force Blend
		# Out): Montage_Stop at the window's start; the roll keeps playing
		# under the returning locomotion for the blend
		if model is AglsMan and not (model as AglsMan).blend_out_montage(_roll["clip"], t1, float(_roll["blend_out"]), String(_roll["blend_opt"])):
			(model as AglsMan).next_blend = float(_roll["blend_out"])
		movement.target_yaw = _face_yaw
		var keep := Vector2(velocity.x, velocity.z).normalized() * minf(Vector2(velocity.x, velocity.z).length(), RUN)
		velocity = Vector3(keep.x, 0.0, keep.y)


## ALS_AnimBP CalculateVelocityBlend (F: the forward share of the velocity's
## direction, at 12 a second) and CalculateRelativeAccelerationAmount (X:
## forward acceleration over the most he can do): the arm swing's alphas.
var _swing_vel := Vector3.ZERO
func _arm_swing_inputs(delta: float) -> void:
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var inv := Basis(Vector3.UP, _face_yaw).inverse()
	var d := inv * hv.normalized()
	var sum := absf(d.x) + absf(d.z)
	var f := clampf(-d.z / sum, 0.0, 1.0) if hv.length() > 0.1 and sum > 0.0 else 0.0
	layer.run_forward += (f - layer.run_forward) * clampf(delta * 12.0, 0.0, 1.0)
	var acc := (hv - _swing_vel) / maxf(delta, 1e-4)
	_swing_vel = hv
	layer.accel_forward = -(inv * (acc / maxf(movement.max_accel, 0.01)).limit_length(1.0)).z if acc.dot(hv) > 0.0 else 0.0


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
	_overlay_fades(delta, bool(info.get("sprinting", false)) or info.get("state", "MOVE") == "AIR")


## The states' weights by their own transitions (OverlayFade). Relaxed goes to
## Aiming through Ready, both at once, as the graph does.
func _overlay_fades(delta: float, running: bool) -> void:
	var t: Dictionary = OverlayFade.TIMES[layer.hold]
	if _OLD_FADES:
		layer.aiming = smoothstep(0.0, 1.0, aim_w)
		layer.ready_amount = move_toward(layer.ready_amount, 1.0 if _rifle_state == RifleState.READY else 0.0, delta / 0.2)
		return
	if _aim_on:
		_aim_fade.go(1.0, t["raise"], _aim_slower)
	else:
		_aim_fade.go(0.0, t["lower"])
	if state == "CLIMB":
		_aim_fade.set_now(0.0)
	if _rifle_state != RifleState.RELAXED:
		_ready_fade.go(1.0, t["ready"])
		if _aim_fade.value >= 0.999:
			_ready_fade.set_now(1.0)
	else:
		_ready_fade.go(0.0, t["run"] if running else t["relax"])
	layer.aiming = _aim_fade.tick(delta)
	layer.ready_amount = _ready_fade.tick(delta)


func _cam_basis_move() -> Vector3:
	var mv: Vector2 = ctl["move"]
	var f := cam.flat_forward()
	var r := f.cross(Vector3.UP)
	return (f * mv.y + r * mv.x)


## Modify_Deceleration of the traversal montage he comes out of (up to 700 or
## 800 cm/s^2): GetCurveValue reads it off the blended pose, so it goes with
## the montage's weight while it blends out over the locomotion's own. With
## the stick let go he stops sooner. Audit: -- traversebrake=off.
static var _NO_TRAVERSE_BRAKE := OS.get_cmdline_user_args().has("traversebrake=off")
func _montage_braking(mods: Dictionary) -> void:
	if _montage.is_empty() or _NO_TRAVERSE_BRAKE:
		return
	var keys: Array = (AglsClimbing.warp_data(climbing.out_montage).get("curves", {}) as Dictionary).get("Modify_Deceleration", [])
	if keys.is_empty():
		return
	var t := float(_montage["t"])
	var v := float(keys[0][1])
	for i in range(1, keys.size()):
		if t < float(keys[i][0]):
			v = lerpf(float(keys[i - 1][1]), float(keys[i][1]), clampf(inverse_lerp(float(keys[i - 1][0]), float(keys[i][0]), t), 0.0, 1.0))
			break
		v = float(keys[i][1])
	mods["modify_deceleration"] = lerpf(float(mods.get("modify_deceleration", 0.0)), v, smoothstep(0.0, 1.0, float(_montage["w"])))


func _move(delta: float) -> void:
	_aim_turn_t = maxf(0.0, _aim_turn_t - delta)
	var dir := _cam_basis_move().limit_length(1.0)
	var aiming := aim_w > 0.15 or bool(ctl["aim"])
	var cam_yaw := AglsMovement.yaw_of(cam.flat_forward())
	movement.rotation_mode = AglsMovement.Mode.AIMING if aiming else AglsMovement.Mode.VELOCITY
	if _pressed("walk"):
		gait = AglsMovement.Gait.RUN if gait == AglsMovement.Gait.WALK else AglsMovement.Gait.WALK
	if _pressed("sprint"):
		gait = AglsMovement.Gait.SPRINT
	elif bool(_prev.get("sprint", false)) and not bool(ctl["sprint"]):
		gait = AglsMovement.Gait.RUN
	# The marsh holds his legs. A gait's clips belong to its speeds: a run that
	# water slows to a walk is played in tiny steps (Stride Warping shortens
	# them). So, as AGLS takes the sprint away on stairs (AllowedGait), the water
	# takes the sprint, and over the knees the run too.
	_deep = wading > (0.28 if _deep else 0.34)
	movement.desired_gait = gait if wading < 0.12 else mini(gait, AglsMovement.Gait.WALK if _deep else AglsMovement.Gait.RUN)
	var am := model as AglsMan
	var mods := am.curve_mods() if am else {}
	_montage_braking(mods)
	# AGLS: MovementParamsControl tick, then the CMC (spec 4.1)
	movement.tick(delta, velocity, dir, _face_yaw, cam_yaw, is_on_floor(), mods)
	if wading > 0.12:
		movement.max_speed *= lerpf(1.0, 0.82, clampf((wading - 0.12) / 0.5, 0.0, 1.0))
	var hv := movement.calc_velocity(velocity, dir, delta)
	velocity.x = hv.x
	velocity.z = hv.z
	_want_vel = dir * movement.max_speed
	_want_yaw = cam_yaw if aiming else (AglsMovement.yaw_of(dir) if dir.length() > 0.1 else _face_yaw)
	_accel = movement.max_accel
	if is_on_floor() and velocity.y <= 0.0:
		velocity.y = 0.0
		if _air_t > 0.35:
			Footfalls.step(global_position, get_world_3d(), movement.gait, false, self if person == "" else null, 1.6, "land")
		_air_t = 0.0
	else:
		velocity.y -= GRAVITY * delta
		_air_t += delta
	if am:
		am.walk(self, delta, 0.22 if looting and looting.busy() else AglsStepUp.MAX_STEP)       # (not onto the bed beside it)
	else:
		move_and_slide()
	RuinDoor.pushed_by(self, _want_vel, delta)
	# AGLS grounded rotation (spec 4.2)
	var mesh_yaw := _face_yaw
	if am and am.core and not is_nan(am.core.mesh_yaw):
		mesh_yaw = am.core.mesh_yaw
	elif am and am.mm:
		mesh_yaw = _face_yaw + am.mm.yaw_offset
	if Vector2(velocity.x, velocity.z).length() > 0.01:
		_last_vel_yaw = AglsMovement.yaw_of(Vector3(velocity.x, 0.0, velocity.z))
	var core: AglsAnimCore = am.core if am else null
	if core and not core.montage.is_empty():
		# the montage's root motion turns him (no grounded rotation under
		# root motion); moving during its EarlyBlendOut window ends it
		_face_yaw = wrapf(_face_yaw + core.montage_dyaw, -PI, PI)
		core.montage_dyaw = 0.0
		var ew: Array = _aim_turn.get("early", [])
		var mt: float = core.montage["t"]
		if dir.length() > 0.1 and not ew.is_empty() and mt >= float(ew[0]) and mt <= float(ew[1]):
			core.stop_montage(0.25)
		movement.target_yaw = _face_yaw
		_try_aim_turn(dir, cam_yaw, mesh_yaw)
	elif _try_aim_turn(dir, cam_yaw, mesh_yaw):
		pass
	elif crawling:
		var ra := am.stack.curve("rotationamount") if am and am.stack and am.stack.active else 0.0
		_face_yaw = movement.update_crawl_rotation(delta, _face_yaw, velocity, dir, cam_yaw,
				Vector2(velocity.x, velocity.z).length() > 0.01, _last_vel_yaw, mesh_yaw, ra)
	else:
		_face_yaw = movement.update_rotation(delta, _face_yaw, velocity, dir, cam_yaw,
				Vector2(velocity.x, velocity.z).length() > 0.01, mesh_yaw)
	rotation.y = _face_yaw
	if _AIMTURN_LOG and movement.rotation_mode == AglsMovement.Mode.AIMING and dir.length() < 0.01:
		print("AIMTURN cam %.1f face %.1f mesh %.1f montage %s ra %.2f" % [rad_to_deg(cam_yaw), rad_to_deg(_face_yaw), rad_to_deg(mesh_yaw), core.montage.get("clip", "") if core and not core.montage.is_empty() else "-", am.stack.curve("rotationamount") if am and am.stack and am.stack.active else 0.0])
	_stance_tick(delta)
	_crouch = move_toward(_crouch, 1.0 if crouched else 0.0, delta * 3.0)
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
	if int(ctl.get("weapon", 0)) != int(_prev.get("weapon", 0)) and int(ctl.get("weapon", 0)) > 0:
		take_weapon(int(ctl["weapon"]) - 1)
	if gun > 0:
		_last_pistol = gun
	layer.tick_action(delta)
	if _reload_t >= 0.0:
		_reload_sounds(_reload_t, delta)
		_reload_t += delta
		if _reload_t >= _reload_time:
			var take := mini(rifle.mag_size - ammo, reserve)
			ammo += take
			reserve -= take
			_reload_t = -1.0
	if (_pressed("reload") or (ammo == 0 and bool(ctl["fire"]))) and not layer.equipping() and _reload_t < 0.0 and ammo < rifle.mag_size and reserve > 0:
		_reload_t = 0.0
		layer.play_action(rifle.reload_clip, 0.3)       # the montages' BlendIn
		rifle.work("reload")
	elif _pressed("fire") and ammo == 0 and _reload_t < 0.0:
		ShooterFx.sound("dry", rifle.global_position, -8.0)
	# the pistols fire once a pull; a pull while they come up is not lost
	var pull := bool(ctl["fire"])
	if not rifle.automatic:
		if _pressed("fire"):
			_trigger = 0.6
			_hip_t = 0.9
		_trigger = maxf(0.0, _trigger - delta)
		pull = _trigger > 0.0
	if pull and _fire_cd <= 0.0 and ammo > 0 and _reload_t < 0.0 and not layer.equipping() and (aim_w > 0.55 and layer.aiming > 0.8):
		_trigger = 0.0
		_fire_cd = rifle.interval
		_shoot()


var _trigger := 0.0
## [magazine out, magazine in, slide or bolt], seconds into the reload: where
## AGLS's gun clips move those parts (the AK's from his hands).
const RELOAD_SOUNDS := {"rifle": [0.62, 1.55, 2.25], "m9": [0.53, 1.98, 2.47], "deagle": [0.80, 2.0, 2.60]}
func _reload_sounds(t: float, delta: float) -> void:
	var at: Array = RELOAD_SOUNDS.get((rifle as Pistol).kind if rifle is Pistol else "rifle", [])
	for i in at.size():
		if t < float(at[i]) and t + delta >= float(at[i]):
			ShooterFx.sound(["reload_out", "reload_in", "reload_slide"][i], rifle.global_position, 6.0)


func _shoot() -> void:
	ammo -= 1
	shots_fired += 1
	layer.kick(rifle.recoil_clip)
	rifle.work("shot")
	var space := get_world_3d().direct_space_state
	var target := cam.aim_point
	var from := rifle.muzzle.global_position
	var dir := (target - from).normalized()
	var spread := 0.004 + _spread * 0.02 + (0.0 if Vector2(velocity.x, velocity.z).length() < 0.5 else 0.008)
	dir = (dir + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * spread).normalized()
	_spread = minf(_spread + 0.25, 1.0)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * 300.0)
	q.exclude = cam.exclude + friends()
	q.collision_mask = 1 | 2 | 4
	var hit := space.intersect_ray(q)
	var end := from + dir * 300.0
	var hit_enemy := false
	var killed := false
	var head := false
	# a zombie is hit where his body is, not on his capsule; also when he is
	# upon him, past the muzzle
	var dead_man := Zombie.first_on(get_tree(), from - dir * 0.7, dir, 0.7 + (from.distance_to(hit["position"]) if not hit.is_empty() else 300.0))
	if not dead_man.is_empty():
		end = dead_man["at"]
		var z: Zombie = dead_man["zombie"]
		if z.dead:
			z.shot_body(dead_man["bone"], end, dir)
		else:
			head = dead_man["bone"] == "Head"
			killed = z.take_hit(rifle.damage, global_position, end, dir, head, dead_man["bone"], 16.0 if rifle is Pistol else 12.0)
			hit_enemy = true
			shots_hit += 1
			if killed:
				kills += 1
	elif not hit.is_empty():
		end = hit["position"]
		var col = hit["collider"]
		if col is Raider and not (col as Raider).dead:
			var r := col as Raider
			head = end.y - r.global_position.y > r.head_height()
			killed = r.take_hit(HEAD_DAMAGE if head else rifle.damage, from, end, dir, head)
			hit_enemy = true
			shots_hit += 1
			if killed:
				kills += 1
		elif col is ShooterHero:
			var o := col as ShooterHero
			head = end.y - o.global_position.y > o._half * 2.0 - 0.27
			killed = o.take_shot((HEAD_DAMAGE if head else rifle.damage) * bite, from, end, dir, head)
			hit_enemy = true
			shots_hit += 1
			if killed:
				kills += 1
		else:
			ShooterFx.impact(get_tree().current_scene, end, hit["normal"])
	rifle.fire_fx(end)
	cam.shake(0.22)
	ShooterFx.shot_sound(rifle.muzzle.global_position, person == "", rifle.sound)
	get_tree().call_group("zombies", "hear", global_position)
	shot.emit(hit_enemy, killed, head)


## Those on his side: his rounds go past them, and he past theirs.
func friends() -> Array[RID]:
	var out: Array[RID] = []
	for p: ShooterHero in get_tree().get_nodes_in_group("people"):
		if p.side == side:
			out.append(p.get_rid())
	return out


## A round from someone else. Returns true if it killed him.
func take_shot(amount: float, from: Vector3, at: Vector3, dir: Vector3, _head := false) -> bool:
	if dead:
		return false
	ShooterFx.hit_puff(get_tree().current_scene, at, -dir)
	take_hit(amount, from)
	return dead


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
		if vehicle.active():
			vehicle.drop_out()
			cam.vehicle = null
		state = "DEAD"
		model.clip_override = "agls_react/ALSP2_Deaths_Idle_chest_02"
		died.emit()


## A car: it throws him aside, and hurts him by its speed.
func run_over(v: Vector3, car: Node3D) -> void:
	if state in ["DRIVE", "RIDE"]:
		return
	var out := (global_position - car.global_position).slide(v.normalized())
	out.y = 0.0
	out = out.normalized() if out.length() > 0.05 else v.normalized().cross(Vector3.UP)
	velocity = v * 0.5 + out * 4.5 + Vector3.UP * 1.6
	take_hit(clampf((v.length() - 2.0) * 7.0, 5.0, 90.0), car.global_position)


func is_exposed_to(p: Vector3) -> bool:
	# a crouched body behind a low wall is hidden; standing or aiming is not
	var space := get_world_3d().direct_space_state
	var h := 0.9 if _crouch > 0.5 else 1.45
	var q := PhysicsRayQueryParameters3D.create(p, global_position + Vector3.UP * h)
	q.collision_mask = 1
	return space.intersect_ray(q).is_empty()


func _cover_clip() -> String:
	if _clip != "":
		return _clip
	if state != "COVER":
		return ""
	var aiming := aim_w > 0.15
	if aiming:
		if cover_low:
			return ""       # stands up behind the low wall: the base idle
		return COVER_CLIPS["high_aim"] % cover_side if cover_edge != 0 else COVER_CLIPS["high_idle"] % cover_side
	var key := ("low_" if cover_low else "high_") + ("move" if _cover_moving else "idle")
	return COVER_CLIPS[key] % cover_side


## Where in it he is; -1: it plays by itself.
func _cover_time() -> float:
	return -1.0


func _animate(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length()
	var acting := state in ["CLIMB", "ROLL", "DRIVE", "WORK"]
	if not dead and not acting:
		model.clip_override = _cover_clip()
		model.clip_time = _cover_time()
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
		"move_params": movement.params(),
		"gait": movement.gait if state == "MOVE" else -1, "move_input": _cam_basis_move().limit_length(1.0) if state == "MOVE" else Vector3.ZERO,
		"capsule_yaw": _face_yaw, "cam_yaw": AglsMovement.yaw_of(cam.flat_forward()),
		"rotation_mode": movement.rotation_mode, "direction": movement.direction,
		"aim_yaw_rate": movement.aim_yaw_rate,
		"stance": 1 if crouched else 0, "movement_state": 5 if crawling else 1,
	}
	model.look_target = cam.aim_point
	model.animate(delta, info)
	model.contact_frame(self, climbing.ledge if climbing.state == "HANG" else {}, not climbing.free_hang)
	layer.aim_point = cam.aim_point
	_rifle_overlay_state(delta, speed, info)
	var aim_now := layer.aiming
	layer.cover_mode = move_toward(layer.cover_mode, 1.0 if state == "COVER" else 0.0, delta / 0.25)
	# the overlay's stance from the base clips' curves (GetBasePoseCLF: the
	# BasePose_CLF curve, or the stance when no clip carries it); the crawl
	# pose set by BasePose_Crawl; the layering base pose N -> CLF
	var bp: Dictionary = (model as AglsMan).base_pose_curves() if model is AglsMan else {}
	if (state in ["MOVE", "COVER"] or (state == "ROLL" and (model as AglsMan)._in_roll)) and not bp.is_empty():
		layer.crouched = clampf(float(bp["clf"]), 0.0, 1.0) if bp["clf_found"] else (1.0 if crouched else 0.0)
		layer.crawl = clampf(float(bp["crawl"]), 0.0, 1.0)
		layer.base_clf = clampf(float(bp["clf"]), 0.0, 1.0)
		layer.base_n = float(bp["n"])
		if info["state"] == "AIR":
			# (AGLS plays its InAir MM databases, whose Weight_InAir is 1 and comes
			# in with the clip's blend; the man still plays ALS jump clips here,
			# which carry no curves. Read as gait 0 they put the standing hold on
			# him at the take-off: hands and rifle jumped 15 cm in one frame)
			layer.in_air = move_toward(layer.in_air, 1.0, delta / 0.18)
		else:
			layer.gait = float(bp["gait"])
			layer.in_air = float(bp["in_air"])
		layer.move_speed = float(bp["move_speed"])
		_arm_swing_inputs(delta)
	else:
		layer.crouched = 0.0
		layer.crawl = 0.0
		layer.base_clf = 0.0
		layer.base_n = 1.0
		layer.gait = 0.0
		layer.in_air = 0.0
		layer.move_speed = 0.0
	if state != "ROLL":
		# (the montage's time this frame, then on to the next)
		layer.override_state = ROLL_OVERLAY_OVERRIDE if _ovr_left > 0.0 and state == "MOVE" else 0
		_ovr_left -= delta
	climbing.source_hands(delta)
	# a montage's curves carry its weight, as its pose does: in over its
	# BlendIn, and out over the blend-out time while it plays on
	if _carry and state == "CLIMB":
		if _montage.is_empty() or _montage["clip"] != model.clip_override:
			_montage = {"clip": model.clip_override, "w": 0.0}
		_montage["t"] = maxf(model.clip_time, 0.0)
		_montage["w"] = minf(float(_montage["w"]) + delta / maxf(climbing.montage_blend_in(), 1e-3), 1.0)
	elif not _montage.is_empty():
		_montage["t"] += delta
		_montage["w"] -= delta / maxf(climbing.blend_out_time, 1e-3)
		if float(_montage["w"]) <= 0.0 or state not in ["MOVE", "AIR"]:
			_montage = {}
	layer.clip_curves = {}
	if not _montage.is_empty():
		var mw := smoothstep(0.0, 1.0, float(_montage["w"])) if not _HARD_CURVES else (1.0 if state == "CLIMB" else 0.0)
		for c in AglsRifleLayer.CURVE_NAMES:
			layer.clip_curves[c] = mw * AglsLibrary.curve_ci(_montage["clip"], String(c).to_lower(), float(_montage["t"]) * 30.0)
	layer.tick_alphas(delta)
	# AGLS keeps the overlay's legs (Layering_Legs 1); FootPlacement holds
	# the planted feet under them (AglsFootPlacement)
	layer.legs_weight = 1.0
	# in cover the AGLS cover clip keeps the trunk; aiming takes it back
	layer.spine_weight = lerpf(0.0, 1.0, aim_now) if state == "COVER" else 1.0
	hands.left_ik = 0.0 if _reload_t >= 0.0 or (looting and looting.phase == "do") else 1.0
	_crawl_cam = move_toward(_crawl_cam, 1.0 if crawling else 0.0, delta * 2.0)
	cam.crouch_amount = _crouch
	cam.crawl_amount = smoothstep(0.0, 1.0, _crawl_cam)
	_roll_camera(delta)
	# the step out past a high wall's end (the capsule stays in cover)
	var along := AglsCover.right_of(AglsCover.normal_to_vector(cover_normal)) if cover_normal != Vector3.ZERO else Vector3.ZERO
	model.position = model.mm_offset + global_basis.inverse() * (along * _peek * 0.65) + Vector3.UP * climbing.fit_hands(delta) + Vector3.FORWARD * climbing.hand_fit_fwd + climbing.source_lift
	# a climb fades the rifle layers out (and the rifle onto the back) and back
	# in after; the grounded leg layers return more slowly, so the feet
	# settle onto the sand instead of snapping to it
	# slung fast (0.22 s), drawn back steadier (0.35 s): the support hand
	# follows the rifle round from the back
	# AGLS plays rolls in BaseLayer-LowerPriority, under LayerBlending and the
	# rifle overlay (AGLS_PlayerAnimBP; the roll clips carry no Layering_*
	# curves): the rifle stays in his hands through a roll. Only climbing
	# slings it.
	# ... and of the climbing only the ledges: BP_DynamicClimbingComponent_v2
	# sets the overlay to Default in PrepareAndStartLedgeClimbing and
	# StartDropToLedge; BP_TraversalActionsComponent never touches it, so a
	# mantle is done with the rifle in the right hand (_carry). The hurdle,
	# vault and 2 m clips here are not AGLS v2's own yet: still slung.
	_carry = _carry and state == "CLIMB"
	var slung := (state == "CLIMB" and not _carry) or state in ["DRIVE", "WORK"]
	# back from a ledge the overlay is the rifle's again: its Start state draws
	# the rifle from the back (AglsRifleLayer.EQUIP_CLIPS). Audit: equip=off
	# (the rifle swept from the back to the hands, through his chest).
	if slung:
		if layer.equipping():
			layer.stop_action()
	elif _was_slung and not dead and not _NO_EQUIP:
		layer.play_action(AglsRifleLayer.EQUIP_CLIPS[1 if crouched else 0] if rifle.hold == "rifle" else "agls_pistol/ALSv2_Equip_Pistol_%s_%s" % [rifle.hold.to_upper(), "Crouch" if crouched else "Stand"])
	_was_slung = slung
	_act_w = move_toward(_act_w, 1.0 if slung else 0.0, delta / (0.22 if slung else 0.35))
	var fade := smoothstep(0.0, 1.0, _act_w)
	# (in the air too: landing, the planted feet ease onto the sand)
	var airborne := not is_on_floor() and _air_t > 0.1
	# a layer switched by state: inertialize the whole pose across it
	var now := {"acting": acting, "air": airborne, "dead": dead}
	if not _was.is_empty() and now != _was:
		_post_inertia.transition(0.12)
	_was = now
	# (a roll's own Disable_FootIK curves switch its foot IK: ground_feet_alpha)
	var roll_feet: bool = state == "ROLL" and model is AglsMan and (model as AglsMan)._in_roll
	_ground_w = 0.0 if (acting and not roll_feet) or airborne or state == "RIDE" else move_toward(_ground_w, 1.0, delta / 0.35)
	_fade_ground.weight = smoothstep(0.0, 1.0, _ground_w) * ((model as AglsMan).ground_feet_alpha() if model is AglsMan else 1.0)
	var on := not dead and _act_w < 0.999 and _armed
	layer.active = on
	hands.active = on
	_fade_overlay.weight = 1.0 - fade
	_fade_hands.weight = 1.0 - fade
	_swap_tick(delta)
	drive_hands.car = vehicle.car
	drive_hands.amount = vehicle.hands_on()
	drive_hands.active = drive_hands.amount > 0.001
	hands.rifle_to = _sling_xf
	if _sling_set:
		hands.rifle_to_rel = _sling_rel if rifle.hold == "rifle" else _hip()
	# (onto his back AGLS plays no clip on a ledge, it snaps the rifle there:
	# ShouldEarlyFinishUnEquip. The 0.22 s swing round his right side is ours.)
	hands.rifle_to_w = maxf(maxf(layer.equip_on_back(), 0.0 if layer.equipping() else fade), smoothstep(0.0, 1.0, _put[gun]) if _swap.is_empty() else 0.0)
	hands.floor_on = state == "MOVE"
	hands.right_fk = move_toward(hands.right_fk, 1.0 if (state == "MOVE" and not crawling) or _carry else 0.0, delta / 0.2)


## The modified pose (inertia, IK, layers) is only readable during
## skeleton_updated; outside it the bones read back as the raw clip, which
## jumps at every clip change. The sling is placed from the drawn pose.
func _on_pose() -> void:
	if model.inertia and model.inertia.active and model.inertia.last_dt <= 1e-6:
		return      # a pass that is not drawn: the pose lacks its inertialization
	_sling_xf = _kept_at(gun)
	if not hands.active and not dead:
		rifle.global_transform = _sling_xf
	_place_kept()
	var sk := model.skel
	var hd := sk.find_bone("Head")
	var rt := sk.find_bone("Root")
	if hd >= 0:
		var root_p := sk.global_transform * (sk.get_bone_global_pose(rt).origin if rt >= 0 else Vector3.ZERO)
		_head_root = ((sk.global_transform * sk.get_bone_global_pose(hd).origin) + root_p) * 0.5


## AGLS's camera pivot (BCN_PivotInitialPosition) is the average of the
## mesh's head and root sockets, so it goes down and along with the body in a
## roll. The port's pivot is the capsule plus a stance height; during a roll
## it is moved by how far that average has gone from where it was at the
## roll's start (relative to the capsule), and eases back after.
## Audit: -- rollcam=capsule.
var _head_root := Vector3.ZERO
var _cam_ref := Vector3.INF
var _cam_dev := Vector3.ZERO
func _roll_camera(delta: float) -> void:
	var rel := _head_root - global_position
	if state == "ROLL" and not OS.get_cmdline_user_args().has("rollcam=capsule"):
		if _cam_ref == Vector3.INF:
			_cam_ref = rel
		_cam_dev = rel - _cam_ref
	else:
		_cam_ref = Vector3.INF
		_cam_dev *= exp(-8.0 * delta)
	cam.body_offset = _cam_dev


func _set_sling() -> void:
	if not _sling_set and not _OLD_SLING:
		_sling_set = true
		_sling_rel = layer.back_rest()


## Climbing and rolling: the AK slung across his back (muzzle up over the
## right shoulder; the takouba's hilt is over the left).
## The rifle rides the UpperChest bone (AGLS attaches its slung weapon to a
## back socket on the spine): its place is set once against the chest's rest
## pose, so it follows the chest through climbs and rolls instead of the
## capsule (it used to hang off the body when the climb leaned him).
var _sling_rel := Transform3D()
var _sling_set := false
func _sling() -> Transform3D:
	var sk := model.skel
	var ci := sk.find_bone("UpperChest")
	_set_sling()
	if not _sling_set:
		_sling_set = true
		# the body's axes in skeleton space, now (the rig's turn under the body)
		var hb := sk.global_basis.orthonormalized().inverse() * global_basis.orthonormalized()
		var back := hb.z
		var z := (hb.y * 0.85 + hb.x * 0.5).normalized()
		var y := back
		var x := y.cross(z).normalized()
		y = z.cross(x).normalized()
		var rest := sk.get_bone_global_rest(ci)
		_sling_rel = rest.affine_inverse() * Transform3D(Basis(x, y, z), rest.origin + back * 0.14 - z * 0.05)
	return AglsRifleLayer.on_back(sk, _sling_rel)

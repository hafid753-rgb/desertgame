extends RefCounted
## The game's own player on the film's dunes: Player moves, fights, rolls, jumps and rides the sword exactly as in the game (nothing of him is changed),
## on ground that is the film's desert; FilmMirror lays every pose of his on the film's boy. While he only stands or walks slowly, long after a fight, he
## holds himself as in the film (FilmWalk), the sword low at his side. film_play.gd asks this each picture once he stands.
## (No class_name: this is only loaded where the game is.)

const K := FilmMirror.K
const CALM := 1.45                               ## film metres a second: slower than this he walks as in the film
const STROLL := 0.6                              ## ... if the stick is not pushed farther than this
const CALMER := 0.9                              ## s from the game's way of standing into the film's ...
const DIPS := 0.12                               ## ... when he goes into his knees to jump
const SETS_OFF := 0.36                           ## ... and out of it when he runs off (it was .16: he snapped into the run)
var play: Control                                ## film_play.gd
var player: Player
var eye: CameraRig                               ## the game's camera: where the player looks, and his target
var ground: FilmGround
var mirror: FilmMirror
var on := false
var calm := 1.0                                  ## 1: as in the film, 0: as in the game
var busy := -9.0                                 ## when he last did something that is not walking
var most_steps := 8
var foes: Node                                   ## film_foes.gd
var cut: RefCounted                               ## film_cut.gd: the light a swung blade leaves on its way
var _tail := Vector2.INF                         ## where the sword's tail was on the sand

var up_to := 0.0                      ## he reads the sky: which way, until when
var up_until := -1.0

func _init(p: Control) -> void:
	play = p
	play.get_viewport().disable_3d = true                                       # (the game's own picture of him is not drawn)
	most_steps = Engine.max_physics_steps_per_frame
	Engine.max_physics_steps_per_frame = ceili(FilmLive.SLOWEST / FilmLive.RATE * Engine.physics_ticks_per_second)          # (when pictures come slowly everything slows down together)
	play.child_entered_tree.connect(_smoothed)
	ground = FilmGround.new(play.scene.land)
	play.add_child(ground)
	player = Player.new()
	player.journey_mode = true
	player.species_id = "boy"
	player.process_mode = Node.PROCESS_MODE_DISABLED
	play.add_child(player)
	player.hover_ground = ground
	eye = CameraRig.new()
	eye.follow = player
	eye.process_mode = Node.PROCESS_MODE_DISABLED
	play.add_child(eye)
	player.camera_rig = eye
	player.was_struck.connect(_struck)
	Juice.camera = eye
	mirror = FilmMirror.new(play.scene.rig, player.model)
	(player.model as BoyModel).foot_keep.level_at_rest = true                    # (his soles are level where the skeleton rests, not where the old figure's were)
	mirror.shift = Vector3(0, 0, -FilmGround.UP * K)
	cut = load("res://game/film/live/film_cut.gd").new(play, mirror)
	foes = load("res://game/film/live/film_foes.gd").new(play, self)
	play.add_child(foes)
	InputMap.action_erase_events("species")


## The game moves in steps of a sixtieth of a second, and a picture shows a moment between two of them. The engine does that by itself, but not for what hangs under
## something flat like this scene (a Control): there he went two steps in one picture and three in the next.
static func _smoothed(n: Node) -> void:
	if n is CharacterBody3D or n is InkCrawler or n is Fireball:
		n.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON


## the film is over: from here he does what the game lets him do
func begin() -> void:
	calm = 1.0
	busy = -9.0
	on = true
	var x: float = (play.HOME.x + play.scene.rig.moved.x) / K
	var z: float = -(play.HOME.y + play.scene.rig.moved.y) / K
	player.global_position = Vector3(x, ground.height(x, z) + 0.01, z)
	player.rotation = Vector3(0, PI + play.him_way, 0)                           # (north, as at the end of the film)
	player.velocity = Vector3.ZERO
	player.ground_vel = Vector3.ZERO
	player.spawn_point = player.global_position
	player.respawn()                                                             # (whole again, whatever happened before)
	if play.A.has("hp"):                                                         # (tests: he can take only this much)
		player.hp = float(play.A.hp)
	ground.at(player.global_position)
	ground.who = player
	player.model.set_armed(true, true)
	GameInput.consume_events()
	GameInput.consume_look()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	mirror.jump_to_now()
	cut.clear()


## a blow meets him: the dust of the desert is beaten out of his robe, most of it on the side away from the blow
func _struck(push: Vector3, hard: bool) -> void:
	var w := FilmGround.to_film(push).normalized()
	var way := Vector3(w.x, w.y, 0.0)
	var mid := mirror.at("UpperChest")
	var d: RandomNumberGenerator = play.spray.dice
	var much := 1.0 if hard else 0.6
	for i in int(170.0 * much):
		var side := Vector3(d.randfn(0.0, 1.0), d.randfn(0.0, 1.0), d.randfn(0.0, 1.0)).normalized()
		var p := mid + Vector3(side.x * 0.15, side.y * 0.15, side.z * 0.24 - 0.05)
		play.spray.grain(p, side * d.randf_range(0.1, 0.9) + way * d.randf_range(0.2, 2.6) * much + Vector3(0, 0, 0.25), lerpf(0.05, 0.22, d.randf() ** 2), d.randf_range(0.6, 2.2), d.randf_range(0.15, 0.6), d.randf_range(0.35, 1.1))
	for i in 3:
		play.spray.puff(mid + way * (0.05 + 0.06 * i) + Vector3(0, 0, 0.12 - 0.14 * i), way * d.randf_range(0.5, 1.0) * much + Vector3(0, 0, 0.12), 0.13, 0.16 * much, d.randf_range(0.8, 1.2), way * 0.10 * much)


func stop() -> void:
	on = false
	foes.clear()
	foes.wave = 0
	foes.quiet = float(play.A.get("quiet", "9.0"))
	ground.who = null
	player.process_mode = Node.PROCESS_MODE_DISABLED
	eye.process_mode = Node.PROCESS_MODE_DISABLED
	eye.remove_meta("begun")                                                     # (when he gets up again it takes the picture over once more, from where the film's lens then is)


## the scene is left: the game's clock goes on as before
func leave() -> void:
	Engine.max_physics_steps_per_frame = most_steps
	InputMap.load_from_project_settings()
	GameInput._setup_input_map()


## from the game's pose over into the film's: each part keeps to the way round it has begun. (Where the two are nearly half a turn apart the short way is now the one and now the other: the blade went over by 35 degrees in one step)
var _ways := {}


func _over(k: String, a: Basis, b: Basis, t: float) -> Basis:
	var by := (a.transposed() * b).get_rotation_quaternion()
	if by.dot(_ways[k]) < 0.0 if _ways.has(k) else by.w < 0.0:
		by = -by
	_ways[k] = by
	var v := Vector3(by.x, by.y, by.z)
	if v.length() < 1e-5:
		return a if t < 0.5 else b
	return a * Basis(v.normalized(), 2.0 * atan2(v.length(), by.w) * t)


## his pose `dt` seconds on, on the film's boy; what comes back: feet of the film's walk that came down
func step(dt: float) -> Array:
	player.last_combat_time = player.now                                         # (here he keeps the sword in his hand, as in the film)
	var xf := player.get_global_transform_interpolated()
	var p := xf.origin
	var at := Vector2(p.x, -p.z) * K
	var go := Vector2(player.velocity.x, -player.velocity.z) * K
	var way := wrapf(xf.basis.get_euler().y + PI, -PI, PI)
	if player.state != Player.State.MOVE or player.lock_target != null or not player.is_on_floor() and calm < 1.0 or player.now < player.busy_until or player.dips():
		busy = player.now
	# (on the run he is slow for a moment in every turn: the film's quiet pose has no place there)
	var quiet := player.now - busy > 2.2 and go.length() < CALM and GameInput.get_move().length() < STROLL
	var was := calm
	calm = move_toward(calm, 1.0 if quiet else 0.0, dt / (CALMER if quiet else (DIPS if player.dips() else 0.16 if player.state != Player.State.MOVE or player.now - busy < 0.1 else SETS_OFF)))
	if was <= 0.0 or was >= 1.0:
		_ways.clear()
	var walk: FilmWalk = play.walk
	var rig: FilmRig = play.scene.rig
	var q := {}
	var hold := Transform3D()
	if calm < 1.0:
		q = mirror.pose()
		hold = mirror.hold
	if calm > 0.0:
		if was <= 0.0:
			walk.start(rig.at_frame(612.0), rig.sword_at(612.0))
			walk.take(at, way, go, {"L": q.footL, "R": q.footR}, (q.pelvis as Vector3).z)
		walk.led(at, way, go, dt)
		walk.want = go if go.length() > 0.05 else Vector2.ZERO
		var off := wrapf(play.yaw - way, -PI, PI)
		walk.look = Vector2(clampf(off, -0.75, 0.75) * 0.8 if absf(off) < 2.0 else 0.0, 0.10)
		if player.now < up_until and go.length() < 0.3:                          # (he reads the sky)
			var o := wrapf(up_to - way, -PI, PI)
			walk.look = Vector2(clampf(o, -0.9, 0.9) if absf(o) < 2.4 else 0.0, 0.42)
		var w := walk.step(dt)
		var e := calm * calm * (3.0 - 2.0 * calm)
		if calm < 1.0:
			# (the sword stays in his hand: by itself it went round by the other side)
			var A: Basis = q.handR_R
			var B: Basis = w.handR_R
			var held := A.transposed() * (hold.origin - (q.handR as Vector3))
			var there := B.transposed() * (walk.hold.origin - (w.handR as Vector3))
			var turn := _over("sword", A.transposed() * hold.basis, B.transposed() * walk.hold.basis, e)
			var r := FilmRig.blend(q, w, e)
			for k: String in q:
				if q[k] is Basis:
					r[k] = _over(k, q[k], w[k], e)
			q = r
			hold = Transform3D((q.handR_R as Basis) * turn, (q.handR as Vector3) + (q.handR_R as Basis) * held.lerp(there, e))
			rig.pose(q)
		else:
			hold = walk.hold
			rig.limbs(w)
	ground.still = calm > 0.5
	play.scene.boy.hold = hold
	if calm < 1.0:
		cut.step(hold)
	else:
		cut.clear()
	var b: FilmBoy = play.scene.boy
	b.flung = cut.speed / 48.0 * b.zoom * 0.5 / maxf(b.eye.distance_to(hold.origin), 0.5) > 0.021 * play.scene.look.smear          # (its tip goes farther while the shutter is open than the lens can smear)
	play.him = at
	play.him_go = go
	var up := p.y * K + mirror.shift.z + 0.98
	play.him_rise = lerpf(play.him_rise, clampf((up - play.him_up) / dt, -12.0, 12.0), 1.0 - exp(-dt / 0.07)) if dt > 0.0 else 0.0          # (on the ground the player's own speed says nothing of going up or down)
	play.him_up = up
	play.him_way = way
	_cuts(at, go, dt)
	return walk.landed if calm > 0.5 else []


## riding: the sword cuts the sand and throws it up behind him, to the outside when he turns
func _cuts(at: Vector2, go: Vector2, dt: float) -> void:
	var s: SwordSurf = player.surf
	if player.state != Player.State.SURF or play.spray == null or go.length() < 0.8:
		_tail = Vector2.INF
		return
	var f := go.normalized()
	var tail := at - f * 0.34
	if _tail != Vector2.INF and _tail.distance_to(tail) < 3.0:
		var near := 1.0 - smoothstep(0.35, 1.1, s.ride) if player.hovering() else (1.0 if player.is_on_floor() else 0.0)
		var lean := clampf(s.lean * 1.6, -1.0, 1.0)
		play.spray.wake(_tail, tail, go, -lean, near * clampf(0.35 + 0.055 * go.length() + 0.7 * absf(lean) + (0.6 if s.braking else 0.0), 0.0, 1.8), dt)
	_tail = tail


## the hand on the mouse, given to the game's camera
func look(turn: Vector2) -> void:
	GameInput.add_look(turn / CameraRig.TOUCH_SENS)


## tests: stick and buttons from a list ("1.5:dodge;2.4:attack;3:jump"), as if a hand pressed them
func told(stick: Vector2, keys: String, since: float, dt: float) -> void:
	GameInput.touch_move = Vector2(stick.x, -stick.y)
	for k in keys.split(";", false):
		var t := float(k.get_slice(":", 0))
		var n := k.get_slice(":", 1)
		var long := float(k.get_slice(":", 2)) if k.get_slice_count(":") > 2 else 0.08
		if since >= t and since < t + dt:
			GameInput.press(n)
		elif since >= t + long and since < t + long + dt:
			GameInput.release(n)

class_name CameraRig
extends Node3D
## The camera, led as a film's operator would lead it. It has weight (whatever
## it does begins and ends gently), it knows what the boy is doing, and the
## player's hand always comes first.
##
##  on foot    behind him, lower and closer the faster he runs; he leaves room
##             in the picture on the side he goes to; left alone it comes round
##             behind him; it looks down a slope before he goes down it
##  riding     wider with speed; it swings to the outside of a turn and to the
##             downhill side of a face (the sand rises behind him), and leans
##             a few degrees into the turn
##  in the air it stays lower than he does: he rises against the sky, and it
##             comes down after him
##  fighting   both of them in the picture, one on each side, never one behind
##             the other, and nobody between him and the lens (_stand)
##  a parry    draws it closer; a finishing blow is seen from the side, low
##             and near
##  after it   it draws back slowly: sand and sky again
##
## The picture is composed, not only aimed: `_ox`, `_oy` say where in the
## picture he stands, and the lens is moved sideways and up for it, so that
## the horizon stays where the pitch puts it.
## Owner: no camera shake. Hits sell through hitstop, flashes and sound.

const TOUCH_SENS := 0.0055
const STICK_RATE := 2.6
const MIN_PITCH := -1.05
const MAX_PITCH := 0.30
const LEAP := 12.0                  ## further than this in one picture he has not walked: he is somewhere else
const ABOUT := 14.0                 ## foes further than this don't matter to it
const ROUND := 1.5                  ## never faster round than this by itself (rad/s): an eye likes to follow
const TALL := 1.45                  ## how tall he is with his hair, m, and the middle of him
const MID := 0.76
const LATE := 0.15                  ## it is never further than this, of its distance, from where it should be
const FEET := 0.92                  ## his feet stay so near to the picture's middle (1: its lower edge); they are led there softly
const SOFT := 0.07
const SIDE := 0.98                  ## in a fight: so far round to the side it may stand (from straight behind him)
const OVER := 0.12                  ## within this of the sand's hand's breadth it begins to lift (m)
const LAZY := 0.15                  ## up and down it learns of his speed so late (s)
const HOP := 0.8                    ## so high (m) he jumps before it goes up with him
const STANCE := Vector2(0.2, 0.5)   ## so far from where he stands are his feet, and in a blow
const SOON := 0.8                   ## it gets ready for a fight so long before he is there, s

enum Shot { FOOT, RIDE, DUEL, FINISH, AFTER, DRINK, SKY, DOWN }

var follow: Node3D
var lock_target: Node3D
var camera: Camera3D
## Where the player looks: the stick's "ahead". (The picture may stand a
## little further round, for the composition.)
var yaw := 0.0
var pitch := -0.10
var fill := 0.472                   ## how much of the picture's height he takes up on foot (how far away that is depends on the lens)
var focus := Vector3.ZERO           ## what it is sharp on: the middle of him
var lens := 55.0                    ## the lens's opening, top to bottom, degrees
var wide := 0.0                     ## breadth of the picture by its height (0: the window's)
var light := INF                    ## a yaw it likes to look towards (moon, low sun): figures stand out against it
var shot := Shot.FOOT
var speed_blur: SpeedBlur

# every one of these is (value, speed)
var _view := Vector2.ZERO           # the way the picture looks
var _tip := Vector2.ZERO            # looking further up or down than the hand says
var _dist := Vector2(3.3, 0)
var _ox := Vector2.ZERO             # his place in the picture: -1 left edge .. 1 right edge
var _oy := Vector2(-0.10, 0)        # -1 bottom .. 1 top
var _fov := Vector2(55, 0)
var _roll := Vector2.ZERO
var _high := Vector2(MID, 0)
var _lift := Vector2(-2, 0)         # how far it has to look down to see him over the sand
var _push := Vector2.ZERO
var _pull := 1.0                    # drawn in by a wall
var _behind := 0.0                  # since he is hidden by one
var _all := Vector2(1, 0)           # 1: his feet belong in the picture too
var _stance := Vector2(STANCE.x, 0)
var _held := Vector2.ZERO           # as he fell: which way it looked, how far to the side he was
var _aloft := Vector2.ZERO          # he is off the ground
var _below := Vector2.ZERO          # so far (m) the one he fights has slipped under the picture
var _aside := Vector2.ZERO          # gone round him for want of room
var _aside_to := 0.0
var _look_round := 0.0
var _come := 0.0                    # how fast it comes round behind him (rad/s)
var _at := Vector3.ZERO             # the place it follows, and how fast that goes
var _at_v := Vector3.ZERO
var _tall := 0.0                    # (its height, before it is held near him)

var _him := Vector3.ZERO            # his feet
var _go := Vector3.ZERO             # his speed
var _base := 0.0                    # the height it follows: his feet, and while he jumps the sand under him
var _took_off := INF                # he jumped off something else than sand: its height
var _way := 0.0                     # the yaw he goes, and how fast that turns
var _turn := 0.0
var _idle := 9.0                    # since the hand last moved the camera
var _still := 0.0                   # since he last moved
var _alone := 99.0                  # since a foe was near
var _haste := 0.0                   # 1: the one he fights is about to leave the picture
var _room := 0.0                         ## how much more room there is over his head because somebody near him needs it (0..1)
var _cut := -1.0                         ## ... by how much its head was over the line a moment ago
var _calm := 0.0                    # 1: he walks or stands, and has for a while
var _own := 1.0                     # how far it may compose by itself (0: the hand has it)
var _swing := 0.0                   # further round than the hand says
var _drank := false                 # he was drinking a picture ago
var _fold := false                  # a fight has turned it: "ahead" has to follow
var _goal := 0.0                    # the yaw it is on its way to (gliding: it neither starts nor stops with a jerk)
var _theta := 0.5                   # in a fight: how far round from straight behind him
var _foe_way := 0.0                 # (and which way the foe was from him)
var _look_again := 0.0
var _press := 0.0
var _press_to := 0.0
var _flick_armed := true
var _swipe_acc := 0.0
var _sky := 0.0                    # he reads the sky: the yaw where there is something to see, and how long still
var _sky_for := 0.0
var _sky_since := 0.0              # how long he has been at it
var _close := Vector2.ZERO         # ... on the face of a dune: so far the lens has come close over his shoulder
var _sand: Array[RID] = []
var _ball := SphereShape3D.new()
var _new := true
var _heard: Node3D
var _foe: Node3D
var _since_foe := 0.0

## blur ramps in between these speeds (m/s): a run (~6) stays sharp, the
## surf at 30 km/h starts streaking, 120 km/h is the full shutter
const BLUR_FROM := 8.0
const BLUR_FULL := 30.0


## (value, speed) drawn to a goal, critically damped, exact for any step.
static func draw(x: Vector2, to: float, eager: float, dt: float) -> Vector2:
	var d := x.x - to
	var c := x.y + eager * d
	var e := exp(-eager * dt)
	return Vector2(to + (d + c * dt) * e, (x.y - eager * c * dt) * e)


static func draw_angle(x: Vector2, to: float, eager: float, dt: float) -> Vector2:
	return draw(x, x.x + wrapf(to - x.x, -PI, PI), eager, dt)


## (Juice asks for a shake with every blow. There is none: only what is worth
## it draws the lens a little nearer, and lets it go again.)
func shake(_amount: float) -> void:
	pass


## He stands and reads the sky: the lens sinks behind him and tips up to where
## something is to be seen (yaw `way`), for so long or until he goes on.
func look_up(way: float, seconds: float) -> void:
	_sky = way
	_sky_for = seconds
	_sky_since = 0.0
	_own = 1.0
	_idle = 9.0


func _ready() -> void:
	top_level = true
	# it is moved with every picture: smoothed a second time between the
	# physics ticks it would be drawn up to a step and a half from its place
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	camera = Camera3D.new()
	camera.fov = lens
	camera.near = 0.1
	camera.far = 250.0
	add_child(camera)
	camera.current = true
	# speed blur: a shutter on the HDR buffer, driven by the boy's speed
	speed_blur = SpeedBlur.new()
	var comp := Compositor.new()
	comp.compositor_effects = [speed_blur]
	camera.compositor = comp
	_ball.radius = 0.17


func _process(delta: float) -> void:
	if follow == null:
		return
	# a hit stop holds the world, not the lens
	step(clampf(delta / maxf(Engine.time_scale, 0.05), 0.0, 0.1))
	if speed_blur and delta > 0.0:
		speed_blur.set_speed(smoothstep(BLUR_FROM, BLUR_FULL, Vector2(_go.x, _go.z).length()), 1.0 / delta)


func step(dt: float) -> void:
	_look_at_him(dt)
	if _new:
		_start()
	_hand(dt)
	_direct(dt)
	_carry(dt)
	_place(dt)


# ---------------------------------------------------------------- what he does

func _look_at_him(dt: float) -> void:
	var p := follow as Player
	var was := _him
	_him = follow.get_global_transform_interpolated().origin
	if _him.distance_to(was) > LEAP:               # he woke at a well far away: a cut, not a flight across the desert
		_new = true
	var v := Vector3.ZERO
	_base = _him.y
	if follow is CharacterBody3D:
		v = (follow as CharacterBody3D).velocity
		if p and p.state == Player.State.SURF and p.hovering():
			v = p.surf.v3
		elif p and p.state == Player.State.AIR:
			v.y = _flies(v, p.gravity)
		elif p and p.is_on_floor():
			_took_off = INF if _on_sand() else _him.y
			v.y = _falls(v)
	v *= Engine.time_scale
	if _new:
		_go = v
	else:                                          # (up and down it is heavier still)
		_go.y = lerpf(_go.y, v.y, 1.0 - exp(-dt / LAZY))
		_go.x = lerpf(_go.x, v.x, 1.0 - exp(-dt / 0.09))
		_go.z = lerpf(_go.z, v.z, 1.0 - exp(-dt / 0.09))
	var flat := Vector2(_go.x, _go.z).length()
	if flat > 0.7:
		var w := Combat.yaw_for(_go)
		_turn = lerpf(_turn, clampf(wrapf(w - _way, -PI, PI) / maxf(dt, 1e-3), -4.0, 4.0) if not _new and dt > 0.0 else 0.0, 1.0 - exp(-dt / 0.22))
		_way = w
	else:
		_turn = lerpf(_turn, 0.0, 1.0 - exp(-dt / 0.2))
	_still = _still + dt if flat < 0.35 else 0.0
	if p and _heard != follow:
		_heard = follow
		p.announced.connect(_on_word)
		p.sank_in.connect(_on_hit)


func _on_word(word: String, _c: Color) -> void:
	if word == "PARRY!":
		_press = 1.0
		_press_to = 1.0


## A blow that throws somebody, or fells him: it leans in a little, and gives
## way again.
func _on_hit(j: Node3D, hard: int) -> void:
	if hard > 0 or j.is_dead():
		_press = maxf(_press, 0.55)
		_press_to = maxf(_push.x, 0.6 if hard > 1 or j.is_dead() else 0.4)


## Those that matter to the picture, alive: [the node, its place, how big].
## And the one he has just felled, until it is gone: one sees it fall.
func _foes() -> Array:
	var out := []
	for j: Variant in (follow as Player).foes_about() if follow is Player else get_tree().get_nodes_in_group("jinn"):
		if not is_instance_valid(j) or j.is_queued_for_deletion() or j.is_dead() and j != _foe:
			continue
		var at: Vector3 = (j as Node3D).get_global_transform_interpolated().origin
		if Combat.flat(at - _him).length() < ABOUT:
			out.append([j, at, _size(j)])
	return out


## How big it is beside a small jinn (not everything that hunts him is a jinn).
static func _size(j: Object) -> float:
	return float(j.get("visual_scale")) / 0.75 if "visual_scale" in j else 0.8


## Whom he fights: the one he is locked on to, or while he runs from one to
## the next the one he had, or else the nearest that is in reach.
func _whom(foes: Array, locked: bool, dt: float) -> Node3D:
	if locked:
		_foe = lock_target
		_since_foe = 0.0
		return _foe
	_since_foe += dt
	var p := follow as Player
	if p == null:
		return null
	var fights := p.now - p.last_combat_time <= 2.5
	var run := Vector3(_go.x, 0.0, _go.z)
	var best: Node3D = null
	var least := 7.0
	for f: Array in foes:
		var to := Combat.flat((f[1] as Vector3) - _him)
		var far := to.length() - (2.5 if f[0] == _foe and _since_foe < 2.5 else 0.0)
		# he runs straight at it and is there in a moment: it takes its place
		# before the first blow, not after it
		var there := run.length() > 4.0 and run.normalized().dot(to.normalized()) > 0.93 and to.length() - 1.4 < SOON * run.length()
		if there:
			far = minf(far, 6.9)
		if (fights or there) and far < least:
			least = far
			best = f[0]
	_foe = best
	return best


func _slope(at: Vector3, d: Vector3) -> float:
	var g := _ground()
	if g == null:
		return 0.0
	var a: float = g.height(at.x, at.z)
	var b: float = g.height(at.x + d.x, at.z + d.z)
	return (b - a) / maxf(Vector2(d.x, d.z).length(), 0.1)


func _ground() -> Node:
	return (follow as Player).hover_ground if follow is Player else null


# ---------------------------------------------------------------- the hand

func _hand(dt: float) -> void:
	var look := GameInput.consume_look()
	var stick := GameInput.get_look_stick()
	if lock_target != null and is_instance_valid(lock_target):
		# locked on: "ahead" is towards him; a flick of the stick or a swipe
		# to the side picks the next enemy on that side of the screen
		var to := Combat.flat(lock_target.get_global_transform_interpolated().origin - _him)
		if to.length() > 0.3:
			yaw = lerp_angle(yaw, Combat.yaw_for(to), 1.0 - exp(-7.0 * dt))
		pitch = lerpf(pitch, -0.10, 1.0 - exp(-3.0 * dt))
		pitch = clampf(pitch - look.y * TOUCH_SENS * 0.3, MIN_PITCH, MAX_PITCH)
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
		_swipe_acc = move_toward(_swipe_acc, 0.0, 120.0 * dt)
		if flick != 0.0 and follow.has_method("switch_target"):
			follow.switch_target(flick)
		_idle += dt
		_own = move_toward(_own, 1.0, dt / 0.6)
		return
	var turn := Vector2(-look.x * TOUCH_SENS - stick.x * STICK_RATE * dt, -look.y * TOUCH_SENS - stick.y * STICK_RATE * 0.6 * dt)
	if turn.length() < 1e-5:
		_idle += dt
		if _idle > 1.4:
			_own = move_toward(_own, 1.0, dt / 1.2)
		return
	if _own > 0.0:                                 # the picture stays; from here on it is the hand's
		yaw = _view.x
		pitch = clampf(pitch + _tip.x, MIN_PITCH, MAX_PITCH)
		_view.y = 0.0
		_tip = Vector2.ZERO
		_own = 0.0
		_come = 0.0
	_idle = 0.0
	var was := pitch
	yaw += turn.x
	pitch = clampf(pitch + turn.y, MIN_PITCH, MAX_PITCH)
	_view.x += turn.x
	_lift.x = maxf(_lift.x - maxf(pitch - was, 0.0), -2.0)


# ---------------------------------------------------------------- the composition

func _direct(dt: float) -> void:
	var p := follow as Player
	var state := p.state if p else -1
	var riding := state == Player.State.SURF
	var foes := _foes()
	var locked := lock_target != null and is_instance_valid(lock_target)
	var foe := _whom(foes, locked, dt)
	var near := 0
	for f: Array in foes:
		if Combat.flat((f[1] as Vector3) - _him).length() < 8.0:
			near += 1
	_alone = 0.0 if near > 0 or locked else _alone + dt
	var struck: Variant = p.critical_target if p and state == Player.State.ATTACK else null          # (it may be gone already)
	# he has thrown its blow aside and it stands open: the lens goes to their
	# side now. Begun with the finishing blow itself it came too late, and his
	# back hid the sword
	if p and not is_instance_valid(struck) and p.counter_window > 0.0:
		for f: Array in foes:
			if f[0] is Jinn and (f[0] as Jinn).state == Jinn.S.STAGGER and Combat.flat((f[1] as Vector3) - _him).length() < 3.2:
				struck = f[0]
	var was := shot
	var goes := GameInput.get_move().length() >= 0.2
	_sky_since += dt                                         # (asked for at a run: the hand has half a second to let go)
	_sky_for = maxf(_sky_for - dt, 0.0) if _own > 0.5 and _alone > 0.5 and not (goes and _sky_since > 0.5) else 0.0
	var drinks := p != null and p.now < p.busy_until and p.busy_anim == "DRINK"
	if drinks and not _drank:
		_own = 1.0
		_idle = 9.0
	_drank = drinks
	if p and state == Player.State.DEAD:
		shot = Shot.DOWN
	elif is_instance_valid(struck):
		shot = Shot.FINISH
	elif riding:
		shot = Shot.RIDE
	elif foe:
		shot = Shot.DUEL
	elif drinks and _own > 0.5:
		shot = Shot.DRINK
	elif _sky_for > 0.0 and not goes:
		shot = Shot.SKY
	elif _own > 0.5 and _still > 0.5 and _alone > 0.9 and (_alone < 14.0 or _still > 6.0):
		shot = Shot.AFTER
	else:
		shot = Shot.FOOT
	# the fight is over and the hand at rest: "ahead" is now what the picture
	# shows (and not where the last foe stood)
	if shot in [Shot.DUEL, Shot.FINISH, Shot.SKY]:
		_fold = true
	elif _fold and GameInput.get_move().length() < 0.2:
		_fold = false
		yaw = _view.x
		_goal = yaw
	var speed := Vector2(_go.x, _go.z).length()
	var quick := smoothstep(2.0, 8.0, speed)
	var right := Vector3(cos(_view.x), 0.0, -sin(_view.x))
	var ahead := Vector3(-sin(_view.x), 0.0, -cos(_view.x))
	# on foot
	var big := fill * lerpf(1.0, 1.08, quick)          # how much of the picture's height he fills
	var fov := lens + 5.0 * quick
	var ox := -0.24 * clampf(_go.dot(right) / 5.0, -1.0, 1.0)
	var oy := -0.10
	var high := MID
	var steep := 0.0
	var roll := 0.0
	var tip := 0.05 * quick
	var eager := 2.6
	var swing := 0.0
	var hill := _slope(_him, ahead * 3.5)
	# where the sand falls away before him it looks down with him, but only as
	# far as he goes there: who stands on a crest has the horizon and the sky
	var down_there := smoothstep(0.5, 2.8, _go.dot(ahead))
	tip += (0.62 * lerpf(0.12, 1.0, down_there) if hill < 0.0 else 0.45) * atan(hill)
	if near >= 2:
		big *= 0.78 if near >= 3 else 0.88
	# he walks, and nobody is about: he sits lower in the picture, more sky
	_calm = move_toward(_calm, 1.0 if shot in [Shot.FOOT, Shot.AFTER] and _alone > 1.5 and speed < 2.4 and _own > 0.5 else 0.0, dt / 2.2)
	var calm := smoothstep(0.0, 1.0, _calm)
	big *= lerpf(1.0, 0.86, calm)
	oy -= 0.17 * calm
	tip += 0.13 * calm
	var come := 0.42 * minf(speed, 3.6)
	if shot == Shot.FOOT and is_finite(light):        # not dead behind him: a little round, so that the light catches one side of him
		swing = 0.32 * quick * sin(light - yaw)
	match shot:
		Shot.RIDE:
			var r := smoothstep(4.0, 22.0, speed)
			big = fill * lerpf(0.96, 0.82, r)
			fov = lens + lerpf(4.0, 14.0, r)
			var hard := clampf(_turn / 1.1, -1.0, 1.0)
			var n: Vector3 = _ground().normal_at(_him.x, _him.z) if _ground() else Vector3.UP
			var down := n.dot(Basis(Vector3.UP, _way).x)          # the face falls to his right (+) or left
			swing = clampf(0.40 * hard + 1.15 * down, -0.75, 0.75)
			ox = 0.14 * hard - 0.10 * clampf(down * 2.0, -1.0, 1.0)
			oy = -0.10
			high = 0.62
			roll = 0.085 * hard * smoothstep(4.0, 9.0, speed)
			tip = 0.72 * atan(hill) + 0.04
			come = 1.9
		Shot.DUEL:
			var to := Combat.flat(foe.get_global_transform_interpolated().origin - _him)
			var tall := maxf(_size(foe), 1.0)
			fov = lens - 2.0
			big = fill * clampf(1.30 - 0.07 * to.length() - 0.30 * (tall - 1.0) - (0.12 if near >= 3 else 0.0), 0.72, 1.16) * clampf(_wide() / 1.7, 0.6, 1.0)      # (a narrow window shows both only from further away)
			var d := _far(big, fov)
			_look_again -= dt
			if was == Shot.DUEL and to.length() > 0.3:
				_theta = wrapf(_theta + wrapf(_foe_way - Combat.yaw_for(to), -PI, PI), -PI, PI)      # they go round each other: it stays where it looks
			_foe_way = Combat.yaw_for(to)
			if _look_again <= 0.0 or was != Shot.DUEL:
				_look_again = 0.12
				_theta = _stand(foe, foes, d, 0.0 if was != Shot.DUEL else (0.9 if state == Player.State.DODGE else 0.3))
			swing = wrapf(Combat.yaw_for(to) - yaw, -PI, PI) + _theta if to.length() > 0.3 else _swing
			ox = clampf(_apart(to.length(), _theta, d) / (d * tan(deg_to_rad(fov) * 0.5) * _wide()), -0.45, 0.45)
			oy = -0.10 - 0.06 * (tall - 1.0)
			tip = 0.03 + 0.02 * (tall - 1.0) + 0.25 * atan(hill)
			come = 0.0
			eager = 3.0
		Shot.FINISH:
			var to := Combat.flat(struck.get_global_transform_interpolated().origin - _him)
			var tall := maxf(_size(struck), 1.0)
			if was != Shot.FINISH:
				_theta = 1.12 if wrapf(_view.x - Combat.yaw_for(to), -PI, PI) >= 0.0 else -1.12
			fov = lens - 4.0
			# its head and the way of his blade over it are in the picture, however close he is seen otherwise
			big = minf(fill * clampf(1.36 - 0.40 * (tall - 1.0), 1.0, 1.36), TALL / clampf(1.42 * tall + 0.42, 2.3, 3.2))
			var d := _far(big, fov)
			swing = wrapf(Combat.yaw_for(to) - yaw, -PI, PI) + _theta
			ox = clampf(_apart(to.length(), _theta, d) / (d * tan(deg_to_rad(fov) * 0.5) * _wide()), -0.5, 0.5)
			oy = -0.32 - 0.32 * minf(tall - 1.0, 1.0)
			high = 0.56                                     # (he goes deep into it)
			tip = 0.09
			come = 0.0
			eager = 5.0
		Shot.AFTER:
			var e := smoothstep(0.5, 4.5, _still)
			big = fill * lerpf(1.0, 0.60 if _alone < 14.0 else 0.80, e)
			fov = lens
			oy = lerpf(-0.10, -0.34, e)
			ox = 0.0
			tip = lerpf(0.05, 0.20, e) + 0.3 * atan(hill)
			come = 0.0
			eager = 0.9
			# slowly round, towards the light if it knows of one
			var off := wrapf(light - _view.x, -PI, PI) if is_finite(light) else 1.0
			yaw += clampf(off * 0.5, -1.0, 1.0) * 0.14 * e * dt
		Shot.DRINK:                                         # from the side, so that one sees him drink; rather against the light
			var faces := p.busy_yaw
			if was != Shot.DRINK:
				var least := INF
				for a: float in [1.2, -1.2]:
					var c := 0.5 * absf(wrapf(faces + a - _view.x, -PI, PI)) - (0.4 * cos(faces + a - light) if is_finite(light) else 0.0)
					if c < least:
						least = c
						_theta = a
			swing = wrapf(faces - yaw, -PI, PI) + _theta
			big = fill * 1.30
			fov = lens - 6.0
			ox = -0.24 * signf(_theta)
			oy = -0.06
			tip = 0.05
			come = 0.0
			eager = 1.7
		Shot.DOWN:                                          # he is beaten: it stays where it was, sinks with him and comes a little nearer
			if was != Shot.DOWN:
				_held = Vector2(_view.x, _ox.x)
			_held.x += 0.05 * signf(_held.y + 1e-4) * dt
			var e := smoothstep(0.2, 2.8, p.state_time)
			swing = wrapf(_held.x - yaw, -PI, PI)
			big = fill * lerpf(1.0, 1.35, e)
			fov = lens - 3.0 * e
			ox = _held.y * lerpf(1.0, 0.8, e)
			oy = lerpf(-0.10, -0.40, e)
			high = lerpf(MID, 0.28, e)
			tip = 0.03 + 0.3 * atan(hill)
			come = 0.0
			eager = 1.4
		Shot.SKY:
			yaw = lerp_angle(yaw, _sky, 1.0 - exp(-dt / 0.35))
			big = fill * 0.74
			fov = lens + 2.0
			ox = 0.0
			oy = -0.44
			tip = 0.26 - pitch
			# on the face of a dune the sand rises behind him: close up, over his shoulder
			steep = clampf((_slope(_him, Vector3(sin(yaw), 0.0, cos(yaw)) * 2.0) - 0.10) / 0.30, 0.0, 1.0)
			big = lerpf(big, 1.18, steep)
			oy = lerpf(oy, -0.74, steep)
			high = lerpf(high, 1.16, steep)
			come = 0.0
			eager = lerpf(2.0, 2.8, steep)
	# one that comes close to him, or stands above him on the slope, does not
	# lose its head to the edge of the picture: he sits lower in it then, and
	# it is seen from a little farther
	var cut := _cut_off(foes) if shot == Shot.DUEL else -0.6
	var soon := cut + clampf((cut - _cut) / maxf(dt, 1e-4), 0.0, 1.5) * 0.35      # (it is heavy: it has to begin before)
	_cut = cut
	_room = clampf(_room + clampf(soon, -0.4, 0.8) * 4.0 * dt, 0.0, 1.0)
	oy -= 0.28 * _room * _own
	big /= 1.0 + 0.34 * _room * _own
	big /= 1.0 + 0.3 * clampf(_below.x / 0.5, 0.0, 1.0) * _own
	# he is in the air: it draws back a little, so that his head stays in the
	# picture (down the face of a dune the sand falls away under him)
	_aloft = draw(_aloft, 1.0 if state == Player.State.AIR and shot != Shot.RIDE else 0.0, 5.0 if state == Player.State.AIR else 2.6, dt)
	big /= 1.0 + 0.22 * _aloft.x * _own
	# down a steep face it would look so far down that there is only sand:
	# rather than lose the horizon it lets him sit lower in the picture
	if shot in [Shot.FOOT, Shot.RIDE, Shot.AFTER]:
		var half := deg_to_rad(fov) * 0.5
		var lost := clampf(-(half - 0.05) - (pitch + tip), 0.0, maxf(-tip, 0.0))
		lost = minf(lost, maxf(oy + (0.64 if shot != Shot.RIDE else 0.56), 0.0) * half)      # (the sword under his feet has to stay in it)
		tip += lost
		oy -= lost / half * _own
	var d := _far(big, fov)
	# what it does by itself it gives up while the hand has the camera
	swing *= _own
	tip = clampf(tip, -0.55, 0.30 if shot != Shot.SKY else 0.9) * _own
	# left alone it comes round behind him; not when he runs towards it
	var off := wrapf(_way - yaw, -PI, PI)
	var goal := 0.0
	if _own > 0.0 and speed > 0.8 and come > 0.0 and (_idle > 1.4 or riding) and near == 0 and absf(off) < 2.5:
		var most := 1.9 if riding else 1.1
		goal = clampf(off * come, -most, most) * _own
	_come = lerpf(_come, goal, 1.0 - exp(-dt / (0.12 if absf(goal) < absf(_come) else 0.40)))
	yaw = wrapf(yaw + _come * dt, -PI, PI)
	_press = maxf(_press - dt / 0.85, 0.0)
	_push = draw(_push, _press_to if _press > 0.0 else 0.0, 7.0 if _press > 0.0 else 2.4, dt)
	var push := _push.x * (0.2 if shot == Shot.FINISH else 1.0)      # (the blow that follows needs the room)
	d *= 1.0 - 0.22 * push
	fov -= 3.0 * push
	_swing = swing
	if _own <= 0.0:
		_goal = yaw
		_view = draw_angle(_view, yaw, 14.0, dt)
	else:
		var w := eager * (1.35 if shot == Shot.RIDE else 1.15)
		_goal = lerp_angle(_goal, yaw + swing, 1.0 - exp(-dt / 0.25))
		_view = draw(_view, _view.x + clampf(wrapf(_goal - _view.x, -PI, PI), -2.0 * ROUND / w, 2.0 * ROUND / w), w, dt)
	_view.x = wrapf(_view.x, -PI, PI)
	# the one he fights is thrown out of the picture: it makes haste
	var out := 0.0
	if shot == Shot.DUEL:
		var c := camera.global_transform.affine_inverse() * (foe.get_global_transform_interpolated().origin + Vector3(0, 0.8 * _size(foe), 0))
		out = absf(c.x) / maxf(-c.z * tan(deg_to_rad(_fov.x) * 0.5) * _wide(), 0.05)
	_haste = lerpf(_haste, smoothstep(0.45, 0.95, out), 1.0 - exp(-dt / 0.08))
	_tip = draw(_tip, tip, eager, dt)
	_dist = draw(_dist, d, eager * (1.0 + 0.8 * _haste), dt)
	_ox = draw(_ox, ox, eager * (0.9 + 1.3 * _haste), dt)
	_oy = draw(_oy, oy, eager * 0.9, dt)
	_fov = draw(_fov, fov, eager * 0.9, dt)
	_high = draw(_high, high, eager, dt)
	_close = draw(_close, steep, eager, dt)
	_all = draw(_all, 1.0 if shot in [Shot.FOOT, Shot.DUEL, Shot.FINISH, Shot.AFTER] else 0.0, 4.0, dt)
	_stance = draw(_stance, STANCE.y if state == Player.State.ATTACK else STANCE.x, 6.0, dt)
	_roll = draw(_roll, roll, 2.4, dt)


## How far the highest head of those near him is over the line it should stay
## under, a little below the picture's upper edge (1: half the picture's height).
func _cut_off(foes: Array) -> float:
	var most := -1.0
	var t := tan(deg_to_rad(_fov.x) * 0.5)
	var back := camera.global_transform.affine_inverse()
	var g := _ground()
	for f: Array in foes:
		var at: Vector3 = f[1]
		if Combat.flat(at - _him).length() < 4.8:
			at.y = g.height(at.x, at.z) if g else minf(at.y, _him.y)      # (it leaps: that passes, the picture stays)
			var c: Vector3 = back * (at + Vector3(0, 1.42 * float(f[2]), 0))
			if c.z < -0.4 and absf(c.x) < -c.z * t * _wide() * 1.05:
				most = maxf(most, c.y / (-c.z * t) - 0.88)
	return most


## From how far away he fills so much of the picture's height.
func _far(part: float, fov: float) -> float:
	return TALL / (2.0 * tan(deg_to_rad(fov) * 0.5) * part)


## How far to the right of the lens's axis he stands (m) when he and a foe
## `apart` metres from him are to be as far from the middle of the picture,
## the foe on the one side and he on the other.
func _apart(apart: float, a: float, d: float) -> float:
	return -apart * sin(a) * d / (2.0 * d + apart * cos(a))


## In a fight: where it stands, as an angle from straight behind him. Tried
## all round: both must be in the picture and neither behind the other, nobody
## between him and the lens; it goes no further than it has to, and rather
## looks towards the light. The place it has is left only for one that is
## better by `keep`. Not quite from their side: a blade that sweeps level is
## seen edge on from there, a line that does not go anywhere.
func _stand(t: Node3D, foes: Array, d: float, keep: float) -> float:
	var to := Combat.flat(t.get_global_transform_interpolated().origin - _him)
	if to.length() < 0.3:
		return _theta
	var base := Combat.yaw_for(to)
	var now := wrapf(_view.x - base, -PI, PI)
	var tw := tan(deg_to_rad(lens - 2.0) * 0.5) * _wide()
	var g := _ground()
	var best := _theta
	var least := INF
	for i in range(-1 if keep > 0.0 else 0, 14):
		var a := _theta if i < 0 else (0.28 + 0.11 * (i % 7)) * (1.0 if i < 7 else -1.0)
		var y := base + a
		var f := Vector3(-sin(y), 0.0, -cos(y))
		var r := Vector3(cos(y), 0.0, -sin(y))
		var xb := _apart(to.length(), a, d)
		var cam := _him - f * d - r * xb
		var c := 0.42 * absf(wrapf(a - now, -PI, PI)) + 0.35 * absf(absf(a) - 0.56)
		if i < 0:
			c += 5.0 * (maxf(absf(a) - SIDE, 0.0) + maxf(0.22 - absf(a), 0.0)) - keep
		if is_finite(light):
			c += 0.75 * (1.0 - cos(y - light))
		for k: Array in foes:
			var rel := Combat.flat((k[1] as Vector3) - cam)
			var deep := rel.dot(f)
			var x := rel.dot(r)
			var broad := 0.42 * float(k[2])
			var it: bool = k[0] == t
			if deep < 0.25:
				c += 5.0 if it else 0.15
			elif deep < d - 0.25:
				c += 3.0 * clampf((broad + 0.40 - absf(x - xb * deep / d)) / 0.6, 0.0, 1.0)
				if absf(x) < deep * tw + broad:
					c += 2.2 * (d - deep) / d
			else:
				c += (1.0 if it else 0.3) * clampf((0.80 - absf(x / deep - xb / d) * d) / 0.5, 0.0, 1.0)
				if absf(x) > deep * tw - broad:
					c += 4.0 if it else 0.45
		if g:
			c += 1.5 * clampf((float(g.height(cam.x, cam.z)) - _him.y - 0.5) / 0.8, 0.0, 1.0)
		if c < least:
			least = c
			best = a
	return best


func _wide() -> float:
	if wide > 0.0:
		return wide
	var s := camera.get_viewport().get_visible_rect().size if camera.is_inside_tree() else Vector2(16, 9)
	return s.x / maxf(s.y, 1.0)


# ---------------------------------------------------------------- its weight

## It goes after him like something heavy that knows how fast he goes: no jolt
## of his reaches it, and it neither runs away from him nor stays behind.
func _carry(dt: float) -> void:
	if dt <= 0.0:
		return
	var w := 5.4 if shot != Shot.DUEL else 4.6
	var part := 0.86 if shot != Shot.RIDE else 0.97
	_at.x = _after(0, w, part, dt)
	_at.z = _after(2, w, part, dt)
	# (a jump leaves it where it is; down the face of a dune on the sword it
	# goes with him, or his feet and the sword fall out of the picture)
	_at.y = _tall
	if shot == Shot.RIDE:
		_tall = _after(1, 8.5, 1.0, dt)
	else:
		_tall = _after(1, 5.4, 0.94, dt)
	# never so late that he leaves the picture: the further it is from him the
	# more it is held, not all at once
	var room := _dist.x * tan(deg_to_rad(_fov.x) * 0.5)
	_tall = clampf(_tall, _him.y - 1.6 * room, _him.y + 1.2 * room)
	var most := room * (0.66 if _tall < _him.y else 0.50)
	_at.y = _him.y + most * tanh((_tall - _him.y) / most)
	focus = _at + Vector3(0, _high.x, 0)


func _after(i: int, w: float, part: float, dt: float) -> float:
	var to := _him[i] if i != 1 else _base
	var u := _go[i] * part
	var d := _at[i] + u * dt - to
	var y := _at_v[i] - u
	var c := y + w * d
	var e := exp(-w * dt)
	_at_v[i] = u + (y - w * c * dt) * e
	return to + (d + c * dt) * e


# ---------------------------------------------------------------- the place

func _place(dt: float) -> void:
	var t := tan(deg_to_rad(_fov.x) * 0.5)
	var d := _dist.x
	var look := clampf(pitch + _tip.x, -1.25, 0.45)
	# over the sand, and never so far behind a crest that he is not seen down
	# to his knees; it begins to rise before it has to, and well before the
	# foot of a cliff
	if _ground():
		var up := _oy.x * t
		var v := Vector3(_go.x, 0, _go.z)
		var seen := lerpf(_over(_at, d, _view.x), _clear(_at, d, _view.x), _close.x) + up
		var soon := _at + v * (0.75 if v.length() < 1.6 else 1.2 / v.length())
		soon.y += _slope(_at, soon - _at) * Vector2(soon.x - _at.x, soon.z - _at.z).length()
		var goal := maxf(seen, lerpf(_over(soon, d, _view.x), _clear(soon, d, _view.x), _close.x) + up)
		for ahead: float in [0.25, 0.5]:
			goal = maxf(goal, _clear(_at + v * ahead, d, _view.x + _view.y * ahead) + up)
		if _lift.x < -1.0:
			_lift = Vector2(goal, 0)
		_lift = draw(_lift, goal, lerpf(3.4, 4.6, _close.x), dt)
		if _lift.x < seen:
			_lift = Vector2(minf(seen, _lift.x + 1.3 * dt), maxf(_lift.y, 0.0))
		_lift.x = maxf(_lift.x, _clear(_at, d, _view.x) + up)
		# (the lower of the two, gently from the one to the other)
		var soft := 0.07 + 0.03 * _close.x
		var h := clampf(0.5 + 0.5 * (-_lift.x - look) / soft, 0.0, 1.0)
		look = lerpf(-_lift.x, look, h) - soft * h * (1.0 - h)
	var view := Basis.from_euler(Vector3(look, _view.x + _aside.x, 0.0))
	var off := view.z * d - view.x * (_ox.x * d * t * _wide()) - view.y * (_oy.x * d * t)
	var him := _him + Vector3(0, _high.x, 0)
	# (he stops dead and it does not, for it is heavy: it comes up to him, but
	# not on to him, nor past him)
	var late := focus - him
	var flat := Vector3(late.x, 0.0, late.z)
	if flat.length() > 1e-4:
		late += flat * (LATE * d * tanh(flat.length() / (LATE * d)) / flat.length() - 1.0)
	off += late
	off -= view.y * (_feet(him + off * _pull, view, t, dt) / _pull)
	_walls(him, off, dt)
	if absf(_roll.x) > 1e-4:
		view = view * Basis(Vector3(0, 0, 1), _roll.x)
	camera.fov = _fov.x
	var at := him + off * _pull
	# (beside him on a steep face the sand may lie higher than straight behind
	# him, where _clear looked: a hand's breadth over it, whatever the rest says)
	if _ground():
		var x := float(_ground().height(at.x, at.z)) + 0.20 - at.y
		at.y += 0.0 if x < -OVER else x if x > OVER else (x + OVER) * (x + OVER) / (4.0 * OVER)
	camera.global_transform = Transform3D(view, at)


## How far (m) it has to come down so that his feet stay in the picture. Down
## the side of a dune, in a lunge or with a foe above him he sank out of it.
## And one who stands below him there is seen down to the knee.
func _feet(at: Vector3, view: Basis, t: float, dt: float) -> float:
	var low_foe := 0.0
	if shot == Shot.DUEL and is_instance_valid(_foe):
		var c := (_foe.get_global_transform_interpolated().origin + Vector3(0, 0.3 * _size(_foe), 0) - at) * view
		if c.z < -0.5:
			low_foe = clampf(c.z * t * FEET - c.y, 0.0, 1.5)
	_below = draw(_below, low_foe, 6.0, dt)
	if _all.x < 0.01:
		return 0.0
	# where he stands, and the lowest that a foot can be round it: towards the
	# lens or down the slope
	var near := Vector3(view.z.x, 0.0, view.z.z).normalized() * _stance.x
	var mid := _seen(_him, at, view, t)
	var low := mid.x - Vector2(mid.x - _seen(_him + near, at, view, t).x, mid.x - _seen(_him + near.cross(Vector3.UP), at, view, t).x).length()
	var x := -FEET - low
	var up := 0.0 if x < -SOFT else x if x > SOFT else (x + SOFT) * (x + SOFT) / (4.0 * SOFT)
	# (drawn in by a wall it can't have the whole of him: rather his head then;
	# and it stays over the sand)
	var top := (_him + Vector3(0, TALL, 0) - at) * view
	var most := maxf(0.94 - top.y / (maxf(-top.z, 0.3) * t), 0.0) * mid.y
	if _ground():
		most = minf(most, maxf(at.y - 0.2 - float(_ground().height(at.x, at.z)), 0.0))
	return minf(maxf(up * mid.y, _below.x), most) * _all.x


## How high in the picture the sand is seen there (1: its upper edge), and half
## the picture's height at that distance.
func _seen(p: Vector3, at: Vector3, view: Basis, t: float) -> Vector2:
	if _on_sand():
		p.y += float(_ground().height(p.x, p.z)) - float(_ground().height(_him.x, _him.z))
	var c := (p - at) * view
	var half := maxf(-c.z, 0.3) * t
	return Vector2(c.y / half, half)


func _on_sand() -> bool:
	return _ground() != null and absf(_him.y - float(_ground().height(_him.x, _him.z))) < 0.4


## How fast the sand takes him up or down as he goes over it (m/s): his body
## itself is only set down on it and doesn't know.
func _falls(v: Vector3) -> float:
	return _rises(v) if _on_sand() else 0.0


func _rises(v: Vector3) -> float:
	var n: Vector3 = _ground().normal_at(_him.x, _him.z)
	return clampf(-(n.x * v.x + n.z * v.z) / maxf(n.y, 0.3), -8.0, 8.0)


## He jumps: it goes on along the sand under him and lets him rise in the
## picture, and it isn't thrown down the slope with him. Only what he gets
## higher than a hop it goes up too. Returns how fast (m/s).
func _flies(v: Vector3, gravity: float) -> float:
	var sand := _took_off
	var goes := 0.0
	if not is_finite(sand):
		if _ground() == null:
			return v.y
		sand = _ground().height(_him.x, _him.z)
		goes = _rises(v)
	if _him.y < sand:                              # (down from something)
		return v.y
	var x := _him.y - sand - HOP * minf(_dist.x * tan(deg_to_rad(_fov.x) * 0.5) / 1.58, 1.0)      # (seen from nearer there is less room over his head)
	var up := 0.0 if x < -0.3 else x if x > 0.3 else (x + 0.3) * (x + 0.3) / 1.2
	_base = sand + up
	# (it learns of his speed late: how much quicker he falls by then is known)
	return lerpf(goes, v.y - gravity * LAZY, clampf((x + 0.3) / 0.6, 0.0, 1.0))


## How far down it has to look so that it is itself over the sand.
func _clear(at: Vector3, far: float, way: float) -> float:
	var sand: float = _ground().height(at.x + sin(way) * far, at.z + cos(way) * far)
	return atan2(sand + 0.20 - at.y - _high.x, far)


## How far down it has to look (an angle) to see him over the sand from there.
func _over(at: Vector3, far: float, way: float) -> float:
	var g := _ground()
	var knee: float = g.height(at.x, at.z)
	var mid := maxf(at.y, knee) + _high.x
	knee += 0.20
	var b := Vector2(sin(way), cos(way)) * far
	var up := -1.2
	for i in 8:
		var k := (i + 1) / 8.0
		var sand: float = g.height(at.x + b.x * k, at.z + b.y * k) + lerpf(0.03, 0.32, k)
		up = maxf(up, atan2((sand - knee * (1.0 - k)) / k - mid, far))
	return up


## What stands between him and the lens. A trunk or a pillar that passes is let
## pass; only when he stays hidden behind something does it come closer, until
## it has him before it. Into a thing itself it never goes: that it sees coming
## and is out of the way in time, and else it goes at once.
func _walls(him: Vector3, off: Vector3, dt: float) -> void:
	if _ground() and _sand.is_empty():
		for b in _ground().find_children("*", "CollisionObject3D", true, false):
			_sand.append((b as CollisionObject3D).get_rid())
		if _ground() is CollisionObject3D:
			_sand.append((_ground() as CollisionObject3D).get_rid())
	var soon := him + Vector3(_go.x, 0.0, _go.z) * 0.35
	var then := off.rotated(Vector3.UP, clampf(_view.y * 0.35, -0.5, 0.5))
	_behind = _behind + dt if _hides(him, off) else maxf(_behind - 2.0 * dt, 0.0)
	var goal := 1.0
	if _behind > 0.16 or _inside(him + off) or _pull < 0.95 and _inside(him + off * _pull):
		goal = _reach(him, off)
	if _inside(soon + then) or _pull < 0.95 and _inside(soon + then * _pull):
		goal = minf(goal, _reach(soon, then))
	# no room for it at all: it goes round him to where there is some
	_look_round -= dt
	if _look_round <= 0.0 and (goal * off.length() < 1.7 or _aside_to != 0.0):
		_look_round = 0.15
		var plain := off.rotated(Vector3.UP, -_aside.x)
		var best := 0.0
		var most := -9.0
		for i in 13:
			var a := 0.35 * ceilf(i * 0.5) * (1.0 if i % 2 else -1.0)
			var room := _reach(him, plain.rotated(Vector3.UP, a))
			var c := minf(room, 0.8) - 0.10 * absf(a) - 0.06 * absf(a - _aside_to)
			if c > most:
				most = c
				best = a
		_aside_to = best
	_aside = draw(_aside, _aside_to, 3.2, dt)
	_pull = lerpf(_pull, goal, 1.0 - exp(-(8.0 if goal < _pull else 2.4) * dt))
	if _inside(him + off * _pull):
		_pull = minf(_pull, _reach(him, off))


func _inside(at: Vector3) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball
	q.transform = Transform3D(Basis(), at)
	q.collision_mask = Combat.LAYER_WORLD
	q.exclude = _sand
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


## Is he behind something as seen from there (head, middle and both sides; one
## that is seen will do).
func _hides(from: Vector3, off: Vector3) -> bool:
	var space := get_world_3d().direct_space_state
	var side := off.cross(Vector3.UP).normalized() * 0.32
	for a: Vector3 in [Vector3(0, 0.45, 0), Vector3.ZERO, side, -side]:
		var q := PhysicsRayQueryParameters3D.create(from + a, from + off + a * 0.2, Combat.LAYER_WORLD, _sand)
		if space.intersect_ray(q).is_empty():
			return false
	return true


## How much of the way to the lens is free (the sand is _over's).
func _reach(from: Vector3, off: Vector3) -> float:
	var space := get_world_3d().direct_space_state
	var far := maxf(off.length(), 0.3)
	if _inside(from):
		# He is so close to a wall that the ball touches it before it sets out.
		# A body touched at the start is left out of a motion's test, and all
		# houses of a town are one body: a ray finds the face he looks at.
		var ray := PhysicsRayQueryParameters3D.create(from, from + off, Combat.LAYER_WORLD, _sand)
		var face := space.intersect_ray(ray)
		if face.is_empty():
			return 1.0
		return clampf((from.distance_to(face.position) - _ball.radius) / far, 0.3 / far, 1.0)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _ball
	q.transform = Transform3D(Basis(), from)
	q.motion = off
	q.collision_mask = Combat.LAYER_WORLD
	q.exclude = _sand
	return clampf(space.cast_motion(q)[0], 0.3 / far, 1.0)


## Everything where it belongs at once (the first picture, a respawn).
func _start() -> void:
	_new = false
	_at = _him
	_tall = _him.y
	_at_v = _go
	_view = Vector2(yaw, 0)
	_goal = yaw
	_tip = Vector2.ZERO
	_lift = Vector2(-2, 0)
	_dist = Vector2(_far(fill, lens), 0)
	_fov = Vector2(lens, 0)
	_high = Vector2(MID, 0)
	_pull = 1.0
	_behind = 0.0
	_aside = Vector2.ZERO
	_aside_to = 0.0


func jump_to_him() -> void:
	_new = true


## Takes the picture over from another camera, exactly as it stands: from
## there it goes its own way.
func take_over(from: Transform3D, fov: float) -> void:
	_look_at_him(0.0)
	_start()
	var e := from.basis.get_euler()
	yaw = e.y
	_goal = yaw
	_view = Vector2(e.y, 0)
	pitch = -0.10
	_tip = Vector2(e.x - pitch, 0)
	_roll = Vector2(e.z, 0)
	_fov = Vector2(fov, 0)
	var b := Basis.from_euler(Vector3(e.x, e.y, 0))
	var q := (focus_now() - from.origin) * b                  # him, as that camera sees him: right, up, behind it
	var t := tan(deg_to_rad(fov) * 0.5)
	_dist = Vector2(maxf(-q.z, 0.5), 0)
	_ox = Vector2(q.x / (_dist.x * t * _wide()), 0)
	_oy = Vector2(q.y / (_dist.x * t), 0)


func focus_now() -> Vector3:
	return _at + Vector3(0, _high.x, 0)

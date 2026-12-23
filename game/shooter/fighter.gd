class_name Fighter
extends ShooterHero
## Someone the game plays: the player's own body, with AGLS's movement, weapon,
## traversal and vehicle under it (ShooterHero), and in place of a camera and
## keys a pair of eyes (FighterEyes) and this small mind, which fills `ctl` as
## hands would. A job is given from outside (Breakdown): hold a post, mend the
## pickup, run somewhere, get in at the wheel or onto the bed.

enum Job { HOLD, WORK, GO, WHEEL, BED, WAIT }

signal fell(f: Fighter)
signal arrived(f: Fighter)

const NAMES := {"mechanic": "The mechanic", "sergeant": "The sergeant", "nomad": "The nomad", "chief": "The chief", "gunner": "The gunner", "driver": "The driver", "runner": "The runner"}
const SEES := 48.0
const FIRES := 24.0                # farther off he lets the dead come
const BULLET := 0.32               # of a round's worth, theirs on people (the player's own do all of it)
const TOO_NEAR := 3.0              # he gives ground (and strikes at BUTT)
## The same with his hands and feet, when the rifle is on his back (AGLS's that
## stay where they stand).
const FISTS := [["agls_melee/AGLS_MeleeFight_Hands_AttackSingle_RH_02", 0.47, 1.10], ["agls_melee/AGLS_MeleeFight_Hands_AttackSingle_RH_02", 0.47, 1.10], ["agls_melee/AGLS_MeleeFight_Leg_AttackSingle_RL_01", 0.60, 1.15]]
const REACT := {"B": "agls_react/AGLS_HitReactionInPlace_Spine03_B", "LB": "agls_react/AGLS_HitReactionInPlace_Spine03_LB", "RB": "agls_react/AGLS_HitReactionInPlace_Spine03_RB",
	"HL": "agls_react/AGLS_HitReactionInPlace_Head_LB", "HR": "agls_react/AGLS_HitReactionInPlace_Head_RB"}
const KNOCKED := "agls_melee/AGLS_MeleeFight_HitReact_MoveF_FallOnGround_01"
const KNOCKED_FOR := 0.90                          # (from there on the clip gets him up again)
const GET_UP := "agls_melee/ALS_CLF_GetUp_Front"      # it begins flat on his face: so he lies
const ON_BACK := Vector3(-0.09, 0.0, -0.200)       # his rifle, slung: no pack between them
const CROUCHED := "agls_cover/MM_Cover_Crouch_Idle_R"
const STANDING := "agls_react/MM_Neutral_Stand_Idle"
## What he aims at on the dead, and how often.
const PLACES := [["UpperChest", 5], ["Head", 2], ["LeftUpperArm", 1], ["RightUpperArm", 1], ["LeftLowerArm", 1], ["RightLowerArm", 1], ["LeftUpperLeg", 1], ["RightUpperLeg", 1], ["LeftLowerLeg", 1], ["RightLowerLeg", 1]]

var eyes: FighterEyes
var job := Job.HOLD
var post := Vector3.INF            # where he stands
var post_radius := 1.2
var goal := Vector3.INF
var pace := "sprint"               # walk, run, sprint
var hostile := false               # he shoots at people of the other side
var spared := false                # the others do not shoot at him (they want him alive, or he has no rifle up)
var tough := 1.0                   # what a hit takes from him
var steady := 1.0                  # how well he shoots
var every := 1                     # posed every so many ticks (Unreal's Update Rate Optimisation); he thinks and moves in all of them
var _owed := 0.0
var foe: Node3D
var truck: DrivenPickup
var seat := Transform3D.IDENTITY   # his place on the bed, in the truck's frame
var seat_low := false              # crouched there
var drive_to := PackedVector3Array()
var drive_fast := 1.0
var works := []                    # [clip, from, to, rate]: what his hands do while he mends
var rng := RandomNumberGenerator.new()
var ragdoll: ZombieRagdoll

var _look_for := 0.0
var _place := "UpperChest"
var _err := Vector3.ZERO
var _gap := 0.0
var _burst := 0.3
var _clear := false
var _clear_t := 0.0
var _way := PackedVector3Array()
var _way_i := 0
var _way_t := 0.0
var _down := false
var felled := false                # knocked down: from the blow till he is up again
var _work_i := 0
var _work_t := 0.0
var _work_at := Transform3D.IDENTITY
var _mounting := false
var _settle := {}
var _drive_i := 0
var _nudge := 0.0
var _phase := 0


static func available(who: String) -> bool:
	return ResourceLoader.exists(AglsMan.PERSON % who)


func _ready() -> void:
	autopilot = true
	eyes = FighterEyes.new()
	eyes.name = "Eyes"
	add_child(eyes)
	cam = eyes
	super()
	layer.pack = ON_BACK
	bite = BULLET
	climbs = false
	collision_mask = 1 | 2 | 4
	rng.seed = hash(person)
	_phase = absi(hash(person)) % 2
	eyes.yaw = rotation.y
	eyes.want = global_position - global_basis.z * 10.0 + Vector3.UP * 1.5
	reserve = 99999
	ammo = rng.randi_range(18, 30)


func _head() -> Vector3:
	return global_position + Vector3.UP * (0.95 if crouched else 1.58)


# --- every tick ------------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if ragdoll:
		_lie(delta)
		return
	for k in ["aim", "fire", "cover", "jump", "sprint", "reload", "walk"]:
		ctl[k] = false
	ctl["move"] = Vector2.ZERO
	ctl["roll"] = Vector2.ZERO
	if not dead:
		if not _down:
			_mind(delta)
	eyes.look(_head(), delta)
	super(delta)
	reserve = 99999


## What comes after a clip of his: he lies where he fell, he is up, he goes
## back to his work.
func _clip_over(next: String) -> void:
	if next == "lie":
		_down = true
		if model is AglsMan:
			(model as AglsMan).next_blend = 0.38                  # his arms give way
	elif next == "up":
		_down = false
	elif next == "back" and state == "WORK":
		_settle = {"a": global_transform, "b": _work_at, "t": 0.0, "secs": 0.35}


func _cover_clip() -> String:
	if _clip != "":
		return _clip
	if _down:
		return GET_UP
	if state == "RIDE":
		return CROUCHED if seat_low else STANDING
	return super()


func _cover_time() -> float:
	return 0.0 if _down and _clip == "" else -1.0


func _animate(delta: float) -> void:
	_owed += delta
	var sk: Skeleton3D = model.skel
	var by_hand := every > 1 and state == "MOVE" and _clip == "" and not dead
	var mode := Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_MANUAL if by_hand else Skeleton3D.MODIFIER_CALLBACK_MODE_PROCESS_IDLE
	if sk.modifier_callback_mode_process != mode:
		sk.modifier_callback_mode_process = mode
	if by_hand and (Engine.get_physics_frames() + _phase) % every != 0:
		return
	var d := _owed
	_owed = 0.0
	super(d)
	if by_hand:
		sk.advance(d)


# --- his mind --------------------------------------------------------------------------------

func _mind(delta: float) -> void:
	_look_for -= delta
	if _look_for <= 0.0 or not _alive(foe):
		_look_for = rng.randf_range(0.3, 0.55)
		var was := foe
		foe = _choose()
		if foe != was:
			_aim_anew(0.55)
	if _clip != "":
		eyes.want = _spot(foe) if foe else eyes.want
		return
	if state in ["CLIMB", "ROLL"]:
		return
	match job:
		Job.HOLD:
			_hold(delta)
		Job.GO:
			if _go(goal, delta) < 0.7:
				job = Job.HOLD
				post = goal
				arrived.emit(self)
			_fire_on_the_run(delta)
		Job.WHEEL:
			_to_the_wheel(delta)
		Job.BED:
			_to_the_bed(delta)
		Job.WAIT:
			if foe and state != "WORK":
				eyes.want = _spot(foe)
		Job.WORK:
			_fend()
	if state == "RIDE" and job != Job.WORK:
		_shoot_at(delta)


static func _alive(n: Variant) -> bool:
	return is_instance_valid(n) and not bool((n as Node).get("dead"))


## Whom he takes on: the nearest he can see, sharing them out with the others.
func _choose() -> Node3D:
	var best: Node3D = null
	var bs := INF
	var taken := {}
	for p: ShooterHero in get_tree().get_nodes_in_group("people"):
		if p is Fighter and p != self and p.side == side and (p as Fighter).foe:
			taken[(p as Fighter).foe] = true
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		if z.dead or not z.visible:
			continue
		var d := z.global_position.distance_to(global_position)
		if d > SEES:
			continue
		var s := d + (4.0 if taken.has(z) and d > 6.0 else 0.0) - (3.0 if z.target == self else 0.0) + (0.0 if d < 5.0 or _line(_spot(z)) else 14.0) - (1.5 if z == foe else 0.0)
		if s < bs:
			bs = s
			best = z
	if hostile:
		for p: ShooterHero in get_tree().get_nodes_in_group("people"):
			if p.side == side or p.dead or not p.visible or (p is Fighter and ((p as Fighter).felled or (p as Fighter).spared)):
				continue
			var d := p.global_position.distance_to(global_position)
			var s := d * 0.7 + (0.0 if _line(_spot(p)) else 14.0) - (1.5 if p == foe else 0.0)
			if s < bs:
				bs = s
				best = p
	return best


func _spot(n: Node3D) -> Vector3:
	if n is Zombie:
		var z := n as Zombie
		var b := _place if not z.model.gone.has(_place) and not z.crawling else ("Head" if z.crawling else "UpperChest")
		return z.model.at_bone(b)
	var p := n as ShooterHero
	return p.global_position + Vector3.UP * (1.22 if not p.crouched and p.state != "ROLL" else 0.72)


func _line(p: Vector3) -> bool:
	var from := _head()
	var q := PhysicsRayQueryParameters3D.create(from, p)
	q.collision_mask = 1
	if state == "RIDE" and truck:
		q.exclude = [truck.get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## None of his own near the line he would fire along.
func _friend_in_the_way(p: Vector3) -> bool:
	var a := _head() - Vector3.UP * 0.2
	for o: ShooterHero in get_tree().get_nodes_in_group("people"):
		if o == self or o.side != side or o.dead:
			continue
		var c := o.global_position + Vector3.UP * 1.1
		var n := Geometry3D.get_closest_point_to_segment(c, a, p)
		if n.distance_to(c) < 0.55 and n.distance_to(a) > 0.4 and n.distance_to(p) > 0.8:
			return true
	return false


func _aim_anew(wide: float) -> void:
	var total := 0
	for r: Array in PLACES:
		total += int(r[1])
	var k := rng.randi() % total
	for r: Array in PLACES:
		k -= int(r[1])
		if k < 0:
			_place = r[0]
			break
	_err = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.8), rng.randf_range(-1, 1)) * wide / steady


## Aims at him and fires in short bursts while the line is on him.
func _shoot_at(delta: float) -> bool:
	if foe == null or layer.equipping():
		return false
	var p := _spot(foe)
	var d := p.distance_to(_head())
	_err *= exp(-2.4 * delta)
	eyes.want = p + _err
	eyes.rate = 9.0
	ctl["aim"] = true
	_clear_t -= delta
	if _clear_t <= 0.0:
		_clear_t = 0.12
		_clear = _line(p) and not _friend_in_the_way(p)
	if _reload_t >= 0.0:
		return true
	if _gap > 0.0:
		_gap -= delta
	elif d > FIRES and foe is Zombie and side == "crew" and truck and foe.global_position.distance_to(truck.global_position) > 17.0:
		return true                                            # he waits until they are worth a round
	elif _clear and aim_w > 0.85 and eyes.off() < maxf(0.014, 0.20 / maxf(d, 1.0)):
		ctl["fire"] = true
		_burst -= delta
		if _burst <= 0.0:
			_burst = rng.randf_range(0.16, 0.48) if d < 14.0 else rng.randf_range(0.10, 0.26)
			_gap = rng.randf_range(0.22, 0.55) + d * 0.014
			_aim_anew(0.10 + d * 0.006)
	return true


# --- holding a place -------------------------------------------------------------------------

func _hold(delta: float) -> void:
	if state == "RIDE":
		return
	var near: Zombie = null
	var nd := TOO_NEAR
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		if z.dead or absf(z.global_position.y - global_position.y) > 1.0:
			continue
		var d := z.global_position.distance_to(global_position)
		if d < nd:
			nd = d
			near = z
	if near:
		if foe != near:
			foe = near
			_aim_anew(0.2)
		if nd < BUTT and _butt_cd <= 0.0 and not near.crawling:
			_strike(near)
			return
		ctl["move"] = _stick(_give_ground(near)) * (1.0 if nd < 2.2 else 0.7)
	elif post != Vector3.INF and Vector2(post.x - global_position.x, post.z - global_position.z).length() > post_radius:
		_go(post, delta)
		if foe == null or foe.global_position.distance_to(global_position) > 14.0:
			return
	if not _shoot_at(delta):
		# nobody about: he looks round, his back to the truck
		eyes.rate = 1.6
		_nudge -= delta
		if _nudge <= 0.0:
			_nudge = rng.randf_range(1.6, 3.4)
			var out := (global_position - truck.global_position) if truck else -global_basis.z
			out.y = 0.0
			eyes.want = global_position + out.normalized().rotated(Vector3.UP, rng.randf_range(-0.9, 0.9)) * 14.0 + Vector3.UP * 1.4


## Away from the one who is upon him, along ground he can walk on, not far
## from his post and not into another's arms.
func _give_ground(z: Zombie) -> Vector3:
	var away := global_position - z.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.05 else global_basis.z
	var best := Vector3.ZERO
	var bs := -INF
	var map := get_world_3d().navigation_map
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2, 1.9, -1.9]:
		var d := away.rotated(Vector3.UP, a)
		var p := global_position + d * 1.5
		var on := NavigationServer3D.map_get_closest_point(map, p)
		if Vector2(on.x - p.x, on.z - p.z).length() > 0.35:
			continue
		var s := -absf(a) * 0.5
		if post != Vector3.INF:
			s -= p.distance_to(post) * 0.35
		for o: Zombie in get_tree().get_nodes_in_group("zombies"):
			if not o.dead:
				s -= 1.6 * maxf(0.0, 2.6 - o.global_position.distance_to(p))
		if s > bs:
			bs = s
			best = d
	return best


## He leaves his work for whoever has come within his reach, and goes back to it.
func _fend() -> void:
	if state != "WORK" or _butt_cd > 0.0 or works.is_empty():
		return
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		if z.dead or z.crawling or z.global_position.distance_to(global_position) > 1.35:
			continue
		var b: Array = FISTS[rng.randi() % FISTS.size()]
		if not model.anim.has_animation(b[0]):
			return
		var to := z.global_position - global_position
		_settle = {"a": global_transform, "b": Transform3D(Basis(Vector3.UP, atan2(-to.x, -to.z)), global_position), "t": 0.0, "secs": 0.22}
		_butt = {"on": z, "at": b[1]}
		_butt_cd = rng.randf_range(1.5, 2.1)
		if model is AglsMan:
			(model as AglsMan).next_blend = 0.15
		play(b[0], float(b[2]), "back")
		return


# --- going places ----------------------------------------------------------------------------

## A direction of the world as his stick has it.
func _stick(dir: Vector3) -> Vector2:
	var f := eyes.flat_forward()
	return Vector2(dir.dot(f.cross(Vector3.UP)), dir.dot(f)).limit_length(1.0)


## On towards `p` by the walkable mesh; how far it still is, flat.
func _go(p: Vector3, delta: float) -> float:
	var left := Vector2(p.x - global_position.x, p.z - global_position.z).length()
	if left < 0.25:
		return left
	_way_t -= delta
	if _way.is_empty() or _way_t <= 0.0:
		_way_t = 0.5
		_way = WalkMap.way(get_world_3d(), global_position, p)
		_way_i = 1
	while _way_i < _way.size() - 1 and Vector2(_way[_way_i].x - global_position.x, _way[_way_i].z - global_position.z).length() < 0.55:
		_way_i += 1
	var to: Vector3 = _way[mini(_way_i, _way.size() - 1)] - global_position
	if _way_i >= _way.size() - 1 and left < 2.5:
		to = p - global_position                              # the last steps straight on
	to.y = 0.0
	if to.length() < 0.05:
		return left
	var dir := _round_others(to.normalized(), p) if left > 1.4 else to.normalized()
	if not bool(ctl["aim"]):
		eyes.want = _head() + dir * 9.0 - Vector3.UP * 0.25
		eyes.rate = 7.0
	ctl["sprint"] = pace == "sprint" and left > 2.0
	ctl["move"] = _stick(dir)
	return left


## Not into the back or the arms of anyone (but the one he goes to): past him,
## on the side where he is not.
func _round_others(dir: Vector3, end: Vector3) -> Vector3:
	var right := dir.cross(Vector3.UP)
	for o: ShooterHero in get_tree().get_nodes_in_group("people"):
		if o == self or o.dead or _flat(o.global_position, end) < 1.3:
			continue
		var d := o.global_position - global_position
		var on := d.dot(dir)
		var off := d.dot(right)
		if on > 0.0 and on < 2.0 and absf(off) < 0.85 and absf(d.y) < 1.0:
			return dir.rotated(Vector3.UP, 0.75 if off > 0.0 else -0.75)
	return dir


var _run_t := 0.0
## Running at people he now and then throws up the rifle and fires as he goes.
func _fire_on_the_run(delta: float) -> void:
	if foe == null or not hostile:
		return
	_run_t += delta
	var c := fposmod(_run_t + float(_phase) * 0.9 + rng.seed % 3 * 0.5, 2.4)
	if c < 0.95 and foe.global_position.distance_to(global_position) < 26.0:
		var dir := _world_move()
		_shoot_at(delta)
		ctl["sprint"] = false
		ctl["move"] = _stick(dir)


func _world_move() -> Vector3:
	var mv: Vector2 = ctl["move"]
	var f := eyes.flat_forward()
	return f * mv.y + f.cross(Vector3.UP) * mv.x


# --- mending ---------------------------------------------------------------------------------

## Bends over what he mends at `p`, facing `towards`; the rifle on his back.
func start_work(p: Vector3, towards: Vector3) -> void:
	job = Job.WORK
	state = "WORK"
	velocity = Vector3.ZERO
	var d := towards - p
	_work_at = Transform3D(Basis(Vector3.UP, atan2(-d.x, -d.z)), p)
	_settle = {"a": global_transform, "b": _work_at, "t": 0.0}
	_work_i = 0
	_work_t = 0.0


func stop_work() -> void:
	if state == "WORK":
		state = "MOVE"
		_face_yaw = rotation.y
		movement.target_yaw = _face_yaw
		model.clip_override = ""
		model.clip_time = -1.0
	job = Job.HOLD


func _work(delta: float) -> void:
	if not _settle.is_empty():
		_settle["t"] = minf(1.0, float(_settle["t"]) + delta / float(_settle.get("secs", 0.6)))
		var k := smoothstep(0.0, 1.0, float(_settle["t"]))
		global_transform = (_settle["a"] as Transform3D).interpolate_with(_settle["b"], k)
		_face_yaw = rotation.y
	if _clip != "":
		model.clip_override = _clip
		model.clip_time = _clip_t
		return
	if works.is_empty():
		return
	var w: Array = works[_work_i]
	_work_t += delta * float(w[3])
	if _work_t >= float(w[2]) - float(w[1]):
		_work_t = 0.0
		_work_i = (_work_i + 1) % works.size()
		w = works[_work_i]
		if model is AglsMan:
			(model as AglsMan).next_blend = 0.45
	model.clip_override = w[0]
	model.clip_time = float(w[1]) + _work_t


# --- the pickup ------------------------------------------------------------------------------

func _to_the_wheel(delta: float) -> void:
	if state == "DRIVE":
		if vehicle.phase == "seat":
			_drive(delta)
		return
	var p := truck.start_place().origin
	p.y = global_position.y
	if _go(p, delta) < 1.0:
		eyes.want = truck.seat_place().origin + Vector3.UP * 0.9
		eyes.rate = 10.0
		ctl["move"] = _stick((truck.seat_place().origin - global_position).slide(Vector3.UP).normalized()) * 0.6
		ctl["sprint"] = false
		_nudge -= delta
		if _nudge <= 0.0:
			_nudge = 0.12
			ctl["cover"] = true                               # his E key
	else:
		_fire_on_the_run(delta)


## Along the points he was given: at the wheel as with a stick.
func _drive(_delta: float) -> void:
	if drive_to.is_empty():
		ctl["jump"] = true                                    # the handbrake
		return
	while _drive_i < drive_to.size() - 1 and _flat(truck.global_position, drive_to[_drive_i]) < 4.5:
		_drive_i += 1
	var t := truck.to_local(drive_to[_drive_i])
	var a := atan2(t.z, maxf(t.x, 0.2))
	var v := truck.linear_velocity.length()
	ctl["move"] = Vector2(clampf(a * 2.6, -1.0, 1.0), clampf(drive_fast * (1.0 - absf(a) * 0.55) if v < 15.0 * drive_fast else 0.1, 0.12, 1.0))
	ctl["sprint"] = true


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Up over the side onto the bed: AGLS's mantle of a metre, as the player's.
func _to_the_bed(delta: float) -> void:
	if state == "RIDE":
		return
	var out := signf(seat.origin.z) if absf(seat.origin.z) > 0.05 else signf(truck.to_local(global_position).z)
	var x := clampf(seat.origin.x, -1.75, -0.95)
	var foot := truck.global_transform * Vector3(x, 0.0, out * 1.42)
	foot.y = global_position.y
	if _go(foot, delta) > 0.42:
		_fire_on_the_run(delta)
		return
	var into := (truck.global_basis.z * -out).normalized()
	var front := truck.global_transform * Vector3(x, 1.02, out * 0.83)
	velocity = into * 1.2
	_face_yaw = atan2(-into.x, -into.z)
	rotation.y = _face_yaw
	var r := {"valid": true, "front": front, "into": into, "height": front.y - global_position.y, "collider": truck, "has_back": false, "back": Vector3.ZERO,
		"has_floor": false, "floor": Vector3.ZERO, "back_height": 0.0, "depth": 1.6, "action": AglsTraversal.MANTLE}
	if climbing.start_traversal(r):
		state = "CLIMB"
		_carry = true
		_mounting = true
	else:
		push_warning("no mantle for the bed")
		get_on()


func _climb(delta: float) -> void:
	super(delta)
	if _mounting and state == "MOVE":
		_mounting = false
		get_on()


## Onto his place on the bed from wherever he is.
func get_on() -> void:
	state = "RIDE"
	velocity = Vector3.ZERO
	_air_t = 0.0
	_col.disabled = true
	_settle = {"a": truck.global_transform.affine_inverse() * global_transform, "b": seat, "t": 0.0}
	arrived.emit(self)


## Off it again, on the side `out` (+1 its right): a hop and a landing.
func get_off(out: float) -> void:
	if state != "RIDE":
		return
	state = "MOVE"
	global_position = truck.global_transform * Vector3(seat.origin.x, 1.06, out * 0.95)
	velocity = truck.global_basis.z * out * 1.9 + Vector3.UP * 1.6
	_face_yaw = AglsMovement.yaw_of(velocity)
	rotation.y = _face_yaw
	movement.target_yaw = _face_yaw
	_col.disabled = false


func _ride(delta: float) -> void:
	var to: Transform3D = seat
	if not _settle.is_empty():
		_settle["t"] = minf(1.0, float(_settle["t"]) + delta / 0.4)
		to = (_settle["a"] as Transform3D).interpolate_with(seat, smoothstep(0.0, 1.0, float(_settle["t"])))
		if float(_settle["t"]) >= 1.0:
			_settle = {}
	# turned with his aim, standing on the bed
	var yaw := eyes.yaw if bool(ctl["aim"]) or seat_low else rotation.y
	_face_yaw = lerp_angle(_face_yaw, yaw, 1.0 - exp(-7.0 * delta))
	global_transform = Transform3D(Basis(Vector3.UP, _face_yaw), (truck.global_transform * to).origin)
	velocity = Vector3.ZERO
	movement.target_yaw = _face_yaw
	movement.rotation_mode = AglsMovement.Mode.AIMING if bool(ctl["aim"]) else AglsMovement.Mode.VELOCITY


# --- being hit -------------------------------------------------------------------------------

func take_shot(amount: float, from: Vector3, at: Vector3, dir: Vector3, head := false) -> bool:
	if dead:
		return false
	ShooterFx.blood_puff(get_tree().current_scene, at, -dir, dir)
	_hurt(amount * tough, dir, head)
	if health <= 0.0:
		_die(dir * 1.2, at, 12.0)
		return true
	return false


func take_hit(amount: float, from: Vector3) -> void:
	if dead:
		return
	var dir := (global_position - from)
	dir.y = 0.0
	_hurt(amount * tough, dir.normalized(), false)
	if health <= 0.0:
		_die(dir.normalized() * 0.6)


var _flinched := -9.0
func _t_now() -> float:
	return Engine.get_physics_frames() / float(Engine.physics_ticks_per_second)


func _hurt(amount: float, dir: Vector3, head: bool) -> void:
	health -= amount
	_since_hurt = 0.0
	hurt.emit(amount)
	if _clip != "" or state in ["CLIMB", "ROLL", "DRIVE", "RIDE"] or Vector2(velocity.x, velocity.z).length() > 3.5:
		return                                                # (at a run he takes it and goes on)
	var l := global_basis.inverse() * (-dir)
	var key := ("HL" if l.x < 0.0 else "HR") if head else ("LB" if l.x < -0.3 else "RB" if l.x > 0.3 else "B")
	if state == "WORK" or _t_now() - _flinched < 1.6:         # (or a man under fire would never move again)
		return
	_flinched = _t_now()
	play(REACT[key], 0.55)


## Thrown to the ground by a blow; he gets up again when `up` says so.
func knock_down(from: Vector3) -> void:
	if dead or felled:
		return
	felled = true
	if state == "WORK":
		stop_work()
	var d := from - global_position
	_face_yaw = atan2(-d.x, -d.z)
	rotation.y = _face_yaw
	job = Job.WAIT
	_armed = false
	rifle.visible = false
	collision_layer = 0                                       # nobody stumbles over him
	play(KNOCKED, KNOCKED_FOR + 0.12, "lie")
	took.emit("down", global_position)


func get_up() -> void:
	if _down and not dead:
		_down = false
		felled = false
		_armed = true
		collision_layer = 2
		rifle.visible = true
		play(GET_UP, -1.0, "up")


## He falls as the dead do, by AGLS's physics asset; his rifle falls by itself.
func _die(v := Vector3.ZERO, at := Vector3.INF, punch := 0.0) -> void:
	if dead:
		return
	health = 0.0
	dead = true
	if state == "DRIVE" and vehicle.active():
		vehicle.drop_out()
	var on_truck := state == "RIDE"
	state = "DEAD"
	collision_layer = 0
	_col.set_deferred("disabled", true)
	_drop_rifle(v + velocity)
	var sk: Skeleton3D = model.skel
	ragdoll = ZombieRagdoll.new()
	ragdoll.name = "Ragdoll"
	sk.add_child(ragdoll)
	if (model as AglsMan).joints:
		sk.move_child(ragdoll, (model as AglsMan).joints.get_index())
	var vel := {}
	var speed := v + velocity + (truck.linear_velocity if on_truck and truck else Vector3.ZERO)
	for r: Dictionary in ZombieRagdoll.data().get("bodies", []):
		vel[r["bone"]] = [speed, Vector3.ZERO]
	ragdoll.fall(sk, vel, at, punch)
	sk.skeleton_updated.connect(func() -> void:
		for m in sk.get_children():
			if m is SkeletonModifier3D and m != ragdoll and m != (model as AglsMan).joints and m != (model as AglsMan).coat and m != (model as AglsMan).cloth_swing:
				(m as SkeletonModifier3D).set_deferred("active", false), CONNECT_ONE_SHOT)
	ShooterFx.sound("body_fall", global_position + Vector3.UP * 0.5, 0.0)
	died.emit()
	fell.emit(self)


func _lie(delta: float) -> void:
	var am := model as AglsMan
	if am.cloth_swing and ragdoll.started:
		am.cloth_swing.follow(ragdoll.hips(), delta)


func _drop_rifle(v: Vector3) -> void:
	if not _armed or not rifle.visible:
		return
	_armed = false
	var body := RigidBody3D.new()
	body.collision_layer = ZombieRagdoll.LAYER
	body.collision_mask = 1
	body.mass = 3.4
	body.angular_damp = 0.4
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(0.06, 0.20, 0.86)
	cs.shape = bx
	body.add_child(cs)
	get_tree().current_scene.add_child(body)
	body.global_transform = rifle.global_transform.orthonormalized()
	rifle.reparent(body, true)
	body.linear_velocity = v * 0.6 + Vector3.UP * 0.6
	body.angular_velocity = Vector3(rng.randf_range(-2, 2), rng.randf_range(-2, 2), rng.randf_range(-3, 3))

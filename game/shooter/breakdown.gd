class_name Breakdown
extends Node
## The breakdown: the pickup has stopped in the middle of the avenue, in front
## of Fasq. One of four mends it while the other three keep the dead off him.
## The moment it runs again four others rush them, take it and drive away with
## it, if they are let.
##   godot res://game/shooter/breakdown.tscn         (the player is the scavenger)
##   -- auto: the game plays him too   repair=<seconds>   seed=<n>   wave=<how many>

signal beat(what: String)          # start, mended, shut, rush, aboard, gone; lost, kept, killed

const TRUCK_AT := Vector3(2.0, 0.0, -21.6)
const TRUCK_YAW := -0.10
const HERO_AT := Vector3(5.6, 0.0, -17.4)
## In the pickup's own frame (nose +X, right +Z).
const MENDER := Vector3(2.52, 0.0, 0.08)
const BESIDE := Vector3(1.75, 0.0, 2.05)
const LOOKOUT := Vector3(-1.30, DrivenPickup.BED, 0.0)
const SERGEANT := Vector3(-4.3, 0.0, 1.5)
## Where the dead come from: along the avenue from both ends, out of the hotel,
## from between the trees.
const GATES := {"east": [Vector3(44, 0, -22), 6.0], "west": [Vector3(-42, 0, -20.5), 6.0], "hotel": [Vector3(1, 0, -1.5), 4.0], "trees": [Vector3(13, 0, -46), 5.0], "near": [Vector3(33, 0, -24), 3.0]}
const ORDER := ["near", "east", "east", "west", "hotel", "east", "west", "trees", "hotel", "west", "east", "trees"]
const AT_ONCE := 15                # on their feet at a time
## How they come: [this much of the repair, this much of the wave is out]. A few,
## a trickle, and then most of them together while he does the last third.
const TIDE := [[0.0, 0.0], [0.05, 0.18], [0.38, 0.42], [0.62, 0.93], [0.80, 1.0]]
const DEAD := ["herder", "guard", "merchant", "worker", "elder"]
## The four who are waiting for it, behind the green container on the south side.
const HIDDEN := {"chief": Vector3(-20.4, 0, -44.8), "gunner": Vector3(-21.2, 0, -43.2), "driver": Vector3(-17.7, 0, -45.3), "runner": Vector3(-16.4, 0, -43.9)}
const SEATS := {"gunner": [Vector3(-0.98, DrivenPickup.BED, -0.06), false], "runner": [Vector3(-1.72, DrivenPickup.BED, -0.42), true], "chief": [Vector3(-1.66, DrivenPickup.BED, 0.44), true]}
const AWAY := [Vector3(9.5, 0, -20.9), Vector3(17, 0, -21.6), Vector3(24, 0, -23.4), Vector3(32, 0, -24.9), Vector3(41, 0, -23.0), Vector3(58, 0, -21.0), Vector3(90, 0, -21.0), Vector3(140, 0, -21.0)]
const HANDS := [["agls_work/MM_Props_M4A1_attach_sight_from_table", 0.35, 3.70, 1.0], ["agls_work/MM_Props_M4A1_detach_sight_from_table", 0.35, 3.70, 1.0]]
const SHUT := ["agls_work/Traversal_Gate_LiftUp", 2.75, 2.0]      # its second half: his hands go up to the bonnet's edge and bring it down

var main: Node                     # shooter.gd
var truck: DrivenPickup
var crew := {}                     # name -> Fighter
var robbers := {}
var dead: Array[Zombie] = []
var phase := "wait"                # wait, wave, mended, rush, away, over
var t := 0.0
var progress := 0.0
var repair_time := 85.0
var wave_size := 28
var result := ""
var auto := false
var hands: BreakdownHands
var film := false
var _spawned := 0
var _next := 1.0
var _phase_t := 0.0
var _rng := RandomNumberGenerator.new()
var _spanner: Node3D
var _boarded := 0.0


## The pickup nearest to its place in the plan becomes the one that has broken
## down; called before the walkable ground is worked out.
static func place_truck(m: Node) -> DrivenPickup:
	var best: DrivenPickup = null
	for c: DrivenPickup in m.get_tree().get_nodes_in_group("vehicles"):
		if best == null or c.global_position.distance_to(TRUCK_AT) < best.global_position.distance_to(TRUCK_AT):
			best = c
	for c: DrivenPickup in m.get_tree().get_nodes_in_group("vehicles"):
		if c != best:                                 # it is the only one that will run
			c.remove_from_group("vehicles")
			c.get_parent().remove_child(c)
			c.queue_free()
	if best:
		var at: Vector3 = m._ground(TRUCK_AT)
		best.freeze = true
		best.global_transform = Transform3D(Basis(Vector3.UP, TRUCK_YAW), at + Vector3.UP * 0.02)
		best.force_update_transform()
	return best


static func available() -> bool:
	return Fighter.available("mechanic") and AglsVehicle.available() and ZombieModel.available() and AglsLibrary.has_set("agls_work")


func at(p: Vector3) -> Vector3:              # a place in the pickup's frame, on the ground
	var w := truck.global_transform * p
	return main._ground(w)


func _ready() -> void:
	var args: Dictionary = main._args()
	auto = args.has("auto") or args.has("film")
	film = args.has("film")
	repair_time = float(args.get("repair", str(repair_time)))
	wave_size = int(args.get("wave", str(wave_size)))
	_rng.seed = int(args.get("seed", "7")) * 7919 + 5
	truck.break_down()
	truck.add_to_group("vehicles")
	var other := main.district.find_child("Car2", true, false) as Node3D
	if other:                                          # a white one up the avenue, just like it: burnt out, or it is taken for theirs
		var wreck := ZeinaProps.car("pickup", "burnt", "wreck", 3)
		wreck.transform = other.transform
		other.get_parent().add_child(wreck)
		other.queue_free()
	_tools()
	var hero: ShooterHero = main.hero
	hero.collision_mask = 1 | 2 | 4
	hero.global_position = main._ground(HERO_AT) + Vector3.UP * 0.05
	hero.autopilot = hero.autopilot or auto
	main.cam.yaw = -PI * 0.5
	hero.rotation.y = -PI * 0.5
	hero._face_yaw = -PI * 0.5
	hero.died.connect(func() -> void: _over("killed"))
	for who: String in ["mechanic", "sergeant", "nomad"]:
		crew[who] = _person(who, "crew")
		if film:                                       # (the film needs them all to live till the four come)
			crew[who].tough = 0.12 if who == "mechanic" else 0.5
	_stand(crew["mechanic"], at(MENDER), truck.global_transform * Vector3(1.6, 0, MENDER.z))
	(crew["mechanic"] as Fighter).works = HANDS
	(crew["mechanic"] as Fighter).start_work(at(MENDER), truck.global_transform * Vector3(1.6, 0, MENDER.z))
	(crew["mechanic"] as Fighter)._settle = {}
	_give_spanner((crew["mechanic"] as Fighter).model)
	_stand(crew["sergeant"], at(SERGEANT), at(SERGEANT + Vector3(-4, 0, 0)))
	(crew["sergeant"] as Fighter).post = at(SERGEANT)
	var nomad: Fighter = crew["nomad"]
	nomad.seat = Transform3D(Basis.IDENTITY, LOOKOUT)
	nomad.global_position = truck.global_transform * LOOKOUT
	nomad.get_on()
	nomad._settle = {}
	for who: String in HIDDEN:
		var r := _person(who, "robbers")
		robbers[who] = r
		_stand(r, main._ground(HIDDEN[who]), at(Vector3.ZERO))
		r.tough = (0.06 if who == "runner" else 0.10) if film else 0.42
		_away(r, true)
	for i in wave_size:
		var z := Zombie.new()
		z.who = DEAD[i % DEAD.size()]
		z.seed_value = _rng.randi()
		z.hunts = true
		main.add_child(z)
		main.zombies.append(z)
		main.cam.exclude.append(z.get_rid())
		_away(z, true)
		dead.append(z)
	main.shud.mission = self
	if auto:
		hands = BreakdownHands.new()
		hands.name = "Hands"
		hands.game = self
		add_child(hands)
	_go("wave")
	beat.emit("start")


func _person(who: String, side: String) -> Fighter:
	var f := Fighter.new()
	f.name = who.capitalize()
	f.person = who
	f.side = side
	f.truck = truck
	f.position = Vector3(0, -30, 0)
	main.add_child(f)
	f.fell.connect(_fell)
	return f


func _stand(f: Fighter, p: Vector3, towards: Vector3) -> void:
	f.global_position = p + Vector3.UP * 0.04
	var d := towards - p
	f.rotation.y = atan2(-d.x, -d.z)
	f._face_yaw = f.rotation.y
	f.movement.target_yaw = f._face_yaw
	f.eyes.yaw = f._face_yaw
	f.eyes.want = p + d.normalized() * 10.0 + Vector3.UP * 1.4


## Out of the game until his time comes, or into it.
func _away(n: CharacterBody3D, out: bool) -> void:
	n.visible = not out
	n.process_mode = Node.PROCESS_MODE_DISABLED if out else Node.PROCESS_MODE_INHERIT
	if n is Zombie:
		if out:
			n.remove_from_group("zombies")
			n.global_position = Vector3(0, -40, 0)
		else:
			n.add_to_group("zombies")
	elif out:
		n.remove_from_group("people")
	else:
		n.add_to_group("people")


func _go(p: String) -> void:
	phase = p
	_phase_t = 0.0


## His toolbox beside him, a spanner in his hand.
func _tools() -> void:
	var box := MeshInstance3D.new()
	box.mesh = ZeinaProps.mesh("car_toolbox")
	main.add_child(box)
	box.global_position = at(Vector3(2.75, 0, 0.95))
	box.rotation.y = truck.rotation.y + 1.9


## Across the palm, out of it on the thumb's side.
func _give_spanner(m: BoyModel) -> void:
	var sk: Skeleton3D = m.skel
	var at := func(b: String) -> Vector3: return sk.get_bone_global_rest(sk.find_bone(b)).origin
	var hand := sk.get_bone_global_rest(sk.find_bone("RightHand"))
	var index: Vector3 = at.call("RightIndexProximal")
	var little: Vector3 = at.call("RightLittleProximal")
	var middle: Vector3 = at.call("RightMiddleProximal")
	var along := (index - little).normalized()
	var palm := along.cross((middle - hand.origin).normalized()).normalized()
	if palm.dot(at.call("RightThumbProximal") - middle) < 0.0:
		palm = -palm
	var mi := MeshInstance3D.new()
	mi.mesh = ZeinaProps.mesh("car_spanner")
	mi.transform = hand.affine_inverse() * Transform3D(Basis(along.cross(palm), along, palm), (index + little) * 0.5 + palm * 0.024 + along * 0.045)
	m.hand_r.add_child(mi)
	_spanner = mi


func alive_dead() -> int:
	var n := 0
	for z in dead:
		if is_instance_valid(z) and not z.dead and z.visible:
			n += 1
	return n


# --- as it goes ------------------------------------------------------------------------------

## Those far from the player's eye are posed less often.
func _spare() -> void:
	var eye: Vector3 = main.cam.global_position
	for who: Dictionary in [crew, robbers]:
		for f: Fighter in who.values():
			var d := f.global_position.distance_to(eye)
			f.every = 1 if d < 11.0 else 2 if d < 30.0 else 3
	for z in dead:
		if is_instance_valid(z) and z.visible and z.model:
			var d := z.global_position.distance_to(eye)
			z.model.every = 1 if d < 11.0 else 2 if d < 30.0 else 3


func _physics_process(delta: float) -> void:
	t += delta
	_phase_t += delta
	if not film and Engine.get_physics_frames() % 15 == 0:
		_spare()
	match phase:
		"wave":
			_wave(delta)
			var m: Fighter = crew["mechanic"]
			if m.state == "WORK" and not m.dead:
				var busy := true
				for z in dead:
					if z.visible and not z.dead and z.global_position.distance_to(m.global_position) < 1.7:
						busy = false                       # they are at him
				if busy:
					progress = minf(1.0, progress + delta / repair_time)
			if m.dead:
				_over("lost")
			elif progress >= 1.0:
				_mended()
		"mended":
			_shutting(delta)
			if _phase_t > (4.6 if film else 5.5):
				_rush()
		"rush":
			_boarding(delta)
		"away":
			var car := truck.global_position
			if car.distance_to(main.hero.global_position) > 75.0 and result == "":
				beat.emit("gone")
				_over("taken")
			if not _anyone(robbers):
				_over("kept")


func _anyone(side: Dictionary) -> bool:
	for n in side:
		if not (side[n] as Fighter).dead:
			return true
	return false


## One after the other out of the gates, as the tide has it.
func _wave(delta: float) -> void:
	_next -= delta
	var due := 0.0
	for i in TIDE.size() - 1:
		if progress >= float(TIDE[i][0]):
			due = remap(minf(progress, float(TIDE[i + 1][0])), float(TIDE[i][0]), float(TIDE[i + 1][0]), float(TIDE[i][1]), float(TIDE[i + 1][1]))
	if _next > 0.0 or _spawned >= mini(dead.size(), ceili(due * dead.size())) or alive_dead() >= AT_ONCE:
		return
	_next = _rng.randf_range(0.15, 0.45)
	var g: Array = GATES[ORDER[_spawned % ORDER.size()]]
	var z := dead[_spawned]
	_spawned += 1
	var p: Vector3 = g[0] + Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * float(g[1]) * 0.6
	p = NavigationServer3D.map_get_closest_point(main.get_world_3d().navigation_map, main._ground(p))
	z.global_position = p + Vector3.UP * 0.05
	var d := truck.global_position - p
	z._yaw = atan2(-d.x, -d.z)
	z.control_yaw = z._yaw
	z.rotation.y = z._yaw
	z.pace = AglsZombieCore.Gait.SPRINT if _rng.randf() < 0.62 else AglsZombieCore.Gait.RUN
	z.target = main.hero
	_away(z, false)


func _mended() -> void:
	_go("mended")
	truck.mend()
	beat.emit("mended")
	var m: Fighter = crew["mechanic"]
	m.works = []
	_spanner.visible = false
	if m.model.anim.has_animation(SHUT[0]):
		if m.model is AglsMan:
			(m.model as AglsMan).next_blend = 0.35
		m.play(SHUT[0], SHUT[2], "", SHUT[1])
	main.shud.announce("IT RUNS", Color(1.0, 0.9, 0.7), 2.5)


## He lets the bonnet down (it goes with his hands), and the one on the bed gets off.
func _shutting(delta: float) -> void:
	var m: Fighter = crew["mechanic"]
	if truck.hood > 0.0:
		var want := truck.hood
		if _phase_t > 0.55:
			var sk: Skeleton3D = m.model.skel
			var hand := truck.global_transform.affine_inverse() * (sk.global_transform * ((sk.get_bone_global_pose(sk.find_bone("RightHand")).origin + sk.get_bone_global_pose(sk.find_bone("LeftHand")).origin) * 0.5))
			want = minf(truck.hood, rad_to_deg(atan2(hand.y - ZeinaProps.HOOD.y, hand.x - ZeinaProps.HOOD.x)) / DrivenPickup.HOOD_OPEN)
		if _phase_t > 1.55 or m.dead or m.state != "WORK":
			want = 0.0
		truck.set_hood(move_toward(truck.hood, want, delta * 1.9))
		if truck.hood <= 0.0:
			ShooterFx.sound("door_shut", truck.global_transform * Vector3(2.0, 1.0, 0), 4.0)
	if _phase_t > 2.0 and m.state == "WORK":
		m._clip = ""
		m.stop_work()
		m.post = at(BESIDE)                          # round to its side, out of its way
		beat.emit("shut")
	var n: Fighter = crew["nomad"]
	if _phase_t > 2.8 and n.state == "RIDE" and not n.dead:
		n.get_off(1.0)
		n.post = at(Vector3(-0.6, 0, 3.2))


func _rush() -> void:
	_go("rush")
	beat.emit("rush")
	for who in robbers:
		var r: Fighter = robbers[who]
		_away(r, false)
		r.hostile = true
		if SEATS.has(who):
			r.seat = Transform3D(Basis.IDENTITY, SEATS[who][0])
			r.seat_low = SEATS[who][1]
		r.job = Fighter.Job.WHEEL if who == "driver" else Fighter.Job.BED
	var ru: Fighter = robbers["runner"]
	(crew["mechanic"] as Fighter).spared = true
	if film:
		(crew["mechanic"] as Fighter).tough = 0.0
		(crew["sergeant"] as Fighter).tough = 1.5
		(crew["nomad"] as Fighter).tough = 1.5
	ru.hostile = false                                  # he only runs
	ru.job = Fighter.Job.GO
	ru.goal = (crew["mechanic"] as Fighter).global_position
	for who in crew:
		(crew[who] as Fighter).hostile = true
	main.shud.announce("THEY WANT THE PICKUP", Color(1.0, 0.55, 0.4), 3.0)


func _boarding(delta: float) -> void:
	# the quick one goes for the mechanic first
	var ru: Fighter = robbers["runner"]
	var me: Fighter = crew["mechanic"]
	if not ru.dead and ru.job in [Fighter.Job.GO, Fighter.Job.HOLD]:
		if me.dead or me.felled or _phase_t > 16.0:
			ru.hostile = true
			if ru._clip == "":
				ru.job = Fighter.Job.BED
		else:
			ru.goal = me.global_position
			ru.job = Fighter.Job.GO
			if ru._clip == "" and ru.global_position.distance_to(me.global_position) < Fighter.BUTT:
				ru.foe = me
				ru._strike(me)
	# if the one who drives is down another takes the wheel
	var at_wheel: Fighter = null
	for who in robbers:
		var r: Fighter = robbers[who]
		if not r.dead and r.job == Fighter.Job.WHEEL:
			at_wheel = r
	if at_wheel == null:
		for who in robbers:
			var r: Fighter = robbers[who]
			if not r.dead and at_wheel == null:
				if r.state == "RIDE":
					r.get_off(-1.0)
				r.job = Fighter.Job.WHEEL
				at_wheel = r
	if at_wheel == null:
		_over("kept")
		return
	if at_wheel.state == "DRIVE" and at_wheel.vehicle.phase == "seat":
		_boarded += delta
		var missing := 0
		for who in robbers:
			var r: Fighter = robbers[who]
			if not r.dead and r != at_wheel and r.state != "RIDE":
				missing += 1
		if missing == 0 or _boarded > 6.0:
			beat.emit("aboard")
			_go("away")
			var way := PackedVector3Array()
			for p: Vector3 in AWAY:
				way.append(main._ground(p))
			at_wheel.drive_to = way


func _fell(f: Fighter) -> void:
	if f.side == "crew" and result == "":
		main.shud.announce(String(Fighter.NAMES.get(f.person, "One of you")).to_upper() + " IS DOWN", Color(1.0, 0.6, 0.45), 2.2)


func _over(how: String) -> void:
	if result != "":
		return
	result = how
	beat.emit(how)
	_go("over")
	match how:
		"taken":
			main.shud.announce("THEY HAVE THE PICKUP", Color(1.0, 0.6, 0.45), 6.0)
		"kept":
			main.shud.announce("THE PICKUP IS YOURS", Color(1.0, 0.9, 0.7), 6.0)
		"lost":
			main.shud.announce("NOBODY LEFT TO MEND IT", Color(1.0, 0.5, 0.4), 6.0)
	print("[breakdown] ", how, " after ", snappedf(t, 0.1), " s, ", main.hero.kills, " by the scavenger, repair ", snappedf(progress, 0.01))


func _unhandled_input(e: InputEvent) -> void:
	if result != "" and e is InputEventKey and (e as InputEventKey).pressed and (e as InputEventKey).keycode == KEY_ENTER:
		get_tree().reload_current_scene()

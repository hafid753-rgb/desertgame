class_name DrivenPickup
extends RigidBody3D
## A pickup he can get into and drive: our own model (ZeinaProps.car) with
## AGLS's vehicle under it. From its assets (tools/agls/study, class_defaults,
## ue4tags): BP_DynamicVehicleBase's engine, gearbox and mass, Pickup_TorqueCurve,
## BP_Pickup_WheelsFront / _Rear, the damping in the air (SetDamping), the two
## low gears unless Shift is held (SetMaxGear), the engine and wheel cues, and
## the places beside the door and in the seat. Its Chaos wheels sweep their own
## shape; here every wheel feels the ground with a fan of rays round its rim.
## The nose is +X, his door is on the left (-Z).

# ChaosWheeledVehicleMovement: EngineSetup, TransmissionSetup (what the asset
# leaves alone is Unreal's default: idle, final ratio, shift points, efficiency)
const MAX_TORQUE := 500.0
const IDLE_RPM := 1200.0
const MAX_RPM := 5000.0
const TORQUE := [[0.0, 0.28], [800.0, 0.30], [2000.0, 0.40], [4000.0, 0.70], [5000.0, 0.0]]
const GEARS := [6.5, 5.0, 3.0, 2.0, 1.6, 1.25, 1.0, 1.0]
const REVERSE := [4.0, 4.0, 2.0]
const FINAL := 3.08
const EFFICIENCY := 0.9
const SHIFT_UP := 4500.0
const SHIFT_DOWN := 2000.0
const GEAR_TIME := 0.08
const DRAG := 0.3
const DOWNFORCE := 0.2
const AIR_DAMP := 10.0
# the wheels: SuspensionMaxRaise / Drop, damping ratio, Rollbar, brakes (N m),
# steering angle and input rates
const RAISE := 0.12
const DROP := 0.12
const DAMPING := 0.5
const ROLLBAR := 0.2
const BRAKE := 2000.0
const HANDBRAKE := 4000.0
const STEER := 50.0
const STEER_RISE := 2.5
const STEER_FALL := 5.0
## Ours: how hard a tyre holds (AGLS multiplies its friction by 4 on every
## surface: the truck stuck to loose sand), and what sand takes from the wheels.
const GRIP_ROAD := 1.05
const GRIP_SAND := 0.72
const ROLL_ROAD := 0.014
const ROLL_SAND := 0.055

const RADIUS := 0.39
const AXLES := [1.42, -1.42]
const TRACK := 0.765
const FAN := [-0.32, -0.17, 0.0, 0.17, 0.32]
## Beside the door and in the seat (his root, in the truck's frame): AGLS's
## EnteringCarStartPosition and CharacterPosition measured from its door's
## hinge, moved to ours; the seat 10 cm lower, for our roof.
const DOOR_AT := Vector3(-0.085, 0.0, -1.553)
const SEAT := Vector3(0.17, 0.355, -0.36)
const DOOR_OPEN := 50.0
const HINGE := Vector3(0.985, 0.78, -0.80)
const WHEEL_AT := Vector3(0.62, 1.10, -0.36)
## The bonnet: hinged at its back edge (ZeinaProps.HOOD), held up by a rod.
const HOOD_OPEN := 54.0
const PROP_FOOT := Vector3(2.135, 0.965, 0.60)
const PROP_HEAD := Vector3(0.60, -0.045, 0.585)         # on the bonnet, from its hinge
## Its bed: the floor, and places to stand or crouch on it.
const BED := 0.752

var paint := "white"
var look_state := "dusty"
var seed_ := 3
var driver: Node3D = null
var throttle := 0.0           # -1 .. 1 (his W and S)
var steer_in := 0.0           # -1 left .. 1 right
var hand := false
var fast := false             # Shift: all the gears
var engine_on := false
var rpm := 0.0
var gear := 1                 # 1.. forward, -1.. reverse
var steer := 0.0              # the front wheels' angle now, rad (+ left)
var lights := false
var broken := false           # it does not run until somebody has mended it
var hood := 0.0               # how far the bonnet is open
var ground_at := Callable()   # (Vector3) -> float: 0 road .. 1 loose sand
var grounded := 0

var _model: Node3D
var _door: Node3D
var _rim: Node3D
var _hood: Node3D
var _lid: CollisionShape3D         # the raised bonnet, for the player's camera alone
const CAMERA_ONLY := 16
var _prop: MeshInstance3D
var _steam: CPUParticles3D
var _rim_rest := Basis.IDENTITY
var _hubs: Array[Node3D] = []
var _press := [0.0, 0.0, 0.0, 0.0]
var _had := [false, false, false, false]
var _spin := [0.0, 0.0, 0.0, 0.0]
var _slip := 0.0
var _steer_s := 0.0
var _shift_t := 0.0
var _still := 0.0
var _snd := {}
var _rpm_param := 0.0
var _lamps: Array[Light3D] = []
var _dust: Array[CPUParticles3D] = []
var _hit := {}
signal ran_over(who: Node3D)


func _ready() -> void:
	mass = 1800.0
	collision_layer = 1
	collision_mask = 1
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(-0.10, 0.52, 0)
	can_sleep = false
	continuous_cd = true
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	angular_damp = 0.4
	var pm := PhysicsMaterial.new()
	pm.friction = 0.35
	pm.bounce = 0.05
	physics_material_override = pm
	# (outside as one block; the bed is hollow, a man can stand in it)
	for b in [[Vector3(4.46, 0.25, 1.66), Vector3(0, 0.625, 0)], [Vector3(2.76, 0.27, 1.66), Vector3(0.85, 0.885, 0)], [Vector3(1.70, 0.27, 0.07), Vector3(-1.38, 0.885, 0.795)],
			[Vector3(1.70, 0.27, 0.07), Vector3(-1.38, 0.885, -0.795)], [Vector3(0.07, 0.27, 1.52), Vector3(-2.195, 0.885, 0)], [Vector3(1.55, 0.72, 1.36), Vector3(0.33, 1.34, 0)]]:
		var cs := CollisionShape3D.new()
		var bx := BoxShape3D.new()
		bx.size = b[0]
		cs.shape = bx
		cs.position = b[1]
		add_child(cs)
	_model = ZeinaProps.car("pickup", paint, look_state, seed_)
	add_child(_model)
	# somebody has wiped its windows
	for n: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		for i in n.mesh.get_surface_count():
			var m := n.get_surface_override_material(i)
			if m is ShaderMaterial and n.mesh.surface_get_material(i) == ZeinaProps.material("carglass"):
				(m as ShaderMaterial).set_shader_parameter("dust", 0.16)
	_door = _model.find_child("car_pickup_door_l", true, false)
	_hood = _model.find_child("car_pickup_hood", true, false)
	_rim = _model.find_child("car_pickup_steering", true, false)
	_rim_rest = _rim.basis
	for n in ["WheelFL", "WheelFR", "WheelRL", "WheelRR"]:
		_hubs.append(_model.find_child(n, true, false))
	for s in [-1.0, 1.0]:
		var l := SpotLight3D.new()
		l.light_color = Color(1.0, 0.9, 0.72)
		l.light_energy = 9.0
		l.spot_range = 38.0
		l.spot_angle = 30.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		l.position = Vector3(2.28, 0.78, 0.60 * s)
		l.rotation = Vector3(-0.06, -PI / 2, 0)
		_lamps.append(l)
	for i in [2, 3]:
		_dust.append(_dust_from(i))
	_make_sounds()
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	set_physics_process(true)


# --- getting in and out ----------------------------------------------------------------

func start_place() -> Transform3D:        # beside the door, facing the seat
	return global_transform * Transform3D(Basis(Vector3.UP, PI), DOOR_AT)      # (-Z is his front)


func seat_place() -> Transform3D:         # his root in the seat, facing the nose
	return global_transform * Transform3D(Basis(Vector3.UP, -PI / 2), SEAT)


## His door is on the left and hinged at its front edge: outwards is -Y.
func set_door(open: float) -> void:
	_door.rotation.y = -deg_to_rad(DOOR_OPEN) * open


func set_hood(open: float) -> void:
	hood = clampf(open, 0.0, 1.0)
	_hood.rotation.z = deg_to_rad(HOOD_OPEN) * hood
	if _lid == null and hood > 0.0:
		var lid := StaticBody3D.new()
		lid.collision_layer = CAMERA_ONLY
		lid.collision_mask = 0
		_lid = CollisionShape3D.new()
		_lid.shape = BoxShape3D.new()
		(_lid.shape as BoxShape3D).size = Vector3(0.97, 0.06, 1.46)
		_lid.position = Vector3(0.485, 0.0, 0.0)
		lid.add_child(_lid)
		_hood.add_child(lid)
	if _lid:
		_lid.disabled = hood < 0.2
	if _prop == null and hood > 0.0:
		_prop = MeshInstance3D.new()
		_prop.mesh = ZeinaProps.mesh("car_hoodprop")
		_hood.get_parent().add_child(_prop)
	if _prop:
		_prop.visible = hood > 0.97
		var head: Vector3 = _hood.transform * PROP_HEAD
		var y := (head - PROP_FOOT)
		var x := y.cross(Vector3.BACK).normalized()
		_prop.transform = Transform3D(Basis(x, y / 0.78, x.cross(y).normalized()), PROP_FOOT)


## It stands with its bonnet up and steams.
func break_down() -> void:
	broken = true
	engine_on = false
	set_hood(1.0)
	if _steam == null:
		_steam = _steam_from()
	_steam.emitting = true


## Mended: the engine turns over and idles, whoever sits in it.
func mend() -> void:
	broken = false
	if _steam:
		_steam.emitting = false
	start_engine(true)


func speed_kmh() -> float:
	return linear_velocity.length() * 3.6


func board(who: Node3D) -> void:
	driver = who
	freeze = false
	start_engine(true)


func leave() -> void:
	driver = null
	throttle = 0.0
	steer_in = 0.0
	hand = true
	start_engine(false)


func start_engine(on: bool) -> void:
	if on == engine_on:
		return
	engine_on = on
	ShooterFx.sound("key", global_position + Vector3.UP, 2.0)
	if on:
		get_tree().create_timer(0.15).timeout.connect(func() -> void: ShooterFx.sound("engine_start", global_position + Vector3.UP, 2.0, 7.0))


## Points on the steering wheel's rim for his hands: at rest a little above the
## spokes, turning with it. World space.
func rim_point(side: float) -> Transform3D:
	var t := _rim.global_transform
	return Transform3D(t.basis.orthonormalized(), t * rim_offset(side * deg_to_rad(62.0)))


## The rim in the steering wheel's own frame (cars.py, wheelring: radius 19.5 cm,
## leaning 0.42 rad away from him).
const RIM := 0.195
const LEAN := 0.42
func rim_offset(a: float) -> Vector3:
	return Vector3(sin(LEAN), cos(LEAN), 0) * cos(a) * RIM + Vector3(0, 0, 1) * sin(a) * RIM


func rim_axis() -> Vector3:              # points down the column, away from him
	return Vector3(cos(LEAN), -sin(LEAN), 0)


## How far the wheel is turned (rad, + right as he sees it).
func rim_turn() -> float:
	return _steer_s * deg_to_rad(110.0)


# --- driving -----------------------------------------------------------------------------

static func torque_at(r: float) -> float:
	for i in range(1, TORQUE.size()):
		if r <= float(TORQUE[i][0]):
			var a: Array = TORQUE[i - 1]
			var b: Array = TORQUE[i]
			var x := (r - float(a[0])) / (float(b[0]) - float(a[0]))
			if i == TORQUE.size() - 1:
				x = x * x * (3.0 - 2.0 * x)         # its last key is a cubic one
			return lerpf(a[1], b[1], x)
	return 0.0


func _physics_process(dt: float) -> void:
	if driver == null and freeze:
		if engine_on or _loud > 0.01:                    # left running
			rpm = lerpf(rpm, IDLE_RPM if engine_on else 0.0, 1.0 - exp(-6.0 * dt))
			_sounds(dt)
		return
	if driver == null:
		throttle = 0.0
	var up := global_basis.y
	var nose := global_basis.x
	var v := linear_velocity
	var along := v.dot(nose)
	_shift_gears(along, dt)
	# steering: Unreal's input rates and its default curve over speed; and no
	# further than the tyres can use at this speed (ours)
	_steer_s = move_toward(_steer_s, steer_in, dt * (STEER_RISE if absf(steer_in) > absf(_steer_s) else STEER_FALL))
	var kmh := absf(along) * 3.6
	var most := deg_to_rad(STEER) * remap(clampf(kmh, 0.0, 120.0), 0.0, 120.0, 1.0, 0.7)
	most = minf(most, 1.35 * atan2((float(AXLES[0]) - float(AXLES[1])) * GRIP_ROAD * 9.8, maxf(along * along, 1.0)))
	steer = -_steer_s * most
	# pedals: forward speeds it up or stops it rolling back, back is the brake,
	# then reverse
	var drive := 0.0
	var brake := 0.0
	if throttle > 0.0:
		if along < -0.8:
			brake = throttle
		else:
			drive = throttle
	elif throttle < 0.0:
		if along > 0.8:
			brake = -throttle
		else:
			drive = throttle
	var ratio := _ratio()
	var force := 0.0
	if engine_on and _shift_t <= 0.0 and drive != 0.0:
		force = signf(drive) * MAX_TORQUE * torque_at(rpm) * absf(drive) * absf(ratio) * FINAL * EFFICIENCY / RADIUS * 0.25
	var k := mass * 9.81 * 0.25 / DROP
	var c := 2.0 * DAMPING * sqrt(k * mass * 0.25)
	var space := get_world_3d().direct_space_state
	var ext := [0.0, 0.0, 0.0, 0.0]
	var hits := [null, null, null, null]
	grounded = 0
	for i in 4:
		var axle := 0 if i < 2 else 1
		var side := -1.0 if i % 2 == 0 else 1.0
		var hub_top := global_transform * Vector3(AXLES[axle], RADIUS + RAISE, TRACK * side)
		var f := nose.rotated(up, steer) if axle == 0 else nose
		var best := RAISE + DROP
		for dx: float in FAN:
			var o := hub_top + f * dx + up * 0.30
			var rim := sqrt(RADIUS * RADIUS - dx * dx)
			var q := PhysicsRayQueryParameters3D.create(o, o - up * (0.30 + RAISE + DROP + rim), 1)
			q.exclude = [get_rid()]
			var h := space.intersect_ray(q)
			if h.is_empty() or (h["normal"] as Vector3).dot(up) < 0.35:
				continue
			var e := (o - (h["position"] as Vector3)).dot(up) - 0.30 - rim
			if e < best:
				best = maxf(e, -0.04)
				hits[i] = h
		ext[i] = best
	_slip = 0.0
	for i in 4:
		var axle := 0 if i < 2 else 1
		var side := -1.0 if i % 2 == 0 else 1.0
		var press := RAISE + DROP - float(ext[i])
		var hub := global_transform * Vector3(AXLES[axle], RADIUS + RAISE - float(ext[i]), TRACK * side)
		var f := nose.rotated(up, steer) if axle == 0 else nose
		var h = hits[i]
		if h == null:
			_press[i] = 0.0
			_had[i] = false
			_spin[i] = lerpf(_spin[i], (force * 4.0 / 60.0 + along / RADIUS) if drive != 0.0 else float(_spin[i]) * 0.98, dt * 3.0)
			_place_wheel(i, ext[i], dt)
			continue
		grounded += 1
		var rate := (press - float(_press[i])) / dt if _had[i] else 0.0
		_press[i] = press
		_had[i] = true
		var other: float = RAISE + DROP - float(ext[i ^ 1])
		var load := k * press + c * clampf(rate, -4.0, 4.0) + k * ROLLBAR * (press - other)
		if press > 0.215:
			load += k * 7.0 * (press - 0.215)         # the bump stop
		load = clampf(load, 0.0, mass * 9.81 * 2.2)
		var n: Vector3 = h["normal"]
		var arm := hub - global_position
		apply_force(up * load, arm)
		# the tyre
		var ff := (f - n * f.dot(n)).normalized()
		var fs := ff.cross(n)
		var foot := hub - up * RADIUS
		var vc := v + angular_velocity.cross(foot - global_transform * center_of_mass)
		var vf := vc.dot(ff)
		var vs := vc.dot(fs)
		var sand: float = float(ground_at.call(foot)) if ground_at.is_valid() else 0.0
		var most_f := lerpf(GRIP_ROAD, GRIP_SAND, sand) * load
		var share := mass * 0.25 / dt
		var lock := hand and axle == 1
		var want_s := -vs * share * 0.30
		var want_f := force
		var stop := BRAKE * brake / RADIUS + (HANDBRAKE / RADIUS if lock else 0.0) + lerpf(ROLL_ROAD, ROLL_SAND, sand) * load
		if driver == null:
			stop = BRAKE / RADIUS
		elif drive == 0.0:
			stop += 0.05 * MAX_TORQUE * absf(ratio) * FINAL / RADIUS * 0.25 * clampf(rpm / MAX_RPM, 0.0, 1.0)      # EngineBrakeEffect
		want_f += clampf(-vf * share * 0.5, -stop, stop)
		var got := Vector2(want_f, want_s)
		var slide := vc.slide(n).length()
		if lock and slide > 1.0:
			got = Vector2(-vf, -vs).normalized() * most_f * 0.8       # locked: it only drags
			got.y *= 0.55
		elif got.length() > most_f:
			if drive != 0.0 and absf(want_f) > most_f:
				_slip = maxf(_slip, 0.6)                 # the wheel spins
			got = got.normalized() * most_f
		_slip = maxf(_slip, clampf((slide - 0.9) / 2.5 if lock else (absf(vs) - 0.9) / 2.5, 0.0, 1.5))
		# (applied a little above the ground: it leans in a bend, it does not fall over)
		apply_force(ff * got.x + fs * got.y, arm - up * (RADIUS * 0.45))
		_spin[i] = 0.0 if lock else vf / RADIUS + (signf(drive) * _slip * 6.0 if drive != 0.0 and absf(want_f) > most_f else 0.0)
		_place_wheel(i, ext[i], dt)
	# the air
	var v2 := v.length_squared()
	if v2 > 0.5:
		apply_central_force(-v.normalized() * 0.5 * 1.22 * DRAG * 2.4 * v2 - up * 0.5 * 1.22 * DOWNFORCE * 2.4 * v2)
	angular_damp = 0.4 if grounded > 0 else AIR_DAMP * 0.25
	_rim.basis = _rim_rest * Basis(rim_axis(), rim_turn())
	_sounds(dt)
	_run_over()
	# parked: stands on its brakes, then costs nothing
	if driver == null and v.length() < 0.08 and angular_velocity.length() < 0.05 and grounded == 4:
		_still += dt
		if _still > 0.6:
			freeze = true
			if not engine_on:
				_quiet()
	else:
		_still = 0.0


func _ratio() -> float:
	if gear < 0:
		return -float(REVERSE[clampi(-gear - 1, 0, REVERSE.size() - 1)])
	return float(GEARS[clampi(gear - 1, 0, GEARS.size() - 1)])


func _shift_gears(along: float, dt: float) -> void:
	_shift_t = maxf(0.0, _shift_t - dt)
	var turning := absf(along) / RADIUS * 60.0 / TAU
	var was := gear
	if throttle < 0.0 and along < 0.8 and gear > 0:
		gear = -1
	elif throttle > 0.0 and along > -0.8 and gear < 0:
		gear = 1
	rpm = lerpf(rpm, clampf(maxf(turning * absf(_ratio()) * FINAL, IDLE_RPM if engine_on else 0.0), 0.0, MAX_RPM), 1.0 - exp(-14.0 * dt))
	if _shift_t <= 0.0 and gear == was:
		var top := GEARS.size() if fast else 2           # SetMaxGear: the two low ones without Shift
		if gear > 0:
			if rpm > SHIFT_UP and gear < top:
				gear += 1
			elif (rpm < SHIFT_DOWN and gear > 1) or gear > top:
				gear -= 1
		elif rpm > SHIFT_UP and gear > -REVERSE.size():
			gear -= 1
		elif rpm < SHIFT_DOWN and gear < -1:
			gear += 1
	if gear != was:
		_shift_t = GEAR_TIME


func _place_wheel(i: int, e: float, dt: float) -> void:
	var hub := _hubs[i]
	hub.position.y = RADIUS + RAISE - e
	var roll := float(hub.get_meta("roll", 0.0)) - float(_spin[i]) * dt
	hub.set_meta("roll", fposmod(roll, TAU))
	hub.basis = Basis(Vector3.UP, steer if i < 2 else 0.0) * Basis(Vector3.BACK, roll)


# --- what it hits --------------------------------------------------------------------------

func _run_over() -> void:
	var v := linear_velocity
	if v.length() < 2.5:
		return
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(4.7, 1.1, 1.85)
	q.shape = b
	q.transform = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.12 * signf(v.dot(global_basis.x)), 0.85, 0))
	q.collision_mask = 2 | 4
	for h in get_world_3d().direct_space_state.intersect_shape(q, 6):
		var who = h["collider"]
		if who == null or not who.has_method("take_hit") or bool(who.get("dead")) or who == driver:
			continue
		if Engine.get_physics_frames() - int(_hit.get(who, -9999)) < 36:
			continue
		_hit[who] = Engine.get_physics_frames()
		var at: Vector3 = (who as Node3D).global_position + Vector3.UP
		if who is ShooterHero:
			(who as ShooterHero).run_over(v, self)
		elif who is Zombie:
			(who as Zombie).run_over(v, at, 200.0 if v.length() > 6.0 else 45.0)
		else:
			who.call("take_hit", 200.0 if v.length() > 6.0 else 45.0, global_position, at, v.normalized(), false)
		ShooterFx.sound("body_fall", at, 2.0)
		ran_over.emit(who)
		linear_velocity *= 0.94


# --- sound and dust --------------------------------------------------------------------------

## Engine_Loop_Cue: three layers cross-faded over "RPM" (the speed in cm/s x 0.9,
## AGLS UpdateSoundEffects): [fade in from, to, fade out from, to, volume, pitch
## between RPM a and b].
const LAYERS := {
	"engine_a": [0.0, 0.0, 150.0, 250.0, 0.4, 0.0, 200.0, 0.65, 1.1],
	"engine_b": [0.5, 200.0, 2500.0, 3000.0, 0.5, 20.0, 3000.0, 0.75, 1.35],
	"engine_c": [750.0, 2000.0, 2500.0, 7000.0, 0.65, 700.0, 2800.0, 0.85, 1.4],
}
var _loud := 0.0


func _make_sounds() -> void:
	for n in ["engine_a", "engine_b", "engine_c", "wheels"]:
		var path: String = ShooterFx.SOUNDS + n + ".wav"
		if not ResourceLoader.exists(path):
			continue
		var w := (load(path) as AudioStreamWAV).duplicate() as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
		var p := AudioStreamPlayer3D.new()
		p.stream = w
		p.unit_size = 9.0
		p.max_distance = 46.0
		p.volume_db = -80.0
		p.position = Vector3(1.4, 0.8, 0) if n != "wheels" else Vector3(-1.2, 0.2, 0)
		add_child(p)
		_snd[n] = p


func _sounds(dt: float) -> void:
	_loud = lerpf(_loud, 1.0 if engine_on else 0.0, clampf(dt * (6.0 if engine_on else 12.0), 0.0, 1.0))
	# (its own cue takes the speed alone; the revs under load are added, so that a
	# start and a gear change can be heard)
	var want := linear_velocity.length() * 100.0 * 0.9 + (absf(throttle) * 420.0 if engine_on else 0.0)
	_rpm_param = lerpf(_rpm_param, want, 1.0 - exp(-5.0 * dt))
	for n in LAYERS:
		if not _snd.has(n):
			continue
		var l: Array = LAYERS[n]
		var p: AudioStreamPlayer3D = _snd[n]
		var a := 1.0 if l[1] <= l[0] else clampf(inverse_lerp(l[0], l[1], _rpm_param), 0.0, 1.0)
		a *= 1.0 - clampf(inverse_lerp(l[2], l[3], _rpm_param), 0.0, 1.0)
		_play(p, a * float(l[4]) * _loud, remap(clampf(_rpm_param, l[5], l[6]), l[5], l[6], l[7], l[8]))
	if _snd.has("wheels"):
		var roll := remap(clampf(speed_kmh(), 0.0, 45.0), 0.0, 45.0, 0.0, 1.2) + clampf(_slip, 0.0, 1.0) * 0.5
		_play(_snd["wheels"], minf(roll, 1.4) * 0.5 if grounded > 0 else 0.0, lerpf(0.9, 1.5, clampf(inverse_lerp(15.0, 65.0, speed_kmh()), 0.0, 1.0)))
	for i in _dust.size():
		var sand: float = float(ground_at.call(global_transform * Vector3(-1.42, 0, 0))) if ground_at.is_valid() else 0.3
		var on := grounded > 0 and speed_kmh() > 9.0 and sand > 0.15
		_dust[i].emitting = on
		if on:
			_dust[i].speed_scale = clampf(speed_kmh() / 30.0, 0.7, 1.6)
			_dust[i].color = Color(0.80, 0.66, 0.50, clampf(sand * 0.42 * speed_kmh() / 40.0 + _slip * 0.22, 0.04, 0.40))


func _play(p: AudioStreamPlayer3D, vol: float, pitch: float) -> void:
	if vol < 0.004:
		if p.playing:
			p.stop()
		return
	if not p.playing:
		p.play(randf() * 3.0)
	p.volume_db = linear_to_db(vol)
	p.pitch_scale = pitch


func _quiet() -> void:
	for n in _snd:
		(_snd[n] as AudioStreamPlayer3D).stop()
	for d in _dust:
		d.emitting = false


func _dust_from(i: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 44
	p.lifetime = 2.2
	p.local_coords = false
	p.emitting = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.18
	p.direction = Vector3(-1, 0.55, 0)
	p.spread = 32.0
	p.initial_velocity_min = 0.8
	p.initial_velocity_max = 2.4
	p.gravity = Vector3(0.5, 0.25, 0.4)
	p.damping_min = 0.6
	p.damping_max = 1.4
	p.scale_amount_min = 2.4
	p.scale_amount_max = 5.0
	p.angle_max = 360.0
	p.angular_velocity_min = -25.0
	p.angular_velocity_max = 25.0
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.25))
	cv.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = cv
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.10, Color(1, 1, 1, 0.8))
	g.add_point(0.45, Color(1, 1, 1, 0.38))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	var m := QuadMesh.new()
	m.size = Vector2(0.5, 0.5)
	m.material = ShooterFx.dust_material()
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = Vector3(AXLES[1] - 0.25, 0.12, TRACK * (-1.0 if i % 2 == 0 else 1.0))
	return p


## Steam from under the bonnet, thin and white.
func _steam_from() -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 34
	p.lifetime = 2.6
	p.preprocess = 2.0
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(0.10, 0.02, 0.16)
	p.direction = Vector3(0.1, 1, 0)
	p.spread = 14.0
	p.initial_velocity_min = 0.35
	p.initial_velocity_max = 0.75
	p.gravity = Vector3(0.28, 0.16, 0.10)
	p.damping_min = 0.1
	p.damping_max = 0.3
	p.scale_amount_min = 0.55
	p.scale_amount_max = 1.25
	p.angle_max = 360.0
	p.angular_velocity_min = -30.0
	p.angular_velocity_max = 30.0
	var cv := Curve.new()
	cv.add_point(Vector2(0, 0.18))
	cv.add_point(Vector2(1, 1.0))
	p.scale_amount_curve = cv
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 0.0))
	g.add_point(0.12, Color(1, 1, 1, 0.42))
	g.add_point(0.5, Color(1, 1, 1, 0.20))
	g.set_color(g.get_point_count() - 1, Color(1, 1, 1, 0.0))
	p.color_ramp = g
	p.color = Color(0.93, 0.92, 0.90, 0.55)
	var m := QuadMesh.new()
	m.size = Vector2(0.55, 0.55)
	m.material = ShooterFx.dust_material()
	p.mesh = m
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.position = Vector3(1.95, 0.98, 0.12)
	return p


func toggle_lights() -> void:
	lights = not lights
	for l in _lamps:
		l.visible = lights
	ShooterFx.sound("aim_in", global_position + Vector3.UP, 0.0)

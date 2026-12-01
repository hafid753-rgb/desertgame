extends Node
## An unscripted fight in the real journey: the boy (the real Player with the
## real controls, combat rules and body layers) against a jinn spawned by the
## JinnDirector with its own AI. A small bot presses the same inputs a player
## would (GameInput): lock on, circle (strafe) at the edge of reach, step in
## for combos and charged heavies, dodge telegraphs, block. Nothing else is
## driven; the game's own camera rig films it.
##   godot --path . --write-movie out.png --fixed-fps 30 --resolution 1280x720 res://tools/journey_fight.tscn

var j: Node3D
var p: Player
var jinn: Jinn
var t := 0.0
var release_queue: Array = []
var next_tap := 0.0
var taps := 0
var dodge_cd := 0.0
var heavy_until := -1.0
var circle_until := 0.0
var circle_dir := 1.0
var dead_at := -1.0
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.seed = 7
	Settings.quality = 2
	JourneySave.path = "user://journey_fight.json"
	JourneySave.clear()
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	for i in 10:
		await get_tree().process_frame
	j.director.enabled = false
	j.day_night.paused = true
	j.day_night.time = 0.68        # late afternoon light
	p = j.player
	if j.get("hud"):
		j.hud.visible = false
	# open sand, a little way from the start
	var c := p.global_position + Vector3(6, 0, -6)
	var ter = j.get("terrain")
	var h: float = ter.height(c.x, c.z) if ter else c.y
	p.global_position = Vector3(c.x, h + 0.05, c.z)
	p.reset_physics_interpolation()
	for i in 20:
		await get_tree().physics_frame
	jinn = j.director._spawn("shade")
	jinn.max_hp = 170.0
	jinn.hp = 170.0
	var at := c + Vector3(0, 0, -5.5)
	var hj: float = ter.height(at.x, at.z) if ter else c.y
	jinn.global_position = Vector3(at.x, hj, at.z)
	jinn.target = p


func _tap(action: String, hold: float = 0.06) -> void:
	GameInput.press(action)
	release_queue.append([t + hold, action])


var _audit := {"ang": 0.0, "slide": 0.0, "n": 0}
var _lock_at := [Vector3.INF, Vector3.INF]


func _leg_audit() -> void:
	var bm = p.model
	if bm == null or not ("skel" in bm):
		return
	var sk: Skeleton3D = bm.skel
	if not bm._plant.active:
		_lock_at = [Vector3.INF, Vector3.INF]
		return
	for i in 2:
		var side: String = ["Left", "Right"][i]
		var hip := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side + "UpperLeg")).origin
		var ank := sk.global_transform * sk.get_bone_global_pose(sk.find_bone(side + "Foot")).origin
		var d := ank - hip
		var ang := rad_to_deg(Vector3.DOWN.angle_to(d.normalized()))
		_audit["ang"] = maxf(_audit["ang"], ang)
		if ang > 55.0:
			_audit["n"] += 1
		# foot heading vs the hips' (planted feet)
		if float(bm._plant.planted[i]) > 0.95:
			var skq := sk.global_basis.get_rotation_quaternion()
			var fq: Quaternion = skq * sk.get_bone_global_pose(sk.find_bone(side + "Foot")).basis.get_rotation_quaternion() * bm.foot_keep._bind[i]
			var toe := fq * Vector3(0, 0, 1)
			var hz := skq * sk.get_bone_global_pose(sk.find_bone("Hips")).basis.get_rotation_quaternion() * Vector3(0, 0, 1)
			var yaw := rad_to_deg(absf(Vector2(toe.x, toe.z).angle_to(Vector2(hz.x, hz.z))))
			_audit["yaw"] = maxf(_audit.get("yaw", 0.0), yaw)
			if yaw > 25.0:
				_audit["yaw_n"] = _audit.get("yaw_n", 0) + 1
		var locked: bool = bm._plant._c_lock[i] if bm._plant else false
		if locked:
			if _lock_at[i] == Vector3.INF:
				_lock_at[i] = ank
			var sl := Vector2(ank.x - _lock_at[i].x, ank.z - _lock_at[i].z).length()
			_audit["slide"] = maxf(_audit["slide"], sl)
		else:
			_lock_at[i] = Vector3.INF


func _physics_process(delta: float) -> void:
	if p == null or jinn == null:
		return
	t += delta
	if OS.get_cmdline_user_args().has("AUDIT"):
		if p.model and not p.model.skel.skeleton_updated.is_connected(_leg_audit):
			p.model.skel.skeleton_updated.connect(_leg_audit)
		if int(t * 60.0) % 120 == 0:
			print("LEGS t %.0f state %s max leg angle %.0f deg, frames over 55: %d, planted slide %.3f m, foot yaw off hips max %.0f deg, frames over 25: %d" % [t, p.state_name(), _audit["ang"], _audit["n"], _audit["slide"], _audit.get("yaw", 0.0), _audit.get("yaw_n", 0)])
		if t > 30.0:
			get_tree().quit()
			return
	for r in release_queue.duplicate():
		if t >= float(r[0]):
			GameInput.release(str(r[1]))
			release_queue.erase(r)
	if t > 40.0:
		get_tree().quit()
		return
	if not is_instance_valid(jinn) or jinn.is_dead():
		if dead_at < 0.0:
			dead_at = t
		GameInput.touch_move = Vector2.ZERO
		if t - dead_at > 3.0:
			get_tree().quit()
		return
	if t < 1.0:
		return
	if p.lock_target == null:
		p.toggle_lock()
	dodge_cd -= delta
	var d := Combat.flat(jinn.global_position - p.global_position).length()
	var js := jinn.state_name()
	# its blow is coming: roll out sideways (sometimes block instead)
	if js == "TELEGRAPH" and d < 4.5 and dodge_cd <= 0.0:
		if rng.randf() < 0.35:
			_tap("dodge", 0.7)             # hold = block (a parry if timed)
			GameInput.touch_move = Vector2.ZERO
		else:
			GameInput.touch_move = Vector2(circle_dir, 0.25)
			_tap("dodge")
		dodge_cd = 1.1
		return
	if t < heavy_until:
		GameInput.touch_move = Vector2.ZERO
		return
	if p.stamina < 30.0:
		# breathe: back off to the edge of reach and circle while it refills
		GameInput.touch_move = Vector2(circle_dir * 0.8, 0.5 if d < 3.0 else 0.0)
		return
	# circle at the edge of reach, then commit
	if t < circle_until:
		var radial := -0.6 if d > 3.0 else (0.5 if d < 2.0 else 0.0)
		GameInput.touch_move = Vector2(circle_dir, radial)
		return
	if d > 1.9:
		GameInput.touch_move = Vector2(0, -1)
		return
	GameInput.touch_move = Vector2.ZERO
	if t >= next_tap:
		taps += 1
		if taps % 6 == 0:
			_tap("attack", 0.9)            # hold = charged heavy
			heavy_until = t + 1.3
			next_tap = t + 1.5
		elif taps % 3 == 0:
			# after a combo: step out and circle the other way
			circle_dir = -circle_dir
			circle_until = t + rng.randf_range(1.4, 2.4)
			next_tap = circle_until + 0.2
		else:
			_tap("attack")
			next_tap = t + 0.34

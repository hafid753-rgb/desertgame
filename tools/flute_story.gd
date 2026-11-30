extends "res://tools/tech_demo.gd"
## "The flute" (owner's short, v2). Real surf physics for a 20 s run at
## 120 km/h straight at an oasis (boost held by a speed governor, the board,
## rider, spray, light and blur all live), braking on the sand, then the
## boy on foot: he walks to a clear spot on the shore, sits, plays. Two eyes
## open on the water; ink gathers into a jinn standing on the pond (rings on
## the water). He stands and draws; it walks out onto the sand. A slow,
## measured fight facing each other: fireballs while it is far, its limbs
## when it is close; blocks, rolls, a parry and a riposte. It comes apart
## into ink; he goes back to the water and plays again.
##   godot --path . --write-movie flute.avi --fixed-fps 30 res://tools/flute_story.tscn
## (30 fps: two 60 Hz physics steps per frame, so motion never judders.)

const CRUISE := 33.3           # m/s, 120 km/h
const RUN_START := Vector3(-330.0, 0.0, -80.0)   # a clear 450 m line (tools/path_probe)
const BRAKE := 5.0             # m/s^2: the board digs in (mu ~ 0.5)
var bm: BoyModel
var jinn: KinModel
var fl: BoyFlute
var oc := Vector3.ZERO
var fwd := Vector3.FORWARD     # from the seat toward the pond (and the low sun)
var side := Vector3.RIGHT
var seat := Vector3.ZERO
var fc := Vector3.ZERO         # the fight ground, on open sand
var boy_info := {"state": "MOVE", "move": 0.0}
var jinn_info := {"state": "MOVE", "move": 0.0}
var boy_lock := false
var jinn_lock := false
var puppet := false
var music: AudioStreamPlayer
var eye_flare: ColorRect
var eye_flare_k := 0.0
var fade: ColorRect
var _shot: Callable = Callable()
var _ripple_cd := 0.0
var _run := false
var _brake := false
var _run_target := Vector3.ZERO


func _ready() -> void:
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _wait(0.2)
	p = j.player
	rig = j.camera_rig
	cam = rig.camera
	t = j.terrain
	j.hud.visible = false
	j.director.enabled = false
	j.day_night.paused = true
	_build_titles()
	_build_overlays()
	oc = j.world.oasis_center as Vector3
	j.day_night.skip_to(0.728)
	# he arrives from the north-west; he sits on that shore facing the water
	fwd = -Combat.flat(RUN_START - oc).normalized()
	side = fwd.cross(Vector3.UP).normalized()
	# on the open sand just outside the oasis's grass ring, facing the water
	seat = _gpos(oc - fwd * 13.5)
	fc = _gpos(oc - fwd * 25.0)
	_clear_plants(seat, 2.8)
	_clear_plants(fc, 7.5)
	await _run_in()
	print("STAGE _to_the_water() t=%.1f" % (Time.get_ticks_msec() / 1000.0))
	await _to_the_water()
	print("STAGE _play_flute(8.0) t=%.1f" % (Time.get_ticks_msec() / 1000.0))
	await _play_flute(8.0)
	print("STAGE _jinn_rises() t=%.1f" % (Time.get_ticks_msec() / 1000.0))
	await _jinn_rises()
	print("STAGE _fight_scene() t=%.1f" % (Time.get_ticks_msec() / 1000.0))
	await _fight_scene()
	print("STAGE _return_to_play() t=%.1f" % (Time.get_ticks_msec() / 1000.0))
	await _return_to_play()
	get_tree().quit()


func _gpos(v: Vector3, up: float = 0.0) -> Vector3:
	return Vector3(v.x, t.height(v.x, v.z) + up, v.z)


## Nothing grows where he sits or where they fight: instances of the grass /
## shrub multimeshes and small props within `r` are removed.
func _clear_plants(c: Vector3, r: float) -> void:
	for n in j.find_children("*", "MultiMeshInstance3D", true, false):
		var mmi := n as MultiMeshInstance3D
		var mm := mmi.multimesh
		if mm == null:
			continue
		for i in mm.instance_count:
			var w := mmi.global_transform * mm.get_instance_transform(i).origin
			if Vector2(w.x - c.x, w.z - c.z).length() < r:
				mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * 0.0001), mm.get_instance_transform(i).origin))
	for root in [j.oasis, j.world]:
		for n in (root as Node).find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			var bb := mi.get_aabb()
			if bb.size.length() > 6.0 or mi.mesh is PlaneMesh:
				continue
			var w := mi.global_position
			if Vector2(w.x - c.x, w.z - c.z).length() < r:
				mi.visible = false


func _build_overlays() -> void:
	var cl := CanvasLayer.new()
	cl.layer = 6
	add_child(cl)
	eye_flare = ColorRect.new()
	eye_flare.set_anchors_preset(Control.PRESET_FULL_RECT)
	eye_flare.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/eye_flare.gdshader")
	var c := Blackbody.color(1700.0)
	m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
	eye_flare.material = m
	cl.add_child(eye_flare)
	var fl2 := CanvasLayer.new()
	fl2.layer = 60
	add_child(fl2)
	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 1)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl2.add_child(fade)
	music = AudioStreamPlayer.new()
	music.stream = FluteSong.make(2)
	music.volume_db = -4.0
	add_child(music)


func _fade(to: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", to, seconds)
	await _wait(seconds)


func _tween_val(obj: Object, prop: String, to: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(obj, prop, to, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _tween_method(f: Callable, a: float, b: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_method(f, a, b, seconds)


# --- per frame ------------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if _run and p:
		# steer for the oasis; the boost held, governed at 120 km/h
		_steer(_run_target - p.global_position)
		var s := p.surf
		if not _brake:
			s.boost_t = 0.5
			if s.v3.length() > CRUISE:
				s.v3 = s.v3.normalized() * CRUISE
		else:
			s.boost_t = 0.0
			GameInput.touch_move = Vector2.ZERO
			var sp := s.v3.length()
			if sp > 0.01:
				s.v3 = s.v3.normalized() * maxf(0.0, sp - BRAKE * delta)


func _process(delta: float) -> void:
	super._process(delta)
	if puppet and bm and not boy_lock:
		bm.animate(delta, boy_info)
	if jinn:
		if not jinn_lock:
			jinn.animate(delta, jinn_info)
		# rings on the water under it
		_ripple_cd -= delta
		if _ripple_cd <= 0.0 and j.oasis.is_water(jinn.global_position) and jinn.visible:
			j.oasis.ripple(jinn.global_position, 0.9)
			_ripple_cd = 0.35
	if _shot.is_valid():
		var pl: Array = _shot.call()
		cam.global_position = pl[0]
		cam.look_at(pl[1])
	_eyes_flare()


func _eyes_flare() -> void:
	if eye_flare == null:
		return
	var m := eye_flare.material as ShaderMaterial
	var k := 0.0
	if jinn and not jinn.eyes.is_empty() and jinn.eye_glow > 0.01:
		var a := jinn.eyes[0].global_position
		var b := jinn.eyes[1].global_position
		if not cam.is_position_behind(a):
			var size := get_viewport().get_visible_rect().size
			m.set_shader_parameter("eye_a", cam.unproject_position(a) / size)
			m.set_shader_parameter("eye_b", cam.unproject_position(b) / size)
			m.set_shader_parameter("aspect", size.x / size.y)
			k = jinn.eye_glow * eye_flare_k
	m.set_shader_parameter("intensity", k)
	eye_flare.visible = k > 0.002


# --- 1. 120 km/h, straight at the oasis --------------------------------------------------

func _run_in() -> void:
	var start := RUN_START
	var approach := oc + Combat.flat(start - oc).normalized() * 12.0
	_run_target = Vector3(approach.x, 0, approach.z)
	var dir := Combat.flat(_run_target - start).normalized()
	_place(start.x, start.z, Combat.yaw_for(dir))
	await _wait(0.3)
	_chase(Combat.yaw_for(dir), -0.14, 5.4)
	_fade(0.0, 1.0)
	await _press("special")          # the takouba under his feet
	await _wait(0.5)
	_run = true
	# chase for 7 s
	await _wait(7.0)
	# a trackside pass: low, fixed, ahead of him on his line
	var ahead := p.global_position + Combat.flat(p.surf.v3).normalized() * 70.0 + side * 0.0
	var off := Combat.flat(p.surf.v3).normalized().cross(Vector3.UP) * 5.0
	var cpos := _gpos(ahead + off, 0.6)
	rig.set_process(false)
	_shot = func() -> Array:
		return [cpos, p.global_position + Vector3.UP * 0.9]
	await _wait(3.2)
	_shot = Callable()
	_chase(Combat.yaw_for(Combat.flat(p.surf.v3)), -0.12, 5.0)
	# until the oasis is close: the palms come up out of the haze ahead
	var guard := 0
	while Combat.flat(_run_target - p.global_position).length() > 78.0 and guard < 60 * 40:
		guard += 1
		if guard % 120 == 0:
			print("RUN d=%.0f v=%.1f pos=%s hover=%s" % [Combat.flat(_run_target - p.global_position).length(), p.surf.v3.length(), p.global_position, p.hovering()])
		await get_tree().physics_frame
	_brake = true
	guard = 0
	while p.surf.v3.length() > 1.0 and guard < 60 * 10:
		guard += 1
		await get_tree().physics_frame
	print("STOP d=%.0f" % Combat.flat(_run_target - p.global_position).length())
	_run = false
	_brake = false
	await _wait(0.4)
	await _press("special")          # off the blade
	await _wait(0.8)


# --- 2. on foot to a clear place by the water -----------------------------------------

func _to_the_water() -> void:
	bm = p.model as BoyModel
	p.set_physics_process(false)
	p.set_process(false)
	puppet = true
	rig.set_process(false)
	if j.spray:
		(j.spray as Node3D).visible = false
		j.spray.process_mode = Node.PROCESS_MODE_DISABLED
	bm.set_armed(false, true)
	fl = BoyFlute.new()
	add_child(fl)
	fl.setup(bm)
	var from := p.global_position
	var walk := from.distance_to(seat) / 1.5
	_face_boy(seat)
	boy_info = {"state": "MOVE", "move": 0.32}
	# the walk's framing direction is fixed at the start: once he arrives,
	# (seat - b) is zero and must not swing the camera over his head
	var walk_dir := Combat.flat(seat - from).normalized()
	var walk_side := walk_dir.cross(Vector3.UP)
	_shot = func() -> Array:
		var b := p.global_position
		return [b - walk_dir * 3.2 + walk_side * 1.6 + Vector3.UP * 1.5, b + walk_dir * 4.0 + Vector3.UP * 1.0]
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		p.global_position = _gpos(from.lerp(seat, k)), 0.0, 1.0, walk)
	await _wait(walk)
	p.rotation.y = Combat.yaw_for(fwd)
	boy_info = {"state": "MOVE", "move": 0.0}
	await _wait(0.3)
	_tween_val(fl, "seat_k", 1.0, 1.2)
	await _wait(1.2)


func _flute_shots(seconds: float) -> void:
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k: float = clampf(el[0] / seconds, 0.0, 1.0)
		var b := seat + Vector3.UP * 0.62
		# beside him on the sand (never between him and the plants), turning
		# from his profile to three-quarters, the oasis behind him
		var a: float = lerpf(1.35, 1.0, k)
		var at := b + (fwd * cos(a) * 0.55 + side * sin(a)) * 1.9 + Vector3.UP * 0.1
		at.y = maxf(at.y, t.height(at.x, at.z) + 0.4)
		return [at, b + Vector3.UP * 0.02]


func _play_flute(seconds: float) -> void:
	_tween_val(fl, "flute_k", 1.0, 0.6)
	await _wait(0.6)
	music.volume_db = -4.0
	music.play()
	_flute_shots(seconds * 0.55)
	await _wait(seconds * 0.55)
	# from behind him: the pond and the sun going down beyond it
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k: float = clampf(el[0] / (seconds * 0.45), 0.0, 1.0)
		var b := seat + Vector3.UP * 0.7
		return [b - fwd * lerpf(2.0, 2.6, k) - side * 0.6 + Vector3.UP * 0.5, b + fwd * 10.0 + Vector3.UP * 0.8]
	await _wait(seconds * 0.45)


# --- 3. eyes on the water; ink gathers ---------------------------------------------------

func _jinn_rises() -> void:
	jinn = KinModel.new()
	add_child(jinn)
	jinn.build({"kind": KinModel.Kind.IFRIT})
	jinn.add_eyes()
	jinn.global_position = _gpos(oc + fwd * 0.5)
	_face_jinn(seat)
	jinn.set_form(0.0)
	jinn.set_eye_glow(0.0)
	jinn.ribbons.gamma = 24.0
	await _wait(0.8)
	_tween_method(jinn.set_eye_glow, 0.0, 1.0, 1.6)
	_tween_val(self, "eye_flare_k", 0.75, 1.8)
	await _wait(2.0)
	# the music falters; the ink gathers round the eyes
	var mf := create_tween()
	mf.tween_property(music, "volume_db", -40.0, 2.4)
	var c0 := cam.global_position
	var target := jinn.global_position + Vector3.UP * 1.6
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(el[0] / 3.0, 0.0, 1.0))
		return [c0.lerp(c0 + (target - c0) * 0.3, k), target]
	_tween_method(jinn.set_form, 0.0, 1.0, 3.0)
	await _wait(3.0)
	music.stop()
	jinn.ribbons.gamma = 9.0
	_tween_val(self, "eye_flare_k", 0.3, 1.0)


# --- 4. the fight ---------------------------------------------------------------------

func _face_boy(at: Vector3) -> void:
	var to := Combat.flat(at - p.global_position)
	if to.length() > 0.05:
		p.rotation.y = Combat.yaw_for(to)


func _face_jinn(at: Vector3) -> void:
	var to := Combat.flat(at - jinn.global_position)
	if to.length() > 0.05:
		jinn.rotation.y = Combat.yaw_for(to)


func _face_off() -> void:
	_face_boy(jinn.global_position)
	_face_jinn(p.global_position)


func _boy_state(st: String, extra: Dictionary = {}) -> void:
	boy_info = {"state": st, "move": 0.0}
	boy_info.merge(extra, true)


func _jinn_state(st: String, extra: Dictionary = {}) -> void:
	jinn_info = {"state": st, "move": 0.0}
	jinn_info.merge(extra, true)


func _slide(n: Node3D, to: Vector3, seconds: float, ease := Tween.EASE_IN_OUT) -> void:
	var from := n.global_position
	var tw := create_tween()
	tw.tween_method(func(k: float) -> void:
		n.global_position = _gpos(from.lerp(to, k)), 0.0, 1.0, seconds).set_trans(Tween.TRANS_SINE).set_ease(ease)


## Both circle the midpoint, facing each other (calculated spacing).
func _circle(angle: float, seconds: float) -> void:
	var mid := (p.global_position + jinn.global_position) * 0.5
	var rb := p.global_position - mid
	var rj := jinn.global_position - mid
	boy_lock = true
	jinn_lock = true
	bm._play("HeavyStrafeLWalk" if angle > 0.0 else "HeavyStrafeRWalk", 0.2, 0.9)
	jinn._play("HeavyStrafeLWalk" if angle > 0.0 else "HeavyStrafeRWalk", 0.2, 0.8)
	var tt := 0.0
	while tt < seconds:
		tt += get_process_delta_time()
		var a := angle * smoothstep(0.0, 1.0, tt / seconds)
		p.global_position = _gpos(mid + rb.rotated(Vector3.UP, a))
		jinn.global_position = _gpos(mid + rj.rotated(Vector3.UP, a))
		_face_off()
		await get_tree().process_frame
	boy_lock = false
	jinn_lock = false
	_boy_state("MOVE")
	_jinn_state("MOVE")


## The camera frames both from the side of their line, from the open sand.
func _duel_cam(dist: float, height: float, bias: float = 0.0) -> void:
	_shot = func() -> Array:
		var b := p.global_position
		var jn := jinn.global_position
		var mid := (b + jn) * 0.5
		var axis := Combat.flat(jn - b).normalized()
		var perp := axis.cross(Vector3.UP).normalized()
		if perp.dot(-fwd) < 0.0:
			perp = -perp           # stay on the desert side, the pond behind them
		var span := maxf(Combat.flat(jn - b).length(), 2.0)
		var at := mid + perp * (dist + span * 0.55) - axis * bias
		at.y = maxf(t.height(at.x, at.z), mid.y) + height
		return [at, mid + Vector3.UP * 1.0]


func _hit_jinn(power: float) -> void:
	var at := jinn.global_position + Vector3.UP * 1.3
	Fx.burst(self, at, Color(0.03, 0.03, 0.04, 0.9), 0.55 * power, 0.4)
	Fx.burst(self, at, Color(1.0, 0.62, 0.32, 0.7), 0.22 * power, 0.16)
	Juice.play("hit", at, 1.0 / power)
	jinn_lock = false
	_jinn_state("HITSTUN")
	var back := Combat.flat(jinn.global_position - p.global_position).normalized()
	_slide(jinn, jinn.global_position + back * 0.5 * power, 0.3, Tween.EASE_OUT)
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.07 * power, true, false, true).timeout
	Engine.time_scale = 1.0


## A blow scrubbed over `dur`; it lands at 30 % (the clip's impact).
func _boy_attack(combo: int, dur: float, lunge: float = 0.4, heavy := false) -> void:
	_face_off()
	_boy_state("HEAVY" if heavy else "ATTACK", {"combo": combo, "t": 0.0, "windup_frac": 0.25, "active_frac": 0.45})
	var f := Combat.flat(jinn.global_position - p.global_position).normalized()
	_slide(p, p.global_position + f * lunge, dur * 0.45, Tween.EASE_OUT)
	var tt := 0.0
	var hit := false
	while tt < dur:
		tt += get_process_delta_time()
		boy_info["t"] = clampf(tt / dur, 0.0, 1.0)
		if not hit and tt / dur >= 0.3:
			hit = true
			_hit_jinn(1.7 if heavy else 1.0)
		await get_tree().process_frame
	_boy_state("MOVE")


## The jinn's limbs: a swing scrubbed over `dur` with a long, readable
## wind-up (Dark Souls: >= 0.5 s anticipation for anything that hits hard).
func _jinn_strike(combo: int, dur: float, lunge: float, on_land: Callable) -> void:
	_face_off()
	_jinn_state("ATTACK", {"combo": combo, "t": 0.0, "windup_frac": 0.55, "active_frac": 0.68})
	var f := Combat.flat(p.global_position - jinn.global_position).normalized()
	var tt := 0.0
	var landed := false
	while tt < dur:
		tt += get_process_delta_time()
		var k := tt / dur
		jinn_info["t"] = clampf(k, 0.0, 1.0)
		if k > 0.45 and k < 0.6:
			jinn.global_position = _gpos(jinn.global_position + f * lunge * get_process_delta_time() / (dur * 0.15))
		if not landed and k >= 0.58:
			landed = true
			on_land.call()
		await get_tree().process_frame
	_jinn_state("MOVE")


func _jinn_throw() -> void:
	_face_off()
	jinn_lock = true
	jinn._play("ThrowR", 0.15, 1.0)
	await _wait(0.85)              # the throw's anticipation: arm back, then out
	var to_boy := Combat.flat(p.global_position - jinn.global_position).normalized()
	var hand := jinn.global_position + Vector3.UP * 1.9 + to_boy * 0.5
	var aim := p.global_position + Vector3.UP * 0.6
	Fireball.spawn(self, hand, (aim - hand).normalized(), {}, null)
	Juice.play("fire", hand)
	await _wait(0.4)
	jinn_lock = false
	_jinn_state("MOVE")


func _boy_roll(dir: Vector3, dist: float, clip := "Roll") -> void:
	boy_lock = true
	_face_boy(p.global_position + dir)
	bm._play(clip, 0.06, 1.25)
	Juice.play("dodge", p.global_position)
	_slide(p, p.global_position + dir.normalized() * dist, 0.7, Tween.EASE_OUT)
	await _wait(0.8)
	boy_lock = false
	_face_off()
	_boy_state("MOVE")


func _block() -> void:
	boy_lock = true
	bm._play("GuardBlocked", 0.04, 1.0)
	var at := p.global_position + Vector3.UP * 1.25 + Combat.flat(jinn.global_position - p.global_position).normalized() * 0.5
	Fx.burst(self, at, Color(1.0, 0.85, 0.55, 0.9), 0.3, 0.15)
	Juice.play("block", at)
	_slide(p, p.global_position - Combat.flat(jinn.global_position - p.global_position).normalized() * 0.35, 0.25, Tween.EASE_OUT)
	await _wait(0.45)
	boy_lock = false
	_boy_state("GUARD")


func _fight_scene() -> void:
	# he lowers the flute, stands, draws
	_tween_val(fl, "flute_k", 0.0, 0.4)
	await _wait(0.4)
	_tween_val(fl, "seat_k", 0.0, 0.8)
	_shot = func() -> Array:
		var b := seat
		return [b - fwd * 2.6 + side * 1.3 + Vector3.UP * 1.25, jinn.global_position + Vector3.UP * 1.2]
	await _wait(0.9)
	bm._ik.active = false
	boy_lock = true
	bm._play("WeaponChange_back", 0.1, 1.0)
	await _wait(0.45)
	bm.set_armed(true, true)
	Juice.play("swing", p.global_position, 0.8)
	await _wait(0.6)
	boy_lock = false
	# it walks out of the water onto the sand; he moves out to meet it
	var axis := side
	var b_spot := fc - axis * 4.5
	var j_spot := fc + axis * 4.5
	_jinn_state("MOVE", {"move": 0.3})
	_slide(jinn, j_spot, 4.0)
	_boy_state("MOVE", {"move": 0.3})
	_face_boy(b_spot)
	_slide(p, b_spot, 3.0)
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var mid := (p.global_position + jinn.global_position) * 0.5
		return [mid - fwd * 9.0 + Vector3.UP * 2.0, mid + Vector3.UP * 1.0]
	await _wait(3.0)
	_boy_state("GUARD")
	await _wait(1.0)
	_jinn_state("MOVE")
	_face_off()
	_duel_cam(4.0, 1.5)
	await _wait(1.2)
	# far: fire. He rolls aside at the last moment.
	await _jinn_throw()
	await _wait(0.45)
	await _boy_roll(axis.cross(Vector3.UP), 2.6, "Roll45L")
	await _wait(0.6)
	_circle(0.55, 2.4)
	await _wait(2.5)
	# far again: a second fireball; he rolls in under it and closes
	await _jinn_throw()
	await _wait(0.35)
	await _boy_roll(Combat.flat(jinn.global_position - p.global_position), 3.0)
	_boy_state("MOVE", {"move": 0.35})
	_face_off()
	var close := jinn.global_position - Combat.flat(jinn.global_position - p.global_position).normalized() * 2.0
	_slide(p, close, 0.9)
	await _wait(0.9)
	_boy_state("GUARD")
	_duel_cam(2.6, 1.3)
	await _wait(0.5)
	# close: its limbs. A swing he blocks; a delayed one he rolls through.
	await _jinn_strike(0, 1.3, 0.5, _block)
	await _wait(0.4)
	_jinn_strike(1, 1.6, 0.6, func() -> void: pass)
	await _wait(0.55)
	await _boy_roll(Combat.flat(jinn.global_position - p.global_position).cross(Vector3.UP), 1.8, "Roll45R")
	await _wait(0.5)
	# his answer: two cuts
	await _boy_attack(0, 0.75, 0.6)
	await _boy_attack(1, 0.75, 0.4)
	await _wait(0.4)
	# it leaps back to range and throws close; he rolls and charges
	_jinn_state("MOVE")
	_slide(jinn, jinn.global_position + Combat.flat(jinn.global_position - p.global_position).normalized() * 4.0, 0.6, Tween.EASE_OUT)
	await _wait(0.7)
	_duel_cam(3.5, 1.4)
	await _jinn_throw()
	await _wait(0.25)
	await _boy_roll(Combat.flat(jinn.global_position - p.global_position).normalized() + axis.cross(Vector3.UP) * 0.6, 3.0)
	_boy_state("HEAVY_CHARGE")
	await _wait(0.9)
	await _boy_attack(0, 0.9, 0.9, true)
	await _wait(0.5)
	# its last: a leaping blow of both arms. He parries; the riposte.
	_duel_cam(2.4, 0.9, 0.6)
	jinn_lock = true
	jinn._play("HeavyJumpAttack", 0.12, 0.85)
	await _wait(0.95)
	boy_lock = true
	bm._play("GuardParry", 0.04, 1.2)
	Juice.play("parry", p.global_position)
	Fx.burst(self, p.global_position + Vector3.UP * 1.3 + Combat.flat(jinn.global_position - p.global_position).normalized() * 0.5, Color(1.0, 0.92, 0.65, 1.0), 0.55, 0.22)
	Fx.ring(self, p.global_position + Vector3.UP * 0.05, Color(1.0, 0.85, 0.5, 0.6), 1.6, 0.35)
	jinn._play("Parried", 0.05, 0.9)
	await _wait(0.6)
	boy_lock = false
	jinn_lock = false
	_jinn_state("HITSTUN")
	var low := func() -> Array:
		var b := p.global_position
		var jn := jinn.global_position
		var ax := Combat.flat(jn - b).normalized()
		var pp := ax.cross(Vector3.UP).normalized()
		if pp.dot(-fwd) < 0.0:
			pp = -pp
		return [b - ax * 1.4 + pp * 1.5 + Vector3.UP * 0.55, jn + Vector3.UP * 1.4]
	_shot = low
	Engine.time_scale = 0.4
	await _boy_attack(2, 0.9, 0.5, true)
	Engine.time_scale = 1.0
	# it comes apart into ink
	_jinn_state("DEAD")
	await _wait(0.9)
	jinn.ribbons.gamma = 26.0
	jinn.ribbons.wind = Wind.wind_at(jinn.global_position) * 6.0 + Vector3.UP * 0.8
	_tween_method(jinn.set_form, 1.0, 0.0, 2.4)
	_tween_method(jinn.set_eye_glow, 1.0, 0.0, 1.6)
	_tween_val(self, "eye_flare_k", 0.0, 1.6)
	_duel_cam(4.5, 1.6)
	await _wait(2.6)
	jinn.visible = false


# --- 5. back to the water, back to the flute --------------------------------------------

func _return_to_play() -> void:
	boy_lock = true
	bm._play("WeaponChange_back", 0.1, 1.0)
	await _wait(0.5)
	bm.set_armed(false, true)
	await _wait(0.5)
	boy_lock = false
	_face_boy(seat)
	_boy_state("MOVE", {"move": 0.32})
	var walk := p.global_position.distance_to(seat) / 1.25
	_shot = func() -> Array:
		var b := p.global_position
		return [b + side * 3.4 - fwd * 1.2 + Vector3.UP * 1.4, b + Vector3.UP * 1.0]
	_slide(p, seat, walk, Tween.EASE_IN_OUT)
	await _wait(walk)
	p.rotation.y = Combat.yaw_for(fwd)
	_boy_state("MOVE")
	_tween_val(fl, "seat_k", 1.0, 1.1)
	await _wait(1.1)
	_tween_val(fl, "flute_k", 1.0, 0.6)
	await _wait(0.6)
	music.volume_db = -4.0
	music.play()
	_flute_shots(4.0)
	await _wait(4.0)
	# pull back and up: small by the water, the sun going down
	var c0 := cam.global_position
	var l0 := seat + Vector3.UP * 0.65
	var c1 := seat - fwd * 9.0 + side * 4.0 + Vector3.UP * 5.0
	var l1 := oc + fwd * 6.0 + Vector3.UP * 1.5
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(el[0] / 7.0, 0.0, 1.0))
		return [c0.lerp(c1, k), l0.lerp(l1, k)]
	await _wait(5.5)
	await _fade(1.0, 1.5)

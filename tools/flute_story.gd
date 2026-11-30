extends "res://tools/tech_demo.gd"
## "The flute" (owner's short): the boy crosses the desert at 120 km/h, stops
## at an oasis at sunset, sits and plays the flute; fog rolls in as the wind
## dies, two eyes glow behind it, black ink gathers into a jinn; he stands,
## draws and fights it (fireballs, rolls, a full combo, a parry, a charged
## blow), slays it and sits back down to play.
##   godot --path . --write-movie flute.avi --fixed-fps 30 --resolution 960x540 res://tools/flute_story.tscn

var bm: BoyModel
var jinn: KinModel
var oc := Vector3.ZERO
var fwd := Vector3.FORWARD      # the boy faces across the pond, toward the sun
var seat := Vector3.ZERO
var boy_info := {"state": "MOVE", "move": 0.0}
var jinn_info := {"state": "MOVE", "move": 0.0}
var boy_lock := false
var jinn_lock := false
var seat_k := 0.0
var flute_k := 0.0
var flute: Node3D
var arm_ik: TwoBoneIK3D
var hand_t: Array[Node3D] = []
var elbow_t: Array[Node3D] = []
var hips: KinBones
var music: AudioStreamPlayer
var fog_sheets: Array[MeshInstance3D] = []
var eye_flare: ColorRect
var eye_flare_k := 0.0
var fade: ColorRect
var puppet := false
var _shot: Callable = Callable()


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
	await _travel()
	await _arrive()
	await _sit_and_play()
	await _the_fog()
	await _fight_scene()
	await _return_to_play()
	get_tree().quit()


# --- overlays, fog, music --------------------------------------------------------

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
	var fl := CanvasLayer.new()
	fl.layer = 60
	add_child(fl)
	fade = ColorRect.new()
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.color = Color(0, 0, 0, 0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fl.add_child(fade)
	music = AudioStreamPlayer.new()
	music.stream = FluteSong.make(2)
	music.volume_db = -4.0
	add_child(music)


func _fade(to: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(fade, "color:a", to, seconds)
	await _wait(seconds)


func _build_fog() -> void:
	var sh := load("res://game/shaders/fog_sheet.gdshader")
	var side := fwd.cross(Vector3.UP).normalized()
	for k in 7:
		var mi := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(16.0, 3.2)
		mi.mesh = q
		var mat := ShaderMaterial.new()
		mat.shader = sh
		mat.set_shader_parameter("seed", float(k) * 3.7)
		mat.set_shader_parameter("tint", Color(0.9, 0.78, 0.76))
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# sheets across the pond, layered in depth, facing the boy
		var at := oc + fwd * (1.5 + k * 1.3) + side * ((k % 3) - 1) * 2.5
		at.y = t.height(at.x, at.z) + 1.5
		mi.global_position = at
		mi.look_at(at - fwd, Vector3.UP)
		fog_sheets.append(mi)


func _fog_density(d: float) -> void:
	for f in fog_sheets:
		(f.material_override as ShaderMaterial).set_shader_parameter("density", d)


# --- per-frame puppeteering ---------------------------------------------------------

func _process(delta: float) -> void:
	super._process(delta)
	if puppet and bm:
		if not boy_lock:
			bm.animate(delta, boy_info)
		bm.foot_plant = seat_k <= 0.0 and boy_info.get("state", "") == "MOVE"
		_seat_pose()
	if jinn and not jinn_lock:
		jinn.animate(delta, jinn_info)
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


## Seated, cross-legged, flute at the lips: hips lowered (KinBones), the leg
## IK puts each foot under the other knee with the knees out, the arm IK puts
## the hands on the flute held obliquely down from the mouth.
func _seat_pose() -> void:
	var drop := 0.62 * seat_k
	hips.hips_offset = bm.skel.global_basis.inverse() * Vector3(0, -drop, 0)
	var mt := bm.global_transform
	if seat_k > 0.0:
		bm._ik.active = true
		bm._ik.influence = seat_k
		bm._foot_l.global_position = mt * Vector3(0.15, 0.07, -0.3)
		bm._foot_r.global_position = mt * Vector3(-0.14, 0.07, -0.38)
		bm._knee_l.global_position = mt * Vector3(-0.8, 0.45, -0.45)
		bm._knee_r.global_position = mt * Vector3(0.8, 0.45, -0.45)
	var hb := bm.skel.find_bone("Head")
	var head := bm.skel.global_transform * bm.skel.get_bone_global_pose(hb).origin
	var f := -bm.global_basis.z
	var right := bm.global_basis.x
	var mouth := head + f * 0.12 - Vector3.UP * 0.05
	var d := (bm.global_basis * Vector3(0.22, -0.62, -0.75)).normalized()
	flute.global_transform = Transform3D(_along(d), mouth + d * 0.29)
	flute.visible = flute_k > 0.5
	arm_ik.active = flute_k > 0.0
	arm_ik.influence = flute_k
	hand_t[0].global_position = mouth + d * 0.16 - right * 0.01
	hand_t[1].global_position = mouth + d * 0.33 + right * 0.01
	var chest := head - Vector3.UP * 0.35
	elbow_t[0].global_position = chest - right * 0.55 - Vector3.UP * 0.3 + f * 0.1
	elbow_t[1].global_position = chest + right * 0.55 - Vector3.UP * 0.3 + f * 0.1


## A basis whose Y axis runs along d (CylinderMesh is built along Y).
func _along(d: Vector3) -> Basis:
	var y := d.normalized()
	var x := y.cross(Vector3.UP)
	if x.length() < 0.01:
		x = Vector3.RIGHT
	x = x.normalized()
	return Basis(x, y, x.cross(y))


func _build_flute() -> void:
	flute = Node3D.new()
	add_child(flute)
	var body := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.011
	cm.bottom_radius = 0.012
	cm.height = 0.58
	cm.radial_segments = 10
	body.mesh = cm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.48, 0.3)
	m.roughness = 0.7
	body.material_override = m
	flute.add_child(body)
	# leather bindings
	for y in [-0.22, -0.05, 0.2]:
		var b := MeshInstance3D.new()
		var bc := CylinderMesh.new()
		bc.top_radius = 0.0135
		bc.bottom_radius = 0.0135
		bc.height = 0.025
		bc.radial_segments = 10
		b.mesh = bc
		var bmt := StandardMaterial3D.new()
		bmt.albedo_color = Color(0.25, 0.14, 0.09)
		b.material_override = bmt
		b.position = Vector3(0, y, 0)
		flute.add_child(b)
	flute.visible = false


func _setup_puppet() -> void:
	bm = p.model as BoyModel
	p.set_physics_process(false)
	p.set_process(false)
	puppet = true
	rig.set_process(false)
	hips = KinBones.new()
	bm.skel.add_child(hips)
	bm.skel.move_child(hips, 0)
	arm_ik = TwoBoneIK3D.new()
	bm.skel.add_child(arm_ik)
	arm_ik.set_setting_count(2)
	for i in 2:
		var s := "Left" if i == 0 else "Right"
		var ht := Node3D.new()
		var et := Node3D.new()
		add_child(ht)
		add_child(et)
		hand_t.append(ht)
		elbow_t.append(et)
		arm_ik.set_root_bone_name(i, s + "UpperArm")
		arm_ik.set_middle_bone_name(i, s + "LowerArm")
		arm_ik.set_end_bone_name(i, s + "Hand")
		arm_ik.set_target_node(i, arm_ik.get_path_to(ht))
		arm_ik.set_pole_node(i, arm_ik.get_path_to(et))
	arm_ik.active = false
	_build_flute()


func _tween_val(obj: Object, prop: String, to: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(obj, prop, to, seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _tween_method(f: Callable, a: float, b: float, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_method(f, a, b, seconds)


func _gpos(v: Vector3, up: float = 0.0) -> Vector3:
	return Vector3(v.x, t.height(v.x, v.z) + up, v.z)


func _move_boy(to: Vector3, seconds: float) -> void:
	var tw := create_tween()
	tw.tween_property(p, "global_position", _gpos(to), seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _move_jinn(to: Vector3, seconds: float, ease := Tween.EASE_OUT) -> void:
	var tw := create_tween()
	tw.tween_property(jinn, "global_position", _gpos(to), seconds).set_trans(Tween.TRANS_SINE).set_ease(ease)


func _face_boy(at: Vector3) -> void:
	var to := Combat.flat(at - p.global_position)
	if to.length() > 0.05:
		p.rotation.y = Combat.yaw_for(to)


func _face_jinn(at: Vector3) -> void:
	var to := Combat.flat(at - jinn.global_position)
	if to.length() > 0.05:
		jinn.rotation.y = Combat.yaw_for(to) + PI   # KinModel's rig faces +Z like BoyModel under Player


# --- 1. the desert at 120 km/h ---------------------------------------------------------

func _travel() -> void:
	j.day_night.skip_to(0.715)
	var face := _find_face(Vector2(-60, 400), 90.0)
	var top := face + Vector3(0, 0, 3.5)
	_place(top.x, top.z, 0.0)
	await _wait(0.4)
	var fn := t.normal_at(face.x, face.z)
	var dn := Vector3(fn.x, 0, fn.z).normalized()
	_chase(atan2(-dn.x, -dn.z), -0.16, 5.2)
	p.ground_vel = dn * 4.0
	await _press("special")
	GameInput.touch_move = Vector2(0, -1.0)
	await _wait(1.0)
	await _press("element")          # boost
	await _wait(2.6)
	for k in 4:
		GameInput.touch_move = Vector2(0.22 if k % 2 == 0 else -0.22, -1.0)
		await _wait(0.8)
	GameInput.touch_move = Vector2(0, -0.8)
	await _wait(1.2)
	await _fade(1.0, 0.6)
	GameInput.touch_move = Vector2.ZERO


# --- 2. the oasis at sunset ----------------------------------------------------------

func _arrive() -> void:
	j.day_night.skip_to(0.738)
	var sun := j.day_night.sun as DirectionalLight3D
	var sd := Combat.flat(sun.global_basis.z).normalized()
	fwd = sd if sd.length() > 0.1 else Vector3.FORWARD
	seat = _gpos(oc - fwd * 7.2)
	_setup_puppet()
	# glide in and stop: constant deceleration a = v0^2 / (2 d)
	var d := 26.0
	var v0 := 15.0
	var a := v0 * v0 / (2.0 * d)
	var t_stop := v0 / a
	var start := seat - fwd * d
	p.global_position = _gpos(start)
	p.rotation.y = Combat.yaw_for(fwd)
	p.reset_physics_interpolation()
	bm.has_board = true
	bm.board_world = Basis.looking_at(fwd, Vector3.UP)
	boy_info = {"state": "SURF", "on_board": true}
	var side := fwd.cross(Vector3.UP).normalized()
	_shot = func() -> Array:
		var b := p.global_position
		return [b - fwd * 4.6 + side * 1.6 + Vector3.UP * 1.7, b + fwd * 3.0 + Vector3.UP * 0.9]
	_fade(0.0, 0.8)
	var tt := 0.0
	while tt < t_stop:
		var dt := get_process_delta_time()
		tt += dt
		var s := v0 * tt - 0.5 * a * tt * tt
		p.global_position = _gpos(start + fwd * s)
		p.velocity = fwd * maxf(v0 - a * tt, 0.0)
		await get_tree().process_frame
	p.velocity = Vector3.ZERO
	# the surf spray reads the (now frozen) surf state: it settles and goes
	if j.spray:
		var sp: Node3D = j.spray
		var tw := create_tween()
		tw.tween_interval(0.6)
		tw.tween_callback(func() -> void:
			sp.visible = false
			sp.process_mode = Node.PROCESS_MODE_DISABLED)
	await _wait(0.3)
	# off the board; the takouba goes up and onto his back
	boy_info = {"state": "MOVE", "move": 0.0}
	await get_tree().process_frame
	bm.has_board = false
	bm.set_armed(true, true)
	_shot = func() -> Array:
		var b := p.global_position
		return [b + side * 3.2 - fwd * 1.0 + Vector3.UP * 1.3, b + Vector3.UP * 1.0]
	await _wait(0.3)
	boy_lock = true
	bm._play("WeaponChange_back", 0.1, 1.0)
	await _wait(0.55)
	bm.set_armed(false, true)
	await _wait(0.6)
	boy_lock = false


# --- 3. he sits and plays ------------------------------------------------------------

func _sit_and_play() -> void:
	_build_fog()
	var side := fwd.cross(Vector3.UP).normalized()
	_tween_val(self, "seat_k", 1.0, 1.1)
	await _wait(1.1)
	_tween_val(self, "flute_k", 1.0, 0.6)
	await _wait(0.6)
	music.play()
	# a slow arc round him, the sun low across the water behind
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var a: float = lerpf(-0.9, 0.5, clampf(el[0] / 7.0, 0.0, 1.0))
		var b := seat + Vector3.UP * 0.7
		var off := (fwd * cos(a) + side * sin(a)) * -3.4
		return [b + off + Vector3.UP * 0.6, b + fwd * 0.6]
	await _wait(7.0)


# --- 4. fog, the wind dies, eyes, ink ------------------------------------------------

func _the_fog() -> void:
	var side := fwd.cross(Vector3.UP).normalized()
	_tween_method(_fog_density, 0.0, 0.85, 4.0)
	_tween_val(Wind, "strength", 0.0, 3.0)
	_tween_val(Wind, "gust", 0.0, 3.0)
	_tween_val(j.env, "fog_depth_begin", 4.0, 4.0)
	_tween_val(j.env, "fog_depth_end", 120.0, 4.0)
	# the camera turns from the boy to the fog across the water
	var p0 := cam.global_position
	var l0 := seat + fwd * 0.6 + Vector3.UP * 0.7
	var p1 := seat - fwd * 1.6 + side * 0.9 + Vector3.UP * 1.3
	var l1 := oc + fwd * 4.0 + Vector3.UP * 1.4
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(el[0] / 4.0, 0.0, 1.0))
		return [p0.lerp(p1, k), l0.lerp(l1, k)]
	await _wait(3.0)
	# the jinn, unformed: only its eyes, behind the fog
	jinn = KinModel.new()
	add_child(jinn)
	jinn.build({"kind": KinModel.Kind.IFRIT})
	jinn.add_eyes()
	jinn.global_position = _gpos(oc + fwd * 4.2)
	_face_jinn(seat)
	jinn.set_form(0.0)
	jinn.set_eye_glow(0.0)
	jinn.ribbons.gamma = 30.0
	await _wait(1.0)
	_tween_method(jinn.set_eye_glow, 0.0, 1.0, 1.4)
	_tween_val(self, "eye_flare_k", 0.7, 1.6)
	await _wait(1.6)
	# a push in on the eyes, then the ink gathers round them
	var e0 := cam.global_position
	var target := jinn.global_position + Vector3.UP * 1.8
	var e1 := e0.lerp(target, 0.35)
	el[0] = 0.0
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(el[0] / 3.0, 0.0, 1.0))
		return [e0.lerp(e1, k), l1.lerp(target, k)]
	_tween_method(jinn.set_form, 0.0, 1.0, 2.6)
	var music_fade := create_tween()
	music_fade.tween_property(music, "volume_db", -40.0, 2.0)
	await _wait(2.6)
	jinn.ribbons.gamma = 9.0
	music.stop()
	_tween_val(self, "eye_flare_k", 0.35, 1.0)


# --- 5. the fight ---------------------------------------------------------------------

func _boy_state(st: String, extra: Dictionary = {}) -> void:
	boy_info = {"state": st, "move": 0.0}
	boy_info.merge(extra, true)


func _jinn_state(st: String, extra: Dictionary = {}) -> void:
	jinn_info = {"state": st, "move": 0.0}
	jinn_info.merge(extra, true)


## Scrub an attack over `dur`; returns when done. The blow lands at the
## clip's impact fraction (BoyModel.impact_of).
func _boy_attack(combo: int, dur: float, lunge: float = 0.5, heavy := false) -> void:
	_face_boy(jinn.global_position)
	var st := "HEAVY" if heavy else "ATTACK"
	_boy_state(st, {"combo": combo, "t": 0.0, "windup_frac": 0.25, "active_frac": 0.45})
	var f := Combat.flat(jinn.global_position - p.global_position).normalized()
	_move_boy(p.global_position + f * lunge, dur * 0.45)
	var tt := 0.0
	var hit := false
	while tt < dur:
		tt += get_process_delta_time()
		boy_info["t"] = clampf(tt / dur, 0.0, 1.0)
		if not hit and tt / dur >= 0.3:
			hit = true
			_hit(1.6 if heavy else 1.0)
		await get_tree().process_frame


func _hit(power: float) -> void:
	var at := jinn.global_position + Vector3.UP * 1.4
	Fx.burst(self, at, Color(0.03, 0.03, 0.04, 0.9), 0.6 * power, 0.35)
	Fx.burst(self, at, Color(1.0, 0.6, 0.3, 0.6), 0.25 * power, 0.15)
	Juice.play("hit", at, 1.0 / power)
	_jinn_state("HITSTUN")
	var back := Combat.flat(jinn.global_position - p.global_position).normalized()
	_move_jinn(jinn.global_position + back * 0.45 * power, 0.25)
	# hitstop: the world holds for a few frames (real time)
	Engine.time_scale = 0.05
	await get_tree().create_timer(0.06 * power, true, false, true).timeout
	Engine.time_scale = 1.0


func _boy_roll(dir: Vector3, dist: float = 3.0) -> void:
	_face_boy(p.global_position + dir)
	_boy_state("DODGE")
	Juice.play("dodge", p.global_position)
	_move_boy(p.global_position + dir.normalized() * dist, 0.6)
	await _wait(0.65)
	_boy_state("MOVE")


func _jinn_throw(at: Vector3) -> void:
	_face_jinn(p.global_position)
	jinn_lock = true
	jinn._play("ThrowR", 0.08, 1.3)
	await _wait(0.5)
	var hand := jinn.global_position + Vector3.UP * 1.9 + Combat.flat(p.global_position - jinn.global_position).normalized() * 0.5
	Fireball.spawn(self, hand, (at + Vector3.UP * 0.3 - hand).normalized(), {}, null)
	Juice.play("fire", hand)
	await _wait(0.35)
	jinn_lock = false
	_jinn_state("MOVE")


## Duel framing from the pond side (no palm trunks between the lens and the
## fight): the camera swings within +-60 deg of the open water.
func _duel_shot(dist: float, height: float, swing: float) -> void:
	var el := [0.0]
	var side0 := fwd.cross(Vector3.UP).normalized()
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var b := p.global_position
		var jn := jinn.global_position
		var mid := (b + jn) * 0.5
		var a: float = clampf(0.9 + swing * el[0], -1.05, 1.05) if swing >= 0.0 else clampf(-0.9 + swing * el[0], -1.05, 1.05)
		var off := (fwd * cos(a) + side0 * sin(a)) * dist
		var at := mid + off
		at.y = maxf(t.height(at.x, at.z), mid.y) + height
		return [at, mid + Vector3.UP * 1.1]


func _fight_scene() -> void:
	var side := fwd.cross(Vector3.UP).normalized()
	# he lowers the flute, stands and draws
	_tween_val(self, "flute_k", 0.0, 0.3)
	await _wait(0.3)
	_tween_val(self, "seat_k", 0.0, 0.7)
	_shot = func() -> Array:
		var b := p.global_position
		return [b - fwd * 2.6 - side * 1.2 + Vector3.UP * 1.2, b + fwd * 3.0 + Vector3.UP * 1.3]
	await _wait(0.7)
	bm._ik.active = false
	boy_lock = true
	bm._play("WeaponChange_back", 0.1, 1.2)
	await _wait(0.4)
	bm.set_armed(true, true)
	Juice.play("swing", p.global_position, 0.8)
	await _wait(0.5)
	boy_lock = false
	_boy_state("GUARD")
	# it glides across the water
	_jinn_state("MOVE", {"move": 0.5})
	_move_jinn(seat + fwd * 5.5, 1.8, Tween.EASE_IN_OUT)
	_duel_shot(6.5, 1.8, 0.12)
	await _wait(1.8)
	_jinn_state("MOVE")
	_boy_state("MOVE")
	# fireball: he rolls aside
	await _jinn_throw(p.global_position)
	await _wait(0.15)
	await _boy_roll(side, 2.8)
	await _wait(0.5)
	# a second: he rolls in under it, closing the distance
	_duel_shot(5.5, 1.5, -0.15)
	await _jinn_throw(p.global_position)
	await _wait(0.1)
	await _boy_roll(Combat.flat(jinn.global_position - p.global_position) - side * 1.5, 3.0)
	# full combo
	await _boy_attack(0, 0.55)
	await _boy_attack(1, 0.55)
	await _boy_attack(2, 0.75, 0.7)
	_boy_state("MOVE")
	# it answers: a swipe; he parries it
	_jinn_state("ATTACK", {"combo": 1, "t": 0.0, "windup_frac": 0.35, "active_frac": 0.5})
	_face_jinn(p.global_position)
	var tt := 0.0
	_boy_state("GUARD")
	while tt < 0.6:
		tt += get_process_delta_time()
		jinn_info["t"] = clampf(tt / 0.9, 0.0, 1.0)
		await get_tree().process_frame
	boy_lock = true
	bm._play("GuardParry", 0.05, 1.3)
	Juice.play("parry", p.global_position)
	Fx.burst(self, p.global_position + Vector3.UP * 1.2 + Combat.flat(jinn.global_position - p.global_position).normalized() * 0.6, Color(1.0, 0.9, 0.6, 0.9), 0.4, 0.2)
	jinn_lock = true
	jinn._play("Parried", 0.05, 1.0)
	await _wait(0.45)
	boy_lock = false
	jinn_lock = false
	_jinn_state("HITSTUN")
	# the riposte: a charged blow
	_duel_shot(4.2, 1.0, 0.3)
	_boy_state("HEAVY_CHARGE")
	await _wait(0.8)
	await _boy_attack(0, 0.8, 0.6, true)
	_boy_state("MOVE")
	_jinn_state("MOVE")
	await _wait(0.3)
	# it backs off and throws close: he rolls through, behind it
	_move_jinn(jinn.global_position + Combat.flat(jinn.global_position - p.global_position).normalized() * 2.5, 0.5)
	await _wait(0.5)
	await _jinn_throw(p.global_position)
	await _boy_roll(Combat.flat(jinn.global_position - p.global_position).normalized() + side * 0.4, 3.2)
	# a leaping blow, a spin, and the last one in slow motion
	_duel_shot(5.0, 2.2, 0.25)
	boy_lock = true
	_face_boy(jinn.global_position)
	bm._play("HeavyJumpAttack", 0.08, 1.2)
	_move_boy(p.global_position + Combat.flat(jinn.global_position - p.global_position).normalized() * 1.2, 0.5)
	await _wait(0.55)
	_hit(1.3)
	await _wait(0.35)
	boy_lock = false
	await _boy_attack(2, 0.7, 0.4)
	_boy_state("HEAVY_CHARGE")
	await _wait(0.6)
	var low := func() -> Array:
		var b := p.global_position
		var jn := jinn.global_position
		var axis := Combat.flat(jn - b).normalized()
		var sd := axis.cross(Vector3.UP).normalized()
		return [b - axis * 1.6 + sd * 1.4 + Vector3.UP * 0.6, jn + Vector3.UP * 1.5]
	_shot = low
	Engine.time_scale = 0.35
	await _boy_attack(0, 0.85, 0.5, true)
	Engine.time_scale = 1.0
	# it falls apart into ink
	_jinn_state("DEAD")
	_boy_state("MOVE")
	await _wait(0.6)
	jinn.ribbons.gamma = 26.0
	jinn.ribbons.wind = fwd * 2.5 + Vector3.UP * 0.6
	_tween_method(jinn.set_form, 1.0, 0.0, 2.2)
	_tween_method(jinn.set_eye_glow, 1.0, 0.0, 1.6)
	_tween_val(self, "eye_flare_k", 0.0, 1.6)
	_duel_shot(5.5, 1.6, 0.08)
	await _wait(2.4)
	jinn.visible = false


# --- 6. back to the water, back to the flute ---------------------------------------

func _return_to_play() -> void:
	var side := fwd.cross(Vector3.UP).normalized()
	boy_lock = true
	bm._play("WeaponChange_back", 0.1, 1.0)
	await _wait(0.55)
	bm.set_armed(false, true)
	await _wait(0.4)
	boy_lock = false
	# walk back to his place by the pond
	_face_boy(seat)
	_boy_state("MOVE", {"move": 0.3})
	var dur := maxf(1.0, p.global_position.distance_to(seat) / 1.3)
	var tw := create_tween()
	tw.tween_property(p, "global_position", seat, dur)
	_shot = func() -> Array:
		var b := p.global_position
		return [b + side * 3.5 - fwd * 0.8 + Vector3.UP * 1.4, b + Vector3.UP * 1.0]
	_tween_method(_fog_density, 0.85, 0.0, 5.0)
	_tween_val(Wind, "strength", 0.35, 4.0)
	_tween_val(Wind, "gust", 0.55, 4.0)
	_tween_val(j.env, "fog_depth_begin", 25.0, 5.0)
	_tween_val(j.env, "fog_depth_end", 420.0, 5.0)
	await _wait(dur)
	p.rotation.y = Combat.yaw_for(fwd)
	_boy_state("MOVE")
	_tween_val(self, "seat_k", 1.0, 1.0)
	await _wait(1.0)
	_tween_val(self, "flute_k", 1.0, 0.5)
	await _wait(0.5)
	music.volume_db = -4.0
	music.play()
	# pull back and up: the boy small by the water, the sun going down
	var p0 := cam.global_position
	var l0 := seat + Vector3.UP * 0.8
	var p1 := seat - fwd * 9.0 + side * 4.0 + Vector3.UP * 5.0
	var l1 := oc + fwd * 6.0 + Vector3.UP * 1.5
	var el := [0.0]
	_shot = func() -> Array:
		el[0] += get_process_delta_time()
		var k := smoothstep(0.0, 1.0, clampf(el[0] / 8.0, 0.0, 1.0))
		return [p0.lerp(p1, k), l0.lerp(l1, k)]
	await _wait(6.5)
	await _fade(1.0, 1.5)

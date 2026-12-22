extends Node
## Photographs and films the hero in the Tevragh Zeina level, in the light the game has.
## Stills:
##   godot --path . --rendering-method forward_plus --fixed-fps 60 res://tools/scavenger/street.tscn -- out=/tmp/st [shots=0,1,2]
## Clips, one jpg a frame (out_0001.jpg ...), moved by his own controls:
##   godot --path . --rendering-method forward_plus --fixed-fps 30 res://tools/scavenger/street.tscn -- film=run out=/tmp/run [every=10]
const Film := preload("res://tools/scavenger/film.gd")
## [where he stands, his yaw, what he does, seconds of it, camera from him (right, up, front), look height, fov]; an empty camera: the game's own
const SHOTS := [
	[Vector3(1.0, 0.0, -22.0), 0.0, "idle", 1.6, Vector3(-1.35, 1.25, 3.1), 0.98, 36.0],
	[Vector3(4.0, 0.0, -30.0), PI, "aim", 1.0, Vector3.ZERO, 0.0, 0.0],
	[Vector3(6.0, 0.0, -22.5), 0.0, "idle", 1.6, Vector3(-0.62, 1.62, 1.15), 1.52, 36.0],
	[Vector3(1.0, 0.0, -21.5), 0.0, "run", 1.1, Vector3(-1.9, 0.85, 3.1), 0.95, 40.0],
	[Vector3(4.0, 0.0, -30.0), PI, "run", 1.2, Vector3.ZERO, 0.0, 0.0],
	[Vector3(1.0, 0.0, -21.0), 0.0, "crouch", 1.6, Vector3(-1.9, 0.95, 2.2), 0.62, 38.0],
	[Vector3(1.0, 0.0, -21.0), 0.0, "aim", 1.2, Vector3(-1.5, 1.35, 2.5), 1.18, 36.0],
	[Vector3(1.0, 0.0, -22.0), 0.0, "idle", 1.6, Vector3(1.6, 1.5, -2.6), 1.05, 38.0],
]
## where, yaw, "lead" (steps before the camera rolls), "do" (film.gd's steps, seconds), "cam": "still" stands in the street,
## "with" goes along with him, "orbit" goes once round him, "game" is the game's own; from -> to over the clip as (right, up, front) of his start
const CLIPS := {
	"arrive": {"at": Vector3(1.0, 0, -20.0), "yaw": 0.0, "lead": "idle:0.5,walk:0.8", "do": "walk:4.0", "cam": "still", "from": Vector3(-1.3, 1.0, 9.0), "to": Vector3(-0.95, 1.4, 8.5), "look": [0.95, 1.25], "fov": [34.0, 36.0]},
	"portrait": {"at": Vector3(6.0, 0, -22.5), "yaw": 0.0, "lead": "walk:0.6,idle:1.2", "do": "idle:3.6", "cam": "with", "from": Vector3(-0.95, 1.62, 1.75), "to": Vector3(-0.55, 1.64, 1.2), "look": [1.45, 1.55], "fov": [36.0, 33.0]},
	"orbit": {"at": Vector3(1.0, 0, -22.0), "yaw": 0.0, "lead": "idle:1.6", "do": "idle:6.4", "cam": "orbit", "from": Vector3(-0.9, 1.4, 3.15), "to": Vector3(-0.9, 1.4, 3.15), "look": [0.96, 0.96], "fov": [36.0, 36.0]},
	"run": {"at": Vector3(2.0, 0, -18.0), "yaw": 0.0, "lead": "idle:0.4,run:0.8", "do": "run:3.2", "cam": "with", "from": Vector3(-2.9, 0.95, 1.9), "to": Vector3(-2.3, 1.1, 2.9), "look": [0.95, 1.0], "fov": [38.0, 38.0]},
	"game": {"at": Vector3(4.0, 0, -30.5), "yaw": PI, "lead": "idle:0.5", "do": "idle:0.3,run:2.1,aim:1.8", "cam": "game"},
	"climb": {"at": Vector3(3.4, 0, -11.0), "yaw": PI, "lead": "idle:0.4", "do": "run:0.85,jump:1.2,jump:1.7,walk:0.5,jump:1.4,jump:1.5,idle:1.3", "cam": "still", "from": Vector3(6.0, 1.6, 0.9), "to": Vector3(5.0, 5.3, 0.4), "look": [1.0, 0.95], "fov": [38.0, 31.0]},
	"pack": {"at": Vector3(1.0, 0, -29.0), "yaw": PI, "lead": "idle:0.4,walk:0.8", "do": "walk:3.2", "cam": "with", "from": Vector3(1.5, 1.35, -2.7), "to": Vector3(-0.9, 1.5, -2.5), "look": [1.05, 1.15], "fov": [36.0, 34.0]},
	"strafe": {"at": Vector3(4.0, 0, -22.0), "yaw": 0.0, "lead": "aim:0.9", "do": "aim:0.4,left:1.4,right:1.5", "cam": "with", "from": Vector3(-1.7, 1.3, 2.9), "to": Vector3(-1.5, 1.35, 2.7), "look": [1.1, 1.1], "fov": [38.0, 38.0]},
	"crouch": {"at": Vector3(0.0, 0, -20.0), "yaw": 0.0, "lead": "idle:0.6", "do": "crouch:1.0,crouchwalk:2.4", "cam": "with", "from": Vector3(-2.4, 0.95, 2.0), "to": Vector3(-2.6, 0.9, 1.2), "look": [0.75, 0.62], "fov": [38.0, 38.0]},
	"roll": {"at": Vector3(1.0, 0, -17.0), "yaw": 0.0, "lead": "idle:0.4,run:0.8", "do": "run:0.4,roll:2.2", "cam": "with", "from": Vector3(-3.4, 1.0, 0.8), "to": Vector3(-3.2, 1.0, 1.4), "look": [0.75, 0.85], "fov": [38.0, 38.0]},
	"vault": {"at": Vector3(5.9, 0, -18.4), "yaw": PI, "lead": "idle:0.5,run:0.7", "do": "run:0.42,jump:2.2", "cam": "still", "from": Vector3(4.2, 1.75, 4.6), "to": Vector3(3.9, 1.85, 6.6), "look": [1.0, 1.0], "fov": [42.0, 42.0]},
	"prone": {"at": Vector3(1.0, 0, -22.0), "yaw": 0.0, "lead": "idle:0.6", "do": "idle:0.2,prone:2.2,crawl:2.6", "cam": "with", "from": Vector3(-2.3, 0.85, 2.6), "to": Vector3(-2.2, 0.6, 1.9), "look": [0.7, 0.28], "fov": [40.0, 40.0]},
}
var s: Node
var h: ShooterHero
var eye: Camera3D
var arg := {}


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var p := a.split("=")
		arg[p[0]] = p[1] if p.size() > 1 else "1"
	RenderingServer.render_loop_enabled = false
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	get_viewport().msaa_3d = Viewport.MSAA_2X
	print("STREET loaded %d s" % (Time.get_ticks_msec() / 1000))
	for c in s.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	if arg.has("film"):
		for n in String(arg["film"]).split(","):
			await _clip(n)
	else:
		await _stills()
	get_tree().quit()


func _place(at: Vector3, yaw: float) -> void:
	h.state = "MOVE"
	h.velocity = Vector3.ZERO
	h.ctl["move"] = Vector2.ZERO
	h.ctl["aim"] = false
	h.global_position = at + Vector3.UP * 0.05
	h.rotation.y = yaw
	h._face_yaw = yaw
	s.cam.target = h.model
	s.cam.yaw = yaw
	s.cam.pitch = -0.05


func _own_eye(on: bool) -> void:
	if on and eye == null:
		eye = Camera3D.new()
		eye.near = 0.03
		add_child(eye)
	elif not on and eye:
		eye.queue_free()
		eye = null
	if not on:
		(s.cam.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()


## Runs film.gd's steps; each_frame is called once for every frame he is in.
func _act(steps: String, each_frame: Callable) -> void:
	for st in steps.split(",", false):
		var p := st.split(":")
		var q: Array = Film.STEPS[p[0]]
		var n := int(round(float(p[1]) * Engine.physics_ticks_per_second * 0.5))          # 30 frames a second, two steps of physics each
		var held := maxi(int(float(q[3]) * 30.0), 1)
		for i in n:
			h.ctl["move"] = q[0]
			h.ctl["aim"] = q[1]
			for k: String in q[2]:
				h.ctl[k] = q[2][k] if i < held else (Vector2.ZERO if q[2][k] is Vector2 else false)
			await get_tree().process_frame
			await each_frame.call()


func _clip(n: String) -> void:
	var c: Dictionary = CLIPS[n]
	RenderingServer.render_loop_enabled = false
	_place(c["at"], c["yaw"])
	for i in 20:
		await get_tree().process_frame
	h.ctl["move"] = Vector2(0, 1)                                    # a few steps, so that he faces that way
	for i in 14:
		await get_tree().process_frame
	h.ctl["move"] = Vector2.ZERO
	for i in 24:
		await get_tree().process_frame
	h.global_position = c["at"] + Vector3.UP * 0.02
	await _act(c.get("lead", ""), func() -> void: pass)
	var fwd := Vector3.FORWARD.rotated(Vector3.UP, c["yaw"])
	var right := fwd.cross(Vector3.UP)
	var start := h.global_position
	var total := 0.0
	for st in String(c["do"]).split(","):
		total += float(st.split(":")[1])
	_own_eye(c["cam"] != "game")
	var every := int(arg.get("every", "1"))
	var count := [0, 0]
	var t0 := Time.get_ticks_msec()
	var shoot := func() -> void:
		count[0] += 1
		if c["cam"] != "game":
			var t := clampf(count[0] / (total * 30.0), 0.0, 1.0)
			t = t * t * (3.0 - 2.0 * t)
			var o: Vector3 = (c["from"] as Vector3).lerp(c["to"], t)
			if c["cam"] == "orbit":
				var round := TAU * clampf(count[0] / (total * 30.0), 0.0, 1.0)
				o = Vector3((c["from"] as Vector3).x, 0, (c["from"] as Vector3).z).rotated(Vector3.UP, round) + Vector3.UP * (c["from"] as Vector3).y
			var base := start if c["cam"] == "still" else h.global_position
			eye.fov = lerpf(c["fov"][0], c["fov"][1], t)
			eye.global_position = base + right * o.x + Vector3.UP * o.y + fwd * o.z
			eye.look_at(h.global_position + Vector3.UP * lerpf(c["look"][0], c["look"][1], t))
			eye.make_current()
		if count[0] % every != 0:
			return
		RenderingServer.render_loop_enabled = true
		await RenderingServer.frame_post_draw
		count[1] += 1
		get_viewport().get_texture().get_image().save_jpg("%s_%04d.jpg" % [arg.get("out", "/tmp/clip"), count[1]] if not String(arg["film"]).contains(",") else "%s_%s_%04d.jpg" % [arg.get("out", "/tmp/clip"), n, count[1]], 0.95)
		RenderingServer.render_loop_enabled = false
	await _act(c["do"], shoot)
	print("CLIP %s %d frames, %.1f s each, he went %.1f m" % [n, count[1], (Time.get_ticks_msec() - t0) / 1000.0 / maxi(count[1], 1), h.global_position.distance_to(start)])
	if h.get("stance") != null:
		print("stance ", h.get("stance"))
	h.ctl["drop"] = false
	await _act("idle:1.0", func() -> void: pass)


func _stills() -> void:
	for n in String(arg.get("shots", "0,1,2,3,4,5,6,7")).split(","):
		var q: Array = SHOTS[int(n)]
		_place(q[0], q[1])
		await _frames(10)
		h.ctl["move"] = Vector2(0, 1)                               # a few steps, so that he faces that way
		await _frames(45)
		h.ctl["move"] = Vector2.ZERO
		await _frames(40)
		if q[2] == "crouch":
			h.ctl["drop"] = true
			await _frames(6)
			h.ctl["drop"] = false
		h.ctl["move"] = Vector2(0, 1) if q[2] == "run" else Vector2.ZERO
		h.ctl["aim"] = q[2] == "aim"
		await _frames(int(float(q[3]) * 60.0))
		_own_eye(q[4] != Vector3.ZERO)
		if q[4] != Vector3.ZERO:
			var sk := h.model.skel                                      # from where he really faces
			var f := sk.global_basis * (sk.get_bone_global_pose(sk.find_bone("Hips")).basis * sk.get_bone_global_rest(sk.find_bone("Hips")).basis.inverse() * Vector3.BACK)
			f = Vector3(f.x, 0.0, f.z).normalized()
			var r := f.cross(Vector3.UP)
			eye.fov = q[6]
			var at := h.global_position
			eye.global_position = at + r * q[4].x + Vector3.UP * q[4].y + f * q[4].z
			eye.look_at(at + Vector3.UP * float(q[5]))
			eye.make_current()
		h.set_physics_process(false)
		RenderingServer.render_loop_enabled = true
		for i in int(arg.get("settle", "3")):
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_jpg("%s_%s.jpg" % [arg.get("out", "/tmp/st"), n], 0.95)
		print("STREET %s %d s" % [n, Time.get_ticks_msec() / 1000])
		RenderingServer.render_loop_enabled = false
		h.set_physics_process(true)
		if q[2] == "crouch":
			h.ctl["drop"] = true
			await _frames(6)
			h.ctl["drop"] = false
			await _frames(40)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

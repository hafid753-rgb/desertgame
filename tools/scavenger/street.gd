extends Node
## Photographs the hero in the Tevragh Zeina level, in the light the game has.
##   godot --path . --rendering-method forward_plus --fixed-fps 60 res://tools/scavenger/street.tscn -- out=/tmp/st [shots=0,1,2]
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
var s: Node
var h: ShooterHero
var eye: Camera3D


func _process(_d: float) -> void:
	if eye:
		eye.make_current()


func _ready() -> void:
	var arg := {}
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
	for n in String(arg.get("shots", "0,1,2,3,4,5,6,7")).split(","):
		var q: Array = SHOTS[int(n)]
		h.state = "MOVE"
		h.velocity = Vector3.ZERO
		h.ctl["move"] = Vector2.ZERO
		h.ctl["aim"] = false
		h.global_position = (q[0] as Vector3) + Vector3.UP * 0.05
		h.rotation.y = q[1]
		h._face_yaw = q[1]
		s.cam.target = h.model
		s.cam.yaw = q[1]
		s.cam.pitch = -0.05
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
		if q[4] != Vector3.ZERO:
			var sk := h.model.skel                                      # from where he really faces
			var f := sk.global_basis * (sk.get_bone_global_pose(sk.find_bone("Hips")).basis * sk.get_bone_global_rest(sk.find_bone("Hips")).basis.inverse() * Vector3.BACK)
			f = Vector3(f.x, 0.0, f.z).normalized()
			var r := f.cross(Vector3.UP)
			if eye == null:
				eye = Camera3D.new()
				eye.near = 0.03
				add_child(eye)
			eye.fov = q[6]
			var at := h.global_position
			eye.global_position = at + r * q[4].x + Vector3.UP * q[4].y + f * q[4].z
			eye.look_at(at + Vector3.UP * float(q[5]))
			eye.make_current()
		elif eye:
			eye.queue_free()
			eye = null
			(s.cam.find_children("*", "Camera3D", true, false)[0] as Camera3D).make_current()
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
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

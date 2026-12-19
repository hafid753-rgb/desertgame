extends Node
## North character reveal: on Tevragh Zeina's forecourt in the owner's
## late-afternoon grade. Push-in, orbit, face close-up, raise and fire, pull
## back. Its own camera with depth of field; the gameplay camera only sets
## where he aims.
##   godot --path . --resolution 1280x720 --fixed-fps 30 --write-movie /tmp/reveal.avi res://tools/reveal_reel.tscn
## -- stills: a frame from each shot to /tmp/reveal_still_<n>.jpg
var s: Node
var h: ShooterHero
var cam := Camera3D.new()
var attrs := CameraAttributesPractical.new()
var base := Vector3.ZERO
var stills := OS.get_cmdline_user_args().has("stills")


func _ready() -> void:
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	h = s.hero
	h.autopilot = true
	for r in s.raiders:
		r.set_physics_process(false)
		r.visible = false
	s.shud.visible = false
	for c in s.shud.get_children():
		if c is CanvasItem:
			c.visible = false
	# on the forecourt, the hotel behind him; he faces the avenue (-z)
	base = Vector3(2.0, 0.0, -17.0)
	base.y = s.district.height_at(base.x, base.z)
	h.global_position = base + Vector3.UP * 0.05
	h.rotation.y = 0.0         # (yaw 0 faces -z, toward the avenue and the camera)
	h._face_yaw = 0.0
	s.cam.yaw = 0.0
	# the offset root keeps the visual yaw he spawned with: turn it too
	if h.model.core:
		h.model.core.resume(0.0)
	h.model.rotation.y = 0.0
	add_child(cam)
	cam.fov = 38.0
	cam.attributes = attrs
	attrs.dof_blur_far_enabled = false   # (blurred the whole frame under llvmpipe)
	attrs.dof_blur_amount = 0.08
	cam.current = true
	await _hold(0.6, _shot.bind(0, h.global_position))
	await _run()
	get_tree().quit()


func _look(from: Vector3, at_h: float, fov := 38.0) -> void:
	var at := h.global_position + Vector3.UP * at_h
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	cam.fov = fov
	var d := from.distance_to(at)
	attrs.dof_blur_far_distance = d + 2.5
	attrs.dof_blur_far_transition = 6.0


## Run `shot(u)` each physics frame for `secs`, u from 0 to 1.
func _hold(secs: float, shot: Callable, still := -1) -> void:
	var n := int(secs * Engine.physics_ticks_per_second)
	for i in n:
		var u := float(i) / maxf(1.0, n - 1)
		shot.call(u)
		if still >= 0 and i == n / 2 and stills:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg("/tmp/reveal_still_%d.jpg" % still, 0.9)
		await get_tree().physics_frame


func _ease(u: float) -> float:
	return u * u * (3.0 - 2.0 * u)


## One camera move per shot number, u from 0 to 1 through the shot.
func _shot(u: float, n: int, p: Vector3) -> void:
	var e := _ease(u)
	match n:
		0:      # 1. push in from a wide three-quarter, the hotel behind
			_look(p + Vector3(3.0, 1.2, -9.0).lerp(Vector3(1.1, 1.45, -3.6), e), lerpf(1.2, 1.35, e))
		1:      # 2. orbit round him, 200 degrees
			var a := lerpf(-0.3, 3.2, e)
			_look(p + Vector3(sin(a) * 2.6, 1.5, -cos(a) * 2.6), 1.3, 36.0)
		2:      # 3. the face: low, pushing in
			var sk: Skeleton3D = h.model.skel
			var hp: Vector3 = (sk.global_transform * sk.get_bone_global_pose(sk.find_bone("Head"))).origin
			var from := hp + Vector3(0.35, -0.12, -1.6).lerp(Vector3(0.18, -0.05, -0.85), e)
			cam.global_position = from
			cam.look_at(hp + Vector3.UP * 0.03, Vector3.UP)
			cam.fov = 30.0
			attrs.dof_blur_far_distance = from.distance_to(hp) + 0.6
			attrs.dof_blur_far_transition = 2.0
		3:      # 4. raising the rifle
			_look(p + Vector3(-2.2, 1.35, -2.6).lerp(Vector3(-1.8, 1.4, -2.2), u), 1.4, 34.0)
		4:      # 4b. firing, held
			_look(p + Vector3(-1.8, 1.4, -2.2), 1.4, 34.0)
		5:      # 5. pull back low and wide (the title goes over this)
			_look(p + Vector3(0.6, 0.45, -3.0).lerp(Vector3(2.5, 0.7, -11.0), e), lerpf(1.2, 1.6, e), lerpf(40.0, 46.0, e))


func _run() -> void:
	var p := h.global_position
	await _hold(4.5, _shot.bind(0, p), 0)
	await _hold(5.0, _shot.bind(1, p), 1)
	await _hold(3.5, _shot.bind(2, p), 2)
	# he raises the rifle (aiming frame-left) and fires a short burst
	s.cam.yaw = 0.45           # aims down the avenue, frame-left
	h.ctl["aim"] = true
	await _hold(1.4, _shot.bind(3, p))
	h.ctl["fire"] = true
	await _hold(0.7, _shot.bind(4, p), 3)
	h.ctl["fire"] = false
	await _hold(0.8, _shot.bind(4, p))
	h.ctl["aim"] = false
	await _hold(5.0, _shot.bind(5, p), 4)

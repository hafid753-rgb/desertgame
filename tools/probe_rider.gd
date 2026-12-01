extends Node
## Rider dynamics probe: a BoyModel on a kinematic body is driven through a
## scripted board motion (cruise, thrust, hard carve, air, landing, brake);
## prints the body state and saves side-view shots at each beat.
##   godot --path . res://tools/probe_rider.tscn   (shots in user://shots/rider_*.png)

var body: CharacterBody3D
var m: BoyModel
var cam: Camera3D
var t := 0.0
var speed := 4.0
var yaw := 0.0
var vy := 0.0
var shots := {0.9: "cruise", 1.12: "thrust_kick", 1.6: "thrust_lean", 2.6: "carve", 3.15: "air", 3.32: "landing", 4.3: "brake"}
var done := {}


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-45), deg_to_rad(30), 0)
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.86, 0.78, 0.68)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.7, 0.66)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	body = CharacterBody3D.new()
	add_child(body)
	m = BoyModel.new()
	body.add_child(m)
	m.build()
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true


func _physics_process(delta: float) -> void:
	t += delta
	var acc := 0.0
	var turn := 0.0
	var brake := 0.0
	if t > 1.0 and t < 1.9:
		acc = 6.0                      # hard thrust
	elif t > 2.1 and t < 2.9:
		turn = 1.4                     # hard carve (rad/s)
	elif t > 3.9:
		acc = -5.0                     # brake
		brake = 1.0
	if absf(t - 3.0) < 0.01:
		vy = 3.5                       # crest launch
	if t > 3.0 and t < 3.3:
		vy -= 9.8 * delta
	else:
		vy = 0.0 if t < 2.99 or t > 3.3 else vy
	if t >= 3.3 and t < 3.3 + delta:
		vy = -3.0                      # touchdown frame
	elif t > 3.3 + delta:
		vy = 0.0
	speed = maxf(1.0, speed + acc * delta)
	yaw += turn * delta
	body.rotation.y = yaw
	var fwd := -body.global_basis.z
	body.velocity = fwd * speed + Vector3(0, vy, 0)
	body.global_position += body.velocity * delta
	m.surf_brake = brake
	m.surf_crouch = 0.3 + 0.3 * brake
	m.animate(delta, {"state": "SURF", "move": 0.0})
	# side view: camera to the boy's right, level
	var right := body.global_basis.x
	if OS.has_environment("RIDER_CLOSE"):
		# low, close, three-quarter from the front: feet on the blade
		var fwd2 := -body.global_basis.z
		cam.global_position = body.global_position + right * 1.0 + fwd2 * 0.9 + Vector3(0, 0.55, 0)
		cam.look_at(body.global_position + Vector3(0, 0.15, 0))
	else:
		cam.global_position = body.global_position + right * 3.4 + Vector3(0, 1.0, 0)
		cam.look_at(body.global_position + Vector3(0, 0.8, 0))
	for k in shots:
		if t >= k and not done.has(k):
			done[k] = true
			print("RIDER %-12s %s" % [shots[k], str(m.rider_debug)])
			_shot("rider_" + shots[k])
	if t > 4.6:
		get_tree().quit()


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)

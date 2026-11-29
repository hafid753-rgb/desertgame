extends Node
## Headless probe: climb a house of the living ksar, then hover-surf a face.
##   godot --headless --path . res://tools/probe_climb_hover.tscn

func _ready() -> void:
	var j: Node3D = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _f(10)
	j.director.enabled = false
	var p: Player = j.player
	var t = j.terrain
	var best := {}
	for hh in (t.layout["ksars"][1]["houses"] as Array):
		if not bool(hh.get("fallen", false)) and (best.is_empty() or float(hh["h"]) > float(best["h"])):
			best = hh
	var hx := float(best["x"])
	var hz := float(best["z"]) + float(best["d"]) * 0.5 + 1.4
	p.reset_motion()
	p.global_position = Vector3(hx, t.height(hx, hz) + 0.3, hz)
	p.rotation.y = 0.0
	await _f(10)
	var y0 := p.global_position.y
	GameInput.touch_move = Vector2(0, -1.0)
	var states := {}
	for i in 330:
		await _f(1)
		states[p.state_name()] = true
	GameInput.touch_move = Vector2.ZERO
	print("PROBE climb states ", states.keys(), " rise ", snappedf(p.global_position.y - y0, 0.01), " house h ", best["h"])
	# hover
	p.reset_motion()
	var x := 25.0
	var z := 395.0
	p.global_position = Vector3(x, t.height(x, z) + 0.3, z)
	await _f(10)
	var n: Vector3 = t.normal_at(x, z)
	p.ground_vel = Vector3(n.x, 0, n.z).normalized() * 4.0
	p._toggle_sword_surf()
	var max_ride := 0.0
	var min_ride := 9.0
	for i in 240:
		await _f(1)
		if i > 30:
			max_ride = maxf(max_ride, p.surf.ride)
			min_ride = minf(min_ride, p.surf.ride)
	print("PROBE hover state ", p.state_name(), " ride ", snappedf(p.surf.ride, 0.01), " min ", snappedf(min_ride, 0.01),
		" max ", snappedf(max_ride, 0.01), " speed ", snappedf(p.surf.speed(), 0.1))
	get_tree().quit()


func _f(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

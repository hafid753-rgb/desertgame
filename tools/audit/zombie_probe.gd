extends Node
## Lets the zombies loose in the street and writes down what they do.
## godot --headless --fixed-fps 60 --path . res://tools/audit/zombie_probe.tscn -- [seconds=40] [shoot=8,9] [every=1] [zombies=2] [hero=x,z]
var s: Node
var t := 0.0


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with(k + "="):
			return a.substr(k.length() + 1)
	return d


func _ready() -> void:
	s = (load("res://game/shooter/zeina.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	s.hero.autopilot = true
	if _arg("hero", "") != "":
		var p := _arg("hero", "").split(",")
		s.hero.global_position = s._ground(Vector3(float(p[0]), 0, float(p[1]))) + Vector3.UP * 0.1
	var every := float(_arg("every", "1"))
	var until := float(_arg("seconds", "40"))
	var shots := Array(_arg("shoot", "").split(",", false)).map(func(x: String) -> float: return float(x))
	var next := 0.0
	var usec := 0
	var n := 0
	while t < until:
		await get_tree().physics_frame
		t += 1.0 / 60.0
		if not shots.is_empty() and t >= shots[0]:
			shots.pop_front()
			get_tree().call_group("zombies", "hear", s.hero.global_position)
			print("  %5.1f shot" % t)
		usec += int(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1e6)
		n += 1
		if t >= next:
			next += every
			for z: Zombie in s.zombies:
				print("  %5.1f %-6s %-6s ph%d %-7s det %.2f %s v %.2f yaw %4.0f/%4.0f d %5.1f near %.2f %s clip %s hp %.0f hero %.0f" % [t, z.who, Zombie.Mind.keys()[z.mind], z._phase, ["walk", "run", "sprint"][z.gait], z.detection, "sees" if z._sees else "    ",
					Vector2(z.velocity.x, z.velocity.z).length(), rad_to_deg(z._yaw), rad_to_deg(z.control_yaw), z.global_position.distance_to(s.hero.global_position), z.model.layer.near, z.global_position.snapped(Vector3.ONE * 0.1), z.model.stack.top_clip().right(34), z.health, s.hero.health])
	print("physics ", usec / maxi(n, 1), " us a step; memory ", OS.get_static_memory_usage() / 1048576, " MB")
	get_tree().quit()

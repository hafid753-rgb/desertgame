extends "res://tools/tech_demo.gd"
## Stills of the mud village and the fortress on its mesa (owner's drawings).

func _ready() -> void:
	j = (load("res://game/journey/journey.tscn") as PackedScene).instantiate()
	add_child(j)
	await _wait(0.3)
	p = j.player
	rig = j.camera_rig
	cam = rig.camera
	t = j.terrain
	j.hud.visible = false
	j.director.enabled = false
	j.day_night.paused = true
	j.day_night.skip_to(0.62)
	rig.set_process(false)
	var k0: Dictionary = t.layout["ksars"][0]
	var kc := Vector3(float(k0["center"][0]), 0, float(k0["center"][1]))
	var cc: Vector3 = j.world.citadel_center()
	p.global_position = _ground(kc.x + 60, kc.z - 60)
	var shots := [
		[_ground(kc.x - 18, kc.z - 42, 6.0), cc + Vector3(0, 8, 0)],
		[_ground(kc.x + 2, kc.z - 24, 9.0), _ground(kc.x - 6, kc.z, 1.0)],
		[_ground(cc.x + 30, cc.z - 40, 9.0), cc + Vector3(0, 12, 0)],
	]
	for sh in shots:
		cam.global_position = sh[0]
		cam.look_at(sh[1])
		await _wait(0.4)
	get_tree().quit()

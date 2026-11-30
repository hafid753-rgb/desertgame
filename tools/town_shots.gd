extends "res://tools/tech_demo.gd"
## Stills of the lowland ksar and its town (TownPlanner: OpenCastle's planner).
##   godot --path . --write-movie out.png --fixed-fps 10 res://tools/town_shots.tscn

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
	j.day_night.skip_to(0.64)
	rig.set_process(false)
	var tp: TownPlanner = j.world.town
	var kinds := {}
	for it in tp.items:
		kinds[it["kind"]] = int(kinds.get(it["kind"], 0)) + 1
	print("TOWN items=%s streets=%d plots=%d square=%s gate_n=%s" % [str(kinds), tp.streets.size(), tp.plots.size(), str(not tp.square.is_empty()), str(tp.ksar["gn"])])
	var c: Vector3 = j.world.town_center()
	var gn: Vector2 = tp.ksar["gn"]
	var g3 := Vector3(gn.x, 0, gn.y)
	var side := Vector3(-gn.y, 0, gn.x)
	var m := Vector3(tp.market.x, t.height(tp.market.x, tp.market.y), tp.market.y)
	p.global_position = _ground(c.x - 200, c.z)
	var shots := [
		[c + g3 * 120.0 + side * 60.0 + Vector3(0, 55, 0), (c + m) * 0.5],          # overview from the town side
		[m + g3 * 6.0 + side * 22.0 + Vector3(0, 7, 0), c + Vector3(0, 6, 0)],      # market toward the gate
		[c - g3 * 75.0 + side * 30.0 + Vector3(0, 14, 0), c + Vector3(0, 5, 0)],    # the ksar's back, the agadir
		[c + Vector3(0, 90, 1), c + g3 * 30.0],                                      # plan view
		[c + Vector3(4, 22, -30), c + Vector3(0, 0, 4)],                             # inside the walls
		[m + side * 3.0 + Vector3(0, 1.7, 0) - g3 * 4.0, m - g3 * 40.0 + Vector3(0, 3, 0)],   # in the street
	]
	for sh in shots:
		cam.global_position = sh[0]
		cam.look_at(sh[1])
		await _wait(0.5)
	get_tree().quit()

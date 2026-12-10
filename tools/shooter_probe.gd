extends Node
## Stills of the shooter hero (art checks; needs a display):
##   godot --path . --resolution 1280x720 res://tools/shooter_probe.tscn -- auto
var s: Node
var f := 0

func _ready() -> void:
	s = (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)

func _snap(n: String) -> void:
	get_viewport().get_texture().get_image().save_jpg("/tmp/s_%s.jpg" % n, 0.85)

func _side(h: Node3D, off: Vector3) -> void:
	s.cam.target = null
	s.cam.global_position = h.global_position + off
	s.cam.look_at(h.global_position + Vector3.UP * 1.2)

func _process(_d: float) -> void:
	if s.get("ready_for_play") != true:
		return
	f += 1
	var h = s.hero
	if f == 1:
		for r in s.raiders: r.set_physics_process(false)
	match f:
		20: _snap("relaxed")
		21: h.ctl["aim"] = true
		50: _snap("aim_back")
		51: _side(h, Vector3(-2.4, 1.3, 0.3))
		56: _snap("aim_side")
		57: _side(h, Vector3(1.6, 1.5, 1.8))
		62: _snap("aim_front")
		63: h.ctl["aim"] = false
		90: _snap("ready_front"); get_tree().quit()

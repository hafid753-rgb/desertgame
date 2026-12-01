extends Node3D
## Seated flute pose check: front, three-quarter and side views of the boy.

var boy: BoyModel
var fl: BoyFlute
var cam: Camera3D
var t := 0.0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.9, 0.7, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.55, 0.6)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, 0.5, 0)
	add_child(sun)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10, 10)
	g.mesh = pm
	add_child(g)
	boy = BoyModel.new()
	add_child(boy)
	boy.build()
	fl = BoyFlute.new()
	add_child(fl)
	fl.setup(boy)
	fl.seat_k = 1.0
	fl.flute_k = 1.0
	cam = Camera3D.new()
	cam.fov = 35
	add_child(cam)
	cam.current = true


func _process(delta: float) -> void:
	t += delta
	boy.animate(delta, {"state": "MOVE", "move": 0.0})
	boy.foot_plant = false
	var views := [Vector3(0, 0.75, -2.0), Vector3(1.4, 0.8, -1.4), Vector3(2.0, 0.75, 0.0)]
	var v: Vector3 = views[mini(int(t / 0.6), 2)]
	cam.position = v
	cam.look_at(Vector3(0, 0.6, 0))
	if t > 1.85:
		get_tree().quit()

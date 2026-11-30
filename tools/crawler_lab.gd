extends Node3D
## Ink crawler look check: stalking over sand, the crouch and the leap.

class Dummy extends Node3D:
	func _ready() -> void:
		add_to_group("player")
	func receive_attack(_a: Dictionary, _f: Node3D) -> String:
		return "hit"

var cam: Camera3D
var cr: InkCrawler
var dummy: Dummy
var t := 0.0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.95, 0.75, 0.55)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.48, 0.45)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.85, 0.65)
	sun.rotation = Vector3(-0.7, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var body := StaticBody3D.new()
	body.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(40, 1, 40)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	body.add_child(cs)
	# a rubble block to climb over
	var rb := CollisionShape3D.new()
	var rbs := BoxShape3D.new()
	rbs.size = Vector3(1.6, 0.35, 1.2)
	rb.shape = rbs
	rb.position = Vector3(0.3, 0.17, -1.6)
	body.add_child(rb)
	add_child(body)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.86, 0.6, 0.42)
	g.material_override = gm
	add_child(g)
	var rm := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = rbs.size
	rm.mesh = bm
	rm.position = rb.position
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.72, 0.48, 0.34)
	rm.material_override = rmat
	add_child(rm)
	dummy = Dummy.new()
	add_child(dummy)
	dummy.position = Vector3(0, 0, -9)
	cr = InkCrawler.new()
	add_child(cr)
	cr.position = Vector3(0, 0.4, 2.5)
	cam = Camera3D.new()
	cam.fov = 45
	add_child(cam)
	cam.current = true


func _process(delta: float) -> void:
	t += delta
	var a := 0.9 + t * 0.12
	var c := cr.global_position if is_instance_valid(cr) else Vector3.ZERO
	cam.global_position = c + Vector3(cos(a) * 3.0, 1.3, sin(a) * 3.0)
	cam.look_at(c + Vector3(0, 0.2, 0))
	if t > 7.5:
		get_tree().quit()

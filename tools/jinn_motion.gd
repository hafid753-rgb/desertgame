extends "res://tools/jinn_silhouettes.gd"
## Jinn prototypes in motion (owner review): Zawba'a swirling, the Nasnas
## crouching (landing shadow) and hopping between marks, the Ghul unfolding
## from a traveller, the 'Ifrit shimmering, the boy for scale.
##   godot --path . --write-movie jinn.avi --fixed-fps 30 res://tools/jinn_motion.tscn

var nas: NasnasProto
var ghul: GhulProto
var boy2: BoyModel
var cam2: Camera3D
var t := 0.0


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.98, 0.84, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.74, 0.55, 0.4)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.8, 0.55)
	sun.rotation = Vector3(deg_to_rad(-25), deg_to_rad(-40), 0)
	sun.shadow_enabled = true
	add_child(sun)
	RenderingServer.global_shader_parameter_set("paint_sun_dir", sun.global_transform.basis.z)
	RenderingServer.global_shader_parameter_set("paint_sun_col", Color(1.0, 0.8, 0.55))
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.86, 0.56, 0.38)
	g.material_override = gm
	add_child(g)
	grey_mat.albedo_color = Color(0.55, 0.5, 0.48)
	var z := ZawbaaBody.new()
	z.position = Vector3(-7, 0, -2)
	add_child(z)
	# the Nasnas greybox rides its behaviour node
	nas = NasnasProto.new()
	add_child(nas)
	nas.global_position = Vector3(-1.5, 0, 0)
	var holder := Node3D.new()
	nas.add_child(holder)
	var before := get_child_count()
	_nasnas(Vector3.ZERO)
	for c in get_children().slice(before):
		remove_child(c)
		holder.add_child(c)
	ghul = GhulProto.new()
	add_child(ghul)
	ghul.position = Vector3(5, 0, 0)
	_ifrit(Vector3(2.0, 0, -4.5))
	boy2 = BoyModel.new()
	add_child(boy2)
	boy2.build()
	boy2.position = Vector3(1.6, 0, 2.0)
	boy2.rotation.y = PI
	cam2 = Camera3D.new()
	cam2.fov = 50
	add_child(cam2)
	cam2.current = true
	_run()


func _run() -> void:
	await get_tree().create_timer(1.0).timeout
	nas.hop_to(Vector3(1.5, 0, -1.0))
	await get_tree().create_timer(2.6).timeout
	ghul.unfold()
	await get_tree().create_timer(1.2).timeout
	nas.hop_to(Vector3(-2.0, 0, 0.5))
	await get_tree().create_timer(3.5).timeout
	get_tree().quit()


func _process(delta: float) -> void:
	t += delta
	boy2.animate(delta, {"state": "MOVE", "move": 0.0})
	var a := 0.35 + t * 0.06
	cam2.position = Vector3(sin(a) * 15.0, 3.0, cos(a) * 15.0)
	cam2.look_at(Vector3(0, 1.8, -0.5))

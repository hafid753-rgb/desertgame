extends Node3D
## Jinn that emulate the boy (owner review): the Nasnas (half of him) hops
## with its landing shadow as the telegraph, the Ghul walks in as a traveller
## and stretches to 2.8 m, the 'Ifrit (his shape in smokeless fire) throws
## the new blackbody fireballs. Dusk light (melancholy tone).
##   godot --path . --write-movie kin.avi --fixed-fps 30 res://tools/kin_review.tscn

var boy: BoyModel
var nas_body: Node3D
var nas: KinModel
var ghul: KinModel
var ifrit: KinModel
var cam: Camera3D
var t := 0.0
var _ifrit_state := "MOVE"
var _ifrit_t := 0.0
var _ghul_walk := true


func _kin(kind: int) -> KinModel:
	var k := KinModel.new()
	add_child(k)
	k.build({"kind": kind})
	return k


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.93, 0.66, 0.5)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.5, 0.42, 0.52)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.62, 0.48)
	env.fog_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.7, 0.45)
	sun.light_energy = 1.1
	sun.rotation = Vector3(deg_to_rad(-14), deg_to_rad(-55), 0)
	sun.shadow_enabled = true
	add_child(sun)
	RenderingServer.global_shader_parameter_set("paint_sun_dir", sun.global_transform.basis.z)
	RenderingServer.global_shader_parameter_set("paint_sun_col", sun.light_color)
	# sand floor (collides on the world layer: fireballs burst on it)
	var body := StaticBody3D.new()
	body.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(120, 1, 120)
	cs.shape = bs
	cs.position = Vector3(0, -0.5, 0)
	body.add_child(cs)
	add_child(body)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.86, 0.55, 0.37)
	gm.roughness = 1.0
	g.material_override = gm
	add_child(g)
	boy = BoyModel.new()
	add_child(boy)
	boy.build()
	boy.position = Vector3(3.0, 0, 2.2)
	boy.rotation.y = PI
	nas_body = NasnasProto.new()
	add_child(nas_body)
	nas_body.global_position = Vector3(-3.0, 0, 0.6)
	nas = KinModel.new()
	nas_body.add_child(nas)
	nas.build({"kind": KinModel.Kind.NASNAS})
	nas.rotation.y = 0.5
	ghul = _kin(KinModel.Kind.GHUL)
	ghul.position = Vector3(5.0, 0, -3.2)
	ghul.rotation.y = -0.9
	ifrit = _kin(KinModel.Kind.IFRIT)
	ifrit.position = Vector3(0.2, 0, -2.6)
	cam = Camera3D.new()
	cam.fov = 50
	add_child(cam)
	cam.current = true
	_run()


func _run() -> void:
	await get_tree().create_timer(0.8).timeout
	(nas_body as NasnasProto).hop_to(Vector3(-0.9, 0, 2.4))
	await get_tree().create_timer(1.6).timeout
	_ghul_walk = false
	ghul.unfold()
	await get_tree().create_timer(1.0).timeout
	_throw(Vector3(1.6, 0, 3.4))
	await get_tree().create_timer(1.4).timeout
	(nas_body as NasnasProto).hop_to(Vector3(-2.4, 0, 0.2))
	await get_tree().create_timer(1.2).timeout
	_throw(Vector3(3.6, 0, 3.6))
	await get_tree().create_timer(3.4).timeout
	get_tree().quit()


func _throw(at: Vector3) -> void:
	_ifrit_state = "ATTACK"
	_ifrit_t = 0.0
	await get_tree().create_timer(0.55).timeout
	var from := ifrit.global_position + Vector3(0.3, 1.7, 0.4)
	Fireball.spawn(self, from, (at - from).normalized(), {}, null)


func _nas_state() -> String:
	match (nas_body as NasnasProto).state:
		NasnasProto.S.CROUCH:
			return "HEAVY_CHARGE"
		NasnasProto.S.AIR:
			return "AIR"
		NasnasProto.S.SLAM:
			return "ATTACK"
		NasnasProto.S.RECOVER:
			return "REST"
	return "MOVE"


func _process(delta: float) -> void:
	t += delta
	boy.animate(delta, {"state": "MOVE", "move": 0.0})
	nas.animate(delta, {"state": _nas_state(), "move": 0.0, "t": 0.6, "combo": 0})
	if _ghul_walk:
		ghul.position += Vector3(-0.6, 0, 0.55).normalized() * 1.1 * delta
	ghul.animate(delta, {"state": "MOVE", "move": 0.3 if _ghul_walk else 0.0})
	_ifrit_t += delta
	if _ifrit_state == "ATTACK" and _ifrit_t > 1.0:
		_ifrit_state = "MOVE"
	ifrit.animate(delta, {"state": _ifrit_state, "move": 0.0, "t": clampf(_ifrit_t / 1.0, 0.0, 1.0), "combo": 1})
	var a := 0.2 + t * 0.05
	cam.position = Vector3(sin(a) * 7.0 + 0.6, 1.9, cos(a) * 7.0 + 2.5)
	cam.look_at(Vector3(0.6, 1.3, 0.0))

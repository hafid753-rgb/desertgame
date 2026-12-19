extends Node3D
var actor: Node3D
var sk: Skeleton3D
var camera := Camera3D.new()
var focus := 1.62
var distance := 0.69
var pose := 1

func _ready() -> void:
	actor = preload("res://game/art/survivor/North.glb").instantiate()
	add_child(actor)
	preload("res://game/art/survivor/finish.gd").apply(actor)
	sk = actor.find_children("*","Skeleton3D",true,false)[0]
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("393731")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("dce8ff")
	env.ambient_light_energy = 0.43
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	camera.environment = env
	camera.fov = 35
	add_child(camera)
	_light(Vector3(2,2,3),Color("ffe2c6"),0.57)
	_light(Vector3(-2,2,-2),Color("ffd09a"),0.92)
	_pose()
	if OS.get_cmdline_user_args().has("capture"):
		for i in 5:
			actor.rotation.y = [0.0,0.78,0.15,PI,0.35][i]
			if i==4:
				pose = 2
				_pose()
			_view(i<2)
			for k in 2:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://North%d.png" % i)
		get_tree().quit()
	else:
		_view(true)

func _light(p: Vector3,c: Color,power: float) -> void:
	var l := DirectionalLight3D.new()
	add_child(l)
	l.look_at_from_position(p,Vector3.ZERO)
	l.light_color=c
	l.light_energy=power
	l.shadow_enabled=true
	l.directional_shadow_max_distance=5.0

func _pose() -> void:
	sk.reset_bone_poses()
	if pose==0: return
	for side in ["Left","Right"]:
		var s := 1.0 if side=="Left" else -1.0
		var a := sk.find_bone(side+"UpperArm")
		var b := sk.find_bone(side+"LowerArm")
		var xf := sk.get_bone_global_pose(a)
		xf.basis = Basis(Vector3.BACK,s*(1.13 if pose==2 else -1.32))*xf.basis
		sk.set_bone_global_pose(a,xf)
		var elbow := sk.get_bone_global_pose(b)
		elbow.basis = Basis(Vector3.RIGHT,0.5 if pose==2 else -0.22)*elbow.basis
		sk.set_bone_global_pose(b,elbow)

func _view(close: bool) -> void:
	focus = 1.635 if close else 0.89
	distance = 0.68 if close else (4.0 if pose==2 else 3.06)
	camera.position=Vector3(0,focus,distance)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		actor.rotation.y+=e.relative.x*0.009
	if e is InputEventScreenDrag:
		actor.rotation.y+=e.relative.x*0.009
	if e is InputEventKey and e.pressed:
		if e.keycode==KEY_SPACE:
			pose=(pose+1)%3
			_pose()
			_view(false)
		if e.keycode==KEY_F: _view(distance>1)

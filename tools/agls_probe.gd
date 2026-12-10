extends Node3D
## Stills of AGLS clips on the boy (art check, needs a display):
##   godot --path . --resolution 1280x720 res://tools/agls_probe.tscn -- clip=<set/name>@<sec> ...
var boys: Array = []
var clips: Array = []
var f := 0

func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.8, 0.6, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.82, 0.7, 0.6)
	env.environment.ambient_light_color = Color(0.8, 0.75, 0.7)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	add_child(env)
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	g.mesh = pm
	add_child(g)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("clip="):
			clips.append(a.substr(5))
	for i in clips.size():
		var m := BoyModel.new()
		add_child(m)
		m.build()
		AglsLibrary.attach(m)
		var cols := 7
		m.position = Vector3(((i % cols) - (cols - 1) * 0.5) * 1.3, 0, (i / cols) * 2.2)
		m.foot_plant = false
		boys.append(m)
	var cam := Camera3D.new()
	add_child(cam)
	var rows := int(ceil(clips.size() / 7.0))
	cam.position = Vector3(1.5, 3.0 + rows * 0.4, -6.5)
	cam.look_at(Vector3(0, 0.6, rows * 1.0))
	cam.fov = 50

func _process(delta: float) -> void:
	f += 1
	for i in boys.size():
		var parts: PackedStringArray = (clips[i] as String).split("@")
		var m: BoyModel = boys[i]
		var at := float(parts[1]) if parts.size() > 1 else 0.0
		if m.anim.current_animation != parts[0]:
			m.anim.play(parts[0], 0.0)
		m.anim.seek(at, true)
		m.anim.pause()
	if f == 8 and DisplayServer.get_name() == "headless":
		get_tree().quit()
		return
	if f == 8:
		get_viewport().get_texture().get_image().save_jpg("/tmp/agls_probe.jpg", 0.85)
		get_tree().quit()

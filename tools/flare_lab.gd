extends Node3D
## Sword flare lab: the diffraction flare at three blade temperatures over
## sand and night backgrounds (owner reference clip comparison).

func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.0, 0.0, 0.0)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var cam := Camera3D.new()
	add_child(cam)
	var bg := ColorRect.new()
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	var cl := CanvasLayer.new()
	cl.layer = 1
	add_child(cl)
	var half := ColorRect.new()
	half.color = Color(0.86, 0.52, 0.34)
	half.anchor_right = 1.0
	half.anchor_bottom = 0.5
	cl.add_child(half)
	var night := ColorRect.new()
	night.color = Color(0.05, 0.05, 0.1)
	night.anchor_top = 0.5
	night.anchor_right = 1.0
	night.anchor_bottom = 1.0
	cl.add_child(night)
	var temps := [1500.0, 6500.0, 16000.0]
	for row in 2:
		for i in 3:
			var f := CanvasLayer.new()
			f.layer = 4
			var r := ColorRect.new()
			r.set_anchors_preset(Control.PRESET_FULL_RECT)
			r.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var m := ShaderMaterial.new()
			m.shader = load("res://game/shaders/sword_flare.gdshader")
			var t: float = temps[i]
			var c := Blackbody.color(t)
			m.set_shader_parameter("src_uv", Vector2((i + 0.5) / 3.0, 0.25 + row * 0.5))
			m.set_shader_parameter("aspect", 16.0 / 9.0)
			m.set_shader_parameter("intensity", 1.0)
			m.set_shader_parameter("temp", t)
			m.set_shader_parameter("tint", Vector3(c.r, c.g, c.b))
			m.set_shader_parameter("k_order", 0.075)
			r.material = m
			f.add_child(r)
			add_child(f)
	await get_tree().create_timer(0.2).timeout
	get_tree().quit()

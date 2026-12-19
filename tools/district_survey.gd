extends Camera3D
## Asset-independent level inspection. Hold RMB to look, WASD + QE to fly.
const VIEWS := [
	[Vector3(-14,3.65,-29),Vector3(-1,13.25,4)],
	[Vector3(9,1.75,-23),Vector3(-4,4,0)],
	[Vector3(34,28,39),Vector3(0,11,15)],
	[Vector3(2,1.7,0),Vector3(0,2.1,13)]
]

func _ready() -> void:
	fov = 64
	far = 600
	current = true
	_view(0)
	if OS.get_cmdline_user_args().has("capture"):
		for i in VIEWS.size():
			_view(i)
			for frame in 3:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://fasq%d.png" % i)
		get_tree().quit()

func _view(i: int) -> void:
	look_at_from_position(VIEWS[i][0], VIEWS[i][1])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotation.y -= event.relative.x*0.003
		rotation.x = clampf(rotation.x-event.relative.y*0.003,-1.54,1.54)
	if event is InputEventKey and event.pressed and event.keycode>=KEY_1 and event.keycode<=KEY_4:
		_view(event.keycode-KEY_1)

func _process(dt: float) -> void:
	var v := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	position += basis*v.normalized()*dt*(18.0 if Input.is_key_pressed(KEY_SHIFT) else 6.0)

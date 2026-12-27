extends Camera3D
## Asset-independent level inspection. Hold RMB to look, WASD + QE to fly.
const VIEWS := [
	[Vector3(-14,3.65,-29),Vector3(-1,13.25,4)],
	[Vector3(9,1.75,-23),Vector3(-4,4,0)],
	[Vector3(34,28,39),Vector3(0,11,15)],
	[Vector3(1,1.64,4.7),Vector3(0,1.8,12)],
	[Vector3(-82,78,-104),Vector3(14,3,0)],
	[Vector3(-5,29.15,9),Vector3(-18,28,2)],
	[Vector3(63,9,-25),Vector3(-5,7,-13)],
	[Vector3(154,76,238),Vector3(57,0,47)],
	[Vector3(8.6,9.85,10.2),Vector3(-8,9.68,10)],
	[Vector3(-15.45,9.76,7.75),Vector3(-13,9.14,4.9)],
	[Vector3(2,6.1,9.7),Vector3(-13,5.8,9.2)],
	[Vector3(6.65,1.65,9.8),Vector3(6.7,3.42,17)]
]

## The Sheraton's forecourt (key H), some 470 m from FASQ.
const SHERATON := [Vector3(-410.5,2.4,-159.3),Vector3(-436.6,15.0,-202.2)]

func _ready() -> void:
	fov = 64
	far = 950
	current = true
	_view(0)
	if OS.get_cmdline_user_args().has("capture"):
		for i in VIEWS.size():
			_view(i)
			for frame in 2:
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://fasq%d.png" % i)
		get_tree().quit()

func _view(i: int) -> void:
	if walker: _toggle_walk()
	look_at_from_position(VIEWS[i][0], VIEWS[i][1])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
		_toggle_walk()
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotation.y -= event.relative.x*0.003
		rotation.x = clampf(rotation.x-event.relative.y*0.003,-1.54,1.54)
	if event is InputEventKey and event.pressed and event.keycode>=KEY_1 and event.keycode<=KEY_9:
		_view(event.keycode-KEY_1)
	if event is InputEventKey and event.pressed and event.keycode==KEY_0:
		_view(9)
	if event is InputEventKey and event.pressed and event.keycode==KEY_H:
		if walker: _toggle_walk()
		look_at_from_position(SHERATON[0], SHERATON[1])

func _process(dt: float) -> void:
	if walker: return
	var v := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	position += basis*v.normalized()*dt*(44.0 if Input.is_key_pressed(KEY_SHIFT) else 6.0)

var walker: CharacterBody3D

func _toggle_walk() -> void:
	if walker:
		walker.queue_free()
		walker = null
		return
	walker = CharacterBody3D.new()
	walker.floor_snap_length = 0.45
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.3
	capsule.height = 1.76
	shape.shape = capsule
	shape.position.y = 0.88
	walker.add_child(shape)
	get_parent().add_child(walker)
	if global_position.length() > 150.0:             # away from FASQ one walks on from where one is
		walker.global_position = global_position-Vector3.UP*1.62
		return
	walker.global_position = Vector3(0,0.06,-8)
	look_at_from_position(Vector3(0,1.64,-8),Vector3(0,1.64,10))

func _physics_process(dt: float) -> void:
	if not walker: return
	var move := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	var dir := move.normalized().rotated(Vector3.UP,rotation.y)
	var fall := minf(0,walker.velocity.y)-dt*16
	walker.velocity = dir*(5.0 if Input.is_key_pressed(KEY_SHIFT) else 2.7)
	walker.velocity.y = fall
	walker.move_and_slide()
	if walker.global_position.y < -5:
		walker.global_position = Vector3(0,0.06,-8)
	global_position = walker.global_position+Vector3.UP*1.62

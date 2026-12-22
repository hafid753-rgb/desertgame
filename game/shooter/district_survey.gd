extends Camera3D
## Asset-independent level inspection. Hold RMB to look, WASD + QE to fly.
const VIEWS := [
	[Vector3(-14,3.65,-29),Vector3(-1,13.25,4)],
	[Vector3(9,1.75,-23),Vector3(-4,4,0)],
	[Vector3(-26,9,43),Vector3(-4,11,21)],
	[Vector3(1,1.64,4.7),Vector3(0,1.8,12)],
	[Vector3(-82,78,-104),Vector3(14,3,0)],
	[Vector3(-5,29.15,9),Vector3(-18,28,2)],
	[Vector3(63,9,-25),Vector3(-5,7,-13)],
	[Vector3(154,76,238),Vector3(57,0,47)],
	[Vector3(8.6,9.85,10.2),Vector3(-8,9.68,10)],
	[Vector3(-15.45,9.76,7.75),Vector3(-13,9.14,4.9)],
	[Vector3(2,6.1,9.7),Vector3(-13,5.8,9.2)],
	[Vector3(6.65,1.65,9.8),Vector3(6.7,3.42,17)],
	[Vector3(5.25,1.5,5.55),Vector3(9.35,1.19,8.4)],
	[Vector3(19,1.42,-24.75),Vector3(16.45,0.67,-21.4)],
	[Vector3(-8,5.83,10.7),Vector3(-12,5.1,7.3)]
]

func _ready() -> void:
	fov = 64
	far = 950
	current = true
	_view(0)
	if OS.get_cmdline_user_args().has("capture"):
		for i in VIEWS.size():
			_view(i)
			for frame in (8 if get_viewport().use_taa else 2):
				await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("user://fasq%d.png" % i)
		get_tree().quit()

func _view(i: int) -> void:
	if walker: _toggle_walk()
	look_at_from_position(VIEWS[i][0], VIEWS[i][1])
	fov = 64
	reset_physics_interpolation()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_L,KEY_C,KEY_T]:
		_view({KEY_L:12,KEY_C:13,KEY_T:14}[event.keycode])
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_G:
			if not walker:
				_toggle_walk()
			_place_walker(Vector3(-16.5,0.06,23.06),Vector3.RIGHT)
		elif event.keycode == KEY_SPACE and walker and climb_time < 0:
			request_climb = true
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP: fov = maxf(32,fov-3)
		if event.button_index == MOUSE_BUTTON_WHEEL_DOWN: fov = minf(80,fov+3)
	if event is InputEventKey and event.pressed and event.keycode in [KEY_MINUS,KEY_EQUAL]:
		_view(10 if event.keycode == KEY_MINUS else 11)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F:
		_toggle_walk()
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		rotation.y -= event.relative.x*0.003
		rotation.x = clampf(rotation.x-event.relative.y*0.003,-1.54,1.54)
	if event is InputEventKey and event.pressed and event.keycode>=KEY_1 and event.keycode<=KEY_9:
		_view(event.keycode-KEY_1)
	if event is InputEventKey and event.pressed and event.keycode==KEY_0:
		_view(9)

func _process(dt: float) -> void:
	if walker: return
	var v := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),
		int(Input.is_key_pressed(KEY_E))-int(Input.is_key_pressed(KEY_Q)),
		int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	position += basis*v.normalized()*dt*(44.0 if Input.is_key_pressed(KEY_SHIFT) else 6.0)

var walker: CharacterBody3D
var solver: AglsLedges
var request_climb := false
var climb_time := -1.0
var climb_start := Vector3.ZERO
var climb_peak := Vector3.ZERO
var climb_end := Vector3.ZERO

func _toggle_walk() -> void:
	if walker:
		solver = null
		request_climb = false
		climb_time = -1.0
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
	solver = AglsLedges.new(walker,0.88)
	_place_walker(Vector3(0,0.06,-8),Vector3.BACK)

func _place_walker(feet: Vector3, facing: Vector3) -> void:
	request_climb = false
	climb_time = -1.0
	walker.velocity = Vector3.ZERO
	walker.global_position = feet
	var eye := feet+Vector3.UP*1.62
	look_at_from_position(eye,eye+facing)

# First-person survey mantle. Use the shooter's two-hand solver against real
# geometry. Validate both legs of the motion and full capsule support at the top.
func _try_climb(facing: Vector3) -> bool:
	var feet := walker.global_position
	for i in 6:
		var origin := feet+Vector3.UP*(1.6+i*0.2)-facing*0.05
		var ledge := solver.try_create(origin,facing,0.0,true,0.75)
		if not ledge.valid:
			continue
		var edge: Vector3 = ledge.origin.location
		var normal: Vector3 = ledge.origin.normal
		if edge.y-feet.y < 1.7 or edge.y-feet.y > 2.55 or facing.dot(normal)<0.78:
			continue
		var destination := edge+normal*0.61
		var peak := Vector3(feet.x,edge.y+0.06,feet.z)
		var finish := destination+Vector3.UP*0.06
		if walker.test_move(walker.global_transform,peak-feet):
			continue
		if walker.test_move(Transform3D(Basis.IDENTITY,peak),finish-peak):
			continue
		var support := solver.tr.line(finish,destination-Vector3.UP*0.09)
		if not support.hit or support.normal.y < 0.9:
			continue
		climb_start = feet
		climb_peak = peak
		climb_end = finish
		climb_time = 0.0
		walker.velocity = Vector3.ZERO
		return true
	return false

func _physics_process(dt: float) -> void:
	if not walker: return
	if request_climb and walker.is_on_floor():
		_try_climb(Vector3.FORWARD.rotated(Vector3.UP,rotation.y))
	request_climb = false
	if climb_time>=0:
		climb_time += dt
		var lift := smoothstep(0.0,0.69,climb_time)
		var pull := smoothstep(0.69,1.04,climb_time)
		walker.global_position = climb_start.lerp(climb_peak,lift).lerp(climb_end,pull)
		global_position = walker.global_position+Vector3.UP*(1.62-0.35*sin(PI*clampf(climb_time/1.04,0,1)))
		if climb_time>=1.04:
			climb_time = -1.0
		return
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

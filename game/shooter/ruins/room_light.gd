class_name RoomLight
extends Node3D
## The light in the rooms, for what moves. The houses' own walls and things
## carry theirs baked (tools/ruins/light.py); people, guns and what lies about
## get each room's share of the sky from a ReflectionProbe with a plain
## ambient colour, which only they see (reflection_mask). And the eye gets
## used to the dark, as Unreal's auto exposure has it: it opens slowly
## indoors, and narrows quickly in the sun. How bright a view is comes from
## rays: how much sky the place itself sees, and how much of the picture is
## sky or lies in the sun. The hero also has the window's light on him, from
## the side it comes from (rays again; one soft lamp only people see).
const LAYER := 1 << 9
const SKY := Color(0.605, 0.592, 0.565)   # the sky's light with what the plaster and the sand throw back: as the walls have it (room_sky)
const NIGHT := Color(0.030, 0.026, 0.022)      # at night that much of it is left (ruin_light.gdshaderinc, room_sky)
const LEAST := 0.36                    # the light on people in a dark room, and what the room's own measure (0..1) adds:
const GAIN := 0.88                      # bright enough to be seen by an eye that is wide open, white cloth not yet blown out
const ROOMS := 9                       # so many rooms round the camera have their light
const SEEN_BY := 1 << 18               # the layer on which the small camera of the start sees the probes
const OPEN := 2.9                      # the eye wide open
const SLOW := 1.3                      # seconds to open
const QUICK := 0.45
var city: LastCity
var env: Environment
var base := 0.92
var seen := 1.0                        # how much of the sky the camera's place sees
var bright := 1.0                      # how much of the picture is sky or lies in the sun
var sun := Vector3.UP                  # the way to it
var eye := 1.0
var who: Node3D                        # whom the window lights
var under := 0.0                       # how much of a roof he has over him, 0..1
var _lamp: OmniLight3D
var _from := Vector3.UP
var _much := 0.0
var _warm := 0.0
var _probes: Array[ReflectionProbe] = []
var _of := {}                          # room -> its probe
var _t := 0.0
var _t2 := 0.0
static var _rays: Array = []


func setup(c: LastCity, e: Environment) -> void:
	name = "RoomLight"
	city = c
	env = e
	base = e.tonemap_exposure
	for l: DirectionalLight3D in get_parent().find_children("*", "DirectionalLight3D", true, false):
		sun = l.global_basis.z
	if _rays.is_empty():
		_rays.append([Vector3.UP, 0.22])
		for i in 5:
			_rays.append([Vector3(cos(i * TAU / 5.0), 1.15, sin(i * TAU / 5.0)).normalized(), 0.09])
		for i in 7:
			_rays.append([Vector3(cos(i * TAU / 7.0 + 0.3), 0.30, sin(i * TAU / 7.0 + 0.3)).normalized(), 0.047])
	for i in ROOMS:
		_probes.append(_new())
	_first_look()


## Godot counts a probe only once it has been drawn a first time: one at a
## time, eight pictures each, and only while some camera sees it. Whoever came
## into a house before that stood in the dark. So all are made at the start,
## and a very small camera, which sees nothing else, looks at them until they
## are done.
var _looker: SubViewport
var _looks := 0

func _first_look() -> void:
	_looker = SubViewport.new()
	_looker.size = Vector2i(16, 16)
	_looker.positional_shadow_atlas_size = 0
	_looker.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var c := Camera3D.new()
	c.cull_mask = SEEN_BY
	c.environment = Environment.new()
	c.far = 9000.0
	c.fov = 90.0
	_looker.add_child(c)
	add_child(_looker)
	c.look_at_from_position(Vector3(0, 3000, 0), Vector3.ZERO, Vector3.FORWARD)
	c.make_current()


## Everything in it takes the rooms' light.
static func wear(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers |= LAYER
	for v: VisualInstance3D in n.find_children("*", "VisualInstance3D", true, false):
		v.layers |= LAYER


func _process(delta: float) -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null or city == null:
		return
	if _looker:
		_looks += 1
		if _looks > (ROOMS + 1) * 10:
			_looker.queue_free()
			_looker = null
	var p := cam.global_position
	_t -= delta
	if _t <= 0.0:
		_t = 0.1 if not PhoneLite.on() else 0.3
		_look(p)
	_t2 -= delta
	if _t2 <= 0.0:
		_t2 = 0.3
		_rooms(p)
	_window(delta)
	var want := _wide()
	eye = lerpf(eye, want, 1.0 - exp(-delta * (3.0 / SLOW if want > eye else 3.0 / QUICK)))
	_open()


const WINDOW := 0.62                  # its strength, all of the sky's half seen
static var _dirs: PackedVector3Array
var _found: Array = []
var _turned := 0
var _t3 := 0.0

func _window(delta: float) -> void:
	if who == null or not is_instance_valid(who):
		return
	if _lamp == null:
		_lamp = OmniLight3D.new()
		_lamp.light_cull_mask = LAYER
		_lamp.shadow_enabled = false
		_lamp.omni_range = 6.0
		_lamp.omni_attenuation = 0.5
		_lamp.light_specular = 0.35
		add_child(_lamp)
	if _dirs.is_empty():
		for i in 30:                                   # (evenly over a sphere, without its foot)
			var y := 1.0 - (i + 0.5) / 30.0 * 1.45
			var r := sqrt(1.0 - y * y)
			_dirs.append(Vector3(cos(i * 2.39996) * r, y, sin(i * 2.39996) * r))
	var at := who.global_position + Vector3.UP * 1.25
	_t3 -= delta
	if _t3 <= 0.0:
		# thirty rays, others every time, and the last eight times together: a window is small
		_t3 = 0.08 if not PhoneLite.on() else 0.3
		_turned += 1
		var other := Basis(Vector3.UP, _turned * 2.39996)
		var space := get_world_3d().direct_space_state
		var sum := Vector3.ZERO
		var warm := 0.0
		var all := 0.0
		var roof := 0.0
		var ups := 0.0
		for d0 in _dirs:
			var d := other * d0
			var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + d * 16.0, 1))
			var w := 0.0
			if d.y > 0.55:
				ups += 1.0
				if not hit.is_empty() and at.distance_to(hit["position"]) < 5.0:
					roof += 1.0
			if hit.is_empty():
				w = 1.0 if d.y > -0.05 else 0.5
				warm += 0.25 * w
			elif (hit["normal"] as Vector3).dot(sun) > 0.05:
				var p: Vector3 = hit["position"] + hit["normal"] * 0.06
				if space.intersect_ray(PhysicsRayQueryParameters3D.create(p, p + sun * 60.0, 1)).is_empty():
					w = 0.8
					warm += w
			sum += d * w
			all += w
		_found.append([sum, all, warm, roof / maxf(ups, 1.0)])
		if _found.size() > 8:
			_found.pop_front()
		sum = Vector3.ZERO
		all = 0.0
		warm = 0.0
		roof = 0.0
		for f: Array in _found:
			sum += f[0]
			all += f[1]
			warm += f[2]
			roof += f[3]
		under = smoothstep(0.35, 0.85, roof / _found.size())
		_target = [sum.normalized() if sum.length() > 0.05 else _from, sum.length() / (_dirs.size() * _found.size()), warm / maxf(all, 0.01)]
	var k := 1.0 - exp(-7.0 * delta)
	if not _target.is_empty():
		_from = _from.lerp(_target[0], k).normalized()
		_much = lerpf(_much, _target[1], k)
		_warm = lerpf(_warm, _target[2], k)
	var indoors := 1.0 - smoothstep(0.25, 0.5, seen)
	_lamp.light_energy = WINDOW * (NIGHT.r if Lamps.lit else 1.0) * sqrt(clampf(_much * 2.2, 0.0, 1.0)) * indoors
	_lamp.visible = _lamp.light_energy > 0.0005
	_lamp.light_color = Color(0.90, 0.94, 1.0).lerp(Color(1.0, 0.92, 0.80), clampf(_warm, 0.0, 1.0))
	_lamp.global_position = at + _from * 2.4


var _target: Array = []


## At once, for a picture.
func settle() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam:
		for i in 12:
			_look(cam.global_position)
		_rooms(cam.global_position)
		eye = _wide()
		_open()


## The rooms' walls take part in it (ruin_light.gdshaderinc).
func _open() -> void:
	env.tonemap_exposure = base * eye
	RenderingServer.global_shader_parameter_set("eye_open", clampf((eye - 1.0) / (OPEN - 1.0), 0.0, 1.0))


func _wide() -> float:
	return lerpf(OPEN, 1.0, maxf(smoothstep(0.03, 0.50, seen) * (0.55 + 0.45 * smoothstep(0.0, 0.35, bright)), smoothstep(0.06, 0.42, bright)))


func _look(p: Vector3) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var v := 0.0
	var all := 0.0
	for r: Array in _rays:
		var q := PhysicsRayQueryParameters3D.create(p, p + (r[0] as Vector3) * 26.0, 1)
		q.hit_back_faces = true
		all += r[1]
		if space.intersect_ray(q).is_empty():
			v += r[1]
	seen = v / all
	# the picture itself, in fifteen places (others every time), the middle counting most
	var cam := get_viewport().get_camera_3d()
	var h := tan(deg_to_rad(cam.fov) * 0.5)
	var b := 0.0
	var sum := 0.0
	_turn += 1
	var off := Vector2(fmod(_turn * 0.7549, 1.0) - 0.5, fmod(_turn * 0.5698, 1.0) - 0.5)
	for i in range(-2, 3):
		for j in range(-1, 2):
			var w := 1.0 - 0.18 * absi(i) - 0.22 * absi(j)
			sum += w
			var d := (cam.global_basis * Vector3((i + off.x) * 0.40 * h * 1.78, (j + off.y) * 0.62 * h, -1.0)).normalized()
			var q := PhysicsRayQueryParameters3D.create(p, p + d * 90.0, 1)
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				b += w
				continue
			if (hit["normal"] as Vector3).dot(sun) <= 0.05:
				continue
			if _in_sun(space, hit["position"] + hit["normal"] * 0.06):
				b += w
	b /= sum
	# and he himself, who stands in the middle of it
	if who and is_instance_valid(who):
		for y: float in [0.8, 1.45]:
			b += 0.16 if _in_sun(space, who.global_position + Vector3.UP * y + sun * 0.35) else 0.0
	bright = lerpf(bright, b, 0.3)


var _turn := 0
func _in_sun(space: PhysicsDirectSpaceState3D, at: Vector3) -> bool:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(at, at + sun * 70.0, 1)).is_empty()


func _rooms(p: Vector3) -> void:
	var near := []
	var k := Vector2i(floori((p.x + 512.0) / 64.0), floori((p.z + 512.0) / 64.0))
	for b in city.round_about(k):
		for r: Dictionary in b.head.get("rooms", []):
			# (as far as the room's nearest wall, or a long corridor would come last)
			var at: Array = r["at"]
			var q := Vector3(p.x - at[0], 0, p.z - at[2]).rotated(Vector3.UP, -float(r["yaw"]))
			var d := Vector3(maxf(absf(q.x) - float(r["size"][0]) * 0.5, 0.0), (at[1] + 1.5 - p.y) * 1.6, maxf(absf(q.z) - float(r["size"][1]) * 0.5, 0.0)).length()
			if d < 34.0:
				near.append([d, r])
	near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	near.resize(mini(near.size(), ROOMS))
	var keep := {}
	for n: Array in near:
		keep[n[1]] = true
	for r: Dictionary in _of.keys():
		if not keep.has(r):
			_probes.append(_of[r])
			(_of[r] as ReflectionProbe).visible = false
			_of.erase(r)
	for n: Array in near:
		var r: Dictionary = n[1]
		if _of.has(r):
			continue
		var q: ReflectionProbe = _probes.pop_front() if not _probes.is_empty() else _new()
		q.transform = Transform3D(Basis(Vector3.UP, float(r["yaw"])), Vector3(r["at"][0], float(r["at"][1]) + 1.55, r["at"][2]))
		# (past the walls' middle and the floor's by as much as it fades out, or a man has a band of daylight on him in every
		# doorway and between two floors: of several probes Godot takes the strongest, it does not add them)
		q.size = Vector3(float(r["size"][0]) + 0.4, 3.2 + 0.26, float(r["size"][1]) + 0.4)
		q.ambient_color_energy = minf(LEAST + float(r["light"]) * GAIN, 1.0)
		q.visible = true
		_of[r] = q


func _new() -> ReflectionProbe:
	var q := ReflectionProbe.new()
	q.interior = true
	q.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	q.ambient_color = (SKY.srgb_to_linear() * NIGHT).linear_to_srgb() if Lamps.lit else SKY
	q.cull_mask = 0
	q.reflection_mask = LAYER
	q.blend_distance = 0.12
	q.max_distance = 1.0
	q.update_mode = ReflectionProbe.UPDATE_ONCE
	q.layers |= SEEN_BY
	q.size = Vector3.ONE * 0.2
	q.position = Vector3(0, -300, 0)
	add_child(q)
	return q

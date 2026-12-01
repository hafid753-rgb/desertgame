class_name DayNight
extends Node3D
## Time of day for the journey. One day lasts `day_seconds` of play. The sun
## rises in the east, crosses the southern sky (Mauritania is ~20 deg N) and
## sets in the west; the light warms toward dusk, turns blue at night and pink
## at dawn. At night the stars come out and wheel slowly around the Pole Star,
## which sits low over the northern horizon at that latitude: the boy's
## compass. Time is a fraction of a day: 0 midnight, 0.25 sunrise, 0.5 noon.

signal phase_changed(night: bool)

const DAWN := 0.255
const LATITUDE := deg_to_rad(20.5)

@export var day_seconds := 900.0
var time := 0.31
var paused := false

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var stars: MultiMeshInstance3D
var _star_mat: StandardMaterial3D
var _was_night := false

# key colours: [time, sun colour, sun energy, sky top, horizon, ambient, fog]
const KEYS := [
	[0.00, Color(0.5, 0.6, 0.9), 0.0, Color(0.02, 0.03, 0.08), Color(0.08, 0.1, 0.18), Color(0.16, 0.2, 0.34), Color(0.1, 0.12, 0.2)],
	[0.21, Color(0.5, 0.6, 0.9), 0.0, Color(0.05, 0.07, 0.16), Color(0.22, 0.2, 0.3), Color(0.2, 0.22, 0.34), Color(0.2, 0.2, 0.3)],
	[0.25, Color(1.0, 0.55, 0.42), 0.55, Color(0.3, 0.38, 0.62), Color(0.95, 0.62, 0.55), Color(0.5, 0.42, 0.46), Color(0.85, 0.62, 0.58)],
	[0.31, Color(1.0, 0.84, 0.66), 0.95, Color(0.36, 0.55, 0.86), Color(0.93, 0.82, 0.7), Color(0.62, 0.58, 0.55), Color(0.94, 0.82, 0.7)],
	[0.5, Color(1.0, 0.95, 0.86), 1.1, Color(0.33, 0.55, 0.88), Color(0.9, 0.86, 0.78), Color(0.66, 0.64, 0.62), Color(0.94, 0.86, 0.76)],
	# owner's reference painting: late afternoon goes amber - a cream-gold
	# sky, warm ambient, a thick sunlit amber haze swallowing the distance
	[0.6, Color(1.0, 0.88, 0.7), 1.05, Color(0.42, 0.55, 0.8), Color(0.97, 0.85, 0.68), Color(0.66, 0.58, 0.5), Color(0.97, 0.84, 0.66)],
	[0.66, Color(1.0, 0.8, 0.55), 1.0, Color(0.78, 0.66, 0.56), Color(1.0, 0.85, 0.6), Color(0.74, 0.55, 0.4), Color(1.0, 0.8, 0.54)],
	[0.71, Color(1.0, 0.72, 0.45), 0.9, Color(0.8, 0.6, 0.48), Color(1.0, 0.78, 0.52), Color(0.72, 0.5, 0.36), Color(1.0, 0.74, 0.48)],
	[0.75, Color(1.0, 0.48, 0.28), 0.55, Color(0.3, 0.3, 0.52), Color(0.98, 0.5, 0.32), Color(0.5, 0.36, 0.36), Color(0.9, 0.5, 0.36)],
	[0.79, Color(0.5, 0.6, 0.9), 0.0, Color(0.06, 0.07, 0.18), Color(0.3, 0.2, 0.3), Color(0.22, 0.22, 0.34), Color(0.28, 0.2, 0.3)],
	[1.00, Color(0.5, 0.6, 0.9), 0.0, Color(0.02, 0.03, 0.08), Color(0.08, 0.1, 0.18), Color(0.16, 0.2, 0.34), Color(0.1, 0.12, 0.2)],
]


func setup(p_sun: DirectionalLight3D, p_env: Environment, p_sky: ProceduralSkyMaterial) -> void:
	sun = p_sun
	env = p_env
	sky_mat = p_sky
	moon = DirectionalLight3D.new()
	moon.light_color = Color(0.55, 0.65, 0.95)
	moon.shadow_enabled = false
	moon.light_energy = 0.0
	add_child(moon)
	_build_stars()
	_apply()


func is_night() -> bool:
	return night_amount() > 0.5


## 0 in daylight, 1 in full night (smooth through dusk and dawn).
func night_amount() -> float:
	var e := sun_elevation()
	return 1.0 - smoothstep(-0.12, 0.05, e)


func sun_elevation() -> float:
	# hour angle 0 at noon; declination ~ 0 (equinox) for simplicity
	var h := (time - 0.5) * TAU
	return asin(cos(LATITUDE) * cos(h))


func sun_direction() -> Vector3:
	# direction TOWARD the sun; x east, -z north, y up
	var h := (time - 0.5) * TAU
	# equatorial -> horizontal coordinates, declination 0
	var x := -sin(h)                       # east (+x) in the morning
	var y := cos(LATITUDE) * cos(h)
	var zs := sin(LATITUDE) * cos(h)       # southward tilt (+z = south)
	return Vector3(x, y, zs).normalized()


## Direction of the celestial pole (the Pole Star): due north, LATITUDE up.
func pole_direction() -> Vector3:
	return Vector3(0, sin(LATITUDE), -cos(LATITUDE))


func skip_to(t: float) -> void:
	time = t
	_apply()


func _process(delta: float) -> void:
	if not paused:
		time = fposmod(time + delta / day_seconds, 1.0)
	_apply()


func _sample() -> Array:
	for i in KEYS.size() - 1:
		var a: Array = KEYS[i]
		var b: Array = KEYS[i + 1]
		if time >= a[0] and time <= b[0]:
			var k := smoothstep(0.0, 1.0, (time - a[0]) / maxf(b[0] - a[0], 0.0001))
			var out := []
			for j in range(1, a.size()):
				if a[j] is Color:
					out.append((a[j] as Color).lerp(b[j], k))
				else:
					out.append(lerpf(a[j], b[j], k))
			return out
	return KEYS[0].slice(1)


func _apply() -> void:
	if sun == null:
		return
	var s := _sample()
	var dir := sun_direction()
	var night := night_amount()
	# the light shines FROM the sun: point -Z of the light along -dir
	if dir.y > -0.2:
		sun.look_at_from_position(Vector3.ZERO, -dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.FORWARD)
	sun.light_color = s[0]
	sun.light_energy = float(s[1]) * smoothstep(-0.05, 0.08, dir.y)
	sun.visible = sun.light_energy > 0.01
	var mdir := -dir
	moon.look_at_from_position(Vector3.ZERO, -mdir if mdir.y > 0.05 else Vector3(0.3, -0.8, 0.4), Vector3.UP)
	moon.light_energy = 0.32 * night
	moon.visible = night > 0.05
	sky_mat.sky_top_color = s[2]
	sky_mat.sky_horizon_color = s[3]
	sky_mat.ground_horizon_color = (s[3] as Color).darkened(0.1)
	sky_mat.ground_bottom_color = (s[3] as Color).darkened(0.5)
	env.ambient_light_color = s[4]
	env.ambient_light_energy = lerpf(0.55, 0.35, night)
	env.fog_light_color = s[5]
	if env.volumetric_fog_enabled:
		env.volumetric_fog_albedo = (s[5] as Color).lerp(Color(1, 1, 1), 0.2)
		env.volumetric_fog_density = lerpf(0.0026, 0.005, night)
	if stars:
		_star_mat.albedo_color = Color(1, 1, 1, night)
		stars.visible = night > 0.02
		# the sky turns about the celestial pole (north, LATITUDE above the horizon)
		var pole := Vector3(0, sin(LATITUDE), -cos(LATITUDE))
		stars.basis = Basis(pole, -time * TAU)
	var n := is_night()
	if n != _was_night:
		_was_night = n
		phase_changed.emit(n)


func _build_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2088
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	var q := QuadMesh.new()
	q.size = Vector2(2.2, 2.2)
	mm.mesh = q
	var count := 700
	mm.instance_count = count
	var r := 900.0
	var pole := Vector3(0, sin(LATITUDE), -cos(LATITUDE))
	for i in count:
		var v := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var s := rng.randf_range(0.5, 1.4) * (2.2 if rng.randf() < 0.04 else 1.0)
		if i == 0:
			v = pole            # the Pole Star: steady, bright, due north
			s = 2.6
		var b := Basis.looking_at(-v, Vector3.UP if absf(v.y) < 0.99 else Vector3.FORWARD).scaled(Vector3.ONE * s)
		mm.set_instance_transform(i, Transform3D(b, v * r))
		var warm := rng.randf()
		mm.set_instance_color(i, Color(0.85 + 0.15 * warm, 0.88, 1.0 - 0.2 * warm))
	stars = MultiMeshInstance3D.new()
	stars.multimesh = mm
	_star_mat = StandardMaterial3D.new()
	_star_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_star_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_star_mat.vertex_color_use_as_albedo = true
	_star_mat.disable_fog = true
	_star_mat.disable_receive_shadows = true
	stars.material_override = _star_mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)


## The stars follow the camera so they stay at infinity.
func follow(cam: Camera3D) -> void:
	if stars and cam:
		stars.global_position = cam.global_position

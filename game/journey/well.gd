class_name Well
extends Interactable
## A ksar well: the demo's checkpoint (the role of a bonfire). A working well
## is a ritual: he steps up to the rim, the bucket goes down and comes up full
## on his side, he drinks a handful out of it. That
## restores health and stamina, saves progress (respawn point + time of day)
## and, at night, lets the boy rest by the lantern until dawn. A dry well
## only answers with the sound of the bucket hitting sand.

signal used(well: Well, rested: bool)

var working := true
var lantern: OmniLight3D
var bucket: Node3D
var rope: MeshInstance3D
var day_night: DayNight          # set by the journey scene
var _in_use := false
var _draw_t := -1.0               ## the bucket's own clock (s), < 0: it hangs still
const RIM := 1.5                 ## so far from the middle he stands (m)
const DRINK := 3.55              ## the handful, from bowing down to standing again (s)
var _dips := 0.0                 ## when his hand goes into the bucket
var _side := Vector3.BACK        ## where he stands, seen from the well
var _player: Player


func build(masonry: Material, wood: Material) -> void:
	radius = 2.6
	show_when_unavailable = true
	prompt = func() -> String:
		if not working:
			return "Dry well"
		return "Draw water & rest" if day_night and day_night.is_night() else "Draw water"
	available = func() -> bool: return working and not _in_use
	action = func(p: Player) -> void: _use(p)
	# stone ring (masonry shader; no sand bank on the curved ring)
	var ring_mat := (masonry as ShaderMaterial).duplicate() as ShaderMaterial
	ring_mat.set_shader_parameter("sand_height", 0.0)
	var ring := MeshInstance3D.new()
	ring.mesh = _tube(0.78, 1.05, 1.15, 0.85, 0.1)
	ring.material_override = ring_mat
	add_child(ring)
	var hole := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.78
	hm.bottom_radius = 0.78
	hm.height = 0.05
	hole.mesh = hm
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.03, 0.02, 0.02) if working else Color(0.55, 0.38, 0.28)
	hole.material_override = dark
	hole.position.y = 0.22                    # (so far down one sees no more of it)
	add_child(hole)
	var col := StaticBody3D.new()
	col.add_to_group("rock")
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = 1.12
	shape.height = 0.85
	cs.shape = shape
	cs.position.y = 0.42
	col.add_child(cs)
	add_child(col)
	# forked acacia-wood posts, cross beam, pulley
	var wood_col := Color(0.36, 0.22, 0.13)
	for sx in [-1.0, 1.0]:
		_stick(Vector3(sx * 0.93, 0.0, 0), Vector3(sx * 0.95, 2.3, 0), 0.07, wood, wood_col)     # (they stand in the wall, which is narrower at the top)
		_stick(Vector3(sx * 0.95, 2.0, 0), Vector3(sx * 1.15, 2.45, 0.05), 0.05, wood, wood_col)
	_stick(Vector3(-1.25, 2.32, 0), Vector3(1.25, 2.32, 0), 0.06, wood, wood_col)
	var pulley := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.16
	pm.bottom_radius = 0.16
	pm.height = 0.08
	pulley.mesh = pm
	pulley.material_override = wood
	pulley.rotation.z = PI * 0.5
	pulley.position = Vector3(0, 2.18, 0)
	add_child(pulley)
	rope = MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = 0.012
	rm.bottom_radius = 0.012
	rm.height = 1.0
	rope.mesh = rm
	var rmat := StandardMaterial3D.new()
	rmat.albedo_color = Color(0.62, 0.5, 0.33)
	rope.material_override = rmat
	add_child(rope)
	# goatskin bucket (delou)
	bucket = MeshInstance3D.new()
	(bucket as MeshInstance3D).mesh = _tube(0.15, 0.17, 0.12, 0.15, 0.0, 24, -0.15)
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.3, 0.19, 0.12)
	(bucket as MeshInstance3D).material_override = bmat
	add_child(bucket)
	var water := MeshInstance3D.new()
	var wm := CylinderMesh.new()
	wm.top_radius = 0.152
	wm.bottom_radius = 0.152
	wm.height = 0.02
	water.mesh = wm
	var wmat := StandardMaterial3D.new()
	wmat.albedo_color = Color(0.10, 0.19, 0.23)
	wmat.roughness = 0.1
	water.material_override = wmat
	water.position.y = 0.09
	bucket.add_child(water)
	_set_bucket(HANGS)
	if working:
		lantern = OmniLight3D.new()
		lantern.light_color = Color(1.0, 0.7, 0.4)
		lantern.omni_range = 14.0
		lantern.light_energy = 0.0
		lantern.position = Vector3(1.0, 2.1, 0.0)
		add_child(lantern)
		var glow := MeshInstance3D.new()
		var gm := SphereMesh.new()
		gm.radius = 0.09
		gm.height = 0.18
		gm.radial_segments = 16
		gm.rings = 8
		glow.mesh = gm
		var gmat := StandardMaterial3D.new()
		gmat.emission_enabled = true
		gmat.emission = Color(1.0, 0.7, 0.35)
		gmat.emission_energy_multiplier = 2.0
		gmat.albedo_color = Color(1.0, 0.8, 0.5)
		glow.material_override = gmat
		glow.position = lantern.position
		add_child(glow)


## A round wall that is open in the middle: outside, top, and inside down to
## `deep` (heights: foot `low`, top `high`).
static func _tube(inner: float, top: float, foot: float, high: float, deep: float, sides := 48, low := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var out := Vector2(high - low, foot - top).normalized()
	var rows := [[foot, low, out], [top, high, out], [top, high, Vector2(0, 1)], [inner, high, Vector2(0, 1)], [inner, high, Vector2(-1, 0)], [inner, deep, Vector2(-1, 0)]]
	for r: Array in rows:
		for k in sides + 1:
			var a := TAU * k / sides
			var d := Vector3(cos(a), 0, sin(a))
			st.set_normal(d * r[2].x + Vector3.UP * r[2].y)
			st.set_uv(Vector2(a * r[0], r[1]))
			st.add_vertex(d * r[0] + Vector3.UP * r[1])
	for r in [0, 2, 4]:
		for k in sides:
			var a: int = r * (sides + 1) + k
			var b := a + sides + 1
			for i in [a, a + 1, b + 1, a, b + 1, b]:
				st.add_index(i)
	return st.commit()


func _stick(a: Vector3, b: Vector3, r: float, mat: Material, _c: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.8
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 12
	mi.mesh = cm
	mi.material_override = mat
	add_child(mi)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	mi.transform = Transform3D(Basis(side.normalized(), up, side.normalized().cross(up)).orthonormalized(), (a + b) * 0.5)


const HANGS := 1.25              ## the bucket under the pulley when nobody drinks (m)


## `aside`: so far from the middle the bucket is (it hangs from the pulley all the same)
func _set_bucket(depth_below_pulley: float, aside := Vector3.ZERO) -> void:
	var top := Vector3(0, 2.18, 0)
	var b := top - Vector3(0, depth_below_pulley, 0) + aside
	bucket.position = b - Vector3(0, 0.15, 0)
	var up := (top - b).normalized()
	var x := Vector3.BACK.cross(up).normalized() if absf(up.z) < 0.9 else Vector3.RIGHT
	rope.transform = Transform3D(Basis(x, up * maxf(top.distance_to(b), 0.05), x.cross(up)), (top + b) * 0.5)


func _use(p: Player) -> void:
	_player = p
	_in_use = true
	_draw_t = 0.0
	var night := day_night != null and day_night.is_night()
	# up to the rim, not where one of the two posts is in his way
	var from := to_local(p.global_position)
	var a := atan2(from.x, from.z)
	var post := absf(a) - PI * 0.5
	if absf(post) < 0.55:
		a = signf(a) * (PI * 0.5 + (0.55 if post > 0.0 else -0.55))
	_side = Vector3(sin(a), 0, cos(a))
	var walks := p.play_busy_at(to_global(_side * RIM), Combat.yaw_for(global_basis * -_side), "DRINK", DRINK)
	_dips = walks + 0.92
	Juice.play("grab", global_position, 0.7, -3.0)
	await get_tree().create_timer(_dips).timeout
	Juice.play("dip", bucket.global_position, 1.0, -7.0)
	await get_tree().create_timer(DRINK - 0.92).timeout
	p.heal_full()
	var wakes := global_position + Vector3(0, 0.2, 2.4)
	if p.hover_ground:
		wakes.y = p.hover_ground.height(wakes.x, wakes.z)      # (standing on the sand there, not dropped on to it)
	p.spawn_point = wakes
	var rested := false
	if night:
		p.play_busy("REST", 3.0)
		await get_tree().create_timer(1.5).timeout
		day_night.skip_to(DayNight.DAWN)
		rested = true
	JourneySave.save_checkpoint(name, p.spawn_point, day_night.time if day_night else 0.3)
	if night:
		await get_tree().create_timer(1.5).timeout
	_in_use = false
	used.emit(self, rested)


func _process(delta: float) -> void:
	if lantern and day_night:
		lantern.light_energy = lerpf(lantern.light_energy, 2.4 * day_night.night_amount(), 1.0 - exp(-2.0 * delta))
	if _draw_t >= 0.0:
		_draw_t += delta
		# down out of sight, up again full at the rim before his hand is there;
		# when he has his handful it swings back to the middle, a pendulum
		var up := _dips - 0.30
		var deep := smoothstep(0.0, up * 0.45, _draw_t) - smoothstep(up * 0.45, up, _draw_t)
		var aside := smoothstep(up * 0.2, up * 0.45, _draw_t) * 0.58
		var free := _draw_t - _dips - 0.22
		if free > 0.0:
			aside *= exp(-free / 0.9) * cos(TAU * free / 2.2)
		if free > 7.0:
			aside = 0.0
			_draw_t = -1.0
		_set_bucket(HANGS + 1.1 * deep - 0.03 * minf(aside, 0.58) / 0.58, _side * aside)

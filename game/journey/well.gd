class_name Well
extends Interactable
## A ksar well: the demo's checkpoint (the role of a bonfire). A working well
## is a ritual: lower the bucket, draw it up hand over hand, drink. That
## restores health and stamina, saves progress (respawn point + time of day)
## and, at night, lets the boy rest by the lantern until dawn. A dry well
## only answers with the sound of the bucket hitting sand.

signal used(well: Well, rested: bool)

var working := true
var lantern: OmniLight3D
var bucket: Node3D
var rope: MeshInstance3D
var day_night: DayNight          # set by the journey scene
var _draw_t := -1.0
var _player: Player


func build(masonry: Material, wood: Material) -> void:
	radius = 2.6
	show_when_unavailable = true
	prompt = func() -> String:
		if not working:
			return "Dry well"
		return "Draw water & rest" if day_night and day_night.is_night() else "Draw water"
	available = func() -> bool: return working and _draw_t < 0.0
	action = func(p: Player) -> void: _use(p)
	# stone ring (masonry shader; no sand bank on the curved ring)
	var ring_mat := (masonry as ShaderMaterial).duplicate() as ShaderMaterial
	ring_mat.set_shader_parameter("sand_height", 0.0)
	var ring := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 1.05
	cm.bottom_radius = 1.15
	cm.height = 0.85
	cm.radial_segments = 20
	ring.mesh = cm
	ring.material_override = ring_mat
	ring.position.y = 0.42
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
	hole.position.y = 0.86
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
		_stick(Vector3(sx * 1.05, 0.0, 0), Vector3(sx * 0.95, 2.3, 0), 0.07, wood, wood_col)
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
	var bm := CylinderMesh.new()
	bm.top_radius = 0.17
	bm.bottom_radius = 0.12
	bm.height = 0.3
	(bucket as MeshInstance3D).mesh = bm
	var bmat := StandardMaterial3D.new()
	bmat.albedo_color = Color(0.3, 0.19, 0.12)
	(bucket as MeshInstance3D).material_override = bmat
	add_child(bucket)
	_set_bucket(1.25)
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


func _stick(a: Vector3, b: Vector3, r: float, mat: Material, _c: Color) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r * 0.8
	cm.bottom_radius = r
	cm.height = a.distance_to(b)
	cm.radial_segments = 6
	mi.mesh = cm
	mi.material_override = mat
	add_child(mi)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	mi.transform = Transform3D(Basis(side.normalized(), up, side.normalized().cross(up)).orthonormalized(), (a + b) * 0.5)


func _set_bucket(depth_below_pulley: float) -> void:
	var top := Vector3(0, 2.18, 0)
	var b := top - Vector3(0, depth_below_pulley, 0)
	bucket.position = b - Vector3(0, 0.15, 0)
	rope.position = (top + b) * 0.5
	rope.scale = Vector3(1, maxf(depth_below_pulley, 0.05), 1)


func _use(p: Player) -> void:
	_player = p
	_draw_t = 0.0
	var night := day_night != null and day_night.is_night()
	p.play_busy("DRINK", 3.2)
	# face the well
	var to := global_position - p.global_position
	p.rotation.y = Combat.yaw_for(Vector3(to.x, 0, to.z))
	Juice.play("grab", global_position, 0.7, -3.0)
	await get_tree().create_timer(3.2).timeout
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
		await get_tree().create_timer(1.5).timeout
	JourneySave.save_checkpoint(name, p.spawn_point, day_night.time if day_night else 0.3)
	_draw_t = -1.0
	used.emit(self, rested)


func _process(delta: float) -> void:
	if lantern and day_night:
		lantern.light_energy = lerpf(lantern.light_energy, 2.4 * day_night.night_amount(), 1.0 - exp(-2.0 * delta))
	if _draw_t >= 0.0:
		_draw_t += delta
		# lower the bucket (0-1.2 s), haul it up hand over hand (1.2-2.6 s)
		var d := 1.25 + 3.0 * (smoothstep(0.0, 1.2, _draw_t) - smoothstep(1.2, 2.6, _draw_t))
		_set_bucket(d)

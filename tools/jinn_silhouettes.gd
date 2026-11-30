extends Node3D
## Jinn overhaul phase 1 (docs/JINN_PLAN.md): silhouette test. The Zawba'a
## (Rankine vortex body), and greyboxes of the Nasnas (half a body, one leg,
## one arm with a club) and the Ghul (unfolded: too tall, hunched, long
## forearms, digitigrade legs). Saves user://shots/jinn_lit.png and
## jinn_silhouette.png (pure black on sand: readable at a glance?).

var greys: Array[MeshInstance3D] = []
var grey_mat := StandardMaterial3D.new()
var black := StandardMaterial3D.new()


func _ready() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.98, 0.84, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.74, 0.55, 0.4)
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.8, 0.55)
	sun.rotation = Vector3(deg_to_rad(-25), deg_to_rad(-40), 0)
	sun.shadow_enabled = true
	add_child(sun)
	RenderingServer.global_shader_parameter_set("paint_sun_dir", sun.global_transform.basis.z)
	RenderingServer.global_shader_parameter_set("paint_sun_col", Color(1.0, 0.8, 0.55))
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	g.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.86, 0.56, 0.38)
	g.material_override = gm
	add_child(g)
	grey_mat.albedo_color = Color(0.55, 0.5, 0.48)
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0.05, 0.04, 0.04)
	var z := ZawbaaBody.new()
	z.position = Vector3(-6, 0, 0)
	add_child(z)
	_nasnas(Vector3(0, 0, 0))
	_ghul(Vector3(6, 0, 0))
	_ifrit(Vector3(2.9, 0, -3.5))
	var boy := BoyModel.new()
	add_child(boy)
	boy.build()
	boy.position = Vector3(2.8, 0, 1.5)
	boy.rotation.y = PI
	var cam := Camera3D.new()
	cam.fov = 42
	add_child(cam)
	cam.position = Vector3(0, 2.6, 16)
	cam.look_at(Vector3(0, 2.2, 0))
	cam.current = true
	for i in 90:
		boy.animate(1.0 / 60.0, {"state": "MOVE", "move": 0.0})
		await get_tree().process_frame
	await _shot("jinn_lit")
	for m in greys:
		m.material_override = black
	for mi in boy.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = black
	await get_tree().process_frame
	await _shot("jinn_silhouette")
	get_tree().quit()


func _limb(a: Vector3, b: Vector3, r: float) -> void:
	var m := MeshInstance3D.new()
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = a.distance_to(b) + r * 2.0
	m.mesh = c
	m.material_override = grey_mat
	add_child(m)
	var up := (b - a).normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	m.global_transform = Transform3D(Basis(side, up, side.cross(up)), (a + b) * 0.5)
	greys.append(m)


func _blob(c: Vector3, s: Vector3) -> void:
	var m := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 0.5
	sp.height = 1.0
	m.mesh = sp
	m.material_override = grey_mat
	m.scale = s
	m.position = c
	add_child(m)
	greys.append(m)


func _rag(top: Vector3, w: float, h: float, tilt: float) -> void:
	var m := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(w, h)
	m.mesh = q
	var rm := grey_mat.duplicate() as StandardMaterial3D
	rm.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.material_override = rm
	m.position = top - Vector3(0, h * 0.5, 0)
	m.rotation = Vector3(0, 0, tilt)
	add_child(m)
	greys.append(m)


## Nasnas: half a body split down the middle, one leg (it hops), one arm
## dragging a club, half a head with one eye; rags on the open side.
func _nasnas(o: Vector3) -> void:
	var hip := o + Vector3(0.1, 1.45, 0)
	_limb(o + Vector3(0.18, 0.08, 0.1), o + Vector3(0.22, 0.75, -0.15), 0.11)      # shin (bent, crouched to hop)
	_limb(o + Vector3(0.22, 0.75, -0.15), hip, 0.14)                                 # thigh
	_limb(hip, o + Vector3(0.02, 2.35, 0.1), 0.22)                                    # half torso, leaning
	_blob(o + Vector3(0.0, 2.75, 0.18), Vector3(0.32, 0.42, 0.36))                    # half head
	_limb(o + Vector3(0.28, 2.3, 0.1), o + Vector3(0.55, 1.45, 0.25), 0.09)          # upper arm
	_limb(o + Vector3(0.55, 1.45, 0.25), o + Vector3(0.62, 0.65, 0.35), 0.08)        # forearm (long)
	_limb(o + Vector3(0.62, 0.65, 0.35), o + Vector3(1.1, 0.12, 0.6), 0.13)          # club on the sand
	for k in 4:
		_rag(o + Vector3(-0.18 - k * 0.05, 2.3 - k * 0.25, 0.05), 0.22, 0.9 + k * 0.15, 0.15 * k)


## Ghul unfolded: hunched, too tall, forearms to the ground, digitigrade
## hind legs, small head carried low and forward, hide in tatters.
func _ghul(o: Vector3) -> void:
	var pelvis := o + Vector3(0, 1.9, 0.4)
	var chest := o + Vector3(0, 2.9, -0.5)
	_limb(pelvis, chest, 0.32)
	for sx in [-1.0, 1.0]:
		var knee := o + Vector3(0.35 * sx, 1.2, 0.0)
		var hock := o + Vector3(0.35 * sx, 0.55, 0.75)
		_limb(pelvis + Vector3(0.25 * sx, 0, 0), knee, 0.13)
		_limb(knee, hock, 0.09)
		_limb(hock, o + Vector3(0.35 * sx, 0.06, 0.35), 0.07)
		var sh := chest + Vector3(0.45 * sx, 0.05, 0)
		var el := o + Vector3(0.75 * sx, 1.7, -1.0)
		_limb(sh, el, 0.1)
		_limb(el, o + Vector3(0.6 * sx, 0.1, -1.4), 0.08)                            # forearm to the ground
	_limb(chest, o + Vector3(0, 3.05, -1.1), 0.1)                                     # neck forward
	_blob(o + Vector3(0, 2.95, -1.35), Vector3(0.3, 0.32, 0.5))                      # small head, low
	for k in 5:
		_rag(o + Vector3(-0.4 + k * 0.2, 2.6, 0.2), 0.25, 1.4 + 0.2 * (k % 2), 0.1 * (k - 2))


## 'Ifrit: a tall figure of heat shimmer with a flame edge (capsule body,
## horns of shimmer) - the shimmer shader prototype.
func _ifrit(o: Vector3) -> void:
	# a striped backdrop behind it: refraction only shows against detail
	var wall := MeshInstance3D.new()
	var wq := QuadMesh.new()
	wq.size = Vector2(5, 5)
	wall.mesh = wq
	var wmat := ShaderMaterial.new()
	var wsh := Shader.new()
	wsh.code = "shader_type spatial; render_mode unshaded; void fragment(){ float s = step(0.5, fract(UV.x * 12.0)); ALBEDO = mix(vec3(0.85,0.55,0.38), vec3(0.95,0.8,0.6), s); }"
	wmat.shader = wsh
	wall.material_override = wmat
	wall.position = o + Vector3(0, 2.5, -1.2)
	add_child(wall)
	var sm := ShaderMaterial.new()
	sm.shader = load("res://game/shaders/ifrit_shimmer.gdshader")
	var parts := [[o + Vector3(0, 1.6, 0), Vector2(0.45, 2.6)], [o + Vector3(0, 3.2, 0), Vector2(0.3, 0.7)],
		[o + Vector3(0.22, 3.6, 0), Vector2(0.07, 0.6)], [o + Vector3(-0.22, 3.6, 0), Vector2(0.07, 0.6)]]
	for pr in parts:
		var m := MeshInstance3D.new()
		var c := CapsuleMesh.new()
		c.radius = (pr[1] as Vector2).x
		c.height = (pr[1] as Vector2).y
		m.mesh = c
		m.material_override = sm
		m.position = pr[0]
		add_child(m)


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("user://shots")
	get_viewport().get_texture().get_image().save_png("user://shots/%s.png" % name)

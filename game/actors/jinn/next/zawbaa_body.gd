class_name ZawbaaBody
extends Node3D
## The Zawba'a (whirlwind jinn, docs/JINN_PLAN.md): a dust devil body.
## Rankine vortex particles (zawbaa_sand.gdshader) + a funnel shell that
## turns at the core's solid-body rate and widens with height, like real
## dust devils. Shape and motion come from the vortex parameters only.

@export var gamma := 60.0       # circulation m^2/s
@export var core := 1.1         # core radius m
@export var height := 7.0
@export var updraft := 6.0

var _particles: GPUParticles3D
var _funnel: MeshInstance3D


func v_max() -> float:
	return gamma / (TAU * core)


func omega() -> float:
	return gamma / (TAU * core * core)


func _ready() -> void:
	# funnel: radius grows with height (r = R (0.7 + 1.4 (y/H)^1.5))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var seg := 28
	var rings := 18
	var pts := []
	for j in rings + 1:
		var t := float(j) / rings
		var r := core * (0.7 + 1.4 * pow(t, 1.5))
		var row := []
		for i in seg + 1:
			var a := TAU * float(i) / seg
			row.append([Vector3(cos(a) * r, t * height, sin(a) * r), Vector3(cos(a), 0.3, sin(a)).normalized(), Vector2(float(i) / seg, t)])
		pts.append(row)
	for j in rings:
		for i in seg:
			for v in [pts[j][i], pts[j + 1][i], pts[j + 1][i + 1], pts[j][i], pts[j + 1][i + 1], pts[j][i + 1]]:
				st.set_normal(v[1])
				st.set_uv(v[2])
				st.add_vertex(v[0])
	_funnel = MeshInstance3D.new()
	_funnel.mesh = st.commit()
	var fm := ShaderMaterial.new()
	fm.shader = load("res://game/shaders/zawbaa_funnel.gdshader")
	fm.set_shader_parameter("omega", omega())
	fm.set_shader_parameter("helix", atan(updraft / v_max()))
	_funnel.material_override = fm
	_funnel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_funnel)
	# vortex sand
	_particles = GPUParticles3D.new()
	_particles.amount = 1100
	_particles.lifetime = 3.2
	_particles.preprocess = 3.0
	_particles.local_coords = false
	_particles.visibility_aabb = AABB(Vector3(-12, -1, -12), Vector3(24, 20, 24))
	var pm := ShaderMaterial.new()
	pm.shader = load("res://game/shaders/zawbaa_sand.gdshader")
	pm.set_shader_parameter("gamma", gamma)
	pm.set_shader_parameter("core", core)
	pm.set_shader_parameter("updraft", updraft)
	pm.set_shader_parameter("top", height)
	_particles.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35)
	var dm := ShaderMaterial.new()
	dm.shader = load("res://game/shaders/paint_dust.gdshader")
	dm.set_shader_parameter("near_fade", 1.5)
	q.material = dm
	_particles.draw_pass_1 = q
	add_child(_particles)

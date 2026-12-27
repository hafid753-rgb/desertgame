class_name PhoneLite
extends Node
## What a weak phone gives up beyond the phone's own picture (Look): everything
## small goes out of sight early, nothing casts a shadow but a dark spot under
## people, the picture's size follows the frame rate. On with the export
## feature "lite" (`-- phone lite`).

## Settings in place of the command line's (Shooter.with).
const WITH := {"enemies": "0", "zombies": "2", "dead": "3"}
const REACH := 85.0                # the town that stands round him, metres
const FAR := 230.0
const LINES := 400.0               # the 3D picture's height to begin with
const LEAST := 0.5                 # ... and how much smaller it may become
const DIR := "res://game/art/third_party/vitruvian/lite/"

var main: Node3D
var _size := 1.0
var _t := -6.0                     # (loading is no measure)
var _frames := 0
static var _spot: QuadMesh


static func on() -> bool:
	return OS.has_feature("lite") or OS.get_cmdline_user_args().has("lite")


static func apply(main_: Node3D, env: Environment, sun: DirectionalLight3D) -> void:
	Engine.physics_ticks_per_second = 30
	Engine.max_physics_steps_per_frame = 3
	Engine.max_fps = 30
	sun.shadow_enabled = false
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env.fog_depth_begin = 25.0
	env.fog_depth_end = FAR
	env.fog_sky_affect = 0.5
	var v := main_.get_viewport()
	v.msaa_3d = Viewport.MSAA_DISABLED
	v.mesh_lod_threshold = 8.0
	v.positional_shadow_atlas_size = 0
	v.anisotropic_filtering_level = Viewport.ANISOTROPY_DISABLED
	v.get_camera_3d().far = FAR
	var me := PhoneLite.new()
	me.main = main_
	main_.add_child(me)


func _ready() -> void:
	_resize()
	trim(main)
	if main.district and main.district.city:
		main.district.city.raised.connect(func(b: Node) -> void: trim.call_deferred(b))


func _resize() -> void:
	var v := get_viewport()
	v.scaling_3d_scale = clampf(LINES / maxf(v.get_visible_rect().size.y * v.get_final_transform().get_scale().y, 1.0), 0.25, 1.0) * _size


func _process(dt: float) -> void:
	_t += dt
	if _t < 0.0:
		return
	_frames += 1
	if _t < 4.0:
		return
	var fps := _frames / _t
	_t = 0.0
	_frames = 0
	var was := _size
	_size = clampf(_size * (0.85 if fps < 22.0 else 1.08 if fps > 28.5 else 1.0), LEAST, 1.0)
	if _size != was:
		_resize()
	# those farther off are posed less often (Unreal's Update Rate Optimisation)
	for z: Zombie in get_tree().get_nodes_in_group("zombies"):
		var d := z.global_position.distance_to(main.hero.global_position)
		z.model.every = 1 if d < 6.0 else 2 if d < 18.0 else 3


## How far off a thing is still worth drawing: by its size.
static func trim(root: Node) -> void:
	for g: GeometryInstance3D in root.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g.get_parent().name == "Ground" or g.visibility_parent != NodePath() or g.visibility_range_begin > 0.0:
			continue
		var box := g.global_transform.basis.get_scale().abs() * g.get_aabb().size
		var one := box.length()
		var spread := 0.0
		if g is MultiMeshInstance3D and g.multimesh and g.multimesh.mesh:
			spread = one * 0.5
			one = g.multimesh.mesh.get_aabb().size.length()
		if one > 14.0:
			continue
		var reach := clampf(one * 13.0, 8.0, 120.0) + spread
		if g.visibility_range_end <= 0.0 or g.visibility_range_end > reach:
			g.visibility_range_end = reach
			g.visibility_range_end_margin = 0.0
			g.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED


## The cut-down meshes (tools/phone/slim.gd) in place of a body's or a head's.
static func slim(root: Node, file: String) -> void:
	if not on():
		return
	for m: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var p := DIR + "%s_%s.res" % [file, m.name]
		if ResourceLoader.exists(p):
			m.mesh = load(p)
		if m.name.begins_with("Eyeshadow") or m.name.begins_with("Tearline") or m.name.begins_with("Lacrimal"):
			m.visible = false


## A dark spot under one who stands there.
static func spot(who: Node3D) -> void:
	if not on():
		return
	if _spot == null:
		var t := GradientTexture2D.new()
		t.width = 64
		t.height = 64
		t.fill = GradientTexture2D.FILL_RADIAL
		t.fill_from = Vector2(0.5, 0.5)
		t.fill_to = Vector2(1.0, 0.5)
		t.gradient = Gradient.new()
		t.gradient.colors = PackedColorArray([Color(0, 0, 0, 0.6), Color(0, 0, 0, 0)])
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_texture = t
		_spot = QuadMesh.new()
		_spot.size = Vector2(1.1, 1.1)
		_spot.orientation = PlaneMesh.FACE_Y
		_spot.material = m
	var s := MeshInstance3D.new()
	s.mesh = _spot
	s.position.y = 0.04
	who.add_child(s)

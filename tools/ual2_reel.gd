extends Node
## The boy performing Quaternius' Universal Animation Library 2 (CC0, via
## Prashanna135/Souls-Like-Controller), retargeted onto his humanoid rig with
## every body layer on: foot planting and locking, the two-handed grip, the
## weight, the gaze. Root motion (the _RM clips) moves him for real.
##   godot --path . --write-movie out.avi --fixed-fps 30 --resolution 1280x720 res://tools/ual2_reel.tscn

const GLB := "res://game/art/third_party/ual2/UAL2_Standard.glb"
## [clip, seconds (0 = its length), state for the body layers, armed, caption]
const SHOTS := [
	["LayToIdle", 0, "MOVE", false, "Waking on the sand"],
	["Idle_FoldArms", 2.6, "MOVE", false, "Waiting"],
	["Yes", 0, "MOVE", false, "A nod"],
	["Sword_Regular_A", 0, "ATTACK", true, "Sword: cut A"],
	["Sword_Regular_B", 0, "ATTACK", true, "Sword: cut B"],
	["Sword_Regular_C", 0, "ATTACK", true, "Sword: cut C"],
	["Sword_Regular_Combo", 0, "ATTACK", true, "Sword: the full combo"],
	["Sword_Block", 0, "GUARD", true, "Block"],
	["Sword_Dash_RM", 0, "ATTACK", true, "Dash cut (root motion)"],
	["Hit_Knockback_RM", 0, "HITSTUN", true, "Knocked back"],
	["Slide_Start", 0, "DODGE", false, "Slide down the dune"],
	["Slide", 1.2, "DODGE", false, "Slide down the dune"],
	["Slide_Exit", 0, "MOVE", false, "Slide down the dune"],
	["NinjaJump_Start", 0, "AIR", false, "Leap"],
	["NinjaJump_Idle", 0.5, "AIR", false, "Leap"],
	["NinjaJump_Land", 0, "MOVE", false, "Leap"],
	["OverhandThrow", 0, "SIGN", false, "Throw a stone"],
	["Consume", 0, "DRINK", false, "Drink"],
	["Idle_FoldArms", 2.0, "MOVE", false, ""],
]

var boy: BoyModel
var body: Node3D
var cam: Camera3D
var caption: Label
var _shot := -1
var _left := 0.0
var _t := 0.0
var _yaw := 0.0


func _ready() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-38), deg_to_rad(40), 0)
	sun.light_color = Color(1.0, 0.9, 0.78)
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.9, 0.8, 0.66)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.7, 0.64)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.9, 0.8, 0.66)
	env.fog_density = 0.03
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.87, 0.67, 0.48)
	floor_mi.material_override = fm
	add_child(floor_mi)
	var floor_body := StaticBody3D.new()
	floor_body.collision_layer = Combat.LAYER_WORLD
	var fc := CollisionShape3D.new()
	var fb := BoxShape3D.new()
	fb.size = Vector3(80, 1, 80)
	fc.shape = fb
	fc.position = Vector3(0, -0.5, 0)
	floor_body.add_child(fc)
	add_child(floor_body)
	body = Node3D.new()
	body.add_to_group("player")
	add_child(body)
	boy = BoyModel.new()
	body.add_child(boy)
	boy.build()
	# the library, retargeted on import (humanoid profile; loops as imported);
	# the clips' small non-uniform scale tracks dropped (bones keep their
	# lengths for the leg IK); Root carries the root motion
	var src := (load(GLB) as PackedScene).instantiate()
	var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var lib := AnimationLibrary.new()
	for n in ap.get_animation_list():
		var a := ap.get_animation(n).duplicate(true) as Animation
		for t in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
				a.remove_track(t)
		lib.add_animation(n, a)
	src.free()
	boy.anim.add_animation_library("ual2", lib)
	if OS.get_cmdline_user_args().has("LIST"):
		print("UAL2 ", lib.get_animation_list())
	boy.anim.root_motion_track = NodePath("%GeneralSkeleton:Root")
	cam = Camera3D.new()
	cam.fov = 36
	add_child(cam)
	cam.current = true
	cam.global_position = Vector3(sin(0.55), 0.16, cos(0.55)).normalized() * 2.9 + Vector3(0, 0.75, 0)
	cam.look_at(Vector3(0, 0.75, 0))
	var layer := CanvasLayer.new()
	add_child(layer)
	caption = Label.new()
	caption.position = Vector2(40, 640)
	caption.add_theme_font_size_override("font_size", 28)
	caption.add_theme_color_override("font_color", Color(0.18, 0.12, 0.09))
	layer.add_child(caption)
	var credit := Label.new()
	credit.position = Vector2(40, 30)
	credit.add_theme_font_size_override("font_size", 16)
	credit.add_theme_color_override("font_color", Color(0.3, 0.22, 0.16))
	credit.text = "Animations: Universal Animation Library 2, Quaternius (CC0), via Souls-Like-Controller"
	layer.add_child(credit)
	_next()


func _next() -> void:
	_shot += 1
	if _shot >= SHOTS.size():
		get_tree().quit()
		return
	var s: Array = SHOTS[_shot]
	var clip := "ual2/" + String(s[0])
	boy.set_armed(bool(s[3]))
	boy.clip_override = clip
	boy.anim_name = ""
	var length := boy.anim.get_animation(clip).length
	_left = float(s[1]) if float(s[1]) > 0.0 else length * 0.97
	caption.text = String(s[4])


func _process(delta: float) -> void:
	if _shot >= SHOTS.size():
		return
	_t += delta
	var s: Array = SHOTS[_shot]
	boy.animate(delta, {"state": s[2], "move": 0.0, "t": 0.5, "vel": Vector3.ZERO})
	# root motion: the clip's own travel moves the body (the pose stays in place)
	var rm := boy.anim.get_root_motion_position()
	body.global_position += body.global_basis * Vector3(rm.x, 0.0, rm.z)
	_left -= delta
	if _left <= 0.0:
		_next()
	# a slow orbit, three-quarter view, framing him at mid-shot
	_yaw = 0.55 + sin(_t * 0.12) * 0.5
	var focus := body.global_position + Vector3(0, 0.75, 0)
	var want := focus + Vector3(sin(_yaw), 0.16, cos(_yaw)).normalized() * 2.9
	cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-4.0 * delta))
	cam.look_at(focus)

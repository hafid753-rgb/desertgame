extends Node
## A short locked-on fight: the boy circles a Ghul (strafing with the
## directional gait: side steps + orientation warping, chest on the target),
## steps in to cut, backs off, blocks, dashes. Sword work and reactions are
## Universal Animation Library 2 (Quaternius, CC0) clips on both rigs, with
## every body layer on and root motion applied.
##   godot --path . --write-movie out.png --fixed-fps 30 --resolution 1280x720 res://tools/strafe_fight.tscn

const GLB := "res://game/art/third_party/ual2/UAL2_Standard.glb"
const R_FAR := 2.3
const R_NEAR := 1.25

var boy: BoyModel
var ghul: KinModel
var cam: Camera3D
var caption: Label
var _ang := 0.0          # the boy's bearing around the ghul (rad)
var _r := R_FAR
var _phase := -1
var _pt := 0.0
var _t := 0.0
var _phases: Array = []


func _ready() -> void:
	_stage()
	var lib := _ual2()
	boy = BoyModel.new()
	add_child(boy)
	boy.build()
	boy.add_to_group("player")
	boy.anim.add_animation_library("ual2", lib)
	boy.anim.root_motion_track = NodePath("%GeneralSkeleton:Root")
	boy.set_armed(true)
	ghul = KinModel.new()
	add_child(ghul)
	ghul.build({"kind": KinModel.Kind.GHUL})
	ghul.anim.add_animation_library("ual2", lib)
	ghul.anim.root_motion_track = NodePath("%GeneralSkeleton:Root")
	ghul.set_armed(true)
	# [seconds, caption, boy: ["strafe", dir] / ["radial", to_r] / ["clip", name, state], ghul clip or ""]
	var L := func(n: String) -> float: return boy.anim.get_animation("ual2/" + n).length * 0.95
	_phases = [
		[3.2, "Locked on: circling left", ["strafe", 1.0], ""],
		[0.7, "Step in", ["radial", R_NEAR], ""],
		[L.call("Sword_Regular_A"), "Cut", ["clip", "Sword_Regular_A", "ATTACK"], "Sword_Block"],
		[L.call("Sword_Regular_B"), "Cut again", ["clip", "Sword_Regular_B", "ATTACK"], "Hit_Knockback"],
		[1.0, "Back off", ["radial", R_FAR], ""],
		[2.6, "Circling right", ["strafe", -1.0], ""],
		[L.call("Sword_Block"), "Block its cut", ["clip", "Sword_Block", "GUARD"], "Sword_Regular_A"],
		[L.call("Sword_Dash_RM"), "Dash cut", ["clip", "Sword_Dash_RM", "ATTACK"], "Hit_Knockback_RM"],
		[L.call("Sword_Regular_Combo"), "Combo", ["clip", "Sword_Regular_Combo", "ATTACK"], "Sword_Block"],
		[1.6, "", ["strafe", 1.0], ""],
	]
	_place()
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	_frame(1.0)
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
	credit.text = "Sword clips: Universal Animation Library 2, Quaternius (CC0). Strafing: the boy's directional gait"
	layer.add_child(credit)
	_next()


func _stage() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(deg_to_rad(-34), deg_to_rad(50), 0)
	sun.light_color = Color(1.0, 0.86, 0.7)
	sun.shadow_enabled = true
	add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.92, 0.78, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.78, 0.68, 0.62)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.92, 0.78, 0.62)
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	floor_mi.mesh = pm
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.86, 0.65, 0.46)
	floor_mi.material_override = fm
	add_child(floor_mi)
	var fb := StaticBody3D.new()
	fb.collision_layer = Combat.LAYER_WORLD
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(80, 1, 80)
	cs.shape = bx
	cs.position = Vector3(0, -0.5, 0)
	fb.add_child(cs)
	add_child(fb)


static func _ual2() -> AnimationLibrary:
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
	return lib


func _next() -> void:
	_phase += 1
	_pt = 0.0
	if _phase >= _phases.size():
		get_tree().quit()
		return
	var p: Array = _phases[_phase]
	caption.text = String(p[1])
	var b: Array = p[2]
	boy.clip_override = ("ual2/" + String(b[1])) if b[0] == "clip" else ""
	boy.anim_name = ""
	ghul.clip_override = ("ual2/" + String(p[3])) if String(p[3]) != "" else ""
	ghul.anim_name = ""


func _place() -> void:
	boy.global_position = ghul.global_position + Vector3(sin(_ang), 0, cos(_ang)) * _r


func _face(who: Node3D, at: Vector3) -> void:
	who.rotation.y = Combat.yaw_for(Combat.flat(at - who.global_position))


func _process(delta: float) -> void:
	if _phase >= _phases.size():
		return
	_t += delta
	_pt += delta
	var p: Array = _phases[_phase]
	var b: Array = p[2]
	var vel := Vector3.ZERO
	var state := "MOVE"
	match String(b[0]):
		"strafe":
			# circle at a side step's pace (1.25 m/s along the arc)
			var w := 1.25 / _r * float(b[1])
			var before := boy.global_position
			_ang += w * delta
			_place()
			vel = (boy.global_position - before) / maxf(delta, 1e-4)
		"radial":
			var to: float = b[1]
			var before := boy.global_position
			_r = move_toward(_r, to, 1.4 * delta)
			_place()
			vel = (boy.global_position - before) / maxf(delta, 1e-4)
		"clip":
			state = String(b[2])
	_face(boy, ghul.global_position)
	var look := ghul.global_position + Vector3(0, 1.5, 0)
	boy.animate(delta, {"state": state, "move": clampf(vel.length() / 7.1, 0.0, 1.0), "vel": vel, "look_at": look, "t": 0.5})
	if b[0] == "clip":
		var rm := boy.anim.get_root_motion_position()
		boy.global_position += boy.global_basis * Vector3(rm.x, 0, rm.z)
		var d := Combat.flat(boy.global_position - ghul.global_position)
		_r = clampf(d.length(), 0.9, 4.0)
		_ang = atan2(d.x, d.z)
	# the ghul turns to keep him in front and answers with its own clip
	_face(ghul, boy.global_position)
	var gstate := "MOVE" if ghul.clip_override == "" else ("HITSTUN" if ghul.clip_override.contains("Hit") else "ATTACK")
	ghul.animate(delta, {"state": gstate, "move": 0.0, "vel": Vector3.ZERO, "look_at": boy.global_position + Vector3(0, 1.2, 0), "t": 0.5})
	if ghul.clip_override != "":
		var grm := ghul.anim.get_root_motion_position()
		ghul.global_position += ghul.global_basis * Vector3(grm.x, 0, grm.z)
	if _pt >= float(p[0]):
		_next()
	_frame(delta)


## Side-on to the fight line, both in frame, eased.
func _frame(delta: float) -> void:
	var a := boy.global_position
	var g := ghul.global_position
	var mid := (a + g) * 0.5 + Vector3(0, 0.95, 0)
	var line := Combat.flat(g - a).normalized()
	if line.length() < 0.5:
		line = Vector3(0, 0, -1)
	var side := line.cross(Vector3.UP).normalized()
	var dist := 3.6 + a.distance_to(g) * 0.6
	var want := mid + side * dist + Vector3(0, 0.55, 0) - line * 0.6
	cam.global_position = cam.global_position.lerp(want, 1.0 - exp(-2.5 * delta)) if delta < 1.0 else want
	cam.look_at(mid)

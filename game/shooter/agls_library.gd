class_name AglsLibrary
extends RefCounted
## AGLS (Jakub W's Adventure Game Locomotion System) animations, read out of
## the Unreal assets by tools/agls/ (UE 5.7 Control Rig channels -> glTF) and
## retargeted to the humanoid profile on import (BoneMap in the .glb.import),
## so they play on the boy like the UAL2 and souls-like clips.
## Scale tracks are dropped (as for the other libraries: the leg IK needs the
## bones' rest lengths).

const SETS := {
	"agls_cover": "res://game/art/third_party/agls/agls_cover.glb",
	"agls_rifle": "res://game/art/third_party/agls/agls_rifle.glb",
	"agls_pistol": "res://game/art/third_party/agls/agls_pistol.glb",
	"agls_vehicle": "res://game/art/third_party/agls/agls_vehicle.glb",
	"agls_work": "res://game/art/third_party/agls/agls_work.glb",
	"agls_melee": "res://game/art/third_party/agls/agls_melee.glb",
	"agls_loot": "res://game/art/third_party/agls/agls_loot.glb",
	"agls_react": "res://game/art/third_party/agls/agls_react.glb",
	"agls_climb": "res://game/art/third_party/agls/agls_climb.glb",
	"agls_traversal": "res://game/art/third_party/agls/agls_traversal.glb",
	"agls_loco": "res://game/art/third_party/agls/agls_loco.glb",
	"agls_mm": "res://game/art/third_party/agls/agls_mm.glb",
}
## The same clips pressed, on a phone (tools/phone/press.gd).
const PRESSED := "res://game/shooter/phone/baked/"
static var _libs := {}


static func library(set_name: String) -> AnimationLibrary:
	if not _libs.has(set_name) and ResourceLoader.exists(PRESSED + set_name + ".res"):
		_libs[set_name] = load(PRESSED + set_name + ".res")
	if not _libs.has(set_name):
		var lib := AnimationLibrary.new()
		var src := (load(SETS[set_name]) as PackedScene).instantiate()
		var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
		for n in ap.get_animation_list():
			var a := ap.get_animation(n).duplicate(true) as Animation
			for t in range(a.get_track_count() - 1, -1, -1):
				if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
					a.remove_track(t)
			lib.add_animation(n, a)
		src.free()
		_libs[set_name] = lib
	return _libs[set_name]


## Adds every AGLS set to a BoyModel's player ("agls_cover/MM_Cover_...").
static func attach(model: BoyModel) -> void:
	for s in SETS:
		# the first matcher's clips, a hundred megabytes: only where the data of the one that replaced it is missing
		if s == "agls_mm" and AglsAnimCore.available() and not OS.get_cmdline_user_args().has("mm2=off"):
			continue
		if not model.anim.has_animation_library(s) and has_set(s):
			model.anim.add_animation_library(s, library(s))


## Whether a set has been built here (tools/agls/build.py). Its .import may lie
## there without it: that alone makes ResourceLoader say yes.
static func has_set(set_name: String) -> bool:
	if not _there.has(set_name):                  # (asked every tick: the disk is looked at once)
		_there[set_name] = ResourceLoader.exists(PRESSED + set_name + ".res") or ResourceLoader.exists(SETS[set_name]) and (FileAccess.file_exists(SETS[set_name]) or OS.has_feature("template"))
	return _there[set_name]


static var _there := {}


static var _curves := {}
## A clip's anim curves (ALS layering, BasePose_*, Enable_*), per frame at
## 30 fps, from the <set>_curves.json the extractor writes beside the glb.
## "agls_rifle/ALS_Props_Rifle_AK-47_Poses" -> {"Layering_Arm_R": [...], ...}
static func curves(clip: String) -> Dictionary:
	var set_name := clip.get_slice("/", 0)
	if not _curves.has(set_name):
		var path := (SETS[set_name] as String).trim_suffix(".glb") + "_curves.json"
		_curves[set_name] = _named(JSON.parse_string(FileAccess.get_file_as_string(path))) if FileAccess.file_exists(path) else {}
	var d: Dictionary = _curves[set_name]
	var n := clip.get_slice("/", 1)
	# Godot's importer strips a trailing "_Loop" from clip names; the curves
	# keep the AGLS name
	return d.get(n, d.get(n + "_Loop", {}))


## UE's curve names ignore case (some pistol sheets write them all small): the
## layering curves under the overlay's own spelling.
static func _named(all: Dictionary) -> Dictionary:
	var canon := {}
	for c in AglsRifleLayer.CURVE_NAMES:
		canon[String(c).to_lower()] = c
	for clip in all:
		var d: Dictionary = all[clip]
		for k in d.keys():
			var want: String = canon.get(String(k).to_lower(), k)
			if want != k:
				d[want] = d[k]
				d.erase(k)
	return all


## curve_at() by a name in any case (UE curve names ignore it).
static func curve_ci(clip: String, curve: String, frame: float, missing := 0.0) -> float:
	for k in curves(clip):
		if String(k).to_lower() == curve:
			return curve_at(clip, k, frame)
	return missing


## AGLS's pose sheets (one pose per frame) are sequences with Interpolation =
## Step: a time between two frames plays the earlier one, never a mix (the
## graphs' times, 0.04, 0.08, 0.14, 0.18, 0.28 s ..., all sit just past a
## frame), and their curves' changing keys are Constant. Read from the assets
## (EAnimInterpolationType::Step). Audit: posestep=off.
const STEP_CLIPS := {"ALS_Props_Rifle_AK-47_Poses": true, "ALS_Props_Rifle_Poses": true,
	"ALS_Crawl_Props_Rifle_AK-47_Poses": true, "MM_Crawling_BasePoses": true,
	"CMC_Climb_Hanging_Idle_Poses": true, "CMC_Climb_HeadPoseCorrect": true,
	"CMC_Climb_PrepareJumpBack_Poses": true}
static var _step_off := OS.get_cmdline_user_args().has("posestep=off")
static var _steps := {}
static func pose_time(clip: String, t: float) -> float:
	if not _steps.has(clip):
		_steps[clip] = not _step_off and STEP_CLIPS.has(clip.get_file())
	if not _steps[clip]:
		return t
	return floorf(t * 30.0 + 1e-3) / 30.0


static func curve_at(clip: String, curve: String, frame: float) -> float:
	var arr: Array = curves(clip).get(curve, [])
	if arr.is_empty():
		return 0.0
	var f := clampf(pose_time(clip, frame / 30.0) * 30.0, 0.0, arr.size() - 1.0)
	var i := int(floor(f))
	var j := mini(i + 1, arr.size() - 1)
	return lerpf(float(arr[i]), float(arr[j]), f - i)



static var _ue_rest := {}
## A bone's transform, in the imported AGLS skeleton's frames and space, when
## the mannequin is in Unreal's own rest pose (tools/agls/bone_frames.gd).
## The import's own rests are the rest fixer's T-pose, so data authored
## against Unreal's rest (sockets, ik_* bones, schema rest axes) must use this.
static func ue_rest(bone: String) -> Transform3D:
	if _ue_rest.is_empty():
		var path := "res://game/art/third_party/agls/bone_frames.json"
		assert(FileAccess.file_exists(path), "run tools/agls/bone_frames.gd after --import")
		_ue_rest = JSON.parse_string(FileAccess.get_file_as_string(path))
	var e: Dictionary = _ue_rest[bone]
	var q: Array = e["rest_basis"]
	var o: Array = e["rest_origin"]
	return Transform3D(Basis(Quaternion(q[0], q[1], q[2], q[3])), Vector3(o[0], o[1], o[2]))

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
	"agls_react": "res://game/art/third_party/agls/agls_react.glb",
	"agls_climb": "res://game/art/third_party/agls/agls_climb.glb",
	"agls_traversal": "res://game/art/third_party/agls/agls_traversal.glb",
	"agls_loco": "res://game/art/third_party/agls/agls_loco.glb",
	"agls_mm": "res://game/art/third_party/agls/agls_mm.glb",
}
static var _libs := {}


static func library(set_name: String) -> AnimationLibrary:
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
		if not model.anim.has_animation_library(s):
			model.anim.add_animation_library(s, library(s))


static var _curves := {}
## A clip's anim curves (ALS layering, BasePose_*, Enable_*), per frame at
## 30 fps, from the <set>_curves.json the extractor writes beside the glb.
## "agls_rifle/ALS_Props_Rifle_AK-47_Poses" -> {"Layering_Arm_R": [...], ...}
static func curves(clip: String) -> Dictionary:
	var set_name := clip.get_slice("/", 0)
	if not _curves.has(set_name):
		var path := (SETS[set_name] as String).trim_suffix(".glb") + "_curves.json"
		_curves[set_name] = JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else {}
	return (_curves[set_name] as Dictionary).get(clip.get_slice("/", 1), {})


static func curve_at(clip: String, curve: String, frame: float) -> float:
	var arr: Array = curves(clip).get(curve, [])
	if arr.is_empty():
		return 0.0
	var f := clampf(frame, 0.0, arr.size() - 1.0)
	var i := int(floor(f))
	var j := mini(i + 1, arr.size() - 1)
	return lerpf(float(arr[i]), float(arr[j]), f - i)


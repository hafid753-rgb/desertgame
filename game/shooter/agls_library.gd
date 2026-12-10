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

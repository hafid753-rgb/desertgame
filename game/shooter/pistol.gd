class_name Pistol
extends Rifle
## AGLS's pistols (Pistol_M9, Pistol_Desert_Eagle; tools/agls/pistol_to_gltf.py):
## the slide, hammer, trigger and magazine are parts of their own and move with
## AGLS's gun clips (Pistol_Anim_Shot_*, Pistol_Anim_Reloading_2H_*), which run
## in step with his own reload and recoil. Numbers from PistolDefinition_*: the
## magazines, the shortest time between shots, and the damage in proportion to
## the AK's (AGLS 14 and 30 against 20; here 24 and 51 against 34).
const DIR := "res://game/art/third_party/agls/"
const CLIPS := DIR + "pistol_clips.json"
const GUNS := {
	"m9": {"title": "M9", "mag": 15, "damage": 24.0, "interval": 0.1, "set": "Default", "recoil": "Normal", "reload": "agls_pistol/ALSP2_Reloading_Pistol_2H_Default_NoDropMag"},
	"deagle": {"title": "Desert Eagle", "mag": 8, "damage": 51.0, "interval": 0.22, "set": "DesertEagle", "recoil": "Heavy", "reload": "agls_pistol/ALSP2_Reloading_Pistol_2H_DesertEagle_NoDropMag"},
}
static var _clips := {}
var kind := "m9"
var _parts := {}          # part -> [node, rest position]
var _work := ""
var _work_t := 0.0


## Whether the AGLS pistols have been built here.
static func available() -> bool:
	return FileAccess.file_exists(CLIPS) and AglsLibrary.has_set("agls_pistol")


static func make(kind_: String, two_hands := true) -> Pistol:
	var p := Pistol.new()
	var g: Dictionary = GUNS[kind_]
	p.kind = kind_
	p.hold = "2h" if two_hands else "1h"
	p.pose_set = g["set"]
	p.title = g["title"]
	p.mag_size = g["mag"]
	p.damage = g["damage"]
	p.interval = g["interval"]
	p.automatic = false
	p.sound = kind_
	p.reload_clip = g["reload"]
	p.recoil_clip = "agls_pistol/ALS_Props_Pistol_Default_2H_ShotRecoild_" + String(g["recoil"])
	return p


func _model_path() -> String:
	return DIR + "pistol_%s.glb" % kind


func _fit(m: Node3D) -> void:
	for n in ["Slide", "Hammer", "Trigger", "Magazine"]:
		var x := m.find_child(n, true, false) as Node3D
		if x:
			_parts[n] = [x, x.position]
	muzzle.position = (m.find_child("Muzzle", true, false) as Node3D).position
	if _clips.is_empty():
		_clips = JSON.parse_string(FileAccess.get_file_as_string(CLIPS))


func work(what: String) -> void:
	_work = "%s_%s" % [kind, what]
	if not _clips.has(_work):
		_work = ""
	_work_t = 0.0
	_pose_parts()


func _process(delta: float) -> void:
	super(delta)
	if _work != "":
		_work_t += delta
		_pose_parts()


func _pose_parts() -> void:
	if _work == "":
		return
	var c: Dictionary = _clips[_work]
	var f := _work_t * 30.0
	if f >= int(c["frames"]) - 1:
		f = int(c["frames"]) - 1
	for n in _parts:
		var p: Array = _parts[n]
		var node: Node3D = p[0]
		if not (c["parts"] as Dictionary).has(n):
			node.transform = Transform3D(Basis.IDENTITY, p[1])
			continue
		var t: Array = c["parts"][n]["t"]
		var r: Array = c["parts"][n]["r"]
		var i := mini(int(f), t.size() - 1)
		var j := mini(i + 1, t.size() - 1)
		var a := f - i
		var at := Vector3(t[i][0], t[i][1], t[i][2]).lerp(Vector3(t[j][0], t[j][1], t[j][2]), a)
		var q := Quaternion(r[i][0], r[i][1], r[i][2], r[i][3]).normalized().slerp(Quaternion(r[j][0], r[j][1], r[j][2], r[j][3]).normalized(), a)
		node.transform = Transform3D(Basis(q), (p[1] as Vector3) + at)
	if _work_t * 30.0 >= int(c["frames"]) - 1:
		_work = ""
		for n in _parts:
			(_parts[n][0] as Node3D).transform = Transform3D(Basis.IDENTITY, _parts[n][1])

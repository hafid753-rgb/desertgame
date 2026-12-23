class_name ScavCoat
extends SkeletonModifier3D
## The coat below the belt goes with his thighs before ScavSwing lets it lag:
## a panel in front is lifted by a knee that comes up, one behind is pushed by a
## leg that goes back, so no leg comes through it. The bones are tools/scavenger/
## rig.py's (coat_*_1, hung on the pelvis); no AGLS bone is touched.
## Audit: -- coat=off.

## [bones, share of the thigh going forward, going back, going sideways]
const PANELS := [["coat_f", 1.0, 0.12, 0.8], ["coat_s", 0.94, 0.35, 1.0], ["coat_t", 0.42, 0.85, 0.95], ["coat_b", 0.12, 1.0, 0.6]]
static var _OFF := OS.get_cmdline_user_args().has("coat=off")
var _legs := []


static func fits(sk: Skeleton3D) -> bool:
	return sk.find_bone("coat_fl_1") >= 0 and not _OFF


func setup(sk: Skeleton3D) -> void:
	var hips := sk.find_bone("Hips")
	for side in [["l", "Left", 1.0], ["r", "Right", -1.0]]:
		var hip := sk.find_bone(side[1] + "UpperLeg")
		var knee := sk.find_bone(side[1] + "LowerLeg")
		var v0 := sk.get_bone_global_rest(knee).origin - sk.get_bone_global_rest(hip).origin
		var bones := []
		for p in PANELS:
			var b := sk.find_bone("%s%s_1" % [p[0], side[0]])
			bones.append([b, sk.get_bone_global_rest(b).basis.orthonormalized(), p[1], p[2], p[3]])
		var pouch := sk.find_bone("pouch_f" + String(side[0]))
		_legs.append({"hips": hips, "hip": hip, "knee": knee, "sx": side[2], "flex0": atan2(v0.z, -v0.y), "side0": asin(v0.normalized().x * float(side[2])),
			"bones": bones, "pouch": pouch, "pouch0": sk.get_bone_global_rest(pouch).basis.orthonormalized() if pouch >= 0 else Basis.IDENTITY})


func _process_modification_with_delta(_delta: float) -> void:
	var sk := get_skeleton()
	for l in _legs:
		var rest := sk.get_bone_global_rest(l["hips"])
		var turn := (sk.get_bone_global_pose(l["hips"]).basis * rest.basis.inverse()).orthonormalized()      # the pelvis from its rest
		var v := (turn.inverse() * (sk.get_bone_global_pose(l["knee"]).origin - sk.get_bone_global_pose(l["hip"]).origin)).normalized()
		var flex: float = atan2(v.z, -v.y) - float(l["flex0"])
		var out: float = asin(clampf(v.x * float(l["sx"]), -1.0, 1.0)) - float(l["side0"])
		var inv := rest.basis.orthonormalized().inverse()
		for b in l["bones"]:
			var f := flex * (float(b[2]) if flex > 0.0 else float(b[3]))
			var o := clampf(out, -0.12, 1.4) * float(b[4])
			var r := Basis(Vector3.BACK, o * float(l["sx"])) * Basis(Vector3.RIGHT, -f)
			sk.set_bone_pose_rotation(b[0], (inv * r * (b[1] as Basis)).get_rotation_quaternion())
		if int(l["pouch"]) < 0:                                    # nothing hangs on that side of his belt
			continue
		var pf := maxf(flex - 0.5, 0.0) * 0.5
		sk.set_bone_pose_rotation(l["pouch"], (inv * Basis(Vector3.RIGHT, -pf) * (l["pouch0"] as Basis)).get_rotation_quaternion())

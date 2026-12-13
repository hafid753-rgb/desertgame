extends SceneTree
## Raw glTF (UE bones, no retarget) vs the imported, retargeted skeleton, on
## the same clip frames: joint positions must agree, and the per-bone frame
## change C = G_raw^-1 * G_ret must be constant over time.
const MAP := {"pelvis": "Hips", "spine_03": "UpperChest", "hand_r": "RightHand", "hand_l": "LeftHand",
	"lowerarm_r": "RightLowerArm", "upperarm_l": "LeftUpperArm", "foot_l": "LeftFoot", "head": "Head", "ik_hand_r": "ik_hand_r", "ik_hand_gun": "ik_hand_gun", "ik_hand_l": "ik_hand_l"}

func _pose(sk: Skeleton3D, a: Animation, t: float, scale: float) -> void:
	sk.reset_bone_poses()
	for i in a.get_track_count():
		var bn := String(a.track_get_path(i)).get_slice(":", 1)
		var bi := sk.find_bone(bn)
		if bi < 0: continue
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D: sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(i, t))
			Animation.TYPE_POSITION_3D: sk.set_bone_pose_position(bi, a.position_track_interpolate(i, t) * scale)
	sk.force_update_all_bone_transforms()

func _init() -> void:
	var path := "res://game/art/third_party/agls/agls_rifle.glb"
	var doc := GLTFDocument.new(); var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(path), st)
	var raw := doc.generate_scene(st)
	var ret := (load(path) as PackedScene).instantiate()
	var rs: Skeleton3D = raw.find_children("*", "Skeleton3D", true, false)[0]
	var ts: Skeleton3D = ret.find_children("*", "Skeleton3D", true, false)[0]
	var rap: AnimationPlayer = raw.find_children("*", "AnimationPlayer", true, false)[0]
	var tap: AnimationPlayer = ret.find_children("*", "AnimationPlayer", true, false)[0]
	print("raw bones ", rs.get_bone_count(), " ret bones ", ts.get_bone_count(), " motion_scale ", ts.motion_scale)
	var clip := "ALS_Props_Rifle_AK-47_Poses"
	var ra := rap.get_animation(clip); var ta := tap.get_animation(clip)
	if ra == null or ta == null:
		print("clip? ", rap.get_animation_list().slice(0, 5)); quit(); return
	var Cs := {}
	for t in [0.0, 4.0 / 30.0, 8.0 / 30.0]:
		_pose(rs, ra, t, 1.0); _pose(ts, ta, t, ts.motion_scale)
		var hr := rs.get_bone_global_pose(rs.find_bone("pelvis")).origin
		var ht := ts.get_bone_global_pose(ts.find_bone("Hips")).origin
		var line := "t=%.2f" % t
		for k in MAP:
			var ri := rs.find_bone(k); var ti := ts.find_bone(MAP[k])
			if ri < 0 or ti < 0: line += " %s:missing" % k; continue
			var gr := rs.get_bone_global_pose(ri); var gt := ts.get_bone_global_pose(ti)
			var dp := ((gr.origin - hr) - (gt.origin - ht)).length() * 100.0
			var C := gr.basis.orthonormalized().inverse() * gt.basis.orthonormalized()
			var dc := 0.0
			if Cs.has(k): dc = rad_to_deg(Quaternion(Cs[k]).angle_to(Quaternion(C)))
			else: Cs[k] = C
			line += "\n   %-12s pos diff %5.1f cm   C drift %5.1f deg" % [k, dp, dc]
		print(line)
	quit()

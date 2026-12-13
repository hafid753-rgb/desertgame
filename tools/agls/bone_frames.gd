extends SceneTree
## Writes game/art/third_party/agls/bone_frames.json: for every bone of the
## imported (BoneMap + Overwrite Axis + Fix Silhouette) AGLS skeleton, its
## global basis when the mannequin is in Unreal's own rest pose.
##
## Godot's rest fixer replaces the mannequin's rests (Overwrite Axis gives the
## profile's axes, Fix Silhouette turns the A-pose into a T-pose), so the
## imported rest no longer says where Unreal's rest-pose data sit: sockets,
## ik_* bones that coincide with hand_* at rest, schema rest axes. Each bone's
## frame change C = G_raw^-1 * G_imported is constant over time (checked by
## tools/audit/raw_vs_import.gd), so Unreal's rest in the imported frames is
## R_raw_rest * C.
## Run after --import:  godot --headless --path . --script tools/agls/bone_frames.gd
const SRC := "res://game/art/third_party/agls/agls_rifle.glb"
const CLIP := "ALS_Props_Rifle_AK-47_Poses"
const OUT := "res://game/art/third_party/agls/bone_frames.json"


func _pose(sk: Skeleton3D, a: Animation, scale: float) -> void:
	sk.reset_bone_poses()
	for i in a.get_track_count():
		var bi := sk.find_bone(String(a.track_get_path(i)).get_slice(":", 1))
		if bi < 0:
			continue
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				sk.set_bone_pose_rotation(bi, a.rotation_track_interpolate(i, 0.0))
			Animation.TYPE_POSITION_3D:
				sk.set_bone_pose_position(bi, a.position_track_interpolate(i, 0.0) * scale)
	sk.force_update_all_bone_transforms()


func _init() -> void:
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_file(ProjectSettings.globalize_path(SRC), st)
	var raw := doc.generate_scene(st)
	var imp := (load(SRC) as PackedScene).instantiate()
	var rs: Skeleton3D = raw.find_children("*", "Skeleton3D", true, false)[0]
	var ts: Skeleton3D = imp.find_children("*", "Skeleton3D", true, false)[0]
	var bm: BoneMap = null
	# raw name -> imported name: the import's BoneMap (profile bones), the
	# leftovers keep their names
	var cfg := ConfigFile.new()
	cfg.load(SRC + ".import")
	bm = (cfg.get_value("params", "_subresources")["nodes"]["PATH:Armature/Skeleton3D"]["retarget/bone_map"]) as BoneMap
	var to_imp := {}
	for i in rs.get_bone_count():
		to_imp[rs.get_bone_name(i)] = rs.get_bone_name(i)
	for p in bm.profile.bone_size:
		var pn := bm.profile.get_bone_name(p)
		var sn := bm.get_skeleton_bone_name(pn)
		if sn != &"":
			to_imp[String(sn)] = String(pn)
	_pose(rs, (raw.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation(CLIP), 1.0)
	_pose(ts, (imp.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer).get_animation(CLIP), ts.motion_scale)
	var out := {}
	for i in rs.get_bone_count():
		var ti := ts.find_bone(to_imp[rs.get_bone_name(i)])
		if ti < 0:
			continue
		var c := rs.get_bone_global_pose(i).basis.orthonormalized().inverse() * ts.get_bone_global_pose(ti).basis.orthonormalized()
		var rr := rs.get_bone_global_rest(i).basis.orthonormalized() * c
		var q := rr.get_rotation_quaternion()
		out[ts.get_bone_name(ti)] = {"ue": rs.get_bone_name(i), "rest_basis": [q.x, q.y, q.z, q.w],
			"rest_origin": [rs.get_bone_global_rest(i).origin.x, rs.get_bone_global_rest(i).origin.y, rs.get_bone_global_rest(i).origin.z]}
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, " "))
	print("bone_frames: ", out.size(), " bones -> ", OUT)
	quit()

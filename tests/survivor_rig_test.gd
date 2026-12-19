extends Node
## Compare post-import transforms, including Godot's humanoid rest fixer.
func _ready() -> void:
	var original := preload("res://game/art/third_party/vitruvian/man_body.glb").instantiate()
	var replacement := preload("res://game/art/survivor/North.glb").instantiate()
	var a: Skeleton3D = original.find_children("*","Skeleton3D",true,false)[0]
	var b: Skeleton3D = replacement.find_children("*","Skeleton3D",true,false)[0]
	var failed := 0
	if a.get_bone_count()!=b.get_bone_count() or a.get_bone_count()!=52:
		failed += 1
	for i in a.get_bone_count():
		if a.get_bone_name(i)!=b.get_bone_name(i) or a.get_bone_parent(i)!=b.get_bone_parent(i) or not a.get_bone_rest(i).is_equal_approx(b.get_bone_rest(i)):
			print("Mismatch ",a.get_bone_name(i))
			failed += 1
	var mats := preload("res://game/art/survivor/finish.gd").apply(replacement)
	var total := 0
	for mesh in replacement.find_children("*","MeshInstance3D",true,false):
		var skin: Skin = mesh.skin
		for i in skin.get_bind_count():
			if b.find_bone(skin.get_bind_name(i))<0: failed += 1
		for i in mesh.mesh.get_surface_count():
			var arrays: Array = mesh.mesh.surface_get_arrays(i)
			var weights: PackedFloat32Array = arrays[Mesh.ARRAY_WEIGHTS]
			var ids: PackedInt32Array = arrays[Mesh.ARRAY_BONES]
			var count: int = arrays[Mesh.ARRAY_VERTEX].size()
			total += count
			if weights.size()!=count*4: failed += 1
			for k in range(0,weights.size(),4):
				var sum_w := 0.0
				for l in 4:
					if ids[k+l]>=skin.get_bind_count(): failed += 1
					sum_w += weights[k+l]
				if absf(sum_w-1.0)>0.001: failed += 1
	# Exercise the hero skin and hand sockets in isolation, with no clip playback.
	for key in AglsLibrary.SETS:
		AglsLibrary._libs[key] = AnimationLibrary.new()
	for kind in ["Walk", "Run"]:
		for direction in AglsMan.WALKS:
			AglsLibrary._libs["agls_loco"].add_animation("MM_Neutral_%s_Loop_%s" % [kind, direction], Animation.new())
	AglsLibrary._libs[AglsMan.IDLE.get_slice("/", 0)].add_animation(AglsMan.IDLE.get_slice("/", 1), Animation.new())
	var model := AglsMan.new()
	model.mm_v2 = true
	add_child(model)
	model.build({"survivor": true})
	if model.skel.get_bone_count() != 52 or not model.hand_r or not model.hand_l or model.head_rig != null:
		failed += 1
	print("Rig check: ",b.get_bone_count()," bones, ",total," vertices, ",mats.size()," materials, ",failed," errors")
	model.free()
	AglsLibrary._libs.clear()
	original.free()
	replacement.free()
	get_tree().quit(int(failed>0))

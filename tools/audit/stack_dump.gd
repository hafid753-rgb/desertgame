extends Node
## Prints the hero's skeleton modifier stack in evaluation order.
func _ready() -> void:
	var s := (load("res://game/shooter/shooter.tscn") as PackedScene).instantiate()
	add_child(s)
	while s.get("ready_for_play") != true:
		await get_tree().process_frame
	var sk: Skeleton3D = s.hero.model.skel
	await get_tree().create_timer(0.3).timeout
	print("STACK on ", sk.name, " bones=", sk.get_bone_count(), " motion_scale=", sk.motion_scale)
	var i := 0
	for c in sk.get_children():
		if c is SkeletonModifier3D:
			var sc: Script = c.get_script()
			print("  %d %-22s %-40s active=%s influence=%.2f" % [i, c.name, (sc.resource_path.get_file() if sc else c.get_class()), c.active, c.influence])
			i += 1
	get_tree().quit()

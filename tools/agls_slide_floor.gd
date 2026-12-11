extends SceneTree
## Floor of loco_probe's planted-foot slide metric: each clip played with the
## body moved by its own root motion (perfect match), measured the same way
## (planted = FootSpeed curve under 60 cm/s, released over 90).
##   godot --headless --path . --script res://tools/agls_slide_floor.gd

func _init() -> void:
	var D := AglsMMData.get_data()
	var man := (load("res://game/art/third_party/vitruvian/man_body.glb") as PackedScene).instantiate()
	var model := Node3D.new()
	model.add_child(man)
	man.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var sk := man.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bs := AglsBlendStack.new()
	sk.add_child(bs)
	var to_body := Transform3D.IDENTITY
	var nd: Node = sk
	while nd != model:
		to_body = (nd as Node3D).transform * to_body
		nd = nd.get_parent()
	var feet := [sk.find_bone("LeftFoot"), sk.find_bone("RightFoot")]
	for clip in ["MM_Relaxed_Run_Start_F_Lfoot", "MM_Relaxed_Run_Loop_F", "MM_Relaxed_Run_Stop_F_Lfoot",
			"MM_Relaxed_Run_Turn_R_090_Lfoot", "MM_Neutral_Walk_Stop_F_Lfoot", "MM_Relaxed_Run_Loop_LL"]:
		var c := D.clip(clip)
		var n := int(c["frames"])
		var pos := Vector3.ZERO
		var yaw := 0.0
		var at := [Vector3.INF, Vector3.INF]
		var planted := [false, false]
		var worst := 0.0
		var dt := 1.0 / 60.0
		var t := 0.0
		var end := float(n - 1) / 30.0
		while t < end:
			# advance the body by the clip's root motion over dt
			var f0 := t * 30.0
			var f1 := (t + dt) * 30.0
			var dy := D.root_yaw_at(clip, t + dt) - D.root_yaw_at(clip, t)
			var v := D.root_velocity(clip, t + dt)
			pos += Basis(Vector3.UP, yaw) * v * dt
			yaw += dy
			t += dt
			bs.clear()
			bs.push(clip, t, 0.0)
			bs.advance(0.0)
			bs.apply_to(sk)
			var body := Transform3D(Basis(Vector3.UP, yaw), pos)
			for i in 2:
				var fs := D.curve(clip, ["footspeed_l", "footspeed_r"][i], t)
				planted[i] = fs < (90.0 if planted[i] else 60.0)
				var w: Vector3 = body * to_body * AglsPoseHistory.global_pose(sk, feet[i]).origin
				if planted[i]:
					if at[i] == Vector3.INF:
						at[i] = w
					worst = maxf(worst, Vector2(w.x - at[i].x, w.z - at[i].z).length() * 100.0)
				else:
					at[i] = Vector3.INF
		print("FLOOR %-36s max planted-foot slide %5.1f cm" % [clip, worst])
	model.free()
	quit()

extends SceneTree
## Phase-4 pipeline check: a database frame, posed on the man by the blend
## stack and fed to the runtime query builder, must give back the exported
## feature row (the export and the runtime are separate code paths).
##   godot --headless --path . --script res://tools/agls_features_test.gd

var fails := 0
var D: AglsMMData


func report(name: String, err: float, tol: float) -> void:
	var ok := err <= tol
	if not ok:
		fails += 1
	print("%s %-60s err %8.4f  (tol %.3f)" % ["PASS" if ok else "FAIL", name, err, tol])


## world root path of a clip from its exported root deltas (body dx, dz, dyaw)
func root_path(clip: String) -> Array:
	var c := D.clip(clip)
	var n := int(c["frames"])
	var p := Vector3.ZERO
	var y := 0.0
	var out := [[p, y]]
	for f in range(1, n):
		var d := D.root_delta(clip, f)
		p += Basis(Vector3.UP, y) * Vector3(d.x, 0.0, d.y)
		y += d.z
		out.append([p, y])
	return out


func traj_from(path: Array, f: int, loop: bool) -> AglsTrajectory:
	var tr := AglsTrajectory.new()
	var n := path.size()
	tr.times = PackedFloat32Array()
	tr.pos = PackedVector3Array()
	tr.yaw = PackedFloat32Array()
	for k in range(-45, 46):
		var i := f + k
		var p: Vector3
		var y: float
		if loop:
			var per := n - 1
			var w := floori(float(i) / per)
			var j := i - w * per
			var end: Array = path[per]
			p = Vector3(path[j][0])
			y = float(path[j][1])
			if w != 0:
				var ep: Vector3 = end[0]
				var ey: float = end[1]
				for _r in absi(w):
					if w > 0:
						p = ep + Basis(Vector3.UP, ey) * p
						y += ey
					else:
						var bi := Basis(Vector3.UP, ey).inverse()
						p = bi * (p - ep)
						y -= ey
		else:
			var j := clampi(i, 0, n - 1)
			p = path[j][0]
			y = path[j][1]
			# extrapolate with the boundary velocity, as the export
			if i < 0 and n > 1:
				p = Vector3(path[0][0]) + (Vector3(path[1][0]) - Vector3(path[0][0])) * i
			elif i > n - 1 and n > 1:
				p = Vector3(path[n - 1][0]) + (Vector3(path[n - 1][0]) - Vector3(path[n - 2][0])) * (i - n + 1)
		tr.times.append(k / 30.0)
		tr.pos.append(p)
		tr.yaw.append(y)
	return tr


func _init() -> void:
	if not AglsMMData.available():
		print("no data"); quit(1); return
	D = AglsMMData.get_data()
	var man := (load("res://game/art/third_party/vitruvian/man_body.glb") as PackedScene).instantiate()
	var model := Node3D.new()
	model.add_child(man)
	man.transform = Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)
	var sk := man.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var bs := AglsBlendStack.new()
	sk.add_child(bs)
	var ph := AglsPoseHistory.new()
	var to_body := Transform3D.IDENTITY
	var nd: Node = sk
	while nd != model:
		to_body = (nd as Node3D).transform * to_body
		nd = nd.get_parent()
	var cases := [["PSD_Dense_Stand_RelaxedRun_Loops_All", 0, 10], ["PSD_Dense_Stand_RelaxedRun_Loops_All", 3, 17],
		["PSD_Dense_Stand_RelaxedRun_Starts_F", 2, 12], ["PSD_Dense_Stand_RelaxedRun_Stops", 1, 8],
		["PSD_Dense_Stand_Walk_Loops", 0, 20], ["PSD_Dense_Stand_RelaxedRun_Pivots_F_B_L_R", 5, 15]]
	var worst := {}
	for cs in cases:
		var dn: String = cs[0]
		var info := D.db_info(dn)
		var e: Dictionary = info["entries"][int(cs[1])]
		var clip := String(e["anim"])
		var f := mini(int(cs[2]), int(e["frames"]) - 1)
		var row := int(e["row"]) - int(info["row"]) + f
		var sch: Dictionary = D.schemas[info["schema"]]
		var dims := int(info["dims"])
		var sc: PackedFloat32Array = D.db_scale[dn]
		var want := PackedFloat32Array()
		for k in dims:
			want.append(D.features[D.db_row0[dn] + row * dims + k] / sc[k])
		# pose at f-1/60 then f (velocities: the export's central difference)
		bs.clear()
		bs.push(clip, f / 30.0 - 1.0 / 60.0, 0.0)
		bs.advance(0.0)
		bs.apply_to(sk)
		sk.force_update_all_bone_transforms()
		ph.reset()
		ph.update(1.0 / 30.0, sk, to_body)
		bs.clear()
		bs.push(clip, f / 30.0 + 1.0 / 60.0, 0.0)
		bs.advance(0.0)
		bs.apply_to(sk)
		sk.force_update_all_bone_transforms()
		ph.update(1.0 / 30.0, sk, to_body)
		# positions/axes at f exactly
		var vel: Dictionary = ph.pose["vel"].duplicate()
		bs.clear()
		bs.push(clip, f / 30.0, 0.0)
		bs.advance(0.0)
		bs.apply_to(sk)
		sk.force_update_all_bone_transforms()
		var pose := ph.update(0.0, sk, to_body)
		pose["vel"] = vel
		var path := root_path(clip)
		var tr := traj_from(path, f, bool(D.clip(clip)["loop"]))
		var q := AglsMotionMatcher.build_raw_query(sch, {"traj": tr, "mesh_yaw": float(path[f][1]),
			"origin": Vector3(path[f][0]), "pose": pose})
		for s in sch["subchannels"]:
			var o := int(s["offset"])
			var err := 0.0
			var mag := 0.0
			for k in int(s["dims"]):
				err = maxf(err, absf(q[o + k] - want[o + k]))
				mag = maxf(mag, absf(want[o + k]))
			var key := "%s %s %s" % [s["kind"], s.get("bone", ""), str(s.get("t", ""))]
			var rel := err / maxf(mag, 1e-3)
			if not worst.has(key) or rel > worst[key][0]:
				worst[key] = [rel, err, mag, "%s f%d" % [clip, f]]
	print("worst relative error per channel (|query - exported| / |exported|):")
	for key in worst:
		var w: Array = worst[key]
		var tol := 0.02 if key.begins_with("traj") else 0.35
		report("%-28s (abs %.3f of %.3f) %s" % [key, w[1], w[2], w[3]], w[0], tol)
	print("\n%s (%d failures)" % ["ALL PASS" if fails == 0 else "FAILURES", fails])
	model.free()
	quit(1 if fails else 0)

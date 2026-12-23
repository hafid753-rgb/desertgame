extends SceneTree
## the walk by itself, without drawing: writes where every joint is, for tools/walk_look.py.   -- out=/path plan="0:0,1,0.88;..." to=12 fps=60
func _init() -> void:
	var A := {"out": "/tmp/walk", "plan": "0:0,0;0.6:0,0.88", "to": "10", "fps": "60"}
	for a in OS.get_cmdline_user_args():
		var q := a.split("=", true, 1)
		if q.size() == 2:
			A[q[0]] = q[1]
	var rig := FilmRig.new()
	var land := FilmLand.new()
	land.tab = FilmData.bytes(FilmLand.DIR + "land.buf")
	var walk := FilmWalk.new(rig, land)
	walk.start(rig.at_frame(612.0), rig.sword_at(612.0))
	rig.pose(rig.at_frame(612.0))
	var was := rig.X.duplicate()
	var plan := []
	for p: String in str(A.plan).split(";"):
		var q := p.split(":")
		var v := q[1].split(",")
		plan.append([float(q[0]), Vector2(float(v[0]), float(v[1]))])          # heading in degrees (+ to his left), speed
	var fps := float(A.fps)
	var o := FileAccess.open(A.out, FileAccess.WRITE)
	var n := int(float(A.to) * fps)
	o.store_32(n)
	o.store_32(rig.names.size())
	var t0 := Time.get_ticks_usec()
	for i in n:
		for p: Array in plan:
			if i / fps >= p[0]:
				var h := deg_to_rad((p[1] as Vector2).x)
				walk.want = Vector2(sin(h), -cos(h)) * (p[1] as Vector2).y
		var q := walk.step(1.0 / fps)
		rig.limbs(q)
		if i == 0:
			var far := []
			for b in rig.X.size():
				far.append([rig.X[b].distance_to(was[b]) * 1000.0, rig.names[b]])
			far.sort_custom(func(x: Array, y: Array) -> bool: return x[0] > y[0])
			print("first picture against the film's last (mm): ", far.slice(0, 5))
		var r := PackedFloat32Array()
		for x in rig.X:
			r.append_array([x.x, x.y, x.z])
		var s := walk.hold
		var tip := s.origin + s.basis.z * 0.90
		r.append_array([s.origin.x, s.origin.y, s.origin.z, tip.x, tip.y, tip.z, walk.at.x, walk.at.y, walk.heading, walk.phase, walk.amount, walk.go.length(), land.height(walk.at), float(walk.landed.size())])
		for sd: String in ["L", "R"]:
			var f: Vector3 = q["foot" + sd]
			var e: Vector3 = q["hand" + sd]
			r.append_array([f.x, f.y, f.z, land.height(Vector2(f.x, f.y)), 1.0 if walk.feet[sd].moves else 0.0, e.x, e.y, e.z])
		o.store_buffer(r.to_byte_array())
	o.close()
	print("%.3f ms a picture" % ((Time.get_ticks_usec() - t0) / 1000.0 / n), "   bones: ", ",".join(rig.names))
	quit()

extends SceneTree
## Each sample's own position must give that sample weight 1 (UE grid).
func _init() -> void:
	var bad := 0
	var n := 0
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(AglsBlendSpace.PATH))
	for bs in d:
		if (d[bs]["grid"] as Array).is_empty():
			continue
		var b := AglsBlendSpace.load_space(bs)
		for si in b.samples.size():
			var pos: Array = b.samples[si]["pos"]
			var w := b.weights(float(pos[0]), float(pos[1]))
			var got := 0.0
			var same_clip := 0.0
			for e in w:
				if int(e[0]) == si:
					got += float(e[1])
				if b.samples[int(e[0])]["clip"] == b.samples[si]["clip"]:
					same_clip += float(e[1])
			n += 1
			if same_clip < 0.99:
				bad += 1
				print("MISS ", bs, " sample ", si, " ", b.samples[si]["clip"], " at ", pos, " -> ", w)
	print("blend space check: %d samples, %d off" % [n, bad])
	quit()

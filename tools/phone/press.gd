extends Node
## AGLS's clips pressed for the phone (Animation.compress, Unreal does the same
## with its own codec): a sixth of the memory, off by at most 0.02 degrees and
## 0.3 mm at the keys. One page to a clip: with more Godot 4.7 loses keys where
## a page ends. Written into the phone's project only (they are AGLS's data).
##   godot --headless --path build/phone res://tools_phone/press.tscn
const OUT := "res://game/shooter/phone/baked/"

func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	for s: String in AglsLibrary.SETS:
		if s != "agls_mm" and ResourceLoader.exists(AglsLibrary.SETS[s]):
			_press(AglsLibrary.library(s), s)
	var dir := "res://game/art/third_party/agls/"
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("agls_mmdb_") and f.ends_with(".glb"):
			var fam := f.trim_prefix("agls_mmdb_").trim_suffix(".glb")
			var src := (load(dir + f) as PackedScene).instantiate()
			var ap := src.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
			var lib := AnimationLibrary.new()
			for n in ap.get_animation_list():
				lib.add_animation(n, ap.get_animation(n).duplicate(true))
			src.free()
			_press(lib, "mmdb_" + fam)
	print("PRESSED")
	get_tree().quit()


func _press(lib: AnimationLibrary, name_: String) -> void:
	var worst := 0.0
	for n in lib.get_animation_list():
		var a := lib.get_animation(n)
		for t in range(a.get_track_count() - 1, -1, -1):
			if a.track_get_type(t) == Animation.TYPE_SCALE_3D:
				a.remove_track(t)
			elif a.track_get_type(t) == Animation.TYPE_ROTATION_3D:
				# two keys half a turn apart have two ways between them: a key in the middle says which
				var k := 0
				while k + 1 < a.track_get_key_count(t) and k < 4000:
					var q: Quaternion = a.track_get_key_value(t, k)
					var p: Quaternion = a.track_get_key_value(t, k + 1)
					var t0 := a.track_get_key_time(t, k)
					var t1 := a.track_get_key_time(t, k + 1)
					if absf(q.dot(p)) < 0.80 and t1 - t0 > 0.02:
						var m := snappedf((t0 + t1) * 0.5, 1.0 / 120.0)
						a.rotation_track_insert_key(t, m, a.rotation_track_interpolate(t, m))
					else:
						k += 1
		if a.get_track_count() == 0 or a.is_compressed() if a.has_method("is_compressed") else a.get_track_count() == 0:
			continue
		var raw := a.duplicate(true) as Animation
		a.compress(16 << 20, 120, 4.0)
		for t in raw.get_track_count():
			if raw.track_get_type(t) != Animation.TYPE_ROTATION_3D:
				continue
			for s in 7:
				var at := maxf(raw.length - 0.04, 0.0) * s / 6.0
				var q := raw.rotation_track_interpolate(t, at)
				var p := a.rotation_track_interpolate(t, at)
				if q.dot(p) < 0.0:
					p = -p
				worst = maxf(worst, rad_to_deg(2.0 * Vector4(q.x - p.x, q.y - p.y, q.z - p.z, q.w - p.w).length()))
	var e := ResourceSaver.save(lib, OUT + name_ + ".res", ResourceSaver.FLAG_COMPRESS)
	print("PRESS %-24s %4d clips, off by at most %.3f degrees, %d kB%s" % [name_, lib.get_animation_list().size(), worst, FileAccess.get_file_as_bytes(OUT + name_ + ".res").size() / 1024, "" if e == OK else "  NOT SAVED"])

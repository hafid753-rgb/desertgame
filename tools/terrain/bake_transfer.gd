extends SceneTree
## The sand's one diffuse bounce, worked out of the baked heights and kept beside
## them, so that the game need not do it at every start:
##   godot --headless --path . -s res://tools/terrain/bake_transfer.gd
## Run it again after tools/terrain/bake_dunes.py has made new heights.


func _init() -> void:
	var t := JourneyTerrain.new()
	var img := t.diffuse_transfer()
	var out := PackedByteArray()
	out.resize(8)
	out.encode_s64(0, hash(t.heights))
	out.append_array(img.get_data())
	var f := FileAccess.open(JourneyTerrain.DATA + "transfer.f16", FileAccess.WRITE)
	f.store_buffer(out)
	f.close()
	print("transfer.f16: %d x %d, %d bytes" % [img.get_width(), img.get_height(), out.size()])
	t.free()
	quit()

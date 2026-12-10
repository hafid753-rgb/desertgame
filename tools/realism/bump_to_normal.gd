extends Node
## Offline: Godot's own Image.bump_map_to_normal_map on Poly Haven's CC0
## displacement map. Args after --: <height png> <out png> <size> <scale>
func _ready() -> void:
	var a := OS.get_cmdline_user_args()
	var im := Image.load_from_file(a[0])
	im.convert(Image.FORMAT_RGBA8)
	im.resize(int(a[2]), int(a[2]), Image.INTERPOLATE_LANCZOS)
	im.bump_map_to_normal_map(float(a[3]))
	im.convert(Image.FORMAT_RGB8)
	print("save ", im.save_png(a[1]))
	get_tree().quit()

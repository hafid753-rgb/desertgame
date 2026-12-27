extends CanvasLayer
## The phone's first screen: something to see while the town is put together.
## The game itself is a child of the root, as on the PC, and this goes away.
const BEEN := "user://been_here"
var _on: ColorRect
var _word: Label
var _bar: ColorRect
var _t := 0.0
var _main: Node3D


func _ready() -> void:
	layer = 100
	_on = ColorRect.new()
	_on.color = Color(0.055, 0.045, 0.035)
	_on.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_on)
	_word = Label.new()
	_word.text = String(ProjectSettings.get_setting("application/config/name", "")).to_upper()
	_word.add_theme_font_size_override("font_size", 40)
	_word.add_theme_color_override("font_color", Color(0.93, 0.80, 0.62))
	_word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_word.set_anchors_preset(Control.PRESET_CENTER)
	_word.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_word.grow_vertical = Control.GROW_DIRECTION_BOTH
	_on.add_child(_word)
	_bar = ColorRect.new()
	_bar.color = Color(0.93, 0.80, 0.62, 0.8)
	_bar.set_anchors_preset(Control.PRESET_CENTER)
	_bar.position = Vector2(-90, 44)
	_bar.size = Vector2(4, 2)
	_on.add_child(_bar)
	# (the phone's graphics chip makes its programs once, the first time the game is opened, and keeps them)
	if not FileAccess.file_exists(BEEN):
		var l := Label.new()
		l.text = "The first start takes about a minute"
		l.add_theme_font_size_override("font_size", 14)
		l.add_theme_color_override("font_color", Color(0.93, 0.80, 0.62, 0.55))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.set_anchors_preset(Control.PRESET_CENTER)
		l.grow_horizontal = Control.GROW_DIRECTION_BOTH
		l.position.y += 74.0
		_on.add_child(l)
	for i in 4:
		await get_tree().process_frame
	_far(0.15)
	await get_tree().process_frame
	await get_tree().process_frame
	var s := load("res://game/shooter/zeina.tscn") as PackedScene
	_far(0.3)
	await get_tree().process_frame
	await get_tree().process_frame
	_main = s.instantiate()
	get_tree().root.add_child(_main)
	_far(0.7)
	while not _main.ready_for_play:
		await get_tree().process_frame
	_far(0.9)
	# (a moment for the first pictures: the graphics chip makes its programs now)
	for i in 50:
		await get_tree().process_frame
	_far(1.0)
	var been := FileAccess.open(BEEN, FileAccess.WRITE)
	if been:
		been.store_string("1")
	var w := create_tween()
	w.tween_property(_on, "modulate:a", 0.0, 0.7)
	await w.finished
	queue_free()


func _far(k: float) -> void:
	_bar.size = Vector2(180.0 * k, 2.0)
	print("[start] %d %% after %d ms, %d MB" % [int(k * 100), Time.get_ticks_msec(), OS.get_static_memory_usage() / 1048576])

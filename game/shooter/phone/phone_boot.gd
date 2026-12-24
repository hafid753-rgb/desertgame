extends Control
## The phone build's first scene: a word on the screen while the town loads.
const TOWN := "res://game/shooter/tevragh_zeina.tscn"


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var back := ColorRect.new()
	back.color = Color(0.07, 0.055, 0.045)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	var l := Label.new()
	l.text = "Nouakchott\nLoading, this can take a minute ..."
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.add_theme_font_size_override("font_size", 28)
	add_child(l)
	for i in 4:
		await get_tree().process_frame
	get_tree().change_scene_to_file(TOWN)

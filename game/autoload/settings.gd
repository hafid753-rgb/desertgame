extends Node
## Player-facing settings, saved to user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"
const BUTTON_SCALES: Array[float] = [0.85, 1.0, 1.2]

var left_handed: bool = false
var button_scale_index: int = 1
var show_debug: bool = true
var sound_on: bool = true
## Graphics quality (spec 09): 0 Low, 1 Balanced, 2 High.
const QUALITY_NAMES: Array[String] = ["Low", "Balanced", "High"]
var quality: int = 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		left_handed = cfg.get_value("controls", "left_handed", left_handed)
		button_scale_index = clampi(cfg.get_value("controls", "button_scale_index", button_scale_index), 0, BUTTON_SCALES.size() - 1)
		show_debug = cfg.get_value("display", "show_debug", show_debug)
		sound_on = cfg.get_value("audio", "sound_on", sound_on)
		quality = clampi(cfg.get_value("display", "quality", quality), 0, 2)
		if cfg.has_section_key("display", "full_screen") and is_computer() and cfg.get_value("display", "full_screen") != is_full_screen():
			set_full_screen(not is_full_screen())
	_apply()


## A window that can be made as large as the screen: a computer's, not a phone's
## and not that of a test without a screen.
func is_computer() -> bool:
	return not OS.has_feature("mobile") and DisplayServer.get_name() != "headless"


func is_full_screen() -> bool:
	return DisplayServer.window_get_mode() >= DisplayServer.WINDOW_MODE_FULLSCREEN


func set_full_screen(on: bool) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if on else DisplayServer.WINDOW_MODE_WINDOWED)


func button_scale() -> float:
	return BUTTON_SCALES[button_scale_index]


func save() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("controls", "left_handed", left_handed)
	cfg.set_value("controls", "button_scale_index", button_scale_index)
	cfg.set_value("display", "show_debug", show_debug)
	cfg.set_value("audio", "sound_on", sound_on)
	cfg.set_value("display", "quality", quality)
	if is_computer():
		cfg.set_value("display", "full_screen", is_full_screen())
	cfg.save(PATH)
	_apply()
	changed.emit()


func _apply() -> void:
	var bus := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_mute(bus, not sound_on)

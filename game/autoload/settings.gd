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


## The first apps for Macs kept their things in a folder of the engine's, the later ones have one of their own: what was saved there comes along.
static func bring_along() -> void:
	if OS.has_feature("editor") or not ProjectSettings.get_setting("application/config/use_custom_user_dir", false):
		return
	var old := OS.get_data_dir().path_join("Godot/app_userdata").path_join(ProjectSettings.get_setting("application/config/name"))
	for f: String in ["settings.cfg", "hafid_north.json"]:
		if FileAccess.file_exists(old.path_join(f)) and not FileAccess.file_exists("user://" + f):
			DirAccess.copy_absolute(old.path_join(f), OS.get_user_data_dir().path_join(f))


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	bring_along()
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

class_name JourneySave
extends RefCounted
## The demo's save: the last well the boy drank from and the time of day.
## user://journey.json — small on purpose; one file, one owner.

static var path := "user://journey.json"


static func save_checkpoint(well_id: String, at: Vector3, time_of_day: float) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"well": well_id, "pos": [at.x, at.y, at.z], "time": time_of_day,
		"saved_at": Time.get_unix_time_from_system()}))


static func load_checkpoint() -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if d is Dictionary else {}


static func clear() -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

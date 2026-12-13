## Home chooses a paint on the first visit to each vehicle in this app session.
extends RefCounted

const Roster := preload("res://app_state/vehicle_roster.gd")

var _current := {}
var _rng := RandomNumberGenerator.new()
var _history_prefix: String


func _init(preferences_path: String, writable: bool) -> void:
	if writable:
		_history_prefix = preferences_path + ".last-paint-"


func choose(vehicle: String, choices: Array, favorite: Variant) -> String:
	if choices.is_empty():
		return ""
	var ids := PackedStringArray()
	for choice: Dictionary in choices:
		ids.append(choice.id)
	# The aircraft builder represents the first manifest livery as the default asset.
	if not Roster.is_activity(vehicle):
		ids[0] = ""
	if _current.has(vehicle) and ids.has(_current[vehicle]):
		return _current[vehicle]
	if favorite is String and ids.has(favorite):
		remember(vehicle, favorite)
		return favorite
	if ids.size() == 1:
		return ids[0]
	var path := _history_prefix + vehicle
	if not _history_prefix.is_empty() and FileAccess.file_exists(path):
		var previous := FileAccess.get_file_as_string(path)
		var index := ids.find(previous)
		if index >= 0:
			ids.remove_at(index)
	var selected := ids[_rng.randi_range(0, ids.size() - 1)]
	remember(vehicle, selected)
	return selected


func remember(vehicle: String, paint: String) -> void:
	if _current.get(vehicle) == paint:
		return
	_current[vehicle] = paint
	if not _history_prefix.is_empty():
		var file := FileAccess.open(_history_prefix + vehicle, FileAccess.WRITE)
		if file == null or not file.store_string(paint):
			push_warning("Could not save the last paint for %s. The next startup may repeat it." % vehicle)

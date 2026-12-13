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
	return _resolve(vehicle, choices, favorite, _rng, true)


func _resolve(vehicle: String, choices: Array, favorite: Variant, rng: RandomNumberGenerator, commit: bool) -> String:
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
		if commit: remember(vehicle, favorite)
		return favorite
	if ids.size() == 1:
		return ids[0]
	var path := _history_prefix + vehicle
	if not _history_prefix.is_empty() and FileAccess.file_exists(path):
		var previous := FileAccess.get_file_as_string(path)
		var index := ids.find(previous)
		if index >= 0:
			ids.remove_at(index)
	var selected := ids[rng.randi_range(0, ids.size() - 1)]
	if commit: remember(vehicle, selected)
	return selected


## Previewing an ordered pair can anticipate the normal session's two draws.
## Only the foreground chooser can advance that session or write its history.
func lookahead_rng() -> RandomNumberGenerator:
	var copy := RandomNumberGenerator.new()
	copy.seed = _rng.seed
	copy.state = _rng.state
	return copy


## Read-only prediction over stock inventory. An empty string is a real factory
## paint. Null means the first foreground choice can still depend on history or RNG.
func peek_stock(vehicle: String, choices: Array, favorite: Variant, may_have_installed_skins: bool, preview_rng: RandomNumberGenerator = null) -> Variant:
	var ids := PackedStringArray()
	for option: Dictionary in choices:
		ids.append(str(option.id))
	if not ids.is_empty() and not Roster.is_activity(vehicle):
		ids[0] = ""
	var remembered: Variant = _current.get(vehicle)
	if remembered != null:
		return remembered if ids.has(remembered) else null
	if favorite is String and ids.has(favorite):
		return favorite
	if not may_have_installed_skins and ids.size() <= 1:
		return "" if ids.is_empty() else ids[0]
	if not may_have_installed_skins and preview_rng != null:
		return _resolve(vehicle, choices, favorite, preview_rng, false)
	return null


func remember(vehicle: String, paint: String) -> void:
	if _current.get(vehicle) == paint:
		return
	_current[vehicle] = paint
	if not _history_prefix.is_empty():
		var file := FileAccess.open(_history_prefix + vehicle, FileAccess.WRITE)
		if file == null or not file.store_string(paint):
			push_warning("Could not save the last paint for %s. The next startup may repeat it." % vehicle)

## Home chooses a paint on the first visit to each vehicle in this app session.
extends RefCounted

const Roster := preload("res://app_state/vehicle_roster.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const AirplaneBuilder := preload("res://render/airplane.gd")

var _current := {}
var _rng := RandomNumberGenerator.new()
var _history_prefix: String


func _init(preferences_path: String, writable: bool) -> void:
	if writable:
		_history_prefix = preferences_path + ".last-paint-"


## Offline consumers need every selectable airframe, including variant cards
## nested under one Home roster entry.
static func stock_vehicles() -> PackedStringArray:
	var vehicles := Roster.ids()
	for base: String in Catalog.player_ids():
		for variant: String in Catalog.variants(base):
			if not vehicles.has(variant) and Catalog.is_player_selectable(variant):
				vehicles.append(variant)
	return vehicles


## Keep provider order, labels and thumbnails. Speculation never reads player archives.
static func choices_for(vehicle: String, stock_only := false) -> Array:
	if Roster.is_activity(vehicle):
		return Roster.skin_choices(vehicle)
	return AirplaneBuilder.stock_livery_choices(vehicle) if stock_only else AirplaneBuilder.livery_choices(vehicle)


## Aircraft build the first manifest livery as the default asset. Activities
## retain the provider's ID, including the blimp's named default.
static func build_id(choices: Array, card: int, activity: bool) -> String:
	return "" if card == 0 and not activity else str(choices[card].id)


static func build_ids(vehicle: String, choices: Array) -> PackedStringArray:
	var ids := PackedStringArray()
	var activity := Roster.is_activity(vehicle)
	for card in choices.size():
		ids.append(build_id(choices, card, activity))
	return ids


func choose(vehicle: String, choices: Array, favorite: Variant) -> String:
	return _resolve(vehicle, choices, favorite, _rng, true)


func _resolve(vehicle: String, choices: Array, favorite: Variant, rng: RandomNumberGenerator, commit: bool) -> String:
	if choices.is_empty():
		return ""
	var ids := build_ids(vehicle, choices)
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
	var ids := build_ids(vehicle, choices)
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

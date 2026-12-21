## FWU-61. Keep the session probe's catalog, battery and native checks on both
## arms. Only the comparison arm loads the temporary aircraft file.
extends "../../performance/session_probe.gd"

var _without := ""


func _parse_extra(option: String, value: String) -> bool:
	if option != "without" or not value.begins_with("res://data/aircraft/fwu61-"):
		return false
	_without = value
	return true


func _parse() -> bool:
	if not super._parse():
		return false
	if not _battery_explicit or _backend_requested != "native":
		return _fail("FWU-61 requires explicit battery mode and native execution")
	if not _without.is_empty():
		_aircraft_data = _without
		_aircraft_data_sha256 = FileAccess.get_sha256(_aircraft_data)
		if _aircraft_data_sha256.is_empty():
			return _fail("missing comparison aircraft")
	return true

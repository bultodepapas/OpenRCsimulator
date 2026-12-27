## SG-03. Shared entry for the optional airborne Minuet scene and its thermal card.
extends RefCounted

const DATA := "res://data/aircraft/glider/minuet_e.json"
const Thermal := preload("res://vehicles/glider/thermal.gd")
const ENTRY_MPS := 10.0


static func prepare(flight: Node, weather: Dictionary) -> String:
	if not weather.is_empty() and not flight.setup_weather(weather):
		return flight.weather_error
	flight.setup(DATA, "minuet_e")
	if not flight.is_flyable() or not flight.battery_is_dynamic():
		return "Minuet unavailable. " + flight.pause_reason + " " + flight.start_error
	flight.set_start_altitude(Thermal.HEIGHT_M)
	if not weather.is_empty():
		var trim: Dictionary = flight.trim_at(ENTRY_MPS, "glide")
		if not trim.ok: return trim.message
	flight.reset()
	if not flight.is_flyable() or not flight.start_error.is_empty():
		return "Minuet reset failed. " + flight.start_error
	return ""

## CAM-FPV-03a/05a: detached simulation readouts and project-authored OSD screens.
## Field IDs include the physical quantity and unit. Missing or invalid readings get a
## placeholder. The adapter supplies one observed pack and the accepted throttle command.
extends RefCounted

const Units := preload("res://render/overlays/units.gd")
const QuadOsd := preload("res://vehicles/multirotor/osd_model.gd")

const PROFILES := ["off", "openrc", "inav", "ardupilot"]
const UNIT_SYSTEMS := ["metric", "imperial", "aviation"]
const SCREEN_COUNT := 4
const GRID := Vector2i(30, 16)
const GLYPH := Vector2i(12, 18)
const MPS_PER_KNOT := 1852.0 / 3600.0

## The INAV-style default places altitude and voltage at the top and throttle beneath.
## The ArduPilot-style default places voltage at top right, height at mid right, and
## speeds at lower left. ASCII labels preserve the real OpenRC datum and speed kinds.
## A negative column is a right-aligned boundary measured from the grid's right edge.
const POSITIONS := {
	"openrc": {
		"source": Vector2i(1, 1), "pack_voltage_v": Vector2i(-1, 1),
		"local_alt_m": Vector2i(-1, 4), "eas_mps": Vector2i(1, 4),
		"agl_m": Vector2i(-1, 11), "tas_mps": Vector2i(1, 11),
		"throttle_ratio": Vector2i(-1, 13), "groundspeed_mps": Vector2i(1, 13),
		"sim_time": Vector2i(1, 14)
	},
	"inav": {
		"agl_m": Vector2i(1, 0), "pack_voltage_v": Vector2i(13, 0),
		"groundspeed_mps": Vector2i(-1, 1), "throttle_ratio": Vector2i(1, 2),
		"tas_mps": Vector2i(-1, 3), "local_alt_m": Vector2i(1, 4),
		"sim_time": Vector2i(1, 14), "source": Vector2i(-1, 14)
	},
	"ardupilot": {
		"pack_voltage_v": Vector2i(-1, 1), "source": Vector2i(1, 1),
		"agl_m": Vector2i(-1, 7), "local_alt_m": Vector2i(-1, 8),
		"throttle_ratio": Vector2i(-1, 11), "sim_time": Vector2i(-1, 14),
		"tas_mps": Vector2i(2, 12), "eas_mps": Vector2i(2, 13),
		"groundspeed_mps": Vector2i(2, 14)
	},
}

## Each profile keeps four independent page identities. The player selects pages;
## firmware modes, arming events and GPS status are never inferred from page selection.
const SCREENS := {
	"openrc": [
		["source", "tas_mps", "agl_m", "groundspeed_mps", "sim_time"],
		["source", "tas_mps", "eas_mps", "groundspeed_mps", "agl_m", "local_alt_m"],
		["source", "pack_voltage_v", "throttle_ratio", "sim_time"],
		["source", "agl_m", "local_alt_m", "pack_voltage_v", "tas_mps", "groundspeed_mps", "throttle_ratio", "sim_time"],
	],
	"inav": [
		["agl_m", "pack_voltage_v", "throttle_ratio", "sim_time", "source"],
		["agl_m", "tas_mps", "groundspeed_mps", "local_alt_m", "source"],
		["pack_voltage_v", "throttle_ratio", "sim_time", "source"],
		["agl_m", "pack_voltage_v", "tas_mps", "groundspeed_mps", "throttle_ratio", "local_alt_m", "sim_time", "source"],
	],
	"ardupilot": [
		["source", "pack_voltage_v", "agl_m", "throttle_ratio", "groundspeed_mps"],
		["source", "local_alt_m", "eas_mps", "groundspeed_mps", "sim_time"],
		["source", "pack_voltage_v", "throttle_ratio", "sim_time"],
		["source", "pack_voltage_v", "agl_m", "local_alt_m", "throttle_ratio", "tas_mps", "eas_mps", "groundspeed_mps", "sim_time"],
	],
}


static func valid_config(profile: String, screen: int, units: String) -> bool:
	return profile in PROFILES and screen >= 1 and screen <= SCREEN_COUNT and units in UNIT_SYSTEMS


## Return grid cells in paint order. Every string occupies one row and fits its slot.
static func compose(profile: String, screen: int, units: String, readings: Dictionary, time_s: float) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if profile == "off" or not valid_config(profile, screen, units):
		return rows
	for id: String in SCREENS[profile][screen - 1]:
		var text := _field_text(id, readings, time_s, units)
		var cell: Vector2i = POSITIONS[profile][id]
		if cell.x < 0:
			cell.x = GRID.x + cell.x - text.length()
		if fits(cell, text.length()):
			rows.append({id = id, cell = cell, text = text})
	return rows


static func fits(cell: Vector2i, width: int) -> bool:
	return width > 0 and cell.x >= 0 and cell.x <= GRID.x - width and cell.y >= 0 and cell.y < GRID.y


## Fit the original display glyph aspect within the actual video rectangle and keep
## a small safe margin. Coordinates are local CanvasItem pixels, including the inset.
static func grid_rect(video: Rect2) -> Rect2:
	if not video.is_finite() or not video.has_area():
		return Rect2()
	var design := Vector2(GRID * GLYPH)
	var zoom := minf(video.size.x / design.x, video.size.y / design.y) * 0.96
	var extent := design * zoom
	return Rect2(video.get_center() - extent * 0.5, extent)


static func _field_text(id: String, readings: Dictionary, time_s: float, units: String) -> String:
	if id == "source":
		return "OPENRC SIM"
	if id == "sim_time":
		if time_s >= 600000.0:
			return "SIM OVR"
		return "SIM " + QuadOsd.clock_text(time_s)
	var raw: Variant = readings.get(id)
	var value := NAN
	if typeof(raw) in [TYPE_INT, TYPE_FLOAT] and is_finite(float(raw)):
		value = float(raw)
	match id:
		"tas_mps", "eas_mps", "groundspeed_mps":
			var kind: String = {"tas_mps": "TAS", "eas_mps": "EAS", "groundspeed_mps": "GS"}[id]
			var pair := [value / MPS_PER_KNOT, "KT"] if units == "aviation" else Units.speed(value, units)
			return "%s %s %s" % [kind, _number(float(pair[0]) if value >= 0.0 else NAN), str(pair[1]).to_upper()]
		"agl_m", "local_alt_m":
			var pair := Units.length(value, "imperial" if units == "aviation" else units)
			return "%s %s %s" % ["AGL" if id == "agl_m" else "LOC", _number(float(pair[0])), str(pair[1]).to_upper()]
		"pack_voltage_v":
			return "PACK %s V" % _number(value if value >= 0.0 else NAN, 1)
		"throttle_ratio":
			return "THR CMD %s%%" % _number(value * 100.0 if value >= 0.0 and value <= 1.0 else NAN)
	return ""


## Limit the numeric footprint before formatting so malformed or extreme values
## cannot overwrite an adjacent instrument. Signed heights still admit real negatives.
static func _number(value: float, decimals := 0) -> String:
	if not is_finite(value):
		return "--"
	var rounded := snappedf(value, 0.1 if decimals == 1 else 1.0)
	if rounded < -999.0 or rounded > 9999.0:
		return "OVR"
	return String.num(rounded, decimals).pad_decimals(decimals)

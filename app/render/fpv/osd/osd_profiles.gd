## CAM-FPV-03a/05a: detached simulation readouts and project-authored OSD screens.
## Field IDs include the physical quantity and unit. Missing or invalid readings get a
## placeholder. The adapter supplies one observed pack and the accepted throttle command.
extends RefCounted

const Layout := preload("res://render/fpv/osd/layout.gd")
const Units := preload("res://render/overlays/units.gd")
const QuadOsd := preload("res://vehicles/multirotor/osd_model.gd")

enum QuadPage { LEGACY, INAV, MANUAL, MANUAL_WITH_SUMMARY }

const PROFILES := ["off", "openrc", "inav", "ardupilot"]
const UNIT_SYSTEMS := ["metric", "imperial", "aviation"]
const SCREEN_COUNT := 4
const GRID := Layout.GRID
const GLYPH := Vector2i(12, 18)
const MPS_PER_KNOT := QuadOsd.MPS_PER_KNOT

const POSITIONS := Layout.POSITIONS
const SCREENS := Layout.SCREENS


static func valid_config(profile: String, screen: int, units: String) -> bool:
	return profile in PROFILES and screen >= 1 and screen <= SCREEN_COUNT and units in UNIT_SYSTEMS


static func valid_layouts(value: Variant) -> bool:
	return Layout.valid(value)


## Return grid cells in paint order. Every string occupies one row and fits its slot.
static func compose(profile: String, screen: int, units: String, readings: Dictionary, time_s: float,
		page: Dictionary = {}) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	if profile == "off" or not valid_config(profile, screen, units):
		return rows
	for id: String in Layout.visible_ids(profile, screen, page):
		var text := _field_text(id, readings, time_s, units)
		var rect := Layout.footprint(profile, id, page, text.length())
		if Rect2i(Vector2i.ZERO, GRID).encloses(rect):
			rows.append({id = id, cell = rect.position, text = text})
	return rows


static func fits(cell: Vector2i, width: int) -> bool:
	return width > 0 and cell.x >= 0 and cell.x <= GRID.x - width and cell.y >= 0 and cell.y < GRID.y


## Fit the original display glyph aspect within the actual video rectangle and keep
## a small safe margin. Coordinates are local CanvasItem pixels, including the inset.
static func grid_rect(video: Rect2, margin_percent := Layout.DEFAULT_MARGIN) -> Rect2:
	if not video.is_finite() or not video.has_area():
		return Rect2()
	var design := Vector2(GRID * GLYPH)
	var zoom := minf(video.size.x / design.x, video.size.y / design.y) * (1.0 - 0.02 * margin_percent)
	var extent := design * zoom
	return Rect2(video.get_center() - extent * 0.5, extent)


static func _field_text(id: String, readings: Dictionary, time_s: float, units: String) -> String:
	if id == "gimbal":
		return gimbal_text(readings.get(id))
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
		"last_flight_s":
			return "LAST OVR" if value >= 600000.0 else "LAST " + QuadOsd.clock_text(value)
		"tas_mps", "eas_mps", "groundspeed_mps":
			var kind: String = {"tas_mps": "TAS", "eas_mps": "EAS", "groundspeed_mps": "GS"}[id]
			var pair := [value / MPS_PER_KNOT, "KT"] if units == "aviation" else Units.speed(value, units)
			return "%s %s %s" % [kind, _number(float(pair[0]) if value >= 0.0 else NAN), str(pair[1]).to_upper()]
		"agl_m", "local_alt_m":
			var pair := Units.length(value, "imperial" if units == "aviation" else units)
			return "%s %s %s" % ["AGL" if id == "agl_m" else "LOC", _number(float(pair[0])), str(pair[1]).to_upper()]
		"heading_deg", "course_deg":
			var degrees := "%03d" % (roundi(value) % 360) if value >= 0.0 and value < 360.0 else "--"
			return "%s %s DEG" % ["HDG" if id == "heading_deg" else "TRK", degrees]
		"climb_mps":
			var pair := Units.vertical(value, "metric" if units == "metric" else "imperial")
			var number := _number(float(pair[0]), 1 if units == "metric" else 0)
			if number.is_valid_float() and number.to_float() > 0.0:
				number = "+" + number
			return "VSI %s %s" % [number, str(pair[1]).to_upper()]
		"pack_current_a":
			return "CUR %s A" % _number(value, 1)
		"pack_power_w":
			return "PWR %s W" % _number(value)
		"used_mah":
			return "USED %s MAH" % _number(value if value >= 0.0 else NAN)
		"instant_mah_km":
			var per_unit := value
			var unit := "KM"
			if units == "imperial":
				per_unit *= 1.609344
				unit = "MI"
			elif units == "aviation":
				per_unit *= 1.852
				unit = "NM"
			return "EFF %s MAH/%s" % [_number(per_unit), unit]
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

## Show the accepted joint angles in degrees. Saturation belongs to the mount owner.
static func gimbal_text(status: Variant) -> String:
	if not status is Dictionary:
		return "GIMBAL --"
	if status.get("mode") == "fixed":
		return "RIGID"
	var angles: Variant = status.get("achieved_deg")
	if typeof(angles) not in [TYPE_VECTOR2, TYPE_VECTOR3] or not angles.is_finite():
		return "GIMBAL --"
	if absf(angles.x) > 180.0 or absf(angles.y) > 180.0:
		return "GIMBAL --"
	var out := "PAN %d TILT %d" % [roundi(angles.x), roundi(angles.y)]
	if typeof(angles) == TYPE_VECTOR3:
		if absf(angles.z) > 180.0:
			return "GIMBAL --"
		out += " R%d" % roundi(angles.z)
	var stops: Array = status.get("at_limit", [])
	if true in stops or status.get("limited", Vector3i.ZERO) != Vector3i.ZERO:
		out += " LIM"
	return out

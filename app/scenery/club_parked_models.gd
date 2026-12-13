## SC-09-R3: compact, static exteriors generated from posed stock aircraft.
extends RefCounted

const Stock = preload("res://scenery/parked_aircraft.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const DIR := "res://assets/scenery/parked-shells"
const EXTRA_INFO := {
	"stik-electric-6s": true, "extra-300-electric": true, "guaro3d-twin-porter": true,
	"f4u-corsair-250": true, "moonrunner-x99": true,
}

static func supports(aircraft: String) -> bool:
	return Stock.AIRCRAFT.has(aircraft) or EXTRA_INFO.has(aircraft)

static func paints(aircraft: String) -> PackedStringArray:
	if not supports(aircraft):
		return PackedStringArray()
	var result := PackedStringArray(["", "club_sunburst", "club_regatta"])
	if aircraft == Catalog.DEFAULT_ID:
		result.append("honeybee")
	return result

## Values survive Compatibility's 8-bit instance data and the colour scheme thresholds.
static func paint_index(paint: String) -> float:
	match paint:
		"club_sunburst": return 0.5
		"club_regatta": return 1.0
	return 0.0

static func info(aircraft: String, configuration: String = "assembled") -> Dictionary:
	if Stock.AIRCRAFT.has(aircraft):
		return Stock.info(aircraft, configuration)
	if not EXTRA_INFO.has(aircraft) or configuration != "assembled":
		return {}
	var text := FileAccess.get_file_as_string("%s/%s_assembled.json" % [Stock.DIR, aircraft])
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}

static func mesh(aircraft: String, configuration: String, detail: String, paint: String = "") -> ArrayMesh:
	var path := mesh_path(aircraft, configuration, detail, paint)
	return load(path) as ArrayMesh if not path.is_empty() else null

static func mesh_path(aircraft: String, configuration: String, detail: String, paint: String = "") -> String:
	if not supports(aircraft):
		return ""
	if configuration != "assembled" and not (configuration == "service" and aircraft == Catalog.DEFAULT_ID):
		return ""
	var tier := "standard"
	match detail:
		"low", "lightweight", "light": tier = "low"
		"high", "detailed", "extreme": tier = "high"
	# In High the factory fleet can retain the original UV-mapped coverings,
	# metal engine parts and glazing from the already shipped posed snapshot.
	if tier == "standard" and aircraft == "p51d-mustang-120" and paint.is_empty():
		return Stock.mesh_path(aircraft, configuration)
	if tier == "high" and paint.is_empty() and Stock.AIRCRAFT.has(aircraft) and aircraft not in [Catalog.DEFAULT_ID, "gp-extra-300s-60"]:
		return Stock.mesh_path(aircraft, configuration)
	var variant := "_honeybee" if paint == "honeybee" and aircraft == Catalog.DEFAULT_ID and configuration == "assembled" else ""
	return "%s/%s_%s%s_%s.res" % [DIR, aircraft, configuration, variant, tier]

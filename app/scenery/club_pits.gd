## Stock Club pit layout. Resolve once per Home visit; rendering and contacts consume the same records.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Models := preload("res://scenery/club_parked_models.gd")
const Equipment := preload("res://scenery/club_pit_equipment.gd")

static var _visit_seed := -1

static func next_visit() -> void:
	_visit_seed = int(Time.get_ticks_usec())

static func selection(enabled: bool, seed_text: String = "") -> Dictionary:
	if not enabled:
		return {version = 1, enabled = false}
	# Apple Silicon's native admission is tied to an exact stock obstacle inventory.
	if OS.get_name() == "macOS" and Engine.get_architecture_name() == "arm64" and seed_text.is_empty():
		return {}
	if seed_text.is_empty() and _visit_seed < 0:
		next_visit()
	var seed_value := str(_visit_seed) if seed_text.is_empty() else seed_text
	var roster := Catalog.player_entries().filter(func(item: Dictionary) -> bool:
		return not Catalog.is_rotorcraft(item.id) and Models.supports(item.id))
	if roster.is_empty():
		return {}
	var id := str(roster[_draw(seed_value, "airplane", roster.size())].id)
	var schemes := Models.paints(id)
	var paint := "" if schemes.is_empty() else str(schemes[_draw(seed_value, "paint", schemes.size())])
	return {version = 1, enabled = true, aircraft = id, paint = paint,
		cargo = "blimp" if _draw(seed_value, "cargo", 2) == 0 else "fuselage"}

static func _draw(seed_value: String, stream: String, count: int) -> int:
	return (seed_value + "/" + stream).sha256_text().left(8).hex_to_int() % count

static func valid(layout: Variant) -> bool:
	if typeof(layout) != TYPE_DICTIONARY: return false
	if layout.is_empty(): return true # legacy stock inventory
	if layout.get("version") != 1 or typeof(layout.get("enabled")) != TYPE_BOOL: return false
	if not layout.enabled: return layout.size() == 2
	if typeof(layout.get("aircraft")) != TYPE_STRING or not Models.supports(layout.aircraft): return false
	return layout.get("cargo") in ["blimp", "fuselage"] and typeof(layout.get("paint")) == TYPE_STRING and (
		layout.paint == "" or layout.paint in Models.paints(layout.aircraft))

## The loader result is immutable to its other users. Decorate only its top-level group list.
static func apply(scenery: Dictionary, layout: Dictionary) -> Dictionary:
	if layout.is_empty(): return scenery
	var result := scenery.duplicate()
	var groups: Array = []
	for group: Dictionary in scenery.groups:
		if group.type == "fleet" and (not layout.enabled or (layout.cargo == "fuselage" and group.id == "fleet-large-jet")):
			continue
		if group.id == "fleet-micro-jets":
			var pair: Dictionary = group.duplicate(true)
			for placement: Dictionary in pair.placements:
				if placement.east > 0:
					placement.aircraft = "guaro3d-twin-porter"
					placement.scale = 1.0
					placement.paint = "club_regatta"
				else:
					placement.paint = "club_sunburst"
			groups.append(pair)
		else:
			groups.append(group)
	if layout.enabled:
		groups.append({id = "pilot-wait", type = "fleet", zone = "pilot_line", placements = [
			{north = 0.0, east = -6.0, heading = 53.0, scale = 1.0, elevation = 0.0,
			configuration = "assembled", aircraft = layout.aircraft, paint = layout.paint}]})
		groups.append({id = "pit-equipment", type = "pit_equipment", placements = Equipment.placements(layout.cargo)})
	result.groups = groups
	result.club_pits = layout.duplicate()
	return result

## Stock Club pit layout. Resolve once per Home visit; rendering and contacts consume the same records.
extends RefCounted

const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Models := preload("res://scenery/club_parked_models.gd")
const Equipment := preload("res://scenery/club_pit_equipment.gd")
const RaceVenue := preload("res://scenery/race_venue.gd")
const Property := preload("res://scenery/club_property.gd")
# Read on macOS only.
static var MacSource: GDScript:
	get: return load("res://sim/native_macos_admission.gd")
static var MacPackage: GDScript:
	get: return load("res://sim/native_macos_package_admission.gd")


## A fixed-inventory flight uses the original field for both visuals and contacts.
## Its owner restores this switch before the next Home preview.
static var stock_inventory := false
static var _visit_seed := -1
static var _installation_checked := false
static var _installation_complete := false

static func next_visit() -> void:
	_visit_seed = int(Time.get_ticks_usec())

## The visit's installation: the parked layout, plus `race_venue` when the drone race ground stands (race_venue.gd) and
## `property` when the club's own land does (club_property.gd).
static func selection(enabled: bool, seed_text: String = "", launch: Dictionary = {}) -> Dictionary:
	if stock_inventory:
		return {}
	var layout := _parked_selection(enabled, seed_text, launch)
	if RaceVenue.wanted(launch, _visit_seed >= 0, _uses_pinned_mac_layout()):
		layout.race_venue = RaceVenue.record()
	if Property.wanted(launch, _visit_seed >= 0, _uses_pinned_mac_layout()):
		layout.property = Property.record()
	return layout


static func _parked_selection(enabled: bool, seed_text: String, launch: Dictionary) -> Dictionary:
	if not enabled:
		return {version = 1, enabled = false}
	# Packaged diagnostics pass through Home startup. Ignore the visit clock
	# so separate processes use the same stock obstacles as standalone probes.
	if seed_text.is_empty() and (launch.has("trace") or launch.has("native-qualification") or launch.has("flight-log-cli")):
		return {}
	# Apple Silicon's native admission is tied to an exact stock obstacle inventory.
	if seed_text.is_empty() and _uses_pinned_mac_layout():
		return {}
	# Only AppRoot starts a visit. Standalone solver and replay tools have
	# no visit clock and must reconstruct the qualified stock inventory.
	if seed_text.is_empty() and _visit_seed < 0:
		return {}
	var seed_value := str(_visit_seed) if seed_text.is_empty() else seed_text
	var roster := Catalog.player_entries().filter(func(item: Dictionary) -> bool:
		return not Catalog.is_rotorcraft(item.id) and Models.supports(item.id))
	if not _installation_checked:
		_installation_complete = _check_installation(roster)
		_installation_checked = true
		if not _installation_complete:
			push_warning("Club pit equipment is incomplete. The field will use the layout without parked aircraft.")
	if not _installation_complete:
		return {version = 1, enabled = false}
	var id := str(roster[_draw(seed_value, "airplane", roster.size())].id)
	var schemes := Models.paints(id)
	var paint := "" if schemes.is_empty() else str(schemes[_draw(seed_value, "paint", schemes.size())])
	return {version = 1, enabled = true, aircraft = id, paint = paint,
		cargo = "blimp" if _draw(seed_value, "cargo", 2) == 0 else "fuselage"}

## Check packaged paths once without loading any render mesh. Both world builders
## receive the same usable inventory even if a partial installation is missing a tier.
static func _check_installation(roster: Array) -> bool:
	if roster.is_empty() or not FileAccess.file_exists(Equipment.CONTACTS):
		return false
	for item: Dictionary in roster:
		var id := str(item.id)
		if Models.info(id).get("collision_parts", []).is_empty():
			return false
		for tier: String in ["low", "standard", "high"]:
			if not ResourceLoader.exists(Models.mesh_path(id, "assembled", tier)) \
					or not ResourceLoader.exists(Models.mesh_path(id, "assembled", tier, "club_regatta")):
				return false
			if id == Catalog.DEFAULT_ID and (not ResourceLoader.exists(Models.mesh_path(id, "service", tier))
					or not ResourceLoader.exists(Models.mesh_path(id, "assembled", tier, "honeybee"))):
				return false
	for kind: String in Equipment.KINDS:
		for tier: String in ["low", "standard", "high"]:
			if not ResourceLoader.exists(Equipment.mesh_path(kind, tier)):
				return false
	return true

## Source installs can select native physics with a build receipt alone. Keep
## Home on the same collision inventory as the standalone qualification run.
## NativeStage still validates the installation and the complete world.
static func _uses_pinned_mac_layout() -> bool:
	if OS.get_name() != "macOS" or Engine.get_architecture_name() != "arm64":
		return false
	if not OS.has_feature("template_release"):
		return FileAccess.file_exists(MacSource.RECEIPT) or FileAccess.file_exists(MacSource.PATH)
	var bundle := OS.get_executable_path().get_base_dir().get_base_dir().get_base_dir()
	return FileAccess.file_exists(bundle + MacPackage.MARKER_SUFFIX)

static func _draw(seed_value: String, stream: String, count: int) -> int:
	return (seed_value + "/" + stream).sha256_text().left(8).hex_to_int() % count

static func valid(layout: Variant) -> bool:
	if typeof(layout) != TYPE_DICTIONARY: return false
	if layout.has("race_venue") and not RaceVenue.valid(layout.race_venue): return false
	if layout.has("property") and not Property.valid(layout.property): return false
	layout = parked(layout)
	if layout.is_empty(): return true # legacy stock inventory
	if layout.get("version") != 1 or typeof(layout.get("enabled")) != TYPE_BOOL: return false
	if not layout.enabled: return layout.size() == 2
	if layout.size() != 5 or typeof(layout.get("aircraft")) != TYPE_STRING or not Models.supports(layout.aircraft): return false
	return layout.get("cargo") in ["blimp", "fuselage"] and typeof(layout.get("paint")) == TYPE_STRING and (
		layout.paint == "" or layout.paint in Models.paints(layout.aircraft))

## The parked-aircraft part of an installation record.
static func parked(layout: Dictionary) -> Dictionary:
	var result := layout.duplicate()
	result.erase("race_venue")
	result.erase("property")
	return result


## The loader result is immutable to its other users. Decorate only its top-level group list.
static func apply(scenery: Dictionary, layout: Dictionary) -> Dictionary:
	var result := _apply_parked(scenery, parked(layout))
	if layout.has("race_venue"):
		if is_same(result, scenery): result = scenery.duplicate()
		result.race_venue = layout.race_venue.duplicate()
	return Property.apply(result, layout.property) if layout.has("property") else result


static func _apply_parked(scenery: Dictionary, layout: Dictionary) -> Dictionary:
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

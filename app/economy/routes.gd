extends RefCounted
## Aircraft that can have a repair dossier: the aircraft catalog, and the floatplanes that Home starts as an activity.
## build_runtime.py finds the same floatplane files on its own; test_heron_bill.gd compares both lists.

const AircraftCatalog := preload("res://app_state/aircraft_catalog.gd")
const FLOATPLANES := {
	"heron-110-g30": "res://data/floatplanes/heron_110_g30.json",
	"heron-110-n120": "res://data/floatplanes/heron_110_n120.json",
	"heron-110-e6s": "res://data/floatplanes/heron_110_e6s.json",
}


static func ids() -> PackedStringArray:
	var out := AircraftCatalog.ids()
	out.append_array(PackedStringArray(FLOATPLANES.keys()))
	return out


static func entry(id: String) -> Dictionary:
	return {id = id, data = FLOATPLANES[id]} if FLOATPLANES.has(id) else AircraftCatalog.entry(id)


## Floats touch with many keel points that exist only in the running session. Each one bills the float on its side,
## within the limits written for the belly.
static func with_float_points(loaded: Dictionary, bindings: Dictionary) -> Dictionary:
	if not loaded.get("ok", false):
		return loaded
	var out := loaded.duplicate(true)
	var rule := {}
	for zone: Dictionary in out.damage_profile.zones:
		if zone.probe_id == "probe_belly":
			rule = zone.response
	if rule.is_empty():
		return loaded
	for probe: Dictionary in bindings.get("hull_probes", []):
		if not str(probe.id).begins_with("float_"):
			continue
		var part := "float_left" if probe.position[1] < 0.0 else "float_right"
		var response := rule.duplicate(true)
		response.service_minor_by_component = {part: rule.service_minor_by_component.values()[0]}
		out.damage_profile.zones.append({source = "hull", probe_id = probe.id, component_ids = [part],
			response = response, component_responses = {}})
		out.dossier.contact_components[probe.id] = [part]
	return out

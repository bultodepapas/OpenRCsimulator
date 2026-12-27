extends RefCounted
## A single evidenced contact or health reading, with incomplete repair scope.
## Shared by vehicles without a priced whole-build dossier.

static func load_profile(path: String, digest: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > 16384:
		return {}
	var text := file.get_as_text().replace("\r\n", "\n")
	if text.sha256_text() != digest:
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


static func build(aircraft_id: String, display_name: String, sha256: String,
		profile: Dictionary, digest: String, component: String, line: Dictionary,
		evidence: Dictionary, reason: String, assumptions: Array, terminal := true) -> Dictionary:
	var tick: int = evidence.tick
	var incident_id := "%s-%s" % [aircraft_id, evidence.event_id]
	var replace: bool = line.action == "replacement"
	var summary := {first_tick = tick, latest_tick = tick, evidence_revision = 1,
		recommendation = "replace" if replace else "inspect", source = evidence.source,
		event_id = evidence.event_id, reason = reason, peaks = evidence.measure.duplicate()}
	return {
		format = "openrc-accident-report v2", ok = true, terminal = terminal, tick = tick, revision = 1,
		identity = {aircraft_id = aircraft_id, source_sha256 = sha256, incident_id = incident_id},
		aircraft_name = display_name, incident_id = incident_id, catalog_hash = digest,
		currency = profile.currency, price_date = profile.observed_on, valuation_kind = "preview_game_parts_estimate",
		outcome = "inspection", lines = [line], known_subtotal_minor = line.amount_minor if replace else 0,
		complete = false, whole_build_complete = false, costing_available = false,
		total_minor = null, low_minor = null, high_minor = null, unresolved = [],
		assumptions = assumptions.duplicate(), contact_summary = {component: summary}, evidence = [evidence],
	}

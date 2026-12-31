extends RefCounted
## Repair bill of vehicles that keep a health value per part: cars, tracked vehicles and boats.
## A pure function of accepted damage. It reads no contact, picture or menu, so the same damage always costs the same
## and nothing is charged twice. The prices live in vehicle-costs.json; the report is the one airplanes use.

const PATH := "res://data/economy/vehicle-costs.json"
const FORMAT := "openrc-vehicle-costs v1"
const MAX_BYTES := 131072
## Names of the damage values each family publishes, in the order of its own snapshot.
const GROUND := ["front", "rear", "left", "right", "bottom", "front_left", "front_right", "rear_left", "rear_right", "drive"]
const BOAT := ["hull", "propeller", "rudder"]

static var _document := {}
static var _digest := ""


static func parts(vehicle_id: String) -> Array:
	return _load().get("vehicles", {}).get(vehicle_id, {}).get("parts", [])


static func channels(vehicle_id: String) -> Array:
	return GROUND if _load().get("vehicles", {}).get(vehicle_id, {}).get("family") == "ground" else BOAT


## `damage` holds 0 (intact) to 1 (destroyed) for each channel of the family. Empty when nothing needs money.
static func report(vehicle_id: String, vehicle_name: String, damage: PackedFloat64Array, tick: int, incident: int) -> Dictionary:
	var names := channels(vehicle_id)
	var rows := parts(vehicle_id)
	if rows.is_empty() or damage.size() != names.size() or tick < 0:
		return {}
	var level := {}
	for i: int in names.size():
		if not is_finite(damage[i]) or damage[i] < 0.0 or damage[i] > 1.0:
			return {}
		level[names[i]] = damage[i]
	var lines := []
	var total := 0
	var low := 0
	var high := 0
	for part: Dictionary in rows:
		var replaced := 0
		var serviced := 0
		for group: Array in part.groups:
			var worst := 0.0
			for channel: String in group:
				worst = maxf(worst, level[channel])
			if worst >= part.replace_at:
				replaced += 1
			elif part.service_at != null and worst >= part.service_at:
				serviced += 1
		for made: Array in [["replacement", replaced, part.unit_minor, part.low_unit_minor, part.high_unit_minor],
				["repair", serviced, part.service_minor, part.service_minor, part.service_minor]]:
			if made[1] == 0:
				continue
			var count: int = made[1]
			var line := {id = part.id, quantity = count, action = made[0], amount_minor = count * int(made[2]),
				low_minor = count * int(made[3]), high_minor = count * int(made[4]),
				price_basis = part.price_basis if made[0] == "replacement" else "game_allowance"}
			if made[0] == "replacement" and part.source != null:
				line.source_url = part.source.url
				line.observed_on = part.source.observed_on
				line.product_name = part.source.product
			lines.append(line)
			total += line.amount_minor
			low += line.low_minor
			high += line.high_minor
	if lines.is_empty():
		return {}
	var incident_id := "%s-%d" % [vehicle_id, incident]
	return {format = "openrc-accident-report v2", ok = true, terminal = false, tick = tick, revision = 1,
		identity = {aircraft_id = vehicle_id, source_sha256 = _digest, incident_id = incident_id},
		aircraft_name = vehicle_name, incident_id = incident_id, catalog_hash = _digest,
		currency = _document.currency, price_date = _document.price_date, valuation_kind = "preview_game_parts_estimate",
		outcome = "repair", lines = lines, known_subtotal_minor = total, total_minor = total, low_minor = low, high_minor = high,
		complete = true, whole_build_complete = false, costing_available = false, unresolved = [],
		assumptions = _document.assumptions.duplicate(), contact_summary = {}, evidence = []}


static func _load() -> Dictionary:
	if not _document.is_empty():
		return _document
	var file := FileAccess.open(PATH, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		push_error("Vehicle repair costs are missing: " + PATH)
		return {}
	var text := file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary or parsed.get("format") != FORMAT or not parsed.get("vehicles") is Dictionary:
		push_error("Vehicle repair costs are not readable: " + PATH)
		return {}
	_document = parsed
	_digest = text.replace("\r\n", "\n").sha256_text()
	return _document

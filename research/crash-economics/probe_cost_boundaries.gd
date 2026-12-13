extends SceneTree
## CR-40. Characterize isolated game prices on serialized observations. No flight or shop claim.
const Catalog = preload("res://economy/catalog.gd")
const Incident = preload("res://economy/incident.gd")
const Aircraft = preload("res://physics/aircraft_data.gd")
const Contract = preload("res://physics/aircraft_contact_contract.gd")
const Events = preload("res://sim/aircraft_contact_events.gd")
const Routes = preload("res://app_state/aircraft_catalog.gd")
const STIK := "jensen-das-ugly-stik-60"
var failures := 0
var cases := 0
var bindings: Dictionary
var loaded: Dictionary
var route: String


func _initialize() -> void:
	if not _load(STIK):
		quit(1)
		return
	for row: Array in [[12.0, 3000.0, 539], [12.01, 3000.0, 5539], [44.99, 3000.0, 5539],
			[45.0, 3000.0, 27538], [5.0, 6000.0, 539], [5.0, 6001.0, 5539],
			[5.0, 19999.0, 5539], [5.0, 20000.0, 27538]]:
		var event := Events.strike_event({tick = 1, rpm = row[1], point_ned = PackedFloat64Array([0, 0, 0]),
			velocity_ned = PackedFloat64Array([row[0], 0, 0])}, 1, "CR-40 fixture", bindings)
		_quote("strike %s m/s %s rpm" % [row[0], row[1]], [event], row[2])
	for row: Array in [[0.003, 2299], [0.024999, 2299], [0.025, 1000]]:
		_quote("spinner %s m" % row[0], [_hull("probe_spinner_tip", row[0], 1.0)], row[1])
	_quote("wing DIY", [_hull("probe_wing_left_tip", 0.03, 1.0)], 11999)
	_quote("wing Shop", [_hull("probe_wing_left_tip", 0.03, 1.0)], 13874, true)
	var basket := [_hull("probe_wing_left_tip", 0.03, 1.0), _hull("probe_tail_end", 0.03, 1.0),
		_hull("probe_nose_bottom_left", 0.03, 1.0), _gear("contact_main_left", 1.0)]
	_quote("four replacements", basket, 35000)
	_quote("same plus nose service", basket + [_gear("contact_nose", 0.9)], 35700)
	if _load("sebart-avanti-s-a200-p100rx"):
		for row: Array in [[3.0, 2500], [20.0, 148000], [37.0, 420000], [42.0, 458000]]:
			_quote("belly %s m/s" % row[0], [_hull("probe_belly_station_plus_six", 0.014, row[0])], row[1])
	print("CR-40 isolated quotes: %d cases, %d failed" % [cases, failures])
	quit(1 if failures else 0)


func _load(id: String) -> bool:
	route = id
	loaded = Catalog.load_for(id)
	var physical := Aircraft.load_file(Routes.entry(id).data)
	if loaded.ok and physical.ok:
		bindings = Contract.describe(physical.model, true)
		if bindings.get("ok", false):
			return true
	printerr("Cannot bind ", id, " ", loaded.get("errors"), " ", physical.get("errors"))
	failures += 1
	return false


func _hull(probe: String, depth: float, speed: float) -> Dictionary:
	for i in bindings.hull_probes.size():
		if bindings.hull_probes[i].id == probe:
			var contacts := Events.hull_events([{index = i, new = true, depth_m = depth,
				normal_speed_mps = speed}], bindings, PackedStringArray(), 1)
			if contacts.ok and not contacts.events.is_empty():
				return contacts.events[0]
	return {}


func _gear(probe: String, ratio: float) -> Dictionary:
	for i in bindings.support_points.size():
		if bindings.support_points[i].id == probe:
			return Events.support_event(i, ratio * 0.1, 0.0, 0.1, 1, bindings)
	return {}


func _quote(label: String, events: Array, expected: int, paid := false) -> void:
	cases += 1
	var ledger := Incident.new()
	ledger.begin_with_catalog(loaded, route, loaded.dossier.source_sha256)
	var admission := ledger.observe({tick = 1, events = events}, bindings, false)
	ledger.evaluate_pending()
	var mode_ok: bool = not paid or ledger.set_costing_mode("paid").get("ok", false)
	var amount: Variant = ledger.report.get("total_minor")
	print(route, " | ", label, " | USD cents ", amount)
	if not admission.get("ok", false) or not mode_ok or not ledger.report.get("complete", false) or amount != expected:
		printerr("Expected ", expected, " cents for ", label, " ", admission, " ", ledger.report.get("errors"))
		failures += 1

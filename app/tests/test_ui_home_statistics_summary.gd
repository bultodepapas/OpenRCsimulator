# ROI review row 1 (X16, D01): Home's lifetime card reads the scalar statistics summary, not the
# history-carrying query, and keeps its numbers, freshness and "Statistics unavailable" text.
# Run: godot --headless --path . --script res://tests/test_ui_home_statistics_summary.gd
extends SceneTree

const Home := preload("res://ui/home.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

const OTHER_AIRCRAFT := "fixture-other-aircraft"
const SESSION_ID := "fixture-session"

var _checks := 0
var _failures := 0


## Counts history-carrying reads so the test fails if Home goes back to query().
class CountingService extends "res://statistics/service.gd":
	var query_calls := 0
	var summary_requests := PackedStringArray()

	func query(aircraft_id: String = "", period: String = "session") -> Dictionary:
		query_calls += 1
		return super(aircraft_id, period)

	func summary(aircraft_id: String = "", period: String = "session") -> Dictionary:
		summary_requests.append(aircraft_id)
		return super(aircraft_id, period)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if ok:
		print("ok   ", label)
	else:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _initialize() -> void:
	_run.call_deferred()


func _flight(index: int, aircraft: String, outcome: String, airborne_seconds: float) -> Dictionary:
	return {kind = "flight", id = "f%d" % index, seq = 2 * index + 1, end_seq = 2 * index + 2, session_id = SESSION_ID,
		aircraft_id = aircraft, aircraft_name = aircraft, utc = "2026-11-07T10:00:00", account_epoch = 0,
		aircraft_epoch = 0, airborne_seconds = airborne_seconds, outcome = outcome, start_kind = "takeoff",
		full_stops = 1, touch_and_go = 0, failed_landings = 0, unknown_landings = 0,
		max_tas_mps = 20.0, max_groundspeed_mps = 18.0, complete_observation = true,
		config_hash = "", rules_version = "flight-statistics-v1", ended_utc = "2026-11-07T10:00:01", metadata = {}}


func _service_with(records: Array) -> CountingService:
	var service := CountingService.new()
	service.setup("", false)
	service.data.sessions = [{id = SESSION_ID, opened_utc = "2026-11-07T09:00:00", closed_utc = "", status = "open"}]
	service.data.current_session = SESSION_ID
	service.data.records = records
	service.data.sequence = 2 * records.size() + 2
	return service


func _await_cards(home: Control, service: Node) -> void:
	var deadline := Time.get_ticks_msec() + 5000
	while service._home_worker != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("Home published the current history revision", home._statistics_card_revision == service.revision)


func _run() -> void:
	TranslationServer.set_locale("en")
	# Default aircraft: 3 completed flights of 3600 s; another aircraft: 1 completed flight of 600 s.
	var records: Array = [
		_flight(0, Catalog.DEFAULT_ID, "completed", 3600.0),
		_flight(1, Catalog.DEFAULT_ID, "completed", 3600.0),
		_flight(2, OTHER_AIRCRAFT, "completed", 600.0),
		_flight(3, Catalog.DEFAULT_ID, "completed", 3600.0),
	]
	var service := _service_with(records)
	var expected_own: Dictionary = service.query(Catalog.DEFAULT_ID, "lifetime")
	var expected_all: Dictionary = service.query("", "lifetime")
	_check("fixture ledger is valid", bool(expected_own.get("available", false)) and int(expected_own.completed) == 3
		and int(expected_all.completed) == 4, str(expected_own.get("errors", [])))
	service.query_calls = 0

	var home: Control = Home.new()
	root.add_child(service)
	home.statistics_service = service
	home.set_aircraft(Catalog.DEFAULT_ID)
	_check("Home can show the selection before the cold reduction finishes", home._statistics_pilot_summary.text == "Loading…"
		and service.summary_requests.is_empty())
	root.add_child(home)
	await _await_cards(home, service)
	var own_text: String = home._statistics_aircraft_summary.text
	var pilot_text: String = home._statistics_pilot_summary.text
	_check("aircraft card shows the selected aircraft's lifetime totals",
		own_text == "Lifetime · 3 h 00 min airborne · 3 completed · %d crashes" % int(expected_own.crashes), own_text)
	_check("pilot card shows the all-aircraft lifetime totals",
		pilot_text == "Pilot total · 3 h 10 min airborne · 4 completed · best streak %d" % int(expected_all.best_streak),
		pilot_text)
	_check("aircraft selection reads no history-carrying query", service.query_calls == 0, str(service.query_calls))

	await process_frame
	service.summary_requests.clear()
	home.set_activity("monster-car-2")
	_check("a car skips the unsupported aircraft summary", service.summary_requests == PackedStringArray([""])
		and home.aircraft_statistics_button.disabled)
	service.summary_requests.clear()
	TranslationServer.set_locale("es")
	await process_frame
	await process_frame
	_check("translation keeps the car's statistics unavailable and refreshes the pilot total",
		not service.summary_requests.is_empty() and service.summary_requests.count("") == service.summary_requests.size()
		and home.aircraft_statistics_button.disabled and home._statistics_aircraft_summary.text == home.tr("Flight statistics are not available for this activity.")
		and not home._statistics_pilot_summary.text.is_empty(), str(service.summary_requests))
	TranslationServer.set_locale("en")
	await process_frame
	home.set_aircraft(Catalog.DEFAULT_ID)
	_check("reselecting the airplane restores its totals and statistics action",
		not home.aircraft_statistics_button.disabled and home._statistics_aircraft_summary.text == own_text)

	service.data.records.append(_flight(4, Catalog.DEFAULT_ID, "completed", 1800.0))
	service.data.sequence = 2 * service.data.records.size() + 2
	service._mark_dirty()
	home._refresh_statistics_summary()
	_check("last accepted totals remain visible during refresh", home._statistics_pilot_summary.text == pilot_text + " · Loading…")
	await _await_cards(home, service)
	_check("a recorded flight reaches both cards on the next refresh",
		home._statistics_aircraft_summary.text.begins_with("Lifetime · 3 h 30 min airborne · 4 completed")
		and home._statistics_pilot_summary.text.begins_with("Pilot total · 3 h 40 min airborne · 5 completed"),
		home._statistics_aircraft_summary.text + " | " + home._statistics_pilot_summary.text)

	service.summary_requests.clear()
	home.set_active(false)
	home.set_active(true)
	_check("uncovering Home at the same revision skips both reads", service.summary_requests.is_empty())
	home.set_active(false)
	service.data.records.pop_back()
	service._mark_dirty()
	home.set_active(true)
	await _await_cards(home, service)
	_check("returning after a history change refreshes both cards", service.summary_requests == PackedStringArray([Catalog.DEFAULT_ID, ""])
		and home._statistics_aircraft_summary.text == own_text and home._statistics_pilot_summary.text == pilot_text)

	# The user can cover Home and switch activities while an old aircraft's job is pending.
	service._mark_dirty()
	home._refresh_statistics_summary()
	home.set_active(false)
	home.set_activity("monster-car-2")
	service._mark_dirty()
	service.summary_requests.clear()
	var deadline := Time.get_ticks_msec() + 5000
	while service._home_worker != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check("a covered Home ignores the obsolete completion", service.summary_requests.is_empty()
		and home._statistics_card_revision != service.revision)
	home.set_active(true)
	await _await_cards(home, service)
	_check("return publishes the current activity without the previous airplane's totals",
		home.aircraft_statistics_button.disabled and home._statistics_aircraft_summary.text == "Flight statistics are not available for this activity.")
	home.set_aircraft(Catalog.DEFAULT_ID)
	await _await_cards(home, service)

	service._available = false
	home._refresh_statistics_summary()
	_check("an unavailable service shows Statistics unavailable on both cards",
		home._statistics_aircraft_summary.text == "Statistics unavailable"
		and home._statistics_pilot_summary.text == "Statistics unavailable")
	service._available = true

	service._mark_dirty()
	home._refresh_statistics_summary()
	# Replace an entry just as the service does, while the previous revision is in flight.
	service.data.records[0] = service.data.records[0].duplicate(true)
	service.data.records[0].seq = -5 # an invalid ledger fails validation in summary() as it did in query()
	service._mark_dirty()
	home._refresh_statistics_summary()
	await _await_cards(home, service)
	_check("an invalid ledger shows Statistics unavailable",
		home._statistics_aircraft_summary.text == "Statistics unavailable"
		and home._statistics_pilot_summary.text == "Statistics unavailable")
	_check("refreshes after changes still avoid the history-carrying query", service.query_calls == 0, str(service.query_calls))

	home.free()
	service.free()
	print("Home statistics summary: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)

# Optimization review row 7 (X17, variant B): opening Statistics reads the service once, sorts history only when it
# is shown, and orders validated history by reversal with the comparator sort as the general fallback.
# Run: godot --headless --path . --script res://tests/test_statistics_screen_open.gd
extends SceneTree

const StatisticsScreen := preload("res://ui/statistics_screen.gd")

const SESSION_ID := "fixture-session"

var _checks := 0
var _failures := 0


class CountingService extends "res://statistics/service.gd":
	var queries := 0

	func query(aircraft_id: String = "", period: String = "session") -> Dictionary:
		queries += 1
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


func _flight(index: int) -> Dictionary:
	return {kind = "flight", id = "f%d" % index, seq = 2 * index + 1, end_seq = 2 * index + 2, session_id = SESSION_ID,
		aircraft_id = "jensen-das-ugly-stik-60", aircraft_name = "Stik", utc = "2026-11-07T10:00:00", account_epoch = 0,
		aircraft_epoch = 0, airborne_seconds = 20.0 + float(index % 7), outcome = "completed", start_kind = "takeoff",
		full_stops = 1, touch_and_go = 0, failed_landings = 0, unknown_landings = 0, max_tas_mps = 20.0,
		max_groundspeed_mps = 18.0, complete_observation = true, config_hash = "", rules_version = "flight-statistics-v1",
		ended_utc = "2026-11-07T10:00:01", metadata = {}}


func _service(count: int) -> CountingService:
	var service := CountingService.new()
	service.setup("", false)
	service.data.sessions = [{id = SESSION_ID, opened_utc = "2026-11-07T09:00:00", closed_utc = "", status = "open"}]
	service.data.current_session = SESSION_ID
	var records: Array = []
	for index in count:
		records.append(_flight(index))
	service.data.records = records
	service.data.sequence = 2 * count + 2
	return service


## The comparator sort `_newest_first_history` used before the reversal fast path, kept verbatim as the reference.
func _reference_newest_first(history: Array) -> Array:
	var result := history.duplicate(true)
	var has_sequence := false
	for record: Variant in result:
		if record is Dictionary and typeof(record.get("seq", null)) in [TYPE_INT, TYPE_FLOAT]:
			has_sequence = true
			break
	if not has_sequence:
		return result
	result.sort_custom(func(left: Variant, right: Variant) -> bool:
		if not left is Dictionary: return false
		if not right is Dictionary: return true
		var left_seq := float(left.get("seq", -1))
		var right_seq := float(right.get("seq", -1))
		return left_seq > right_seq
	)
	return result


func _run() -> void:
	_test_open_reads_once_and_defers_history()
	_test_newest_first_matches_the_comparator_sort()
	print("Statistics screen open: %d checks, %d failed" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _test_open_reads_once_and_defers_history() -> void:
	var service := _service(120)
	var screen: CanvasLayer = StatisticsScreen.new()
	screen.configure(service, "", "metric")
	root.add_child(screen)
	_check("opening Statistics queries the service once", service.queries == 1, str(service.queries))
	_check("collapsed history is not sorted or copied", not screen._history_sorted and screen._history.is_empty()
		and screen._history_source.size() == 120)
	_check("the overview treats the deferred history as non-empty",
		not screen._coverage_label.text.contains("No flight records in this view.")
		and not screen._coverage_label.text.contains("Tracking begins"), screen._coverage_label.text)
	screen._on_history_toggled(true)
	_check("opening history sorts it newest first", screen._history_sorted and screen._history.size() == 120
		and int((screen._history[0] as Dictionary).seq) == 2 * 119 + 1
		and int((screen._history[119] as Dictionary).seq) == 1)
	_check("the first page renders with the full count", screen._history_rows.get_child_count() == 50
		and screen._history_page_label.text.contains("120"), screen._history_page_label.text)
	screen._set_history_page(2)
	_check("the last page holds the oldest records", screen._history_rows.get_child_count() == 20)
	root.remove_child(screen)
	screen.free()
	service.free()

	var unconfigured: CanvasLayer = StatisticsScreen.new()
	root.add_child(unconfigured)
	_check("an unconfigured screen still initialises in _ready", unconfigured._configured == false
		and unconfigured._stats.is_empty())
	root.remove_child(unconfigured)
	unconfigured.free()


func _test_newest_first_matches_the_comparator_sort() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261210
	var mismatches := 0
	var first := ""
	var fast_cases := 0
	for case_index in 400:
		var size := rng.randi_range(0, 40)
		var records: Array = []
		var shape := case_index % 6
		for index in size:
			var record := {"id": "r%d" % index}
			match shape:
				0, 1: record["seq"] = index * 3 + 1 # strictly ascending (fast path)
				2: record["seq"] = rng.randi_range(0, 20) # shuffled with duplicates
				3: record["seq"] = float(index) + 0.5 if index % 5 else NAN # NaN breaks ordering
				4:
					if index % 4: record["seq"] = index # some records lack seq
			records.append(record)
		if shape == 5 and size > 2:
			records[1] = "not a record"
			for index in size:
				if records[index] is Dictionary:
					records[index]["seq"] = index
		if StatisticsScreen._strictly_ascending_sequence(records):
			fast_cases += 1
		var fast := StatisticsScreen._newest_first_history(records)
		var reference := _reference_newest_first(records)
		if var_to_str(fast) != var_to_str(reference):
			mismatches += 1
			if first.is_empty():
				first = "case %d shape %d: %s vs %s" % [case_index, shape, var_to_str(fast).left(160), var_to_str(reference).left(160)]
	_check("newest-first ordering equals the comparator sort on 400 random histories", mismatches == 0, first)
	_check("the reversal fast path was exercised", fast_cases > 100, str(fast_cases))
	var source := [{"seq": 1, "nested": {"value": 1}}, {"seq": 2, "nested": {"value": 2}}]
	var ordered := StatisticsScreen._newest_first_history(source)
	(ordered[0].nested as Dictionary).value = 99
	_check("newest-first still returns detached records", int(source[1].nested.value) == 2)

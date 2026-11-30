extends SceneTree

const Schema := preload("res://statistics/schema.gd")
const Owner := preload("res://query_owner.gd")
const StockHistory := preload("res://stock_history.gd")
const Page := preload("res://page.gd")
const UTC := "2026-11-30T00:00:00"
const PAGE_SIZE := 50
const ENGINE_HASH := "cafc17a192acf67903910a68aeb3c076c0907a4b"
const SELECTED := "moonrunner-x99"

class ActiveDetector extends RefCounted:
	var flight: Dictionary = {}

var failures: Array[String] = []


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)


func _byte_signature(payload: PackedByteArray) -> String:
	var hash_ctx := HashingContext.new()
	hash_ctx.start(HashingContext.HASH_SHA256)
	hash_ctx.update(payload)
	return hash_ctx.finish().hex_encode()


func _signature(value: Variant) -> String:
	return _byte_signature(var_to_bytes(value))


func _snapshot() -> Dictionary:
	var data := Schema.create("fixture-pilot", UTC)
	data.current_session = "now"
	data.sessions = [{"id": "now", "opened_utc": UTC, "closed_utc": "", "status": "open"},
		{"id": "previous", "opened_utc": UTC, "closed_utc": UTC, "status": "closed"}]
	return data


func _flight(index: int, seed: int) -> Dictionary:
	# Integer-only schedule yields deterministic identities without an engine-global RNG.
	var mix := (index * 48271 + seed) % 2147483647
	var seq := index * 2 + 1
	var ids := ["moonrunner-x99", "skywalker-x8", "stock:moonrunner-x99", "jensen-das-ugly-stik-60"]
	var details: Array = []
	for event_index: int in 10:
		details.append({"type": "fixture-observation", "tick": index * 240 + event_index, "sample": event_index})
	return {"kind": "flight", "id": "flight-%d" % index, "seq": seq, "end_seq": seq + 1,
		"session_id": "now" if mix % 3 != 0 else "previous", "aircraft_id": ids[mix % 4],
		"aircraft_name": "Fixture", "utc": UTC, "account_epoch": 0, "aircraft_epoch": 0,
		"airborne_seconds": 1.0 + float(mix % 3600) / 8.0, "outcome": "completed", "start_kind": "takeoff",
		"full_stops": 1, "touch_and_go": mix % 2, "failed_landings": 0, "unknown_landings": 0,
		"max_tas_mps": 27.0, "max_groundspeed_mps": 23.0, "complete_observation": true,
		"config_hash": "", "rules_version": "flight-statistics-rules-v3", "ended_utc": UTC,
		"metadata": {"events": details}}


func _fixture(size: int, seed: int) -> Dictionary:
	var data := _snapshot()
	for index: int in size:
		data.records.append(_flight(index, seed))
	data.sequence = 2 * size
	return data


func _owner(data: Dictionary) -> RefCounted:
	var owner: RefCounted = Owner.new()
	owner.data = data
	return owner


func _project_home(own: Dictionary, all: Dictionary) -> Array:
	# Exactly the typed data and availability branches Home consumes at lines 1739–1753.
	return [float(own.get("airborne_seconds", 0.0)), int(own.get("completed", 0)), int(own.get("crashes", 0)),
		bool(own.get("available", true)), float(all.get("airborne_seconds", 0.0)), int(all.get("completed", 0)),
		int(all.get("best_streak", 0)), bool(all.get("available", true))]


func _home(owner: RefCounted, candidate: bool, selected: String) -> Array:
	if candidate:
		return _project_home(owner.summary(selected, "lifetime"), owner.summary("", "lifetime"))
	return _project_home(owner.query(selected, "lifetime"), owner.query("", "lifetime"))


func _home_measure(data: Dictionary, candidate: bool) -> Dictionary:
	var owner := _owner(data)
	var t0 := Time.get_ticks_usec()
	var cold := _home(owner, candidate, SELECTED)
	var t1 := Time.get_ticks_usec()
	var warm := _home(owner, candidate, SELECTED)
	var t2 := Time.get_ticks_usec()
	return {"cold_us": t1 - t0, "warm_us": t2 - t1, "value": cold, "warm_value": warm}


func _screen_measure(data: Dictionary, candidate: bool, scope: String, period: String) -> Dictionary:
	var owner := _owner(data)
	var history: RefCounted = StockHistory.new()
	var prior: Array = []
	var first: Array = []
	var second: Array = []
	var has_second := false
	var first_ok := true
	var second_ok := true
	var count_ok := true
	var t0 := Time.get_ticks_usec()
	var view: Dictionary = owner.overview(scope, period) if candidate else owner.query(scope, period)
	if not candidate:
		history._history = StockHistory._newest_first_history(view.history)
	var t1 := Time.get_ticks_usec()
	var visible := int(view.get("history_count", 0))
	if candidate:
		var first_result := Page.read(data, scope, period, 0)
		first_ok = first_result.ok
		first = first_result.history
	else:
		history._prune_expanded_history_ids()
		first = history._history.slice(0, mini(visible, PAGE_SIZE))
		prior = history._history.duplicate(true)
	var t2 := Time.get_ticks_usec()
	has_second = visible > PAGE_SIZE
	if has_second:
		if candidate:
			var second_result := Page.read(data, scope, period, 1)
			second_ok = second_result.ok
			second = second_result.history
		else:
			# The current screen compares the full history before the page-specific context.
			count_ok = prior == history._history
			history._prune_expanded_history_ids()
			second = history._history.slice(PAGE_SIZE, mini(visible, PAGE_SIZE * 2))
			prior = history._history.duplicate(true)
	var t3 := Time.get_ticks_usec()
	# Normalization and byte comparison occur after all timed phase boundaries. Keep the real
	# service result and screen projection alive through both pages, as on an open screen.
	view.erase("history")
	_check(first_ok and second_ok and count_ok, "value-only history navigation refused or changed")
	return {"overview_us": t1 - t0, "first_expand_us": t2 - t1, "immediate_first_total_us": t2 - t0,
		"second_page_us": t3 - t2 if has_second else -1,
		"through_second_total_us": t3 - t0 if has_second else -1,
		"view": view, "first": first, "second": second, "has_second": has_second}


func _same_screen(a: Dictionary, b: Dictionary, label: String) -> void:
	for key: String in ["view", "first", "second", "has_second"]:
		_check(var_to_bytes(a[key]) == var_to_bytes(b[key]), label + ": " + key)


func _event(kind: String, seq: int, id: String) -> Dictionary:
	return {"kind": kind, "id": id, "seq": seq, "session_id": "now", "aircraft_id": SELECTED,
		"aircraft_name": "Fixture", "utc": UTC, "account_epoch": 0, "aircraft_epoch": 0}


func _controls(seed: int) -> Dictionary:
	var edge := _fixture(102, seed)
	# Gap lies within the two visible pages; include distinct epochs, historic aliases, and
	# several flight statuses while preserving ascending canonical primary sequence.
	edge.records.insert(52, _event("gap", 104, "gap-hidden"))
	edge.epochs.account = 1
	edge.epochs.aircraft = {SELECTED: 1}
	for i: int in range(53, edge.records.size()):
		edge.records[i].account_epoch = 1
		if edge.records[i].aircraft_id == SELECTED: edge.records[i].aircraft_epoch = 1
	edge.records[4].outcome = "interrupted"
	edge.records[4].complete_observation = false
	edge.records.front().utc = "2026-11-29T10:00:00"
	edge.records.back().utc = "2026-11-28T09:00:00"
	_check(Schema.validate(edge).ok, "valid scoped/gap fixture")
	for overview_first: bool in [true, false]:
		var mixed := _owner(edge)
		var empty_rows: Dictionary
		var full_rows: Dictionary
		if overview_first:
			empty_rows = mixed.overview("", "lifetime")
			full_rows = mixed.query("", "lifetime")
		else:
			full_rows = mixed.query("", "lifetime")
			empty_rows = mixed.overview("", "lifetime")
		_check(empty_rows.history.is_empty() and full_rows.history.size() == 102,
			"mixed cache namespaces, overview first=" + str(overview_first))
	for scope: String in ["", SELECTED, "stock:skywalker-x8", "absent"]:
		for period: String in ["lifetime", "session", "since_reset"]:
			_same_screen(_screen_measure(edge, false, scope, period), _screen_measure(edge, true, scope, period),
				scope + "/" + period)
		var ha := _home(_owner(edge), false, scope)
		var hb := _home(_owner(edge), true, scope)
		_check(var_to_bytes(ha) == var_to_bytes(hb), "Home scope " + scope)
	var order := _fixture(1, seed)
	order.records[0].end_seq = 4
	order.records.append(_event("crash", 2, "crash-2"))
	order.sequence = 4
	_check(Schema.validate(order).ok, "terminal chronology fixture")
	var result: Dictionary = _owner(order).overview("", "lifetime")
	_check(result.current_streak == 1, "closed flight ends after intervening crash")
	order.records[0].end_seq = 2
	result = _owner(order).overview("", "lifetime")
	_check(Schema.validate(order).ok and result.current_streak == 0, "terminal tie breaks by primary seq")
	var maximum := _fixture(1, seed)
	maximum.sequence = 9007199254740991
	maximum.records[0].seq = maximum.sequence - 1
	maximum.records[0].end_seq = maximum.sequence
	_same_screen(_screen_measure(maximum, false, "", "lifetime"), _screen_measure(maximum, true, "", "lifetime"), "max-exact")
	var bad := _fixture(2, seed)
	bad.records[1].seq = bad.records[0].seq
	var bad_a := _owner(bad)
	var bad_b := _owner(bad)
	var invalid_full: Dictionary = bad_a.query("", "lifetime")
	var invalid_overview: Dictionary = bad_b.overview("", "lifetime")
	_check(not invalid_full.available and not invalid_overview.available and not Page.read(bad, "", "lifetime", 0).ok,
		"invalid primary seq refuses both query modes and page")
	_check(var_to_bytes(_home(_owner(bad), false, SELECTED)) == var_to_bytes(_home(_owner(bad), true, SELECTED)),
		"Home invalid/availability parity")
	var active := _fixture(1, seed)
	active.records[0].aircraft_id = SELECTED
	active.records[0].outcome = "active"
	active.records[0].end_seq = -1
	active.records[0].complete_observation = false
	active.records[0].erase("ended_utc")
	var active_a := _owner(active.duplicate(true))
	var active_b := _owner(active.duplicate(true))
	for own: RefCounted in [active_a, active_b]:
		own._active_record = own.data.records[0].duplicate(true)
		own._aircraft_id = SELECTED
		own.detector = ActiveDetector.new()
		own.detector.flight = {"airborne_seconds": 4.125, "max_tas_mps": 28.0, "max_groundspeed_mps": 26.0}
		own._dirty = true
	_check(var_to_bytes(_home(active_a, false, SELECTED)) == var_to_bytes(_home(active_b, true, SELECTED)),
		"Home active flight at fixed capture")
	# A held immutable capture can be compared exactly. A running detector advances between
	# cache invalidations; summary intentionally publishes a fresher scalar than cached query.
	active_a.detector.flight.airborne_seconds = 4.25
	active_b.detector.flight.airborne_seconds = 4.25
	var stale := _home(active_a, false, SELECTED)
	var live := _home(active_b, true, SELECTED)
	_check(float(stale[0]) == 4.125 and float(live[0]) == 4.25 and float(stale[4]) == 4.125
		and float(live[4]) == 4.25, "moving active flight distinguishes query cache and live HUD summary")
	var unavailable_a := _owner(edge)
	var unavailable_b := _owner(edge)
	unavailable_a._available = false
	unavailable_b._available = false
	_check(var_to_bytes(_home(unavailable_a, false, SELECTED)) == var_to_bytes(_home(unavailable_b, true, SELECTED)),
		"Home unavailable storage")
	var detailed := _fixture(1, seed)
	var details: Array = []
	for event: int in 128:
		details.append({"type": "bounded-fixture-detail", "tick": event, "evidence": {"index": event}})
	detailed.records[0].metadata.events = details
	_same_screen(_screen_measure(detailed, false, "", "lifetime"), _screen_measure(detailed, true, "", "lifetime"),
		"one flight with 128 nested details")
	return {"cached_query_airborne_seconds": float(stale[0]), "live_summary_airborne_seconds": float(live[0]),
		"cached_pilot_airborne_seconds": float(stale[4]), "live_pilot_airborne_seconds": float(live[4])}


func _run() -> void:
	var options := {"variant": "", "out": "", "size": "100", "seed": "731", "samples": "1", "warmups": "0"}
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		if parts.size() != 2 or not options.has(parts[0]):
			_check(false, "invalid argument: " + arg)
		else:
			options[parts[0]] = parts[1]
	var role: String = options.variant
	var size: int = int(options.size)
	var seed: int = int(options.seed)
	var samples: int = int(options.samples)
	var warmups: int = int(options.warmups)
	var engine := Engine.get_version_info()
	_check(engine.get("hash", "") == ENGINE_HASH and int(engine.major) == 4 and int(engine.minor) == 8, "pinned engine build")
	_check(role in ["A1", "B", "A2"] and not str(options.out).is_empty(), "role and output arguments")
	_check(size in [0, 100, 1000, 10000] and seed >= 0 and seed < 2147483647 and samples >= 1 and samples <= 30
		and warmups >= 0 and warmups <= 10, "supported case size, seed and sample counts")
	if not failures.is_empty():
		printerr(failures)
		quit(2)
		return
	var active_negative := _controls(seed)
	var data := _fixture(size, seed)
	var validated := Schema.validate(data)
	_check(validated.ok, "timed fixture schema: " + str(validated.get("errors", [])))
	var encoded := var_to_bytes(data)
	var ledger_serialized_bytes := encoded.size()
	_check(ledger_serialized_bytes <= 64 * 1024 * 1024, "fixture value fits 64 MiB payload bound")
	var before := _byte_signature(encoded)
	encoded.clear()
	var candidate := role == "B"
	# Independent production-value oracle, outside timing, identical for all roles/processes.
	var screen_ref := _screen_measure(data, false, "", "lifetime")
	var home_ref := _home(_owner(data), false, SELECTED)
	var rows: Array = []
	for iteration: int in range(-warmups, samples):
		var screen := _screen_measure(data, candidate, "", "lifetime")
		var home := _home_measure(data, candidate)
		_same_screen(screen_ref, screen, "iteration %d" % iteration)
		_check(var_to_bytes(home.value) == var_to_bytes(home_ref) and var_to_bytes(home.warm_value) == var_to_bytes(home_ref),
			"Home cold and cache hit parity")
		rows.append({"iteration": iteration, "warmup": iteration < 0, "overview_us": screen.overview_us,
			"first_expand_us": screen.first_expand_us, "immediate_first_total_us": screen.immediate_first_total_us,
			"second_page_us": screen.second_page_us, "through_second_total_us": screen.through_second_total_us,
			"home_cold_us": home.cold_us, "home_cache_hit_us": home.warm_us,
			"actual_sha256": {"overview": _signature(screen.view), "first_page": _signature(screen.first),
				"second_page": _signature(screen.second), "home": _signature(home.value), "home_warm": _signature(home.warm_value)}})
	_check(_signature(data) == before, "timed source ledger unchanged")
	var report := {"format": "openrc-statistics-latency-v1", "source": JSON.parse_string(FileAccess.get_file_as_string("res://inputs.json")),
		"engine": engine, "os": OS.get_name(), "architecture": Engine.get_architecture_name(), "variant": role,
		"seed": seed, "flights": size, "event_details": size * 10, "ledger_sha256": before, "warmups": warmups, "samples": samples,
		"ledger_bytes": ledger_serialized_bytes, "ledger_within_64_mib": ledger_serialized_bytes <= 64 * 1024 * 1024,
		"overview_sha256": _signature(screen_ref.view), "first_page_sha256": _signature(screen_ref.first),
		"second_page_sha256": _signature(screen_ref.second), "home_sha256": _signature(home_ref), "home_values": home_ref,
		"active_cache_negative": active_negative,
		"first_page_size": screen_ref.first.size(), "second_page_size": screen_ref.second.size(), "rows": rows,
		"failures": failures}
	var file := FileAccess.open(str(options.out), FileAccess.WRITE)
	if file == null:
		printerr("cannot open statistics receipt: ", options.out)
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t") + "\n")
	file.flush()
	var write_error := file.get_error()
	file.close()
	if write_error != OK or not failures.is_empty():
		printerr("statistics component failed: ", failures, " file error ", write_error)
		quit(1)
		return
	print("STATISTICS_RECEIPT_SHA256 ", FileAccess.get_sha256(str(options.out)))
	print("STATISTICS_LATENCY_COMPONENT_OK")
	quit(0)

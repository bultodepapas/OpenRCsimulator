## Fleet qualification policy tests: no native library or full flight is required.
extends SceneTree

const Fleet := preload("fleet.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const WindConfig := preload("res://physics/wind_config.gd")


var _checks := 0
var _failures := 0


class FakeNative:
	extends RefCounted
	var stage_calls := 0
	var context_calls := 0

	func stage(_body: Variant, _continuous: Variant, _time: Variant) -> void:
		stage_calls += 1

	func body_loads(_body: Variant, _time: Variant) -> void:
		stage_calls += 1

	func body_rotor(_aux: Variant) -> void:
		pass

	func reset_stage_stats(_timing: bool) -> void:
		stage_calls = 0
		context_calls = 0

	func stage_stats() -> Dictionary:
		return {stage_calls = stage_calls, context_calls = context_calls}


class FakeStartSelection:
	extends Node
	var _runway_field := {id = "default"}
	var ground_field_id := "default"
	var soft_hull_contacts := false
	var start_choice := "runway"
	var selected := NAN
	var weather := {}

	func weather_configuration() -> Dictionary:
		return weather

	func selected_trim_throttle() -> float:
		return selected


class FakeHelper:
	extends RefCounted
	var _native: FakeNative
	var _macos_domain_context := {}
	var guard_matches := false

	func owns_stage(session: Node) -> bool:
		return session.sim.model.stage == Callable(_native, "stage") \
			or (not session.sim.model.stage.is_valid() and session.sim.model.loads == Callable(_native, "body_loads") \
			and session.sim.model.rotor_momentum == Callable(_native, "body_rotor"))

	func stage_stats() -> Dictionary:
		return _native.stage_stats()

	func _macos_domain_matches(_session: Node) -> bool:
		return guard_matches


class RefusalFleet:
	extends Fleet
	var reference_result: Dictionary
	var native_result: Dictionary

	func _build_fleet_session(_row: Dictionary, requested_backend: String) -> Dictionary:
		return (reference_result if requested_backend == "gdscript_reference" else native_result).duplicate(true)


class TerminalRouteFleet:
	extends Fleet
	var terminal_calls := 0
	var normal_calls := 0

	func _fleet_terminal_case(_row: Dictionary, _warmup: int, _samples: int) -> void:
		terminal_calls += 1

	func _fleet_execute(_row: Dictionary, requested: String, _warmup: int, _samples: int) -> Dictionary:
		normal_calls += 1
		return {complete = false, requested = requested, error = "synthetic incomplete run"}


class FakeSimulation:
	extends Node
	var tick := 0
	var paused := false
	var fault_reason := ""
	var state := PackedFloat64Array([0.0])
	var previous := PackedFloat64Array([0.0])
	var aux := PackedFloat64Array([0.0])
	var continuous := PackedFloat64Array([0.0])
	var inputs := PackedFloat64Array([0.0])
	var last_loads := PackedFloat64Array([0.0])
	var modes := PackedInt64Array([0])
	var last_events := []
	var model := {stage = Callable(), loads = Callable(), rotor_momentum = Callable(),
		block_loads = Callable(), block_derivative = Callable(), stage_rotor_momentum = Callable()}
	var native: FakeNative
	var session: Node
	var failure := ""
	var fail_at := -1

	func dt() -> float:
		return 1.0 / 240.0

	func set_paused(value: bool) -> void:
		paused = value

	func reference_stage(_body: Variant, _continuous: Variant, _time: Variant) -> void:
		pass

	func _physics_process(_delta: float) -> void:
		if paused or (failure == "stopped" and tick == fail_at):
			return
		previous = state.duplicate()
		tick += 1
		state[0] = 0.0
		aux[0] = float(tick)
		if not continuous.is_empty(): continuous[0] = float(tick)
		inputs[0] = float(tick)
		last_loads[0] = float(tick)
		modes[0] = tick
		if tick == fail_at and failure == "diverge_warmup":
			state[0] = 1.0
		if tick == fail_at and failure == "diverge_previous":
			previous[0] = 2.0
		if tick == fail_at and failure == "diverge_events":
			last_events = [{kind = "changed"}]
		if native != null:
			if failure != "missing_context" or tick != fail_at:
				native.context_calls += 1
			var count := 3 if failure == "missing_stage" and tick == fail_at else 4
			for _index in count:
				if model.stage.is_valid(): model.stage.call(0, 0, 0)
				else: model.loads.call(0, 0)
		if tick == fail_at:
			match failure:
				"uninstall":
					if model.stage.is_valid(): model.stage = Callable(self, "reference_stage")
					else: model.loads = Callable(self, "reference_stage")
				"remove_rotor": model.rotor_momentum = Callable()
				"change_block": model.block_loads = Callable(self, "reference_stage")
				"fault": fault_reason = "rejected"
				"pause": paused = true
				"crash": session.crash = {reason = "crashed"}
				"clear_domain": session._native_stage._macos_domain_context.clear()


class FakeSession:
	extends Node
	var sim := FakeSimulation.new()
	var crash := {}
	var holds := {}
	var pause_reason := ""
	var read_raw := Callable()
	var requested := "gdscript_reference"
	var actual := "gdscript_reference"
	var _native_stage: FakeHelper
	var aircraft := {input_identity = {sha256 = "a".repeat(64)}}
	var start := {ok = true, requested_throttle = 0.5,
		state = PackedFloat64Array([60.0, -40.0, -30.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0])}
	var restore_failure := ""

	func _init() -> void:
		add_child(sim)
		sim.session = self
		sim.model.stage = Callable(sim, "reference_stage")

	func _physics_process(_delta: float) -> void:
		if read_raw.is_valid():
			read_raw.call()

	func stage_backend_status() -> Dictionary:
		return {requested = requested, identity = {backend = actual}, reason = "fixture fallback" if actual != requested else ""}

	func checkpoint() -> Dictionary:
		return {tick = sim.tick, state = sim.state.duplicate(), previous = sim.previous.duplicate(),
			aux = sim.aux.duplicate(), continuous = sim.continuous.duplicate(), inputs = sim.inputs.duplicate(),
			last_loads = sim.last_loads.duplicate(), modes = sim.modes.duplicate(), last_events = sim.last_events.duplicate(true)}

	func restore_checkpoint(saved: Dictionary) -> Dictionary:
		if restore_failure == "replay_reject": return {ok = false}
		for name: String in ["tick", "state", "previous", "aux", "continuous", "inputs", "last_loads", "modes", "last_events"]:
			sim.set(name, saved[name])
		sim.paused = true
		if restore_failure == "replay_initial": sim.state = PackedFloat64Array([999.0])
		if restore_failure == "replay_diverge":
			sim.failure = "diverge_warmup"
			sim.fail_at = 1
		if restore_failure == "replay_missing_stage":
			sim.failure = "missing_stage"
			sim.fail_at = 1
		return {ok = true}


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _run_fake(fleet: Object, requested: String, failure := "", fail_at := -1,
		warmup := 2, samples := 3, replay := false, body := false, bind_start := false) -> Dictionary:
	var session := FakeSession.new()
	if failure == "invalid_start": session.start.requested_throttle = 0.25
	session.requested = requested
	session.actual = requested
	session.sim.failure = failure
	session.sim.fail_at = fail_at
	session.restore_failure = failure
	if body:
		session.sim.continuous = PackedFloat64Array()
		session.sim.model.stage = Callable()
		session.sim.model.loads = Callable(session.sim, "reference_stage")
	if requested == "native" and failure != "fallback":
		var helper := FakeHelper.new()
		helper._native = FakeNative.new()
		if failure in ["guarded", "clear_domain"]:
			helper._macos_domain_context = {ok = true, guard = RefCounted.new()}
			helper.guard_matches = true
		session._native_stage = helper
		session.sim.native = helper._native
		if body:
			session.sim.model.loads = Callable(helper._native, "body_loads")
			session.sim.model.rotor_momentum = Callable(helper._native, "body_rotor")
		else:
			session.sim.model.stage = Callable(helper._native, "stage")
	elif failure == "fallback":
		session.actual = "gdscript_reference"
	session.read_raw = func() -> Dictionary:
		fleet._input_reads += 1
		return {}
	var result: Dictionary = fleet._fleet_run_session(session, requested, warmup, samples, replay, bind_start)
	session.free()
	return result


func _initialize() -> void:
	var fleet := Fleet.new()
	var selected := FakeStartSelection.new()
	var weather := WindConfig.preset("calm")
	selected.weather = WindConfig.validate(weather).config
	var selected_row := {aircraft = "jensen-das-ugly-stik-60", vehicle = "fixed-wing", case = "runway",
		weather = "calm", soft_hull = false, battery = "ideal", default_battery = true}
	_check(Fleet._fleet_start_selection_valid(selected, selected_row, weather, selected._runway_field),
		"reference runway retains the legacy NaN trim")
	_check(not Fleet._fleet_start_selection_valid(selected, selected_row, weather, selected._runway_field, "production"),
		"production runway refuses a reference trim")
	selected.selected = 0.5
	_check(Fleet._fleet_start_selection_valid(selected, selected_row, weather, selected._runway_field, "production"),
		"production runway requires the Home trim")
	_check(not Fleet._fleet_start_selection_valid(selected, selected_row, weather, selected._runway_field),
		"reference runway refuses the Home trim")
	selected.free()
	var reference := _run_fake(fleet, "gdscript_reference")
	var native := _run_fake(fleet, "native")
	_check(reference.complete and native.complete and Fleet._fleet_pair_error(reference, native, 2, 3).is_empty(),
		"healthy production-shaped native/reference pair succeeds")
	_check(reference.fingerprint_boundaries == 6 and native.fingerprint_boundaries == 6 \
		and reference.fingerprint == native.fingerprint, "initial, warmup and sample state boundaries are hashed")
	var production_reference := _run_fake(fleet, "gdscript_reference", "", -1, 2, 3, false, false, true)
	var production_native := _run_fake(fleet, "native", "", -1, 2, 3, false, false, true)
	_check(production_reference.start_sha256.length() == 64 \
		and production_reference.start_sha256 == production_native.start_sha256 \
		and not production_reference.automatic_domain_guarded and not production_native.automatic_domain_guarded \
		and Fleet._fleet_pair_error(production_reference, production_native, 2, 3, true).is_empty(),
		"production trials bind the same initial start")
	var guarded := _run_fake(fleet, "native", "guarded", -1, 2, 3, false, false, true)
	_check(guarded.complete and guarded.automatic_domain_guarded \
		and Fleet._fleet_pair_error(production_reference, guarded, 2, 3, true).is_empty(),
		"owned and matching automatic domain guard is recorded")
	var lost_guard := _run_fake(fleet, "native", "clear_domain", 1, 2, 3, false, false, true)
	_check(not lost_guard.complete and "guard changed" in lost_guard.error,
		"in-place guard context removal during flight fails qualification")
	var malformed_guard := guarded.duplicate(true)
	malformed_guard.erase("automatic_domain_guarded")
	_check(not Fleet._fleet_pair_error(production_reference, malformed_guard, 2, 3, true).is_empty(),
		"missing production guard evidence is refused")
	malformed_guard.automatic_domain_guarded = 1
	_check(not Fleet._fleet_pair_error(production_reference, malformed_guard, 2, 3, true).is_empty(),
		"malformed production guard evidence is refused")
	var wrong_start := production_native.duplicate(true)
	wrong_start.start_sha256 = "f".repeat(64)
	_check(not Fleet._fleet_pair_error(production_reference, wrong_start, 2, 3, true).is_empty(),
		"production start mismatch is refused")
	wrong_start.start_sha256 = 1
	_check(not Fleet._fleet_pair_error(production_reference, wrong_start, 2, 3, true).is_empty(),
		"malformed production start is refused")
	_check(not _run_fake(fleet, "native", "invalid_start", -1, 2, 3, false, false, true).complete,
		"production run refuses a different requested trim before ticking")
	var zero := _run_fake(fleet, "gdscript_reference", "", -1, 2, 0)
	_check(not zero.complete and "positive" in zero.error and zero.fingerprint.is_empty(), "zero samples fail closed")
	zero = _run_fake(fleet, "native", "", -1, 0, 3)
	_check(not zero.complete and "positive" in zero.error, "zero warmup fails closed")
	var stopped := _run_fake(fleet, "native", "stopped", 1)
	_check(not stopped.complete and stopped.warmup_completed == 1 and stopped.samples_completed == 0 \
		and "warmup tick 2" in stopped.error and stopped.fingerprint.is_empty(), "stopped warmup cannot pass")
	var fallback := _run_fake(fleet, "native", "fallback")
	_check(not fallback.complete and fallback.actual == "gdscript_reference", "reference fallback is refused")
	var false_native := reference.duplicate(true)
	false_native.requested = "native"
	_check(not Fleet._fleet_pair_error(reference, false_native, 2, 3).is_empty(),
		"matching reference fingerprints cannot pass as native")
	for failure: String in ["missing_context", "missing_stage", "uninstall", "change_block", "fault", "pause", "crash"]:
		var rejected := _run_fake(fleet, "native", failure, 3)
		_check(not rejected.complete and not Fleet._fleet_pair_error(reference, rejected, 2, 3).is_empty(),
			"native %s fails per-tick qualification" % failure)
	for failure: String in ["diverge_warmup", "diverge_previous", "diverge_events"]:
		var divergent := _run_fake(fleet, "native", failure, 1)
		_check(divergent.complete and divergent.fingerprint != reference.fingerprint \
			and "fingerprints differ" in Fleet._fleet_pair_error(reference, divergent, 2, 3),
			"%s is retained in the complete fingerprint" % failure)
	var replay_reference := _run_fake(fleet, "gdscript_reference", "", -1, 2, 3, true)
	var replay_native := _run_fake(fleet, "native", "", -1, 2, 3, true)
	_check(replay_reference.replay_ok and replay_native.replay_ok and replay_native.replay_native_covered \
		and Fleet._fleet_pair_error(replay_reference, replay_native, 2, 3).is_empty(),
		"checkpoint replay requires matching continuation and native coverage")
	for failure: String in ["replay_reject", "replay_initial", "replay_diverge", "replay_missing_stage"]:
		var rejected := _run_fake(fleet, "native", failure, -1, 2, 3, true)
		_check(not rejected.complete and not rejected.error.is_empty(), failure + " cannot qualify")
	var incomplete_replay := replay_native.duplicate(true)
	incomplete_replay.replay_completed -= 1
	_check(not Fleet._fleet_pair_error(replay_reference, incomplete_replay, 2, 3).is_empty(),
		"an incomplete replay cannot qualify")
	var body_reference := _run_fake(fleet, "gdscript_reference", "", -1, 2, 3, false, true)
	var body_native := _run_fake(fleet, "native", "", -1, 2, 3, false, true)
	_check(body_reference.complete and body_native.complete and body_native.stage_in_use == "body_loads" \
		and Fleet._fleet_pair_error(body_reference, body_native, 2, 3).is_empty(),
		"empty-continuous body callbacks qualify with native coverage")
	for failure: String in ["uninstall", "remove_rotor", "missing_stage", "missing_context"]:
		var rejected := _run_fake(fleet, "native", failure, 3, 2, 3, false, true)
		_check(not rejected.complete and not Fleet._fleet_pair_error(body_reference, rejected, 2, 3).is_empty(),
			"body callback %s fails qualification" % failure)
	var declared := Fleet._fleet_declared_rows()
	var terminal_rows: Array[Dictionary] = []
	for candidate: Dictionary in declared:
		if candidate.get("expected") == "physical-terminal": terminal_rows.append(candidate)
	_check(terminal_rows.size() == 8, "both MoonRunner supplies, crosswinds and contact settings are declared")
	for launch: Array in [["spatial-crosswind-v1", "pack", 1585, 1585], ["spatial-crosswind-v1", "ideal", 2014, 2014],
			["crosswind", "pack", 1768, 1760], ["crosswind", "ideal", 2047, 2047]]:
		var battery: String = launch[1]
		for soft: bool in [true, false]:
			var tick: int = launch[2 if soft else 3]
			var attempt := tick + int(launch[0] == "crosswind" and battery == "pack" and soft)
			var matching := 0
			for row: Dictionary in terminal_rows:
				if row.weather != launch[0] or row.battery != battery or row.soft_hull != soft: continue
				matching += 1
				_check(row.aircraft == "moonrunner-x99" and Fleet._fleet_terminal_tick(row) == tick \
					and Fleet._fleet_terminal_spec(row).aircraft_sha256 == FileAccess.get_sha256(Catalog.data_for(row.aircraft, battery)),
					"MoonRunner launch pins bind the battery's data file and accepted tick")
				var launch_route := TerminalRouteFleet.new()
				launch_route._report = {fleet = [], components = {}}
				for change: Array in [["expected", "flight"], ["expected", "reference-refusal"],
						["expected_terminal_tick", 1640], ["expected_terminal_tick", float(tick)], ["weather", "calm"],
						["default_battery", not row.default_battery]]:
					var spoofed := row.duplicate(true)
					spoofed[change[0]] = change[1]
					launch_route._fleet_case(spoofed, 1, 1)
					_check(launch_route.normal_calls == 0 and launch_route.terminal_calls == 0 \
						and launch_route._report.fleet.back().status == "fail", "refuse a relabelled launch even on a short run")
				var bad_hull := row.duplicate(true)
				bad_hull.merge({soft_hull = 1, expected = "flight"}, true)
				launch_route._fleet_case(bad_hull, 1, 1)
				_check(launch_route.normal_calls == 0 and launch_route._report.fleet.back().status == "fail",
					"an invalid hull flag cannot turn a declared impact into a flight")
				launch_route._fleet_case(row, 600, attempt - 601)
				_check(launch_route.normal_calls == 1 and launch_route.terminal_calls == 0, "last healthy launch tick requires a flight")
				launch_route._fleet_case(row, 600, attempt - 600)
				_check(launch_route.normal_calls == 1 and launch_route.terminal_calls == 1, "impact attempt requires a terminal proof")
				launch_route.free()
			_check(matching == 1, "one launch for %s/soft=%s" % [battery, soft])
	# Exercise historical policy without resolving its legacy ID through the current catalog.
	var historical_terminal_rows: Array[Dictionary] = []
	for soft: bool in [true, false]:
		historical_terminal_rows.append({aircraft = "skywalker-x8", vehicle = "fixed-wing", battery = "pack",
			case = "hand_launch", weather = "spatial-crosswind-v1", default_battery = true,
			soft_hull = soft, expected = "physical-terminal", expected_terminal_tick = 1640})
	for row: Dictionary in historical_terminal_rows:
		_check(Fleet._fleet_terminal_tick(row) == 1640, "observed X8 terminal has its exact accepted tick")
		for change: Array in [["aircraft", "other"], ["battery", "ideal"], ["case", "trim"],
				["weather", "crosswind"], ["vehicle", "rotorcraft"], ["soft_hull", 1],
				["default_battery", 1], ["expected_terminal_tick", 1639]]:
			var changed := row.duplicate(true)
			changed[change[0]] = change[1]
			_check(Fleet._fleet_terminal_tick(changed) < 0, "terminal rejects another " + str(change[0]))
	if not historical_terminal_rows.is_empty():
		var terminal_route := TerminalRouteFleet.new()
		terminal_route._report = {fleet = [], components = {}}
		terminal_route._fleet_case(historical_terminal_rows[0], 1, 1)
		_check(terminal_route.normal_calls == 1 and terminal_route.terminal_calls == 0,
			"a shorter horizon remains an ordinary flight")
		terminal_route._fleet_case(historical_terminal_rows[0], 600, 1040)
		_check(terminal_route.normal_calls == 1 and terminal_route.terminal_calls == 1,
			"a horizon ending at the accepted collision requires the physical-terminal proof")
		terminal_route.free()
	# These two flights once had to stop at a known tick, because the glow engine refused to hold a stopped propeller.
	var fs64v_runway_rows := 0
	for declared_row: Dictionary in Fleet._fleet_selected_rows(declared, "stik-glow-fs64v-4t", "gusty", ""):
		if declared_row.case != "runway" or declared_row.battery != "ideal":
			continue
		fs64v_runway_rows += 1
		_check(declared_row.get("expected", "flight") == "flight" and not declared_row.has("expected_runtime_tick"),
			"FS64V gusty runway is an ordinary flight: soft=%s" % declared_row.soft_hull)
	_check(fs64v_runway_rows == 2, "both FS64V soft-hull runway rows are declared")
	var owner_fixture := FakeSession.new()
	var original_owner: Callable = owner_fixture.sim.model.stage
	var wrapper := func(body: Variant, continuous: Variant, at: Variant) -> Variant:
		return original_owner.call(body, continuous, at)
	owner_fixture.sim.model.stage = wrapper
	var owner_expected := {stage = wrapper, loads = Callable(), rotor_momentum = Callable(),
		block_loads = Callable(), block_derivative = Callable(), stage_rotor_momentum = Callable()}
	_check(Fleet._fleet_backend_owner_error(owner_fixture, "gdscript_reference", {backend = "gdscript_reference"},
		owner_expected, null, null).is_empty(), "reference wrapper retains its verified owner")
	owner_fixture.sim.model.stage = original_owner
	_check(not Fleet._fleet_backend_owner_error(owner_fixture, "gdscript_reference", {backend = "gdscript_reference"},
		owner_expected, null, null).is_empty(), "replacing the reference wrapper fails ownership")
	owner_fixture.sim.model.stage = wrapper
	owner_fixture.actual = "native"
	_check(not Fleet._fleet_backend_owner_error(owner_fixture, "gdscript_reference", {backend = "gdscript_reference"},
		owner_expected, null, null).is_empty(), "reference identity changing after rejection fails ownership")
	owner_fixture.free()
	for id: String in Catalog.flyable_ids():
		_check(not Fleet._fleet_selected_rows(declared, id, "", "").is_empty(), "catalog aircraft is declared: " + id)
	for id: String in Catalog.airplane_flyable_ids():
		if not Catalog.has_battery_mode(id, "pack"):
			continue
		var found := {}
		for row: Dictionary in Fleet._fleet_selected_rows(declared, id, "calm", "on"):
			found[row.battery] = true
		_check(found.has("pack") and found.has("ideal"), "both battery modes declared: " + id)
	var rotor_rows := Fleet._fleet_selected_rows(declared, "xcell-60-research", "calm", "")
	_check(rotor_rows.size() == 2 and rotor_rows[0].vehicle == "rotorcraft",
		"helicopter airborne and ground routes are declared")
	var rotor_all := Fleet._fleet_selected_rows(declared, "xcell-60-research", "", "")
	var rotor_refusals := Fleet._fleet_selected_rows(declared, "xcell-60-research", "hot-high", "")
	_check(rotor_all.size() == 14 and rotor_refusals.size() == 2,
		"six supported helicopter conditions and the hot-high reference refusal are declared for both starts")
	var expected_failure := {ok = false, phase = "reset",
		reason = "reset failed: Helicopter start refused: " + Fleet.HELICOPTER_TRIM_REFUSAL}
	_check(Fleet._fleet_expected_refusal(rotor_refusals[0], expected_failure), "the known trim refusal is explicit")
	_check(not Fleet._fleet_expected_refusal(rotor_rows[0], expected_failure) \
		and not Fleet._fleet_expected_refusal(rotor_refusals[0], {ok = false, phase = "weather", reason = Fleet.HELICOPTER_TRIM_REFUSAL}) \
		and not Fleet._fleet_expected_refusal(rotor_refusals[0], {ok = false, phase = "reset", reason = "different failure"}) \
		and not Fleet._fleet_expected_refusal(rotor_refusals[0], {ok = true}) \
		and not Fleet._fleet_expected_refusal(rotor_refusals[1], expected_failure),
		"setup failure, wrong condition, different reset failure and successful start do not masquerade as trim refusal")
	var stik_refusals: Array[Dictionary] = []
	var bounded_runway_refusals: Array[Dictionary] = []
	var bounded_trim_refusals: Array[Dictionary] = []
	for row: Dictionary in declared:
		if row.get("expected") == "reference-refusal" and Fleet._fleet_is_stik_runway_refusal(row):
			stik_refusals.append(row)
		elif row.get("expected") == "reference-refusal" and Fleet._fleet_is_runway_boundary(row):
			bounded_runway_refusals.append(row)
		elif row.get("expected") == "reference-refusal" and Fleet._fleet_is_trim_boundary(row):
			bounded_trim_refusals.append(row)
	_check(stik_refusals.size() == 8,
		"only the observed runway refusals are marked (Mega Stick forward sweep: turbulent 2, cool-dense 2; Impulso XL: crosswind 4)")
	_check(bounded_runway_refusals.is_empty(), "no runway start is a bounded refusal since the friction-sharing fallback")
	_check(bounded_trim_refusals.size() == 6, "MoonRunner ideal and both Porter supply modes refuse hot-high half power")
	for row: Dictionary in bounded_trim_refusals:
		_check(row.aircraft == "guaro3d-twin-porter" or (row.aircraft == "moonrunner-x99" and row.battery == "ideal"),
			"no other battery or aircraft inherits a trim refusal")
		var other_reason: String = Fleet.TRIM_START_REFUSAL if row.aircraft == "guaro3d-twin-porter" \
			else Fleet.TRIM_START_BOUNDARIES["guaro3d-twin-porter"].reason
		_check(not Fleet._fleet_expected_refusal(row, {ok = false, phase = "reset", reason = other_reason}),
			"the other installation's trim failure cannot qualify")
		var trim_route := TerminalRouteFleet.new()
		trim_route._report = {fleet = [], components = {}}
		for claimed_default: bool in [row.default_battery, not row.default_battery]:
			var spoofed := row.duplicate(true)
			spoofed.expected = "flight"
			spoofed.default_battery = claimed_default
			trim_route._fleet_case(spoofed, 1, 1)
			_check(trim_route.normal_calls == 0 and trim_route._report.fleet.back().status == "fail",
				"changing the claimed default cannot turn a trim refusal into a flight")
		trim_route.free()
	for soft: bool in [true, false]:
		var old_trim := {aircraft = "skywalker-x8", vehicle = "fixed-wing", battery = "ideal",
			case = "airborne_half_power", weather = "hot-high", default_battery = false, soft_hull = soft}
		_check(Fleet._fleet_is_trim_boundary(old_trim), "historic trim predicate retains its original identity")
		_check(Fleet.TRIM_START_BOUNDARIES["skywalker-x8"].batteries.ideal.aircraft_sha256 \
			!= Fleet.TRIM_START_BOUNDARIES["moonrunner-x99"].batteries.ideal.aircraft_sha256,
			"historic trim proof does not match MoonRunner")
	for row: Dictionary in declared:
		if row.get("aircraft") in Fleet.RUNWAY_START_BOUNDARIES and row.get("expected") == "reference-refusal":
			_check(Fleet._fleet_is_runway_boundary(row), "other weather, battery or start is not classified")
		if row.get("aircraft") in Fleet.TRIM_START_BOUNDARIES and row.get("expected") == "reference-refusal":
			_check(Fleet._fleet_is_trim_boundary(row), "other weather, battery or start is not classified")
	var stik_failure := {ok = false, phase = "reset", reason = Fleet.STIK_RUNWAY_REFUSAL}
	for row: Dictionary in stik_refusals:
		_check(Fleet._fleet_expected_refusal_pair(row, stik_failure, stik_failure),
			"the exact matching Stik reset refusal is declared: %s/%s/soft=%s" % [row.aircraft, row.weather, row.soft_hull])
	# The Mega Stick has no battery versions, so its row also proves that a battery name cannot be swapped.
	var stik_row: Dictionary = stik_refusals.filter(func(row: Dictionary) -> bool:
		return row.aircraft == "mega-stick-forward-sweep")[0].duplicate(true)
	var altered_row := stik_row.duplicate(true)
	altered_row.aircraft = "gp-extra-300s-60"
	_check(not Fleet._fleet_expected_refusal(altered_row, stik_failure), "another aircraft cannot match the Stik refusal")
	altered_row = stik_row.duplicate(true)
	altered_row.weather = "calm"
	_check(not Fleet._fleet_expected_refusal(altered_row, stik_failure), "another weather cannot match the Stik refusal")
	altered_row = stik_row.duplicate(true)
	altered_row.case = "trim"
	_check(not Fleet._fleet_expected_refusal(altered_row, stik_failure), "another start cannot match the Stik refusal")
	altered_row = stik_row.duplicate(true)
	altered_row.battery = "pack"
	_check(not Fleet._fleet_expected_refusal(altered_row, stik_failure), "another battery cannot match the Stik refusal")
	altered_row = stik_row.duplicate(true)
	altered_row.soft_hull = null
	_check(not Fleet._fleet_expected_refusal(altered_row, stik_failure), "missing contact selection cannot match the Stik refusal")
	_check(not Fleet._fleet_expected_refusal_pair(stik_row, stik_failure,
		{ok = false, phase = "weather", reason = Fleet.STIK_RUNWAY_REFUSAL}) \
		and not Fleet._fleet_expected_refusal_pair(stik_row, stik_failure,
			{ok = false, phase = "reset", reason = Fleet.STIK_RUNWAY_REFUSAL + " different"}) \
		and not Fleet._fleet_expected_refusal_pair(stik_row, stik_failure, {ok = true}) \
		and not Fleet._fleet_expected_refusal_pair(stik_row, {ok = false, phase = "backend"}, stik_failure),
		"a mismatch from either requested backend fails the paired refusal")
	var refusal_fixture := RefusalFleet.new()
	refusal_fixture._report = {fleet = [], components = {}}
	refusal_fixture.reference_result = stik_failure
	refusal_fixture.native_result = stik_failure
	refusal_fixture._fleet_case(stik_row, 2, 3)
	var refusal_result: Dictionary = refusal_fixture._report.fleet.back()
	_check(refusal_result.status == "reference-refused" and not refusal_result.fingerprint_equal \
		and not refusal_result.reference.complete and not refusal_result.native.complete \
		and refusal_result.reference.phase == "reset" and refusal_result.native.phase == "reset" \
		and refusal_result.reference.error == Fleet.STIK_RUNWAY_REFUSAL \
		and refusal_result.native.error == Fleet.STIK_RUNWAY_REFUSAL and refusal_fixture._failures.is_empty(),
		"matching refusals record both attempts without qualifying a native flight")
	for mismatch: Dictionary in [{ok = false, phase = "weather", reason = Fleet.STIK_RUNWAY_REFUSAL},
			{ok = false, phase = "reset", reason = "different failure"}]:
		refusal_fixture._report = {fleet = [], components = {}}
		refusal_fixture._failures = PackedStringArray()
		refusal_fixture.native_result = mismatch
		refusal_fixture._fleet_case(stik_row, 2, 3)
		_check(refusal_fixture._report.fleet.back().status == "fail" and not refusal_fixture._failures.is_empty(),
			"a mismatched native attempt is reported as a failure")
	refusal_fixture.free()
	for row: Dictionary in stik_refusals:
		var built: Dictionary = fleet._build_fleet_session(row, NativeStage.BACKEND_REFERENCE)
		_check(Fleet._fleet_expected_refusal(row, built), "actual Stik reference reset refuses: %s/%s/soft=%s %s" \
			% [row.aircraft, row.weather, row.soft_hull, built.get("reason", "started")])
		if built.get("ok", false): built.session.free()
	var observed_starts: Array[Dictionary] = bounded_runway_refusals.duplicate()
	if Fleet._fleet_linux_observations_apply():
		observed_starts.append_array(bounded_trim_refusals)
	else:
		print("NK3 fleet policy: exact trim observations require Linux x86_64")
	for row: Dictionary in observed_starts:
		var observed: Dictionary = fleet._build_fleet_session(row, NativeStage.BACKEND_REFERENCE)
		_check(Fleet._fleet_expected_refusal(row, observed) \
			and Fleet._fleet_start_proof_valid(row, observed.get("startup_proof"), NativeStage.BACKEND_REFERENCE),
			"actual bounded reference failure retains the observed typed state: %s/soft=%s" % [row.aircraft, row.soft_hull])
		if observed.get("ok", false):
			observed.session.free()
			continue
		if row.aircraft == "big-gasser-123":
			_check(not Fleet._fleet_start_proof_valid(row, observed.startup_proof, NativeStage.BACKEND_REFERENCE, "production"),
				"reference trim proof cannot qualify the production pose")
		var synthetic_native: Dictionary = observed.duplicate(true)
		var native_proof: Dictionary = synthetic_native.get("startup_proof", {})
		if native_proof.is_empty(): continue
		native_proof.requested = NativeStage.BACKEND_NATIVE
		for key: String in ["before_status", "after_status"]:
			native_proof[key].requested = NativeStage.BACKEND_NATIVE
			native_proof[key].reason = "pending configuration requires reset"
		_check(Fleet._fleet_expected_refusal_pair(row, observed, synthetic_native),
			"paired bounded proof requires both reference-owned reset outcomes")
		var forged_reference: Dictionary = observed.duplicate(true)
		var forged_native: Dictionary = synthetic_native.duplicate(true)
		for forged: Dictionary in [forged_reference, forged_native]:
			forged.startup_proof.before_live_config_bytes_hex = "00"
			forged.startup_proof.live_config_bytes_hex = "00"
			forged.startup_proof.live_config_sha256 = Fleet._fleet_encoded_sha256(PackedByteArray([0]))
		_check(not Fleet._fleet_expected_refusal_pair(row, forged_reference, forged_native),
			"matching rehashed live configurations cannot replace the pinned observation")
		for field: String in ["before_live_config_bytes_hex", "live_config_bytes_hex", "live_config_sha256"]:
			var incomplete: Dictionary = synthetic_native.duplicate(true)
			incomplete.startup_proof.erase(field)
			_check(not Fleet._fleet_expected_refusal_pair(row, observed, incomplete),
				"bounded proof rejects missing " + field)
		for change: Array in [["before_helper_absent", false], ["after_helper_absent", false],
				["model_retained", false], ["callbacks_retained", false], ["kernel_guard_retained", false],
				["owner_guard_retained", false], ["input_configuration_retained", false],
				["selection_valid_before", false], ["selection_valid_after", false],
				["live_configuration_retained", false], ["before_live_config_bytes_hex", "00"],
				["live_config_bytes_hex", "00"], ["live_config_bytes_hex", ""],
				["live_config_sha256", "0".repeat(64)],
				["reference_callbacks_before", false], ["reference_callbacks_after", false],
				["callbacks_retained", 1], ["outcome_dictionary_empty", 1],
				["outcome_status", "invalid_input"], ["outcome_empty", false],
				["config_sha256", "0".repeat(64)], ["outcome_bytes_hex", "00"],
				["before_frame_bytes_hex", "00"]]:
			var altered: Dictionary = synthetic_native.duplicate(true)
			altered.startup_proof[change[0]] = change[1]
			_check(not Fleet._fleet_expected_refusal_pair(row, observed, altered),
				"bounded proof rejects altered " + str(change[0]))
		for change: Array in [["aircraft", "f4u-corsair-250"], ["weather", "spatial-crosswind-v1"],
				["battery", "invalid-battery"], ["case", "trim"], ["soft_hull", null]]:
			var boundary_changed_row: Dictionary = row.duplicate(true)
			boundary_changed_row[change[0]] = change[1]
			_check(not Fleet._fleet_expected_refusal_pair(boundary_changed_row, observed, synthetic_native),
				"bounded refusal rejects a different " + str(change[0]))
	# Exercise the real policy when the verified native library is installed. A library-free
	# policy test still checks the refusal predicate and the reference starts below.
	var native_available: bool = NativeStage.library_status().get("ok", false)
	if native_available:
		fleet._report = {fleet = [], components = {}}
		for row: Dictionary in stik_refusals + rotor_refusals:
			fleet._fleet_case(row, 2, 3)
			var result: Dictionary = fleet._report.fleet.back()
			_check(result.status == "reference-refused" and not result.fingerprint_equal \
				and not result.reference.complete and not result.native.complete \
				and result.reference.phase == "reset" and result.native.phase == "reset" \
				and result.reference.error == result.native.error and Fleet._fleet_expected_refusal(row,
					{ok = false, phase = result.reference.phase, reason = result.reference.error}),
				"actual paired reset refusal is recorded without a flight pass: %s/%s/%s/soft=%s" \
				% [row.aircraft, row.case, row.weather, row.soft_hull])
		_check(fleet._failures.is_empty(), "actual paired reset refusals leave no policy errors")
		for row: Dictionary in observed_starts:
			fleet._fleet_case(row, 2, 3)
			var result: Dictionary = fleet._report.fleet.back()
			_check(result.status == "reference-refused" and not result.fingerprint_equal \
				and not result.reference.complete and not result.native.complete \
				and result.reference.phase == "reset" and result.native.phase == "reset" \
				and result.reference.error == result.native.error and result.has("startup_proof"),
				"actual paired bounded reset refuses without native-flight credit: %s/soft=%s" % [row.aircraft, row.soft_hull])
		_check(fleet._failures.is_empty(), "actual paired bounded reset proofs leave no policy errors")
	else:
		print("NK3 fleet policy: native reset checks skipped (verified library unavailable)")
	if OS.get_cmdline_user_args().has("--require-physical-terminal"):
		_check(native_available, "verified native stage is available for physical-terminal pairs")
		if native_available:
			fleet._report = {fleet = [], components = {}}
			fleet._failures = PackedStringArray()
			for row: Dictionary in terminal_rows:
				fleet._fleet_case(row, 2, 3)
				var short_run: Dictionary = fleet._report.fleet.back()
				_check(short_run.status == "pass" and short_run.reference.complete and short_run.native.complete \
					and short_run.native.native_covered_every_tick,
					"shorter MoonRunner horizon remains a healthy native/reference flight: soft=%s" % row.soft_hull)
			fleet._report = {fleet = [], components = {}}
			fleet._failures = PackedStringArray()
			var actual_terminals := 0
			for row: Dictionary in terminal_rows:
				fleet._fleet_terminal_case(row, 600, 2400)
				var result: Dictionary = fleet._report.fleet.back()
				var proof: Dictionary = result.get("physical_terminal", {})
				var accepted: bool = result.status == "physical-terminal" and not result.reference.complete \
					and not result.native.complete and not result.fingerprint_equal \
					and Fleet._fleet_terminal_proof_error(row, proof, 600, 2400).is_empty()
				_check(accepted, "actual paired collision is separate from flights: soft=%s" % row.soft_hull)
				if not accepted: continue
				actual_terminals += 1
				for change: Array in [["terminal_tick", 1640], ["terminal_accepted", not proof.terminal_accepted],
						["reference_input_reads", proof.reference_input_reads - 1], ["prefix_boundaries", proof.prefix_boundaries - 1],
						["previous_state_retained", false], ["stopped_unchanged", false],
						["native_covered_every_tick", false], ["native_owner_every_tick", false],
						["model_contract_retained", false], ["physical_configuration_retained", false],
						["live_configuration_retained", false], ["no_holds", false], ["native_context_calls", row.expected_terminal_tick - 1],
						["native_stage_calls", row.expected_terminal_tick * 4 - 1], ["reference_prefix_sha256", "0".repeat(64)]]:
					var altered: Dictionary = proof.duplicate(true)
					altered[change[0]] = change[1]
					_check(not Fleet._fleet_terminal_proof_error(row, altered, 600, 2400).is_empty(),
						"physical-terminal proof rejects changed " + str(change[0]))
				for field: String in ["terminal_frame", "terminal_view", "impact", "contact_event",
						"physical_configuration", "reference_live_configuration", "native_live_configuration"]:
					var forged: Dictionary = proof.duplicate(true)
					forged[field + "_bytes_hex"] = "00"
					forged[field + "_sha256"] = Fleet._fleet_encoded_sha256("00".hex_decode())
					if field == "terminal_frame": forged.stopped_frame_bytes_hex = "00"
					if field == "terminal_view": forged.stopped_view_bytes_hex = "00"
					_check(not Fleet._fleet_terminal_proof_error(row, forged, 600, 2400).is_empty(),
						"physical-terminal proof rejects rehashed " + field)
				var forged_view: Dictionary = proof.duplicate(true)
				forged_view.terminal_view.crash.impact.obstacle_id = "another-tree"
				forged_view.terminal_view_bytes_hex = var_to_bytes(forged_view.terminal_view).hex_encode()
				forged_view.terminal_view_sha256 = Fleet._fleet_encoded_sha256(forged_view.terminal_view_bytes_hex.hex_decode())
				forged_view.stopped_view_bytes_hex = forged_view.terminal_view_bytes_hex
				_check(not Fleet._fleet_terminal_proof_error(row, forged_view, 600, 2400).is_empty(),
					"physical-terminal proof rejects coherently rehashed collision metadata")
				var forged_configs: Dictionary = proof.duplicate(true)
				for side: String in ["reference", "native"]:
					forged_configs[side + "_live_configuration_bytes_hex"] = "00"
					forged_configs[side + "_live_configuration_sha256"] = Fleet._fleet_encoded_sha256("00".hex_decode())
				_check(not Fleet._fleet_terminal_proof_error(row, forged_configs, 600, 2400).is_empty(),
					"physical-terminal proof rejects paired rehashed live configurations")
				for change: Array in [["binary_sha256", "0".repeat(64)], ["abi_version", 3], ["abi_version", 2.0],
						["backend_version", "other"], ["source_sha256", "0".repeat(64)], ["lock_sha256", "0".repeat(64)]]:
					var forged_owner: Dictionary = proof.duplicate(true)
					forged_owner.native_identity[change[0]] = change[1]
					_check(not Fleet._fleet_terminal_proof_error(row, forged_owner, 600, 2400).is_empty(),
						"physical-terminal proof rejects changed native " + str(change[0]))
			_check(actual_terminals == 8 and fleet._failures.is_empty(), "all eight physical-terminal pairs are proven")
			if actual_terminals == 8 and fleet._failures.is_empty() and _failures == 0:
				print("NK3_PHYSICAL_TERMINAL_NATIVE verdict=pass")
	var filtered := Fleet._fleet_selected_rows(declared, Catalog.DEFAULT_ID, "calm", "on")
	_check(not filtered.is_empty() and filtered.size() < declared.size(), "filters select a scoped matrix")
	for row: Dictionary in filtered:
		_check(row.aircraft == Catalog.DEFAULT_ID and row.weather == "calm" and row.soft_hull == true,
			"scoped row respects all filters")
	for row: Dictionary in rotor_all:
		var built: Dictionary = fleet._build_fleet_session(row, "gdscript_reference")
		var label := "%s/%s" % [row.case, row.weather]
		if row.expected == "reference-refusal":
			_check(Fleet._fleet_expected_refusal(row, built),
				"actual hot-high reference reset refuses: " + label + " " + str(built.get("reason", "started")))
			if built.get("ok", false): built.session.free()
			continue
		_check(built.ok, "actual helicopter reference start: " + label + " " + str(built.get("reason", "")))
		if built.ok:
			var real_session: Node = built.session
			var real_run: Dictionary = fleet._fleet_run_session(real_session, "gdscript_reference", 2, 3, true)
			_check(real_run.complete and real_run.replay_ok and real_run.replay_completed == 5,
				"actual helicopter reference and checkpoint continuation: " + label + " " + str(real_run.error))
			real_session.free()
	fleet.free()
	print("NK3 fleet policy: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)

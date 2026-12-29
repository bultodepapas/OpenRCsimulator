extends SceneTree

const Session := preload("res://sim/ground_vehicle/session.gd")
const InputSampler := preload("res://input/ground_vehicle_input.gd")
const VehicleData := preload("res://physics/ground_vehicle/vehicle_data.gd")
const VehicleDynamics := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Course := preload("res://physics/ground_vehicle/course.gd")

class ExportFaultSession extends "res://sim/ground_vehicle/session.gd":
	var fail_after_metadata_write := false
	var refuse_metadata_cleanup := false
	var refuse_stage_cleanup := false
	var partial_metadata_path := ""

	func _write_new_file(path: String, content: String) -> String:
		if not fail_after_metadata_write:
			return super._write_new_file(path, content)
		var status := super._write_new_file(path, "{")
		if not status.is_empty():
			return status
		partial_metadata_path = path
		return "injected metadata write failure"

	func _remove_recording_export_path(path: String) -> Error:
		if (refuse_metadata_cleanup and path == partial_metadata_path) \
				or (refuse_stage_cleanup and path.ends_with(".recording")):
			return ERR_FILE_NO_PERMISSION
		return super._remove_recording_export_path(path)


var checks := 0
var failures := 0


func _initialize() -> void:
	_test_sha256_contract()
	var session = ExportFaultSession.new()
	_test_prepare_and_transaction(session)
	if failures == 0:
		_test_braking_checkpoint_events()
	if failures == 0:
		_test_garage_reverse_checkpoint_replay(session)
	if failures == 0:
		_test_experiment_and_reset(session)
	if failures == 0:
		_test_recording_export(session)
	if failures == 0:
		_test_faulted_recording(session)
	session.free()
	if failures == 0:
		_test_checkpoint_json_serialization()
		_test_long_checkpoint_tape()
	if failures == 0:
		_test_native_backend_switch_guards()
	print("RCV session: %d checks, %d failed" % [checks, failures])
	quit(0 if failures == 0 else 1)


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error("FAIL: " + label)


func _neutral(armed: bool = true) -> Dictionary:
	return {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false,
		"source": "keyboard", "armed": armed}


func _test_sha256_contract() -> void:
	var session := Session.new()
	var digest := "0123456789abcdef".repeat(4)
	var invalid: Array = [null, true, 64, StringName(digest), digest.to_upper(),
		"+" + digest.substr(1), "-" + digest.substr(1), "0x" + digest.substr(2),
		" " + digest.substr(1), digest.substr(0, 63) + "\n", "１" + digest.substr(1),
		digest.substr(0, 31) + "g" + digest.substr(32), digest.substr(1), digest + "0"]
	_check("native SHA validator accepts a canonical digest", VehicleDynamics._sha256_is_valid(digest))
	_check("Session accepts canonical digest", session._sha256_field_is_valid(digest, false))
	_check("SHA empty remains invalid", not VehicleDynamics._sha256_is_valid(""))
	_check("Session empty requires explicit allowance", not session._sha256_field_is_valid("", false)
		and session._sha256_field_is_valid("", true))
	for index in invalid.size():
		_check("SHA rejects malformed digest %d" % index, not VehicleDynamics._sha256_is_valid(invalid[index]))
		_check("Session rejects malformed digest regardless of empty allowance %d" % index,
			not session._sha256_field_is_valid(invalid[index], false)
			and not session._sha256_field_is_valid(invalid[index], true))
	session.free()


func _test_prepare_and_transaction(session) -> void:
	_check("default session prepares", session.prepare_default())
	if not session.prepared:
		return
	_check("new session starts paused at tick zero", session.paused and session.tick == 0 and session.time_s() == 0.0)
	var state: PackedFloat64Array = session.state_snapshot()
	_check("initial state is a 31-float64 vector", state.size() == 31 and typeof(session.state) == TYPE_PACKED_FLOAT64_ARRAY)
	_check("initial telemetry has four wheel loads", session.last_telemetry.get("wheel_load_n", PackedFloat64Array()).size() == 4)
	var initial_checkpoint: Dictionary = session.checkpoint()
	var initial_json: Variant = JSON.parse_string(JSON.stringify(initial_checkpoint, "", true, true))
	_check("tick-zero checkpoint represents its empty control tape without invalid base64 calls",
		not initial_checkpoint.is_empty() and int(initial_checkpoint.get("tick", -1)) == 0
		and initial_checkpoint.get("control_tape_f64_chunks") == []
		and str(initial_checkpoint.get("control_tape_sha256", "")) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"
		and session.can_restore_checkpoint(initial_checkpoint))
	_check("JSON roundtrip preserves a restorable initial checkpoint",
		typeof(initial_json) == TYPE_DICTIONARY and session.can_restore_checkpoint(initial_json))
	_check("initial checkpoint restores byte-exact state and remains at tick zero",
		session.restore_checkpoint(initial_json) and session.tick == 0 and session.paused
		and _arrays_equal(session.state_snapshot(), state) and session.control_tape_snapshot().is_empty())
	var exposed: PackedFloat64Array = session.state
	exposed[0] += 17.0
	_check("public state access is isolated from the simulation state", session.state_snapshot()[0] == state[0])
	var original_tick: int = session.tick
	var original_state: PackedFloat64Array = session.state_snapshot()
	var broken := {"ok": false, "errors": PackedStringArray(["deliberate load failure"])}
	_check("failed prepare is rejected", not session.prepare(broken, {}))
	_check("failed prepare preserves the prepared state", session.prepared and session.tick == original_tick
		and _arrays_equal(session.state_snapshot(), original_state))
	_check("failed load has a useful diagnostic", not session.load_error.is_empty())
	_check("pre-pause neutral sample is observed", session.tick_once(_neutral()))
	session.pause("test-pause")
	_check("pausing requires a fresh neutral sample before resume", not session.resume())
	_check("fresh neutral input allows explicit resume", session.tick_once(_neutral()) and session.resume())
	session.pause("test-complete")


func _test_braking_checkpoint_events() -> void:
	var source = Session.new()
	var prepared: bool = source.prepare_default()
	_check("braking event fixture prepares", prepared)
	if not prepared:
		source.free()
		return
	_check("braking event fixture resumes from a neutral sample",
		source.tick_once(_neutral()) and source.resume())
	var throttle := _neutral()
	throttle.throttle = 1.0
	var accelerated := true
	for _tick in 480:
		if not source.tick_once(throttle):
			accelerated = false
			break
	_check("braking event fixture reaches measurable forward speed", accelerated
		and float(source.telemetry_snapshot().get("forward_speed_m_per_s", 0.0)) > 0.5)
	var brake := _neutral()
	brake.brake = 1.0
	var braking_event_seen := false
	var braking_completed := true
	for _tick in 1200:
		if not source.tick_once(brake):
			braking_completed = false
			break
		for event: Dictionary in source.event_tape_snapshot():
			if str(event.get("type", "")) == "braking_distance":
				braking_event_seen = true
				break
		if braking_event_seen:
			break
	_check("full braking emits the declared braking-distance event", braking_completed and braking_event_seen)
	var braking_events: Array[Dictionary] = source.event_tape_snapshot()
	var expected_state: PackedFloat64Array = source.state_snapshot()
	var expected_damage: PackedFloat64Array = source.damage_snapshot()
	var expected_tape: PackedFloat64Array = source.control_tape_snapshot()
	var expected_checkpoint: Dictionary = source.checkpoint()
	_check("checkpoint with a braking-distance event is restorable",
		braking_event_seen and not expected_checkpoint.is_empty()
		and source.can_restore_checkpoint(expected_checkpoint))
	var corrupt_values := expected_checkpoint.duplicate(true)
	corrupt_values.event_values_f64_base64 = "AAAA"
	corrupt_values.checkpoint_sha256 = source._checkpoint_hash(corrupt_values)
	_check("rehashed truncated event measurements are rejected", not source.can_restore_checkpoint(corrupt_values))
	var boundary := expected_checkpoint.duplicate(true)
	var threshold := 0.5000000000000001
	for event: Dictionary in boundary.event_tape:
		if event.type == "braking_distance":
			event.initial_speed_m_per_s = threshold
	boundary.event_values_f64_base64 = source._base64_bytes(PackedFloat64Array(
		source._event_values(boundary.event_tape, boundary.braking_run)).to_byte_array())
	for event: Dictionary in boundary.event_tape:
		if event.type == "braking_distance":
			event.initial_speed_m_per_s = 0.5
	boundary.event_tape_sha256 = source._hash_variant(boundary.event_tape)
	boundary.checkpoint_sha256 = source._checkpoint_hash(boundary)
	_check("braking threshold uses exact bytes when the JSON mirror rounds down", source.can_restore_checkpoint(boundary))
	boundary.erase("event_values_f64_base64")
	boundary.checkpoint_sha256 = source._checkpoint_hash(boundary)
	_check("legacy JSON still rejects an exact 0.5 m/s braking start", not source.can_restore_checkpoint(boundary))
	var out_of_range_event_checkpoint: Dictionary = expected_checkpoint.duplicate(true)
	var out_of_range_events: Array = out_of_range_event_checkpoint.event_tape.duplicate(true)
	var changed_event := false
	for event: Variant in out_of_range_events:
		if typeof(event) == TYPE_DICTIONARY and str(event.get("type", "")) == "jump":
			event["speed_m_per_s"] = -1.0
			changed_event = true
			break
	out_of_range_event_checkpoint.event_tape = out_of_range_events
	out_of_range_event_checkpoint.event_tape_sha256 = source._hash_variant(out_of_range_events)
	out_of_range_event_checkpoint.checkpoint_sha256 = source._checkpoint_hash(out_of_range_event_checkpoint)
	_check("self-hashed event with out-of-range speed is rejected",
		changed_event and not source.can_restore_checkpoint(out_of_range_event_checkpoint))
	var extra_field_checkpoint: Dictionary = expected_checkpoint.duplicate(true)
	var extra_field_events: Array = extra_field_checkpoint.event_tape.duplicate(true)
	if not extra_field_events.is_empty() and typeof(extra_field_events[0]) == TYPE_DICTIONARY:
		extra_field_events[0]["unexpected"] = true
	extra_field_checkpoint.event_tape = extra_field_events
	extra_field_checkpoint.event_tape_sha256 = source._hash_variant(extra_field_events)
	extra_field_checkpoint.checkpoint_sha256 = source._checkpoint_hash(extra_field_checkpoint)
	_check("self-hashed event with unexpected fields is rejected",
		not extra_field_events.is_empty() and not source.can_restore_checkpoint(extra_field_checkpoint))
	var fork = Session.new()
	var fork_prepared: bool = fork.prepare_default()
	var roundtrip: Variant = JSON.parse_string(JSON.stringify(expected_checkpoint, "", true, true))
	var restored := fork_prepared and fork.restore_checkpoint(roundtrip)
	_check("braking checkpoint restores exact state, damage, controls, and events", restored
		and _arrays_equal(fork.state_snapshot(), expected_state)
		and _arrays_equal(fork.damage_snapshot(), expected_damage)
		and _arrays_equal(fork.control_tape_snapshot(), expected_tape)
		and fork.event_tape_snapshot() == braking_events)
	var replayed := restored and fork.replay(expected_tape)
	_check("braking-distance event survives exact replay", replayed
		and _arrays_equal(fork.state_snapshot(), expected_state)
		and _arrays_equal(fork.damage_snapshot(), expected_damage)
		and fork.event_tape_snapshot() == braking_events)
	fork.free()
	source.free()


func _test_garage_reverse_checkpoint_replay(session) -> void:
	var sampler = InputSampler.new()
	_check("neutral sample is armed before opening garage", session.tick_once(sampler.sample({}, {})))
	_check("garage hold is accepted", session.add_pause_hold("garage"))
	_check("garage release is explicit", session.release_pause_hold("garage") and session.paused)
	_check("stale neutral sample cannot resume after garage hold", not session.resume())
	var held_reverse: Dictionary = sampler.sample({"reverse": true}, {})
	_check("keyboard S samples reverse throttle", held_reverse.throttle == 1.0 and held_reverse.reverse)
	_check("paused garage samples input without advancing", session.tick_once(held_reverse)
		and session.paused and session.tick == 0)
	_check("held reverse cannot resume after garage release", not session.resume())
	var neutral: Dictionary = sampler.sample({}, {})
	_check("neutral sample arms the input", neutral.armed and neutral.throttle == 0.0)
	_check("paused neutral sample leaves tick unchanged", session.tick_once(neutral) and session.tick == 0)
	_check("resume requires an explicit request after neutral", session.resume() and not session.paused)

	var start_north: float = session.state_snapshot()[0]
	for _index in range(240):
		var reverse := _neutral()
		reverse.throttle = 1.0
		reverse.steering = 0.12345678901234568
		reverse.reverse = true
		if not session.tick_once(reverse):
			break
	_check("reverse controls advance one second of fixed ticks", session.tick == 240 and absf(session.time_s() - 1.0) < 1.0e-12)
	_check("reverse input produces negative forward speed", float(session.last_telemetry.get("forward_speed_m_per_s", 0.0)) < -1.0e-4)
	_check("reverse input moves the chassis backward", session.state_snapshot()[0] < start_north)
	var current_model: Dictionary = session.model_snapshot()
	var current_course: Dictionary = session.course_snapshot()
	var road := func(north_m: float, east_m: float) -> Dictionary:
		return Course.sample(current_course, north_m, east_m)
	var reverse_controls := {"throttle": 1.0, "steering": 0.12345678901234568, "brake": 0.0, "reverse": true}
	var expected_telemetry: Dictionary = VehicleDynamics.telemetry(
		session.state_snapshot(), current_model, road, reverse_controls)
	_check("accepted tick telemetry uses the exact accepted controls",
		_arrays_equal(session.last_telemetry.get("wheel_longitudinal_force_n", PackedFloat64Array()),
			expected_telemetry.get("wheel_longitudinal_force_n", PackedFloat64Array())))
	var tape: PackedFloat64Array = session.control_tape_snapshot()
	_check("complete controls are compact float64 tape", tape.size() == session.tick * 4
		and tape[0] == 1.0 and tape[1] == 0.12345678901234568 and tape[3] == 1.0)

	var checkpoint_before_recovery: Dictionary = session.checkpoint()
	_check("checkpoint contains matching model/course identities and complete tape",
		not checkpoint_before_recovery.is_empty() and Marshalls.base64_to_raw(checkpoint_before_recovery.control_tape_f64_chunks[0]) == tape.to_byte_array())
	_check("checkpoint pins the prepared solver backend receipt",
		session._backend_identities_equal(
			checkpoint_before_recovery.get("solver_identity", {}).get("backend_identity", {}),
			VehicleDynamics.backend_identity()))
	_check("manual recovery succeeds and invalidates the run", session.manual_recovery()
		and session.paused and not session.run_valid)
	var checkpoint_after_recovery: Dictionary = session.checkpoint()
	_check("recovery is represented by an event and replay action",
		not session.event_tape_snapshot().is_empty() and session.recovery_actions_snapshot().size() == 1)
	var unknown_event_checkpoint: Dictionary = checkpoint_after_recovery.duplicate(true)
	unknown_event_checkpoint.event_tape.append({"type": "unknown_event", "tick": session.tick,
		"time_s": session.time_s()})
	unknown_event_checkpoint.event_tape_sha256 = session._hash_variant(unknown_event_checkpoint.event_tape)
	unknown_event_checkpoint.checkpoint_sha256 = session._checkpoint_hash(unknown_event_checkpoint)
	var state_before_unknown_event: PackedFloat64Array = session.state_snapshot()
	_check("self-hashed unknown checkpoint events are rejected transactionally",
		not session.can_restore_checkpoint(unknown_event_checkpoint)
		and not session.restore_checkpoint(unknown_event_checkpoint)
		and _arrays_equal(session.state_snapshot(), state_before_unknown_event))
	var reordered_event_checkpoint: Dictionary = checkpoint_after_recovery.duplicate(true)
	reordered_event_checkpoint.event_tape.append({"type": "jump", "tick": session.tick - 1,
		"time_s": float(session.tick - 1) * Session.DT, "speed_m_per_s": 1.0})
	reordered_event_checkpoint.event_tape_sha256 = session._hash_variant(reordered_event_checkpoint.event_tape)
	reordered_event_checkpoint.checkpoint_sha256 = session._checkpoint_hash(reordered_event_checkpoint)
	_check("self-hashed nonmonotonic checkpoint event history is rejected",
		not session.can_restore_checkpoint(reordered_event_checkpoint))
	var mistimed_event_checkpoint: Dictionary = checkpoint_after_recovery.duplicate(true)
	var mistimed_events: Array = mistimed_event_checkpoint.event_tape.duplicate(true)
	if not mistimed_events.is_empty():
		mistimed_events[0].time_s = float(mistimed_events[0].time_s) + Session.DT
	mistimed_event_checkpoint.event_tape = mistimed_events
	mistimed_event_checkpoint.event_tape_sha256 = session._hash_variant(mistimed_events)
	mistimed_event_checkpoint.checkpoint_sha256 = session._checkpoint_hash(mistimed_event_checkpoint)
	_check("self-hashed event time inconsistent with its tick is rejected",
		 not mistimed_events.is_empty() and not session.can_restore_checkpoint(mistimed_event_checkpoint))
	var recovered_state: PackedFloat64Array = session.state_snapshot()
	var falsely_valid_checkpoint: Dictionary = checkpoint_after_recovery.duplicate(true)
	falsely_valid_checkpoint.run_valid = true
	falsely_valid_checkpoint.checkpoint_sha256 = session._checkpoint_hash(falsely_valid_checkpoint)
	_check("self-hashed checkpoint cannot label a manual-recovery run valid",
		not session.can_restore_checkpoint(falsely_valid_checkpoint))
	var missing_recovery_event: Dictionary = checkpoint_after_recovery.duplicate(true)
	missing_recovery_event.event_tape = []
	missing_recovery_event.event_tape_sha256 = session._hash_variant([])
	missing_recovery_event.checkpoint_sha256 = session._checkpoint_hash(missing_recovery_event)
	_check("checkpoint recovery actions must have matching history events",
		not session.can_restore_checkpoint(missing_recovery_event))
	var malformed_recovery_event: Dictionary = checkpoint_after_recovery.duplicate(true)
	malformed_recovery_event.event_tape = [42]
	malformed_recovery_event.event_tape_sha256 = session._hash_variant(malformed_recovery_event.event_tape)
	malformed_recovery_event.checkpoint_sha256 = session._checkpoint_hash(malformed_recovery_event)
	_check("malformed recovery history entries remain rejected",
		not session.can_restore_checkpoint(malformed_recovery_event))
	_check("same-tick duplicate manual recoveries succeed", session.manual_recovery()
		and session.recovery_actions_snapshot().size() == 2)
	var duplicate_recovery_checkpoint: Dictionary = session.checkpoint()
	var duplicate_recovery_event_count := 0
	for event: Variant in duplicate_recovery_checkpoint.get("event_tape", []):
		if typeof(event) == TYPE_DICTIONARY and event.get("type") == "manual_recovery":
			duplicate_recovery_event_count += 1
	_check("duplicate same-tick recovery actions match duplicate events",
		duplicate_recovery_event_count == 2 and session.can_restore_checkpoint(duplicate_recovery_checkpoint))
	var missing_duplicate_event: Dictionary = duplicate_recovery_checkpoint.duplicate(true)
	var shortened_events: Array = missing_duplicate_event.event_tape.duplicate(true)
	for event_index in range(shortened_events.size() - 1, -1, -1):
		var event: Variant = shortened_events[event_index]
		if typeof(event) == TYPE_DICTIONARY and event.get("type") == "manual_recovery":
			shortened_events.remove_at(event_index)
			break
	missing_duplicate_event.event_tape = shortened_events
	missing_duplicate_event.event_tape_sha256 = session._hash_variant(shortened_events)
	missing_duplicate_event.checkpoint_sha256 = session._checkpoint_hash(missing_duplicate_event)
	_check("duplicate recovery count mismatch is rejected after rehash",
		duplicate_recovery_event_count == 2 and not session.can_restore_checkpoint(missing_duplicate_event))
	_check("strict checkpoint restore succeeds", session.restore_checkpoint(checkpoint_before_recovery))
	var checkpoint_state_bytes: PackedFloat64Array = session._decode_float64_blob(
		checkpoint_before_recovery.state_f64_base64, 31)
	_check("restored checkpoint is paused and byte-for-byte same state",
		session.paused and session.tick == 240 and _arrays_equal(session.state_snapshot(), checkpoint_state_bytes))
	var json_checkpoint: Variant = JSON.parse_string(JSON.stringify(checkpoint_before_recovery, "", true, true))
	_check("JSON checkpoint roundtrip preserves authoritative float64 byte hashes",
		typeof(json_checkpoint) == TYPE_DICTIONARY and session.can_restore_checkpoint(json_checkpoint))
	_check("JSON-loaded checkpoint restores while paused", session.restore_checkpoint(json_checkpoint)
		and session.paused and _arrays_equal(session.state_snapshot(), checkpoint_state_bytes))
	_check("JSON restore uses authoritative control bytes instead of rounded display values",
		_arrays_equal(session.control_tape_snapshot(), tape))
	var bad_state_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	bad_state_checkpoint.state_f64_base64 = "A" + str(bad_state_checkpoint.state_f64_base64).substr(1)
	_check("state-byte corruption is rejected atomically", not session.restore_checkpoint(bad_state_checkpoint)
		and session.tick == 240 and _arrays_equal(session.state_snapshot(), checkpoint_state_bytes))
	var foreign_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var foreign_identity: Dictionary = foreign_checkpoint.model_identity
	foreign_identity.id = "different-vehicle"
	foreign_checkpoint.model_identity = foreign_identity
	_check("foreign model identity is rejected", not session.restore_checkpoint(foreign_checkpoint))
	_check("failed restore leaves current state unchanged", _arrays_equal(session.state_snapshot(), checkpoint_state_bytes))
	var foreign_solver_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var foreign_solver: Dictionary = foreign_solver_checkpoint.solver_identity
	foreign_solver.solver_version = "different-equations"
	foreign_solver_checkpoint.solver_identity = foreign_solver
	foreign_solver_checkpoint.checkpoint_sha256 = session._checkpoint_hash(foreign_solver_checkpoint)
	_check("checkpoint from a different dynamics solver is rejected",
		not session.restore_checkpoint(foreign_solver_checkpoint))
	var integration_identity_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var integration_solver: Dictionary = integration_identity_checkpoint.solver_identity.duplicate(true)
	var recorded_integration: Dictionary = integration_solver.get("integration_artifact", {}).duplicate(true)
	var integration_sha: String = str(recorded_integration.get("sha256", ""))
	_check("checkpoint binds its GDScript dynamics integration artifact",
		integration_sha.length() == 64
		and str(recorded_integration.get("kind", "")) in ["gdscript_source", "gdscript_remapped_bytecode"])
	var changed_sha := ("0" if integration_sha.substr(0, 1) != "0" else "1") + integration_sha.substr(1)
	recorded_integration["sha256"] = changed_sha
	integration_solver["integration_artifact"] = recorded_integration
	integration_identity_checkpoint["solver_identity"] = integration_solver
	integration_identity_checkpoint["checkpoint_sha256"] = session._checkpoint_hash(integration_identity_checkpoint)
	_check("checkpoint from changed GDScript integration source is rejected after rehash",
		integration_sha.length() == 64 and not session.can_restore_checkpoint(integration_identity_checkpoint))
	var changed_kind_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var changed_kind_solver: Dictionary = changed_kind_checkpoint.solver_identity.duplicate(true)
	var changed_kind_artifact: Dictionary = changed_kind_solver.get("integration_artifact", {}).duplicate(true)
	changed_kind_artifact["kind"] = "gdscript_remapped_bytecode" \
		if str(changed_kind_artifact.get("kind", "")) == "gdscript_source" else "gdscript_source"
	changed_kind_solver["integration_artifact"] = changed_kind_artifact
	changed_kind_checkpoint["solver_identity"] = changed_kind_solver
	changed_kind_checkpoint["checkpoint_sha256"] = session._checkpoint_hash(changed_kind_checkpoint)
	_check("checkpoint from another source/remapped artifact kind is rejected after rehash",
		integration_sha.length() == 64 and not session.can_restore_checkpoint(changed_kind_checkpoint))
	var foreign_backend_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var foreign_backend_solver: Dictionary = foreign_backend_checkpoint.solver_identity
	var foreign_backend: Dictionary = foreign_backend_solver.backend_identity.duplicate(true)
	foreign_backend.backend = "different-backend"
	foreign_backend.backend_version = "fixture-native-v1"
	foreign_backend.toolchain_sha256 = "f".repeat(64)
	foreign_backend.binary_sha256 = "e".repeat(64)
	foreign_backend_solver.backend_identity = foreign_backend
	foreign_backend_checkpoint.solver_identity = foreign_backend_solver
	foreign_backend_checkpoint.checkpoint_sha256 = session._checkpoint_hash(foreign_backend_checkpoint)
	_check("checkpoint from a different dynamics backend is rejected after integrity verification",
		not session.restore_checkpoint(foreign_backend_checkpoint))
	var legacy_checkpoint: Dictionary = checkpoint_before_recovery.duplicate(true)
	var legacy_solver: Dictionary = legacy_checkpoint.solver_identity.duplicate(true)
	legacy_solver.erase("backend_identity")
	legacy_checkpoint.solver_identity = legacy_solver
	legacy_checkpoint.checkpoint_sha256 = session._checkpoint_hash(legacy_checkpoint)
	var active_backend := str(VehicleDynamics.backend_identity().get("backend", ""))
	var legacy_accepted: bool = session.can_restore_checkpoint(legacy_checkpoint)
	_check("legacy v2 checkpoint is accepted only by its original reference backend",
		(active_backend == VehicleDynamics.BACKEND_GDSCRIPT_REFERENCE and legacy_accepted)
		or (active_backend == VehicleDynamics.BACKEND_NATIVE and not legacy_accepted))
	var controls_for_replay: PackedFloat64Array = tape
	var actions_for_replay: Array = checkpoint_after_recovery.recovery_actions
	_check("packed controls and recovery actions replay transactionally",
		session.replay(controls_for_replay, actions_for_replay))
	_check("replay reproduces recovered state and invalid-run marker",
		session.tick == 240 and not session.run_valid and _arrays_equal(session.state_snapshot(), recovered_state))


func _test_experiment_and_reset(session) -> void:
	var base_checkpoint: Dictionary = session.checkpoint()
	var old_identity: Dictionary = session.identities_snapshot().model
	var old_state: PackedFloat64Array = session.state_snapshot()
	_check("invalid experiment is rejected", not session.set_experiment({"spring_scale": -1.0}))
	_check("invalid experiment is transactional", session.paused and session.tick == 240
		and _arrays_equal(session.state_snapshot(), old_state)
		and session.identities_snapshot().model == old_identity)
	var experiment_ok: bool = session.set_experiment({
		"gravity_scale": 1.0, "grip_scale": 1.0, "spring_scale": 1.05,
		"damper_scale": 1.0, "ballast_kg": 0.0, "ballast_height_m": 0.03,
	})
	_check("spring experiment loads from the immutable base recipe", experiment_ok)
	_check("experiment changes identity and clears old-run history", session.tick == 0
		and session.control_tape_snapshot().is_empty()
		and session.identities_snapshot().model != old_identity)
	_check("old checkpoint cannot cross an experiment identity", not session.restore_checkpoint(base_checkpoint))
	_check("reset to named course spawn starts paused with clean history", session.reset("start")
		and session.paused and session.tick == 0 and session.state_snapshot().size() == 31)
	var experiment_spawn_state: PackedFloat64Array = session.state_snapshot()
	_check("experiment recovery preserves the adjusted static spawn pose",
		session.manual_recovery() and _arrays_equal(session.state_snapshot(), experiment_spawn_state))
	_check("unknown spawn reset is rejected without mutating state", not session.reset("missing-spawn")
		and session.tick == 0 and session.paused)


func _test_recording_export(session) -> void:
	_check("recording starts", session.start_recording())
	var before_reset: PackedFloat64Array = session.state_snapshot()
	_check("reset cannot discard an active unexported recording", not session.reset()
		and session.recording and _arrays_equal(session.state_snapshot(), before_reset))
	var sampler = InputSampler.new()
	var neutral: Dictionary = sampler.sample({}, {})
	session.tick_once(neutral)
	_check("recording can explicitly resume after neutral arming", session.resume())
	var forward: Dictionary = sampler.sample({"accelerate": true}, {})
	var published := []
	session.tick_advanced.connect(func(_tick, _time, state, telemetry):
		published.append(state[0])
		state[0] = NAN
		telemetry.damage.drive_scale = -1.0, CONNECT_ONE_SHOT)
	_check("recording tick advances", session.tick_once(forward) and session.tick == 1)
	_check("published pose and damage cannot mutate the session or its recording", published.size() == 1
		and session.state_snapshot()[0] == published[0] and session.telemetry_snapshot().damage.drive_scale >= 0.0
		and session._record_samples[session._record_sample_width + 5] == published[0])
	_check("recovery during recording stays explicit and marks the run invalid",
		session.manual_recovery() and session.recording and session.paused and not session.run_valid
		and not session.event_tape_snapshot().is_empty())
	_check("recording stops", session.stop_recording() and not session.recording)
	var unique_name := "rcv_session_test_%d" % Time.get_ticks_usec()
	_test_recording_write_failure(session, unique_name)
	var exported: Dictionary = session.export_recording(unique_name)
	_check("same-name retry writes the versioned CSV and JSON metadata", exported.get("ok", false))
	_check("versioned CSV and JSON metadata export successfully", exported.get("ok", false)
		and FileAccess.file_exists(str(exported.get("csv_path", "")))
		and FileAccess.file_exists(str(exported.get("metadata_path", ""))))
	if exported.get("ok", false):
		var csv := FileAccess.open(str(exported.csv_path), FileAccess.READ)
		var csv_text := csv.get_as_text()
		csv.close()
		var json := FileAccess.open(str(exported.metadata_path), FileAccess.READ)
		var metadata: Dictionary = JSON.parse_string(json.get_as_text())
		json.close()
		_check("CSV declares recording version and state schema", csv_text.begins_with("# openrc-ground-vehicle-recording v4\n")
			and metadata.get("format") == "openrc-ground-vehicle-recording v4"
			and metadata.get("version") == 4 and metadata.get("fixed_hz") == 240
			and metadata.get("state_layout", []).size() == 31
			and metadata.get("sample_width", 0) > 100
			and metadata.sample_layout.telemetry_fields.has("environment.power_w")
			and metadata.sample_layout.telemetry_fields.has("environment.wheel_mud[4]"))
		_check("recording metadata includes strict identities and integrity hashes",
			metadata.get("model_identity", {}).has("sha256") and metadata.get("course_identity", {}).has("sha256")
			and metadata.get("solver_identity", {}).get("solver_version") == VehicleDynamics.SOLVER_VERSION
			and metadata.get("solver_identity", {}).get("substeps_per_tick") == VehicleDynamics.SUBSTEPS_PER_TICK
			and session._backend_identities_equal(
				metadata.get("solver_identity", {}).get("backend_identity", {}), VehicleDynamics.backend_identity())
			and str(metadata.get("control_tape_sha256", "")).length() == 64
			and str(metadata.get("recorded_samples_sha256", "")).length() == 64
			and metadata.get("run_valid") == false
			and metadata.get("events", []).any(func(event: Dictionary) -> bool:
				return str(event.get("type", "")) == "manual_recovery"))
		_check("recording storage is packed and preserves dynamic telemetry channels",
			typeof(session._record_samples) == TYPE_PACKED_FLOAT64_ARRAY
			and session._record_samples.size() == metadata.sample_count * session._record_sample_width
			and csv_text.contains("wheel_longitudinal_force_n"))
		var collision: Dictionary = session.export_recording(unique_name)
		_check("export refuses overwrite of existing pair", not collision.get("ok", false))
		var csv_abs := ProjectSettings.globalize_path(str(exported.csv_path))
		var json_abs := ProjectSettings.globalize_path(str(exported.metadata_path))
		DirAccess.remove_absolute(csv_abs)
		DirAccess.remove_absolute(json_abs)
	_check("export rejects traversal-like names", not session.export_recording("../bad").get("ok", false))
	# The same files from a worker, while the car keeps driving and nothing can replace the recording.
	_check("background fixture records", session.start_recording() and session.tick_once(_neutral()) and session.stop_recording())
	var samples: PackedFloat64Array = session._record_samples.duplicate()
	var background_name := unique_name + "-background"
	_check("a background export starts and stays unexported until collected",
		session.begin_recording_export(background_name).ok and session.has_unexported_recording())
	_check("a recording being saved cannot be replaced or saved twice", not session.start_recording()
		and not session.export_recording(background_name + "-twin").ok)
	_check("driving continues during the export", session.tick_once(_neutral()) and session._record_samples == samples)
	var saved: Dictionary = session.finish_recording_export()
	_check("the collected export is complete", saved.ok and saved.samples == samples.size() / session._record_sample_width
		and not session.has_unexported_recording() and session.finish_recording_export().is_empty())
	if saved.ok:
		for path: String in [saved.csv_path, saved.metadata_path]:
			_check("background export wrote " + path.get_extension(), FileAccess.file_exists(path))
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	if exported.get("ok", false):
		_test_fresh_name_retry(session, unique_name + "_next")
	_test_recording_limit(session)


func _test_recording_write_failure(session: ExportFaultSession, name: String) -> void:
	var directory := ProjectSettings.globalize_path("user://rcv")
	var base := directory.path_join(name)
	var stage := directory.path_join("." + name + ".recording")
	var samples := session._record_samples.to_byte_array()
	var generation := session._recording_generation
	session.fail_after_metadata_write = true
	var failed := session.export_recording(name)
	_check("metadata failure occurs after the temporary JSON was created", not failed.ok
		and failed.error.contains("injected metadata write failure") and not session.partial_metadata_path.is_empty())
	_check("metadata failure clears both temporary files and leaves no output pair",
		not DirAccess.dir_exists_absolute(stage) and not FileAccess.file_exists(base + ".csv")
		and not FileAccess.file_exists(base + ".json"))
	_check("metadata failure retains the samples and generation in memory", session.has_unexported_recording()
		and session._recording_generation == generation and session._record_samples.to_byte_array() == samples)

	var failed_cleanup_name := name + "_cleanup"
	var blocked_stage := directory.path_join("." + failed_cleanup_name + ".recording")
	session.refuse_metadata_cleanup = true
	var failed_cleanup := session.export_recording(failed_cleanup_name)
	_check("cleanup failure is reported alongside the original metadata failure", not failed_cleanup.ok
		and failed_cleanup.error.contains("injected metadata write failure")
		and failed_cleanup.error.contains("recording cleanup failed")
		and FileAccess.file_exists(session.partial_metadata_path))
	session.refuse_metadata_cleanup = false
	DirAccess.remove_absolute(session.partial_metadata_path)
	DirAccess.remove_absolute(blocked_stage)
	session.fail_after_metadata_write = false

	var existing_directory := base + ".json.tmp"
	var made_directory := DirAccess.make_dir_absolute(existing_directory)
	_check("fixture reserves a preexisting output directory", made_directory == OK)
	if made_directory == OK:
		var blocked := session.export_recording(name)
		_check("an existing user's directory remains untouched after refusal", not blocked.ok
			and DirAccess.dir_exists_absolute(existing_directory))
		DirAccess.remove_absolute(existing_directory)
	var held_stage := DirAccess.make_dir_absolute(stage)
	_check("fixture reserves a competing export stage", held_stage == OK)
	if held_stage == OK:
		var competing := session.export_recording(name)
		_check("this exporter cannot adopt another attempt's staging directory", not competing.ok
			and DirAccess.dir_exists_absolute(stage))
		DirAccess.remove_absolute(stage)
	if OS.get_name() in ["Linux", "macOS"]:
		var parent := DirAccess.open(directory)
		var link := base + ".json"
		var link_error := parent.create_link(base + ".missing", link)
		_check("fixture creates a dangling metadata link", link_error == OK)
		if link_error == OK:
			var blocked := session.export_recording(name)
			_check("export preserves a dangling link at an output path",
				not blocked.ok and parent.is_link(link.get_file()))
			DirAccess.remove_absolute(link)
	_check("the original recording is still pending before the same-name retry", session.has_unexported_recording())


func _test_fresh_name_retry(session: ExportFaultSession, name: String) -> void:
	var captured := session.start_recording() and session.stop_recording()
	_check("fresh-name retry has a separate stopped recording", captured)
	if not captured:
		return
	session.fail_after_metadata_write = true
	var failed := session.export_recording(name)
	session.fail_after_metadata_write = false
	_check("the second failed attempt leaves its recording pending", not failed.ok and session.has_unexported_recording())
	session.refuse_stage_cleanup = true
	var fresh_name := name + "_fresh"
	var fresh := session.export_recording(fresh_name)
	session.refuse_stage_cleanup = false
	_check("a fresh name exports the retained recording and reports any cleanup warning",
		fresh.ok and fresh.get("cleanup_warning", "").contains("recording cleanup failed")
		and not session.has_unexported_recording())
	if fresh.ok:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(fresh.csv_path)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(fresh.metadata_path)))
		var directory := ProjectSettings.globalize_path("user://rcv")
		DirAccess.remove_absolute(directory.path_join("." + fresh_name + ".recording"))


func _test_recording_limit(session) -> void:
	var limit_notifications: Array = []
	var on_limit := func(sample_count: int, elapsed_seconds: float) -> void:
		limit_notifications.append([sample_count, elapsed_seconds])
	session.recording_limit_reached.connect(on_limit)
	_check("a saved recording allows a new bounded recording", session.start_recording())
	_check("recording buffer stores packed float64 rows", typeof(session._record_samples) == TYPE_PACKED_FLOAT64_ARRAY
		and session._recording_sample_count() == 1)
	session._recording_ticks = Session.MAX_RECORDING_DURATION_TICKS - 1
	_check("paused neutral input arms the duration-boundary resume", session.tick_once(_neutral()))
	_check("duration-boundary recording resumes explicitly", session.resume())
	var neutral_tick := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
	_check("duration cap stops without dropping the final accepted sample",
		session.tick_once(neutral_tick) and not session.recording and session._recording_sample_count() == 2)
	_check("duration cap notifies the scene with exportable sample count and duration",
		limit_notifications.size() == 1 and limit_notifications[0][0] == 2
		and limit_notifications[0][1] == 600.0 and session._recording_limit_hit)
	session.recording_limit_reached.disconnect(on_limit)
	var capped_name := "rcv_limit_test_%d" % Time.get_ticks_usec()
	var capped_export: Dictionary = session.export_recording(capped_name)
	_check("duration-capped samples remain exportable", capped_export.get("ok", false))
	if capped_export.get("ok", false):
		var metadata_file := FileAccess.open(str(capped_export.metadata_path), FileAccess.READ)
		var metadata: Dictionary = JSON.parse_string(metadata_file.get_as_text())
		metadata_file.close()
		_check("limit metadata retains the solver and capped duration", metadata.get("recording_limit_hit", false)
			and metadata.get("recorded_tick_count") == Session.MAX_RECORDING_DURATION_TICKS
			and metadata.get("solver_identity", {}).get("solver_version") == VehicleDynamics.SOLVER_VERSION)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(capped_export.csv_path)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(capped_export.metadata_path)))
	_test_recording_interruption(session)


func _test_recording_interruption(session) -> void:
	var notifications: Array = []
	var on_interrupted := func(reason: String, sample_count: int) -> void:
		notifications.append([reason, sample_count])
	session.recording_interrupted.connect(on_interrupted)
	_check("interruption test starts a fresh recording", session.start_recording())
	var retained_sample_count: int = session._recording_sample_count()
	var retained_sample_bytes: PackedFloat64Array = session._record_samples.duplicate()
	session._interrupt_recording("test schema interruption")
	_check("interruption emits its reason and preserved sample count exactly once",
		notifications.size() == 1 and notifications[0][0] == "test schema interruption"
		and notifications[0][1] == retained_sample_count and not session.recording)
	_check("interrupted recording remains pending in memory and blocks discard paths",
		session._has_unexported_recording() and session._record_samples == retained_sample_bytes
		and not session.start_recording() and not session.reset())
	var interrupted_name := "rcv_interrupted_test_%d" % Time.get_ticks_usec()
	var interrupted_export: Dictionary = session.export_recording(interrupted_name)
	_check("interrupted partial recording remains exportable", interrupted_export.get("ok", false))
	if interrupted_export.get("ok", false):
		var metadata_file := FileAccess.open(str(interrupted_export.metadata_path), FileAccess.READ)
		var metadata: Dictionary = JSON.parse_string(metadata_file.get_as_text())
		metadata_file.close()
		var has_interruption := false
		for event: Variant in metadata.get("events", []):
			if typeof(event) == TYPE_DICTIONARY \
					and str(event.get("type", "")) == "recording_interrupted" \
					and str(event.get("reason", "")) == "test schema interruption":
				has_interruption = true
		_check("interruption metadata identifies the partial recording and reason",
			not metadata.get("run_valid", true) and has_interruption
			and metadata.get("sample_count") == retained_sample_count)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(interrupted_export.csv_path)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(interrupted_export.metadata_path)))
	session.recording_interrupted.disconnect(on_interrupted)


func _test_faulted_recording(session) -> void:
	_check("fault recording fixture resets to a clean session", session.reset())
	_check("recording before a fault starts", session.start_recording())
	_check("recording fault fixture resumes after a fresh neutral sample",
		session.tick_once(_neutral()) and session.resume())
	var before_state: PackedFloat64Array = session.state_snapshot()
	var before_tick: int = session.tick
	var interruptions: Array = []
	var faults: Array = []
	var on_interruption := func(reason: String, sample_count: int) -> void:
		interruptions.append([reason, sample_count])
	var on_fault := func(reason: String) -> void:
		faults.append(reason)
	session.recording_interrupted.connect(on_interruption)
	session.faulted.connect(on_fault)
	var invalid := {"throttle": NAN, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
	_check("nonfinite control faults and interrupts an active recording",
		not session.tick_once(invalid) and session.paused and not session.recording
		and session.tick == before_tick and _arrays_equal(session.state_snapshot(), before_state))
	var interruption_events := 0
	for event in session._recording_events:
		if str(event.get("type", "")) == "recording_interrupted": interruption_events += 1
	_check("fault preserves an exportable prefix and labels it interrupted",
		session._has_unexported_recording() and session._recording_sample_count() == 1
		and not session._recording_run_valid and interruption_events == 1
		and interruptions.size() == 1 and interruptions[0][1] == 1
		and faults.size() == 1 and session.load_error == session.fault_reason)
	var original_fault: String = session.fault_reason
	var second_failure_rejected: bool = not session.tick_once(invalid)
	session._fail_safe("repeated failure")
	_check("repeated fail-safe remains idempotent after another rejected tick",
		second_failure_rejected and session.fault_reason == original_fault
		and session._recording_sample_count() == 1
		and session._recording_events.size() == 1 and interruptions.size() == 1 and faults.size() == 1)
	_check("faulted session cannot start another recording", not session.start_recording())
	var name := "rcv_fault_test_%d" % Time.get_ticks_usec()
	var exported: Dictionary = session.export_recording(name)
	_check("fault-interrupted prefix exports after the failure", exported.get("ok", false))
	if exported.get("ok", false):
		var metadata_file := FileAccess.open(str(exported.metadata_path), FileAccess.READ)
		var metadata: Dictionary = JSON.parse_string(metadata_file.get_as_text())
		metadata_file.close()
		var has_fault := false
		for event: Variant in metadata.get("events", []):
			if typeof(event) == TYPE_DICTIONARY and str(event.get("type", "")) == "recording_interrupted" \
					and str(event.get("reason", "")) == original_fault:
				has_fault = true
		_check("export metadata keeps the valid prefix and fault reason",
			not metadata.get("run_valid", true) and metadata.get("recorded_tick_count") == 0
			and metadata.get("sample_count") == 1 and has_fault)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(exported.csv_path)))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(str(exported.metadata_path)))
	_check("export does not clear the fault or permit a false new recording",
		not session.start_recording() and not session.recording and session.fault_reason == original_fault)
	session.recording_interrupted.disconnect(on_interruption)
	session.faulted.disconnect(on_fault)


func _test_checkpoint_json_serialization() -> void:
	var source = Session.new()
	var prepared: bool = source.prepare_default()
	_check("checkpoint JSON fixture prepares", prepared)
	if not prepared:
		source.free()
		return
	var neutral_armed: bool = source.tick_once(_neutral())
	_check("checkpoint JSON fixture observes neutral armed input", neutral_armed)
	var resumed: bool = neutral_armed and source.resume()
	_check("checkpoint JSON fixture resumes", resumed)
	if not resumed:
		source.free()
		return
	var steering_bytes := PackedByteArray([0x00, 0x20, 0x8f, 0x63, 0xdd, 0xb6, 0x5f, 0xbf])
	var steering := steering_bytes.to_float64_array()[0]
	var sample := {"throttle": 0.0, "steering": steering, "brake": 0.0,
		"reverse": false, "source": "keyboard", "armed": true}
	_check("checkpoint JSON fixture accepts exact steering byte sample", source.tick_once(sample))
	var expected_tape := PackedFloat64Array([0.0, steering, 0.0, 0.0])
	_check("checkpoint JSON fixture preserves authoritative steering bytes",
		_arrays_equal(source.control_tape_snapshot(), expected_tape))
	source._event_tape.append({"type": "jump", "tick": source.tick,
		"time_s": source.time_s(), "speed_m_per_s": absf(steering)})
	var checkpoint: Dictionary = source.checkpoint()
	_check("checkpoint JSON fixture includes a valid nonempty event tape",
		not checkpoint.is_empty() and not checkpoint.get("event_tape", []).is_empty()
		and source._events_are_valid(checkpoint.get("event_tape", []), source.tick)
		and source._hash_variant(checkpoint.get("event_tape", [])) == checkpoint.get("event_tape_sha256", ""))
	if checkpoint.is_empty():
		source.free()
		return
	var fork = Session.new()
	var fork_prepared: bool = fork.prepare_default()
	_check("checkpoint JSON restore target prepares", fork_prepared)
	if not fork_prepared:
		fork.free()
		source.free()
		return
	_check("exact steering checkpoint restores in memory",
		fork.can_restore_checkpoint(checkpoint) and fork.restore_checkpoint(checkpoint)
		and _arrays_equal(fork.control_tape_snapshot(), expected_tape))
	var candidate: Variant = checkpoint
	var roundtrip_ok := true
	var json_path := "user://rcv_checkpoint_json_%d.json" % Time.get_ticks_usec()
	for round_index in range(1, 3):
		var output := FileAccess.open(json_path, FileAccess.WRITE)
		if output == null:
			_check("checkpoint JSON roundtrip %d opens output" % round_index, false)
			roundtrip_ok = false
			break
		output.store_string(JSON.stringify(candidate, "", true, true))
		output.close()
		var input := FileAccess.open(json_path, FileAccess.READ)
		if input == null:
			_check("checkpoint JSON roundtrip %d opens input" % round_index, false)
			roundtrip_ok = false
			break
		var parsed: Variant = JSON.parse_string(input.get_as_text())
		input.close()
		_check("checkpoint JSON roundtrip %d parses a dictionary" % round_index,
			typeof(parsed) == TYPE_DICTIONARY)
		if typeof(parsed) != TYPE_DICTIONARY:
			roundtrip_ok = false
			break
		_check("checkpoint JSON roundtrip %d preserves both hashes" % round_index,
			fork._checkpoint_hash(parsed) == str(parsed.get("checkpoint_sha256", ""))
			and fork._hash_variant(parsed.get("event_tape", [])) == str(parsed.get("event_tape_sha256", "")))
		var restored: bool = fork.can_restore_checkpoint(parsed) and fork.restore_checkpoint(parsed)
		_check("checkpoint JSON roundtrip %d remains restorable with exact control bytes" % round_index,
			restored and _arrays_equal(fork.control_tape_snapshot(), expected_tape))
		roundtrip_ok = roundtrip_ok and restored
		candidate = parsed
	DirAccess.remove_absolute(ProjectSettings.globalize_path(json_path))
	_check("two checkpoint JSON disk roundtrips preserve byte-exact steering", roundtrip_ok)

	var large_mirror_edit: Dictionary = checkpoint.duplicate(true)
	large_mirror_edit.format = Session.LEGACY_FORMAT
	large_mirror_edit.control_tape = Array(expected_tape)
	large_mirror_edit.control_tape_f64_base64 = large_mirror_edit.control_tape_f64_chunks[0]
	large_mirror_edit.erase("control_tape_f64_chunks")
	large_mirror_edit.checkpoint_sha256 = fork._checkpoint_hash(large_mirror_edit)
	_check("legacy v3 mirrored checkpoint restores exact authority", fork.restore_checkpoint(large_mirror_edit)
		and _arrays_equal(fork.control_tape_snapshot(), expected_tape))
	large_mirror_edit.control_tape[1] = float(large_mirror_edit.control_tape[1]) + 0.01
	large_mirror_edit.checkpoint_sha256 = fork._checkpoint_hash(large_mirror_edit)
	_check("large control mirror edit is rejected even with outer checkpoint hash recomputed",
		not fork.can_restore_checkpoint(large_mirror_edit))
	var changed_authority: Dictionary = checkpoint.duplicate(true)
	var state_bytes := Marshalls.base64_to_raw(str(changed_authority.state_f64_base64))
	state_bytes[0] = int(state_bytes[0]) ^ 1
	changed_authority.state_f64_base64 = Marshalls.raw_to_base64(state_bytes)
	changed_authority.checkpoint_sha256 = fork._checkpoint_hash(changed_authority)
	_check("changed authoritative state bytes fail their unchanged inner checksum",
		not fork.can_restore_checkpoint(changed_authority))
	var malformed_damage_mirror: Dictionary = checkpoint.duplicate(true)
	malformed_damage_mirror.damage_state = ["invalid"]
	malformed_damage_mirror.checkpoint_sha256 = fork._checkpoint_hash(malformed_damage_mirror)
	_check("malformed damage mirror is rejected after outer hash recomputation",
		not fork.can_restore_checkpoint(malformed_damage_mirror))
	var nonfinite_state_mirror: Dictionary = checkpoint.duplicate(true)
	nonfinite_state_mirror.state[0] = NAN
	_check("nonfinite state mirror is rejected before hash verification",
		not fork.can_restore_checkpoint(nonfinite_state_mirror))
	var malformed_controls_mirror: Dictionary = checkpoint.duplicate(true)
	malformed_controls_mirror.last_controls.steering = "invalid"
	malformed_controls_mirror.checkpoint_sha256 = fork._checkpoint_hash(malformed_controls_mirror)
	_check("malformed last-controls mirror is rejected after outer hash recomputation",
		not fork.can_restore_checkpoint(malformed_controls_mirror))
	fork.free()
	source.free()


## A synthetic hour isolates checkpoint storage/validation from driving cost.
func _test_long_checkpoint_tape() -> void:
	var source := Session.new()
	if not source.prepare_default():
		_check("one-hour checkpoint fixture prepares", false)
		source.free()
		return
	var ticks := 3600 * Session.FIXED_HZ
	source.sim.tick = ticks
	source._control_tape.resize(4 * ticks)
	var marked := 4 * Session.CHECKPOINT_CHUNK_TICKS
	source._control_tape[marked] = 0.75
	var started := Time.get_ticks_usec()
	var snapshot := source.checkpoint_snapshot()
	var capture_usec := Time.get_ticks_usec() - started
	source._control_tape[marked] = 0.5
	var candidate := Session.encode_checkpoint_snapshot(snapshot)
	snapshot.clear()
	var encoded_usec := Time.get_ticks_usec()
	var restored := source.restore_checkpoint(candidate)
	print("RCV synthetic hour: snapshot %d us, restore %d us, engine peak %d bytes" %
		[capture_usec, Time.get_ticks_usec() - encoded_usec, OS.get_static_memory_peak_usage()])
	_check("one-hour packed snapshot restores its detached tape at the captured tick",
		restored and source.tick == ticks and source._control_tape.size() == 4 * ticks and source._control_tape[marked] == 0.75)
	var damaged := candidate.duplicate(true)
	damaged.control_tape_f64_chunks[1] = damaged.control_tape_f64_chunks[0]
	_check("replacing one interior chunk is rejected without changing the accepted state",
		not source.restore_checkpoint(damaged) and source._control_tape[marked] == 0.75 and source.tick == ticks)
	source.free()


func _test_native_backend_switch_guards() -> void:
	if str(VehicleDynamics.backend_identity().get("backend", "")) != VehicleDynamics.BACKEND_NATIVE:
		print("SKIP native Session backend-switch guard: pinned native backend is not staged")
		return
	var checks_before := checks
	var failures_before := failures
	var session = Session.new()
	var prepared: bool = session.prepare_default()
	var armed: bool = prepared and session.tick_once(_neutral())
	var resumed: bool = armed and session.resume()
	var advanced: bool = resumed and session.tick_once(_neutral())
	_check("native backend guard fixture prepares and records one valid tick",
		advanced and session.tick == 1)
	if not advanced:
		session.free()
		return
	var checkpoint: Dictionary = session.checkpoint()
	var reference_selected := VehicleDynamics.set_backend_override_for_tests(VehicleDynamics.BACKEND_GDSCRIPT_REFERENCE)
	_check("process-local test override selects the GDScript reference", reference_selected
		and str(VehicleDynamics.backend_identity().get("backend", "")) == VehicleDynamics.BACKEND_GDSCRIPT_REFERENCE)
	_check("prepared native Session rejects its checkpoint under the reference backend",
		not session.can_restore_checkpoint(checkpoint))
	var replay_accepted: bool = session.replay(PackedFloat64Array())
	_check("prepared native Session refuses replay after a backend flip",
		not replay_accepted and session.load_error == "replay requires a prepared session with recording stopped")
	var tick_accepted: bool = session.tick_once(_neutral())
	_check("prepared native Session fail-safes a tick after a backend flip",
		not tick_accepted and session.paused
		and session.fault_reason.contains("vehicle dynamics backend changed"))
	var native_restored := VehicleDynamics.set_backend_override_for_tests("")
	_check("automatic native backend selection is restored after guard checks",
		native_restored and str(VehicleDynamics.backend_identity().get("backend", "")) == VehicleDynamics.BACKEND_NATIVE)
	session.free()
	if failures == failures_before and checks == checks_before + 6:
		print("RCV_NATIVE_SESSION_GUARDS verdict=pass")


func _arrays_equal(left: PackedFloat64Array, right: PackedFloat64Array) -> bool:
	if left.size() != right.size():
		return false
	for index in range(left.size()):
		if left[index] != right[index]:
			return false
	return true

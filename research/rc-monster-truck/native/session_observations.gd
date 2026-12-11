## Cross-build observation fingerprints for real, recorded, headless ground-vehicle sessions.
## Run with the selected app project and -- --output=<fresh-absolute-json-path>.
extends SceneTree

const Session := preload("res://sim/ground_vehicle/session.gd")
const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const TICKS := 480
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--output="):
		_fail("exactly one --output=<fresh-absolute-json-path> is required")
		return
	var output: String = args[0].trim_prefix("--output=")
	if not _fresh_output(output):
		_fail("output must be a fresh absolute .json path in an existing directory")
		return
	var backend: Dictionary = Vehicle.backend_identity()
	if str(backend.get("backend", "")) != Vehicle.BACKEND_NATIVE:
		_fail("verified native body backend is required: " + str(backend))
		return
	var field: Dictionary = FieldLoader.load_from()
	var lake: Dictionary = LakeLoader.load_from()
	if not field.get("ok", false) or not lake.get("ok", false):
		_fail("field or lake failed to load: %s; %s" % [str(field.get("errors", [])), str(lake.get("errors", []))])
		return
	var cases: Array = []
	for vehicle_id in ["mt8-bisonte", "monster-car-2"]:
		for spawn in ["track_technical", "track_rollers", "lake_shore"]:
			var session = Session.new()
			var result := _case(session, field, lake.lake, vehicle_id, spawn)
			session.free()
			if not result.get("ok", false):
				_fail("%s/%s: %s" % [vehicle_id, spawn, str(result.get("error", "unknown failure"))])
				return
			cases.append(result)
	var report := {"format": "openrc-ground-session-observations-v1", "complete": true,
		"engine": Engine.get_version_info().string, "body_backend_identity": backend,
		"frequency_hz": Session.FIXED_HZ, "ticks_per_case": TICKS,
		"fingerprints": "SHA-256 of 481 snapshots, each framed by an 8-byte little-endian length; state and damage are raw float64 bytes, telemetry and event tape are recursively key-sorted var_to_bytes. Control tape and recording buffer use raw float64 bytes.",
		"controls": "drive and small steering, brake, coast, then electric reverse or nitro coast; no reverse gear in nitro",
		"cases": cases}
	if not _fresh_output(output):
		_fail("output appeared while running")
		return
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		_fail("cannot open output: " + error_string(FileAccess.get_open_error()))
		return
	var payload := JSON.stringify(report, "", true, true) + "\n"
	file.store_string(payload)
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK or FileAccess.get_file_as_string(output) != payload:
		DirAccess.remove_absolute(output)
		_fail("output write or verification failed")
		return
	print("OPENRC_SESSION_OBSERVATIONS_OK cases=%d output=%s" % [cases.size(), output])
	quit(0)


func _fresh_output(path: String) -> bool:
	if not path.is_absolute_path() or path.begins_with("res://") or path.begins_with("user://") \
			or path.get_extension().to_lower() != "json": return false
	var parent := DirAccess.open(path.get_base_dir())
	return parent != null and not parent.is_link(path.get_file()) \
		and not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)


func _case(session, field: Dictionary, lake: Dictionary, vehicle_id: String, spawn: String) -> Dictionary:
	if not session.prepare_airfield(field, {}, lake, vehicle_id) or not session.reset(spawn):
		return {"error": "preparation failed: " + str(session.load_error)}
	if Session.FIXED_HZ != 240 or session.fixed_dt() != 1.0 / 240.0 \
			or not session.prepared or session.spawn_id != spawn or session.tick != 0 or not session.run_valid \
			or str(session._prepared_body_backend_identity.get("backend", "")) != Vehicle.BACKEND_NATIVE \
			or str(session._prepared_backend_identity.get("backend", "")) != Vehicle.BACKEND_NATIVE:
		return {"error": "invalid initial session or native backend identity"}
	var interrupts: Array = []
	session.recording_interrupted.connect(func(reason: String, count: int) -> void: interrupts.append([reason, count]))
	if not session.start_recording() or session._recording_sample_count() != 1 \
			or not session.tick_once(NEUTRAL) or session.tick != 0 or not session.resume():
		return {"error": "recording start or neutral arming failed: " + str(session.fault_reason)}
	var initial := _counts(session)
	var streams := {}
	for key in ["state", "telemetry", "damage", "events"]:
		var digest := HashingContext.new()
		if digest.start(HashingContext.HASH_SHA256) != OK: return {"error": "hash initialization failed"}
		streams[key] = digest
	if not _observe(session, streams): return {"error": "initial fingerprint failed"}
	var expected := PackedFloat64Array()
	for i in TICKS:
		var controls := _controls(i, vehicle_id)
		expected.append_array(PackedFloat64Array([controls.throttle, controls.steering, controls.brake, 1.0 if controls.reverse else 0.0]))
		if not session.tick_once(controls) or session.tick != i + 1 or not session.recording \
				or not session.run_valid or not session.fault_reason.is_empty():
			return {"error": "tick %d failed or recording interrupted: %s %s" % [i + 1, str(session.fault_reason), str(interrupts)]}
		if not _observe(session, streams): return {"error": "fingerprint update failed"}
	if session.control_tape_snapshot().to_byte_array() != expected.to_byte_array() \
			or session._recording_sample_count() != TICKS + 1 or session._recording_ticks != TICKS:
		return {"error": "accepted controls or recording sample counts differ"}
	var final := _counts(session)
	if not session.stop_recording() or session.recording or not interrupts.is_empty() \
			or not session._recording_run_valid or session._recording_limit_hit \
			or session._recording_sample_count() != TICKS + 1:
		return {"error": "recording did not stop cleanly: " + str(interrupts)}
	var snapshots := _bytes(session)
	var recording_width: int = session._record_sample_width
	var recording_hash := _sha256(session._record_samples.to_byte_array())
	var controls_hash := _sha256(session.control_tape_snapshot().to_byte_array())
	var checkpoint: Dictionary = session.checkpoint()
	if checkpoint.is_empty() or not session.discard_recording(session.recording_generation) \
			or not session.tick_once(NEUTRAL) or session.tick != TICKS + 1:
		return {"error": "checkpoint, discard, or perturbation failed"}
	session.pause("observation checkpoint test")
	if not session.can_restore_checkpoint(checkpoint) or not session.restore_checkpoint(checkpoint) \
			or session.tick != TICKS or not session.run_valid or _bytes(session) != snapshots:
		return {"error": "same-build checkpoint did not restore state and observations"}
	var hashes := {}
	for key in streams:
		hashes[key + "_sha256"] = streams[key].finish().hex_encode()
		if str(hashes[key + "_sha256"]).length() != 64: return {"error": "snapshot hash failed"}
	if recording_hash.length() != 64 or controls_hash.length() != 64:
		return {"error": "final buffer hash failed"}
	return {"ok": true, "vehicle_id": vehicle_id, "spawn_id": spawn,
		"identities": session.identities_snapshot(), "solver_identity": checkpoint.solver_identity,
		"initial": initial, "final": final, "snapshot_sha256": hashes,
		"control_tape_sha256": controls_hash, "recording_samples_sha256": recording_hash,
		"recording_sample_width": recording_width,
		"checkpoint_restore_same_build": true}


func _counts(session) -> Dictionary:
	return {"tick": session.tick, "state_values": session.state_snapshot().size(),
		"event_count": session.event_tape_snapshot().size(), "control_values": session.control_tape_snapshot().size(),
		"recording_samples": session._recording_sample_count(), "recording": session.recording, "run_valid": session.run_valid}


func _controls(i: int, vehicle_id: String) -> Dictionary:
	var control: Dictionary = NEUTRAL.duplicate()
	if i < 160:
		control.throttle = 0.4
		control.steering = 0.025 if i < 80 else -0.025
	elif i < 240:
		control.throttle = 0.25
		control.steering = 0.015
	elif i < 320:
		control.brake = 0.35
	elif i >= 360 and i < 420 and vehicle_id == "mt8-bisonte":
		control.throttle = 0.2
		control.reverse = true
	return control


func _bytes(session) -> Dictionary:
	return {"state": session.state_snapshot().to_byte_array(), "telemetry": var_to_bytes(_canonical(session.telemetry_snapshot())),
		"damage": session.damage_snapshot().to_byte_array(), "events": var_to_bytes(_canonical(session.event_tape_snapshot())),
		"control": session.control_tape_snapshot().to_byte_array()}


func _observe(session, streams: Dictionary) -> bool:
	var values := _bytes(session)
	for key in streams:
		var bytes: PackedByteArray = values[key]
		var length := PackedByteArray()
		length.resize(8)
		length.encode_u64(0, bytes.size())
		if streams[key].update(length) != OK or streams[key].update(bytes) != OK: return false
	return true


func _canonical(value: Variant) -> Variant:
	if typeof(value) == TYPE_DICTIONARY:
		var result := {}
		var keys: Array = value.keys()
		keys.sort()
		for key in keys: result[key] = _canonical(value[key])
		return result
	if typeof(value) == TYPE_ARRAY:
		var result := []
		for item in value: result.append(_canonical(item))
		return result
	return value


func _sha256(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new()
	if digest.start(HashingContext.HASH_SHA256) != OK or digest.update(bytes) != OK: return ""
	return digest.finish().hex_encode()


func _fail(message: String) -> void:
	push_error("OPENRC_SESSION_OBSERVATIONS: " + message)
	quit(1)

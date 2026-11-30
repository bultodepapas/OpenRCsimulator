## Research-only Windows source-editor component diagnostic. The production session is never subclassed.
extends SceneTree

const Flight = preload("res://sim/flight_session.gd")
const NativeStage = preload("res://sim/native_stage.gd")
const Catalog = preload("res://app_state/aircraft_catalog.gd")
const FieldLoader = preload("res://data/field_loader.gd")
const LakeLoader = preload("res://data/lake_loader.gd")
const Landscapes = preload("res://landscapes/catalog.gd")
const WorldCache = preload("res://scenery/collision_world.gd")
const TrackOption = preload("res://scenery/rc_track_option.gd")
const Weather = preload("res://physics/wind_config.gd")
const Failures = preload("res://failures/config.gd")
const TrimPractice = preload("res://sim/out_of_trim.gd")

const AIRCRAFT := "jensen-das-ugly-stik-60"
const BINARY_SHA := "e5ddb4416bf299990b243bfc607777fe9f60cdae7ced3d2ecca53e2669d04b33"
const TICKS := 8
const SEED_VALUE := 20261129

var _arm := ""
var _block := 0
var _output := ""
var _failure := ""
var _field: Dictionary
var _lake: Dictionary
var _track: Dictionary
var _aircraft_path := ""
var _session: Node
var _reads := 0
var _owner_id := 0
var _row: Dictionary
var _cycles: Array[Dictionary] = []
var _partial: Dictionary = {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _reject(reason: String) -> bool:
	if _failure.is_empty():
		_failure = reason
	return false


func _parse() -> bool:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--arm=") and _arm.is_empty():
			_arm = argument.trim_prefix("--arm=")
		elif argument.begins_with("--block=") and _block == 0:
			_block = argument.trim_prefix("--block=").to_int()
		elif argument.begins_with("--output=") and _output.is_empty():
			_output = argument.trim_prefix("--output=")
		else:
			return _reject("unrecognized or duplicate option")
	if _arm not in ["plain", "timed", "admit"] or _block not in [1, 2, 3] or _output.is_empty() or FileAccess.file_exists(_output):
		return _reject("provide a valid arm/block and a fresh report path")
	if OS.get_name() != "Windows" or Engine.get_architecture_name() != "x86_64" or DisplayServer.get_name() != "headless":
		return _reject("requires Windows x86_64 headless source editor")
	if OS.has_feature("template_release") or str(Engine.get_version_info().get("hash", "")).substr(0, 9) != "cafc17a19":
		return _reject("engine identity differs from the qualified editor")
	return true


func _inputs() -> bool:
	var field_input: Dictionary = FieldLoader.load_from(FieldLoader.DEFAULT_PATH)
	var lake_input: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not field_input.get("ok", false) or not lake_input.get("ok", false):
		return _reject("field or lake refused")
	_field = field_input.field
	_lake = lake_input.lake
	_track = TrackOption.resolve(_field, true)
	_aircraft_path = Catalog.data_for(AIRCRAFT, Catalog.default_battery_mode(AIRCRAFT))
	if str(_field.get("id", "")) != "default" or _lake.is_empty() or str(_lake.get("identity", "")).is_empty() or not _track.is_empty():
		return _reject("requires the stock Club field, normalized lake, and the empty auto track")
	if not FileAccess.file_exists(_aircraft_path) or not Catalog.can_fly(AIRCRAFT):
		return _reject("stock flyable aircraft data unavailable")
	return true


func _clock() -> int:
	return 0 if _arm == "plain" else Time.get_ticks_usec()


func _end(label: String, began: int) -> void:
	if _arm != "plain":
		_row.spans_usec[label] = Time.get_ticks_usec() - began
	# Observe a numeric instance ID only. Keeping a RefCounted here could change its lifetime.
	var helper: Object = _session.get("_native_stage")
	var next_id: int = helper.get_instance_id() if is_instance_valid(helper) else 0
	var change := "same" if next_id != 0 else "absent"
	if next_id != _owner_id:
		if next_id == 0:
			change = "removed"
		elif _owner_id == 0:
			change = "installed"
		else:
			change = "replaced"
	_owner_id = next_id
	var status: Dictionary = _session.stage_backend_status()
	_row.boundaries.append({operation = label, helper_change = change,
		backend = str(status.identity.backend), reason = str(status.reason)})


func _raw() -> Dictionary:
	_reads += 1
	return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = -1.0}


func _sha(bytes: PackedByteArray) -> String:
	var context := HashingContext.new()
	if context.start(HashingContext.HASH_SHA256) != OK or context.update(bytes) != OK:
		return ""
	return context.finish().hex_encode()


func _write_bytes(path: String, bytes: PackedByteArray) -> bool:
	if bytes.is_empty() or FileAccess.file_exists(path):
		return _reject("empty bytes or occupied output: " + path)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return _reject("cannot open oracle: " + path)
	file.store_buffer(bytes)
	var ok: bool = file.get_error() == OK
	file.close()
	return ok or _reject("cannot write oracle: " + path)


func _oracle(world: Dictionary) -> bool:
	var installed: Dictionary = _session.collision_world()
	var original_bytes := var_to_bytes(world)
	if original_bytes.is_empty() or var_to_bytes(installed) != original_bytes:
		return _reject("detached installed collision world differs from the built inventory")
	var witness_path := _output.get_base_dir().path_join("world.bin")
	if not FileAccess.file_exists(witness_path):
		if not _write_bytes(witness_path, original_bytes):
			return false
	if FileAccess.get_file_as_bytes(witness_path) != original_bytes:
		return _reject("collision world differs from the other process or entry")
	var backend: Dictionary = _session.stage_backend_identity()
	if backend.get("backend") != NativeStage.BACKEND_NATIVE or backend.get("binary_sha256") != BINARY_SHA:
		return _reject("required native identity is absent after reset")
	if not _session.is_flyable() or _session.sim.tick != 0 or _session.sim.paused or not _session.holds.is_empty():
		return _reject("runway reset did not produce a usable tick-zero state")
	if _session.start_choice != Flight.START_RUNWAY or not _session.rc_track_context().is_empty() or _session.lake_context() != _lake:
		return _reject("installed route or lake identity mismatch")
	_row.identity = backend
	_row.world = {sha256 = _sha(original_bytes), bytes = original_bytes.size(), proxies = world.proxies.size(),
		bins = world.bins.size(), identity = world.identity}
	_session.crash_auto_restart = false
	_session.read_raw = _raw
	_reads = 0
	var states: Array = []
	var counters: Array = []
	var native: Object = _session._native_stage._native if _session._native_stage != null else null
	if not is_instance_valid(native) or _session.stage_backend_identity() != backend:
		return _reject("native stage lost before the tape")
	native.reset_stage_stats(false)
	if _session.sim.model.stage.get_object() != native or not native.has_method("tick_stats"):
		return _reject("missing exact native integrate_tick owner counters")
	var integrated := 0
	var tick_counters: Array = []
	for tick: int in TICKS + 1:
		var boundary: Dictionary = _session.checkpoint()
		if boundary.is_empty() or _session.sim.tick != tick or boundary.get("stage_backend", {}) != backend:
			return _reject("invalid native boundary at tick " + str(tick))
		states.append([tick, boundary, _session.contact_events(), _session.sim.previous.duplicate(), _session.sim.inputs.duplicate()])
		if tick == TICKS:
			break
		var last: Dictionary = native.stage_stats()
		var tick_before: Dictionary = native.tick_stats()
		_session._physics_process(_session.sim.dt())
		_session.sim._physics_process(_session.sim.dt())
		if _session.sim.tick != tick + 1 or _reads != tick + 1 or not _session.sim.fault_reason.is_empty() or not _session.crash.is_empty():
			return _reject("raw input, acceptance or fault mismatch at tick " + str(tick))
		if _session.stage_backend_identity() != backend or _session.sim.paused or not _session.holds.is_empty():
			return _reject("backend, pause or hold changed during input tape")
		var stats: Dictionary = native.stage_stats()
		var stages := int(stats.get("stage_calls", -1)) - int(last.get("stage_calls", 0))
		var contexts := int(stats.get("context_calls", -1)) - int(last.get("context_calls", 0))
		if stages < 4 or contexts < 1:
			return _reject("native stage participation missing for an accepted tick")
		var tick_after: Dictionary = native.tick_stats()
		for key: String in ["calls", "answers", "faults"]:
			if not tick_before.has(key) or not tick_after.has(key):
				return _reject("native tick counter schema changed")
		var calls := int(tick_after.calls) - int(tick_before.calls)
		var answers := int(tick_after.answers) - int(tick_before.answers)
		var faults := int(tick_after.faults) - int(tick_before.faults)
		if calls < 0 or calls > 1 or answers < 0 or answers > calls or faults != 0:
			return _reject("inconsistent integrate_tick counters on accepted tick")
		counters.append([contexts, stages])
		tick_counters.append([calls, answers, faults])
		integrated += answers
	var bytes := var_to_bytes(states)
	var oracle_name: String = _output.get_file().get_basename() + "-" + str(_row.entry) + ".bin"
	if not _write_bytes(_output.get_base_dir().path_join(oracle_name), bytes):
		return false
	_row.oracle = {file = oracle_name, bytes = bytes.size(), sha256 = _sha(bytes), checkpoints = states.size()}
	_row.tape = {accepted = _session.sim.tick, input_reads = _reads, per_tick_context_and_stage_calls = counters,
		per_tick_integrator_calls_answers_faults = tick_counters, accepted_native_integrated_ticks = integrated}
	return true


func _cycle(entry: String) -> bool:
	_row = {entry = entry, spans_usec = {}, boundaries = [], trim_before = Flight.launch_trim_cache_stats(),
		collision_before = WorldCache.cache_diagnostics(), library_checked_before = NativeStage._library_checked}
	_partial = _row
	_session = Flight.new()
	_owner_id = 0
	_session.trim_throttle = Flight.CRUISE_TRIM_THROTTLE
	if not _session.setup_stage_backend(NativeStage.BACKEND_NATIVE):
		return _reject("explicit native request refused")
	var total_started := Time.get_ticks_usec()
	var mark := _clock()
	if _arm == "admit":
		var admission: Dictionary = NativeStage.library_status()
		if not admission.get("ok", false):
			return _reject("first native library admission failed: " + str(admission))
	_end("admission_control", mark)
	_row.library_checked_after_control = NativeStage._library_checked
	var setup_began := _clock()
	mark = _clock()
	if not _session.begin_staged_setup(_aircraft_path, AIRCRAFT, {}, Callable()):
		return _reject("begin_staged_setup refused")
	_end("begin_staged_setup", mark)
	mark = _clock()
	var completed: bool = await _session.finish_staged_setup(process_frame, Callable())
	_end("finish_staged_setup", mark)
	_row.library_checked_after_finish = NativeStage._library_checked
	if _arm != "plain":
		_row.setup_owner_usec = Time.get_ticks_usec() - setup_began
	if not completed or not _session.staged_setup_completed() or _session.staged_setup_pending() or not _session.is_flyable():
		return _reject("staged setup did not produce a valid private session")
	if _session.stage_backend_identity().get("backend") != NativeStage.BACKEND_NATIVE:
		return _reject("staged finish fell back: " + str(_session.stage_backend_error))
	var contacts_began := _clock()
	mark = _clock()
	if not _session.set_field(_field):
		return _reject("set_field refused")
	_end("set_field", mark)
	mark = _clock()
	if not _session.set_lake_context(_lake):
		return _reject("set_lake_context refused")
	_end("set_lake_context", mark)
	mark = _clock()
	if not _session.set_rc_track(_track):
		return _reject("set_rc_track refused")
	_end("set_rc_track", mark)
	mark = _clock()
	var inventory: Dictionary = Landscapes.collision_world(Landscapes.DEFAULT_ID, _field, _track)
	_end("build_collision_world", mark)
	if not inventory.get("ok", false) or inventory.world.get("proxies", []).is_empty() or inventory.world.get("bins", {}).is_empty():
		return _reject("Club field collision inventory missing or invalid")
	mark = _clock()
	if not _session.set_collision_world(inventory.world):
		return _reject("set_collision_world refused")
	_end("set_collision_world", mark)
	_session.start_choice = Flight.START_RUNWAY
	mark = _clock()
	if not _session.setup_failures(Failures.defaults(), SEED_VALUE):
		return _reject("default failure configuration refused")
	_end("setup_failures", mark)
	mark = _clock()
	if not _session.setup_out_of_trim(TrimPractice.defaults(), SEED_VALUE, {}, ""):
		return _reject("default trim practice configuration refused")
	_end("setup_out_of_trim", mark)
	mark = _clock()
	if not _session.setup_weather(Weather.GENTLE_PRACTICE):
		return _reject("stock gentle weather refused")
	_end("setup_weather", mark)
	if _arm != "plain":
		_row.contacts_owner_usec = Time.get_ticks_usec() - contacts_began
	var generation_before: int = _session.statistics_generation
	mark = _clock()
	_session.reset()
	_end("final_reset", mark)
	var outcome: Dictionary = _session.runway_start_outcome
	_row.runway_commit = {generation_before = generation_before, generation_after = int(_session.statistics_generation),
		ok = bool(outcome.get("ok", false)), status = str(outcome.get("status", "")),
		fallback = str(outcome.get("fallback", "none")), start_error = str(_session.start_error)}
	if (_session.statistics_generation != generation_before + 1 or not _row.runway_commit.ok
			or _row.runway_commit.status != "converged" or _row.runway_commit.fallback != "none"
			or not _session.start_error.is_empty()):
		return _reject("runway reset refused, did not commit, or fell back: " + str(_row.runway_commit))
	_row.through_reset_usec = Time.get_ticks_usec() - total_started
	# Main selects interactive hulls later; this setter can replace the freshly reset native helper.
	# Keep the through-reset total and report this additional operation before verifying that exact helper.
	mark = _clock()
	_session.soft_hull_contacts = true
	_end("set_soft_hull_contacts", mark)
	_row.total_usec = Time.get_ticks_usec() - total_started
	_row.collision_after = WorldCache.cache_diagnostics()
	_row.trim_after = Flight.launch_trim_cache_stats()
	return _oracle(inventory.world)


func _dispose() -> bool:
	if not is_instance_valid(_session):
		return _reject("private session was already lost")
	if _session.staged_setup_pending():
		await _session.cancel_staged_setup(process_frame)
	var session_ref: WeakRef = weakref(_session)
	var sim_ref: WeakRef = weakref(_session.sim) if is_instance_valid(_session.sim) else null
	var helper_ref: WeakRef = weakref(_session._native_stage) if is_instance_valid(_session._native_stage) else null
	_session.free()
	_session = null
	await process_frame
	var trim: Dictionary = Flight.launch_trim_cache_stats()
	var clean: bool = session_ref.get_ref() == null and (sim_ref == null or sim_ref.get_ref() == null) \
		and (helper_ref == null or helper_ref.get_ref() == null) and not Flight.menu_trim_busy() \
		and not bool(trim.get("staged_worker_active", true)) and str(trim.get("managed_owner", "missing")).is_empty()
	_row.teardown = {session_gone = session_ref.get_ref() == null, sim_gone = sim_ref != null and sim_ref.get_ref() == null,
		helper_gone = helper_ref != null and helper_ref.get_ref() == null, trim = trim, clean = clean}
	return clean or _reject("numeric session, helper or trim worker survived teardown")


func _run() -> void:
	var ok := _parse() and _inputs()
	if ok:
		for entry: String in ["cold", "warm"]:
			var ready: bool = await _cycle(entry)
			var clean: bool = await _dispose()
			if not ready or not clean:
				ok = false
				break
			_cycles.append(_row)
			_partial = {}
	if not _output.is_empty() and not FileAccess.file_exists(_output):
		var result := {format = "openrc-native-startup-attribution-v1", complete = ok, failure = _failure,
			arm = _arm, block = _block, engine = Engine.get_version_info(), os = OS.get_name(), architecture = Engine.get_architecture_name(),
			display = DisplayServer.get_name(), aircraft = AIRCRAFT, aircraft_path = _aircraft_path,
			aircraft_sha256 = FileAccess.get_sha256(_aircraft_path) if not _aircraft_path.is_empty() else "",
			field_id = str(_field.get("id", "")), lake_identity = str(_lake.get("identity", "")),
			track_empty = _track.is_empty(), weather = Weather.GENTLE_PRACTICE, failure_config = Failures.defaults(),
			trim_practice = TrimPractice.defaults(), seed_value = SEED_VALUE, cycles = _cycles, partial = _partial}
		var file := FileAccess.open(_output, FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(result, "\t") + "\n")
			ok = ok and file.get_error() == OK
			file.close()
		else:
			ok = _reject("cannot write raw process report")
	if ok:
		print("NATIVE_STARTUP_ATTRIBUTION_COMPLETE")
	else:
		printerr("Native startup attribution refused: ", _failure)
	quit(0 if ok else 1)

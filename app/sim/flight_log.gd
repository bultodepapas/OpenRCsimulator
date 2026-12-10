## FL-02: bounded, opt-in fixed-wing black box. No solver evaluations or input writes.
## Exact Variant packets preserve packed float64 and int64 RNG state. CSV is an offline view.
extends RefCounted

const MAGIC := "ORFL0001"
const FORMAT := "openrc-flight-log v1"
const MAX_PACKET := 16 * 1024 * 1024
const CHUNK_TICKS := 240
const FLAP_MIX_CONTRACT := "flap-elevator-mix-owner-v1"
const MAX_BYTES := 512 * 1024 * 1024
const MAX_TICKS := 240 * 60 * 60
const BuildInfo := preload("res://app_state/build_info.gd")
const NativePackage := preload("res://app_state/native_package.gd")
const BODY := preload("res://physics/rigid_body.gd")
const Air := preload("res://physics/air_data.gd")

var recording := false
var note := ""
var path := ""
var failure := ""
var header: Dictionary = {}
var rows_written := 0
var observer_usec := 0
var peak_buffer_rows := 0
var _session: Node
var _file: FileAccess
var _rows: Array = [] # whole-block fallback only; see _block_frame
var _events: Array = []
## Optimization review row 14: rows are encoded and hashed when sampled, so a block tick only joins bytes.
var _block_frame: Dictionary = {}
var _row_count := 0
var _row_bytes := PackedByteArray()
var _row_hash: HashingContext
var _expected: Dictionary = {}
var _pending: Dictionary = {}
var _last_tick := -1
var _start_tick := 0
var _chain := PackedByteArray()
var _stopping := false
var _profile_ref: Dictionary = {}
var _profile_identity_cache: Dictionary = {}
var _last_profile_identity: Dictionary = {}


func _init(session: Node) -> void:
	_session = session


func _stage_backend_identity() -> Variant:
	# Older fixed-wing sessions predate selectable stage backends and always use the reference.
	var identity: Variant = _session.call("stage_backend_identity") if _session.has_method("stage_backend_identity") \
		else {backend = "gdscript_reference"}
	if identity is Dictionary:
		var backend: Variant = identity.get("backend")
		if typeof(backend) != TYPE_STRING: return null
		if backend == "gdscript_reference":
			var sim: Variant = _session.get("sim")
			if is_instance_valid(sim):
				var model: Variant = sim.get("model")
				if is_instance_valid(model) and _has_native_callback(model): return null
	return identity


## A research caller can own a Stage outside the session, so its reported
## reference identity alone does not establish which evaluator is installed.
static func _has_native_callback(model: Object) -> bool:
	for name: String in ["stage", "loads", "rotor_momentum"]:
		var callback: Variant = model.get(name)
		if callback is Callable:
			var target: Object = callback.get_object()
			if is_instance_valid(target) and target.is_class("OpenRCNativeKernel"): return true
	return false


func _stage_backend_matches_header() -> bool:
	var current: Variant = _stage_backend_identity()
	return current is Dictionary and current == header.stage_backend


func start(destination := "") -> Error:
	if recording:
		return ERR_ALREADY_IN_USE
	failure = ""
	# Reject malformed reported backends before checkpoint() reads the same value.
	var stage_backend: Variant = _stage_backend_identity()
	if not stage_backend is Dictionary:
		return _failed("Flight log requires a valid stage backend identity.", ERR_INVALID_DATA)
	var checkpoint: Dictionary = _session.checkpoint()
	if checkpoint.is_empty() or not _session.physics_enabled:
		return _failed("Flight log requires a valid fixed-wing checkpoint.", ERR_INVALID_DATA)
	var replay_identity := _replay_identity(str(stage_backend.get("backend", "")), true)
	if OS.has_feature("template_release") and OS.get_name() == "macOS" and replay_identity.kind == "unavailable":
		return _failed("Flight log requires a verified Mac bundle receipt for its selected backend.", ERR_INVALID_DATA)
	if replay_identity.kind == NativePackage.MAC_IDENTITY_KIND and stage_backend != {backend = "gdscript_reference"}:
		return _failed("Mac reference bundle identity requires the reference stage backend.", ERR_INVALID_DATA)
	if replay_identity.kind == NativePackage.MAC_NATIVE_IDENTITY_KIND and stage_backend != replay_identity.get("stage_backend", {}):
		return _failed("Mac native bundle does not identify the installed stage backend.", ERR_INVALID_DATA)
	path = destination
	if path.is_empty():
		path = "user://flight_logs/flight-%s-%d.orfl" % [Time.get_datetime_string_from_system(true).replace(":", "-"), Time.get_ticks_usec()]
	if FileAccess.file_exists(path):
		return _failed("Flight log already exists: " + path, ERR_ALREADY_EXISTS)
	var err := DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path).get_base_dir())
	if err != OK:
		return _failed("Cannot create flight-log directory (%d)." % err, err)
	_file = FileAccess.open(path, FileAccess.WRITE)
	if _file == null:
		return _failed("Cannot open flight log (%d)." % FileAccess.get_open_error(), ERR_CANT_CREATE)
	_rows.clear()
	_events.clear()
	_row_bytes = PackedByteArray()
	_row_count = 0
	_row_hash = null
	_pending.clear()
	_stopping = false
	_chain.clear()
	rows_written = 0
	observer_usec = 0
	peak_buffer_rows = 0
	_start_tick = _session.sim.tick
	_last_tick = _start_tick
	header = {
		kind = "header", format = FORMAT, created_utc = Time.get_datetime_string_from_system(true),
		dt_s = _session.sim.dt(), engine = Engine.get_version_info().string,
		build = BuildInfo.current(), solver_sha256 = replay_identity.sha256,
		stage_backend = stage_backend.duplicate(true),
		metadata = _session.trace_meta(), checkpoint = checkpoint,
		aircraft = _session.aircraft.duplicate(true), aircraft_path = _session.aircraft_path,
		ground_surfaces = _session.ground_surfaces.duplicate(), ground_field_id = _session.ground_field_id,
		airframe_surfaces = _session.airframe_surfaces.duplicate(),
		collision_world = _session.collision_world(), lake = _session.lake_context(),
		weather = _session.weather_configuration(), shaft_integrator = _session.shaft_integrator(),
		soft_hull_contacts = _session.soft_hull_contacts,
		rates = _session.effective_rate_profile(),
		input_boundary = "post conditioning/rates/trim, before failure and servo; drives interval ending at tick",
		loads_boundary = "RK4 k1, interval start; initial row uses initial loads",
		layout = {state = 13, loads = 6, inputs = _session.sim.inputs.size(), aux = _session.sim.aux.size(),
			continuous = _session.sim.continuous.size(), modes = _session.sim.modes.size(), mass = 4},
		mass_boundary = "FUEL-06: live mass kg and CG offset [x, y, z] m body FRD from the fixed datum O, accepted tick end",
	}
	# RC-TRACK: only flights over the dirt circuit carry it, so other headers stay byte-compatible.
	if _session.has_method("flap_mix_owner") and _session.flaps_available():
		header.flap_mix_contract = FLAP_MIX_CONTRACT
		header.layout.flap_mix = 3
		header.control_profile = _control_profile_identity().duplicate(true)
		_last_profile_identity = header.control_profile
		header.input_boundary = "post conditioning/rates/trim, before flap mix, failure and servo; owner recorded per interval"
		header.flap_mix_boundary = "accepted endpoint: added pitch fraction, saturated pre-failure pitch target, actual elevator trailing-edge degrees; initial row is a checkpoint diagnostic"
	if _session.has_method("rc_track_context") and not _session.rc_track_context().is_empty():
		header.rc_track = _session.rc_track_context()
	# Source-built headers remain byte-compatible with historical logs.
	if replay_identity.kind in ["packaged-executable-v1", NativePackage.MAC_IDENTITY_KIND, NativePackage.MAC_NATIVE_IDENTITY_KIND]:
		header.solver_identity_kind = replay_identity.kind
	_file.store_buffer(MAGIC.to_ascii_buffer())
	if not _write_packet(header):
		return ERR_FILE_CANT_WRITE
	recording = true
	_expected = _boundary_bytes()
	var first_row := _sample({})
	_block_frame = _checked_block_frame(first_row)
	_append_row(first_row)
	peak_buffer_rows = 1
	_session.sim.before_step.connect(_before_step)
	_session.sim.stepped.connect(_stepped)
	_session.sim.faulted.connect(_faulted)
	_session.sim.paused_changed.connect(_paused)
	_session.resetting.connect(_resetting)
	_session.rate_profile_changed.connect(_rates)
	# Persist the initial snapshot immediately; later blocks flush at most once per simulated second.
	_flush_rows()
	note = "Flight log REC: " + ProjectSettings.globalize_path(path)
	print(note)
	return OK if recording else ERR_FILE_CANT_WRITE


func seconds() -> float:
	return (_last_tick - _start_tick) * _session.sim.dt()


func mark(label := "pilot marker") -> void:
	if recording:
		_event("marker", label.left(160))


func stop(reason := "stopped") -> Error:
	if not recording:
		return OK if failure.is_empty() else ERR_FILE_CANT_WRITE
	if not _stage_backend_matches_header():
		return _failed("Flight log stopped: the stage backend changed; file is incomplete.", ERR_INVALID_DATA)
	_stopping = true
	_event("stop", reason)
	_flush_rows()
	if recording and header.get("solver_identity_kind") in [NativePackage.MAC_IDENTITY_KIND, NativePackage.MAC_NATIVE_IDENTITY_KIND]:
		var final_identity := _replay_identity(str(header.stage_backend.get("backend", "")), true)
		if final_identity.kind != header.solver_identity_kind or final_identity.sha256 != header.solver_sha256:
			return _failed("Flight log stopped: the Mac bundle changed; file is incomplete.", ERR_INVALID_DATA)
	if recording:
		var footer := {kind = "footer", rows = rows_written, final_tick = _last_tick,
			reason = reason, chain_sha256 = _chain.hex_encode(), observer_usec = observer_usec,
			peak_buffer_rows = peak_buffer_rows, checkpoint = _closing_checkpoint()}
		_write_packet(footer)
	_disconnect()
	recording = false
	if _file != null:
		_file.close()
		_file = null
	if failure.is_empty():
		note = "Flight log saved: %s (%d ticks)" % [ProjectSettings.globalize_path(path), rows_written - 1]
		print(note)
	return OK if failure.is_empty() else ERR_FILE_CANT_WRITE


func _disconnect() -> void:
	for pair in [[_session.sim.before_step, _before_step], [_session.sim.stepped, _stepped],
		[_session.sim.faulted, _faulted], [_session.sim.paused_changed, _paused], [_session.resetting, _resetting],
		[_session.rate_profile_changed, _rates]]:
		if pair[0].is_connected(pair[1]):
			pair[0].disconnect(pair[1])


## Immutable byte snapshots stay private to the intervention guard. The rows own their
## own packed arrays, and never share buffers with the live simulation or this guard.
func _boundary_bytes() -> Dictionary:
	var result := {}
	for key in ["state", "previous", "aux", "continuous", "modes"]:
		var current: Variant = _session.sim.get(key)
		result[key] = current.to_byte_array()
	return result


func _before_step(_tick: int) -> void:
	if not recording:
		return
	if not _stage_backend_matches_header():
		_failed("Flight log stopped: the stage backend changed; file is incomplete.", ERR_INVALID_DATA)
		return
	var started := Time.get_ticks_usec()
	_pending = {}
	# Starter, engine cut and other out-of-tick edits are sparse interventions, never lost inputs.
	for key in _expected:
		var current: Variant = _session.sim.get(key)
		if current.to_byte_array() != _expected[key]:
			_pending[key] = current.duplicate()
	observer_usec += Time.get_ticks_usec() - started


func _sample(intervention: Dictionary) -> Dictionary:
	var sample := {}
	for key in ["state", "aux", "continuous", "modes"]:
		sample[key] = _session.sim.get(key).duplicate()
	sample.kind = "sample"
	sample.tick = _session.sim.tick
	sample.inputs = _session.sim.inputs.duplicate()
	sample.loads = _session.sim.last_loads.duplicate()
	sample.intervention = intervention.duplicate(true)
	sample.raw = _controls(_session.raw)
	sample.sticks = _controls(_session.commands)
	if _session.has_method("flap_mix_owner") and _session.flaps_available():
		sample.flap_mix_owner = _session.flap_mix_owner()
		sample.flap_mix = _session.flap_mix_diagnostics()
	# Existing cheap air transform; no extra force, derivative or RK evaluation.
	var wind: PackedFloat64Array = _session.wind_at(_session.sim.time())
	var air: Dictionary = Air.compute(_session.sim.state, wind, _session.air_density(_session.sim.state))
	sample.air = PackedFloat64Array([air.V, air.alpha, air.beta, wind[0], wind[1], wind[2]])
	# FUEL-06: the live mass sample (read-only kernel evaluation; finite fuel changes it every tick).
	var live: Dictionary = _session.mass_properties() if _session.has_method("mass_properties") else {}
	sample.mass = PackedFloat64Array([live.mass_kg, live.cg_body_m[0], live.cg_body_m[1], live.cg_body_m[2]]) \
		if live.get("ok", false) else PackedFloat64Array([_session.sim.mass, 0.0, 0.0, 0.0])
	return sample


static func _controls(value: Dictionary) -> PackedFloat64Array:
	return PackedFloat64Array([value.get("roll", 0.0), value.get("pitch", 0.0), value.get("yaw", 0.0), value.get("throttle", 0.0)])


## Profiles are replaced on activation. Hash once per accepted profile object;
## log identity only, never the device association or raw serial number.
func _control_profile_identity() -> Dictionary:
	var source := "accepted_commands" if not _session.input_enabled else "keyboard"
	if _session.external_driver_enabled: source = "external_driver"
	elif _session.input_enabled and _session.radio.connected: source = "controller"
	if source != "controller":
		return {source = source, rates = _session.effective_rate_profile()}
	var profile: Dictionary = _session.radio.profile
	if not is_same(profile, _profile_ref) or _profile_identity_cache.is_empty():
		_profile_ref = profile
		_profile_identity_cache = {source = source, profile_id = str(profile.get("profile_id", "")),
			profile_sha256 = sha256(var_to_bytes(profile)).hex_encode(), kind = str(profile.get("kind", ""))}
	var identity := _profile_identity_cache.duplicate()
	identity.rates = _session.effective_rate_profile()
	return identity


func _stepped(tick: int, _t: float, _s: PackedFloat64Array, _l: PackedFloat64Array, _i: PackedFloat64Array, _a: PackedFloat64Array) -> void:
	if not recording:
		return
	if not _stage_backend_matches_header():
		_failed("Flight log stopped: the stage backend changed; file is incomplete.", ERR_INVALID_DATA)
		return
	var started := Time.get_ticks_usec()
	if tick != _last_tick + 1:
		_failed("Flight log stopped: nonconsecutive simulation ticks.", ERR_INVALID_DATA)
		_disconnect()
		return
	_append_row(_sample(_pending))
	if header.has("flap_mix_contract"):
		var identity := _control_profile_identity()
		if identity != _last_profile_identity:
			_event("control_profile", JSON.stringify(identity))
			_last_profile_identity = identity
	_expected = _boundary_bytes()
	_last_tick = tick
	peak_buffer_rows = maxi(peak_buffer_rows, _row_count)
	if _row_count >= CHUNK_TICKS:
		_flush_rows()
	observer_usec += Time.get_ticks_usec() - started
	if tick - _start_tick >= MAX_TICKS or (_file != null and _file.get_position() >= MAX_BYTES):
		stop("recording limit reached")


## Publication occurs after physical commit. Old writer events/footer must retain
## their own accepted boundary, including a pause sent before _resetting.
func _closing_context() -> Dictionary:
	return _session.reset_closing_context() if _session.has_method("reset_closing_context") else {}


func _closing_checkpoint() -> Dictionary:
	var closing := _closing_context()
	return closing.checkpoint.duplicate(true) if not closing.is_empty() else _session.checkpoint()


func _event(kind: String, detail: String) -> void:
	var closing := _closing_context()
	_events.append({tick = int(closing.tick) if not closing.is_empty() else _session.sim.tick, kind = kind, detail = detail})
	if _events.size() >= CHUNK_TICKS:
		_flush_rows()


func _paused(value: bool) -> void:
	if recording:
		_event("pause" if value else "resume", _session.pause_reason.left(160))
		_flush_rows()


## D6e-R2: the rate switch takes effect at the next tick's input sample, which the recorded inputs already carry.
func _rates(_active: bool) -> void:
	if recording:
		_event("rates", _session.effective_rate_profile())


func _faulted(reason: String) -> void:
	if recording:
		stop("simulation fault: " + reason)


func _resetting() -> void:
	stop("session reset or configuration change")


func _flush_rows() -> void:
	if not recording or (_row_count == 0 and _events.is_empty()):
		return
	var count := _row_count
	var written := false
	if _block_frame.is_empty():
		written = _write_packet({kind = "block", rows = _rows, events = _events})
	else:
		var suffix: PackedByteArray = _block_frame.events_key + var_to_bytes(_events)
		var payload := _block_prefix(_block_frame, count) + _row_bytes + suffix
		var digest := PackedByteArray()
		if count == CHUNK_TICKS and _row_hash != null:
			_row_hash.update(suffix)
			digest = _row_hash.finish()
		written = _write_payload(payload, digest)
	if written:
		rows_written += count
	_rows.clear()
	_events.clear()
	_row_bytes = PackedByteArray()
	_row_count = 0
	_row_hash = null
	if recording and not _stopping and _file.get_position() >= MAX_BYTES - 2 * MAX_PACKET:
		stop("recording byte limit reached")


## A full block's stream hash starts with the CHUNK_TICKS prefix; a shorter block hashes its joined payload.
func _append_row(sample: Dictionary) -> void:
	if _block_frame.is_empty():
		_rows.append(sample)
	else:
		var encoded := var_to_bytes(sample)
		if _row_count == 0:
			_row_hash = HashingContext.new()
			_row_hash.start(HashingContext.HASH_SHA256)
			_row_hash.update(_block_prefix(_block_frame, CHUNK_TICKS))
		_row_hash.update(encoded)
		_row_bytes.append_array(encoded)
	_row_count += 1


## A block packet is var_to_bytes({kind = "block", rows = [...], events = [...]}). Godot encodes a Dictionary or an
## Array as a header and count followed by each entry's own encoding, so the payload is the prefix, every row's
## var_to_bytes() and the events entry, in order. Each start checks this against var_to_bytes() with a real row;
## an engine whose encoding differs keeps the whole-block encoder.
static func _checked_block_frame(sample_row: Dictionary) -> Dictionary:
	var head := var_to_bytes({})
	var array_head := var_to_bytes([])
	if head.size() != 8 or array_head.size() != 8:
		return {}
	head.encode_u32(4, 3)
	var frame := {head = head + var_to_bytes(&"kind") + var_to_bytes("block") + var_to_bytes(&"rows"),
		array_head = array_head, events_key = var_to_bytes(&"events")}
	var rows := [sample_row, sample_row]
	var events := [{tick = 1, kind = "marker", detail = "frame check"}]
	var joined: PackedByteArray = _block_prefix(frame, rows.size()) + var_to_bytes(sample_row) + var_to_bytes(sample_row) \
		+ frame.events_key + var_to_bytes(events)
	return frame if joined == var_to_bytes({kind = "block", rows = rows, events = events}) else {}


## Diagnostics and tests: the rows buffered for the next block, decoded from the bytes that block will write.
func buffered_rows() -> Array:
	if _block_frame.is_empty():
		return _rows.duplicate(true)
	var block: Variant = bytes_to_var(_block_prefix(_block_frame, _row_count) + _row_bytes + _block_frame.events_key + var_to_bytes([]))
	return (block as Dictionary).get(&"rows", []) if block is Dictionary else []


static func _block_prefix(frame: Dictionary, row_count: int) -> PackedByteArray:
	var array_head: PackedByteArray = (frame.array_head as PackedByteArray).duplicate()
	array_head.encode_u32(4, row_count)
	return frame.head + array_head


func _write_packet(value: Dictionary) -> bool:
	return _write_payload(var_to_bytes(value), PackedByteArray())


## `digest` is the payload's SHA-256 when the caller already streamed it; empty computes it here.
func _write_payload(payload: PackedByteArray, digest: PackedByteArray) -> bool:
	if payload.is_empty() or payload.size() > MAX_PACKET:
		_failed("Flight log packet exceeds bounded format.", ERR_INVALID_DATA)
		return false
	# Applies to marker/pause-only streams too. Never grow an unbounded file without simulation ticks.
	if _file.get_position() + payload.size() + 36 > MAX_BYTES:
		_failed("Flight log byte limit exceeded; file is incomplete.", ERR_FILE_CANT_WRITE)
		return false
	if digest.is_empty():
		digest = sha256(payload)
	_file.store_32(payload.size())
	_file.store_buffer(digest)
	_file.store_buffer(payload)
	_file.flush()
	if _file.get_error() != OK:
		_failed("Flight log disk write failed; file is incomplete.", ERR_FILE_CANT_WRITE)
		return false
	_chain = sha256(_chain + digest)
	return true


func _failed(message: String, code: Error) -> Error:
	failure = message
	note = message
	recording = false
	_disconnect()
	if _file != null:
		_file.close()
		_file = null
	printerr(message)
	return code


static func sha256(bytes: PackedByteArray) -> PackedByteArray:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(bytes)
	return hash.finish()


## No object decoding. Bounds and checksum are checked before decoding a packet.
static func read_packet(file: FileAccess) -> Dictionary:
	var remaining := file.get_length() - file.get_position()
	if remaining < 36:
		return {ok = false, error = "Missing footer or truncated packet header."}
	var size := file.get_32()
	if size <= 0 or size > MAX_PACKET or size > remaining - 36:
		return {ok = false, error = "Invalid or truncated packet length."}
	var digest := file.get_buffer(32)
	var bytes := file.get_buffer(size)
	if sha256(bytes) != digest:
		return {ok = false, error = "Packet checksum mismatch."}
	var value: Variant = bytes_to_var(bytes)
	if not value is Dictionary:
		return {ok = false, error = "Packet is not a dictionary."}
	return {ok = true, value = value, digest = digest}


## Source fingerprint computed once per game process (DR-22/R1: hashing app/physics, app/sim and app/failures takes
## about 70 ms, a visible hitch on every recorder start). A running game cannot reload its solver scripts, so the
## first value stays the identity of the loaded code. The editor recomputes every time: its process outlives edits.
static var _solver_identity_cache := ""


## Fingerprint actual source where present. Export build identity is also retained in the header.
static func solver_identity() -> String:
	if Engine.is_editor_hint():
		return _solver_identity_uncached()
	if _solver_identity_cache.is_empty():
		_solver_identity_cache = _solver_identity_uncached()
	return _solver_identity_cache


static func _solver_identity_uncached() -> String:
	var paths: Array[String] = []
	for directory in ["res://physics", "res://sim", "res://failures"]:
		_source_paths(directory, paths)
	# These also supply stage surface angles and constants outside those trees.
	# A mapping edit must change replay identity even with the same input tape.
	for source in ["res://input/commands.gd", "res://spec.gd"]:
		if FileAccess.file_exists(source):paths.append(source)
	paths.sort()
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	for source in paths:
		hash.update(source.to_utf8_buffer())
		hash.update(FileAccess.get_file_as_bytes(source))
	return hash.finish().hex_encode() if not paths.is_empty() else "unavailable-export"


## Replay identity is intentionally separate from the source identity used by
## companion and workshop qualification. A package binds its embedded scripts
## and engine to the verified executable, not to a claim about loose sources.
static func replay_solver_identity() -> String:
	return str(_replay_identity().sha256)


static func replay_identity_kind() -> String:
	return str(_replay_identity().kind)


static func replay_identity(backend := "gdscript_reference", require_loaded := false) -> Dictionary:
	return _replay_identity(backend, require_loaded)


static func _replay_identity(backend := "gdscript_reference", require_loaded := false) -> Dictionary:
	if OS.has_feature("template_release"):
		if OS.get_name() == "macOS":
			if backend == "native":
				# Runtime lookup avoids a preload cycle via FlightSession. The stage
				# owns the loaded package cache and verifies the current bundle.
				var stage: Script = load("res://sim/native_stage.gd")
				if stage != null and stage.has_method("macos_package_replay_identity"):
					var identity: Variant = stage.call("macos_package_replay_identity", require_loaded)
					if identity is Dictionary: return identity
				return {kind = "unavailable", sha256 = "unavailable-export"}
			if backend != "gdscript_reference":
				return {kind = "unavailable", sha256 = "unavailable-export"}
			var mac: Dictionary = NativePackage.mac_reference_identity(OS.get_executable_path(),
				Engine.get_architecture_name(), OS.get_cmdline_args())
			var packaged_probe := "res://native/kernel/qualification/session_probe.gd"
			if mac.get("ok", false) and NativePackage.macos_process_reference_error(mac).is_empty() \
					and FileAccess.file_exists(packaged_probe) \
					and FileAccess.get_sha256(packaged_probe) == mac.get("probe_sha256", ""):
				return {kind = mac.kind, sha256 = mac.sha256}
			return {kind = "unavailable", sha256 = "unavailable-export"}
		var package: Dictionary = NativePackage.identity()
		if package.get("ok", false):
			return {kind = "packaged-executable-v1", sha256 = str(package.executable_sha256)}
		return {kind = "unavailable", sha256 = "unavailable-export"}
	var digest := solver_identity()
	return {kind = "source-tree-v1" if digest != "unavailable-export" else "unavailable", sha256 = digest}


static func _source_paths(directory: String, paths: Array[String]) -> void:
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".gd"):
			paths.append(directory.path_join(file))
	for child in DirAccess.get_directories_at(directory):
		_source_paths(directory.path_join(child), paths)

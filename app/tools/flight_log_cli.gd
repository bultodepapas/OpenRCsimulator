## FL-03: bounded offline export and verified/open-loop replay. No live user settings.
extends SceneTree

const Log := preload("res://sim/flight_log.gd")
const Flight := preload("res://sim/flight_session.gd")
const Data := preload("res://physics/aircraft_data.gd")
const RB := preload("res://physics/rigid_body.gd")
const ABSENT_LAW := "absent-receiver-ideal-v1"
const ABSENT_AUX := ["reserved_zero", "srv_roll", "srv_pitch", "srv_yaw"]
const REFERENCE_STAGE_BACKEND := "gdscript_reference"
const NATIVE_STAGE_BACKEND := "native"
const STAGE_CHECKPOINT_FORMAT := "openrc-flight-checkpoint v14"
const FLAP_MIX_CONTRACT := "flap-elevator-mix-owner-v1"
## Local identities keep this reader rebindable to historical solver sources.
const SERVO_CHECKPOINT_FORMAT := "openrc-flight-checkpoint v16"
const UNBOUND_SERVO_CHECKPOINT_FORMAT := "openrc-flight-checkpoint v15"
const SERVO_PARTITION_POLICIES := ["servo-arrivals-local-v1", "servo-arrivals-zero-half-local-v1"]
const SERVO_LAW := "normalized-slew-arrivals-v1"
const SERVO_PROTOCOL := "joint-interval-local-v1"
const SERVO_PHYSICS_FORMAT := "openrc-flight-checkpoint v6"
const SERVO_SIMULATION_FORMAT := "openrc-simulation-checkpoint v2"
var options := {}
var report := {status = "error", error = "Not started", format = "openrc-flight-log-report v1"}
var _completed := false
var _experimental_native_macos := false
var _automatic_native_macos_allowed := true


## Current tools can be rebound to older solvers whose FlightSession has no backend API.
static func _session_stage_backend(session: Object) -> Variant:
	return session.call("stage_backend_identity") if session.has_method("stage_backend_identity") \
		else {backend = REFERENCE_STAGE_BACKEND}


static func _valid_stage_backend(identity: Variant) -> bool:
	if not identity is Dictionary or typeof(identity.get("backend")) != TYPE_STRING:
		return false
	if identity.backend == REFERENCE_STAGE_BACKEND:
		return identity.size() == 1
	if identity.backend != NATIVE_STAGE_BACKEND or identity.size() != 6 \
			or typeof(identity.get("backend_version")) != TYPE_STRING or identity.backend_version.is_empty() \
			or typeof(identity.get("abi_version")) != TYPE_INT or identity.abi_version <= 0:
		return false
	for key: String in ["binary_sha256", "source_sha256", "lock_sha256"]:
		if typeof(identity.get(key)) != TYPE_STRING or identity[key].length() != 64 \
				or not identity[key].is_valid_hex_number():
			return false
	return true


## A missing identity is a historical reference log. A present one must be well formed and
## agree with the native checkpoint wrapper, including when a candidate replay unwraps it.
static func recorded_stage_backend(header: Dictionary) -> Dictionary:
	var identity: Variant = header.get("stage_backend", {backend = REFERENCE_STAGE_BACKEND})
	if not _valid_stage_backend(identity):
		return {ok = false, error = "Invalid recorded stage backend identity."}
	# A malformed kind (e.g. bool) is refused later by recorded_replay_identity(); `==` between
	# unlike Variant types raises a script error, so compare only a String here.
	var identity_kind: Variant = header.get("solver_identity_kind")
	if identity_kind is String and identity_kind == "macos-reference-bundle-v1" and identity.backend != REFERENCE_STAGE_BACKEND:
		return {ok = false, error = "Mac reference bundle cannot identify a native stage backend."}
	if identity_kind is String and identity_kind == "macos-arm64-native-bundle-v1" and identity.backend != NATIVE_STAGE_BACKEND:
		return {ok = false, error = "Mac native bundle requires a native stage backend."}
	var checkpoint: Variant = header.get("checkpoint")
	if not checkpoint is Dictionary:
		return {ok = false, error = "Missing stage checkpoint."}
	var native: bool = identity.backend == NATIVE_STAGE_BACKEND
	var checkpoint_format: Variant = checkpoint.get("format")
	if typeof(checkpoint_format) != TYPE_STRING:
		return {ok = false, error = "Invalid stage checkpoint format."}
	var wrapped: bool = checkpoint_format == STAGE_CHECKPOINT_FORMAT
	if wrapped != native:
		return {ok = false, error = "Stage backend and checkpoint wrapper disagree."}
	if wrapped:
		if typeof(checkpoint.get("stage_physics_format")) != TYPE_STRING \
				or checkpoint.stage_physics_format.is_empty() or checkpoint.stage_physics_format == STAGE_CHECKPOINT_FORMAT \
				or not _valid_stage_backend(checkpoint.get("stage_backend")) or checkpoint.stage_backend != identity:
			return {ok = false, error = "Invalid native stage checkpoint identity."}
	elif checkpoint.has("stage_physics_format") or checkpoint.has("stage_backend"):
		return {ok = false, error = "Unexpected stage checkpoint fields."}
	return {ok = true, identity = identity.duplicate(true)}


## A recorded opt-in law agrees in every owner. Absence is an unrecorded law,
## since private historical solvers also used the same unselected aircraft data.
static func recorded_servo_declaration(header: Dictionary) -> Dictionary:
	var metadata: Variant = header.get("metadata")
	var boundary: Variant = header.get("checkpoint")
	var aircraft: Variant = header.get("aircraft")
	if not metadata is Dictionary or not boundary is Dictionary or not aircraft is Dictionary \
			or not aircraft.get("model") is Dictionary:
		return {ok = false, error = "Missing servo declaration owner."}
	var controls: Variant = aircraft.model.get("controls", {})
	if not controls is Dictionary:
		return {ok = false, error = "Malformed controls in aircraft model."}
	var wrapped: bool = typeof(boundary.get("format")) == TYPE_STRING and boundary.format in [SERVO_CHECKPOINT_FORMAT, UNBOUND_SERVO_CHECKPOINT_FORMAT]
	var policy_bound: bool = wrapped and boundary.format == SERVO_CHECKPOINT_FORMAT
	var declared: bool = controls.has("servo_integration")
	var inner: Variant = boundary.get("simulation")
	if inner is Dictionary and inner.has("servo_partition_policy"):
		return {ok = false, error = "Partition policy belongs to the outer servo declaration, not the simulation snapshot."}
	if inner is Dictionary and typeof(inner.get("state_layout_identity")) == TYPE_STRING:
		declared = declared or inner.state_layout_identity.begins_with(SERVO_LAW+";")
	for key: String in ["servo_integration_law", "servo_interval_protocol", "servo_interval_layout"]:
		declared = declared or metadata.has(key) or boundary.has(key)
	declared = declared or boundary.has("servo_physics_format") or metadata.has("servo_partition_policy") or boundary.has("servo_partition_policy")
	if not wrapped and not declared:
		return {ok = true, declared = false}
	if not wrapped:
		return {ok = false, error = "Servo declaration requires a versioned servo checkpoint."}
	if not header.has("stage_backend") or not header.stage_backend is Dictionary \
			or header.stage_backend != {backend = REFERENCE_STAGE_BACKEND}:
		return {ok = false, error = "Servo checkpoint requires an explicit reference backend."}
	for key: String in ["servo_integration_law", "servo_interval_protocol", "servo_interval_layout"]:
		if typeof(metadata.get(key)) != TYPE_STRING or typeof(boundary.get(key)) != TYPE_STRING \
				or metadata[key] != boundary[key]:
			return {ok = false, error = "Servo metadata and checkpoint disagree: " + key}
	if typeof(controls.get("servo_integration")) != TYPE_STRING \
			or controls.servo_integration != SERVO_LAW or boundary.servo_integration_law != SERVO_LAW \
			or boundary.servo_interval_protocol != SERVO_PROTOCOL \
			or typeof(boundary.get("servo_physics_format")) != TYPE_STRING \
			or boundary.servo_physics_format != SERVO_PHYSICS_FORMAT:
		return {ok = false, error = "Unsupported servo law or checkpoint declaration."}
	if policy_bound:
		if typeof(metadata.get("servo_partition_policy")) != TYPE_STRING \
				or typeof(boundary.get("servo_partition_policy")) != TYPE_STRING \
				or metadata.servo_partition_policy != boundary.servo_partition_policy \
				or metadata.servo_partition_policy not in SERVO_PARTITION_POLICIES:
			return {ok = false, error = "Servo partition policy is missing, unknown or inconsistent."}
	elif metadata.has("servo_partition_policy") or boundary.has("servo_partition_policy"):
		return {ok = false, error = "The historical servo checkpoint did not bind a partition policy."}
	var layout: Variant = header.get("layout")
	var snapshot: Variant = boundary.get("simulation")
	if not layout is Dictionary or not snapshot is Dictionary:
		return {ok = false, error = "Missing servo simulation layout."}
	for key: String in ["state", "loads", "inputs", "aux", "continuous", "modes"]:
		if typeof(layout.get(key)) != TYPE_INT:
			return {ok = false, error = "Invalid servo sample layout."}
	if layout.state != 13 or layout.loads != 6 or layout.inputs != 4 or layout.aux not in [4, 5] \
			or layout.continuous != 4 or layout.modes != 1:
		return {ok = false, error = "Unsupported servo sample layout."}
	var expected_layout := "%s;body13;aux%d;shaft-charge-energy-heat;modes1" % [SERVO_LAW, layout.aux]
	if boundary.servo_interval_layout != expected_layout \
			or typeof(snapshot.get("format")) != TYPE_STRING or snapshot.format != SERVO_SIMULATION_FORMAT \
			or typeof(snapshot.get("callback_protocol")) != TYPE_STRING or snapshot.callback_protocol != SERVO_PROTOCOL \
			or typeof(snapshot.get("state_layout_identity")) != TYPE_STRING or snapshot.state_layout_identity != expected_layout:
		return {ok = false, error = "Servo simulation protocol or layout disagrees."}
	var declaration := {
		law = SERVO_LAW, protocol = SERVO_PROTOCOL, layout = expected_layout,
		checkpoint_format = boundary.format, physics_format = SERVO_PHYSICS_FORMAT,
		simulation_format = SERVO_SIMULATION_FORMAT, stage_backend = header.stage_backend.duplicate(true)}
	if policy_bound:
		declaration["partition_policy"] = boundary.servo_partition_policy
	return {ok = true, declared = true, declaration = declaration}


static func solver_changed(recorded_solver: String, current_solver: String,
		recorded_backend: Dictionary, current_backend: Dictionary,
		recorded_kind := "source-tree-v1", current_kind := "source-tree-v1") -> bool:
	return recorded_solver == "unavailable-export" or current_solver == "unavailable-export" \
		or recorded_kind != current_kind or recorded_solver != current_solver or recorded_backend != current_backend


## The reader is also rebound to older source trees whose FlightLog predates
## package replay identities. Their historical source fingerprint still works.
static func _current_replay_identity(backend := REFERENCE_STAGE_BACKEND, require_loaded := false) -> Dictionary:
	var script: Script = Log
	if script.has_method("replay_identity"):
		var arguments := 0
		for method: Dictionary in script.get_script_method_list():
			if method.name == "replay_identity": arguments = method.args.size()
		if require_loaded and arguments < 2:
			return {sha256 = "unavailable-export", kind = "unavailable"}
		var identity: Variant
		if arguments >= 2: identity = script.call("replay_identity", backend, require_loaded)
		elif arguments == 1: identity = script.call("replay_identity", backend)
		else: identity = script.call("replay_identity")
		if identity is Dictionary and typeof(identity.get("sha256")) == TYPE_STRING \
				and typeof(identity.get("kind")) == TYPE_STRING:
			return identity
		return {sha256 = "unavailable-export", kind = "unavailable"}
	if require_loaded: return {sha256 = "unavailable-export", kind = "unavailable"}
	if script.has_method("replay_solver_identity") and script.has_method("replay_identity_kind"):
		var digest: Variant = script.call("replay_solver_identity")
		var kind: Variant = script.call("replay_identity_kind")
		if typeof(digest) == TYPE_STRING and typeof(kind) == TYPE_STRING:
			return {sha256 = digest, kind = kind}
		return {sha256 = "unavailable-export", kind = "unavailable"}
	var digest := Log.solver_identity()
	return {sha256 = digest, kind = "source-tree-v1" if digest != "unavailable-export" else "unavailable"}


static func recorded_replay_identity(header: Dictionary) -> Dictionary:
	var kind: Variant = header.get("solver_identity_kind", "source-tree-v1")
	var digest: Variant = header.get("solver_sha256")
	if typeof(kind) != TYPE_STRING or kind not in ["source-tree-v1", "packaged-executable-v1", "macos-reference-bundle-v1", "macos-arm64-native-bundle-v1"] \
			or typeof(digest) != TYPE_STRING:
		return {ok = false, error = "Invalid recorded solver identity."}
	if digest == "unavailable-export":
		if kind != "source-tree-v1": return {ok = false, error = "Invalid recorded solver identity."}
	elif digest.length() != 64 or not digest.is_valid_hex_number():
		return {ok = false, error = "Invalid recorded solver identity."}
	return {ok = true, kind = kind, sha256 = digest}


static func _experimental_native_macos_option(args: PackedStringArray) -> Dictionary:
	var seen := false
	var enabled := false
	for argument: String in args:
		var pair := argument.trim_prefix("--").split("=", true, 1)
		if pair[0] != "experimental-native-macos": continue
		if seen or not argument.begins_with("--") or pair.size() != 2 or pair[1] not in ["true", "false"]:
			return {ok = false, enabled = false, error = "--experimental-native-macos must occur once with true or false"}
		seen = true
		enabled = pair[1] == "true"
	return {ok = true, enabled = enabled, present = seen}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mac_option := _experimental_native_macos_option(args)
	if not mac_option.ok:
		printerr(mac_option.error)
		_completed = true
		quit(2)
		return
	for argument in args:
		var pair := argument.trim_prefix("--").split("=", true, 1)
		options[pair[0]] = pair[1] if pair.size() > 1 else true
	if mac_option.present and not options.has("replay"):
		printerr("--experimental-native-macos requires --replay")
		_completed = true
		quit(2)
		return
	_experimental_native_macos = mac_option.enabled
	_automatic_native_macos_allowed = not mac_option.present or mac_option.enabled
	call_deferred("_run")


func _run() -> void:
	for key in ["log", "csv", "report"]:
		if typeof(options.get(key)) != TYPE_STRING or str(options[key]).is_empty():
			_finish("Required: --log=<file.orfl> --csv=<new.csv> --report=<new.json> [--replay] [--candidate=<aircraft.json>]")
			return
	for key in ["csv", "report"]:
		if FileAccess.file_exists(options[key]):
			# Never replace reports, including with an error report.
			printerr("Output already exists: " + str(options[key]))
			_completed = true
			quit(1)
			return
	if ProjectSettings.globalize_path(options.csv).simplify_path().to_lower() == ProjectSettings.globalize_path(options.report).simplify_path().to_lower():
		printerr("CSV and report must have different output paths.")
		_completed = true
		quit(1)
		return
	if options.has("candidate") and (not options.has("replay") or typeof(options.candidate) != TYPE_STRING \
			or str(options.candidate).is_empty()):
		_finish("--candidate requires --replay and a JSON path.")
		return
	if options.has("recover") and options.has("replay"):
		_finish("Recovery exports diagnostics only; replay requires a complete file.")
		return
	var checked := inspect(str(options.log), options.has("recover"))
	if not checked.ok:
		_finish(checked.error)
		return
	var header: Dictionary = checked.header
	if header.has("flap_mix_contract"):
		report.control_profile = header.get("control_profile", {})
		report.flap_mix_contract = header.flap_mix_contract
	var recorded_backend: Dictionary = recorded_stage_backend(header).identity
	var identity_backend: String = str(recorded_backend.backend) if options.has("replay") and not options.has("candidate") \
			else REFERENCE_STAGE_BACKEND
	var current_identity := _current_replay_identity(identity_backend)
	var recorded_identity := recorded_replay_identity(header)
	var current_solver: String = current_identity.sha256
	# Export does not run a flight; compare to this tool's reference default until
	# replay selects and verifies an actual stage below.
	var current_backend := {backend = REFERENCE_STAGE_BACKEND}
	report.merge({source = str(options.log), source_sha256 = FileAccess.get_sha256(options.log),
		rows = checked.rows, first_tick = checked.first_tick, final_tick = checked.footer.final_tick,
		dt_s = header.dt_s, complete = checked.complete, recovery_reason = checked.get("recovery_reason", ""), metadata = header.metadata, events = checked.events,
		events_omitted = checked.get("events_omitted", 0),
		baseline_solver_sha256 = header.solver_sha256, current_solver_sha256 = current_solver,
		baseline_solver_identity_kind = recorded_identity.kind, current_solver_identity_kind = current_identity.kind,
		solver_changed = solver_changed(header.solver_sha256, current_solver, recorded_backend, current_backend,
			recorded_identity.kind, current_identity.kind),
		baseline_build = header.build, baseline_stage_backend = recorded_backend, current_stage_backend = current_backend,
		observer_usec = checked.footer.observer_usec, peak_buffer_rows = checked.footer.peak_buffer_rows}, true)
	var flight: Node = null
	if options.has("replay"):
		var prepared := prepare_replay(header, str(options.get("candidate", "")), _experimental_native_macos,
			_automatic_native_macos_allowed)
		if not prepared.ok:
			_finish(prepared.error)
			return
		flight = prepared.flight
		var active_backend: Dictionary = prepared.stage_backend
		report.current_stage_backend = active_backend
		report.solver_changed = solver_changed(header.solver_sha256, current_solver, recorded_backend, active_backend,
			recorded_identity.kind, current_identity.kind)
		report.mode = "candidate" if options.has("candidate") else "exact"
		report.candidate = str(options.get("candidate", ""))
		report.candidate_identity = flight.aircraft.get("input_identity", {})
		if prepared.has("servo_integration"):
			report.servo_integration = prepared.servo_integration.duplicate(true)
		report.comparison_method = "Open-loop: baseline body/internal initial state and post-conditioning input tape; candidate aircraft mass/inertia/configuration and current solver. Not a newly trimmed flight or pilot adaptation." if options.has("candidate") \
			else "Byte-exact comparison of every recorded numeric physics/air sample on the recorded solver."
	else:
		report.mode = "export"
	var csv := FileAccess.open(options.csv, FileAccess.WRITE)
	if csv == null:
		if flight != null: flight.free()
		_finish("Cannot create CSV output.")
		return
	csv.store_csv_line(columns(header.layout, header.metadata))
	var file := FileAccess.open(options.log, FileAccess.READ)
	file.seek(8)
	Log.read_packet(file) # already validated in the first pass
	var observer: RefCounted = Log.new(flight) if flight != null else null
	# TPD-15b: loaded only for a log with toy parachutes. An open-loop candidate flies elsewhere, so they are left out.
	var toys: RefCounted = null
	if flight != null and checked.events.any(func(event: Dictionary) -> bool: return event.kind.begins_with("toy_")):
		toys = load("res://accessories/parachute/toy_log.gd").Replay.new(checked.events, checked.get("events_omitted", 0))
		if options.has("candidate"):
			report.toys = {ok = false, error = "Toy parachutes are not repeated with a candidate airplane.", digests_compared = 0, backend = ""}
			toys = null
	var first := true
	var error := ""
	while file.get_position() < file.get_length():
		if not checked.complete and file.get_position() >= checked.prefix_end: break
		var packet := Log.read_packet(file)
		if not packet.ok:
			error = packet.error
			break
		if packet.value.kind == "footer": break
		for row: Dictionary in packet.value.rows:
			var output := row
			if flight != null and not first:
				if row.has("flap_mix_owner") and not flight.call("restore_input_mix_owner", row.flap_mix_owner):
					error = "Replay refused flap mix ownership at tick %d." % row.tick
					break
				for key: String in row.intervention:
					flight.sim.set(key, row.intervention[key].duplicate())
				flight.sim.inputs = row.inputs.duplicate()
				flight.sim.step()
				if not flight.sim.fault_reason.is_empty() or flight.sim.tick != row.tick:
					error = "Replay stopped at tick %d: %s" % [row.tick, flight.sim.fault_reason]
					break
				output = observer._sample(row.intervention)
				output.raw = row.raw
				output.sticks = row.sticks
			if flight != null and first:
				output = observer._sample({})
				output.raw = row.raw
				output.sticks = row.sticks
			if flight != null and not options.has("candidate"):
				error = disagreement(row, output)
				if not error.is_empty(): break
			if toys != null:
				toys.at(flight, row.tick)
				if toys.needed() and not toys.error.is_empty():
					error = "This flight carried toy parachutes with Realism and they could not be repeated: " + toys.error
					break
			if not header.layout.has("flap_mix"):
				output.erase("flap_mix")
				output.erase("flap_mix_owner")
			write_row(csv, output, float(header.dt_s), int(checked.first_tick))
			first = false
		if not error.is_empty(): break
	if csv.get_error() != OK:
		error = "CSV write failed; discard incomplete output."
	csv.close()
	file.close()
	if toys != null:
		report.toys = toys.report()
	if flight != null: flight.free()
	if error.is_empty() and FileAccess.get_sha256(options.log) != report.source_sha256:
		error = "Source changed during export/replay. Discard CSV."
	if error.is_empty() and options.has("replay") \
			and current_identity.kind in ["macos-reference-bundle-v1", "macos-arm64-native-bundle-v1"] \
			and _current_replay_identity(identity_backend) != current_identity:
		error = "Mac bundle changed during replay. Discard CSV."
	_finish(error)


## A complete preflight walks bounded packets before any flight or CSV is created.
static func inspect(path: String, recover := false) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null: return {ok = false, error = "Cannot open flight log."}
	if file.get_length() > Log.MAX_BYTES + Log.MAX_PACKET * 2 or file.get_buffer(8).get_string_from_ascii() != Log.MAGIC:
		return {ok = false, error = "Invalid flight-log magic or file size."}
	var packet := Log.read_packet(file)
	if not packet.ok: return packet
	var header: Dictionary = packet.value
	if header.get("kind") != "header" or header.get("format") != Log.FORMAT:
		return {ok = false, error = "Unsupported flight-log header."}
	for key in ["metadata", "checkpoint", "aircraft", "collision_world", "lake", "weather", "layout", "build"]:
		if not header.get(key) is Dictionary: return {ok = false, error = "Missing header dictionary: " + key}
	if header.has("rc_track") and not header.rc_track is Dictionary:
		return {ok = false, error = "Malformed header dictionary: rc_track"}
	var backend := recorded_stage_backend(header)
	if not backend.ok: return backend
	for key in ["engine", "solver_sha256", "aircraft_path", "ground_field_id", "shaft_integrator"]:
		if typeof(header.get(key)) != TYPE_STRING: return {ok = false, error = "Missing header string: " + key}
	var solver := recorded_replay_identity(header)
	if not solver.ok: return solver
	# GP-07c: logs recorded before the airframe friction table have no airframe_surfaces (soft ones are refused by the
	# contact-law identity anyway); a present one must be a flat table.
	if typeof(header.get("soft_hull_contacts")) != TYPE_BOOL or not header.get("ground_surfaces") is PackedFloat64Array \
			or not header.get("airframe_surfaces", PackedFloat64Array()) is PackedFloat64Array \
			or header.aircraft.get("ok") != true or not header.aircraft.get("model") is Dictionary:
		return {ok = false, error = "Invalid aircraft or environment header."}
	if typeof(header.get("dt_s")) != TYPE_FLOAT or not is_finite(header.dt_s) or header.dt_s <= 0.0 \
			or not header.checkpoint.get("simulation") is Dictionary:
		return {ok = false, error = "Invalid timestep or initial checkpoint."}
	var layout: Dictionary = header.layout
	var mix_error := flap_mix_contract_error(header)
	if not mix_error.is_empty(): return {ok = false, error = mix_error}
	for key in ["state", "loads", "inputs", "aux", "continuous", "modes"]:
		if typeof(layout.get(key)) != TYPE_INT or layout[key] < 0 or layout[key] > 4096:
			return {ok = false, error = "Invalid sample layout."}
	if layout.state != 13 or layout.loads != 6 or layout.inputs not in [4, 5, 6, 7] or layout.aux < 4 or layout.modes < 1:
		return {ok = false, error = "Unsupported sample layout."}
	var input_contract := input_names(layout, header.metadata)
	if not input_contract.ok:
		return input_contract
	var unpowered: bool = input_contract.names[3] == "reserved_zero"
	var model: Variant = header.aircraft.get("model")
	var propulsion: Variant = model.get("propulsion") if model is Dictionary else null
	if unpowered != (propulsion is Dictionary and propulsion.get("kind") == "absent"):
		return {ok = false, error = "Recorded command roles disagree with propulsion."}
	var snapshot: Dictionary = header.checkpoint.simulation
	var recorded_servo := recorded_servo_declaration(header)
	if not recorded_servo.ok: return recorded_servo
	if snapshot.get("dt") != header.dt_s:
		return {ok = false, error = "Header/checkpoint timestep disagreement."}
	if typeof(snapshot.get("tick")) != TYPE_INT or snapshot.tick < 0 or snapshot.tick > 9007199254740991:
		return {ok = false, error = "Invalid starting tick."}
	var next_tick: int = snapshot.tick
	var rows := 0
	var events: Array = []
	var events_omitted := 0
	var chain := Log.sha256(packet.digest)
	var prefix_end: int = file.get_position()
	while file.get_position() < file.get_length():
		packet = Log.read_packet(file)
		if not packet.ok:
			return _incomplete(header, rows, next_tick, events, prefix_end, packet.error, events_omitted) if recover and rows > 0 else packet
		var value: Dictionary = packet.value
		if value.get("kind") == "footer":
			if typeof(value.get("rows")) != TYPE_INT or typeof(value.get("final_tick")) != TYPE_INT \
					or value.get("rows") != rows or rows < 1 or value.get("final_tick") != next_tick - 1 \
					or value.get("chain_sha256") != chain.hex_encode() or file.get_position() != file.get_length() \
					or typeof(value.get("observer_usec")) != TYPE_INT or typeof(value.get("peak_buffer_rows")) != TYPE_INT:
				return {ok = false, error = "Invalid footer, missing/reordered blocks or trailing bytes."}
			return {ok = true, complete = true, header = header, footer = value, rows = rows, first_tick = snapshot.tick, events = events, events_omitted = events_omitted}
		if value.get("kind") != "block" or not value.get("rows") is Array or not value.get("events") is Array \
				or value.rows.size() > Log.CHUNK_TICKS or value.events.size() > Log.CHUNK_TICKS:
			return {ok = false, error = "Invalid bounded data block."}
		for row: Variant in value.rows:
			var why := validate_row(row, layout, next_tick, unpowered)
			if not why.is_empty(): return {ok = false, error = why}
			if rows == 0:
				if layout.has("flap_mix") and row.flap_mix_owner != header.checkpoint.get("flap_mix_owner", "simulator"):
					return {ok = false, error = "Initial mix owner disagrees with checkpoint."}
				if not snapshot.get("last_loads") is PackedFloat64Array or row.loads.to_byte_array() != snapshot.last_loads.to_byte_array():
					return {ok = false, error = "Initial loads disagree with checkpoint."}
				for key in ["state", "inputs", "aux", "continuous", "modes"]:
					# The kernel checkpoint omits an empty continuous block by format (restore reads absence as empty);
					# compare it as empty instead of rejecting a valid file (external audit A6 F5). Other keys are required.
					var expected: Variant = snapshot.get(key, PackedFloat64Array() if key == "continuous" else null)
					if expected == null or var_to_bytes(row[key]) != var_to_bytes(expected):
						return {ok = false, error = "Initial sample disagrees with checkpoint: " + key}
			next_tick += 1
			rows += 1
			if rows > Log.MAX_TICKS + 1: return {ok = false, error = "Too many flight samples."}
		for event: Variant in value.events:
			if not event is Dictionary or typeof(event.get("tick")) != TYPE_INT \
					or event.tick < snapshot.tick or event.tick > next_tick \
					or typeof(event.get("kind")) != TYPE_STRING or typeof(event.get("detail")) != TYPE_STRING:
				return {ok = false, error = "Invalid flight event."}
			# Report summaries are bounded even under an abusive event stream.
			if events.size() < 10000: events.append(event)
			else: events_omitted += 1
		chain = Log.sha256(chain + packet.digest)
		prefix_end = file.get_position()
	if recover and rows > 0:
		return _incomplete(header, rows, next_tick, events, prefix_end, "Missing footer.", events_omitted)
	return {ok = false, error = "Missing footer: interrupted or incomplete flight log; exact replay refused."}


static func _incomplete(header: Dictionary, rows: int, next_tick: int, events: Array, prefix_end: int, reason: String, events_omitted: int) -> Dictionary:
	return {ok = true, complete = false, recovery_reason = reason, prefix_end = prefix_end,
		header = header, rows = rows, first_tick = header.checkpoint.simulation.tick, events = events, events_omitted = events_omitted,
		footer = {final_tick = next_tick - 1, observer_usec = -1, peak_buffer_rows = -1}}


static func validate_row(row: Variant, layout: Dictionary, tick: int, unpowered := false) -> String:
	if not row is Dictionary or row.get("kind") != "sample" or typeof(row.get("tick")) != TYPE_INT or row.tick != tick:
		return "Nonconsecutive or malformed tick %d." % tick
	if layout.has("flap_mix"):
		if typeof(row.get("flap_mix_owner")) != TYPE_STRING or row.flap_mix_owner not in ["simulator", "transmitter"] \
				or not row.get("flap_mix") is PackedFloat64Array or row.flap_mix.size() != 3:
			return "Invalid flap mix sample at tick %d." % tick
		for number: float in row.flap_mix:
			if not is_finite(number): return "Nonfinite flap mix diagnostic."
	elif row.has("flap_mix_owner") or row.has("flap_mix"):
		return "Undeclared flap mix sample."
	# FUEL-06 logs add a "mass" block (layout.mass = 4); older logs have none.
	for key in ["state", "loads", "inputs", "aux", "continuous", "raw", "sticks", "air"] + (["mass"] if layout.has("mass") else []):
		var size: int = layout.get(key, 6 if key == "air" else 4)
		if not row.get(key) is PackedFloat64Array or row[key].size() != size:
			return "Invalid %s layout at tick %d." % [key, tick]
		for value: float in row[key]:
			if not is_finite(value): return "Nonfinite %s at tick %d." % [key, tick]
	if not row.get("modes") is PackedInt64Array or row.modes.size() != layout.modes or not row.get("intervention") is Dictionary:
		return "Invalid modes/intervention."
	if unpowered and (row.inputs[3] != 0.0 or row.aux[0] != 0.0 or row.modes[0] != 0 or not row.continuous.is_empty()):
		return "Nonzero drive state in unpowered recording at tick %d." % tick
	for key: Variant in row.intervention:
		if key not in ["state", "previous", "aux", "continuous", "modes"]:
			return "Unknown intervention field."
		var data: Variant = row.intervention[key]
		var size: int = layout.state if key == "previous" else layout[key]
		if typeof(data) != (TYPE_PACKED_INT64_ARRAY if key == "modes" else TYPE_PACKED_FLOAT64_ARRAY) or data.size() != size:
			return "Invalid intervention array."
		if unpowered and key in ["aux", "modes"] and data[0] != 0:
			return "Nonzero unpowered intervention."
		if key != "modes":
			for number: float in data:
				if not is_finite(number): return "Nonfinite intervention."
	return ""


## Qualified Mac replay may use only the same bounded stock selection
## recorded by Main. The live native loader still checks the marker's exact start.
static func _automatic_macos_replay_selection(header: Dictionary) -> Dictionary:
	var metadata: Variant = header.get("metadata")
	var aircraft: Variant = header.get("aircraft")
	var path: Variant = header.get("aircraft_path")
	if not metadata is Dictionary or not aircraft is Dictionary or not aircraft.get("ok", false) \
			or not aircraft.get("model") is Dictionary or typeof(path) != TYPE_STRING \
			or not str(path).begins_with("res://data/aircraft/") or not FileAccess.file_exists(path):
		return {ok = false, error = "Automatic Mac replay requires the recorded stock aircraft and launch metadata."}
	var choice: Variant = metadata.get("selected_start_choice")
	var trim: Variant = metadata.get("launch_trim_throttle")
	var id: Variant = aircraft.model.get("id")
	if typeof(choice) != TYPE_STRING or choice not in ["airborne", "airborne_half_power", "runway", "hand_launch"] \
			or typeof(trim) != TYPE_STRING or not trim.is_valid_float() or float(trim) != 0.5 \
			or typeof(id) != TYPE_STRING or id.is_empty():
		return {ok = false, error = "Automatic Mac replay requires a recorded stock start and 0.5 trim."}
	var stock: Dictionary = Data.load_file(path)
	if not stock.get("ok", false) or var_to_bytes(stock) != var_to_bytes(aircraft):
		return {ok = false, error = "Recorded aircraft differs from the current stock input."}
	return {ok = true, aircraft_id = id, start_choice = choice}


## This only chooses a route; NativeStage still verifies the actual marker,
## package readers, enabled gate, stock context and loaded identity.
static func _macos_native_replay_route(os_name: String, architecture: String, template_release: bool,
		candidate: String, kind: String, backend: String) -> bool:
	if os_name != "macOS" or architecture != "arm64" or not candidate.is_empty() \
			or backend != NATIVE_STAGE_BACKEND: return false
	return kind == ("macos-arm64-native-bundle-v1" if template_release else "source-tree-v1")


static func prepare_replay(header: Dictionary, candidate := "", experimental_native_macos := false,
		automatic_native_macos_allowed := true) -> Dictionary:
	var mix_error := flap_mix_contract_error(header)
	if not mix_error.is_empty(): return {ok = false, error = mix_error}
	var recorded_backend := recorded_stage_backend(header)
	if not recorded_backend.ok: return recorded_backend
	var recorded_servo := recorded_servo_declaration(header)
	if not recorded_servo.ok: return recorded_servo
	if recorded_servo.declared and not candidate.is_empty():
		return {ok = false, error = "Candidate replay of a servo checkpoint is not supported."}
	var recorded_identity := recorded_replay_identity(header)
	if not recorded_identity.ok: return recorded_identity
	if header.engine != Engine.get_version_info().string:
		return {ok = false, error = "Engine version differs; use the recorded engine."}
	var identity_backend: String = str(recorded_backend.identity.backend) if candidate.is_empty() else REFERENCE_STAGE_BACKEND
	var current_identity := _current_replay_identity(identity_backend)
	if recorded_identity.sha256 == "unavailable-export" or current_identity.sha256 == "unavailable-export" \
			or current_identity.kind not in ["source-tree-v1", "packaged-executable-v1", "macos-reference-bundle-v1", "macos-arm64-native-bundle-v1"] \
			or current_identity.sha256.length() != 64 or not current_identity.sha256.is_valid_hex_number():
		return {ok = false, error = "Solver fingerprint unavailable. Replay requires the recorded and current verified source or package."}
	if candidate.is_empty() and (recorded_identity.kind != current_identity.kind \
			or recorded_identity.sha256 != current_identity.sha256):
		return {ok = false, error = "Solver identity differs. Exact replay refused; use explicit --candidate for an experiment."}
	if candidate.is_empty() and recorded_identity.kind == "macos-arm64-native-bundle-v1" \
			and current_identity.get("stage_backend", {}) != recorded_backend.identity:
		return {ok = false, error = "Mac package backend differs from the recorded backend; exact replay refused."}
	if absf(header.dt_s - 1.0 / Engine.physics_ticks_per_second) > 1e-15:
		return {ok = false, error = "Physics tick rate differs."}
	var aircraft: Dictionary = header.aircraft if candidate.is_empty() else Data.load_file(candidate)
	if not aircraft.get("ok", false): return {ok = false, error = "Candidate aircraft data invalid."}
	var mac_native: bool = _macos_native_replay_route(OS.get_name(), Engine.get_architecture_name(),
		OS.has_feature("template_release"), candidate, recorded_identity.kind, recorded_backend.identity.backend)
	if mac_native and not experimental_native_macos and not automatic_native_macos_allowed:
		return {ok = false, error = "Automatic Mac native replay was explicitly disabled."}
	var automatic_macos: bool = mac_native and not experimental_native_macos
	var selection := {}
	if automatic_macos:
		selection = _automatic_macos_replay_selection(header)
		if not selection.ok: return selection
	var flight := Flight.new()
	# This tool can be rebound to older FlightSession sources. Do not require a
	# new property on that route unless the caller explicitly opts in.
	if experimental_native_macos:
		var supports_opt_in := false
		for property: Dictionary in flight.get_property_list():
			if str(property.get("name", "")) == "experimental_native_macos":
				supports_opt_in = true
				break
		if not supports_opt_in:
			flight.free()
			return {ok = false, error = "Selected solver does not support experimental Mac native admission."}
		flight.set("experimental_native_macos", true)
		var admitted: Variant = flight.get("experimental_native_macos")
		if typeof(admitted) != TYPE_BOOL or not admitted:
			flight.free()
			return {ok = false, error = "Selected solver refused experimental Mac native admission."}
	if automatic_macos:
		var supports_automatic := false
		for property: Dictionary in flight.get_property_list():
			if str(property.get("name", "")) == "automatic_native_macos":
				supports_automatic = true
				break
		if not supports_automatic:
			flight.free()
			return {ok = false, error = "Selected solver does not support qualified Mac native admission."}
		flight.set("automatic_native_macos", true)
		if flight.get("automatic_native_macos") != true:
			flight.free()
			return {ok = false, error = "Selected solver refused qualified Mac native admission."}
		flight.start_choice = selection.start_choice
		flight.trim_throttle = 0.5
	if header.has("flap_mix_contract") and not flight.has_method("restore_input_mix_owner"):
		flight.free()
		return {ok = false, error = "Selected solver does not support recorded flap mix ownership."}
	var requested_backend: String = str(recorded_backend.identity.backend) if candidate.is_empty() else REFERENCE_STAGE_BACKEND
	if flight.has_method("setup_stage_backend"):
		if not flight.call("setup_stage_backend", requested_backend):
			flight.free()
			return {ok = false, error = "Recorded stage backend could not be selected."}
	elif requested_backend != REFERENCE_STAGE_BACKEND:
		flight.free()
		return {ok = false, error = "This solver cannot select the recorded native stage backend."}
	flight.input_enabled = false
	flight.crash_auto_restart = false
	flight.soft_hull_contacts = header.soft_hull_contacts
	if automatic_macos:
		# Use live stock data, not the frozen replay payload: the automatic domain
		# independently checks the stock file, model, field and exact start hash.
		flight.setup(header.aircraft_path, selection.aircraft_id)
	else:
		flight.setup(header.aircraft_path, "", aircraft)
	var ready := true
	if automatic_macos:
		var loader: Script = load("res://data/field_loader.gd")
		var field: Variant = loader.call("load_from") if loader != null and loader.has_method("load_from") else null
		ready = flight.aircraft.get("ok", false) and var_to_bytes(flight.aircraft) == var_to_bytes(aircraft) \
			and flight.shaft_integrator() == header.shaft_integrator and field is Dictionary \
			and field.get("ok", false) and flight.set_field(field.field)
		if ready:
			ready = flight.ground_field_id == header.ground_field_id \
				and var_to_bytes(flight.ground_surfaces) == var_to_bytes(header.ground_surfaces) \
				and var_to_bytes(flight.get("airframe_surfaces")) == var_to_bytes(header.get("airframe_surfaces", PackedFloat64Array()))
	else:
		flight.ground_surfaces = header.ground_surfaces.duplicate()
		# GP-07c: keep the historical reader compatible with older solver sources.
		flight.set("airframe_surfaces", header.get("airframe_surfaces", PackedFloat64Array()))
		flight.ground_field_id = header.ground_field_id
		ready = flight.setup_shaft_integrator(header.shaft_integrator)
	if ready:
		ready = flight.setup_weather(header.weather) and flight.set_collision_world(header.collision_world) \
			and flight.set_lake_context(header.lake)
	if automatic_macos and not ready:
		flight.free()
		return {ok = false, error = "Recorded Mac flight differs from the qualified stock configuration."}
	# RC-TRACK: by name, like airframe_surfaces; a recorded circuit needs a solver that can install it.
	if ready and header.has("rc_track"):
		ready = flight.has_method("set_rc_track") and flight.call("set_rc_track", header.rc_track)
	flight.reset()
	var active_backend: Variant = _session_stage_backend(flight)
	var expected_backend: Dictionary = recorded_backend.identity if candidate.is_empty() else {backend = REFERENCE_STAGE_BACKEND}
	if not _valid_stage_backend(active_backend) or active_backend != expected_backend:
		flight.free()
		return {ok = false, error = "Selected stage backend does not match the recorded or requested identity."}
	var checkpoint: Dictionary = header.checkpoint.duplicate(true)
	if not candidate.is_empty():
		if header.has("flap_mix_contract") and not flight.call("restore_input_mix_owner", str(checkpoint.get("flap_mix_owner", "simulator"))):
			flight.free()
			return {ok = false, error = "Candidate cannot retain recorded flap mix ownership."}
		if checkpoint.get("format") == STAGE_CHECKPOINT_FORMAT:
			checkpoint.format = checkpoint.stage_physics_format
			checkpoint.erase("stage_physics_format")
			checkpoint.erase("stage_backend")
		var candidate_checkpoint: Dictionary = flight.checkpoint()
		if candidate_checkpoint.is_empty(): ready = false
		else:
			# Open-loop counterfactual: identical body/internal initial state, candidate mass/configuration.
			# Existing restore validates laws, wheel identities, typed layouts and admissibility.
			checkpoint.configuration = candidate_checkpoint.configuration
			# D8b-R2d-R1 changes only force coefficients, not the wake unit or state
			# layout. This explicit candidate-only experiment can retain the complete
			# v3 initial state under v4. Exact replay and live restore still reject v3.
			if checkpoint.get("aero_loads_law") == "section-plane-source-weighted-wake-velocity-v3" \
					and candidate_checkpoint.get("aero_loads_law") == "section-plane-source-weighted-wake-velocity-v4" \
					and checkpoint.get("wake_state_unit") == candidate_checkpoint.get("wake_state_unit"):
				checkpoint.aero_loads_law = candidate_checkpoint.aero_loads_law
			for key in ["mass", "inertia", "gravity"]:
				checkpoint.simulation[key] = candidate_checkpoint.simulation[key]
			# wheel_profiles.json gains rows when other aircraft are added. Adopt the candidate's file identity,
			# but keep the recorded canonical profile of this aircraft (wheel_profile_sha256), which restore checks.
			if checkpoint.has("wheel_profile_input_sha256") and candidate_checkpoint.has("wheel_profile_input_sha256"):
				checkpoint.wheel_profile_input_sha256 = candidate_checkpoint.wheel_profile_input_sha256
	if not ready or not flight.restore_checkpoint(checkpoint):
		flight.free()
		return {ok = false, error = "Recorded configuration/checkpoint is incompatible with the selected aircraft or solver."}
	if _session_stage_backend(flight) != expected_backend:
		flight.free()
		return {ok = false, error = "Stage backend changed while restoring the checkpoint."}
	if candidate.is_empty() and recorded_identity.kind == "macos-arm64-native-bundle-v1":
		var installed_identity := _current_replay_identity(NATIVE_STAGE_BACKEND, true)
		if installed_identity != current_identity or installed_identity.get("stage_backend", {}) != expected_backend:
			flight.free()
			return {ok = false, error = "Mac package differs from the installed stage; exact replay refused."}
	var recorded := input_names(header.layout, header.metadata)
	var installed := input_names({inputs = flight.sim.inputs.size()}, flight.trace_meta())
	if not recorded.ok or not installed.ok or recorded.names != installed.names:
		flight.free()
		return {ok = false, error = "Recorded input roles differ from the selected aircraft; replay refused."}
	var installed_servo := {}
	if recorded_servo.declared:
		if not flight.has_method("servo_reference_selected") or flight.call("servo_reference_selected") != true:
			flight.free()
			return {ok = false, error = "Servo replay did not explicitly select the reference stage."}
		var actual_header := {metadata = flight.trace_meta(), checkpoint = flight.checkpoint(),
			aircraft = flight.aircraft, layout = header.layout, stage_backend = _session_stage_backend(flight)}
		installed_servo = recorded_servo_declaration(actual_header)
		if not installed_servo.ok or not installed_servo.declared \
				or installed_servo.declaration != recorded_servo.declaration:
			flight.free()
			return {ok = false, error = "Installed servo law differs from the recorded declaration."}
	var prepared := {ok = true, flight = flight, stage_backend = expected_backend.duplicate(true)}
	if recorded_servo.declared:
		prepared.servo_integration = {recorded = recorded_servo.declaration.duplicate(true),
			replay = installed_servo.declaration.duplicate(true), checkpoint_migration = "none"}
	return prepared


static func disagreement(expected: Dictionary, actual: Dictionary) -> String:
	if expected.has("flap_mix_owner") and (expected.flap_mix_owner != actual.get("flap_mix_owner") \
			or not actual.get("flap_mix") is PackedFloat64Array \
			or expected.flap_mix.to_byte_array() != actual.flap_mix.to_byte_array()):
		return "Flap mix replay divergence at tick %d." % expected.tick
	for key in ["state", "loads", "inputs", "aux", "continuous", "modes", "air"] + (["mass"] if expected.has("mass") else []):
		if not actual.has(key) or expected[key].to_byte_array() != actual[key].to_byte_array():
			return "First exact replay divergence at tick %d in %s; no equivalence claimed." % [expected.tick, key]
	return ""


## GP-12: an input width does not identify its roles. Historical logs without
## input_layout retain their original 4/5/6/7-column interpretation. A declared
## layout is authoritative only after validation; never silently relabel it.
## The versioned fixed-brake branch is reader support, not aircraft admission.
const FIXED_BRAKE_INPUT_LAW := "fixed-gear-shared-wheel-brake-input-v1"


static func flap_mix_contract_error(header: Dictionary) -> String:
	var declared: bool = header.has("flap_mix_contract")
	var layout: Variant = header.get("layout")
	var checkpoint: Variant = header.get("checkpoint")
	if not layout is Dictionary or not checkpoint is Dictionary:
		return "Missing mix layout/checkpoint."
	if not declared:
		return "Undeclared flap mix contract." if layout.has("flap_mix") or checkpoint.has("flap_mix_owner") \
			or checkpoint.has("flap_mix_contract") else ""
	if typeof(header.flap_mix_contract) != TYPE_STRING or header.flap_mix_contract != FLAP_MIX_CONTRACT \
			or typeof(layout.get("flap_mix")) != TYPE_INT or layout.flap_mix != 3:
		return "Invalid flap mix contract/layout."
	var roles := input_names(layout, header.get("metadata", {}))
	if not roles.ok or not roles.names.has("flaps"):
		return "Flap mix contract requires recorded flap input."
	var owner: Variant = checkpoint.get("flap_mix_owner", "simulator")
	if typeof(owner) != TYPE_STRING or owner not in ["simulator", "transmitter"]:
		return "Invalid checkpoint mix owner."
	if checkpoint.has("flap_mix_owner") or checkpoint.has("flap_mix_contract"):
		if owner != "transmitter" or checkpoint.get("flap_mix_contract") != FLAP_MIX_CONTRACT:
			return "Invalid transmitter checkpoint mix contract."
	return ""


static func input_names(layout: Dictionary, metadata: Dictionary = {}) -> Dictionary:
	var width: Variant = layout.get("inputs")
	if typeof(width) != TYPE_INT or width not in [4, 5, 6, 7]:
		return {ok = false, error = "Unsupported recorded input width."}
	var expected := PackedStringArray(["roll", "pitch", "yaw", "throttle"])
	if metadata.get("propulsion_model") == ABSENT_LAW:
		if width != 4 or layout.get("continuous", 0) != 0 or not metadata.has("input_layout") \
				or metadata.get("aux_layout") != JSON.stringify(ABSENT_AUX):
			return {ok = false, error = "Invalid unpowered recording layout."}
		expected[3] = "reserved_zero"
	var fixed_brake: bool = metadata.has("fixed_brake_input_law") or metadata.has("wheel_brake_input_index")
	if fixed_brake:
		if typeof(metadata.get("fixed_brake_input_law")) != TYPE_STRING \
				or metadata.fixed_brake_input_law != FIXED_BRAKE_INPUT_LAW \
				or typeof(metadata.get("wheel_brake_input_index")) != TYPE_INT \
				or metadata.wheel_brake_input_index != 4 or width not in [5, 6] \
				or not metadata.has("input_layout"):
			return {ok = false, error = "Invalid fixed-gear brake input contract."}
		for key: String in ["gear_law", "gear_aux_index", "gear_trace_schema", "recording_start_gear"]:
			if metadata.has(key):
				return {ok = false, error = "Conflicting fixed-brake and retractable gear input contracts."}
		expected.append("wheel_brake")
		if width == 6:
			expected.append("flaps")
	else:
		if width in [6, 7]:
			expected.append_array(PackedStringArray(["gear_down", "wheel_brake"]))
		if width in [5, 7]:
			expected.append("flaps")
	for key: String in ["gear_law", "gear_aux_index", "gear_trace_schema", "recording_start_gear"]:
		if metadata.has(key) and not expected.has("gear_down"):
			return {ok = false, error = "Gear metadata disagrees with recorded input roles."}
	for key: String in ["flap_law", "flap_aux_index", "flap_input_index", "flap_trace_schema", "flap_max_angle_deg", "recording_start_flap"]:
		if metadata.has(key) and not expected.has("flaps"):
			return {ok = false, error = "Flap metadata disagrees with recorded input roles."}
	if metadata.has("flap_input_index") and (typeof(metadata.flap_input_index) != TYPE_INT \
			or metadata.flap_input_index != expected.find("flaps")):
		return {ok = false, error = "Flap input index disagrees with recorded input roles."}
	if metadata.has("input_layout"):
		var raw: Variant = metadata.input_layout
		if typeof(raw) != TYPE_STRING or raw.length() > 256:
			return {ok = false, error = "Invalid recorded input layout encoding."}
		var parser := JSON.new()
		if parser.parse(raw) != OK:
			return {ok = false, error = "Invalid recorded input layout JSON."}
		var decoded: Variant = parser.data
		if not decoded is Array or decoded.size() != expected.size():
			return {ok = false, error = "Recorded input layout width disagrees with its contract."}
		for i in expected.size():
			if typeof(decoded[i]) != TYPE_STRING or decoded[i] != expected[i]:
				return {ok = false, error = "Unsupported or conflicting recorded input roles."}
	return {ok = true, names = expected}


static func columns(layout: Dictionary, metadata: Dictionary = {}) -> PackedStringArray:
	var contract := input_names(layout, metadata)
	if not contract.ok:
		return PackedStringArray()
	var result := PackedStringArray(["tick", "t_s", "loads_t_s"])
	result.append_array(PackedStringArray(RB.STATE_LAYOUT))
	result.append_array(PackedStringArray(["Fx_N", "Fy_N", "Fz_N", "Mx_Nm", "My_Nm", "Mz_Nm"]))
	for role: String in contract.names:
		result.append("cmd_" + role)
	var unpowered: bool = contract.names[3] == "reserved_zero"
	result.append_array(PackedStringArray(ABSENT_AUX if unpowered else ["engine_rpm", "srv_roll", "srv_pitch", "srv_yaw"]))
	for i in range(4, layout.aux): result.append("aux_%d" % i)
	for i in layout.continuous: result.append("continuous_%d" % i)
	for prefix in ["raw", "stick"]:
		for axis in contract.names.slice(0, 4): result.append(prefix + "_" + axis)
	result.append_array(PackedStringArray(["tas_mps", "alpha_rad", "beta_rad", "wind_north_mps", "wind_east_mps", "wind_down_mps"]))
	if layout.has("mass"):
		result.append_array(PackedStringArray(["mass_kg", "cg_offset_x_m", "cg_offset_y_m", "cg_offset_z_m"]))
	for i in layout.modes: result.append("mode_%d" % i)
	if layout.has("flap_mix"):
		result.append_array(PackedStringArray(["flap_mix_owner", "flap_mix_pitch_offset", "flap_mix_pitch_target", "elevator_actual_deg"]))
	return result


static func write_row(file: FileAccess, row: Dictionary, dt: float, _first_tick: int) -> void:
	var values := PackedStringArray([str(row.tick), JSON.stringify(row.tick * dt, "", false, true),
		JSON.stringify(maxi(0, row.tick - 1) * dt, "", false, true)])
	for key in ["state", "loads", "inputs", "aux", "continuous", "raw", "sticks", "air"] + (["mass"] if row.has("mass") else []):
		for value: float in row[key]: values.append(JSON.stringify(value, "", false, true))
	for mode: int in row.modes: values.append(str(mode))
	if row.has("flap_mix"):
		values.append(row.flap_mix_owner)
		for value: float in row.flap_mix: values.append(JSON.stringify(value, "", false, true))
	file.store_csv_line(values)


static func write_report_file(path: String, encoded: String) -> Error:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		var open_error: Error = FileAccess.get_open_error()
		return open_error if open_error != OK else ERR_FILE_CANT_OPEN
	var stored: bool = file.store_string(encoded)
	file.flush()
	var write_error: Error = file.get_error()
	file.close()
	if not stored and write_error == OK:
		write_error = ERR_FILE_CANT_WRITE
	return write_error


func _finish(error: String) -> void:
	report.error = error
	report.status = "ok" if error.is_empty() else "error"
	if typeof(options.get("report")) == TYPE_STRING and not FileAccess.file_exists(options.report):
		var encoded: String = JSON.stringify(report, "\t", true, true) + "\n"
		var write_error: Error = write_report_file(str(options.report), encoded)
		if write_error != OK:
			error = "Cannot write report %s: %s (error %d)." % [str(options.report), error_string(write_error), write_error]
			report.error = error
			report.status = "error"
	if not error.is_empty(): printerr(error)
	else: print("Flight log %s: %d rows verified." % [report.mode, report.rows])
	_completed = true
	quit(0 if error.is_empty() else 1)

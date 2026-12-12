## AFC-00-R1: complete callback timing and bitwise trace fingerprints.
## Production manager, agent, session and Simulation methods run unchanged. The probe
## wraps manager signal callbacks and delegates agent methods through timed proxies.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Pilot := preload("res://ai/companions/pilot.gd")
const Manager := preload("res://ai/companions/manager.gd")
const Config := preload("res://ai/companions/config.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const Scenery := preload("res://scenery/scenery.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")

const WARMUP_TICKS := 240
const MEASURED_TICKS := 2400
const TOTAL_TICKS := WARMUP_TICKS + MEASURED_TICKS
const COUNTS := [0, 1, 2, 3]

# Installed only in the two planning experiment arms, after fleet admission.
class PlanningPilot extends RefCounted:
	var owner_pilot: RefCounted
	var private_pilot: RefCounted
	var memory_owner: RefCounted
	var packet: Dictionary
	var elapsed_usec := 0
	var calls := 0

	func command(observation: Dictionary, tick: int, traffic: Array) -> Dictionary:
		var started := Time.get_ticks_usec()
		if private_pilot == null:
			packet = owner_pilot.command(observation, tick, traffic)
		else:
			# Traffic includes this slot's observation at slot + 1. Copy once,
			# preserving that relationship and the production traversal order.
			var copied := traffic.duplicate(true)
			var restored: Dictionary = private_pilot.restore_state(owner_pilot.snapshot_state())
			if not restored.ok:
				return restored
			packet = private_pilot.command(copied[owner_pilot._slot + 1], tick, copied)
			var installed: Dictionary = owner_pilot.restore_state(private_pilot.snapshot_state())
			if not installed.ok:
				return installed
		elapsed_usec = Time.get_ticks_usec() - started
		calls += 1
		return packet


class TimedAgent extends Node:
	var target: Node
	var reporter: Object
	var session: Node:
		get:
			return target.session
	var failure: String:
		get:
			return target.failure
		set(value):
			target.failure = value

	func observation() -> Dictionary:
		reporter.record_observation_call()
		var started := Time.get_ticks_usec()
		var result: Dictionary = target.observation()
		reporter.record_bucket("ai_observation_usec", Time.get_ticks_usec() - started)
		return result

	func needs_command(tick: int) -> bool:
		return target.needs_command(tick)

	func prepare(snapshot: Dictionary, tick: int, traffic: Array) -> bool:
		var started := Time.get_ticks_usec()
		var result: bool = target.prepare(snapshot, tick, traffic)
		reporter.record_bucket("ai_plan_prepare_usec", Time.get_ticks_usec() - started)
		return result

	func advance() -> bool:
		var started := Time.get_ticks_usec()
		var result: bool = target.advance()
		reporter.record_bucket("ai_stepping_usec", Time.get_ticks_usec() - started)
		return result


var _fleet: Node
var _manager_before_usec := 0
var _manager_after_usec := 0
var _counting_measurement := false
var _observation_calls_measured := 0
var _active_buckets: Dictionary = {}
var _player_backend := "native"
var _experimental_native_macos := false
var _planning_arm := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var output := ""
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			output = argument.trim_prefix("--out=")
		elif argument.begins_with("--planning-arm="):
			_planning_arm = argument.trim_prefix("--planning-arm=")
			if _planning_arm not in ["serial", "detached-inline", "batch-inline", "one-worker", "two-workers"]:
				printerr("Unknown planning arm.")
				quit(2)
				return
		elif argument == "--experimental-native-macos":
			_experimental_native_macos = true
		elif argument.begins_with("--player-backend="):
			_player_backend = argument.trim_prefix("--player-backend=")
	if _player_backend not in ["native", "gdscript_reference"]:
		printerr("Use --player-backend=native or --player-backend=gdscript_reference.")
		quit(2)
		return
	if output.is_empty() or FileAccess.file_exists(output):
		printerr("Supply --out=<new JSON file>.")
		quit(2)
		return

	var source_before := _source_hashes()
	var scenery_options := Scenery.options()
	var field_result: Dictionary = FieldLoader.load_from()
	var collision: Dictionary = CollisionSetup.build(field_result.field) if field_result.ok else {}
	var lake: Dictionary = LakeLoader.load_from(LakeLoader.DEFAULT_PATH)
	if not field_result.ok or not collision.get("ok", false) or not lake.ok:
		printerr("Field/collision/lake fixture failed.")
		quit(1)
		return

	var rows: Array = []
	var complete := true
	for count_value: int in COUNTS:
		var row: Dictionary = _run_case(count_value, field_result.field, collision.world, lake.lake)
		rows.append(row)
		complete = complete and bool(row.get("complete", false))
	var source_after := _source_hashes()
	var sources_match := source_after == source_before
	complete = complete and sources_match and not source_before.values().has("missing") and not source_before.values().has("")
	var report := {
		format = "openrc-companions-performance v2",
		complete = complete,
		engine = Engine.get_version_info().string,
		player_backend_requested = _player_backend,
		experimental_native_macos = _experimental_native_macos,
		planning_arm = _planning_arm,
		probe_sha256 = FileAccess.get_sha256(get_script().resource_path),
		processor = OS.get_processor_name(),
		physics_hz = Engine.physics_ticks_per_second,
		warmup_ticks = WARMUP_TICKS,
		measured_ticks = MEASURED_TICKS,
		cases = rows,
		source_sha256 = source_before,
		source_sha256_after = source_after,
		sources_match = sources_match,
		scenery_options = scenery_options,
		collision_world_identity = collision.world.identity,
		scope = "Headless player with Club collision and lake context. An enabled fleet uses production manager and agent callbacks. Tick phases follow observed planning batches. World publication is part of fleet callback time. Per-actor hashes cover every measured accepted tick.",
		note = "Local shared-host software timing, not target-hardware qualification, rendered-frame pacing, 60 fps evidence, or physical validation. Timed agent proxies and callback wrappers add small measurement overhead; production method bodies and call ordering are unchanged."
	}
	var file := FileAccess.open(output, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write report: " + output)
		quit(1)
		return
	file.store_string(JSON.stringify(report, "\t"))
	file.close()
	print(JSON.stringify(report))
	if complete:
		print("AFC PERFORMANCE PROFILE COMPLETE")
	else:
		printerr("AFC performance profile incomplete: ", output)
	quit(0 if complete else 1)


func _run_case(count: int, field: Dictionary, collision_world: Dictionary, lake: Dictionary) -> Dictionary:
	_observation_calls_measured = 0
	var player := Flight.new()
	player.input_enabled = false
	player.crash_auto_restart = false
	player.experimental_native_macos = _experimental_native_macos
	player.setup_stage_backend(_player_backend)
	player.setup(Catalog.entry(Catalog.DEFAULT_ID).data, Catalog.DEFAULT_ID)
	if not player.set_field(field) or not player.set_collision_world(collision_world) or not player.set_lake_context(lake):
		player.free()
		return {count = count, complete = false, failure = "Player environment setup failed."}
	player.reset()
	var player_stage: Dictionary = player.stage_backend_status()
	if player_stage.identity.get("backend") != _player_backend:
		player.free()
		return {count = count, complete = false, failure = "Player backend unavailable.", player_stage = player_stage}

	_fleet = Manager.new()
	var config: Dictionary = Config.defaults()
	config.enabled = count > 0
	config.count = count
	config.seed = 20261020
	# Main leaves both tick signals disconnected when companions are off.
	if count > 0:
		var prepared: Dictionary = _fleet.configure(player, field, "club_field", config, false, false)
		if not prepared.ok or _fleet.agents.size() != count:
			_fleet.free()
			player.free()
			return {count = count, complete = false, failure = "Fleet admission: " + str(prepared.errors), player_stage = player_stage}
		_fleet.set_detailed_timing(true)

	var batch: RefCounted
	if count > 0 and _planning_arm in ["batch-inline", "one-worker", "two-workers"]:
		var batch_script: Script = load(get_script().resource_path.get_base_dir().path_join("planning_batch.gd"))
		batch = batch_script.new()
		if not batch.install(_fleet.agents, config.seed, field, _planning_arm):
			_fleet.free()
			player.free()
			return {count = count, complete = false, failure = "Batch configuration failed."}

	var original_agents: Array[Node] = []
	var timed_agents: Array[Node] = []
	var agent_stages: Array[Dictionary] = []
	var planners: Array[PlanningPilot] = []
	var decision_hash := HashingContext.new()
	decision_hash.start(HashingContext.HASH_SHA256)
	for raw_agent: Node in _fleet.agents:
		if not _planning_arm.is_empty():
			var planner := PlanningPilot.new()
			planner.owner_pilot = raw_agent.pilot
			planner.memory_owner = raw_agent.pilot if batch == null else raw_agent.pilot.owner_pilot
			if _planning_arm == "detached-inline":
				planner.private_pilot = Pilot.new()
				if not planner.private_pilot.configure(raw_agent.slot_id, count, config.seed,
						raw_agent._accepted_trim, field):
					_fleet.free()
					player.free()
					for allocated: Node in timed_agents:
						allocated.free()
					return {count = count, complete = false, failure = "Private pilot configuration failed."}
			raw_agent.pilot = planner
			planners.append(planner)
		agent_stages.append(raw_agent.session.stage_backend_status())
		original_agents.append(raw_agent)
		var proxy := TimedAgent.new()
		proxy.target = raw_agent
		proxy.reporter = self
		proxy.name = raw_agent.name
		timed_agents.append(proxy)
	_fleet.agents = timed_agents

	var before_callable := Callable(_fleet, "_before_step")
	var after_callable := Callable(_fleet, "_after_step")
	var wrapped_before := Callable(self, "_profile_before_step")
	var wrapped_after := Callable(self, "_profile_after_step")
	if player.sim.before_step.is_connected(before_callable):
		player.sim.before_step.disconnect(before_callable)
	if player.sim.stepped.is_connected(after_callable):
		player.sim.stepped.disconnect(after_callable)
	if count > 0:
		player.sim.before_step.connect(wrapped_before)
		player.sim.stepped.connect(wrapped_after)

	var bucket_names := ["complete_callback_usec", "player_session_guard_usec", "player_solver_usec",
		"ai_observation_usec", "ai_plan_prepare_usec", "ai_stepping_usec", "manager_overhead_usec",
		"manager_before_usec", "manager_after_usec"]
	var samples: Dictionary = {}
	var phase_samples: Dictionary = {}
	for bucket_name: String in bucket_names:
		samples[bucket_name] = []
	var envelope_samples: Array[int] = []
	var shim_samples: Array[int] = []
	var hashes := _new_hashes(count)
	var failure := ""
	var finished_total := 0
	var finished_measured := 0
	for tick in TOTAL_TICKS:
		_counting_measurement = tick >= WARMUP_TICKS
		var previous_observations := _observation_calls_measured
		for planner: PlanningPilot in planners:
			planner.calls = 0
		_active_buckets = {}
		_manager_before_usec = 0
		_manager_after_usec = 0
		var complete_started := Time.get_ticks_usec()
		var session_started := Time.get_ticks_usec()
		player._physics_process(player.sim.dt())
		var session_usec := Time.get_ticks_usec() - session_started
		var sim_started := Time.get_ticks_usec()
		player.sim._physics_process(player.sim.dt())
		var sim_callback_usec := Time.get_ticks_usec() - sim_started
		var complete_callback_usec := session_usec + sim_callback_usec
		var profiler_envelope_usec := Time.get_ticks_usec() - complete_started
		var profiler_shim_usec := profiler_envelope_usec - complete_callback_usec

		if player.sim.tick != tick + 1 or not player.sim.fault_reason.is_empty() or not player.crash.is_empty():
			failure = "Player stopped at tick %d: %s %s" % [tick, player.sim.fault_reason, str(player.crash)]
			break
		for agent: Node in original_agents:
			if agent.session.sim.tick != tick + 1 or not agent.failure.is_empty() or not agent.session.sim.fault_reason.is_empty() or not agent.session.crash.is_empty():
				failure = "%s stopped at tick %d: %s %s" % [agent.name, tick, agent.failure, str(agent.session.crash)]
				break
		if not failure.is_empty():
			break

		if tick >= WARMUP_TICKS:
			var observation_usec := int(_active_buckets.get("ai_observation_usec", 0))
			var planning_usec := int(_active_buckets.get("ai_plan_prepare_usec", 0))
			var stepping_usec := int(_active_buckets.get("ai_stepping_usec", 0))
			var player_solver_usec := sim_callback_usec - _manager_before_usec - _manager_after_usec
			var manager_overhead_usec := _manager_before_usec + _manager_after_usec - observation_usec - planning_usec - stepping_usec
			if player_solver_usec < 0 or manager_overhead_usec < 0:
				failure = "Exclusive callback attribution became negative at tick %d." % tick
				break
			var complete_parts := session_usec + player_solver_usec + observation_usec + planning_usec + stepping_usec + manager_overhead_usec
			if complete_parts != complete_callback_usec:
				failure = "Exclusive buckets do not sum to complete callback time at tick %d: %d != %d." % [tick, complete_parts, complete_callback_usec]
				break
			_append_sample(samples, "complete_callback_usec", complete_callback_usec)
			envelope_samples.append(profiler_envelope_usec)
			shim_samples.append(profiler_shim_usec)
			_append_sample(samples, "player_session_guard_usec", session_usec)
			_append_sample(samples, "player_solver_usec", player_solver_usec)
			_append_sample(samples, "ai_observation_usec", observation_usec)
			_append_sample(samples, "ai_plan_prepare_usec", planning_usec)
			_append_sample(samples, "ai_stepping_usec", stepping_usec)
			_append_sample(samples, "manager_overhead_usec", manager_overhead_usec)
			_append_sample(samples, "manager_before_usec", _manager_before_usec)
			_append_sample(samples, "manager_after_usec", _manager_after_usec)
			var phase := "off"
			if count > 0:
				phase = "planning" if _observation_calls_measured > previous_observations else "held"
			if not phase_samples.has(phase):
				phase_samples[phase] = {complete_callback = [], fleet_callbacks = [], observation = [],
					prepare = [], advance = [], world_publication = []}
			var group: Dictionary = phase_samples[phase]
			if not planners.is_empty():
				var command_usec := 0
				for planner: PlanningPilot in planners:
					var expected_calls := 1 if phase == "planning" else 0
					if planner.calls != expected_calls:
						failure = "Unexpected command count at tick %d." % tick
						break
					if expected_calls:
						command_usec += planner.elapsed_usec
						decision_hash.update(var_to_bytes([tick, planner.packet, planner.memory_owner.snapshot_state()]))
				if not failure.is_empty() or command_usec > planning_usec:
					failure = "Invalid pilot attribution at tick %d: %s" % [tick, failure]
					break
				if not group.has("pilot_command"):
					group.pilot_command = []
					group.remaining_prepare = []
				group.pilot_command.append(command_usec)
				group.remaining_prepare.append(planning_usec - command_usec)
			group.complete_callback.append(complete_callback_usec)
			group.fleet_callbacks.append(_manager_before_usec + _manager_after_usec)
			group.observation.append(observation_usec)
			group.prepare.append(planning_usec)
			group.advance.append(stepping_usec)
			group.world_publication.append(_fleet.timing_status().world_publication_usec if count > 0 else 0)
			_add_trace_tick(hashes, tick - WARMUP_TICKS, player, original_agents)
			finished_measured += 1
		finished_total += 1

	if player.sim.before_step.is_connected(wrapped_before):
		player.sim.before_step.disconnect(wrapped_before)
	if player.sim.stepped.is_connected(wrapped_after):
		player.sim.stepped.disconnect(wrapped_after)
	_counting_measurement = false
	_fleet.agents = original_agents
	var manager_accepted_ticks := int(_fleet.accepted_ticks)
	var manager_observation_batches := int(_fleet.observation_batches)
	var fleet_status: Dictionary = _fleet.status()
	if fleet_status.active != count and failure.is_empty():
		failure = "Active companion count changed during the case."
	if player.stage_backend_status() != player_stage:
		failure = "Player backend changed during the case."
	for i in original_agents.size():
		if original_agents[i].session.stage_backend_status() != agent_stages[i]:
			failure = "Companion backend changed during the case."
	if count > 0 and manager_accepted_ticks != finished_total and failure.is_empty():
		failure = "Companion manager missed an accepted player tick."
	for proxy: Node in timed_agents:
		proxy.free()
	_fleet.free()
	player.free()

	var distributions: Dictionary = {}
	var fleet_samples: Array = []
	for group: Dictionary in phase_samples.values():
		fleet_samples.append_array(group.fleet_callbacks)
		for channel: String in group:
			group[channel] = _summarize(group[channel])
	distributions["fleet_callbacks"] = _summarize(fleet_samples)
	for bucket_name: String in bucket_names:
		distributions[bucket_name.trim_suffix("_usec")] = _summarize(samples[bucket_name])
	var measurement: Dictionary = {
		profiler_envelope = _summarize(envelope_samples),
		wrapper_shim = _summarize(shim_samples)
	}
	var hash_report: Dictionary = {}
	for actor_id: String in hashes.keys():
		var actor_hashes: Dictionary = hashes[actor_id]
		hash_report[actor_id] = {
			state_sha256 = actor_hashes.state.finish().hex_encode(),
			command_sha256 = actor_hashes.commands.finish().hex_encode()
		}
	return {
		count = count,
		active_count = fleet_status.active,
		player_stage = player_stage,
		companion_stages = agent_stages,
		by_tick_phase = phase_samples,
		complete = failure.is_empty() and finished_total == TOTAL_TICKS and finished_measured == MEASURED_TICKS,
		failure = failure,
		warmup_ticks = WARMUP_TICKS,
		measured_ticks = finished_measured,
		finished_total_ticks = finished_total,
		manager_accepted_ticks = manager_accepted_ticks,
		manager_observation_batches = manager_observation_batches,
		observation_calls_measured = _observation_calls_measured,
		profile_identity = fleet_status.profile_identity,
		seed = 20261020,
		weather = "production default calm configuration",
		callback_buckets = distributions,
		measurement_envelope = measurement,
		decision_sha256 = decision_hash.finish().hex_encode() if not planners.is_empty() else "",
		trace_fingerprints = hash_report
	}


func record_bucket(bucket_name: String, usec: int) -> void:
	_active_buckets[bucket_name] = int(_active_buckets.get(bucket_name, 0)) + usec


func record_observation_call() -> void:
	if _counting_measurement:
		_observation_calls_measured += 1


func _profile_before_step(tick: int) -> void:
	var started := Time.get_ticks_usec()
	_fleet._before_step(tick)
	_manager_before_usec = Time.get_ticks_usec() - started


func _profile_after_step(tick: int, sim_time: float, state: PackedFloat64Array,
		loads: PackedFloat64Array, inputs: PackedFloat64Array, aux: PackedFloat64Array) -> void:
	var started := Time.get_ticks_usec()
	_fleet._after_step(tick, sim_time, state, loads, inputs, aux)
	_manager_after_usec = Time.get_ticks_usec() - started


func _append_sample(samples: Dictionary, key: String, value: int) -> void:
	var target: Array = samples[key]
	target.append(value)


func _summarize(values: Array) -> Dictionary:
	if values.is_empty():
		return {samples = 0, mean_usec = 0.0, p50_usec = 0, p95_usec = 0, p99_usec = 0, max_usec = 0}
	var sorted: Array = values.duplicate()
	sorted.sort()
	var sum := 0.0
	for value: int in sorted:
		sum += float(value)
	var p50_index := mini(sorted.size() - 1, ceili(float(sorted.size()) * 0.50) - 1)
	var p95_index := mini(sorted.size() - 1, ceili(float(sorted.size()) * 0.95) - 1)
	var p99_index := ceili(float(sorted.size()) * 0.99) - 1
	return {samples = sorted.size(), mean_usec = sum / float(sorted.size()),
		p50_usec = sorted[p50_index], p95_usec = sorted[p95_index], p99_usec = sorted[p99_index], max_usec = sorted[-1]}


func _new_hashes(count: int) -> Dictionary:
	var result: Dictionary = {}
	var actor_ids: Array[String] = ["player"]
	for slot in count:
		actor_ids.append("companion-%d" % (slot + 1))
	for actor_id: String in actor_ids:
		var state_hash := HashingContext.new()
		var command_hash := HashingContext.new()
		state_hash.start(HashingContext.HASH_SHA256)
		command_hash.start(HashingContext.HASH_SHA256)
		state_hash.update(("state:" + actor_id + "\n").to_utf8_buffer())
		command_hash.update(("command:" + actor_id + "\n").to_utf8_buffer())
		result[actor_id] = {state = state_hash, commands = command_hash}
	return result


func _add_trace_tick(hashes: Dictionary, measured_tick: int, player: Node, agents: Array[Node]) -> void:
	_update_trace(hashes.player, measured_tick, player.sim.state, player.sim.previous,
		player.sim.aux, player.sim.continuous, player.sim.modes, player.sim.last_loads,
		player.sim.inputs, PackedFloat64Array())
	for agent: Node in agents:
		var command: Dictionary = agent._last_command
		var packet := PackedFloat64Array([
			float(command.get("roll", 0.0)), float(command.get("pitch", 0.0)),
			float(command.get("yaw", 0.0)), float(command.get("throttle", 0.0))])
		var actor_id := "companion-%d" % (int(agent.slot_id) + 1)
		_update_trace(hashes[actor_id], measured_tick, agent.session.sim.state,
			agent.session.sim.previous, agent.session.sim.aux, agent.session.sim.continuous,
			agent.session.sim.modes, agent.session.sim.last_loads, agent.session.sim.inputs, packet)


func _update_trace(actor_hashes: Dictionary, measured_tick: int, state: PackedFloat64Array,
		previous: PackedFloat64Array, aux: PackedFloat64Array, continuous: PackedFloat64Array,
		modes: PackedInt64Array, loads: PackedFloat64Array, inputs: PackedFloat64Array,
		command_packet: PackedFloat64Array) -> void:
	var tick_bytes := PackedInt64Array([measured_tick]).to_byte_array()
	var state_hash: HashingContext = actor_hashes.state
	_hash_bytes(state_hash, tick_bytes)
	_hash_bytes(state_hash, state.to_byte_array())
	_hash_bytes(state_hash, previous.to_byte_array())
	_hash_bytes(state_hash, aux.to_byte_array())
	_hash_bytes(state_hash, continuous.to_byte_array())
	_hash_bytes(state_hash, modes.to_byte_array())
	_hash_bytes(state_hash, loads.to_byte_array())
	var command_hash: HashingContext = actor_hashes.commands
	_hash_bytes(command_hash, tick_bytes)
	_hash_bytes(command_hash, inputs.to_byte_array())
	_hash_bytes(command_hash, command_packet.to_byte_array())


func _hash_bytes(context: HashingContext, value: PackedByteArray) -> void:
	if not value.is_empty():
		context.update(value)


func _source_hashes() -> Dictionary:
	var paths := {
		"app/project.godot": "res://project.godot",
		"app/sim/simulation.gd": "res://sim/simulation.gd",
		"app/sim/flight_session.gd": "res://sim/flight_session.gd",
		"app/ai/companions/config.gd": "res://ai/companions/config.gd",
		"app/ai/companions/manager.gd": "res://ai/companions/manager.gd",
		"app/ai/companions/agent.gd": "res://ai/companions/agent.gd",
		"app/ai/companions/circuit_controller.gd": "res://ai/companions/circuit_controller.gd",
		"app/ai/companions/pilot.gd": "res://ai/companions/pilot.gd",
		"app/ai/companions/profile_loader.gd": "res://ai/companions/profile_loader.gd",
		"app/scenery/collision_setup.gd": "res://scenery/collision_setup.gd",
		"app/scenery/collision_world.gd": "res://scenery/collision_world.gd",
		"scenery_layout": Scenery.options().file,
		"app/main.gd": "res://main.gd",
		"app/app_root.gd": "res://app_root.gd",
		"app/data/ai/companions/behavior-manifest.json": "res://data/ai/companions/behavior-manifest.json",
		"app/sim/environment.gd": "res://sim/environment.gd",
		"app/data/aircraft/jensen_ugly_stik_60.json": "res://data/aircraft/jensen_ugly_stik_60.json",
		"app/data/ai/companions/aircraft/jensen-das-ugly-stik-60.json": "res://data/ai/companions/aircraft/jensen-das-ugly-stik-60.json",
		"app/data/ai/companions/fields/club-default.json": "res://data/ai/companions/fields/club-default.json",
		"app/data/fields/default.json": "res://data/fields/default.json",
		"app/data/fields/lake.json": "res://data/fields/lake.json"
	}
	var hashes: Dictionary = {}
	for label: String in paths:
		var path: String = paths[label]
		hashes[label] = FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"
	return hashes

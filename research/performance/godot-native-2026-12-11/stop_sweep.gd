## NK-6d experiment. This is a diagnostic in a separate session, never a deployable physics law.
extends "res://tests/test_native_tick_driver.gd"

const Law := preload("res://physics/glow/flight.gd")
const Locator := preload("res://physics/resource_event_step.gd")
const PLANE_ID := "stik-glow-55ax-2t"


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_sweep.call_deferred()


func _sweep() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var count := 0
	var margins := [200]
	if "--edges" in OS.get_cmdline_user_args():
		margins = [195, 201, 207]
	elif "--short" not in OS.get_cmdline_user_args():
		for mg in range(190, 211):
			if mg != 200:
				margins.append(mg)
	for mg: int in margins:
		var paths := ["stock"]
		if mg in [190, 200, 210] or "--edges" in OS.get_cmdline_user_args():
			paths.append_array(["script", "wrapped", "incoming"])
		if mg == 200 or "--edges" in OS.get_cmdline_user_args():
			paths.append_array(["exact_zero", "incoming_small", "incoming_large"])
		var prefix := ""
		var script_digest := ""
		for mode: String in paths:
			var row := _flight(mg, mode)
			if row.is_empty() or (mode != "script" and prefix != "" and prefix != row.prefix):
				push_error("Incomplete fixture or changed prefix")
				quit(1)
				return
			prefix = row.prefix
			if mode == "script":
				script_digest = row.digest
			if mode == "wrapped" and script_digest != row.digest:
				push_error("Control wrapper altered the flight")
				quit(1)
				return
			print("STOP_SERIES ", JSON.stringify(row))
			count += 1
	print("STOP_SERIES_DONE ", count)
	quit(0)


func _flight(mg: int, mode: String) -> Dictionary:
	var backend := NativeStage.BACKEND_NATIVE if mode == "stock" else NativeStage.BACKEND_REFERENCE
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = Flight.START_RUNWAY
	s.native_clear_marker_enabled = true
	s.setup_stage_backend(backend)
	s.setup(Catalog.data_for(PLANE_ID, "ideal"), PLANE_ID)
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if not s.is_flyable() or s.stage_backend_identity().backend != backend or not s.glow_is_active():
		s.free()
		return {}
	if not s.glow_state().get("running", false):
		s.glow_start()
	s.sim.native_tick_enabled = mode == "stock"
	var install: Dictionary = s.aircraft.model.propulsion.glow
	var values: PackedFloat64Array = s.sim.continuous
	values[1] = values[17] + float(install.unusable_fuel_kg) + float(mg) / 1e6
	s.sim.continuous = values
	s.read_raw = func() -> Dictionary: return _controls("fuel", 0)
	var events := []
	var started := 0
	var exhausted := false
	var sampled := {probes = 0, changes = 0, reason = "", stop = []}
	var digest := HashingContext.new()
	var early := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	early.start(HashingContext.HASH_SHA256)
	var minimum := INF
	for i in 2400:
		if started == 0 and exhausted and s.sim.continuous[0] > 0.0 and s.sim.continuous[0] < 4.0:
			started = i + 1
			if mode not in ["stock", "script"]:
				s.sim.model.step_policy = _trial_step.bind(s, mode, sampled)
		_tick(s)
		var snapshot := _snapshot(s)
		if started == 0:
			early.update(snapshot)
		digest.update(snapshot)
		if not s.sim.fault_reason.is_empty() or not s.crash.is_empty():
			break
		minimum = minf(minimum, s.sim.continuous[0])
		for event: Dictionary in s.sim.last_events:
			events.append([i + 1, event.type])
			if event.type == "fuel_exhausted":
				exhausted = true
			if event.type == "glow_rotor_stopped":
				sampled.stop = [event.time_s, event.surface_residual, event.time_error_bound_s]
	var calls := int(_kernel(s).tick_stats().calls) if mode == "stock" else 0
	var row := {margin_mg = mg, arm = mode, switch_attempt = started, native_calls = calls,
		tick = s.sim.tick, events = events, fault = s.sim.fault_reason, crash = not s.crash.is_empty(),
		minimum_rpm = minimum, final_rpm = s.sim.continuous[0], probe = sampled,
		prefix = early.finish().hex_encode(), digest = digest.finish().hex_encode()}
	s.free()
	if started == 0 or (mode == "stock" and calls < started - 1):
		return {}
	return row


func _trial_step(state: PackedFloat64Array, at: float, dt: float, f: Callable,
		first: PackedFloat64Array, owner: Node, mode: String, sampled: Dictionary) -> Variant:
	var transitions: Array[Dictionary] = []
	var events := Law._recording_events(owner, transitions)
	var epsilon := 1e-12
	if mode == "incoming_small":
		epsilon = 1e-15
	elif mode == "incoming_large":
		epsilon = 1e-9
	var moving := state[RB.SIZE] > 0.0
	var evaluate := func(v: PackedFloat64Array, t: float) -> PackedFloat64Array:
		# This fixture is already starved. The only remaining transition of interest is rotor stop.
		# Keep the surface and committed state intact. Change only the trial derivative query.
		if moving and transitions.is_empty() and v[RB.SIZE] <= 0.0:
			sampled.probes += 1
			if mode.begins_with("incoming") or (mode == "exact_zero" and v[RB.SIZE] == 0.0):
				var query := v.duplicate()
				query[RB.SIZE] = epsilon
				sampled.changes += 1
				return f.call(query, t)
		return f.call(v, t)
	var bounded := Locator.advance(state, at, dt, evaluate, first, events)
	if not bounded.ok:
		sampled.reason = bounded.message
		return PackedFloat64Array([NAN])
	return Law.finish(state, at, dt, owner, bounded, transitions)

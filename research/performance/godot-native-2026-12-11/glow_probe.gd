## NK-6a. Separate parity from completion on a deliberately depleted runway fixture.
extends "res://tests/test_native_tick_driver.gd"

const GlowLaw := preload("res://physics/glow/flight.gd")
const AIRCRAFT := "stik-glow-55ax-2t"


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_cases.call_deferred()


func _cases() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var rows := []
	for path: String in ["native", "stage_only", "reference", "trace"]:
		rows.append(_depleted(AIRCRAFT, path, 0.0002))
	for amount: float in [0.00019, 0.00021]:
		rows.append(_depleted(AIRCRAFT, "native", amount))
	rows.append(_depleted("stik-glow-61fx-2t", "native", 0.0002))
	for row: Dictionary in rows:
		if row.is_empty():
			quit(1)
			return
		print("GLOW_CONTROL ", JSON.stringify(row))
	if rows[0].digest != rows[1].digest or rows[2].digest != rows[3].digest:
		push_error("The native driver or the diagnostic wrapper changed the paired snapshots")
		quit(1)
		return
	print("GLOW_CONTROL_DONE ", rows.size())
	quit(0)


func _depleted(aircraft_id: String, path: String, margin: float) -> Dictionary:
	var backend := NativeStage.BACKEND_REFERENCE if path in ["reference", "trace"] else NativeStage.BACKEND_NATIVE
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = Flight.START_RUNWAY
	s.native_clear_marker_enabled = true
	s.setup_stage_backend(backend)
	s.setup(Catalog.data_for(aircraft_id, "ideal"), aircraft_id)
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if not s.is_flyable() or not s.glow_is_active() or s.stage_backend_identity().backend != backend:
		s.free()
		return {}
	if not s.glow_state().get("running", false):
		s.glow_start()
	s.sim.native_tick_enabled = path == "native"
	if path == "trace":
		var trace := GDScript.new()
		var source := FileAccess.get_file_as_string("res://physics/resource_event_step.gd")
		var key := 'return {ok = false, message = "event failed time and surface residual bounds"'
		var log_line := 'print("GLOW_BRACKET ", JSON.stringify([event.id, lo, hi, hi-lo, low_value, high_value, TIME_TOL, _event_tolerance(event), evaluations]))'
		if source.count(key) != 1:
			s.free()
			return {}
		# Record the final RK stage in each late rotor-stop trial without another derivative call.
		var rate_key := "\t\treturn raw_rate"
		if source.count(rate_key) != 1:
			s.free()
			return {}
		var log_rate := "if time_s > 9.20 and at == time_s + dt and absf(dt - 0.0022032) < 1e-7:"
		log_rate += '\n\t\t\tprint("GLOW_K4 ", JSON.stringify([dt, values[13], raw_rate[13]]))'
		source = source.replace(rate_key, "\t\t" + log_rate + "\n" + rate_key)
		trace.source_code = source.replace(key, log_line + "\n\t" + key)
		if trace.reload() != OK:
			s.free()
			return {}
		s.sim.model.step_policy = _trace_step.bind(s, trace)
	s.read_raw = func() -> Dictionary: return _controls("fuel", 0)
	var install: Dictionary = s.aircraft.model.propulsion.glow
	var values: PackedFloat64Array = s.sim.continuous
	values[1] = values[17] + float(install.unusable_fuel_kg) + margin
	var events := []
	var attempted := 0
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	for i in 2400:
		_tick(s)
		attempted += 1
		digest.update(_snapshot(s))
		if not s.sim.fault_reason.is_empty() or not s.crash.is_empty():
			break
		for event: Dictionary in s.sim.last_events:
			events.append([i + 1, event.type])
	var calls := 0
	if backend == NativeStage.BACKEND_NATIVE:
		calls = int(_kernel(s).tick_stats().calls)
	var row := {aircraft = aircraft_id, driver = path, margin_kg = margin, attempts = attempted,
		last_tick = s.sim.tick, integrator_calls = calls, events = events, fault = s.sim.fault_reason,
		crashed = not s.crash.is_empty(), digest = digest.finish().hex_encode()}
	s.free()
	if (path == "native") != (calls > 0):
		return {}
	return row


## Mirror only the orchestration of GlowLaw.step in the diagnostic reference run.
## Add a print at the terminal bracket refusal in an in-memory copy of the locator.
func _trace_step(state: PackedFloat64Array, at: float, dt: float, derivative: Callable,
		first: PackedFloat64Array, owner: Node, trace: Script) -> Variant:
	if state.size() < GlowLaw.SIZE + RB.SIZE:
		return PackedFloat64Array([NAN])
	var transitions: Array[Dictionary] = []
	var events := GlowLaw._recording_events(owner, transitions)
	var bounded: Dictionary = trace.call("advance", state, at, dt, derivative, first, events)
	if not bounded.ok:
		print("GLOW_REFUSAL ", JSON.stringify([owner.sim.tick, state[RB.SIZE], bounded.message]))
		return PackedFloat64Array([NAN])
	return GlowLaw.finish(state, at, dt, owner, bounded, transitions)

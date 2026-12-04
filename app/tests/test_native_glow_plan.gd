extends SceneTree
## NK-11a: the native tick integrator binds FlightSession.native_glow_step_plan's configuration-fixed part at
## installation (the recording events' definitions, the unusable reserve, the installation identity and the prepared
## evaluator with its finish terms), checks the steady finish's per-tick conditions itself and fetches the tick's plan
## only when an event fires, for its transitions and their ledger. For every glow aircraft with a native session:
## 1. the binding: bound with the switch on, not with it off;
## 2. two native sessions, one with native_glow_plan_enabled = false, stay byte-identical every tick (state, previous,
##    continuous, aux, modes, loads, events, fault, crash, checkpoint and glow state) through a takeoff, an airborne
##    flight (the switch off for 300 ticks mid-flight), a throttle cut, an engine kill and restart on the takeoff roll,
##    and fuel exhaustion through the tank (and line) events; the native session calls the plan only on event ticks,
##    the reference on every kernel tick; "reads" flies with the context flags off, so the kernel reads the steady
##    conditions from the session;
## 3. the refusals: from tick 120, the steady hooks cleared or a replaced prepared evaluator stop the bound session's
##    native steady answers and the ticks stay byte-identical through GlowFlight.finish; a pending weather reset faults
##    both sides identically;
## 4. the guard: replacing the bound glow installation mid-flight refuses the next tick on both sides.
## Skips (passes) without a library that binds the glow plan.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const GlowFlight := preload("res://physics/glow/flight.gd")

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _events_seen := {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"prepare_glow_plan"):
		print("NK11A_GLOW_SKIP no native library that binds the glow plan")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var fleet: PackedStringArray = []
	var start_for := {}
	for id: String in Catalog.ids():
		var start: String = Flight.START_RUNWAY
		var probe := _session(id, start, true)
		if probe == null:
			start = Flight.START_AIRBORNE
			probe = _session(id, start, true)
		if probe == null:
			continue
		if probe.glow_is_active():
			fleet.append(id)
			start_for[id] = start
			var bound: bool = probe._native_stage._glow_plan_bound
			print("NK11A_GLOW_BINDING %s start=%s bound=%s events=%d" % [id, start, bound,
				probe.native_glow_plan_binding().get("events", []).size()])
			_check(id + ": the session's own glow policy binds its plan", bound)
		probe.free()
	_check("glow aircraft fly natively", fleet.size() >= 1, str(fleet))
	for id: String in fleet:
		var start: String = start_for[id]
		if start == Flight.START_RUNWAY:
			_pair(id, start, "takeoff", 1440)
		_pair(id, Flight.START_AIRBORNE, "airborne", 1440)
		_pair(id, Flight.START_AIRBORNE, "reads", 1440)
		_pair(id, start, "cut", 2400)
		_pair(id, start, "restart", 2400)
		_pair(id, start, "fuel", 2400)
		for refusal: String in ["finish_hook", "firing_hook", "weather_reset", "evaluator"]:
			_pair(id, Flight.START_AIRBORNE, refusal, 480)
		_guard_case(id)
	_check("the fleet met fuel exhaustion through its events", _events_seen.has("fuel_exhausted") \
		or _events_seen.has("fuel_tank_unusable"), str(_events_seen))
	_check("the fleet stopped and restarted its engines", _events_seen.has("glow_stopped"), str(_events_seen))
	print("native glow plan: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _checks > 0:
		print("NK11A_GLOW_PLAN_OK")
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(id: String, start: String, native_plan: bool) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_glow_plan_enabled = native_plan
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.setup(Catalog.data_for(id), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if not s.is_flyable() or s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE \
			or s.sim._native_integrator() == null:
		s.free()
		return null
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _snapshot(s: Node) -> PackedByteArray:
	var sim: Node = s.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.continuous, sim.aux, sim.modes, sim.last_loads,
		_plain(sim.last_events), sim.fault_reason, sim.paused, sim.inputs, _plain(s.crash), s.checkpoint(),
		_plain(s.glow_state())])


## Objects by their script properties (a crash record holds a fresh impact object per session), Callables by name.
func _plain(value: Variant) -> Variant:
	if value is Object:
		return _plain(inst_to_dict(value)) if value.get_script() != null else value.get_class()
	if value is Callable:
		return str(value.get_method())
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	if value is Array:
		var out := []
		for item: Variant in value:
			out.append(_plain(item))
		return out
	return value


func _stats(s: Node) -> Dictionary:
	return s._native_stage._native.tick_stats()


func _controls(scenario: String, tick: int) -> Dictionary:
	match scenario:
		"takeoff":
			return {roll = 0.0, pitch = 0.25 if tick > 480 else 0.0, yaw = 0.05, throttle = 1.0}
		"cut":
			return {roll = 0.02, pitch = 0.1 if tick > 480 else 0.0, yaw = 0.0, throttle = 0.0 if tick > 600 else 1.0}
		"fuel":
			return {roll = 0.0, pitch = 0.15 if tick > 480 else 0.0, yaw = 0.03, throttle = 1.0}
		"restart": # killed and restarted on the takeoff roll, then the climb
			return {roll = 0.0, pitch = 0.15 if tick > 960 else 0.0, yaw = 0.03, throttle = 1.0}
	return {roll = 0.0, pitch = 0.05, yaw = 0.03, throttle = 0.35 + 0.65 * float(tick % 480 < 300)}


func _pair(id: String, start: String, scenario: String, ticks: int) -> void:
	var label := "%s %s" % [id, scenario]
	var native := _session(id, start, true)
	var reference := _session(id, start, false)
	if native == null or reference == null:
		_check(label + ": both sessions start", false)
		for s: Variant in [native, reference]:
			if s != null:
				s.free()
		return
	_check(label + ": the reference session does not bind", not reference._native_stage._glow_plan_bound)
	var pair: Array = [native, reference]
	if scenario == "fuel":
		var install: Dictionary = native.aircraft.model.propulsion.glow
		for s: Node in pair:
			var values: PackedFloat64Array = s.sim.continuous
			values[1] = values[GlowFlight.LINE_FUEL_INDEX] + float(install.unusable_fuel_kg) + 0.0002
			s.sim.continuous = values
	var holder := {tick = 0}
	for s: Node in pair:
		s.read_raw = func() -> Dictionary: return _controls(scenario, holder.tick)
	if scenario == "reads":
		native.native_glow_steady_flags_enabled = false # the kernel reads the steady conditions from the session
	var before: Array = [_stats(native), _stats(reference)]
	var mismatched := -1
	var flown := 0
	var events := {}
	var event_ticks := 0
	var refusal_set := false
	var steady_at_refusal: Array = []
	var toggled := 0
	var restarted: Array = []
	var ran_after_restart := false
	for tick: int in ticks:
		holder.tick = tick
		if scenario == "airborne" and tick in [300, 600]:
			native.native_glow_plan_enabled = tick == 600 # switched off for 300 ticks mid-flight
		if scenario == "airborne" and not native.native_glow_plan_enabled:
			toggled += 1
		if tick == 120 and not refusal_set:
			refusal_set = true
			steady_at_refusal = [native._native_stage._native.glow_finish_answers(),
				reference._native_stage._native.glow_finish_answers()]
			for s: Node in pair:
				_apply_refusal(s, scenario)
		if scenario == "restart" and tick == 240:
			for s: Node in pair:
				s.engine_running = false
		if scenario == "restart" and tick == 600:
			restarted = [native.glow_start(), reference.glow_start()]
		_tick(native)
		_tick(reference)
		flown += 1
		if scenario == "restart" and tick >= 600 and bool(native.glow_state().get("running", false)):
			ran_after_restart = true # the 4-stroke may stall again later on the roll
		if not native.sim.last_events.is_empty():
			event_ticks += 1
		for event: Dictionary in native.sim.last_events:
			events[str(event.type)] = int(events.get(str(event.type), 0)) + 1
			_events_seen[str(event.type)] = true
		if _snapshot(native) != _snapshot(reference):
			mismatched = tick
			break
		if not native.sim.fault_reason.is_empty() or not native.crash.is_empty():
			break
	var after: Array = [_stats(native), _stats(reference)]
	var calls: Array = []
	var answers: Array = []
	var plan_calls: Array = []
	var steady: Array = []
	for i: int in 2:
		calls.append(int(after[i].calls) - int(before[i].calls))
		answers.append(int(after[i].get("glow_plan_answers", 0)) - int(before[i].get("glow_plan_answers", 0)))
		plan_calls.append(int(after[i].get("glow_plan_calls", 0)) - int(before[i].get("glow_plan_calls", 0)))
	steady.append(int(native._native_stage._native.glow_finish_answers()))
	steady.append(int(reference._native_stage._native.glow_finish_answers()))
	var after_refusal: Array = [steady[0] - int(steady_at_refusal[0]), steady[1] - int(steady_at_refusal[1])] \
		if steady_at_refusal.size() == 2 else []
	var fetches: int = int(after[0].get("glow_plan_fetches", 0)) - int(before[0].get("glow_plan_fetches", 0))
	var flagged: int = int(after[0].get("glow_steady_flagged", 0)) - int(before[0].get("glow_steady_flagged", 0))
	var read: int = int(after[0].get("glow_steady_read", 0)) - int(before[0].get("glow_steady_read", 0))
	var detail := "ticks %d kernel ticks %s bound plans %s plan calls %s (fetches %d, event ticks %d) native steady finishes %s (by flags %d, by reads %d) events %s fault '%s'" % [
		flown, calls, answers, plan_calls, fetches, event_ticks, steady, flagged, read, events, native.sim.fault_reason]
	print("NK11A_GLOW_COUNTERS %s %s" % [label, detail])
	_check(label + ": every tick byte-identical with and without the bound plan", mismatched < 0,
		"diverged at tick %d; %s" % [mismatched, detail])
	_check(label + ": the kernel integrated the ticks", calls[0] >= flown - 1 and calls[0] > 100 and calls[1] == calls[0], detail)
	_check(label + ": the native session called the plan only to fetch an event tick's transitions or with its switch off",
		answers[0] == calls[0] - toggled and plan_calls[0] == fetches + toggled and fetches <= event_ticks
		and (scenario != "airborne" or toggled == 300), detail)
	_check(label + ": the session counters read the kernel's",
		native._native_stage.native_glow_plan_answers == int(after[0].glow_plan_answers)
		and native._native_stage.native_glow_plan_eligible == int(after[0].glow_plan_ticks), detail)
	_check(label + ": the reference session called the plan every kernel tick", answers[1] == 0 and plan_calls[1] == calls[1],
		detail)
	if scenario in ["finish_hook", "firing_hook", "weather_reset"]:
		_check(label + ": no steady answer after the refusal on either side", after_refusal == [0, 0], str(after_refusal))
	if scenario == "evaluator":
		# The reference session still answers from its new evaluator; the binding refuses the unbound one.
		_check(label + ": the bound session stops answering from a replaced evaluator", after_refusal.size() == 2
			and after_refusal[0] == 0 and after_refusal[1] > 0, str(after_refusal))
	if scenario == "reads":
		_check(label + ": the kernel read the steady conditions itself and answered", read > 0 and flagged == 0
			and steady[0] > flown / 3, detail)
	elif scenario in ["takeoff", "airborne"]:
		_check(label + ": the steady conditions came as context flags", flagged > 0 and read == 0, detail)
	if scenario in ["takeoff", "airborne", "reads"]:
		_check(label + ": the bound session answered steady ticks natively", steady[0] > flown / 3, detail)
	if scenario == "fuel":
		_check(label + ": the fuel ran out through the located events", events.has("glow_stopped") and fetches > 0, detail)
	if scenario == "restart":
		_check(label + ": the engine stopped and restarted", events.has("glow_stopped") and restarted == [true, true]
			and ran_after_restart, "%s restarted %s" % [detail, restarted])
	native.free()
	reference.free()


## The per-tick conditions of the steady finish, changed identically on both sides from tick 120.
func _apply_refusal(s: Node, scenario: String) -> void:
	match scenario:
		"finish_hook":
			s.native_glow_finish_enabled = false
		"firing_hook":
			s.native_glow_firing_enabled = false
		"weather_reset":
			s._weather_pending_reset = true
		"evaluator":
			var evaluator: Variant = s.get_meta(GlowFlight.EVALUATOR_META, null)
			var Lifecycle := preload("res://physics/glow/lifecycle.gd")
			var install: Dictionary = s.aircraft.model.propulsion.glow
			var prepared: Dictionary = Lifecycle.prepare_evaluator(install.profile, install.settings)
			if evaluator != null and prepared.get("ok", false):
				s.set_meta(GlowFlight.EVALUATOR_META, prepared.evaluator)


## Replacing the bound glow installation mid-flight: the configuration guard refuses the next tick on both sides.
func _guard_case(id: String) -> void:
	NativeConfiguration.freeze_guarded_configuration = false
	var pair: Array = []
	for native_plan: bool in [true, false]:
		var s := _session(id, Flight.START_AIRBORNE, native_plan)
		if s == null:
			_check(id + " guard: the session starts", false)
			for other: Node in pair:
				other.free()
			NativeConfiguration.freeze_guarded_configuration = true
			return
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.7}
		pair.append(s)
	NativeConfiguration.freeze_guarded_configuration = true
	for i: int in 20:
		for s: Node in pair:
			_tick(s)
	var before: Array = []
	for s: Node in pair:
		before.append(_stats(s))
		var prop: Dictionary = s.aircraft.model.propulsion
		var glow: Dictionary = prop.glow.duplicate(true)
		glow.unusable_fuel_kg = float(glow.unusable_fuel_kg) * 2.0
		prop.glow = glow
		_tick(s)
	var calls: Array = [int(_stats(pair[0]).calls) - int(before[0].calls), int(_stats(pair[1]).calls) - int(before[1].calls)]
	var guarded: bool = pair.all(func(s: Node) -> bool:
		return str(s.stage_backend_error).contains("configuration changed"))
	var detail := "faults '%s' / '%s', backend errors '%s' / '%s', kernel ticks %s" % [pair[0].sim.fault_reason,
		pair[1].sim.fault_reason, pair[0].stage_backend_error, pair[1].stage_backend_error, calls]
	print("NK11A_GLOW_GUARD %s %s" % [id, detail])
	_check(id + " guard: the configuration guard refuses the replaced installation's next tick on both sides",
		guarded and not pair[0].sim.fault_reason.is_empty() and _snapshot(pair[0]) == _snapshot(pair[1])
		and calls == [0, 0], detail)
	for s: Node in pair:
		s.free()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
	else:
		print("ok ", label)

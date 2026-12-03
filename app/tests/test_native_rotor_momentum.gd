extends SceneTree
## NK-11b: the native tick integrator answers the installed session's own rotor_momentum without calling it, exactly
## as Simulation checks and discards the callback's value. For the glow Stik 61FX, the Corsair (liquid gas), the Avanti
## (liquid turbine: refused, the callback keeps every tick), the finite-pack Stik 6S and the Ugly Stik 60:
## 1. the binding: bound wherever the prepared stage decodes the law, with the same bits as Dynamics.rotor_momentum;
## 2. two native sessions, one with native_rotor_momentum_enabled = false, stay byte-identical every tick (state,
##    previous, continuous, aux, modes, loads, events, fault, crash and checkpoint) through a runway takeoff and an
##    airborne glide (with the switch off for 300 ticks mid-flight), and the kernel counts one native answer and no
##    callback call per tick with the switch on, and the reference the reverse;
## 3. the fault path: re-prepared with a synthetic rotor inertia of 20 kg m^2, a tick whose aux rpm makes the momentum
##    overflow faults identically on both sides (reason, tick, restored state), natively without the callback; another
##    owner's callback is always called;
## 4. the guard: editing the bound inertia mid-flight refuses the next tick on both sides before the kernel runs.
## Skips (passes) without a library that binds the rotor momentum.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const Turbine := preload("res://physics/turbine.gd")
const SimulationScript := preload("res://sim/simulation.gd")
const VehicleModel := preload("res://sim/vehicle_model.gd")
const AIRCRAFT := ["stik-glow-61fx-2t", "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "stik-electric-6s@pack",
	"jensen-das-ugly-stik-60"]
const FAULT := "step rejected: rotor momentum is nonfinite or malformed"
const JOINT_FAULT := "step rejected: joint stage evaluation is nonfinite or malformed"

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _rotor_faults := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"prepare_rotor_momentum"):
		print("NK11B_SKIP no native library that binds the rotor momentum")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var bound_count := 0
	for spec: String in AIRCRAFT:
		var probe := _session(spec, Flight.START_RUNWAY, true)
		if probe == null:
			_check(spec + ": a native session starts", false)
			continue
		var family: String = probe._native_stage._family
		var liquid_turbine: bool = family == "liquid" and Turbine.is_turbine(probe.aircraft.model.propulsion)
		var bound: bool = probe._native_stage._rotor_bound
		print("NK11B_BINDING %s family=%s liquid_turbine=%s bound=%s" % [spec, family, liquid_turbine, bound])
		_check(spec + ": bound exactly where the stage decodes the law", bound != liquid_turbine)
		probe.free()
		if bound:
			bound_count += 1
		_pair(spec, Flight.START_RUNWAY, "takeoff", 1440, bound)
		_pair(spec, Flight.START_AIRBORNE, "glide", 960, bound)
		if bound:
			_fault_case(spec)
			_guard_case(spec)
	_check("four of the five aircraft bind (the liquid turbine refuses)", bound_count == 4, str(bound_count))
	_check("the native rotor answer faulted a tick like the callback", _rotor_faults > 0, str(_rotor_faults))
	print("native rotor momentum: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _checks > 0:
		print("NK11B_ROTOR_MOMENTUM_OK")
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(spec: String, start: String, native_rotor: bool, edit := Callable()) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_rotor_momentum_enabled = native_rotor
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	var parts: PackedStringArray = spec.split("@")
	s.setup(Catalog.data_for(parts[0], parts[1] if parts.size() > 1 else "ideal"), parts[0])
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if edit.is_valid():
		edit.call(s)
	if not s.is_flyable() or s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE:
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
		_plain(sim.last_events), sim.fault_reason, sim.paused, sim.inputs, _plain(s.crash), s.checkpoint()])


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
	if scenario == "takeoff":
		return {roll = 0.0, pitch = 0.25 if tick > 480 else 0.0, yaw = 0.05, throttle = 1.0}
	return {roll = 0.02, pitch = -0.05, yaw = 0.0, throttle = 0.0 if tick > 300 else 0.6}


func _pair(spec: String, start: String, scenario: String, ticks: int, bound: bool) -> void:
	var label := "%s %s" % [spec, scenario]
	var native := _session(spec, start, true)
	var reference := _session(spec, start, false)
	if native == null or reference == null:
		_check(label + ": both sessions start", false)
		for s: Variant in [native, reference]:
			if s != null:
				s.free()
		return
	_check(label + ": the reference session does not bind", not reference._native_stage._rotor_bound)
	var holder := {tick = 0}
	for s: Node in [native, reference]:
		s.read_raw = func() -> Dictionary: return _controls(scenario, holder.tick)
	var before: Array = [_stats(native), _stats(reference)]
	var mismatched := -1
	var flown := 0
	var heights := Vector2(INF, -INF)
	var toggled := 0
	for tick: int in ticks:
		holder.tick = tick
		if scenario == "glide" and tick in [300, 600]:
			native.native_rotor_momentum_enabled = tick == 600 # switched off for 300 ticks mid-flight
		if scenario == "glide" and not native.native_rotor_momentum_enabled:
			toggled += 1
		_tick(native)
		_tick(reference)
		flown += 1
		heights = Vector2(minf(heights.x, -native.sim.state[2]), maxf(heights.y, -native.sim.state[2]))
		if _snapshot(native) != _snapshot(reference):
			mismatched = tick
			break
		if not native.sim.fault_reason.is_empty() or not native.crash.is_empty():
			break
	var after: Array = [_stats(native), _stats(reference)]
	var calls: Array = []
	var answers: Array = []
	var callbacks: Array = []
	for i: int in 2:
		calls.append(int(after[i].calls) - int(before[i].calls))
		answers.append(int(after[i].get("rotor_answers", 0)) - int(before[i].get("rotor_answers", 0)))
		callbacks.append(int(after[i].get("rotor_calls", 0)) - int(before[i].get("rotor_calls", 0)))
	var detail := "ticks %d height %.2f..%.2f m kernel ticks %s answers %s callback calls %s fault '%s'" % [flown,
		heights.x, heights.y, calls, answers, callbacks, native.sim.fault_reason]
	print("NK11B_COUNTERS %s %s" % [label, detail])
	_check(label + ": every tick byte-identical with and without the native answer", mismatched < 0,
		"diverged at tick %d; %s" % [mismatched, detail])
	_check(label + ": the kernel integrated the ticks", calls[0] >= flown - 1 and calls[0] > 100 and calls[1] == calls[0], detail)
	var eligible: int = native._native_stage.native_rotor_momentum_eligible
	_check(label + ": the session counters read the kernel's", native._native_stage.native_rotor_momentum_answers 		== int(after[0].get("rotor_answers", -1)) and eligible == int(after[0].rotor_answers) + int(after[0].rotor_calls), detail)
	if bound:
		_check(label + ": the native session answered every kernel tick its switch was on and called rotor_momentum on the others",
			answers[0] == calls[0] - toggled and callbacks[0] == toggled and (scenario != "glide" or toggled == 300), detail)
	else:
		_check(label + ": unbound, the callback answers every kernel tick", answers[0] == 0 and callbacks[0] == calls[0], detail)
	_check(label + ": the reference session called rotor_momentum every kernel tick", answers[1] == 0 and callbacks[1] == calls[1],
		detail)
	native.free()
	reference.free()


## A synthetic rotor inertia, re-prepared into the native stage (and its configuration guard) at an accepted boundary.
func _heavy_rotor(s: Node) -> void:
	var prop: Dictionary = s.aircraft.model.propulsion
	prop.rotor_inertia = 20.0
	s._prepare_stage_backend()


## One tick of a bare Simulation restored from each session's checkpoint whose pre-tick returns the session's own
## guarded pre-step with aux rpm 1e307, after 30 stock ticks and a re-preparation with inertia 20: rotor_momentum
## overflows. Native and reference sessions and a lambda in place of the callback must end the tick alike, the native
## one without calling the callback where the tick reaches the rotor check. Where the heavy rotor's joint stage refuses
## first, no side reaches it.
func _fault_case(spec: String) -> void:
	NativeConfiguration.freeze_guarded_configuration = false
	var results: Array = []
	for variant: Array in [[true, false], [false, false], [true, true]]:
		var native_rotor: bool = variant[0]
		var foreign: bool = variant[1]
		var s := _session(spec, Flight.START_AIRBORNE, native_rotor)
		if s == null:
			_check(spec + " fault: the heavy-rotor session starts", false)
			NativeConfiguration.freeze_guarded_configuration = true
			return
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.5}
		for i: int in 30:
			_tick(s)
		_heavy_rotor(s)
		var model: RefCounted = s.sim.model
		var checkpoint: Dictionary = s.sim.checkpoint()
		var b: Node = SimulationScript.new()
		var m: RefCounted = VehicleModel.new()
		for property: Dictionary in model.get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				m.set(property.name, model.get(property.name))
		m.events = model.events.duplicate()
		m.pre_tick = func(a: PackedFloat64Array, inputs: PackedFloat64Array, dt: float) -> Variant:
			var next: PackedFloat64Array = s._kernel_pre_step(a, inputs, dt)
			if next.size() > Flight.AUX_RPM:
				next[Flight.AUX_RPM] = 1e307
			return next
		if foreign:
			m.rotor_momentum = func(a: PackedFloat64Array) -> Variant: return s.rotor_momentum(a)
		b.mass = s.sim.mass
		b.inertia = s.sim.inertia.duplicate()
		b.gravity = s.sim.gravity
		b.continuous = checkpoint.get("continuous", PackedFloat64Array()).duplicate()
		b.aux = checkpoint.get("aux", PackedFloat64Array()).duplicate()
		b.modes = checkpoint.get("modes", PackedInt64Array()).duplicate()
		var modelled: bool = b.set_model(m)
		if not modelled or not b.restore_checkpoint(checkpoint):
			_check(spec + " fault: the bare simulation restores the checkpoint", false,
				"model %s, checkpoint %d keys, session fault '%s' tick %d, bare fault '%s'" % [modelled, checkpoint.size(),
				s.sim.fault_reason, s.sim.tick, b.fault_reason])
			b.free()
			s.free()
			continue
		var before: Dictionary = _stats(s)
		b.step()
		var after: Dictionary = _stats(s)
		results.append({snapshot = var_to_bytes([b.tick, b.state, b.previous, b.continuous, b.aux, b.modes, b.last_loads,
			b.last_events, b.fault_reason, b.paused]), fault = b.fault_reason, tick = b.tick,
			bound = s._native_stage._rotor_bound, calls = int(after.calls) - int(before.calls),
			answers = int(after.rotor_answers) - int(before.rotor_answers),
			callbacks = int(after.rotor_calls) - int(before.rotor_calls)})
		b.free()
		s.free()
	NativeConfiguration.freeze_guarded_configuration = true
	if results.size() != 3:
		return
	var native: Dictionary = results[0]
	var reference: Dictionary = results[1]
	var foreign: Dictionary = results[2]
	var detail := "native %s / reference %s / foreign %s" % [str(native).left(300), str(reference).left(300),
		str(foreign).left(300)]
	print("NK11B_FAULT %s native fault='%s' answers=%d callbacks=%d; reference fault='%s' callbacks=%d; foreign callbacks=%d" % [
		spec, native.fault, native.answers, native.callbacks, reference.fault, reference.callbacks, foreign.callbacks])
	_check(spec + " fault: the heavy rotor binds natively only with the switch on", native.bound and not reference.bound, detail)
	_check(spec + " fault: same tick and restored state", native.snapshot == reference.snapshot and native.tick == reference.tick
		and foreign.snapshot == reference.snapshot, detail)
	_check(spec + " fault: every side refuses the tick with the same reason", not native.fault.is_empty()
		and native.fault == reference.fault and foreign.fault == reference.fault, detail)
	if native.fault != FAULT:
		# The heavy rotor's joint stage refuses first (coupled sources); the rotor check is never reached.
		_check(spec + " fault: the stage refuses before the rotor check on every side", native.fault == JOINT_FAULT
			and native.answers + native.callbacks + reference.callbacks + foreign.callbacks == 0, detail)
		return
	_rotor_faults += 1
	_check(spec + " fault: the native side decided without the callback", native.calls == 1 and native.answers == 1
		and native.callbacks == 0 and reference.answers == 0 and reference.callbacks == 1, detail)
	_check(spec + " fault: another owner's callback is called and faults alike", foreign.answers == 0 and foreign.callbacks == 1,
		detail)


## Editing the bound inertia mid-flight: the configuration guard refuses the next tick on both sides before integration.
func _guard_case(spec: String) -> void:
	NativeConfiguration.freeze_guarded_configuration = false
	var pair: Array = []
	for native_rotor: bool in [true, false]:
		var s := _session(spec, Flight.START_AIRBORNE, native_rotor)
		if s == null:
			_check(spec + " guard: the session starts", false)
			for other: Node in pair:
				other.free()
			NativeConfiguration.freeze_guarded_configuration = true
			return
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.5}
		pair.append(s)
	NativeConfiguration.freeze_guarded_configuration = true
	for i: int in 20:
		for s: Node in pair:
			_tick(s)
	var before: Array = []
	for s: Node in pair:
		before.append(_stats(s))
		var prop: Dictionary = s.aircraft.model.propulsion
		prop.rotor_inertia = float(prop.rotor_inertia) * 2.0
		_tick(s)
	var calls: Array = [int(_stats(pair[0]).calls) - int(before[0].calls), int(_stats(pair[1]).calls) - int(before[1].calls)]
	var detail := "faults '%s' / '%s', kernel ticks %s" % [pair[0].sim.fault_reason, pair[1].sim.fault_reason, calls]
	print("NK11B_GUARD %s %s" % [spec, detail])
	_check(spec + " guard: the edited inertia refuses the next tick on both sides before integration",
		not pair[0].sim.fault_reason.is_empty() and _snapshot(pair[0]) == _snapshot(pair[1]) and calls == [0, 0], detail)
	for s: Node in pair:
		s.free()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])
	else:
		print("ok ", label)

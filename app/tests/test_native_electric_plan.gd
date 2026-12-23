extends SceneTree
## NK-11a: the native tick integrator binds FlightSession.native_electric_step_plan's configuration-fixed entries at
## installation (battery dynamic, combined rotor index, pack supervision) and counts the contact pieces itself from the
## NK-6u substep plan, the tick's body and its aux, so the session's own `_electric_step` tick no longer calls the plan.
## `_supervise_pack` stays a callback. For the finite-pack Stik 6S and Extra 300 (where offered), and the Ugly Stik 60
## (stepped without the electric policy, so never bound):
## 1. the binding: bound with the switch on where _electric_step steps the model, not with it off;
## 2. two native sessions, one with native_electric_plan_enabled = false, stay byte-identical every tick through a
##    runway takeoff (the stock gear's stiffness-derived contact pieces), a takeoff on a synthetic 3-substep gear, an
##    airborne climb into battery exhaustion and an unpowered landing (the switch off for 300 ticks mid-flight), and
##    the kernel counts one native plan and no plan call per kernel tick, the reference the reverse;
## 3. the refusals: native_electric_step_enabled cleared mid-flight keeps the reference policy (no kernel tick), as
##    test_native_tick_driver expects; with the RC circuit installed the kernel still answers every plan, and
##    both sessions stay byte-identical;
## 4. the guard: replacing the bound battery mid-flight refuses the next tick on both sides before the kernel runs.
## Skips (passes) without a library that binds the electric plan.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const NativeConfiguration := preload("res://sim/native/native_configuration.gd")
const RB := preload("res://physics/rigid_body.gd")
const Track := preload("res://physics/ground_vehicle/airfield_track.gd")
const AIRCRAFT := ["stik-electric-6s@pack", "jensen-das-ugly-stik-60", "extra-300-electric@pack"]

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _run() -> void:
	var status: Dictionary = NativeStage.library_status()
	if not status.get("ok", false) or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"prepare_electric_plan"):
		print("NK11A_ELECTRIC_SKIP no native library that binds the electric plan")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var flown := 0
	for spec: String in AIRCRAFT:
		var parts: PackedStringArray = spec.split("@")
		if parts.size() > 1 and not Catalog.has_battery_mode(parts[0], parts[1]):
			print("NK11A_ELECTRIC_ABSENT %s" % spec)
			continue
		var probe := _session(spec, Flight.START_RUNWAY, true)
		if probe == null:
			_check(spec + ": a native session starts", false)
			continue
		var bound: bool = probe._native_stage._electric_plan_bound
		var plan: PackedInt64Array = probe.native_electric_plan_binding()
		var policy: bool = probe.sim.model.step_policy == Callable(probe, "_electric_step")
		print("NK11A_ELECTRIC_BINDING %s family=%s electric_policy=%s bound=%s binding=%s stock gear substeps=%s" % [spec,
			probe._native_stage._family, policy, bound, plan, probe.native_substep_plan().get("gear_count")])
		_check(spec + ": bound exactly when the session's own _electric_step steps the model", bound == policy
			and plan.size() == (3 if policy else 0))
		probe.free()
		if not bound:
			continue
		flown += 1
		_pair(spec, Flight.START_RUNWAY, "takeoff", 1440)
		_pair(spec, Flight.START_RUNWAY, "contact", 1440)
		_pair(spec, Flight.START_AIRBORNE, "battery", 2400)
		_pair(spec, Flight.START_AIRBORNE, "landing", 1440)
		_refusals(spec)
		_overlay_case(spec)
		_guard_case(spec)
	_check("the finite-pack fleet flew", flown >= 2, str(flown))
	print("native electric plan: %d checks, %d failed" % [_checks, _failures])
	if _failures == 0 and _checks > 0:
		print("NK11A_ELECTRIC_PLAN_OK")
	quit(1 if _failures > 0 or _checks == 0 else 0)


func _session(spec: String, start: String, native_plan: bool, edit := Callable()) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.start_choice = start
	s.native_electric_plan_enabled = native_plan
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
	if not s.is_flyable() or s.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE \
			or s.sim._native_integrator() == null:
		s.free()
		return null
	return s


## A synthetic fixed gear that declares 3 contact substeps, re-prepared into the native stage at an accepted boundary.
func _contact_gear(s: Node) -> void:
	if not s.aircraft.model.get("landing_gear") is Dictionary or s.aircraft.model.landing_gear.is_empty():
		return
	var gear: Dictionary = s.aircraft.model.landing_gear
	gear.substeps = 3
	gear.reach = 0.6
	s._prepare_stage_backend()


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
	match scenario:
		"takeoff", "contact":
			return {roll = 0.0, pitch = 0.25 if tick > 480 else 0.0, yaw = 0.05, throttle = 1.0}
		"battery":
			return {roll = 0.0, pitch = 0.1, yaw = 0.0, throttle = 1.0}
	return {roll = 0.0, pitch = -0.05, yaw = 0.02, throttle = 0.0}


func _pair(spec: String, start: String, scenario: String, ticks: int) -> void:
	var label := "%s %s" % [spec, scenario]
	var edit: Callable = _contact_gear if scenario == "contact" else Callable()
	NativeConfiguration.freeze_guarded_configuration = scenario != "contact"
	var native := _session(spec, start, true, edit)
	var reference := _session(spec, start, false, edit)
	NativeConfiguration.freeze_guarded_configuration = true
	if native == null or reference == null:
		_check(label + ": both sessions start", false)
		for s: Variant in [native, reference]:
			if s != null:
				s.free()
		return
	_check(label + ": the reference session does not bind", not reference._native_stage._electric_plan_bound)
	var pair: Array = [native, reference]
	if scenario == "landing":
		for s: Node in pair:
			var body: PackedFloat64Array = s.sim.state.duplicate()
			body[RB.POS + 2] = minf(body[RB.POS + 2], -3.0)
			body[RB.VEL] = 15.0
			body[RB.VEL + 2] = 2.0
			s.sim.reset(body)
	elif scenario == "battery" and native.battery_is_dynamic():
		var charge: int = native._rotor_index() + 1 # the remaining pack charge (C) follows the rotor
		for s: Node in pair:
			s.sim.continuous[charge] = 4.0
			if s.sim.model.block_aux.is_valid():
				s.sim.aux = s.sim.model.block_aux.call(s.sim.continuous.duplicate(), s.sim.aux.duplicate())
	var holder := {tick = 0}
	for s: Node in pair:
		s.read_raw = func() -> Dictionary: return _controls(scenario, holder.tick)
	var before: Array = [_stats(native), _stats(reference)]
	var mismatched := -1
	var flown := 0
	var pieces := {}
	var events := {}
	var toggled := 0
	for tick: int in ticks:
		holder.tick = tick
		if scenario == "landing" and tick in [300, 600]:
			native.native_electric_plan_enabled = tick == 600 # switched off for 300 ticks mid-flight
		if scenario == "landing" and not native.native_electric_plan_enabled:
			toggled += 1
		_tick(native)
		_tick(reference)
		flown += 1
		for event: Dictionary in native.sim.last_events:
			events[str(event.type)] = int(events.get(str(event.type), 0)) + 1
		if _snapshot(native) != _snapshot(reference):
			mismatched = tick
			break
		if not native.sim.fault_reason.is_empty() or not native.crash.is_empty():
			break
	var after: Array = [_stats(native), _stats(reference)]
	var calls: Array = []
	var answers: Array = []
	var plan_calls: Array = []
	for i: int in 2:
		calls.append(int(after[i].calls) - int(before[i].calls))
		answers.append(int(after[i].get("electric_plan_answers", 0)) - int(before[i].get("electric_plan_answers", 0)))
		plan_calls.append(int(after[i].get("electric_plan_calls", 0)) - int(before[i].get("electric_plan_calls", 0)))
	var multi: int = int(after[0].get("electric_plan_pieces", 0)) - int(before[0].get("electric_plan_pieces", 0))
	var detail := "ticks %d kernel ticks %s native plans %s plan calls %s multi-piece %d events %s fault '%s' crash %s" % [
		flown, calls, answers, plan_calls, multi, events, native.sim.fault_reason, not native.crash.is_empty()]
	print("NK11A_ELECTRIC_COUNTERS %s %s" % [label, detail])
	_check(label + ": every tick byte-identical with and without the bound plan", mismatched < 0,
		"diverged at tick %d; %s" % [mismatched, detail])
	_check(label + ": the kernel integrated the ticks", calls[0] >= flown - 1 and calls[0] > 100
		and calls[1] == calls[0], detail)
	_check(label + ": the native session called the plan only while its switch was off", answers[0] == calls[0] - toggled
		and plan_calls[0] == toggled and (scenario != "landing" or toggled == 300), detail)
	_check(label + ": the session counters read the kernel's",
		native._native_stage.native_electric_plan_answers == int(after[0].electric_plan_answers)
		and native._native_stage.native_electric_plan_eligible
			== int(after[0].electric_plan_answers) + int(after[0].electric_plan_calls), detail)
	_check(label + ": the reference session called the plan every kernel tick", answers[1] == 0 and plan_calls[1] == calls[1],
		detail)
	# Stock gear derives its substeps from its stiffness (aircraft_data.gd): the finite-pack fleet's own gear counts
	# several contact pieces on the runway, as the synthetic gear does.
	if scenario in ["takeoff", "contact"] and native.battery_is_dynamic():
		_check(label + ": the bound plan counted several contact pieces", multi > 0, detail)
	if scenario == "battery" and native.battery_is_dynamic():
		_check(label + ": the pack ran out through the located event", events.has("battery_exhausted"), detail)
	native.free()
	reference.free()


func _refusals(spec: String) -> void:
	var s := _session(spec, Flight.START_RUNWAY, true)
	if s == null:
		return
	s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.6}
	for i: int in 20:
		_tick(s)
	s.native_electric_step_enabled = false
	var before: Dictionary = _stats(s)
	for i: int in 20:
		_tick(s)
	var after: Dictionary = _stats(s)
	_check(spec + ": the step hook cleared mid-flight keeps the reference policy", int(after.calls) == int(before.calls)
		and s.sim.tick == 40 and s.sim.fault_reason.is_empty(), str(after))
	_check(spec + ": the bound plan refuses with the step hook cleared and the session's plan refuses the tick",
		int(after.electric_plan_answers) == int(before.electric_plan_answers)
		and int(after.electric_plan_calls) - int(before.electric_plan_calls) == 20, str(after))
	s.free()


## NK-15: with the RC circuit installed for the flight, the kernel's own plan counts the contacts over its relief, for a
## dynamic battery and for a fixed bus. A circuit replaced behind the guard refuses the next tick on both sides.
func _overlay_case(spec: String) -> void:
	var track: Dictionary = Track.load_default().track
	var install := func(s: Node) -> void:
		s.set_rc_track(track)
		s._prepare_stage_backend()
	var pair: Array = []
	for native_plan: bool in [true, false]:
		var s := _session(spec, Flight.START_RUNWAY, native_plan, install)
		if s == null:
			_check(spec + " overlay: the session starts", false)
			for other: Node in pair:
				other.free()
			return
		s.read_raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.6}
		pair.append(s)
	var before: Dictionary = _stats(pair[0])
	var mismatched := -1
	for i: int in 80:
		for s: Node in pair:
			_tick(s)
		if _snapshot(pair[0]) != _snapshot(pair[1]):
			mismatched = i
			break
	var after: Dictionary = _stats(pair[0])
	var calls: int = int(after.calls) - int(before.calls)
	var answers: int = int(after.electric_plan_answers) - int(before.electric_plan_answers)
	var plan_calls: int = int(after.electric_plan_calls) - int(before.electric_plan_calls)
	var detail := "kernel ticks %d native plans %d plan calls %d dynamic %s mismatch at %d fault '%s'" % [calls, answers,
		plan_calls, pair[0].battery_is_dynamic(), mismatched, pair[0].sim.fault_reason]
	print("NK11A_ELECTRIC_OVERLAY %s %s" % [spec, detail])
	_check(spec + " overlay: byte-identical with the circuit on both sides", mismatched < 0 and calls > 0
		and not pair[0]._rc_track.is_empty(), detail)
	_check(spec + " overlay: the kernel answers every plan", answers == calls and plan_calls == 0, detail)
	var other_track := track.duplicate(true)
	other_track.pad_height_m = float(other_track.pad_height_m) + 0.001
	for s: Node in pair:
		var tick: int = s.sim.tick
		s.environment.terrain_overlay = other_track
		_tick(s)
		_check(spec + " overlay: a circuit replaced behind the guard refuses the tick", s.sim.tick == tick
			and not str(s.sim.fault_reason).is_empty(), str(s.sim.fault_reason))
	for s: Node in pair:
		s.free()


## Replacing the bound battery mid-flight: the configuration guard refuses the next tick on both sides before
## integration, so the binding's stale entries are never used.
func _guard_case(spec: String) -> void:
	NativeConfiguration.freeze_guarded_configuration = false
	var pair: Array = []
	for native_plan: bool in [true, false]:
		var s := _session(spec, Flight.START_AIRBORNE, native_plan)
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
		if prop.get("battery") is Dictionary:
			var battery: Dictionary = prop.battery.duplicate(true)
			battery.kind = "none"
			prop.battery = battery
		else:
			prop.battery = {kind = "none"}
		_tick(s)
	var calls: Array = [int(_stats(pair[0]).calls) - int(before[0].calls), int(_stats(pair[1]).calls) - int(before[1].calls)]
	var guarded: bool = pair.all(func(s: Node) -> bool:
		return str(s.stage_backend_error).contains("configuration changed"))
	var detail := "faults '%s' / '%s', backend errors '%s' / '%s', kernel ticks %s" % [pair[0].sim.fault_reason,
		pair[1].sim.fault_reason, pair[0].stage_backend_error, pair[1].stage_backend_error, calls]
	print("NK11A_ELECTRIC_GUARD %s %s" % [spec, detail])
	_check(spec + " guard: the configuration guard refuses the replaced battery's next tick on both sides",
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

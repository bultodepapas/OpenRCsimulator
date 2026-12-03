extends SceneTree
## NK-11e: the pre-tick guard's shared answers (FlightSession.native_pretick_share_enabled), each exact.
## - Readiness: a guard that began ready and neither crashed nor struck the propeller returns without asking
##   _flight_ready() and the state's validity again.
## - Propeller: with a lake, the native strike proof is asked before _prop_disc_clear's lake validation.
## - Finite fuel: the guard's finite_fuel_is_active() is kept for the aircraft a native preparation froze.
## For the glow Stik, Corsair, Avanti, finite-pack electric Stik and Ugly Stik, four sessions fly each case tick by
## tick: native with the switch on and off, and the GDScript reference backend with it on and off. After every tick
## the simulation (tick, state, previous, continuous, aux, modes, loads, fault, pause, inputs) and the session's
## published and pending contact, crash and strike fields are byte-identical across all four; the native pair's
## checkpoints too. Cases: airborne, takeoff roll, hard landing (gear collapse), nose-over propeller strike, wingtip
## scrape and a glide into the lake.
## Also: the kernel's own call counts show one state_valid crossing fewer per tick with the switch on and the native
## propeller proof asked first; the kept finite-fuel answer follows an aircraft change on the same session; a lake and
## a propeller disc written in place between frames fly identically on and off; and a contact-event observer that ends
## the flight's readiness on a propeller strike is seen with the switch on, as with it off.
## --require-native (or OPENRC_REQUIRE_NATIVE=1) fails without a verified native library; otherwise that is a visible
## skip. "NK11E_PRETICK_SHARE_NATIVE verdict=pass" is printed only after the native checks pass.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const CollisionSetup := preload("res://scenery/collision_setup.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const HullContact := preload("res://physics/hull_contact.gd")
const RB := preload("res://physics/rigid_body.gd")
const M := preload("res://physics/math3d.gd")

const FLEET := ["stik-glow-61fx-2t", "f4u-corsair-250", "sebart-avanti-s-a200-p100rx", "stik-electric-6s",
	"jensen-das-ugly-stik-60"]
const CASES := {airborne = 480, roll = 720, hard_landing = 480, nose_over = 240, scrape = 360, lake = 1200}

var _checks := 0
var _failures := 0
var _field: Dictionary
var _lake: Dictionary
var _world: Dictionary
var _totals := {}


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _require_native() -> bool:
	return "--require-native" in OS.get_cmdline_user_args() or OS.get_environment("OPENRC_REQUIRE_NATIVE") == "1"


func _run() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	_world = CollisionSetup.build(_field).get("world", {})
	var probe := _session("jensen-das-ugly-stik-60", true, NativeStage.BACKEND_NATIVE, Flight.START_RUNWAY)
	var native: bool = probe != null and probe.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE
	if probe != null:
		probe.free()
	if not native:
		print("NK11E_PRETICK_SHARE_SKIP no native session")
		_check("a native session is available (--require-native)", not _require_native())
		_finish(false)
		return
	for id: String in FLEET:
		for scenario: String in CASES:
			_parity(id, scenario)
	for id: String in ["jensen-das-ugly-stik-60", "f4u-corsair-250"]:
		_spy(id)
	_aircraft_change()
	_written_lake_and_disc("jensen-das-ugly-stik-60")
	_strike_observer("jensen-das-ugly-stik-60")
	_finish(true)


func _finish(native: bool) -> void:
	print("NK11E_TOTALS %s" % str(_totals))
	print("native pretick share: %d checks, %d failed" % [_checks, _failures])
	if native and _failures == 0:
		print("NK11E_PRETICK_SHARE_NATIVE verdict=pass")
	quit(1 if _failures > 0 else 0)


func _session(id: String, share: bool, backend: String, start: String) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.physics_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.cost_observations_enabled = true
	s.native_pretick_share_enabled = share
	s.start_choice = start
	s.setup_stage_backend(backend)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	if not _world.is_empty():
		s.set_collision_world(_world)
	s.set_lake_context(_lake)
	s.reset()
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
		sim.fault_reason, sim.paused, sim.inputs])


## Everything the session publishes or keeps pending about contacts, crashes and strikes, and the flight's status.
func _fields(s: Node) -> PackedByteArray:
	return var_to_bytes(_plain([s.crash, s.prop_strike, s.soft_contacts, s.contact_events(), s.engine_running,
		s.pause_reason, s._active_hull_ids, s._contact_tick, s._pending_contact_tick, s._pending_crash_state,
		s._pending_scenery_event, s._pending_lake_event, s._pending_crash, s._last_scenery_event, s._last_lake_event,
		s._cost_support_previous, s._cost_support_tick, s._soft_contacts_cache_tick, s._soft_contacts_cache_previous,
		s._soft_contacts_cache_state, s.commands, s.raw, s.stage_backend_error, s.statistics_generation]))


## The value with every object replaced by its script variables, recursively (object IDs differ between sessions).
func _plain(value: Variant) -> Variant:
	if value is Object:
		var out := {}
		for property: Dictionary in (value as Object).get_property_list():
			if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
				out[property.name] = _plain((value as Object).get(property.name))
		return out
	if value is Dictionary:
		var out := {}
		for key: Variant in value:
			out[key] = _plain(value[key])
		return out
	if value is Array:
		return (value as Array).map(_plain)
	return value


func _raw_for(scenario: String) -> Callable:
	match scenario:
		"roll":
			return func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 1.0}
		"hard_landing":
			return func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = -1.0}
		"nose_over":
			return func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 1.0}
		"scrape":
			return func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.3}
	return func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}


## Poses the resting runway state for a case; false when the case does not apply.
func _pose(s: Node, scenario: String) -> bool:
	var rest: PackedFloat64Array = s.sim.state.duplicate()
	var state := rest.duplicate()
	match scenario:
		"lake":
			state = s.start.state.duplicate()
			state[RB.POS] = 110.0
			state[RB.POS + 1] = 125.0
			state[RB.POS + 2] = -10.0
		"hard_landing":
			state[RB.POS + 2] -= 1.2
			state[RB.VEL + 2] = 7.0 # body-down sink onto the gear
		"nose_over", "scrape":
			# Tilt the resting airplane (nose-down, or rolled) until the disc or a hull point sits 1 cm above the
			# runway, moving forward at 4 m/s.
			var angle := 0.0
			var found := false
			while angle > -1.2:
				angle -= 0.002
				var turn := M.q_from_euler(0, angle, 0) if scenario == "nose_over" else M.q_from_euler(0, 0, angle)
				var qn := M.q_mul(RB._att(rest), turn)
				for k in 4:
					state[RB.ATT + k] = qn[k]
				var depth: float = HullContact.prop_disc_depth(state, s._prop_disc).depth if scenario == "nose_over" \
					else _hull_depth(state, s.aircraft.model.crash_hull)
				if depth > -0.01:
					found = true
					break
			if not found:
				return false
			var forward := M.q_rotate(M.q_conj(RB._att(state)), M.v3(4.0, 0.0, 0.3))
			for k in 3:
				state[RB.VEL + k] = forward[k]
	s.sim.state = state
	s.sim.previous = state.duplicate()
	return true


func _hull_depth(state: PackedFloat64Array, hull: PackedFloat64Array) -> float:
	var deepest := -INF
	var q := RB._att(state)
	for i in range(0, hull.size(), 3):
		var p := M.q_rotate(q, M.v3(hull[i], hull[i + 1], hull[i + 2]))
		deepest = maxf(deepest, state[RB.POS + 2] + p[2])
	return deepest


func _parity(id: String, scenario: String) -> void:
	var start: String = Flight.START_RUNWAY if scenario in ["roll", "hard_landing", "nose_over", "scrape"] else ""
	if not start.is_empty() and not Flight.runway_aircraft_supported(id):
		print("NK11E_CASE %s %s n/a (no runway start)" % [id, scenario])
		return
	var sessions: Array[Node] = []
	for spec: Array in [[true, NativeStage.BACKEND_NATIVE], [false, NativeStage.BACKEND_NATIVE],
			[true, NativeStage.BACKEND_REFERENCE], [false, NativeStage.BACKEND_REFERENCE]]:
		var s := _session(id, spec[0], spec[1], start if not start.is_empty() else Flight.START_AIRBORNE)
		if s == null:
			_check("%s %s: session" % [id, scenario], false)
			for other: Node in sessions:
				other.free()
			return
		sessions.append(s)
	var backends := sessions.map(func(s: Node) -> String: return str(s.stage_backend_identity().backend))
	_check("%s %s: backends native, native, reference, reference" % [id, scenario], backends == [
		NativeStage.BACKEND_NATIVE, NativeStage.BACKEND_NATIVE, NativeStage.BACKEND_REFERENCE,
		NativeStage.BACKEND_REFERENCE], str(backends))
	var posed := true
	for s: Node in sessions:
		posed = _pose(s, scenario) and posed
		s.read_raw = _raw_for(scenario)
	if not posed:
		print("NK11E_CASE %s %s n/a (no pose)" % [id, scenario])
		for s: Node in sessions:
			s.free()
		return
	var same := true
	var first := ""
	var ticks := 0
	for i in int(CASES[scenario]):
		for s: Node in sessions:
			_tick(s)
		ticks += 1
		var expected_sim := _snapshot(sessions[0])
		var expected_fields := _fields(sessions[0])
		for k in range(1, 4):
			if _snapshot(sessions[k]) != expected_sim or _fields(sessions[k]) != expected_fields:
				same = false
				first = "tick %d session %d" % [sessions[0].sim.tick, k]
				break
		if same and var_to_bytes(sessions[0].checkpoint()) != var_to_bytes(sessions[1].checkpoint()):
			same = false
			first = "tick %d native checkpoints" % sessions[0].sim.tick
		if not same or not sessions[0].crash.is_empty() or sessions[0].sim.paused:
			break
	_check("%s %s: on/off, native/reference byte-identical every tick" % [id, scenario], same, first)
	var a: Node = sessions[0]
	var key := "%s %s" % [id, scenario]
	_totals[key] = [a.native_pretick_ready_answers, a.native_pretick_ready_calls, a.native_pretick_prop_answers,
		a.native_pretick_prop_calls, a.native_pretick_fuel_answers, a.native_pretick_fuel_calls]
	_check(key + ": the switch off counts nothing", sessions[1].native_pretick_share_calls == 0
		and sessions[3].native_pretick_share_calls == 0)
	_check(key + ": the reference backend has no native propeller answer or kept fuel fact",
		sessions[2].native_pretick_prop_answers == 0 and sessions[2].native_pretick_fuel_answers == 0)
	_check(key + ": the kept finite-fuel answer serves every native guard after the first",
		a.native_pretick_fuel_answers >= a.native_pretick_fuel_calls - 1 and a.native_pretick_fuel_calls > 0,
		str(_totals[key]))
	if scenario in ["airborne", "roll", "lake"]:
		_check(key + ": readiness reused on every guard", a.native_pretick_ready_calls == ticks
			and a.native_pretick_ready_answers == ticks, str(_totals[key]))
	if scenario == "nose_over":
		_check(key + ": the propeller strikes", not a.prop_strike.is_empty())
	print("NK11E_CASE %s ticks=%d crash=%s why=%s strike=%s contacts=%d counters=%s" % [key, ticks,
		str(not a.crash.is_empty()), str(a.crash.get("why", "")), str(a.prop_strike.get("tick", "-")),
		a.contact_events().events.size(), str(_totals[key])])
	for s: Node in sessions:
		s.free()


func _calls(s: Node, method: String) -> int:
	var stats: Dictionary = s._native_stage.method_stats()
	var names: Array = Array(stats.get("names", []))
	var index := names.find(method)
	return int(stats.calls[index]) if index >= 0 else -1


## The kernel counts its own calls: with the switch on the guard crosses for state_valid once per tick instead of
## twice, and asks the native propeller proof first, airborne too, where _prop_disc_clear answers with it off.
func _spy(id: String) -> void:
	for scenario: String in ["airborne", "roll"]:
		var start: String = Flight.START_RUNWAY if scenario == "roll" else Flight.START_AIRBORNE
		var on := _session(id, true, NativeStage.BACKEND_NATIVE, start)
		var off := _session(id, false, NativeStage.BACKEND_NATIVE, start)
		var ticks := 240
		var calls := []
		for s: Node in [on, off]:
			s.read_raw = _raw_for(scenario)
			_tick(s) # past tick 0, whose guard has no published endpoint
			s._native_stage.reset_method_stats(true)
			for i in ticks:
				_tick(s)
			calls.append([_calls(s, "state_valid"), _calls(s, "stage_prop_strike_clear")])
			s._native_stage.reset_method_stats(false)
		_check("%s %s spy: same flight" % [id, scenario], _snapshot(on) == _snapshot(off) and _fields(on) == _fields(off))
		_check("%s %s spy: one state_valid crossing fewer per tick" % [id, scenario],
			calls[1][0] - calls[0][0] == ticks, str(calls))
		if scenario == "airborne":
			_check("%s airborne spy: the native propeller proof answers first" % id, calls[0][1] == ticks
				and calls[1][1] == 0, str(calls))
		else:
			_check("%s roll spy: the native propeller proof is asked once per tick either way" % id,
				calls[0][1] == ticks and calls[1][1] == ticks, str(calls))
		print("NK11E_SPY %s %s ticks=%d state_valid on=%d off=%d stage_prop_strike_clear on=%d off=%d" % [id, scenario,
			ticks, calls[0][0], calls[1][0], calls[0][1], calls[1][1]])
		on.free()
		off.free()


## The kept finite-fuel answer belongs to the frozen aircraft: after the session sets up another aircraft it equals a
## fresh finite_fuel_is_active() on every tick, and the pair flies identically on and off.
func _aircraft_change() -> void:
	var on := _session("jensen-das-ugly-stik-60", true, NativeStage.BACKEND_NATIVE, Flight.START_AIRBORNE)
	var off := _session("jensen-das-ugly-stik-60", false, NativeStage.BACKEND_NATIVE, Flight.START_AIRBORNE)
	var kept_matches := true
	var same := true
	for id: String in ["jensen-das-ugly-stik-60", "stik-glow-61fx-2t", "stik-electric-6s"]:
		for s: Node in [on, off]:
			if s.expected_aircraft_id != id:
				s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
				s.set_field(_field)
				s.set_collision_world(_world)
				s.set_lake_context(_lake)
				s.reset()
				if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
					s.glow_start()
			s.read_raw = _raw_for("airborne")
		for i in 60:
			_tick(on)
			_tick(off)
			if on._kept_finite_fuel() != on.finite_fuel_is_active():
				kept_matches = false
			if _snapshot(on) != _snapshot(off) or _fields(on) != _fields(off):
				same = false
		_check("after setting up %s: native on both" % id, on.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE)
	_check("the kept finite-fuel answer follows each aircraft", kept_matches)
	_check("aircraft changes fly identically on and off", same)
	_check("the kept finite-fuel answer is used", on.native_pretick_fuel_answers > 0, str(on.native_pretick_fuel_answers))
	on.free()
	off.free()


## The frozen lake's and the propeller disc's packed arrays written in place between frames: the switch on and off
## still decide identically, through to the configuration guard's refusal of the next native tick.
func _written_lake_and_disc(id: String) -> void:
	for target: String in ["lake", "disc"]:
		var on := _session(id, true, NativeStage.BACKEND_NATIVE, Flight.START_RUNWAY)
		var off := _session(id, false, NativeStage.BACKEND_NATIVE, Flight.START_RUNWAY)
		for s: Node in [on, off]:
			s.read_raw = _raw_for("roll")
		for i in 60:
			_tick(on)
			_tick(off)
		for s: Node in [on, off]:
			if target == "lake":
				var bank: PackedFloat64Array = s._lake.bank_ne_m
				for k in bank.size():
					bank[k] += 1.0
			else:
				var hub: PackedFloat64Array = s._prop_disc.hub
				hub[2] += 0.05
		var same := true
		for i in 30:
			_tick(on)
			_tick(off)
			if _snapshot(on) != _snapshot(off) or _fields(on) != _fields(off):
				same = false
				break
		_check("%s: a %s written in place between frames flies identically on and off" % [id, target], same)
		print("NK11E_WRITTEN %s %s tick=%d paused=%s error=%s" % [id, target, on.sim.tick, str(on.sim.paused),
			on.stage_backend_error])
		on.free()
		off.free()


## A contact-event observer of the pre-tick strike ends the flight's readiness: the guard must not reuse the readiness
## it began with.
func _strike_observer(id: String) -> void:
	var results := []
	for share: bool in [true, false]:
		var s := _session(id, share, NativeStage.BACKEND_NATIVE, Flight.START_RUNWAY)
		var configured: bool = s.configure_external_driver()
		_pose(s, "nose_over")
		s.contact_events_changed.connect(func() -> void:
			if not s.prop_strike.is_empty():
				s.surface_error = "test observer")
		var accepted := true
		var steps := 0
		while accepted and s.prop_strike.is_empty() and steps < CASES.nose_over:
			s.prepare_external_tick({roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 1.0})
			accepted = s.step_external_tick()
			steps += 1
		results.append([configured, accepted, s.sim.tick, s.prop_strike.is_empty(), s.surface_error,
			_snapshot(s), var_to_bytes(s.prop_strike)])
		s.free()
	# The struck guard's own answer refuses the tick: _flight_ready() is false after the observer ran.
	_check(id + ": a strike observer that ends readiness is seen on and off", results[0] == results[1]
		and results[0][0] == true and results[0][1] == false and results[0][3] == false, str(results))
	print("NK11E_STRIKE_OBSERVER %s %s" % [id, str(results[0].slice(0, 5))])

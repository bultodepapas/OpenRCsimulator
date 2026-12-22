extends SceneTree
## NK-6h/6i: the native stage may answer HullContact.terminal_at_properties for a liquid or glow aircraft's contact
## sample at fraction 0 only where the reference returns {ok, no event} (FlightSession._native_terminal_quiet).
## - Random tick pairs touching the field and the lake, with random start stores: every quiet answer matches the
##   reference's {ok, no event}; new penetrations, deep points and lake-covered points are left to the reference.
## - Takeoff rolls, a hard landing, a nose-over and a powered terminal disc hit agree with the answer on and off.
## Skips (passes) without a verified native library.

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const LakeLoader := preload("res://data/lake_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const HullContact := preload("res://physics/hull_contact.gd")
const ContactEvents := preload("res://sim/aircraft_contact_events.gd")
const LiquidFlight := preload("res://sim/liquid_fuel_flight.gd")
const LakeCollision := preload("res://sim/lake_collision.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")

const SAMPLES := 4000
var _checks := 0
var _failures := 0
var _rng := RandomNumberGenerator.new()
var _field: Dictionary
var _lake: Dictionary


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)


func _run() -> void:
	_rng.seed = 61627
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	var tested := 0
	var verified: bool = NativeStage.library_status().ok
	# Keep the earlier random sequences stable. The Gasser adds a four-substep taildragger.
	for id: String in ["f4u-corsair-250", "p51d-mustang-120", "stik-glow-61fx-2t", "stik-glow-fs64v-4t",
			"big-gasser-123"]:
		var probe := _session(id, true)
		if probe == null or probe.stage_backend_identity().backend != NativeStage.BACKEND_NATIVE \
				or not (probe._native_stage._liquid_terminal_bound or probe._native_stage._glow_terminal_bound):
			_check(id + ": verified library binds the terminal", not verified)
			print("NK6H_SKIP %s" % id)
			if probe != null:
				probe.free()
			continue
		tested += 1
		_soundness(probe, id)
		probe.free()
		_pair(id, "roll")
		_pair(id, "hard_landing")
		_pair(id, "nose_over")
		if id == "big-gasser-123":
			_pair(id, "held_pull_up")
	if tested == 0:
		print("NK6H_LIQUID_TERMINAL_SKIP no native liquid session")
	print("native liquid terminal: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _session(id: String, enabled: bool) -> Node:
	var s: Node = Flight.new()
	s.input_enabled = true
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.cost_observations_enabled = true
	s.native_terminal_quiet_enabled = enabled
	s.start_choice = Flight.START_RUNWAY
	s.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	if not s.aircraft.get("ok", false):
		s.free()
		return null
	s.set_field(_field)
	s.set_lake_context(_lake)
	s.reset()
	if s.glow_is_active() and not bool(s.glow_state().get("running", false)):
		s.glow_start()
	return s


func _soundness(s: Node, id: String) -> void:
	var glow: bool = s.glow_is_active()
	var limit: float
	var line_limit := 0.0
	var index: int
	if glow:
		var install: Dictionary = s.aircraft.model.propulsion.glow
		limit = float(install.total_capacity_kg)
		line_limit = float(install.get("feed_line", {}).get("capacity_kg", 0.0))
		index = 1
	else:
		var config: Dictionary = s.aircraft.model.propulsion.liquid_fuel
		limit = float(config.capacity_kg) - float(config.unusable_kg)
		index = s._liquid_index()
	var base_values: PackedFloat64Array = s.sim.continuous.duplicate()
	_rotation(s, id, base_values, index, glow)
	var bank := LakeCollision._polygon_bounds(_lake.bank_ne_m)
	var origin: PackedFloat64Array = s.sim.state.duplicate()
	var stats := {quiet = 0, reference_none = 0, unsound = 0, left = 0}
	for i in SAMPLES:
		var previous := origin.duplicate()
		if i % 4 == 0:
			previous[RB.POS] = lerpf(bank[0], bank[1], _rng.randf())
			previous[RB.POS + 1] = lerpf(bank[2], bank[3], _rng.randf())
		else:
			previous[RB.POS] += _rng.randf_range(-40.0, 40.0)
			previous[RB.POS + 1] += _rng.randf_range(-40.0, 40.0)
		# Mostly a rolling pose; one in five tilted or lowered so hull points touch, sink or newly penetrate.
		var rough: bool = i % 5 == 0
		previous[RB.POS + 2] += _rng.randf_range(-0.3, 0.3) if rough else _rng.randf_range(-0.02, 0.02)
		var q := Quaternion(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)).normalized(),
			_rng.randf_range(-0.8, 0.8) if rough else _rng.randf_range(-0.05, 0.05)).normalized() * Quaternion(previous[RB.ATT + 1], previous[RB.ATT + 2],
			previous[RB.ATT + 3], previous[RB.ATT])
		# Quaternion is 32-bit; renormalize in float64 so |q|^2 meets the terminal's 1e-9 attitude check.
		var c := [float(q.w), float(q.x), float(q.y), float(q.z)]
		var n: float = sqrt(c[0] * c[0] + c[1] * c[1] + c[2] * c[2] + c[3] * c[3])
		for k in 4:
			previous[RB.ATT + k] = c[k] / n
		for axis in 3:
			previous[RB.VEL + axis] = _rng.randf_range(-8.0, 8.0)
			previous[RB.RATE + axis] = _rng.randf_range(-2.0, 2.0)
		var state := previous.duplicate()
		for axis in 3:
			state[RB.POS + axis] += _rng.randf_range(-0.05, 0.05) if rough else _rng.randf_range(-0.003, 0.003)
		var before := base_values.duplicate()
		before[index] = _rng.randf_range(-0.05 * limit, 1.05 * limit) if i % 9 else NAN
		if glow and line_limit > 0.0:
			before[17] = _rng.randf_range(-0.05 * line_limit, 1.05 * line_limit)
		var after := before.duplicate()
		var sampler: Callable = s._contact_mass_sampler(before, after) if glow else LiquidFlight.contact_sampler(s, before, after)
		if not sampler.is_valid():
			continue # the reference never asks the terminal without a sampler
		var reference: Dictionary = HullContact.terminal_at_properties(previous, state, s._hull_contact, sampler.call(0.0))
		var none: bool = reference.get("ok", false) and int(reference.event.index) < 0
		if none:
			stats.reference_none += 1
		var quiet: int = s._native_stage.glow_terminal_quiet(previous, state, before[1], before[17]) if glow \
			else s._native_stage.liquid_terminal_quiet(previous, state, before[index])
		if quiet == 1:
			stats.quiet += 1
			if not none:
				stats.unsound += 1
		elif none:
			stats.left += 1
	_check(id + ": every quiet answer is the reference's {ok, no event}", stats.unsound == 0, str(stats))
	_check(id + ": the stage answers most quiet ticks", stats.quiet > SAMPLES / 4 and stats.quiet > stats.reference_none / 2,
		str(stats))
	print("NK6H_SOUNDNESS %s %s" % [id, str(stats)])


# Isolate the two attitude transforms. At fixed center height a banked wing enters by 1 mm,
# then clears on the reverse transition. A high closing speed makes a missed entry observable.
func _rotation(s: Node, id: String, stores: PackedFloat64Array, index: int, glow: bool) -> void:
	var level: PackedFloat64Array = s.sim.state.duplicate()
	var tilted := level.duplicate()
	var banked := level.duplicate()
	var q := M.q_from_euler(0.0, 0.0, 0.65)
	var slight := M.q_from_euler(0.0, 0.0, 0.1)
	var hull: PackedFloat64Array = s._hull_contact.points
	var reach := -INF
	for i in range(0, hull.size(), 3):
		reach = maxf(reach, M.q_rotate(q, hull.slice(i, i + 3))[2])
	for state: PackedFloat64Array in [level, tilted, banked]:
		state[RB.POS + 2] = 0.001 - reach
		state[RB.VEL + 2] = 30.0
	for i in 4:
		level[RB.ATT + i] = 1.0 if i == 0 else 0.0
		tilted[RB.ATT + i] = slight[i]
		banked[RB.ATT + i] = q[i]
	var sampler: Callable = s._contact_mass_sampler(stores, stores) if glow else LiquidFlight.contact_sampler(s, stores, stores)
	if not sampler.is_valid():
		_check(id + ": rotation mass sample", false)
		return
	for pair: Array in [[level, banked, true], [banked, level, false], [level, tilted, false]]:
		var reference := HullContact.terminal_at_properties(pair[0], pair[1], s._hull_contact, sampler.call(0.0))
		var quiet: int = s._native_stage.glow_terminal_quiet(pair[0], pair[1], stores[1], stores[17]) if glow \
			else s._native_stage.liquid_terminal_quiet(pair[0], pair[1], stores[index])
		_check(id + ": bank into contact, release or stay clear", reference.ok and (reference.event.index >= 0) == pair[2]
			and quiet == (0 if pair[2] else 1), str([pair[2], reference, quiet]))


func _tick(s: Node) -> void:
	var dt: float = s.sim.dt()
	s._physics_process(dt)
	s.sim._physics_process(dt)


func _pair(id: String, scenario: String) -> void:
	var a := _session(id, true)
	var b := _session(id, false)
	if a == null or b == null:
		_check(id + " " + scenario + " sessions load", false)
		if a != null:
			a.free()
		if b != null:
			b.free()
		return
	var raw := func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 1.0}
	if scenario == "hard_landing":
		for s: Node in [a, b]:
			var state: PackedFloat64Array = s.sim.state.duplicate()
			state[RB.POS + 2] -= 1.2
			state[RB.VEL + 2] = 7.0
			s.sim.state = state
			s.sim.previous = state.duplicate()
		raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.0, yaw = 0.0, throttle = 0.0}
	elif scenario == "nose_over":
		raw = func() -> Dictionary: return {roll = 0.0, pitch = -1.0, yaw = 0.0, throttle = 1.0}
	elif scenario == "held_pull_up":
		raw = func() -> Dictionary: return {roll = 0.0, pitch = 0.25, yaw = 0.0, throttle = 1.0}
	a.read_raw = raw
	b.read_raw = raw
	var same := true
	var first := ""
	var first_prop_contact := -1
	var gasser_nose := id == "big-gasser-123" and scenario == "nose_over"
	for i in 2000:
		_tick(a)
		_tick(b)
		if not a.sim.fault_reason.is_empty() or not b.sim.fault_reason.is_empty() \
				or (a.sim.tick != i + 1 and a.crash.is_empty()) or a.crash.is_empty() != b.crash.is_empty():
			same = false
			first = "unexpected stop at step %d: %s / %s" % [i + 1, a.sim.fault_reason, b.sim.fault_reason]
			break
		# A refused checkpoint returns {}. Two refusals cannot establish contact parity.
		var saved: Dictionary = a.checkpoint()
		if saved.is_empty() or var_to_bytes(saved) != var_to_bytes(b.checkpoint()):
			same = false
			first = "invalid or different checkpoint at tick %d" % a.sim.tick
			break
		if gasser_nose and first_prop_contact < 0:
			for event: Dictionary in saved.contact_state.events:
				if event.source == "hull" and event.contact_id == "probe_propeller_bottom" and event.lifecycle == "new":
					first_prop_contact = event.tick
					break
		if not a.crash.is_empty():
			break
	_check("%s %s: byte-identical with the quiet answer on and off" % [id, scenario], same, first)
	_check("%s %s: only the enabled stage answered" % [id, scenario],
		a.native_terminal_quiet_answers > (100 if scenario == "roll" else 0) and b.native_terminal_quiet_answers == 0,
		str([a.native_terminal_quiet_answers, b.native_terminal_quiet_answers]))
	if scenario == "hard_landing":
		var trigger := "hull_contact" if id == "p51d-mustang-120" else "gear_limit"
		_check(id + ": impact after a descent", a.sim.tick > 1 and not a.crash.is_empty() and a.crash.impact.trigger == trigger)
	elif scenario == "held_pull_up":
		var contacts: Dictionary = a.contact_events()
		var hits := 0
		for event: Dictionary in contacts.events:
			if event.format == ContactEvents.TERMINAL_PROP_FORMAT and event.tick == a.sim.tick \
					and event.measure.rpm == a.sim.aux[Flight.AUX_RPM]:
				hits += 1
		_check(id + ": simultaneous powered disc and hull contact freezes without an earlier cut",
			not a.crash.is_empty() and a.crash.impact.trigger == "hull_contact" and a.crash.impact.tick == a.sim.tick
			and contacts.tick == a.sim.tick and hits == 1 and a.prop_strike.is_empty() and a.engine_running)
	elif scenario == "nose_over":
		_check(id + ": strike without terminal crash", a.sim.tick == 2000 and not a.prop_strike.is_empty()
			and a.crash.is_empty() and not a.engine_running)
		if gasser_nose:
			_check(id + ": lower propeller probe touches on the strike tick",
				first_prop_contact > 0 and a.prop_strike.get("tick", -1) == first_prop_contact, str(first_prop_contact))
	print("NK6H_PAIR %s %s ticks=%d answers=%d crash=%s" % [id, scenario, a.sim.tick, a.native_terminal_quiet_answers,
		str(a.crash.get("why", ""))])
	a.free()
	b.free()

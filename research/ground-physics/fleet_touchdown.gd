## GP-04 / BG-09. Complete flight sessions from a lifted runway pose, with propulsion and aero.
## The shared ground-only experiment in aircraft_ground_scenarios.gd isolates wheel work instead.
extends SceneTree

const Flight := preload("res://sim/flight_session.gd")
const Catalog := preload("res://app_state/aircraft_catalog.gd")
const Field := preload("res://data/field_loader.gd")
const Stage := preload("res://sim/native_stage.gd")
const M := preload("res://physics/math3d.gd")
const RB := preload("res://physics/rigid_body.gd")
const Wheels := preload("res://physics/ground_wheels.gd")

const GASSER := "big-gasser-123"
const FLEET := ["jensen-das-ugly-stik-60", GASSER, "f4u-corsair-250", "p51d-mustang-120"]
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var original_hz := Engine.physics_ticks_per_second
	var field := Field.load_from()
	if not field.ok:
		printerr("Cannot load the runway")
		quit(1)
		return
	for id: String in FLEET:
		for fill: float in ([1.0, 0.5] if id == GASSER else [1.0]):
			for gap: float in [0.1, 0.3]:
				_case(id, fill, gap, 0.0, field.field)
	for bank: float in [-5.0, -2.0, 2.0, 5.0]:
		_case("f4u-corsair-250", 1.0, 0.3, bank, field.field)
	# The solved runway pose already has a small bank. Separate offsets from equal absolute angles.
	for bank: float in [-2.0, 2.0]:
		_case("f4u-corsair-250", 1.0, 0.3, bank, field.field, true)
	Engine.physics_ticks_per_second = original_hz
	print("Fleet touchdown: %d failures" % failures)
	quit(1 if failures else 0)


func _case(id: String, fill: float, gap: float, bank: float, field: Dictionary, absolute := false) -> void:
	Engine.physics_ticks_per_second = 240
	var baseline := _drop(id, fill, gap, Stage.BACKEND_REFERENCE, field, bank, absolute)
	var rows: Array[Dictionary] = []
	for hz: int in [240, 480, 960]:
		Engine.physics_ticks_per_second = hz
		var result := _drop(id, fill, gap, Stage.BACKEND_NATIVE, field, bank, absolute)
		if result.is_empty() or baseline.is_empty():
			continue
		rows.append(result)
		if hz == 240 and (result.sha256 != baseline.sha256 or result.limit != baseline.limit):
			failures += 1
			printerr("FAIL native/reference state or contact history differs: ", result)
	if rows.size() == 3:
		_compare(rows[0], rows[2])
		_compare(rows[1], rows[2])


func _compare(row: Dictionary, fine: Dictionary) -> void:
	# First positive endpoint load can move by one sample. Compare position at the same elapsed time.
	var ratio: int = fine.hz / row.hz
	if row.limit != fine.limit or absi(row.first_tick * ratio - fine.first_tick) > ratio \
			or absi(row.ticks * ratio - fine.ticks) > ratio:
		failures += 1
		printerr("FAIL event or timing ", row, " vs ", fine)
		return
	if row.limit != "":
		return
	if absf(row.down_m - fine.down_m) >= 0.005 \
			or absf(row.rebound_mps - fine.rebound_mps) >= 0.05 \
			or absf(row.max_travel_fraction - fine.max_travel_fraction) >= 0.01 \
			or absf(row.peak_n - fine.peak_n) >= 0.03 * fine.peak_n:
		failures += 1
		printerr("FAIL refinement ", row, " vs ", fine)


func _drop(id: String, fill: float, gap: float, backend: String,
		field: Dictionary, bank: float, absolute: bool) -> Dictionary:
	var s := Flight.new()
	s.input_enabled = false
	s.crash_auto_restart = false
	s.soft_hull_contacts = true
	s.cost_observations_enabled = true
	s.start_choice = Flight.START_RUNWAY
	var ready := s.setup_stage_backend(backend)
	s.setup(Catalog.data_for(id, Catalog.default_battery_mode(id)), id)
	ready = ready and s.aircraft.get("ok", false) and s.set_field(field)
	if ready and fill != 1.0:
		ready = s.set_fuel_start_fill(fill)
	if ready:
		s.reset()
	var result := {}
	if ready and s.is_flyable() and s.start_error.is_empty() and s.stage_backend_identity().get("backend") == backend:
		result = _measure(s, gap, backend == Stage.BACKEND_NATIVE, bank, absolute)
	if result.is_empty():
		failures += 1
		printerr("FAIL ", id, " gap ", gap, " fill ", fill, " ", s.start_error, " ", s.stage_backend_status())
	else:
		result.merge({id=id, fill=fill, gap_m=gap, hz=Engine.physics_ticks_per_second, backend=backend})
		print("TOUCHDOWN ", JSON.stringify(result, "", true, true))
	s.free()
	return result


func _measure(s: Node, gap: float, native: bool, bank: float, absolute: bool) -> Dictionary:
	var x: PackedFloat64Array = s.sim.state.duplicate()
	var gear: Dictionary = s.current_landing_gear()
	var delta := deg_to_rad(bank)
	if absolute:
		delta -= M.q_to_euler(RB._att(x))[2]
	if delta != 0.0:
		var q := M.q_mul(RB._att(x), M.q_from_euler(0.0, 0.0, delta))
		for i in 4:
			x[RB.ATT + i] = q[i]
	var roll := rad_to_deg(M.q_to_euler(RB._att(x))[2])
	var compression := -INF
	for depth: float in s.gear_compressions(x):
		compression = maxf(compression, depth)
	# Set the gap after any body-axis roll offset. Keep the solved pitch and wheel state.
	x[RB.POS + 2] -= compression + gap
	if not is_finite(compression) or not s.sim.reset(x):
		return {}
	s.sim.set_paused(false)
	var kernel: Object = s._native_stage._native if native else null
	var before := int(kernel.tick_stats().answers) if native else 0
	var properties: Dictionary = s.mass_properties()
	if not properties.get("ok", false) or gear.get("contacts", []).is_empty():
		return {}
	var mass: float = properties.mass_kg
	if not is_finite(mass) or mass <= 0.0:
		return {}
	var first := -1
	var peak := 0.0
	var peak_tick := -1
	var spring_at_peak := 0.0
	var travel := 0.0
	var travel_wheel := ""
	var rebound := 0.0
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	var steps := roundi(0.5 * Engine.physics_ticks_per_second)
	var limit := ""
	for tick in steps + 1:
		s._physics_process(s.sim.dt())
		if s.sim.tick != tick or not s.sim.fault_reason.is_empty() or not s.prop_strike.is_empty():
			printerr("Unexpected stop or strike at ", tick, " ", s.sim.fault_reason, " ", s.crash.get("why", ""))
			return {}
		x = s.sim.state
		var force := 0.0
		var spring := 0.0
		for contact: Dictionary in gear.contacts:
			# Steering changes the tire heading only. Report endpoint normal loads, never substage maxima.
			var frame := Wheels.frame(x, contact, 0.0, s.ground_surfaces)
			if not is_finite(frame.normal_load) or not is_finite(frame.compression) or contact.max_compression <= 0.0:
				return {}
			force += frame.normal_load
			# Only count loaded contacts. The residual is the signed damper contribution after clamping.
			if frame.normal_load > 0.0:
				spring += contact.stiffness * frame.compression
			var fraction: float = frame.compression / contact.max_compression
			if fraction > travel:
				travel = fraction
				travel_wheel = contact.name
		if force > 0.0 and first < 0:
			first = tick
		if force > peak:
			peak = force
			peak_tick = tick
			spring_at_peak = spring
		rebound = maxf(rebound, -M.q_rotate(RB._att(x), RB._slice3(x, RB.VEL))[2])
		digest.update(var_to_bytes([x, s.sim.continuous, s.sim.aux, s.sim.modes, s.contact_events()]))
		if not s.crash.is_empty():
			var impact: Object = s.crash.impact
			if bank == 0.0 or impact.trigger != "gear_limit" or impact.tick != tick or impact.component_name == "":
				return {}
			limit = impact.component_name
			break
		if tick < steps:
			s.sim.step()
	var answers := int(kernel.tick_stats().answers) - before if native else 0
	if native and (not s._native_stage.owns_stage(s) or answers != s.sim.tick):
		return {}
	if first <= 0 or travel <= 0.0 or peak <= mass * 9.80665:
		return {}
	if limit == "" and (travel > 1.0 or rebound <= 0.0 or s.sim.tick != steps):
		return {}
	return {limit=limit, roll_deg=roll, roll_delta_deg=rad_to_deg(delta), absolute=absolute,
		mass_kg=mass, first_tick=first, peak_n=peak, max_travel_fraction=travel, rebound_mps=rebound,
		peak_tick=peak_tick, spring_at_peak_n=spring_at_peak, travel_wheel=travel_wheel,
		down_m=x[RB.POS + 2], ticks=s.sim.tick, native_answers=answers, sha256=digest.finish().hex_encode()}

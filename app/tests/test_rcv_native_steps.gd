## Installed RCV-46 gate. Require real session execution, not just an evaluator receipt.
extends SceneTree

const Vehicle := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const Nitro := preload("res://physics/ground_vehicle/nitro_dynamics.gd")
const Session := preload("res://sim/ground_vehicle/session.gd")
const NEUTRAL := {"throttle": 0.0, "steering": 0.0, "brake": 0.0, "reverse": false, "armed": true}
const DRIVE := {"throttle": 0.7, "steering": 0.15, "brake": 0.0, "reverse": false, "armed": true}

var checks := 0
var failures := 0


func _check(label: String, passed: bool) -> void:
	checks += 1
	if not passed:
		failures += 1
		push_error(label)


func _initialize() -> void:
	if Vehicle.native_method(&"integrate_body") == null or Vehicle.native_method(&"nitro_midpoint") == null:
		print("SKIP installed native ground integration unavailable")
		quit(0)
		return
	var track_verdict := ""
	for id in preload("res://vehicles/ground/vehicle_catalog.gd").IDS:
		if id == "neve-360" and Vehicle.native_method(&"evaluate_tracks_v2") == null:
			# A legacy build may still integrate trucks. It lacks the current track law.
			var fallback := Session.new()
			_check("legacy extension selects the tracked reference solver", fallback.prepare_default({}, id)
				and fallback.checkpoint().solver_identity.backend_identity.backend == Vehicle.BACKEND_GDSCRIPT_REFERENCE)
			fallback.free()
			track_verdict = "legacy_reference"
			continue
		_session(id)
		_wrapped_stage(id)
		_wall_stages(id)
		if id == "neve-360":
			track_verdict = "pass"
	_body_parity()
	_engine_parity()
	_nitro_braking()
	print("RCV native steps: %d checks, %d failed" % [checks, failures])
	if failures == 0:
		if not track_verdict.is_empty():
			print("RCV_NEVE_NATIVE verdict=" + track_verdict)
		print("RCV_NATIVE_STEPS verdict=pass")
	quit(0 if failures == 0 else 1)


func _session(id: String) -> void:
	var native_states: Array[PackedFloat64Array] = []
	for backend in ["", Vehicle.BACKEND_GDSCRIPT_REFERENCE]:
		var native: bool = backend == ""
		var session := Session.new()
		var ready := Vehicle.set_backend_override_for_tests(backend) and session.prepare_default({}, id) \
			and session.tick_once(NEUTRAL) and session.resume()
		_check(id + " prepares and arms", ready)
		if ready:
			var identity: Dictionary = session.checkpoint().solver_identity.backend_identity
			_check(id + " pins the selected backend", identity.backend == (Vehicle.BACKEND_NATIVE if native else backend))
			var body_before := Vehicle.native_body_steps
			var nitro_before := Nitro.native_midpoint_steps
			var match_tape := true
			for i in 48:
				if not session.tick_once(DRIVE if i < 36 else NEUTRAL):
					match_tape = false
					break
				var state := session.state_snapshot()
				if native:
					native_states.append(state)
				elif i >= native_states.size() or state.size() != native_states[i].size():
					match_tape = false
				else:
					for j in state.size():
						if absf(state[j] - native_states[i][j]) > 1.0e-7:
							match_tape = false
			_check(id + " reference and native trajectories agree", match_tape and session.tick == 48)
			_check(id + " uses the selected body integration on every tick",
				Vehicle.native_body_steps - body_before == (48 if native else 0))
			_check(id + " uses the selected engine on every tick",
				Nitro.native_midpoint_steps - nitro_before == (48 if native and id == "monster-car-2" else 0))
			var expected := session.state_snapshot().to_byte_array()
			var saved := session.checkpoint()
			_check(id + " restores the same build", session.tick_once(NEUTRAL) and session.restore_checkpoint(saved)
				and session.state_snapshot().to_byte_array() == expected)
			_check(id + " replays the accepted commands", session.replay(session.control_tape_snapshot())
				and session.state_snapshot().to_byte_array() == expected)
		session.free()
	_check("restore automatic selection", Vehicle.set_backend_override_for_tests(""))


func _wrapped_stage(id: String) -> void:
	var session := Session.new()
	if not session.prepare_default({}, id) or not session.tick_once(NEUTRAL) or not session.resume():
		_check("wrapped stage fixture", false)
		session.free()
		return
	var before := session.state_snapshot().to_byte_array()
	var calls := [0]
	var original: Callable = session.sim.model.stage
	session.sim.model.stage = func(body, extra, t):
		calls[0] += 1
		return original.call(body, extra, t) if calls[0] == 1 else {}
	_check(id + " wrapped stage can reject k2 without publication",
		not session.tick_once(DRIVE) and calls[0] == 2 and session.tick == 0
		and session.state_snapshot().to_byte_array() == before and session.control_tape_snapshot().is_empty())
	session.free()


func _flat(_n: float, _e: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]), "mu": 0.85, "rolling": 1.0}


func _wall_stages(id: String) -> void:
	var session := Session.new()
	if not session.prepare_default({}, id):
		_check(id + " wall fixture", false)
		session.free()
		return
	var model := session.model_snapshot()
	session.free()
	var barrier := float({"sendero-318": 0.19, "neve-360": 0.17}.get(id, 0.28))
	var wall := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		sample.walls = [{"id": "barrier", "north_min_m": barrier, "north_max_m": 0.6,
			"east_min_m": -1.0, "east_max_m": 1.0, "bottom_up_m": 0.0, "top_up_m": 0.7, "mu": 0.8}]
		return sample
	var batch := func(xy: PackedFloat64Array) -> PackedFloat64Array:
		return Vehicle._sample_road_batch(wall, xy).samples
	var dynamics := Nitro if id == "monster-car-2" else Vehicle
	var state: PackedFloat64Array = dynamics.initialize(model, _flat).state
	# Pitch the chassis so Bisonte's central skid probe does not coincide
	# with the center cache key, which deliberately requests scalar samples.
	state[Vehicle.ATT] = cos(0.01)
	state[Vehicle.ATT + 2] = sin(0.01)
	state[Vehicle.VEL] = 0.8
	var plain: PackedFloat64Array = dynamics.step(state, model, DRIVE, Session.DT, wall)
	var before := Vehicle.native_contact_batches
	var prepared := Vehicle.ContactRoad.create(wall, batch)
	var actual: PackedFloat64Array = dynamics.step(state, model, DRIVE, Session.DT, prepared)
	# One hub batch schedules the approach, followed by four RK stage batches.
	_check(id + " dry wall stages batch road contacts without changing body or powertrain",
		dynamics.telemetry(state, model, wall).wall_contact_count > 0 and actual.size() == state.size()
		and Vehicle.native_contact_batches - before == 5 and actual.to_byte_array() == plain.to_byte_array())


func _body_parity() -> void:
	var session := Session.new()
	_check("Bisonte fixture", session.prepare_default())
	var model := session.model_snapshot()
	var state: PackedFloat64Array = Vehicle.initialize(model, _flat).state
	session.free()
	state[Vehicle.VEL] = 0.8
	state[Vehicle.RATE + 2] = 0.2
	var crossing := func(n: float, e: float) -> Dictionary:
		var sample := _flat(n, e)
		if n > 0.001:
			sample.merge({"wet_zone": true, "water_height_m": 0.04, "water_depth_m": 0.04, "mud_fraction": 1.0})
		return sample
	var wet := func(n: float, e: float) -> Dictionary: return crossing.call(n + 1.0, e)
	for road: Callable in [_flat, crossing, wet]:
		var plan := Vehicle.begin_tick(state, model, DRIVE, Session.DT, road)
		var stage := func(point: PackedFloat64Array, _t: float) -> PackedFloat64Array:
			return Vehicle.stage_derivative(point, model, DRIVE, plan.road)
		var first: PackedFloat64Array = stage.call(state, 0.0)
		var oracle := Vehicle.tick_policy(state, 0.0, Session.DT, stage, first, plan.substeps)
		var actual := Vehicle.step(state, model, DRIVE, Session.DT, road)
		_check("native RK4 matches script RK4 on the same evaluator", actual.size() == Vehicle.STATE_SIZE
			and actual.to_byte_array() == oracle.to_byte_array())
	var bad_road := func(n: float, e: float) -> Dictionary:
		return {"walls": "bad"} if n > 0.001 and n < 0.003 else _flat(n, e)
	_check("mid-tick road fault rejects the whole integration", Vehicle.step(state, model, DRIVE, Session.DT, bad_road).is_empty())
	state[Vehicle.POS + 2] = -10.0
	state[Vehicle.VEL] = 1.0e155
	_check("nonfinite slip cannot pass through a derivative-only stage", Vehicle.step(state, model, DRIVE, Session.DT, _flat).is_empty())


func _engine_parity() -> void:
	var session := Session.new()
	_check("nitro fixture", session.prepare_default({}, "monster-car-2"))
	var model := session.model_snapshot()
	var state := session.state_snapshot()
	session.free()
	var engine := Vehicle.native_method(&"nitro_midpoint")
	var p: Dictionary = model.powertrain
	for speed in [0.0, 1.0, 10.0, p.engine_idle_speed_rad_s, p.clutch_engage_start_speed_rad_s,
			p.clutch_engage_full_speed_rad_s, p.engine_max_speed_rad_s * 0.63, p.engine_max_speed_rad_s]:
		for fuel in [0.0, 1.0e-12, p.initial_fuel_mass_kg]:
			for wheels in [-1.0, 0.0, 800.0]:
				state[Nitro.ENGINE_SPEED] = speed
				state[Nitro.FUEL_MASS] = fuel
				for reverse in [true, false]:
					var throttle := 0.0 if reverse else 0.72
					var reference := Nitro._midpoint(state, model, throttle, reverse, wheels, Session.DT)
					var actual: PackedFloat64Array = engine.call("nitro_midpoint", p, speed, fuel, throttle, reverse,
						wheels, Session.DT, model.wheel_spin_inertia_kg_m2)
					_check("midpoint matches script bytes at stall, depletion and overrun",
						actual.to_byte_array() == reference.to_byte_array())

## Straight dry-road stop from a real five-second launch. A rotating truck
## can have zero forward speed while still moving rapidly sideways.
func _nitro_braking() -> void:
	var session := Session.new()
	_check("nitro brake fixture", session.prepare_default({}, "monster-car-2"))
	var model := session.model_snapshot()
	session.free()
	var fast: PackedFloat64Array = Nitro.initialize(model, _flat).state
	var drive := NEUTRAL.duplicate()
	drive.throttle = 1.0
	var brake := NEUTRAL.duplicate()
	brake.brake = 1.0
	for i in 1200:
		fast = Nitro.step(fast, model, drive, Session.DT, _flat)
		if fast.is_empty():
			_check("launch completed", false)
			return
	_check("full-speed brake entry", fast[Vehicle.VEL] > 12.0)
	for yaw in [-0.1, 0.0, 0.1]:
		var state := fast.duplicate()
		state[Vehicle.RATE + 2] += yaw
		var stopped := false
		var peak := 0.0
		for i in 720:
			state = Nitro.step(state, model, brake, Session.DT, _flat)
			if state.is_empty(): break
			peak = maxf(peak, absf(state[Vehicle.RATE + 2]))
			if state[3] ** 2 + state[4] ** 2 + state[5] ** 2 < 0.01:
				stopped = true
				break
		_check("disturbed Nitro brake remains straight", stopped and peak < 0.5
			and absf(state[1] - fast[1]) < 0.02 * (state[0] - fast[0]) and state[0] - fast[0] < fast[Vehicle.VEL] ** 2 / 14.0)

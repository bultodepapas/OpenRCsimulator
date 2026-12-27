# HELI-06d / WNEW-03 and WNEW-04. Separate the prescribed-flow numerical
# check from the free X-Cell session, which always runs at 240 Hz.
extends SceneTree

const Session := preload("res://sim/helicopter_flight_session.gd")
const Native := preload("res://sim/native_stage.gd")
const Stage := preload("res://physics/rotorcraft/aerodynamic_stage.gd")
const Data := preload("res://physics/rotorcraft_data.gd")
const Flight := preload("res://physics/rotorcraft/flight_dynamics.gd")
const RB := preload("res://physics/rigid_body.gd")
const RK := preload("res://physics/integrator.gd")
const M := preload("res://physics/math3d.gd")

var checks := 0
var failures := 0


func _check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("FAIL ", label)


func _air(tail: bool, delta: float) -> PackedFloat64Array:
	return M.v3(10.0, 0.0, 4.0 + delta) if tail else M.v3(delta, 5.0, 3.0)


# Evaluate the generated installations on the same stand. The HX has no
# player flight admission. Resolve the surface moments before summing them.
func _stand(profile: String) -> void:
	var data := Data.load_file("res://data/aircraft/" + profile + ".json")
	_check(profile + " data loads", data.ok)
	if not data.ok:
		return
	var ctx: Dictionary = data.context.aero_context
	var omega: float = ctx.main_model.omega_nominal_rad_s
	for tail: bool in [false, true]:
		var center: Dictionary
		for delta: float in [0.0, -1.0e-12, 1.0e-12]:
			var row := Stage.fast_evaluate(ctx, M.v3(0, 0, 4), omega, _air(tail, delta),
				M.v3(0, 0, 0), 0.1, 0.0, 0.0, 0.1, true)
			_check(profile + " stand accepted", row.ok)
			if not row.ok:
				return
			if delta == 0.0:
				center = row
			if tail:
				_check(profile + " wake clears tail without a load jump", row.tail_rotor.wake_factor == 0.0
					and absf(row.airframe.horizontal_tail_loads[4] - center.airframe.horizontal_tail_loads[4]) < 1.0e-10
					and absf(row.airframe.vertical_fin_loads[5] - center.airframe.vertical_fin_loads[5]) < 1.0e-10
					and absf(row.tail_rotor.loads[5] - center.tail_rotor.loads[5]) < 1.0e-10
					and absf(row.loads[4] - center.loads[4]) < 1.0e-10)
			else:
				_check(profile + " pure sideflow excites roll without a pitch jump",
					row.derivative[1] < 0.0 and absf(row.derivative[0]) < 1.0e-10)


# Clamp the body, shaft and induced speed. The last three slots accumulate
# a1, b1 and the stabilizer's pitch impulse. Both crossings are off-grid.
func _sweep(context: Dictionary, tail: bool, direction: float, hz: int) -> float:
	var dt := 1.0 / float(hz)
	var duration := 0.1 if tail else 0.05
	var state := PackedFloat64Array()
	state.resize(16)
	state[RB.ATT] = 1.0
	var derivative := func(s: PackedFloat64Array, t: float) -> PackedFloat64Array:
		var fraction := t / duration if direction > 0.0 else 1.0 - t / duration
		var air := _air(tail, lerpf(-2.0, 0.2, fraction) if tail else direction * 2.0 * (t - 0.017))
		var row := Stage.fast_evaluate(context, M.v3(s[13], s[14], 4.0), 167.0,
			air, M.v3(0.0, 0.0, 0.0), 0.1, 0.0, 0.0, 0.1, true)
		var rates := PackedFloat64Array()
		rates.resize(16)
		if not row.ok:
			rates[13] = NAN
			rates[15] = NAN
			return rates
		rates[13] = row.derivative[0]
		rates[14] = row.derivative[1]
		rates[15] = row.airframe.horizontal_tail_loads[4]
		return rates
	for i: int in roundi(duration * hz):
		state = RK.rk4_step_at(state, i * dt, dt, derivative)
	return state[15] if tail else state[13]


func _refine(context: Dictionary, tail: bool) -> void:
	for direction: float in [-1.0, 1.0]:
		var coarse := _sweep(context, tail, direction, 240)
		var mid := _sweep(context, tail, direction, 480)
		var fine := _sweep(context, tail, direction, 960)
		var label := ("stabilizer impulse (N m s)" if tail else "a1 (rad)") + " direction " + str(direction)
		print(label, " 240/480/960 Hz ", JSON.stringify([coarse, mid, fine], "", false, true))
		if tail:
			# Offline 40-digit quadrature of My/rho over w = 2..4.2 m/s.
			# Split at the two wake edges, local vertical flow zero and
			# both stabilizer caps (local flow = +/-10/3 m/s). The sweep
			# takes 0.1 s in either direction.
			var exact: float = 0.012891202905284095 * context.airframe_model.rho_kg_m3
			_check(label, absf(coarse - exact) < 1.0e-4 and absf(mid - exact) < absf(coarse - exact)
				and absf(fine - exact) < absf(mid - exact) and absf(fine - exact) < 1.0e-6)
		else:
			_check(label, direction * fine > 1.0e-7 and absf(coarse - mid) < 1.0e-9
				and absf(mid - fine) < absf(coarse - mid))


func _advance(session: Node, saved: Dictionary) -> PackedByteArray:
	if not session.restore_checkpoint(saved).ok:
		return PackedByteArray()
	var frames := PackedByteArray()
	for i: int in 4:
		session.sim.step()
		if session.sim.tick != i + 1 or not session.is_flyable():
			return PackedByteArray()
		frames.append_array(var_to_bytes([session.sim.state, session.sim.continuous,
			session.sim.last_loads, session.sim.aux, session.shaft_phase]))
	return frames


func _session_frames(backend: String) -> PackedByteArray:
	var session := Session.new()
	session.physics_enabled = false
	session.input_enabled = false
	root.add_child(session)
	var ready := session.setup_stage_backend(backend) and session.setup() and session.reset()
	_check(backend + " trainer start", ready and session.stage_backend_identity().backend == backend)
	var saved := session.checkpoint() if ready else {}
	_check(backend + " hover checkpoint", not saved.is_empty())
	var result := PackedByteArray()
	if saved.is_empty():
		session.free()
		return result
	var calls: int = session.stage_backend_status().native_stage_calls
	for tail: bool in [false, true]:
		if backend == Native.BACKEND_REFERENCE:
			_refine(session.aircraft.context.aero_context, tail)
		var label := backend + (" w = vi" if tail else " u = 0")
		var center := PackedFloat64Array()
		for delta: float in [0.0, -1.0e-12, 1.0e-12]:
			# Seed the detached checkpoint so a rejected step has the correct
			# rollback frame. Leave the solved hover controls unchanged.
			var air := _air(tail, delta)
			for i: int in 3:
				saved.simulation.state[RB.VEL + i] = air[i]
			saved.simulation.previous = saved.simulation.state.duplicate()
			saved.simulation.continuous[Flight.VI - RB.SIZE] = 4.0
			var frames := _advance(session, saved)
			_check(label + " four accepted ticks and exact restore", not frames.is_empty()
				and _advance(session, saved) == frames)
			result.append_array(frames)
			var endpoint: PackedFloat64Array = session.sim.state.duplicate()
			endpoint.append_array(session.sim.continuous)
			if delta == 0.0:
				center = endpoint
			else:
				var max_delta := 0.0
				for i: int in endpoint.size():
					max_delta = maxf(max_delta, absf(endpoint[i] - center[i]))
				_check(label + " neighboring endpoints agree", max_delta < 1.0e-8)
	if backend == Native.BACKEND_NATIVE:
		_check("native RK stages ran", session.stage_backend_status().native_stage_calls - calls >= 4 * 4 * 2 * 6)
	session.free()
	return result


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_stand("xcell_60_research")
	_stand("hx700_electric_3d_experimental")
	var reference := _session_frames(Native.BACKEND_REFERENCE)
	var native_available: bool = Native.library_status().ok and Native._mirrored_source_error().is_empty()
	if native_available:
		_check("matching native and reference frames", _session_frames(Native.BACKEND_NATIVE) == reference)
	print("HELI flow crossings: %d checks, %d failed, native available=%s" % [checks, failures, native_available])
	quit(1 if failures else 0)

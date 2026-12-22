## GP-04 / BG-09. Extend the same native runway fixture with constant, uncorrected pilot commands.
## Lift is the first sample of half a second of continuous gear clearance. Keep flying after it.
extends "res://tests/test_native_liquid_terminal.gd"

const Wheels := preload("res://physics/ground_wheels.gd")


func _run() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	for id: String in ["jensen-das-ugly-stik-60", "stik-glow-fs64v-4t", "stik-glow-61fx-2t", "big-gasser-123"]:
		for pitch: float in [0.0, 0.25, -1.0]:
			var s := _session(id, true)
			var result := {}
			if s != null and s.is_flyable() and s.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE:
				result = _roll(s, pitch)
			_check(id + " accepted native roll at pitch " + str(pitch), not result.is_empty())
			if not result.is_empty():
				if id == "big-gasser-123":
					if pitch < 0.0:
						_check("Gasser nose-over strikes before lift", result.strike > 0 and result.lift < 0
							and result.strike == result.first_hull.get("probe_propeller_bottom", -1))
					else:
						_check("Gasser clears the runway", result.lift > 0 and result.min_disc_m > 0.0
							and result.min_nose_m > 0.0 and result.strike < 0)
						_check("only the held pull-up ends in powered disc contact",
							result.terminal_disc == (result.ticks if pitch > 0.0 else -1))
				result.merge({id=id, pitch=pitch})
				print("ROLL ", JSON.stringify(result, "", true, true))
			if s != null:
				s.free()
	print("Fleet roll: %d failures" % _failures)
	quit(1 if _failures else 0)


func _roll(s: Node, pitch: float) -> Dictionary:
	var kernel: Object = s._native_stage._native
	var before := int(kernel.tick_stats().answers)
	s.read_raw = func() -> Dictionary: return {roll=0.0, pitch=pitch, yaw=0.0, throttle=1.0}
	var start: PackedFloat64Array = s.sim.state.duplicate()
	var heading := M.q_to_euler(RB._att(start))[0]
	var clear_ticks := 0
	var row := {lift=-1, recontact=-1, strike=-1, terminal_disc=-1, first_hull={}, crash="", max_up_m=0.0, max_roll_heading_deg=0.0}
	var ids: PackedStringArray = s.aircraft.model.physical_identity.hull_ids
	var nose: Array[PackedFloat64Array] = []
	for index in ids.size():
		if ids[index] in ["probe_belly_cowl", "probe_nose_bottom_left", "probe_nose_bottom_right", "probe_engine_front_bottom"]:
			var i := 3 * index
			nose.append(s.aircraft.model.crash_hull.slice(i, i + 3))
	var run := {min_disc_m=INF, min_disc_tick=-1, min_nose_m=INF, max_compression_m=0.0, wheel_normal_ns=0.0}
	var previous_load := _sample_run(s, nose, run)
	if nose.is_empty() or not is_finite(previous_load):
		return {}
	var candidate := {}
	for tick in range(1, 2001):
		# The strike guard reads the accepted endpoint BEFORE the child advances.
		s._physics_process(s.sim.dt())
		if not s.prop_strike.is_empty() and row.strike < 0:
			var struck: PackedFloat64Array = s.sim.state
			var hit := HullContact.prop_disc_depth(struck, s._prop_disc, _lake, s.sim.time())
			if s.prop_strike.tick != s.sim.tick or s.engine_running or not (hit.depth > 0.0) \
					or hit.point_ned != s.prop_strike.point_ned or s.prop_strike.rpm != s.sim.aux[Flight.AUX_RPM]:
				return {}
			row.strike = s.sim.tick
			row.strike_rpm = s.prop_strike.rpm
			row.strike_pitch_deg = rad_to_deg(M.q_to_euler(RB._att(struck))[1])
			row.strike_wheel_depths_m = Array(s.gear_compressions(struck))
		s.sim._physics_process(s.sim.dt())
		if not s.sim.fault_reason.is_empty():
			return {}
		# The pre-tick gear guard can freeze the previous accepted endpoint.
		if not s.crash.is_empty() and s.sim.tick == tick - 1 and s.crash.impact.tick == s.sim.tick:
			row.crash = s.crash.why
			break
		if s.sim.tick != tick:
			return {}
		var x: PackedFloat64Array = s.sim.state
		var angles := M.q_to_euler(RB._att(x))
		var depths: PackedFloat64Array = s.gear_compressions(x)
		if depths.is_empty():
			return {}
		if row.lift < 0 and row.strike < 0:
			var load_n := _sample_run(s, nose, run)
			if not is_finite(load_n):
				return {}
			# Trapezoidal estimate over endpoints, without the RK substage loads.
			run.wheel_normal_ns += 0.5 * (previous_load + load_n) * s.sim.dt()
			previous_load = load_n
		for event: Dictionary in s.contact_events().events:
			if event.source == "hull" and event.lifecycle == "new" and not row.first_hull.has(event.contact_id):
				row.first_hull[event.contact_id] = tick
		if not s.crash.is_empty():
			row.crash = s.crash.why
			break
		row.max_up_m = maxf(row.max_up_m, start[2] - x[2])
		var clear := true
		for depth: float in depths:
			if depth > 0.0:
				clear = false
		if clear:
			clear_ticks += 1
			if clear_ticks == 1 and row.lift < 0:
				candidate = {lift=tick, speed_mps=M.norm(RB._slice3(x, RB.VEL)),
					distance_m=sqrt((x[0] - start[0]) ** 2 + (x[1] - start[1]) ** 2)}
				candidate.merge(run)
			if clear_ticks == 120 and row.lift < 0:
				row.merge(candidate, true)
		else:
			if row.lift < 0:
				row.max_roll_heading_deg = maxf(row.max_roll_heading_deg, absf(rad_to_deg(wrapf(angles[0] - heading, -PI, PI))))
			elif row.recontact < 0:
				row.recontact = tick
			clear_ticks = 0
	for event: Dictionary in s.contact_events().events:
		if event.format == ContactEvents.TERMINAL_PROP_FORMAT:
			if s.crash.is_empty() or event.tick != s.sim.tick or row.strike >= 0:
				return {}
			row.terminal_disc = event.tick
	row.merge(run)
	row.ticks = s.sim.tick
	row.native_answers = int(kernel.tick_stats().answers) - before
	return row if row.native_answers == row.ticks else {}


## Through first sustained lift or first strike. The disc sweeps all blade angles at
## each endpoint. The nose probes use the hull's flat datum, wheels use local terrain.
func _sample_run(s: Node, nose: Array[PackedFloat64Array], run: Dictionary) -> float:
	var x: PackedFloat64Array = s.sim.state
	var disc := HullContact.prop_disc_depth(x, s._prop_disc, _lake, s.sim.time())
	if not is_finite(disc.depth):
		return NAN
	if -disc.depth < run.min_disc_m:
		run.min_disc_m = -disc.depth
		run.min_disc_tick = s.sim.tick
	for point in nose:
		run.min_nose_m = minf(run.min_nose_m, -x[2] - M.q_rotate(RB._att(x), point)[2])
	var load_n := 0.0
	for contact: Dictionary in s.current_landing_gear().contacts:
		var frame := Wheels.frame(x, contact, 0.0, s.ground_surfaces, PackedFloat64Array(), false, _lake)
		run.max_compression_m = maxf(run.max_compression_m, frame.compression)
		load_n += frame.normal_load
	return load_n

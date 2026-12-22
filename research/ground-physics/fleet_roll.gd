## GP-04 / BG-09. Extend the same native runway fixture with constant, uncorrected pilot commands.
## Lift is the first sample of half a second of continuous gear clearance. Keep flying after it.
extends "res://tests/test_native_liquid_terminal.gd"


func _run() -> void:
	_field = FieldLoader.load_from().field
	_lake = LakeLoader.load_from(LakeLoader.DEFAULT_PATH).lake
	for id: String in ["stik-glow-fs64v-4t", "stik-glow-61fx-2t", "big-gasser-123"]:
		for pitch: float in [0.0, 0.25, -1.0]:
			var s := _session(id, true)
			var result := {}
			if s != null and s.is_flyable() and s.stage_backend_identity().backend == NativeStage.BACKEND_NATIVE:
				result = _roll(s, pitch)
			_check(id + " accepted native roll at pitch " + str(pitch), not result.is_empty())
			if not result.is_empty():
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
	var row := {lift=-1, recontact=-1, strike=-1, first_hull={}, crash="", max_up_m=0.0, max_roll_heading_deg=0.0}
	var candidate := {}
	for tick in range(1, 2001):
		_tick(s)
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
		if not s.prop_strike.is_empty() and row.strike < 0:
			row.strike = s.prop_strike.tick
			row.strike_rpm = s.prop_strike.rpm
			row.strike_pitch_deg = rad_to_deg(angles[1])
			row.strike_wheel_depths_m = Array(depths)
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
			if clear_ticks == 120 and row.lift < 0:
				row.merge(candidate, true)
		else:
			if row.lift < 0:
				row.max_roll_heading_deg = maxf(row.max_roll_heading_deg, absf(rad_to_deg(wrapf(angles[0] - heading, -PI, PI))))
			elif row.recontact < 0:
				row.recontact = tick
			clear_ticks = 0
	row.ticks = s.sim.tick
	row.native_answers = int(kernel.tick_stats().answers) - before
	return row if row.native_answers == row.ticks else {}

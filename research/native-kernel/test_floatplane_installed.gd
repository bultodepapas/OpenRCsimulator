## FLP. Run after build.py --install-app. The installed kernel must fly the Heron bit for bit like the reference: afloat,
## through the take-off run, in the air, over the bank and back on the water. A reference fallback fails this gate.
extends SceneTree

const Heron := preload("res://sim/floatplane_session.gd")
const Stage := preload("res://sim/native_stage.gd")
const M := preload("res://physics/math3d.gd")
const TICKS := 2400

var failures := 0


func _initialize() -> void:
	Engine.physics_ticks_per_second = 240
	var only := OS.get_cmdline_user_args()
	for variant: String in ["n120", "g30", "e6s"]:
		if not only.is_empty() and not variant in only: continue
		for scenario: String in ["taxi", "takeoff", "shore", "touchdown"]:
			_compare(variant, scenario)
	print("Installed floatplane failures=", failures)
	quit(1 if failures else 0)


func _check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		printerr("FAIL ", message)
	return ok


func _session(variant: String, scenario: String, backend: String) -> Heron:
	var flight := Heron.new()
	if not _check(flight.prepare_floatplane(variant, backend), "%s %s prepares: %s" % [variant, backend, flight.start_error]) \
			or not _check(flight.stage_backend_identity().backend == backend, "%s %s" % [variant, flight.stage_backend_status()]):
		flight.free()
		return null
	# The same placed start for both: a launch beside the bank, or a low glide onto open water.
	if scenario in ["shore", "touchdown"]:
		var s: PackedFloat64Array = flight.sim.state.duplicate()
		if scenario == "shore":
			var lake := flight.lake_context()
			var edge: PackedFloat64Array = lake.shoreline_ne_m
			s[0] = lerpf(edge[0], s[0], 0.12)
			s[1] = lerpf(edge[1], s[1], 0.12)
		else:
			s[2] -= 1.5
			s[3] = 15.0
			s[5] = 0.6
		flight.sim.state = s
		flight.sim.previous = s.duplicate()
	flight.sim.set_paused(false)
	flight.read_raw = func() -> Dictionary:
		var t: float = flight.sim.tick / 240.0
		match scenario:
			"taxi": return {roll = 0.0, pitch = 0.2, yaw = sin(t * 2.0), throttle = 0.25}
			"takeoff": return {roll = 0.15 * sin(t), pitch = 0.0 if t < 3.0 else 0.28, yaw = 0.1 * sin(t * 3.0), throttle = 1.0}
			"shore": return {roll = 0.0, pitch = 0.1, yaw = -0.6, throttle = 0.45}
		return {roll = 0.05, pitch = 0.1, yaw = 0.0, throttle = 0.0}
	return flight


func _compare(variant: String, scenario: String) -> void:
	var reference := _session(variant, scenario, Stage.BACKEND_REFERENCE)
	var native := _session(variant, scenario, Stage.BACKEND_NATIVE)
	var cost := [0, 0]
	var highest := 0.0
	var wet := 0
	var ticks := 0
	if reference != null and native != null:
		for i in TICKS:
			for side in 2:
				var flight: Heron = [reference, native][side]
				var began := Time.get_ticks_usec()
				flight._physics_process(flight.sim.dt())
				flight.sim._physics_process(flight.sim.dt())
				cost[side] += Time.get_ticks_usec() - began
			ticks = i + 1
			if not _check(var_to_bytes([reference.sim.tick, reference.sim.state, reference.sim.continuous, reference.sim.aux, reference.sim.modes,
					str(reference.crash.get("why", "")), reference.sim.fault_reason]) == var_to_bytes([native.sim.tick, native.sim.state,
					native.sim.continuous, native.sim.aux, native.sim.modes, str(native.crash.get("why", "")), native.sim.fault_reason]),
					"%s %s differs at tick %d\n  %s\n  %s\n  %s | %s" % [variant, scenario, reference.sim.tick, reference.sim.state, native.sim.state,
					reference.sim.fault_reason, native.sim.fault_reason]): break
			highest = maxf(highest, -native.sim.state[2])
			wet += int(native.sim.state[2] + 0.5 > float(native.lake_context().water_level_down_m))
			if not native.crash.is_empty(): break
		_check(native.stage_backend_identity().backend == Stage.BACKEND_NATIVE, "%s %s stayed native" % [variant, scenario])
		_check(native._native_stage.stage_stats().get("stage_calls", 0) > 0 or native.sim.get("native_ticks") != 0, "%s %s called the kernel" % [variant, scenario])
		print("%s %s: %d ticks, %d afloat, highest %.1f m, %.1f m/s, crash '%s', reference %.2f ms, native %.2f ms" % [variant, scenario, ticks, wet,
			highest, M.norm(native.sim.state.slice(3, 6)), native.crash.get("why", ""), cost[0] / 1000.0 / ticks, cost[1] / 1000.0 / ticks])
	if reference != null: reference.free()
	if native != null: native.free()

# HELI-15c. Articulated controller regression with prescribed body rates.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const Electronics := preload("res://physics/rotorcraft/electronics.gd")
const FBL := preload("res://physics/rotorcraft/sampled_fbl.gd")
const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const HX := "res://data/aircraft/hx700_electric_3d_experimental.json"
var hx: Dictionary
var zero := PackedFloat64Array([0, 0, 0])
var center := PackedFloat64Array([0, 0, 0, 0])
var rates := PackedFloat64Array([4, 4, 4, 8])
var lag := PackedFloat64Array([0.02, 0.02, 0.02, 0.01])
var checks := 0
var failures := 0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func close(label: String, actual: float, expected: float, tolerance: float = 1.0e-12) -> void:
	check(label, is_finite(actual) and absf(actual - expected) <= tolerance)


func _initialize() -> void:
	hx = Data.load_file(HX)
	if not hx.ok:
		quit(1)
		return
	_allocation()
	_timing()
	_integrator()
	_rollback()
	_cadence()
	_refusals()
	print("HELI-15c sampled FBL: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _allocation() -> void:
	var state := PackedFloat64Array()
	state.resize(Electronics.STATE_SIZE)
	state[6] = 1.0
	var initial := FBL.begin(hx.raw, 7, 0.0, 1, rates, lag)
	check("laboratory controller starts", initial.ok)
	if not initial.ok:
		return
	for direction: float in [-1, 1]:
		var sticks := PackedFloat64Array([0.4 * direction, -0.3 * direction, 0.5 * direction, -0.2 * direction])
		var gyro := PackedFloat64Array([0.3 * direction, -0.4 * direction, 0.2 * direction])
		for axis: int in 3:
			state[10 + axis] = gyro[axis]
		var old := Electronics.evaluate(hx.context.electronics_model, state, sticks, "3d", false)
		var sample := FBL.step(initial.frame, 7, 0, sticks, 0, gyro, 0.0)
		check("body-rate signs match the profile", sample.ok and old.ok and sample.desired_rad_s == old.desired_body_rates_rad_s)
		close("pitch curve", sample.command_rad[0], old.collective_75_rad)
		close("lateral correction", sample.command_rad[1], old.cyclic_right_rad)
		close("longitudinal correction", sample.command_rad[2], old.cyclic_forward_rad)
		close("tail PI at zero memory", sample.command_rad[3], old.tail_collective_rad)
		check("one physical allocation", sample.targets_rad == Rig.targets(sample.command_rad))
		var full := PackedFloat64Array([direction, direction, 0.025 * direction, direction])
		var limit := FBL.step(initial.frame, 7, 0, full, 0, zero, 0.0)
		close("authored collective request", limit.requested_rad[0], 0.24 * direction)
		close("mechanical collective stop", limit.command_rad[0], deg_to_rad(13) * direction)
		close("travel stop preserves requested roll", limit.command_rad[1], 0.03 * direction)
		close("yaw deadzone boundary", limit.desired_rad_s[2], 0.0)


func _timing() -> void:
	var start := FBL.begin(hx.raw, 7, 20.0, 4, rates, lag)
	var frame: FBL.Frame = start.frame
	var held := PackedFloat64Array()
	var first := PackedFloat64Array()
	for tick: int in 9:
		var gyro := PackedFloat64Array([1.0 if tick == 0 else 3.0, 0.0, 0.0])
		var sticks := PackedFloat64Array([0, 0, 0, 0.0 if tick == 0 else 0.6])
		var result := FBL.step(frame, 7, tick, sticks, tick, gyro, 0.0)
		check("60 Hz pulse edge", result.ok and result.servo_pulse == (tick % 4 == 0))
		close("primed gyro then analytic low pass", result.filtered_rad_s[0], 3.0 - 2.0 * exp(-TAU * 20 * tick / 240.0))
		if tick % 4 == 0:
			check("edge latches newest command", result.held_rad == result.targets_rad)
			held = result.held_rad
		else:
			check("hold through intervening gyro updates", result.held_rad == held and result.held_rad != result.targets_rad)
		if tick == 0:
			first = result.actual_rad
		if tick == 1:
			check("physical motion continues between pulses", first != result.actual_rad)
		frame = result.frame


func _integrator() -> void:
	var yaw := PackedFloat64Array([0, 0, 1, 0])
	var instant := PackedFloat64Array([1000, 1000, 1000, 1000])
	var frame: FBL.Frame = FBL.begin(hx.raw, 7, 0.0, 1, instant, center).frame
	for tick: int in 12:
		var sample := FBL.step(frame, 7, tick, yaw, tick, zero, 0.0)
		close("command uses prior integral", sample.command_rad[3], 0.19 + 0.006 * minf(0.15, tick / 60.0))
		close("once per tick and bounded", sample.yaw_integral, minf(0.15, (tick + 1) / 60.0))
		frame = sample.frame
	var reverse := FBL.step(frame, 7, 12, center, 12, PackedFloat64Array([0, 0, 20]), 0.0)
	close("tail hard stop", reverse.command_rad[3], -0.30)
	close("saturated reversal can unwind", reverse.yaw_integral, 0.15 - 20.0 / 240.0)
	for period: int in [1, 2, 4]:
		var slow_frame: FBL.Frame = FBL.begin(hx.raw, 7, 0.0, period, rates, lag).frame
		var small := PackedFloat64Array([0, 0, 0.1, 0])
		var result: Dictionary
		for tick: int in 24:
			result = FBL.step(slow_frame, 7, tick, small, tick, zero, 0.0)
			slow_frame = result.frame
		close("normal frame hold preserves integral gain at period %d" % period, result.yaw_integral, 0.04)
	var stopped := FBL.step(reverse.frame, 7, 13, center, 13, PackedFloat64Array([0, 0, 20]), 0.0)
	check("saturated unwind stops at zero", stopped.growth_blocked and stopped.yaw_integral == 0.0)
	var stuck := FBL.begin(hx.raw, 7, 0.0, 1, PackedFloat64Array([4, 4, 4, 0]), lag)
	var jam := FBL.step(stuck.frame, 7, 0, yaw, 0, zero, 0.0)
	check("jam blocks windup", jam.growth_blocked and jam.yaw_integral == 0.0)
	close("jam keeps physical tail trim", jam.pose.tail_pitch_rad[0], 0.09)
	var slow := FBL.begin(hx.raw, 7, 0.0, 2, rates, lag)
	var pickup := FBL.step(slow.frame, 7, 0, yaw, 0, zero, 0.0)
	check("slew cap blocks growth", pickup.growth_blocked and pickup.tail_residual_rad > 0.0)
	var pending := FBL.step(pickup.frame, 7, 1, PackedFloat64Array([0, 0, -1, 0]), 1, zero, 0.0)
	check("slew-limited reversal cannot wind up", not pending.servo_pulse and pending.growth_blocked)


func _rollback() -> void:
	var first := FBL.begin(hx.raw, 7, 15.0, 2, rates, lag)
	var accepted := FBL.step(first.frame, 7, 0, center, 0, zero, 0.0)
	var frame: FBL.Frame = accepted.frame
	var sticks := PackedFloat64Array([0.7, -0.5, 0.1, -0.4])
	var gyro := PackedFloat64Array([1.1, -2.2, 0.3])
	var reference := FBL.step(frame, 7, 1, sticks, 1, gyro, 2.0)
	for field: String in ["actual_rad", "held_rad", "targets_rad", "filtered_rad_s"]:
		accepted[field].fill(0.5)
	check("late pose refusal", not FBL.step(frame, 7, 1, sticks, 1, gyro, NAN).ok)
	check("stale radio", not FBL.step(frame, 7, 0, sticks, 1, gyro, 2.0).ok)
	check("future gyro", not FBL.step(frame, 7, 1, sticks, 2, gyro, 2.0).ok)
	check("replaced source", not FBL.step(frame, 8, 1, sticks, 1, gyro, 2.0).ok)
	var retry := FBL.step(frame, 7, 1, sticks, 1, gyro, 2.0)
	check("retry accepted once", retry.ok and retry.tick == 2)
	retry.erase("frame")
	reference.erase("frame")
	check("no mutable telemetry or refused state leaked", var_to_bytes(retry) == var_to_bytes(reference))


func _cadence() -> void:
	# Simulate three render schedules with a common tick-stamped input tape.
	# Reuse the same initial continuation for all runs.
	var start := FBL.begin(hx.raw, 7, 20.0, 4, rates, lag)
	var baseline := PackedByteArray()
	for fps: int in [30, 60, 144]:
		var frame: FBL.Frame = start.frame
		var tape := PackedByteArray()
		var tick := 0
		for render_index: int in fps:
			while (tick + 1) * fps <= (render_index + 1) * FBL.HZ:
				var sign_stick := 1.0 if tick < 117 else -1.0
				var sticks := PackedFloat64Array([0.2, -0.5, sign_stick, 0.8 * sign_stick])
				var gyro := PackedFloat64Array([0.1 * sin(0.2 * tick), 0, -0.3])
				var sample := FBL.step(frame, 7, tick, sticks, tick, gyro, TAU * (tick + 1) * 35 / FBL.HZ)
				if not sample.ok:
					check("cadence step refused", false)
					return
				frame = sample.frame
				sample.erase("frame")
				tape.append_array(var_to_bytes(sample))
				tick += 1
		if fps == 30:
			baseline = tape
		check("identical tick outputs at %d fps" % fps, tick == FBL.HZ and tape == baseline)


func _refusals() -> void:
	var trainer := Data.load_file("res://data/aircraft/xcell_60_research.json")
	check("no trainer substitution", not FBL.begin(trainer.raw, 7, 0.0, 1, rates, lag).ok)
	for hz: float in [NAN, INF, -1, 120, 1.0e-20]:
		check("invalid gyro cutoff", not FBL.begin(hx.raw, 7, hz, 1, rates, lag).ok)
	var incompatible: Dictionary = hx.raw.duplicate(true)
	incompatible.electronics.tail_collective_max_rad.value = 0.4
	check("reject incompatible physical stops", not FBL.begin(incompatible, 7, 0.0, 1, rates, lag).ok)
	check("invalid period", not FBL.begin(hx.raw, 7, 0.0, 3, rates, lag).ok)
	check("invalid rates", not FBL.begin(hx.raw, 7, 0.0, 1, zero, lag).ok)
	var start := FBL.begin(hx.raw, 7, 0.0, 1, rates, lag)
	check("bad gyro", not FBL.step(start.frame, 7, 0, center, 0, PackedFloat64Array([0, NAN, 0]), 0.0).ok)
	check("bad radio", not FBL.step(start.frame, 7, 0, PackedFloat64Array([1.1, 0, 0, 0]), 0, zero, 0.0).ok)

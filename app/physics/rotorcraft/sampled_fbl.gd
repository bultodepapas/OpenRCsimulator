extends RefCounted

## HELI-15c. Sampled body-rate controller for the articulated laboratory stand.
## The caller supplies conditioned pilot inputs and ideal body-axis gyro rates.
## No plant integration, device access, arming or drive authority.
const Data := preload("res://physics/rotorcraft_data.gd")
const Electronics := preload("res://physics/rotorcraft/electronics.gd")
const M := preload("res://physics/math3d.gd")
const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const Servos := preload("res://physics/rotorcraft/servo_interval.gd")
const Swash := preload("res://physics/rotorcraft/swash.gd")
const LAW := "openrc-hx700-sampled-fbl-v1"
const HZ := 240
const DT := 1.0 / HZ


## Opaque in-memory continuation. Retain the old frame until the entire
## consumer step succeeds. No field is updated in place by step().
class Frame:
	var _config: Dictionary
	var _tick := 0
	var _filtered := PackedFloat64Array()
	var _integral := 0.0
	var _held := PackedFloat64Array()
	var _actual := PackedFloat64Array()


## Prepare a detached model from the source quantities. One source per
## run. Zero cutoff bypasses the gyro filter. Servo pulses start at tick zero.
static func begin(raw: Dictionary, generation: int, gyro_hz: float, servo_period: int,
		rates_rad_s: PackedFloat64Array, lag_s: PackedFloat64Array) -> Dictionary:
	var hx := Data.validate(raw)
	if not hx.get("ok", false) or hx.get("id") != Data.HX700_ID \
			or hx.get("controller_law") != Electronics.BODY_RATE_LAW \
			or hx.get("release_gate", {}).get("state") != "laboratory_only":
		return {ok = false, message = "requires the laboratory HX-700 controller"}
	if generation < 0 or not is_finite(gyro_hz) or gyro_hz < 0.0 or gyro_hz >= HZ * 0.5 \
			or servo_period not in [1, 2, 4]:
		return {ok = false, message = "invalid source, gyro cutoff or servo period"}
	var model: Dictionary = hx.context.electronics_model
	var tail_stop := deg_to_rad(Rig.COMMAND_LIMITS_DEG[3])
	if model.linkage.collective_min_rad > 0.0 or model.linkage.collective_max_rad < 0.0 \
			or model.tail_collective_min_rad < -tail_stop or model.tail_collective_max_rad > tail_stop \
			or model.linkage.cyclic_max_rad > deg_to_rad(Rig.COMMAND_LIMITS_DEG[1]):
		return {ok = false, message = "controller outside the articulated rig envelope"}
	var rest := Rig.targets(PackedFloat64Array([0, 0, 0, model.tail_collective_trim_rad]))
	if Servos.prepare_travel(rest, rest, rates_rad_s, lag_s, DT) == null:
		return {ok = false, message = "invalid horn dynamics or trim"}
	var alpha := 1.0 if gyro_hz == 0.0 else 1.0 - M.exp_(-TAU * gyro_hz * DT)
	if alpha <= 0.0:
		return {ok = false, message = "gyro cutoff below filter resolution"}
	var frame := Frame.new()
	frame._actual = rest
	frame._held = rest.duplicate()
	frame._config = {model = model, generation = generation, period = servo_period,
		alpha = alpha, rates = rates_rad_s.duplicate(), lag_s = lag_s.duplicate()}
	frame._config.make_read_only()
	return {ok = true, frame = frame}


## Both input stamps must identify the current accepted boundary. Sticks
## are forward, right, yaw, collective. Gyro is roll, pitch, yaw in FRD.
## phase_end_rad is the prescribed shaft phase at the END of this interval.
static func step(prior: Frame, generation: int, receiver_tick: int, sticks: PackedFloat64Array,
		gyro_tick: int, gyro_rad_s: PackedFloat64Array, phase_end_rad: float,
		rate_scale: float = 1.0, yaw_i_enabled: bool = true) -> Dictionary:
	if prior == null or prior._config.is_empty() or prior._config.generation != generation \
			or receiver_tick != prior._tick or gyro_tick != prior._tick:
		return {ok = false, message = "missing frame, replaced source or stale input"}
	if not is_finite(rate_scale) or rate_scale <= 0.0 or rate_scale > 1.0:
		return {ok = false, message = "invalid rate bank"}
	if sticks.size() != 4 or gyro_rad_s.size() != 3:
		return {ok = false, message = "invalid radio or gyro layout"}
	for value: float in sticks:
		if not is_finite(value) or absf(value) > 1.0:
			return {ok = false, message = "invalid conditioned stick"}
	var config := prior._config
	var model: Dictionary = config.model
	var filtered := gyro_rad_s.duplicate()
	for i: int in 3:
		if prior._tick > 0 and config.alpha != 1.0:
			filtered[i] = prior._filtered[i] + config.alpha * (gyro_rad_s[i] - prior._filtered[i])
		if not is_finite(filtered[i]):
			return {ok = false, message = "invalid body-rate measurement"}

	# Use the profile's gains before allocation. The normalized three-rise
	# mixer has different servo locations and cannot drive this mechanism.
	var pitch := Swash.sample_mode_curve(model.curves_by_mode, "3d", "pitch", sticks[3])
	if not pitch.ok:
		return {ok = false, message = "invalid 3D pitch curve"}
	var limits: PackedFloat64Array = model.body_rate_max_rad_s
	var desired := PackedFloat64Array([sticks[1] * limits[0], -sticks[0] * limits[1],
		sticks[2] * limits[2] if absf(sticks[2]) > model.yaw_deadzone else 0.0])
	# Apply the selected rate bank after the stick deadzone, before feedback.
	for i: int in 3:
		desired[i] *= rate_scale
	var error := M.sub(desired, filtered)
	# The radio stand clears memory on inhibition, including the first
	# inhibited sample. Keep the proportional response visible for setup.
	var memory := prior._integral if yaw_i_enabled else 0.0
	var requested := PackedFloat64Array([pitch.value * model.linkage.collective_rad_per_unit,
		model.body_rate_roll_cyclic_gain_rad_per_rad_s * error[0],
		-model.body_rate_pitch_cyclic_gain_rad_per_rad_s * error[1],
		model.tail_collective_trim_rad + model.yaw_control_sign * (
			model.yaw_rate_kp_rad_per_rad_s * error[2] + model.yaw_rate_ki_rad_per_rad * memory)])
	var command := requested.duplicate()
	for i: int in 4:
		if not is_finite(requested[i]):
			return {ok = false, message = "nonfinite rate correction"}
		var bound := deg_to_rad(Rig.COMMAND_LIMITS_DEG[i])
		command[i] = clampf(requested[i], -bound, bound)
	command[0] = clampf(command[0], model.linkage.collective_min_rad, model.linkage.collective_max_rad)
	for i: int in [1, 2]:
		command[i] = clampf(command[i], -model.linkage.cyclic_max_rad, model.linkage.cyclic_max_rad)
	command[3] = clampf(command[3], model.tail_collective_min_rad, model.tail_collective_max_rad)
	var targets := Rig.targets(command)
	if targets.is_empty():
		return {ok = false, message = "mechanical allocation failed"}
	var pulse: bool = prior._tick % config.period == 0
	var held := targets if pulse else prior._held
	var plan := Servos.prepare_travel(prior._actual, held, config.rates, config.lag_s, DT)
	var actual := Servos.sample_travel(plan, DT)
	var pose := Rig.evaluate(actual, phase_end_rad)
	if not pose.ok:
		return pose

	# Only a real limit inhibits growth. A normal wait for the next pulse
	# must not scale the integral gain. Test slew at the end of the step,
	# so pure slew that reached the target is no longer constrained.
	var residual: float = requested[3] - pose.tail_pitch_rad[0]
	var slew: bool = absf(held[3] - actual[3]) > config.rates[3] * config.lag_s[3]
	var push: float = model.yaw_control_sign * error[2]
	var at_stop: bool = (requested[3] >= model.tail_collective_max_rad and push > 0.0) \
		or (requested[3] <= model.tail_collective_min_rad and push < 0.0)
	var blocked: bool = at_stop or ((config.rates[3] == 0.0 or slew) and residual * push > 0.0)
	var integral := memory + error[2] * DT if yaw_i_enabled else 0.0
	if blocked:
		# Opposite-signed memory may unwind to zero, never cross it.
		integral = clampf(integral, minf(memory, 0.0), maxf(memory, 0.0))
	var next := Frame.new()
	next._config = config
	next._tick = prior._tick + 1
	next._filtered = filtered
	next._integral = clampf(integral, -model.yaw_integrator_limit_rad, model.yaw_integrator_limit_rad)
	next._held = held
	next._actual = actual
	return {ok = true, frame = next, tick = next._tick, servo_pulse = pulse,
		filtered_rad_s = filtered.duplicate(), desired_rad_s = desired, requested_rad = requested,
		command_rad = command, targets_rad = targets.duplicate(), held_rad = held.duplicate(),
		actual_rad = actual.duplicate(), pose = pose, yaw_integral = next._integral,
		tail_residual_rad = residual, tail_slew_limited = slew, growth_blocked = blocked}

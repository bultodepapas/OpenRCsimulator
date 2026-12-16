extends RefCounted

## HELI-13a. Laboratory trajectory for a held body-rate controller output.
## For the normalized controller adapter, channels 0..2 are normalized front, rear-right, rear-left swash rise.
## Channel 3 is tail pitch in radians. The owner accepts a sampled endpoint
## only after the entire interval succeeds. No sampled value feeds back here.
const Actuators := preload("res://physics/control_actuators.gd")
const Electronics := preload("res://physics/rotorcraft/electronics.gd")
const M := preload("res://physics/math3d.gd")
const Swash := preload("res://physics/rotorcraft/swash.gd")
const LAW := "openrc-heli-held-slew-lag-v1"
const TAIL := Swash.SERVO_COUNT
const COUNT := TAIL + 1


## Opaque in-memory handle returned by prepare_travel().
class Travel:
	var _duration_s: float
	var _channels: Array


class HeldInterval:
	var _motion: Travel
	var _linkage: Dictionary


## Sample electronics once. No trainer heading, external trim or controller
## memory update is implied. Rates are travel units/s for each channel.
static func prepare(model: Dictionary, state: PackedFloat64Array, sticks: PackedFloat64Array,
		actual: PackedFloat64Array, rates: PackedFloat64Array, lag_s: PackedFloat64Array,
		duration_s: float) -> Dictionary:
	if model.get("law") != Electronics.BODY_RATE_LAW or not is_finite(duration_s) or duration_s <= 0.0 \
			or actual.size() != COUNT or rates.size() != COUNT or lag_s.size() != COUNT:
		return {ok = false, message = "expected FBL model, positive interval and four servo channels"}
	var demand := Electronics.evaluate(model, state, sticks, "3d", false)
	if not demand.ok:
		return demand
	var targets := PackedFloat64Array()
	for i: int in COUNT:
		var low: float = model.tail_collective_min_rad if i == TAIL else -1.0
		var high: float = model.tail_collective_max_rad if i == TAIL else 1.0
		if not is_finite(actual[i]) or actual[i] < low or actual[i] > high:
			return {ok = false, message = "invalid position for servo %d" % i}
		var target: float = demand.tail_collective_rad if i == TAIL else demand.swash_servo_targets[i]
		if not is_finite(target) or target < low or target > high:
			return {ok = false, message = "invalid controller target for servo %d" % i}
		targets.append(target)
	var motion := prepare_travel(actual, targets, rates, lag_s, duration_s)
	if motion == null:
		return {ok = false, message = "invalid servo motion"}
	var plan := HeldInterval.new()
	plan._motion = motion
	plan._linkage = model.linkage
	return {ok = true, plan = plan, demand = demand}


## Four held channels in the caller's coordinates. The mechanical installation
## owns travel limits and mixing. Rates have the corresponding units per second.
static func prepare_travel(actual: PackedFloat64Array, targets: PackedFloat64Array,
		rates: PackedFloat64Array, lag_s: PackedFloat64Array, duration_s: float) -> Travel:
	if actual.size() != COUNT or targets.size() != COUNT or rates.size() != COUNT or lag_s.size() != COUNT \
			or not is_finite(duration_s) or duration_s <= 0.0:
		return null
	var channels: Array = []
	for i: int in COUNT:
		var target := targets[i]
		var distance := absf(target - actual[i])
		if not is_finite(distance) or not is_finite(rates[i]) or rates[i] < 0.0 \
				or not is_finite(lag_s[i]) or lag_s[i] < 0.0:
			return null
		var slew_s := INF
		if distance == 0.0:
			slew_s = 0.0
		elif rates[i] > 0.0:
			# End of constant-rate travel when the residual reaches rate * tau.
			slew_s = maxf(0.0, distance / rates[i] - lag_s[i])
		var channel := {start = actual[i], target = target, rate = rates[i], lag_s = lag_s[i], slew_s = slew_s}
		channel.make_read_only()
		channels.append(channel)
	channels.make_read_only()
	var motion := Travel.new()
	motion._duration_s = duration_s
	motion._channels = channels
	return motion


## Closed form of dx/dt = clamp((target - x)/tau, -rate, rate).
## Zero lag gives pure slew. Zero rate jams at the accepted position.
static func _position(channel: Dictionary, t: float) -> float:
	var x: float = channel.start
	var target: float = channel.target
	if t == 0.0 or x == target or channel.rate == 0.0:
		return x
	if t < channel.slew_s:
		return Actuators.rate_limit(x, target, channel.rate, t)
	if channel.lag_s == 0.0:
		return target
	var remaining: float = (t - channel.slew_s) / channel.lag_s
	var join := Actuators.rate_limit(x, target, channel.rate, channel.slew_s)
	# Avoid cancellation in 1-exp(-z) for short intervals.
	if remaining < 1.0e-5:
		return join + (target - join) * remaining * (1.0 - remaining * (0.5 - remaining / 6.0))
	return target + (join - target) * M.exp_(-remaining)


## Every query starts from the same snapshot, including repeated RK midpoints.
static func sample_travel(plan: Travel, elapsed_s: float) -> PackedFloat64Array:
	if plan == null or plan._channels.size() != COUNT or not is_finite(elapsed_s) \
			or elapsed_s < 0.0 or elapsed_s > plan._duration_s:
		return PackedFloat64Array()
	var positions := PackedFloat64Array()
	for channel: Dictionary in plan._channels:
		var x := _position(channel, elapsed_s)
		if not is_finite(x):
			return PackedFloat64Array()
		# At a nearly instantaneous join x0 + (target - x0) can round
		# past target. Enforce the exact monotone solution's bounds.
		positions.append(clampf(x, minf(channel.start, channel.target), maxf(channel.start, channel.target)))
	return positions


static func sample(plan: HeldInterval, elapsed_s: float) -> Dictionary:
	var positions := sample_travel(plan._motion, elapsed_s) if plan != null else PackedFloat64Array()
	if positions.is_empty():
		return {ok = false, message = "invalid held servo interval or sample time"}
	var pitch := Swash.linkage_output(positions.slice(0, TAIL), plan._linkage)
	if not pitch.ok:
		return pitch
	return {ok = true, positions = positions, collective_75_rad = pitch.theta0_rad,
		cyclic_forward_rad = pitch.longitudinal_rad, cyclic_right_rad = pitch.lateral_rad,
		tail_collective_rad = positions[TAIL]}

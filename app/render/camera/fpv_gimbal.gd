## Body-following yaw then local pitch. Inputs become eligible after the frame's
## accepted ticks. Rendering samples the two achieved joint positions.
extends RefCounted

const RATE_DEG_S := 90.0
const DEFAULT_SLEW := Vector2(RATE_DEG_S, RATE_DEG_S)

enum Command { ANGLE, RATE, HOLD }

var limits_deg: Vector2
var negative_travel_deg: Vector2
var slew_deg_s: Vector2
var source := ""

var _requested := Vector2.ZERO
var _requested_mode := Command.ANGLE
var _input_dirty := false
var _eligible_tick := -1
var _eligible := Vector2.ZERO
var _eligible_mode := Command.ANGLE
var _eligible_source := ""
var _active := Vector2.ZERO
var _active_mode := Command.ANGLE
var _active_source := ""
var _yaw_deg := 0.0
var _pitch_deg := 0.0
var _prev_yaw := 0.0
var _prev_pitch := 0.0
var _achieved_rate := Vector2.ZERO
var _tick := -1
var _time_s := 0.0
var reference_steps := 0


func _init(travel: Vector2, negative_travel: Variant = null, slew := DEFAULT_SLEW) -> void:
	limits_deg = travel
	negative_travel_deg = travel if negative_travel == null else negative_travel
	slew_deg_s = slew


static func valid_limits(travel: Vector2) -> bool:
	return travel.is_finite() and travel.x >= 0.0 and travel.x <= 180.0 and travel.y >= 0.0 and travel.y <= 90.0


static func valid_servos(positive: Vector2, negative: Vector2, slew: Vector2) -> bool:
	return valid_limits(positive) and valid_limits(negative) and slew.is_finite() \
		and slew.x >= 0.0 and slew.y >= 0.0 \
		and (slew.x > 0.0 or (positive.x == 0.0 and negative.x == 0.0)) \
		and (slew.y > 0.0 or (positive.y == 0.0 and negative.y == 0.0))


func _request(value: Vector2, mode: Command, owner: String) -> void:
	_requested = value
	_requested_mode = mode
	source = owner
	_input_dirty = true


func aim_by(delta_deg: Vector2) -> void:
	if delta_deg.is_finite():
		var base := _requested if source in ["mouse", "recenter"] else Vector2(_yaw_deg, _pitch_deg)
		_request((base + delta_deg).clamp(-negative_travel_deg, limits_deg), Command.ANGLE, "mouse")


## A centered angle axis asks for neutral. A centered rate axis holds the
## attained angle. Each side of neutral maps to its own mechanical stop.
func submit_axes(axes: Vector2, owner: String, rate: bool, mask := Vector2i.ONE) -> bool:
	if owner.is_empty() or not axes.is_finite() or axes.abs().x > 1.0 or axes.abs().y > 1.0 \
			or mask == Vector2i.ZERO or mask != mask.clamp(Vector2i.ZERO, Vector2i.ONE):
		return false
	if rate:
		var rates := axes * slew_deg_s * Vector2(mask)
		if limits_deg.x + negative_travel_deg.x == 0.0:
			rates.x = 0.0
		if limits_deg.y + negative_travel_deg.y == 0.0:
			rates.y = 0.0
		_request(rates, Command.RATE, owner)
	else:
		var travel := Vector2(negative_travel_deg.x if axes.x < 0.0 else limits_deg.x,
			negative_travel_deg.y if axes.y < 0.0 else limits_deg.y)
		var target := axes * travel
		# A single assigned knob takes over one joint. Hold the other at the
		# achieved angle even if the prior source was still slewing toward its target.
		if mask.x == 0:
			target.x = _yaw_deg
		if mask.y == 0:
			target.y = _pitch_deg
		_request(target, Command.ANGLE, owner)
	return true


func recenter() -> void:
	_request(Vector2.ZERO, Command.ANGLE, "recenter")


## More events before the same next tick replace this slot in arrival order.
func seal_input_after(accepted_tick: int) -> void:
	if _input_dirty and accepted_tick >= 0 and accepted_tick >= _tick:
		_eligible_tick = accepted_tick + 1
		_eligible = _requested
		_eligible_mode = _requested_mode
		_eligible_source = source
		_input_dirty = false


func hold() -> void:
	_active_mode = Command.HOLD
	_active_source = ""
	_active = Vector2(_yaw_deg, _pitch_deg)
	_requested = _active
	_requested_mode = _active_mode
	_input_dirty = false
	_eligible_tick = -1
	_prev_yaw = _yaw_deg
	_prev_pitch = _pitch_deg
	_achieved_rate = Vector2.ZERO
	source = ""


func reset() -> void:
	_tick = -1
	_yaw_deg = 0.0
	_pitch_deg = 0.0
	hold()


## This scalar reference keeps the accepted yaw/pitch state in float64. Vector2 quantizes
## the user's calibration and commands at the render input boundary, never the integrator.
static func step_axis(angle: float, mode: int, demand: float, positive: float, negative: float,
		slew: float, dt: float) -> float:
	match mode:
		Command.ANGLE:
			return move_toward(angle, clampf(demand, -negative, positive), slew * dt)
		Command.RATE:
			return clampf(angle + clampf(demand, -slew, slew) * dt, -negative, positive)
	return angle


static func step_joints_reference(yaw: float, pitch: float, mode: int, demand: Vector2, positive: Vector2,
		negative: Vector2, slew: Vector2, dt: float) -> PackedFloat64Array:
	if mode < Command.ANGLE or mode > Command.HOLD or not is_finite(dt) or dt <= 0.0 or not demand.is_finite() \
			or not valid_servos(positive, negative, slew) or not is_finite(yaw) or not is_finite(pitch) \
			or yaw < -negative.x or yaw > positive.x or pitch < -negative.y or pitch > positive.y:
		return PackedFloat64Array()
	return PackedFloat64Array([step_axis(yaw, mode, demand.x, positive.x, negative.x, slew.x, dt),
		step_axis(pitch, mode, demand.y, positive.y, negative.y, slew.y, dt)])


## Duplicates and stale publications leave the input queue and endpoints alone.
## A gap starts a new bracket at the last attained position.
func accept(tick: int, time_s: float, step_s: float, evaluator: RefCounted = null) -> void:
	if tick < 1 or tick <= _tick or not is_finite(time_s) or not is_finite(step_s) or time_s < 0.0 or step_s <= 0.0:
		return
	if (_tick >= 0 and (tick != _tick + 1 or not is_equal_approx(time_s - _time_s, step_s))) \
			or (_eligible_tick >= 0 and tick > _eligible_tick):
		hold()
	else:
		if tick == _eligible_tick:
			_active = _eligible
			_active_mode = _eligible_mode
			_active_source = _eligible_source
			_eligible_tick = -1
		_prev_yaw = _yaw_deg
		_prev_pitch = _pitch_deg
		if evaluator == null:
			# No array allocation on the ordinary scalar reference path.
			_yaw_deg = step_axis(_yaw_deg, _active_mode, _active.x, limits_deg.x, negative_travel_deg.x, slew_deg_s.x, step_s)
			_pitch_deg = step_axis(_pitch_deg, _active_mode, _active.y, limits_deg.y, negative_travel_deg.y, slew_deg_s.y, step_s)
			reference_steps += 1
		else:
			var next: PackedFloat64Array = evaluator.step_joints(_yaw_deg, _pitch_deg, _active_mode, _active,
				limits_deg, negative_travel_deg, slew_deg_s, step_s)
			if next.size() == 2:
				_yaw_deg = next[0]
				_pitch_deg = next[1]
		_achieved_rate = Vector2((_yaw_deg - _prev_yaw) / step_s, (_pitch_deg - _prev_pitch) / step_s)
	_tick = tick
	_time_s = time_s


## Constructed on demand for indicators and diagnostics.
func status() -> Dictionary:
	var angles := Vector2(_yaw_deg, _pitch_deg)
	return {
		source = _active_source, requested_source = source, achieved_deg = angles, achieved_rate_deg_s = _achieved_rate,
		target_deg = null if _active_mode == Command.RATE else _active,
		commanded_rate_deg_s = _active if _active_mode == Command.RATE else null,
		min_deg = -negative_travel_deg, max_deg = limits_deg, slew_deg_s = slew_deg_s,
		at_limit = [(limits_deg.x + negative_travel_deg.x) > 0.0 and (angles.x == limits_deg.x or angles.x == -negative_travel_deg.x),
			(limits_deg.y + negative_travel_deg.y) > 0.0 and (angles.y == limits_deg.y or angles.y == -negative_travel_deg.y)],
		recentering = _active_source == "recenter" and angles != Vector2.ZERO,
	}


## Positive yaw looks right, positive pitch looks up. Pitch follows the yawed
## mount's local right axis, including through a bank or an inverted body.
func orientation(fraction: float) -> Basis:
	var t := clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 1.0
	var yaw := lerpf(_prev_yaw, _yaw_deg, t)
	var pitch := lerpf(_prev_pitch, _pitch_deg, t)
	return Basis(Vector3.DOWN, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, deg_to_rad(pitch))

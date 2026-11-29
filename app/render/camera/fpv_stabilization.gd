## Three-axis virtual mount preset. Angles are right yaw, local uptilt, then
## clockwise roll about the lens forward axis. All servo work uses accepted time.
extends RefCounted

const Gimbal := preload("res://render/camera/fpv_gimbal.gd")
const Frames := preload("res://render/frames.gd")
const MIN_DEG := Vector3(-60, -75, -55)
const MAX_DEG := Vector3(60, 60, 55)
const SLEW_DEG_S := Vector3(100, 85, 120)
const VERTICAL_EPSILON := 0.001

var _lock := false
var _angles := Vector3.ZERO
var _previous := Vector3.ZERO
var _target := Vector3.ZERO
var _at_limit := Vector3i.ZERO
var _heading := NAN
var _observed_heading := false
var _error_deg := NAN
var _tick := -1
var _time_s := 0.0


func _init(lock_heading: bool, seed_deg := Vector3.ZERO) -> void:
	_lock = lock_heading
	_angles = seed_deg.clamp(MIN_DEG, MAX_DEG)
	_previous = _angles
	_target = _angles


## NED/FRD to render uses the same proper rotation for the quaternion vector part.
static func accepted_attitude(state: PackedFloat64Array) -> Quaternion:
	if state.size() < 10:
		return Quaternion(0, 0, 0, 0)
	var axis := Frames.ned_to_render([state[7], state[8], state[9]])
	return Quaternion(axis.x, axis.y, axis.z, state[6])


static func _rotation(angles: Vector3) -> Basis:
	return Basis(Vector3.DOWN, deg_to_rad(angles.x)) * Basis(Vector3.RIGHT, deg_to_rad(angles.y)) \
		* Basis(Vector3.FORWARD, deg_to_rad(angles.z))


func orientation(fraction: float) -> Basis:
	var t := clampf(fraction, 0.0, 1.0) if is_finite(fraction) else 1.0
	return _rotation(_previous.lerp(_angles, t))


func hold() -> void:
	_previous = _angles


## The nearest mechanical stop is measured around the circle. At exactly the
## opposite azimuth, keep the current side instead of hunting between stops.
static func _reachable(raw: float, low: float, high: float, current: float) -> float:
	if raw >= low and raw <= high:
		return raw
	var dlo := absf(wrapf(raw - low, -180.0, 180.0))
	var dhi := absf(wrapf(raw - high, -180.0, 180.0))
	if absf(dlo - dhi) < 0.5:
		return low if absf(current - low) < absf(current - high) else high
	return low if dlo < dhi else high


func _solve(local: Basis) -> Vector3:
	var forward := -local.z
	var horizontal := Vector2(forward.x, forward.z).length()
	var yaw := rad_to_deg(atan2(forward.x, -forward.z)) if horizontal > VERTICAL_EPSILON else _angles.x
	var pitch := rad_to_deg(atan2(forward.y, horizontal))
	var target := Vector3(_reachable(yaw, MIN_DEG.x, MAX_DEG.x, _angles.x), clampf(pitch, MIN_DEG.y, MAX_DEG.y), 0)
	# Resolve roll around the attainable optical axis. This also avoids the
	# coupled yaw/roll Euler singularity when the requested ray is vertical.
	var up := _rotation(target).transposed() * local.y
	var roll := rad_to_deg(atan2(up.x, up.y)) if Vector2(up.x, up.y).length() > VERTICAL_EPSILON else _angles.z
	target.z = _reachable(roll, MIN_DEG.z, MAX_DEG.z, _angles.z)
	_at_limit = Vector3i(int(not is_equal_approx(yaw, target.x)), int(not is_equal_approx(pitch, target.y)),
		int(not is_equal_approx(roll, target.z)))
	return target


## Refused attitude/time consumes no commands. A missing accepted observation
## freezes the bracket and reacquires the heading after the cut.
func accept(tick: int, time_s: float, step_s: float, attitude: Quaternion, mount: Basis, commands: Gimbal,
		evaluator: RefCounted = null) -> bool:
	var norm := attitude.length_squared()
	if tick < 1 or tick <= _tick or not is_finite(time_s) or time_s < 0.0 or not is_finite(step_s) or step_s <= 0.0 \
			or not is_finite(norm) or absf(norm - 1.0) > 0.001 or not mount.is_finite() \
			or mount.determinant() <= 0.0 or not (mount.transposed() * mount).is_equal_approx(Basis.IDENTITY):
		return false
	var gap := _tick >= 0 and (tick != _tick + 1 or not is_equal_approx(time_s - _time_s, step_s))
	_tick = tick
	_time_s = time_s
	_previous = _angles
	commands.accept(tick, time_s, step_s, evaluator)
	if gap:
		_heading = NAN
		_observed_heading = false
		_error_deg = NAN
		_target = _angles
		_at_limit = Vector3i.ZERO
		return true
	var body := Basis(attitude.normalized())
	var base := body * mount
	if not _lock or not is_finite(_heading):
		var nose := -(base * _rotation(_angles)).z if _lock else -body.z
		_observed_heading = Vector2(nose.x, nose.z).length() > VERTICAL_EPSILON
		if _observed_heading:
			_heading = atan2(nose.x, -nose.z)
	if not is_finite(_heading):
		return true
	var world_target := Basis(Vector3.DOWN, _heading) * commands.orientation(1.0)
	_target = _solve(base.transposed() * world_target)
	var step := SLEW_DEG_S * step_s
	_angles = Vector3(move_toward(_angles.x, _target.x, step.x), move_toward(_angles.y, _target.y, step.y),
		move_toward(_angles.z, _target.z, step.z))
	var achieved := (base * _rotation(_angles)).get_rotation_quaternion()
	_error_deg = rad_to_deg(achieved.angle_to(world_target.get_rotation_quaternion()))
	return true


func status() -> Dictionary:
	return {achieved_deg = _angles, target_deg = _target, min_deg = MIN_DEG, max_deg = MAX_DEG, slew_deg_s = SLEW_DEG_S,
		limited = _at_limit, error_deg = _error_deg, heading_rad = _heading, heading_observed = _observed_heading, accepted_tick = _tick}

## Reference for the optional native renderer. Exact response to linear drag,
## gravity and a short constant acceleration, evaluated from the release clock.
extends RefCounted

var _initial: Vector3
var _wind: Vector3
var _boost: Vector3
var _drag: float
var _burn: float


func configure(initial: Vector3, wind: Vector3, boost: Vector3, drag: float, burn: float) -> void:
	_initial = initial
	_wind = wind
	_boost = boost
	_drag = drag
	_burn = burn


func _response(t: float) -> float:
	return (1.0 - exp(-_drag * t)) / _drag


func position_at(t: float) -> Vector3:
	var f := _response(t)
	var q := (t - f) / _drag
	var coast := maxf(0.0, t - _burn)
	var qc := (coast - _response(coast)) / _drag if coast > 0.0 else 0.0
	return _wind * t + (_initial - _wind) * f + Vector3.DOWN * (9.81 * q) + _boost * (q - qc)


func velocity_at(t: float) -> Vector3:
	var f := _response(t)
	var fc := _response(t - _burn) if t > _burn else 0.0
	return _wind + (_initial - _wind) * (1.0 - _drag * f) + Vector3.DOWN * (9.81 * f) + _boost * (f - fc)

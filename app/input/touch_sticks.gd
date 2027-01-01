## Events move the two sticks. The flight samples absolute positions at its own tick rate.
extends RefCounted

const PICKUP_DISTANCE := 0.10 # One twentieth of total throttle travel.

var left := Vector2.DOWN
var right := Vector2.ZERO
var throttle_left := true
var _left_id := -1
var _right_id := -1
var _tracking_throttle := false
var _cut_until_lift := false


func owns(index: int) -> bool:
	return index >= 0 and (index == _left_id or index == _right_id)


func owns_left(index: int) -> bool:
	return index >= 0 and index == _left_id


func has_capture() -> bool:
	return _left_id >= 0 or _right_id >= 0


func press(index: int, on_left: bool, point: Vector2) -> void:
	if index < 0 or owns(index) or not point.is_finite():
		return
	if on_left and _left_id == -1:
		_left_id = index
	elif not on_left and _right_id == -1:
		_right_id = index
	else:
		return
	drag(index, point)


func drag(index: int, point: Vector2) -> void:
	if not owns(index) or not point.is_finite():
		return
	var on_left := index == _left_id
	var target := point.clamp(-Vector2.ONE, Vector2.ONE)
	if on_left == throttle_left and not _tracking_throttle:
		# Acquire at the handle. An off-target tap or a fast crossing cannot change power.
		var current := left.y if on_left else right.y
		_tracking_throttle = not _cut_until_lift and absf(target.y - current) <= PICKUP_DISTANCE
		target.y = current
	if on_left:
		left = target
	else:
		right = target


func release(index: int) -> void:
	if not owns(index):
		return
	var on_left := index == _left_id
	if on_left == throttle_left:
		_tracking_throttle = false
		_cut_until_lift = false
	if on_left:
		_left_id = -1
		left = Vector2(0.0, left.y if throttle_left else 0.0)
	else:
		_right_id = -1
		right = Vector2(0.0, 0.0 if throttle_left else right.y)


func cut() -> void:
	# Keep the horizontal axis live, especially the ailerons in Mode 1.
	_tracking_throttle = false
	_cut_until_lift = (_left_id if throttle_left else _right_id) >= 0
	if throttle_left:
		left.y = 1.0
	else:
		right.y = 1.0


func reset(launch_throttle := 0.0) -> void:
	_left_id = -1
	_right_id = -1
	_tracking_throttle = false
	_cut_until_lift = false
	var handle := Vector2(0.0, 1.0 - 2.0 * clampf(launch_throttle, 0.0, 1.0))
	left = handle if throttle_left else Vector2.ZERO
	right = Vector2.ZERO if throttle_left else handle


func read_raw() -> Dictionary:
	return {stick_positions = true, roll = right.x, pitch = right.y if throttle_left else left.y,
		yaw = left.x, throttle = (1.0 - (left.y if throttle_left else right.y)) * 0.5}

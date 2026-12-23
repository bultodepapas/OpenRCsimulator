extends RefCounted
## SC-HUM-03/05 for the activities without fixed-wing flight's own sampling (helicopter, blimp, quad): the people at the
## field follow the player's aircraft, react to low passes and glance at a crash. One call per drawn frame is enough:
## the gaze model runs on its own fixed step. Presentation only: it reads the drawn pose and the accepted clock.

const FieldBuilder := preload("res://render/field.gd")

var _crash_clock_s := 0.0
var _last_sim_s := NAN


## `held` freezes the crash glance behind a pause menu. A crash can stop the simulation, so its glance continues on the
## frame time from there, as the crash director does.
func update(field_node: Node3D, sim_time_s: float, position_ned: PackedFloat64Array, crashed: bool, held: bool,
		dt: float) -> void:
	if not is_instance_valid(field_node) or position_ned.size() < 3:
		return
	if not crashed:
		_crash_clock_s = 0.0
	elif not held and sim_time_s == _last_sim_s:
		_crash_clock_s += maxf(0.0, dt)
	_last_sim_s = sim_time_s
	FieldBuilder.advance_people(field_node, sim_time_s + _crash_clock_s, [position_ned[0], position_ned[1], position_ned[2]],
		false, [], crashed)

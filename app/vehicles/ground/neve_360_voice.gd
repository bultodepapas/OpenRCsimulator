## Two R4 transmissions in a single spatial emitter. Road contact and impacts
## are mixed once by CarVoice. Only the two brushless shafts need separate phases.
extends "res://audio/car_voice.gd"

const Electric := preload("res://audio/electric_car_voice.gd")
const REDUCTION := (81.0 / 16.0) * (72.0 / 18.0)
var shafts: Array[Electric] = [Electric.new(REDUCTION, 16), Electric.new(REDUCTION, 16)]
var _turn := 0.0


func set_wheels(state: PackedFloat64Array, model: Dictionary) -> void:
	super(state, model)
	_turn = clampf(state[Body.STEER] / model.max_steer_angle_rad, -1.0, 1.0) * model.track_steer_fraction
	for i in 2:
		shafts[i].set_wheels(state, model)
		shafts[i]._spin.fill(_spin[i])


func _observe_motor(telemetry: Dictionary, controls: Dictionary) -> void:
	var drive := _number(controls.get("throttle")) * (-1.0 if controls.get("reverse", false) else 1.0)
	for i in 2:
		var command := (drive + (_turn if i == 0 else -_turn)) / maxf(1.0, absf(drive) + absf(_turn))
		if _number(controls.get("brake")) > 0.0:
			command = 0.0
		shafts[i]._observe_motor(telemetry, {"throttle": absf(command), "reverse": command < 0.0})


func reset_output_fade() -> void:
	super()
	for shaft in shafts:
		shaft.reset_output_fade()


func _render_motor(output: PackedVector2Array) -> void:
	var right := PackedVector2Array()
	right.resize(output.size())
	shafts[0]._render_motor(output)
	shafts[1]._render_motor(right)
	for i in output.size():
		output[i] = (output[i] + right[i]) * 0.5

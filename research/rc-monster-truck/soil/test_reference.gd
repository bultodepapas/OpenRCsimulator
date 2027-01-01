extends SceneTree

const Soil := preload("res://../research/rc-monster-truck/soil/reference.gd")
const STEPS := 48


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Expected one native trace path")
		return
	var input := FileAccess.open(args[0], FileAccess.READ)
	var tray := Soil.fresh()
	if input == null or input.get_length() != (STEPS * 12 + tray.size()) * 8:
		_fail("Invalid native trace")
		return
	for tick in STEPS:
		var sample := input.get_buffer(48).to_float64_array()
		var before := tray.to_byte_array()
		var candidate := Soil.step(tray, int(sample[0]), int(sample[1]), sample[2], sample[3], sample[4], sample[5])
		if candidate.is_empty() or before != tray.to_byte_array():
			_fail("Invalid transaction at tick %d" % tick)
			return
		if candidate.result.to_byte_array() != input.get_buffer(48):
			_fail("Native result differs at tick %d" % tick)
			return
		tray = candidate.tray
	if input.get_buffer(tray.size() * 8) != tray.to_byte_array():
		_fail("Native tray differs")
		return
	var checkpoint := tray.to_byte_array()
	if not Soil.step(tray, 24, 10, 0.005, NAN, 0.0, 1.0 / 240).is_empty() or checkpoint != tray.to_byte_array():
		_fail("Nonfinite slip was accepted or mutated state")
		return
	print("RCV_SOIL_REFERENCE pass ticks=%d cells=%d" % [STEPS, Soil.ROWS * Soil.COLS])
	quit(0)


func _fail(message: String) -> void:
	printerr(message)
	quit(1)

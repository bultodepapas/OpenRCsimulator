extends SceneTree

const Soil := preload("res://../research/rc-monster-truck/soil/reference.gd")
const STEPS := 48
const AXLE_STEPS := 20


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1:
		_fail("Expected one native trace path")
		return
	var input := FileAccess.open(args[0], FileAccess.READ)
	var tray := Soil.fresh()
	if input == null or input.get_length() != (STEPS * 12 + AXLE_STEPS * 24 + 2 * tray.size()) * 8:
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
	tray = Soil.fresh()
	for tick in AXLE_STEPS:
		var samples: Array[PackedFloat64Array] = []
		for i in 4:
			samples.append(PackedFloat64Array([tick + (24 if i < 2 else 8), 20 if i % 2 else 6,
				0.006, 0, 1.5 if i % 2 else -1.5, 1.0 / 240]))
		var before := tray.to_byte_array()
		var candidate := Soil.step_patches(tray, samples)
		if candidate.is_empty() or candidate.result.to_byte_array() != input.get_buffer(4 * 48):
			_fail("Axle result differs at tick %d" % tick)
			return
		if tick == 0:
			samples[3][4] = NAN
			if not Soil.step_patches(tray, samples).is_empty():
				_fail("Bad fourth contact accepted")
				return
			samples[3][4] = 1.5
			samples[3][1] = samples[2][1] + Soil.WIDTH + 1
			if not Soil.step_patches(tray, samples).is_empty():
				_fail("Overlapping lips accepted")
				return
		if before != tray.to_byte_array():
			_fail("Axle transaction mutated its input")
			return
		tray = candidate.tray
	if input.get_buffer(tray.size() * 8) != tray.to_byte_array():
		_fail("Four-wheel tray differs")
		return
	print("RCV_SOIL_REFERENCE pass ticks=%d axle_ticks=%d cells=%d" % [STEPS, AXLE_STEPS, Soil.ROWS * Soil.COLS])
	quit(0)


func _fail(message: String) -> void:
	printerr(message)
	quit(1)

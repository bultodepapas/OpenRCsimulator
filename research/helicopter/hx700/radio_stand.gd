# HELI-15c. Offline channel tape to blade angles. Each run starts after signal loss.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const Monitor := preload("res://input/hx700_radio_monitor.gd")
const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const HX := "res://data/aircraft/hx700_electric_3d_experimental.json"
const SHAFT_HZ := 35.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2 or not args[0].begins_with("--input=") or not args[1].begins_with("--out="):
		_fail("expected --input=TAPE.json --out=REPORT.json")
		return
	var source := FileAccess.open(args[0].trim_prefix("--input="), FileAccess.READ)
	var path := args[1].trim_prefix("--out=")
	if source == null or path.is_empty() or FileAccess.file_exists(path):
		_fail("expected a readable tape and a fresh report path")
		return
	var parser := JSON.new()
	if parser.parse(source.get_as_text()) != OK:
		_fail(parser.get_error_message())
		return
	var tape: Variant = parser.data
	if not tape is Dictionary or tape.size() != 3 or not tape.get("format") is String \
			or tape.format != "openrc-hx700-radio-tape v1" or not tape.get("profile") is Dictionary \
			or not tape.get("runs") is Array or tape.runs.is_empty():
		_fail("invalid radio tape")
		return
	var hx := Data.load_file(HX)
	if not hx.ok:
		_fail("invalid laboratory aircraft")
		return
	var gyro := PackedFloat64Array([0, 0, 0])
	var report := {format = "openrc-hx700-radio-stand v1", profile = tape.profile,
		aircraft_sha256 = hx.input_identity.sha256, geometry_sha256 = Rig.SOURCE,
		law = Monitor.FBL.LAW, hz = Monitor.FBL.HZ, gyro_rad_s = gyro, shaft_hz = SHAFT_HZ,
		gyro_cutoff_hz = Monitor.GYRO_HZ, servo_period_ticks = Monitor.SERVO_PERIOD,
		rates_rad_s = Monitor.RATES, lag_s = Monitor.LAGS, runs = []}
	var monitor := Monitor.new()
	for generation: int in tape.runs.size():
		var run: Variant = tape.runs[generation]
		if not run is Array or run.is_empty():
			_fail("expected a nonempty run")
			return
		var start := monitor.begin(hx.raw, tape.profile, generation)
		if not start.ok:
			_fail(start.message)
			return
		var rows := []
		for tick: int in run.size():
			var values: Variant = run[tick]
			if not values is Array or values.size() != Monitor.FUNCTIONS.size() \
					or not values.all(func(v: Variant) -> bool: return typeof(v) in [TYPE_INT, TYPE_FLOAT]):
				_fail("expected eight numbers at run %d tick %d" % [generation, tick])
				return
			var phase := TAU * SHAFT_HZ * (tick + 1) / Monitor.FBL.HZ
			var result := monitor.sample(generation, tick, PackedFloat64Array(values), tick, gyro, phase)
			if not result.ok:
				_fail("run %d tick %d: %s" % [generation, tick, result.message])
				return
			result.phase_end_rad = phase
			rows.append(result)
		report.runs.append(rows)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(report, "", true, true)):
		_fail("cannot write radio report")
		return
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK:
		_fail("cannot flush radio report")
		return
	print("HELI-15c radio stand passed, ", report.runs.size(), " runs")
	quit(0)


func _fail(message: String) -> void:
	printerr(message)
	quit(1)

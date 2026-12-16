# HELI-15c. Prescribed four-stick and body-gyro experiment, without a flight plant.
extends SceneTree

const Data := preload("res://physics/rotorcraft_data.gd")
const FBL := preload("res://physics/rotorcraft/sampled_fbl.gd")
const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const HX := "res://data/aircraft/hx700_electric_3d_experimental.json"
const GENERATION := 1
const SHAFT_HZ := 35.0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].begins_with("--out=") or args[0] == "--out=":
		printerr("expected --out=PATH")
		quit(1)
		return
	var path := args[0].trim_prefix("--out=")
	var hx := Data.load_file(HX)
	if FileAccess.file_exists(path) or not hx.ok:
		printerr("expected a fresh report path and an admitted laboratory profile")
		quit(1)
		return
	var report := {format = "openrc-hx700-fbl-stand v1", law = FBL.LAW, hz = FBL.HZ,
		shaft_hz = SHAFT_HZ, aircraft_sha256 = hx.input_identity.sha256, geometry_sha256 = Rig.SOURCE,
		generation = GENERATION, runs = []}
	for period: int in [1, 2, 4]:
		for cutoff: float in [0.0, 20.0]:
			var run := _run(hx.raw, period, cutoff)
			if not run.ok:
				printerr(run.message)
				quit(1)
				return
			report.runs.append(run)
			print("Pulse period ", period, " ticks, filter ", cutoff, " Hz, first horn motion after ",
				run.response_ticks, " ticks, first filtered roll sample ", run.rows[60].filtered_rad_s[0], " rad/s")
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(report, "", true, true)):
		printerr("cannot write sampled controller trace")
		quit(1)
		return
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK:
		printerr("cannot flush sampled controller trace")
		quit(1)
		return
	print("HELI-15c sampled FBL stand passed")
	quit(0)


func _run(raw: Dictionary, period: int, cutoff: float) -> Dictionary:
	var rates := PackedFloat64Array([4, 4, 4, 8])
	var lag := PackedFloat64Array([0.02, 0.02, 0.02, 0.01])
	var start := FBL.begin(raw, GENERATION, cutoff, period, rates, lag)
	if not start.ok:
		return start
	var frame: FBL.Frame = start.frame
	var rows: Array = []
	var response_ticks := 0
	for tick: int in FBL.HZ:
		var sticks := PackedFloat64Array([0, 0, 0, 0])
		var gyro := PackedFloat64Array([0, 0, 0])
		if tick >= 1 and tick < 31:
			sticks[1] = 0.8
		elif tick >= 60 and tick < 90:
			gyro[0] = 2.0
		elif tick >= 120 and tick < 180:
			sticks = PackedFloat64Array([0.5, -0.3, 1.0, 1.0])
		elif tick >= 180 and tick < 210:
			sticks = PackedFloat64Array([-0.5, 0.3, -1.0, -1.0])
		var phase := TAU * SHAFT_HZ * (tick + 1) / FBL.HZ
		var sample := FBL.step(frame, GENERATION, tick, sticks, tick, gyro, phase)
		if not sample.ok:
			return sample
		if tick > 0 and response_ticks == 0 and sample.actual_rad[0] != rows[0].actual_rad[0]:
			response_ticks = tick
		frame = sample.frame
		sample.erase("frame")
		sample["input_tick"] = tick
		sample["phase_end_rad"] = phase
		sample["sticks"] = sticks
		sample["gyro_rad_s"] = gyro
		rows.append(sample)
	if response_ticks != period:
		return {ok = false, message = "unexpected step latency"}
	return {ok = true, servo_period_ticks = period, gyro_cutoff_hz = cutoff,
		rates_rad_s = rates, lag_s = lag, response_ticks = response_ticks, rows = rows}

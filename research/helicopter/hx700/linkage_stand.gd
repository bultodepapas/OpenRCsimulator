# HELI-13a. Prescribed mechanical commands, synthetic horn rates and lags.
# Independent of the provisional normalized FBL mixer and flight release.
extends SceneTree

const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const Servos := preload("res://physics/rotorcraft/servo_interval.gd")
const HZ := 240
const SHAFT_HZ := 35.0
const COMMANDS_DEG := [[10, 0, 0, 0], [8, 6, 6, 10], [-8, -6, 6, -10], [0, 0, 0, 0]]


func _initialize() -> void:
	var output := OS.get_cmdline_user_args()
	if output.size() != 1 or not output[0].begins_with("--out=") or output[0] == "--out=":
		printerr("expected --out=PATH")
		quit(1)
		return
	var path := output[0].trim_prefix("--out=")
	if FileAccess.file_exists(path):
		printerr("choose a fresh report path")
		quit(1)
		return
	var results := {format = "openrc-hx700-linkage-stand v1", source_sha256 = Rig.SOURCE,
		servo_law = Servos.LAW, hz = HZ, shaft_hz = SHAFT_HZ, commands_deg = COMMANDS_DEG, runs = []}
	for speed: float in [4.0, 2.0, 0.0]:
		var result := _run(speed)
		if not result.ok:
			printerr(result.message)
			quit(1)
			return
		results.runs.append(result)
		print("Front-right rad/s ", speed, ", peak blade pitch split during collective (deg) ",
			rad_to_deg(result.peak_split_rad), ", final mean pitch (deg) ", rad_to_deg(result.samples[-1].fit.mean_rad))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null or not file.store_string(JSON.stringify(results, "", true, true)):
		printerr("cannot write linkage trace")
		quit(1)
		return
	file.flush()
	var status := file.get_error()
	file.close()
	if status != OK:
		printerr("cannot flush linkage trace")
		quit(1)
		return
	print("HELI-13a achieved linkage stand passed")
	quit(0)


func _run(front_right_rate: float) -> Dictionary:
	var rates := PackedFloat64Array([4.0, front_right_rate, 4.0, 8.0])
	var lag_s := PackedFloat64Array([0.02, 0.02, 0.02, 0.01])
	var horns := Rig.targets(PackedFloat64Array([0, 0, 0, 0]))
	var rows: Array = []
	var peak_split := 0.0
	for index: int in COMMANDS_DEG.size():
		var command := PackedFloat64Array()
		for angle: float in COMMANDS_DEG[index]:
			command.append(deg_to_rad(angle))
		var target := Rig.targets(command)
		var plan := Servos.prepare_travel(horns, target, rates, lag_s, 0.25)
		if plan == null:
			return {ok = false, message = "invalid held horn motion for command %d" % index}
		for i: int in range(1, (HZ >> 2) + 1):
			var tick := rows.size() + 1
			var phase := TAU * SHAFT_HZ * tick / HZ
			var trial := Servos.sample_travel(plan, float(i) / HZ)
			var pose := Rig.evaluate(trial, phase)
			if not pose.ok:
				return {ok = false, message = "sample %d: %s" % [tick, pose.message]}
			var row := {tick = tick, command = index, phase_rad = phase, target_rad = Array(target),
				horns_rad = Array(trial), normal = Array(pose.normal), height_m = pose.height_m,
				main_pitch_rad = Array(pose.main_pitch_rad), tail_pitch_rad = Array(pose.tail_pitch_rad),
				slide_m = pose.slide_m, bellcrank_rad = pose.bellcrank_rad, residuals_m = Array(pose.residuals_m)}
			if i == (HZ >> 2):
				row.fit = Rig.main_harmonics(trial)
				if not row.fit.ok:
					return row.fit
			if index == 0:
				peak_split = maxf(peak_split, absf(pose.main_pitch_rad[0] - pose.main_pitch_rad[1]))
			rows.append(row)
			horns = trial
	return {ok = true, rates_rad_s = Array(rates), lag_s = Array(lag_s), peak_split_rad = peak_split, samples = rows}

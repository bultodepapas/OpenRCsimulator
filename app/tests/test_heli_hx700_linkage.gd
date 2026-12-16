# HELI-13a: compare the independent mechanism with captured Blender frames.
extends SceneTree

const Rig := preload("res://physics/rotorcraft/hx700_linkage.gd")
const Servos := preload("res://physics/rotorcraft/servo_interval.gd")
const ORACLE := "res://../research/helicopter/reference/hx700_motion_oracle.json"
const PROFILE := "res://assets/aircraft/hx-700/articulated/construction.json"
var checks := 0
var failures := 0
var maximum_angle := 0.0
var maximum_distance := 0.0
var maximum_closure := 0.0


func check(label: String, ok: bool) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL ", label)


func _initialize() -> void:
	var path := ProjectSettings.globalize_path(ORACLE)
	if FileAccess.get_sha256(path) != "da7888a45377d4f1628d9cbe2495804c1d6e4da2a863dbd82edc819a14b3d6d7" \
			or FileAccess.get_sha256(PROFILE) != "0fc621542b5ed523f903518fdbb3508c4c98672de59f0cdeea089eeb6c469d23":
		printerr("Missing or changed HX-700 reference")
		quit(1)
		return
	var oracle: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PROFILE))
	check("common authored geometry", oracle.source_sha256 == Rig.SOURCE and profile.source.sha256 == Rig.SOURCE)
	check("all rods present", profile.linkages.size() == Rig.LENGTHS.size())
	for i: int in Rig.LENGTHS.size():
		check("link length %d" % i, absf(profile.linkages[i].length_m - Rig.LENGTHS[i]) < 1.0e-15)
	for sample: Dictionary in oracle.samples:
		_compare(sample)
	_sweep()
	_response()
	_independent_horns()
	_harmonics()
	_negative()
	print("HX reference max angle rad ", maximum_angle, ", distance m ", maximum_distance,
		", internal closure m ", maximum_closure)
	print("HELI-13a HX-700 linkage: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)


func _compare(sample: Dictionary) -> void:
	var angles := PackedFloat64Array()
	for i: int in 4:
		angles.append(deg_to_rad(sample.inputs[i]))
	var horns := Rig.targets(angles)
	var f: Dictionary = sample.frames
	# Frame columns in the recorded glTF axes. The rear horn turns about X.
	var measured := PackedFloat64Array()
	for id: String in ["actuator.cyclic.front_left", "actuator.cyclic.front_right",
			"actuator.cyclic.rear", "actuator.tail"]:
		var frame: Array = f[id]
		measured.append(atan2(frame[5], frame[4]) if id.ends_with("rear") else atan2(-frame[1], frame[0]))
	var pose := Rig.evaluate(measured, sample.inputs[4])
	check("source pose reachable %s" % [sample.inputs], pose.ok and horns.size() == 4)
	if not pose.ok or horns.size() != 4:
		return
	var angular := 0.0
	for i: int in 4:
		angular = maxf(angular, absf(horns[i] - measured[i]))
	for i: int in 2:
		var side := "a" if i == 0 else "b"
		var direction := 1.0 if i == 0 else -1.0
		var main: Array = f["main.grip." + side]
		var tail: Array = f["tail.grip." + side]
		angular = maxf(angular, absf(pose.main_pitch_rad[i] - direction * atan2(main[1], main[4])))
		angular = maxf(angular, absf(pose.tail_pitch_rad[i] - direction * atan2(tail[2], tail[8])))
	# World Y rotation has -sin(crank) in column X, row Z.
	var bell: Array = f["tail.bellcrank"]
	angular = maxf(angular, absf(pose.bellcrank_rad - atan2(-bell[2], bell[0])))
	var swash: Array = f["swash.fixed"]
	var normal := PackedFloat64Array([swash[3], -swash[5], swash[4]])
	var chord_sq := 0.0
	for i: int in 3:
		chord_sq += (pose.normal[i] - normal[i]) ** 2
	angular = maxf(angular, 2.0 * asin(0.5 * sqrt(chord_sq)))
	var distance := maxf(absf(pose.height_m - swash[10]), absf(0.0295 - pose.slide_m - f["tail.slider"][11]))
	maximum_angle = maxf(maximum_angle, angular)
	maximum_distance = maxf(maximum_distance, distance)
	check("signed horn, normal and grip agreement %s: %.9f" % [sample.inputs, angular], angular < 2.0e-5)
	check("mast and slider agreement", distance < 2.0e-6)


func _sweep() -> void:
	var ok := true
	for collective: float in [-13, 0, 13]:
		for lateral: float in [-10, 0, 10]:
			for forward: float in [-10, 0, 10]:
				for tail: float in [-20, 20]:
					var horns := Rig.targets(PackedFloat64Array([deg_to_rad(collective), deg_to_rad(lateral),
						deg_to_rad(forward), deg_to_rad(tail)]))
					for i: int in 24:
						var phase := TAU * i / 24.0
						var a := Rig.evaluate(horns, phase)
						var b := Rig.evaluate(horns, phase + PI)
						if not a.ok or not b.ok:
							ok = false
							continue
						for residual: float in a.residuals_m:
							maximum_closure = maxf(maximum_closure, absf(residual))
						ok = ok and a.residuals_m.size() == 9 and absf(a.main_pitch_rad[0] - b.main_pitch_rad[1]) < 1.0e-12 \
							and absf(a.tail_pitch_rad[0] - deg_to_rad(tail)) < 1.0e-12 and a.tail_pitch_rad == b.tail_pitch_rad
						if lateral == 0.0 and forward == 0.0:
							ok = ok and absf(a.main_pitch_rad[0] - deg_to_rad(collective)) < 1.0e-8
	check("mixed limits, tail inverse, opposite grip symmetry and collective", ok and maximum_closure <= Rig.CLOSURE_M)


func _response() -> void:
	var start := Rig.targets(PackedFloat64Array([0, 0, 0, 0]))
	var target := Rig.targets(PackedFloat64Array([0.15, 0, 0, 0.2]))
	var original := start.to_byte_array()
	var lag := PackedFloat64Array([0.02, 0.02, 0.02, 0.01])
	var plan := Servos.prepare_travel(start, target, PackedFloat64Array([4, 0, 4, 8]), lag, 0.25)
	var midpoint := Servos.sample_travel(plan, 0.125)
	var pose := Rig.evaluate(midpoint, 0.0)
	check("jammed FR tilts the swash and separates blade pitches", pose.ok and midpoint[1] == start[1]
		and absf(pose.normal[1]) > 0.01 and absf(pose.main_pitch_rad[0] - pose.main_pitch_rad[1]) > 0.01)
	check("tail can move despite jammed swash horn", pose.ok and absf(pose.tail_pitch_rad[0] - 0.2) < 0.001)
	check("bad phase refuses pose", not Rig.evaluate(midpoint, NAN).ok)
	check("rejected sample leaves prior horns and trial unchanged", original == start.to_byte_array()
		and midpoint.to_byte_array() == Servos.sample_travel(plan, 0.125).to_byte_array())


func _independent_horns() -> void:
	# Each horn stays jammed in turn. Move the others independently
	# through two full shaft turns across both sides of zero.
	for jam: int in 4:
		for direction: int in [-1, 1]:
			var previous := PackedFloat64Array()
			var continuous := true
			for i: int in range(-240, 241):
				var phase := direction * TAU * i / 240.0
				var horns := PackedFloat64Array([0.4 * sin(phase), 0.3 * cos(phase),
					0.2 * sin(phase * 2.0), 0.35 * cos(phase * 2.0)])
				horns[jam] = 0.1
				var result := Rig.evaluate(horns, phase)
				if not result.ok:
					continuous = false
					break
				var pitches: PackedFloat64Array = result.main_pitch_rad + result.tail_pitch_rad
				if not previous.is_empty():
					for j: int in 4:
						continuous = continuous and absf(pitches[j] - previous[j]) < 0.05
				previous = pitches
				for residual: float in result.residuals_m:
					maximum_closure = maxf(maximum_closure, absf(residual))
			check("continuous independent horns %d direction %d" % [jam, direction],
				continuous and maximum_closure <= Rig.CLOSURE_M)


func _harmonics() -> void:
	# Compare the opposing-blade fit with one blade at 128 offset phases.
	for command: Array in [[0.1, 0, 0, 0], [0, 0.15, 0, 0], [-0.2, 0.13, -0.14, 0]]:
		var horns := Rig.targets(PackedFloat64Array(command))
		var fit := Rig.main_harmonics(horns)
		check("harmonics available", fit.ok)
		if not fit.ok:
			return
		var mean := 0.0
		var cosine := 0.0
		var sine := 0.0
		for i: int in 128:
			var phase := TAU * (i + 0.5) / 128.0
			var pitch: float = Rig.evaluate(horns, phase).main_pitch_rad[0]
			mean += pitch / 128.0
			cosine += pitch * cos(phase) / 64.0
			sine += pitch * sin(phase) / 64.0
		check("frozen phase fit agrees with finer single-blade projection", absf(fit.mean_rad - mean) < 1.0e-12
			and absf(fit.cosine_rad - cosine) < 1.0e-12 and absf(fit.sine_rad - sine) < 1.0e-12)
		if command[1] == 0:
			check("pure collective", absf(mean - command[0]) < 1.0e-8 and fit.peak_residual_rad < 1.0e-10)
		else:
			check("cyclic produces a measurable nonharmonic component", fit.peak_residual_rad > 1.0e-6)


func _negative() -> void:
	for i: int in 4:
		for value: float in [NAN, INF, 0.71, -0.71]:
			var bad := PackedFloat64Array([0, 0, 0, 0])
			bad[i] = value
			check("invalid linkage input", Rig.targets(bad).is_empty() and not Rig.evaluate(bad, 0.0).ok)
	var empty := PackedFloat64Array()
	var rest := PackedFloat64Array([0, 0, 0, 0])
	check("no interval on missing target", Servos.prepare_travel(rest, empty, rest, rest, 0.1) == null)
	check("no positions from an invalid interval", Servos.sample_travel(null, 0.0).is_empty())
	check("reject collective above the mechanical range", Rig.targets(PackedFloat64Array([0.24, 0, 0, 0])).is_empty())
	check("no projection on a nonfinite input", not Rig.main_harmonics(PackedFloat64Array([0, 0, NAN, 0])).ok)
	check("bad horn count", not Rig.evaluate(PackedFloat64Array([0, 0, 0]), 0.0).ok)
	check("phase outside source range", not Rig.evaluate(PackedFloat64Array([0, 0, 0, 0]), 1000001.0).ok)
	check("no trigonometric clamp on impossible closure", is_nan(Rig._angle(1, 0, 4, 0, 0, 1)))

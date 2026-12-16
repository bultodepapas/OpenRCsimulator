## Fixed-input handling comparison. Run with the checked runner and -- --output=path.json.
extends SceneTree

const V := preload("res://physics/ground_vehicle/vehicle_dynamics.gd")
const N := preload("res://physics/ground_vehicle/nitro_dynamics.gd")
const Data := preload("res://physics/ground_vehicle/vehicle_data.gd")

const DRIVE := {"steering": 0.0, "throttle": 1.0, "brake": 0.0, "reverse": false}
const BRAKE := {"steering": 0.0, "throttle": 0.0, "brake": 1.0, "reverse": false}


func _road(_n: float, _e: float) -> Dictionary:
	return {"height_m": 0.0, "normal_ned": PackedFloat64Array([0.0, 0.0, -1.0]),
		"mu": 0.85, "rolling": 1.0, "surface_id": "flat"}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var arguments := OS.get_cmdline_user_args()
	if arguments.has("--split"):
		_split()
	elif arguments.has("--rotor"):
		_rotor()
	elif arguments.has("--ride"):
		_ride()
	elif arguments.size() == 1 and arguments[0].begins_with("--output="):
		_drive(arguments[0].trim_prefix("--output="))
	else:
		printerr("Use --output=<fresh path>, --split, --rotor or --ride")
		quit(2)


func _drive(path: String) -> void:
	if not path.is_absolute_path() or FileAccess.file_exists(path):
		quit(2)
		return
	var records := []
	for nitro in [false, true]:
		var dynamics = N if nitro else V
		var model: Dictionary = Data.load_file(Data.MONSTER_CAR_2_PATH if nitro else Data.DEFAULT_PATH).model
		for throttle in [0.1, 0.25, 0.5, 1.0]:
			for hz in [240, 480, 960]:
				var s: PackedFloat64Array = dynamics.initialize(model, _road).state
				var controls := {"steering": 0.0, "throttle": throttle, "brake": 0.0, "reverse": false}
				var r := {"nitro": nitro, "throttle": throttle, "hz": hz}
				for i in range(1, 5 * hz + 1):
					s = dynamics.step(s, model, controls, 1.0 / hz, _road)
					if s.size() != dynamics.STATE_SIZE:
						quit(1)
						return
					if i % hz == 0:
						r["v%d" % (i / hz)] = s[V.VEL]
						if nitro:
							r["rpm%d" % (i / hz)] = s[N.ENGINE_SPEED] * N.RPM_PER_RAD_S
				var pos := s[V.POS]
				var east := s[V.POS + 1]
				var turn := s.duplicate()
				controls.throttle = 0.0
				controls.brake = 1.0
				for i in range(1, 5 * hz + 1):
					s = dynamics.step(s, model, controls, 1.0 / hz, _road)
					if _stopped(s):
						r.stop_east_m = s[V.POS + 1] - east
						r.stop_m = s[V.POS] - pos
						r.stop_s = float(i) / hz
						break
				if not r.has("stop_m"):
					quit(1)
					return
				controls.brake = 0.0
				controls.steering = 0.45
				for i in hz:
					turn = dynamics.step(turn, model, controls, 1.0 / hz, _road)
				r.turn_east_m = turn[V.POS + 1] - east
				r.turn_forward_m = turn[V.POS] - pos
				r.turn_yaw_rad_s = turn[V.RATE + 2]
				records.append(r)
		print("nitro=", nitro, " native body steps=", V.native_body_steps, " engine steps=", N.native_midpoint_steps)
	if V.native_body_steps == 0 or N.native_midpoint_steps == 0:
		quit(2)
		return
	var out := FileAccess.open(path, FileAccess.WRITE)
	if out == null:
		quit(1)
		return
	var payload := JSON.stringify(records, "\t", true, true)
	out.store_string(payload)
	out.close()
	quit(0 if FileAccess.get_file_as_string(path) == payload else 1)


func _stopped(s: PackedFloat64Array) -> bool:
	return sqrt(s[V.VEL] ** 2 + s[V.VEL + 1] ** 2 + s[V.VEL + 2] ** 2) <= 0.1


func _split() -> void:
	var model: Dictionary = Data.load_file(Data.MONSTER_CAR_2_PATH).model
	var fast: PackedFloat64Array = N.initialize(model, _road).state
	for i in 1200:
		fast = N.step(fast, model, DRIVE, 1.0 / 240.0, _road)
	print("entry ", fast.slice(0, 6))
	for split in [0.5, 0.6, 0.65, 0.7, 0.72, 0.75, 0.8, 0.85]:
		model.brake_front_fraction = split
		for disturbance in [0.0, -0.1, 0.1]:
			var s := fast.duplicate()
			s[V.RATE + 2] += disturbance
			var peak := 0.0
			for i in 1200:
				s = N.step(s, model, BRAKE, 1.0 / 240.0, _road)
				peak = maxf(peak, absf(s[V.RATE + 2]))
				if _stopped(s):
					print("split %.2f yaw %.1f north %.4f east %.4f peak %.4f time %.3f" % [
						split, disturbance, s[0] - fast[0], s[1] - fast[1], peak, (i + 1) / 240.0])
					break
				if i == 1199:
					quit(1)
					return
	print("native ", V.native_body_steps, " ", N.native_midpoint_steps)
	quit(0 if V.native_body_steps > 0 and N.native_midpoint_steps > 0 else 1)


func _ride() -> void:
	for nitro in [false, true]:
		var dynamics = N if nitro else V
		var model: Dictionary = Data.load_file(Data.MONSTER_CAR_2_PATH if nitro else Data.DEFAULT_PATH).model
		var start: PackedFloat64Array = dynamics.initialize(model, _road).state
		var fast := start.duplicate()
		for i in 1200:
			fast = dynamics.step(fast, model, DRIVE, 1.0 / 240.0, _road)
		for hz in [240, 480, 960, 1920]:
			var dropped := start.duplicate()
			dropped[V.POS + 2] -= 0.060
			var peak := 0.0
			var rebound := 0.0
			for i in hz:
				dropped = dynamics.step(dropped, model, V.DEFAULT_CONTROLS, 1.0 / hz, _road)
				for corner in 4:
					peak = maxf(peak, dropped[V.TRAVEL + corner])
				rebound = maxf(rebound, -dropped[V.VEL + 2])
			print("drop ", nitro, " ", hz, " ", peak, " ", rebound, " residual ", dropped[V.POS + 2] - start[V.POS + 2])
			for brake in [0.5, 1.0]:
				var command := BRAKE.duplicate()
				command.brake = brake
				var s := fast.duplicate()
				var upright := 1.0
				for i in 6 * hz:
					s = dynamics.step(s, model, command, 1.0 / hz, _road)
					upright = minf(upright, 1.0 - 2.0 * (s[V.ATT + 1] ** 2 + s[V.ATT + 2] ** 2))
					if _stopped(s):
						print("brake ", nitro, " ", brake, " ", hz, " ", s[V.POS] - fast[V.POS], " ", float(i+1)/hz, " upright ", upright)
						break
					if i == 6 * hz - 1:
						quit(1)
						return
	print("native ", V.native_body_steps, " ", N.native_midpoint_steps)
	quit(0 if V.native_body_steps > 0 and N.native_midpoint_steps > 0 else 1)


func _rotor() -> void:
	var model: Dictionary = Data.load_file(Data.MONSTER_CAR_2_PATH).model
	for inertia in [1e-4, 3e-5, 2e-5, 1.5e-5, 1e-5, 7e-6]:
		model.powertrain.engine_rotor_inertia_kg_m2 = inertia
		for hz in [120, 240, 480, 960]:
			var s: PackedFloat64Array = N.initialize(model, _road).state
			var coupling := -1.0
			var report := [inertia, hz]
			for i in range(1, 2 * hz + 1):
				s = N.step(s, model, DRIVE, 1.0 / hz, _road)
				if s.size() != N.STATE_SIZE:
					quit(1)
					return
				if coupling < 0.0 and s[N.ENGINE_SPEED] > model.powertrain.clutch_engage_start_speed_rad_s:
					coupling = float(i) / hz
				if i % hz == 0:
					report.append_array([s[V.VEL], s[N.ENGINE_SPEED] * N.RPM_PER_RAD_S])
			print(report, " engaged at ", coupling)
	print("native ", V.native_body_steps, " ", N.native_midpoint_steps)
	quit(0 if N.native_midpoint_steps > 0 else 1)

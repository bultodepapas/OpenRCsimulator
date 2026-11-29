extends SceneTree
## NK-8c: the exhaust smoke's propeller wash from the native stage at the published endpoint equals SmokeWash's
## reference (Air.compute with datum wind, Propulsion.thrust_torque, Slipstream.wake's w) bit for bit: the Ct/Cp
## propellers of the Corsair and the P-51 and the GP Extra 300S's glow blade model, the stock aircraft with a
## slipstream. Each flies 480 frames of four ticks on the production field in calm, gusty, turbulent and spatial weather,
## with throttle and pitch changes. Every frame the native w equals the reference, and SmokeWash.speed() and vector()
## are byte-identical with the native answer on and off; spatial weather, another time and another state keep the
## reference. A 1e-9 change is detected. Skips (passes) without the verified library.

const Session := preload("res://sim/flight_session.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const SmokeWash := preload("res://render/smoke/smoke_wash.gd")
const Weather := preload("res://physics/wind_config.gd")
const FRAMES := 480

var _checks := 0
var _failures := 0
var _field: Dictionary


func _initialize() -> void:
	_run.call_deferred()


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL ", label, " ", detail)
	else:
		print("ok ", label)


func _weather(name: String) -> Variant:
	match name:
		"gusty": return Weather.preset("gusty")
		"turbulent": return Weather.preset("turbulent")
		"spatial": return Weather.spatial_defaults()
	return null


func _session(path: String, id: String, weather: String) -> Node:
	var session: Node = Session.new()
	session.input_enabled = false
	session.crash_auto_restart = false
	session.cost_observations_enabled = true
	session.setup_stage_backend(NativeStage.BACKEND_NATIVE)
	session.setup(path, id)
	session.set_process(false)
	session.set_physics_process(false)
	session.set_field(_field)
	var config: Variant = _weather(weather)
	if config != null and not session.setup_weather(config):
		session.free()
		return null
	session.reset()
	if session.glow_is_active() and not bool(session.glow_state().get("running", false)):
		session.glow_start()
	return session


func _run() -> void:
	if not NativeStage.library_status().get("ok", false) \
			or not ClassDB.class_has_method(&"OpenRCNativeKernel", &"stage_endpoint_wash"):
		print("NK8C_SKIP no native library with the endpoint wash")
		quit(0)
		return
	_field = FieldLoader.load_from().field
	var mutation_seen := false
	for aircraft: Array in [["res://data/aircraft/f4u_corsair_250.json", "f4u-corsair-250"],
			["res://data/aircraft/p51d_mustang_120.json", "p51d-mustang-120"],
			["res://data/aircraft/gp_extra_300s_60.json", "gp-extra-300s-60"]]:
		for weather: String in ["calm", "gusty", "turbulent", "spatial"]:
			var session := _session(aircraft[0], aircraft[1], weather)
			if session == null:
				_check("%s %s: a native session" % [aircraft[1], weather], false)
				continue
			var prop: Dictionary = session.aircraft.model.propulsion
			var stats := {native = 0, positive = 0, w_mismatched = 0, wash_mismatched = 0, refusals_answered = 0}
			var first := ""
			for frame: int in FRAMES:
				session.sim.inputs[3] = [0.9, 0.4, 1.0][floori(frame / 160.0) % 3]
				session.sim.inputs[1] = 0.15 if floori(frame / 80.0) % 3 == 1 else 0.0
				for k: int in 4:
					session.sim.step()
				var state: PackedFloat64Array = session.sim.state
				var rpm: float = session.sim.aux[0]
				var time_s: float = session.sim.time()
				var native: PackedFloat64Array = session.published_endpoint_wash(state, time_s, rpm)
				if native.size() == 1:
					stats.native += 1
					if native[0] > 0.0:
						stats.positive += 1
					var reference := PackedFloat64Array([SmokeWash.reference_speed(session, prop, state, rpm, time_s)])
					if var_to_bytes(native) != var_to_bytes(reference):
						stats.w_mismatched += 1
						if first.is_empty():
							first = "frame %d rpm %s: %s / %s" % [frame, rpm, native, reference]
					if not mutation_seen and is_finite(native[0]):
						var altered := native.duplicate()
						altered[0] += 1e-9
						mutation_seen = var_to_bytes(altered) != var_to_bytes(reference)
				# Another time or another state is not the published endpoint: the reference answers.
				var moved := state.duplicate()
				moved[0] += 1.0
				if not session.published_endpoint_wash(state, time_s + 1.0 / 240.0, rpm).is_empty() \
						or not session.published_endpoint_wash(moved, time_s, rpm).is_empty():
					stats.refusals_answered += 1
				session.native_endpoint_wash_enabled = true
				var w_native := SmokeWash.speed(session, prop, state, rpm, time_s)
				var with_native := SmokeWash.vector(prop, state, w_native)
				session.native_endpoint_wash_enabled = false
				var w_reference := SmokeWash.speed(session, prop, state, rpm, time_s)
				var without := SmokeWash.vector(prop, state, w_reference)
				session.native_endpoint_wash_enabled = true
				if var_to_bytes([w_native, with_native]) != var_to_bytes([w_reference, without]):
					stats.wash_mismatched += 1
					if first.is_empty():
						first = "frame %d: wash %s / %s" % [frame, with_native, without]
			var expected_native: bool = weather != "spatial"
			_check("%s %s: the wash equals the reference (%d native frames, %d positive)" % [aircraft[1], weather,
				stats.native, stats.positive], stats.w_mismatched == 0 and stats.wash_mismatched == 0 \
				and stats.refusals_answered == 0 \
				and (stats.native * 2 > FRAMES and stats.positive > 0 if expected_native else stats.native == 0),
				first + str(stats))
			session.free()
	_check("a 1e-9 change to the wash is detected", mutation_seen)
	print("native endpoint wash: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 or _checks == 0 else 0)

## VQ-04b-S09. Separate High launches with OPENRC_STIK_CLOUD_FILM=0, 1, 0.
## Two native runs from the same practice start. Only accepted ticks are presented.
extends "res://tests/capture_field_reflections.gd"

const Approach := preload("res://scenarios/runway_approach.gd")
const Driver := preload("res://tests/landing_test_driver.gd")
const Pilot := preload("res://sim/landing_maneuver.gd")
const Finish := preload("res://aircraft/ugly_stik_finish.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Math3 := preload("res://physics/math3d.gd")
const CROP := Rect2i(720, 300, 480, 480)
var _candidate := false
var _panel: MeshInstance3D
var _vertex: Vector3
var _gear: Node
var _phase := 0.0


func _sequence() -> void:
	_report.format = "VQ-04b-S09"
	_report.sources = {}
	for path in [get_script().resource_path, "res://tests/capture_field_reflections.gd", "res://main.gd",
			"res://render/atmosphere.gd", "res://render/weather/stik_cloud_film.gd",
			"res://render/weather/stik_cloud_film.gdshader", "res://render/cloud_sunlight.gdshaderinc"]:
		_report.sources[path] = FileAccess.get_sha256(path)
	_report.device = RenderingServer.get_video_adapter_name()
	var arm := OS.get_environment("OPENRC_STIK_CLOUD_FILM")
	_candidate = arm == "1"
	_report.film = _candidate
	var session := _flight.session
	_panel = _flight._airplane.root.get_node("wing_frame_right/wing_right_0")
	_vertex = _panel.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX][0]
	if arm not in ["0", "1"] or not _trial.is_empty() or not session.weather_is_calm() \
			or not _flight.livery.is_empty() or _report.conditions.time_of_day or _flight._rig.view != "pilot" \
			or (_flight._stik_cloud_film != null) != _candidate or not _report.errors.is_empty():
		_report.errors.append("Expected default native Club Stik, fixed day, calm air and explicit film switch")
		return
	_gear = _flight._airplane.root.get_node("GroundGearMotion")
	_gear.set_process(false)
	session.crash_auto_restart = false
	session.sim.set_paused(true)
	var fair := _trial_sky()
	var initial := var_to_bytes(session.checkpoint())
	if not _flight.apply_sky_config(fair).ok or _flight._sun.light_angular_distance <= 0.0 \
			or _panel.get_active_material(0) != Finish.covering():
		_report.errors.append("Automatic High must retain the original covering with a finite sun")
		return
	_report.automatic_angle = _flight._sun.light_angular_distance
	_report.sky = fair
	_report.hard = Shadows.apply({shadow_cloud = "on", shadow_softness = "hard"})
	if _flight._sun.light_angular_distance != 0.0 or not _bound() or initial != var_to_bytes(session.checkpoint()):
		_report.errors.append("Hard shadow selection changed physics or failed to bind the required material")
		return
	var error := Approach.configure(session, _flight.field, true)
	if not error.is_empty():
		_report.errors.append(error)
		return
	var trim: Dictionary = session.start
	if not trim.ok:
		_report.errors.append("Approach trim unavailable")
		return
	await _maneuvers(trim)
	Shadows.apply(_report.shadows.requested)
	if _panel.get_active_material(0) != Finish.covering():
		_report.errors.append("Automatic shadow restore left an override")


func _trial_sky() -> Dictionary:
	var fair := SkyConfig.for_preset("fair_cumulus")
	fair.motion = "aloft"
	fair.wind_aloft_speed_mps = 18.0
	fair.wind_aloft_from_deg = 165.0
	return fair


func _maneuvers(trim: Dictionary) -> void:
	for landing in [false, true]:
		await _fly(landing, trim)
		if not _report.errors.is_empty():
			return


func _bound() -> bool:
	if not _candidate:
		return _panel.get_active_material(0) == Finish.covering()
	var film: ShaderMaterial = _flight._stik_cloud_film.material
	return film != null and _panel.get_active_material(0) == film and film.get_shader_parameter("film") == Finish.covering().albedo_texture


func _fly(landing: bool, trim: Dictionary, track := "", roll_sign := 1.0) -> void:
	var session := _flight.session
	var sim: Node = session.sim
	var generation: int = session.statistics_generation
	session.reset()
	_phase = 0.0
	if not session.holds.is_empty() or sim.stop_at_tick >= 0:
		_report.errors.append("Uncontrolled flight hold or tick limit")
		return
	sim.set_paused(false)
	if session.statistics_generation == generation or sim.state != trim.state or sim.tick != 0 or not _bound() \
			or session.stage_backend_identity().backend != "native" or not is_equal_approx(sim.dt(), 1.0 / 240.0):
		_report.errors.append("Practice reset failed")
		return
	var pilot := Pilot.new(sim.state[0], true, trim.throttle, trim.pitch_command)
	if track.is_empty():
		track = "landing" if landing else "pass"
	var touchdown := -1
	var peak_bank := 0.0
	var compression := Array(session.gear_compressions(sim.state))
	var trace := HashingContext.new()
	trace.start(HashingContext.HASH_SHA256)
	await _sample(track, 0, touchdown)
	for i in (3840 if landing else 3120):
		if landing:
			session.commands = pilot.commands(sim.state, -compression.max())
		else:
			# Hold solved trim to the strip, then bank and reverse while crossing the pilot.
			session.commands.roll = 0.0
			if i >= 2520 and i < 2640:
				session.commands.roll = 0.40
			elif i >= 2640 and i < 2832:
				session.commands.roll = -0.48
			elif i >= 2832 and i < 2940:
				session.commands.roll = 0.32
			session.commands.roll *= roll_sign
		sim.inputs = session._inputs()
		if not session.holds.is_empty() or not session._session_after_input():
			_report.errors.append("%s refused tick %d" % [track, i + 1])
			return
		sim.step()
		_phase = fposmod(_phase + TAU * sim.aux[0] * sim.dt() / 60.0, TAU)
		if sim.tick != i + 1 or sim.paused or not session.crash.is_empty() or not sim.fault_reason.is_empty():
			_report.errors.append("%s interrupted at tick %d" % [track, i + 1])
			return
		trace.update(var_to_bytes([sim.inputs, sim.state, sim.aux]))
		compression = Array(session.gear_compressions(sim.state))
		var contact: bool = compression.max() > 0.0
		if contact and touchdown < 0:
			touchdown = sim.tick
			_report.touchdown = _wheel_points(compression)
			if _report.touchdown.is_empty():
				_report.errors.append("First contact outside the runway")
				return
		peak_bank = maxf(peak_bank, absf(_bank()))
		await _sample(track, sim.tick, touchdown)
		if not _report.errors.is_empty():
			return
	if not session._session_after_input():
		_report.errors.append("Invalid last endpoint on " + track)
		return
	_report[track] = {ticks = sim.tick, first_contact = touchdown, peak_bank_deg = peak_bank,
		trace_sha256 = trace.finish().hex_encode(), backend = session.stage_backend_identity()}
	if landing:
		if touchdown < 0 or pilot.phase != "rollout" or _wheel_points(compression).is_empty():
			_report.errors.append("Landing did not reach runway rollout")
	elif touchdown >= 0 or peak_bank < 10.0:
		_report.errors.append("Pass needs an airborne bank")


func _sample(track: String, tick: int, touchdown: int) -> void:
	if tick == 0:
		await _shot(track + "_entry", "pilot", 8)
	elif track == "landing":
		if tick == touchdown or tick in [1440, 1920, 2400, 2640, 2880, 3120, 3360, 3840]:
			await _shot("landing_%04d" % tick)
		if tick == touchdown or tick == 3120:
			await _shot("wheels_%04d" % tick, "return")
	elif tick in [1920, 2400, 3120] or (tick >= 2520 and tick <= 3000 and tick % 40 == 0):
		await _shot("pass_%04d" % tick)
		if tick in [2640, 2840]:
			await _shot("wing_%04d" % tick, "return")


func _wheel_points(compression: Array) -> Dictionary:
	var session := _flight.session
	var points := {}
	for surface: Dictionary in _flight.field.surfaces:
		if surface.id != _flight.field.runway:
			continue
		var contacts: Array = session.current_landing_gear().contacts
		for index in contacts.size():
			if compression[index] <= 0.0:
				continue
			var wheel: Dictionary = contacts[index]
			var point := Driver.contact_state(session.sim.state, wheel.position)
			if absf(point[0] - surface.center_north) >= surface.width_north_south * 0.5 \
					or absf(point[1] - surface.center_east) >= surface.length_east_west * 0.5:
				return {}
			points[wheel.name] = Array(point.slice(0, 3))
	return points


func _bank() -> float:
	return rad_to_deg(Math3.q_to_euler(_flight.session.sim.state.slice(6, 10))[2])


func _shot(label: String, view := "pilot", draws := 2) -> void:
	_present(view)
	_gear.present_at(1.0)
	_flight._airplane.propeller.rotation.z = _phase * float(_flight._airplane.get("propeller_spin_sign", 1.0))
	var sim: Node = _flight.session.sim
	var tick: int = sim.tick
	var point := _panel.to_global(_vertex)
	var transmission := Atmosphere.cloud_sunlight(point)
	var full := view != "pilot" or label in ["pass_2640", "pass_2840", "landing_3120"]
	await _frame(label, draws, Rect2i() if full else CROP)
	if not _bound() or sim.tick != tick or not _report.frames.has(label):
		_report.errors.append("Unexpected draw or film state at " + label)
		return
	var f: Dictionary = _report.frames[label]
	f.full = full
	f.prop_phase = _phase
	f.wheels = {}
	for key in ["left", "right", "tail"]:
		if _flight._airplane.gear.has(key):
			f.wheels[key] = Evidence.transform(_flight._airplane.gear[key].global_transform)
	f.view = view
	f.bank_deg = _bank()
	f.analytic_at_vertex = transmission
	f.sample_point = Evidence.vector(point)
	f.model = Evidence.transform(_flight._airplane.root.global_transform)
	f.gear = Array(_flight.session.gear_compressions(sim.state))
	if _candidate:
		var film: ShaderMaterial = _flight._stik_cloud_film.material
		f.strength = film.get_shader_parameter("cloud_shadow_strength")
		f.cached = film.get_shader_parameter("cloud_shadow_map_enabled") == true \
			and film.get_shader_parameter("cloud_shadow_map_ground_enabled") == true \
			and film.get_shader_parameter("cloud_shadow_map_seed") == film.get_shader_parameter("appearance_shadow_seed")
		if not f.strength > 0.0:
			_report.errors.append("Film has no spatial shade at " + label)
	# Keep identical draw counts across launches. Only the film loses transmission
	# for the control. The field, lighting, sky and aircraft pose stay in place.
	if full:
		var film: ShaderMaterial = _flight._stik_cloud_film.material if _candidate else null
		if film != null:
			film.set_shader_parameter("cloud_shadow_strength", 0.0)
		await _frame(label + "_control", draws)
		if film != null:
			film.set_shader_parameter("cloud_shadow_strength", f.strength)
		if sim.tick != tick or not _report.frames.has(label + "_control"):
			_report.errors.append("Invalid frozen control at " + label)
	print(label, " tick=", tick, " height=", -sim.state[2], " bank=", f.bank_deg, " sunlight=", transmission)

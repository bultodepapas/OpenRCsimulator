## NK-3 joint-stage weather oracle. Uses the real fixed-wing reference session,
## its shared pre_tick and actual OU aux intervals; native stage owns every RK
## weather query. Spatial v5 runs only with the explicit include-spatial option;
## this research adapter does not change application admission.
extends "stage_oracle.gd"

const WeatherConfig := preload("res://physics/wind_config.gd")
const WeatherAdapter := preload("res://sim/native/weather_adapter.gd")
const WindFlow := preload("res://physics/wind_aircraft_flow.gd")
const WeatherField := preload("res://physics/wind_field.gd")
const SimEnvironment := preload("res://sim/environment.gd")


static func _band_weather() -> Dictionary:
	var config: Dictionary = WeatherConfig.preset("spatial-realistic-v1")
	config.spatial_wind.format = "openrc-spatial-wind v3"
	config.spatial_wind.identity.epoch_offset_s = 3.0
	config.spatial_wind.traveling_band = {law = "traveling-transverse-c2-v1", normal_ne = [0.0, 1.0],
		origin_normal_m = -4.0, width_m = 8.0, speed_mps = 1.0, amplitude_mps = 2.0}
	return config


func _extra_option_names() -> PackedStringArray:
	return PackedStringArray(["ticks", "include-spatial"])


func _checks() -> void:
	_report.format = "openrc-nk3-weather-stage-oracle v1"
	_report.weather_stage = {scenarios = [], scenario_coverage = {}, skipped_spatial = [], trajectories = {}, refusals = {}}
	var ticks: int = int(_options.get("ticks", "240"))
	var include_option := str(_options.get("include-spatial", "false"))
	if _states <= 0 or ticks <= 0 or include_option not in ["true", "false"]:
		_failures.append("weather-stage states and trajectory ticks must be positive")
		return
	var include_spatial := include_option == "true"
	_report.weather_stage.include_spatial = include_spatial
	var scenarios: Array[Dictionary] = []
	for preset: Dictionary in WeatherConfig.presets():
		if preset.config.format == WeatherConfig.SPATIAL_FORMAT and not include_spatial:
			_report.weather_stage.skipped_spatial.append(str(preset.id))
		else:
			scenarios.append(preset)
	var angled := WeatherConfig.defaults()
	angled.speed_mps = 3.75
	angled.from_deg = 137.0
	angled.gust_mps = 2.0
	angled.gust_up_mps = -0.4
	scenarios.append({id = "custom-noncardinal", config = angled})
	var combined: Dictionary = WeatherConfig.upgrade_column(WeatherConfig.GENTLE_PRACTICE,
		{atmosphere_mode = "standard_column", field_elevation_m = 100.0})
	scenarios.append({id = "custom-column-and-ou", config = combined})
	if include_spatial:
		var spatial_column: Dictionary = WeatherConfig.preset("spatial-realistic-v1")
		spatial_column.atmosphere_mode = "standard_column"
		spatial_column.field_elevation_m = 100.0
		scenarios.append({id = "custom-spatial-column", config = spatial_column})
		scenarios.append({id = "custom-spatial-band", config = _band_weather()})
	var count := maxi(1, int(ceil(float(_states) / float(scenarios.size()))))
	for scenario: Dictionary in scenarios:
		_check_weather_stage(scenario, count)
	var gust := WeatherConfig.preset("gusty")
	gust.gust_delay_s = 0.0
	var trajectories: Array[Dictionary] = [
		{id = "active-gust", config = gust},
		{id = "turbulent", config = WeatherConfig.preset("turbulent")},
		{id = "standard-column", config = WeatherConfig.preset("standard-column")},
	]
	if include_spatial:
		for preset: Dictionary in WeatherConfig.presets():
			if preset.config.format == WeatherConfig.SPATIAL_FORMAT:
				trajectories.append(preset)
		var active_gust: Dictionary = WeatherConfig.preset("spatial-gusty-v1")
		active_gust.spatial_wind.gusts.events[0].start_s = 0.0
		trajectories.append({id = "spatial-active-gust", config = active_gust})
		var active_thermal: Dictionary = WeatherConfig.preset("spatial-thermal-soaring-v2")
		active_thermal.spatial_wind.thermal_field.cells[0].birth_s = 0.0
		active_thermal.spatial_wind.thermal_field.cells[0].duration_s = 120.0
		active_thermal.spatial_wind.thermal_field.cells[0].center_ne_m = [60.0, -40.0]
		active_thermal.spatial_wind.thermal_field.cells[0].drift_ne_mps = [0.0, 0.0]
		trajectories.append({id = "spatial-active-thermal", config = active_thermal})
		# The trim starts at east -40 m. At epoch 3 s place its datum on the rising flank.
		var band := _band_weather()
		band.spatial_wind.traveling_band.origin_normal_m = -45.0
		trajectories.append({id = "spatial-active-band", config = band})
	for scenario: Dictionary in trajectories:
		_check_weather_trajectory(scenario, ticks)


## Obtain real aux intervals after the session's pre_tick has advanced PCG/OU;
## no oracle-generated noise values replace the owner's RNG state.
func _weather_windows(session: Node) -> Array[PackedFloat64Array]:
	var windows: Array[PackedFloat64Array] = [session.sim.aux.duplicate()]
	if not session._weather.has_turbulence():
		return windows
	for index: int in 2:
		session.sim.step()
		if session.sim.tick != index + 1 or session.sim.paused or not session.sim.fault_reason.is_empty():
			_failures.append("weather-stage OU pre_tick failed: " + str(session.sim.fault_reason))
			return []
		windows.append(session.sim.aux.duplicate())
	return windows


func _check_weather_stage(scenario: Dictionary, count: int) -> void:
	var label := str(scenario.id)
	var session := _build_session(AIRCRAFT, "trim", false, scenario.config, true)
	if session == null:
		_failures.append("weather-stage %s session failed" % label)
		return
	var provider := WeatherAdapter.provider_identity(session)
	var config := WeatherAdapter.config_for(session)
	if not provider.get("ok", false) or config.is_empty() or not WeatherAdapter.provider_matches(session, provider):
		_failures.append("weather-stage %s provider refused: %s" % [label, str(provider.get("reason", ""))])
		session.free()
		return
	if label == "steady":
		# This session is disposable. Verify that a replaced callback or an
		# in-place cached wind edit cannot reuse the captured provider identity.
		var original: Callable = session.environment.turbulence
		session.environment.turbulence = func(_time: float) -> PackedFloat64Array: return PackedFloat64Array()
		var callback_refused: bool = WeatherAdapter.config_for(session).is_empty() \
			and not WeatherAdapter.provider_matches(session, provider)
		session.environment.turbulence = original
		var old_mean: PackedFloat64Array = session._weather.get("_mean_ned")
		var changed := old_mean.duplicate()
		changed[0] += 1.0
		session._weather.set("_mean_ned", changed)
		var mutation_refused: bool = WeatherAdapter.config_for(session).is_empty() \
			and not WeatherAdapter.provider_matches(session, provider)
		session._weather.set("_mean_ned", old_mean)
		var restored: bool = WeatherAdapter.provider_matches(session, provider)
		var intact := callback_refused and mutation_refused and restored
		_compare("weather_provider_guard", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if intact else 0.0]), label)
		if not intact:
			_failures.append("weather provider mutation/callback guard failed")
	var prepared: Dictionary = _native.prepare_stage(config)
	if not prepared.get("ok", false):
		_failures.append("weather-stage %s native prepare refused: %s" % [label, str(prepared.get("error", ""))])
		session.free()
		return
	_report.weather_stage.scenarios.append(label)
	var windows := _weather_windows(session)
	if windows.is_empty():
		session.free()
		return
	var context := {model = session.aircraft.model, gear = session.current_landing_gear(session.sim.aux),
		surfaces = session.ground_surfaces, lake = session._lake, rest = session.sim.state.duplicate(),
		aux = session.sim.aux.duplicate(), deflections = session._deflections(session.sim.aux).duplicate()}
	var weather: Dictionary = session.weather_configuration()
	var delay: float = weather.gust_delay_s
	var duration: float = weather.gust_duration_s
	var period: float = weather.gust_period_s
	var spatial: bool = session._weather.is_spatial()
	var spatial_config: Dictionary = weather.spatial_wind if spatial else {}
	var turb_index: int = session.turbulence_index() if session._weather.has_turbulence() else -1
	var finite_stages := 0
	var finite_spatial_flows := 0
	var gradient_stages := 0
	for index: int in count:
		var drawn := _stage_state(context, context.surfaces, context.lake)
		var state: PackedFloat64Array = drawn.s
		if spatial and not drawn.malformed:
			# Leave room for every aerodynamic/propeller point under arbitrary
			# unit rotations, so ordinary sampling actually exercises the law.
			var domain: Dictionary = spatial_config.domain
			state[RB.POS] = clampf(state[RB.POS], -float(domain.half_extent_north_m) + 5.0,
				float(domain.half_extent_north_m) - 5.0)
			state[RB.POS + 1] = clampf(state[RB.POS + 1], -float(domain.half_extent_east_m) + 5.0,
				float(domain.half_extent_east_m) - 5.0)
			state[RB.POS + 2] = -_rng.randf_range(5.0, float(domain.max_height_agl_m) - 5.0)
		var aux := _stage_aux(context, session, state)
		if turb_index >= 0:
			var actual: PackedFloat64Array = windows[index % windows.size()]
			for offset: int in 7:
				aux[turb_index + offset] = actual[turb_index + offset]
		var stage_time: float
		match index % 6:
			0: stage_time = 0.0
			1: stage_time = delay
			2: stage_time = delay + duration * 0.5
			3: stage_time = delay + duration
			4: stage_time = delay + period
			_: stage_time = _rng.randf_range(0.0, 120.0)
		if spatial and not drawn.malformed:
			var events: Array = spatial_config.gusts.events
			if not events.is_empty():
				var event: Dictionary = events[index % events.size()]
				var fraction: float = [0.0, 0.25, 0.5, 0.75, 1.0][index % 5]
				stage_time = maxf(0.0, float(event.start_s) + fraction * float(event.duration_s) \
					- float(spatial_config.identity.epoch_offset_s))
			if spatial_config.has("thermal_field") and index % 5 == 0:
				var thermal: Dictionary = spatial_config.thermal_field
				if not thermal.cells.is_empty():
					var cell: Dictionary = thermal.cells[0]
					var age: float = 0.5 * float(cell.duration_s)
					stage_time = maxf(0.0, float(cell.birth_s) + age - float(thermal.identity.epoch_offset_s))
					state[RB.POS] = float(cell.center_ne_m[0]) + float(cell.drift_ne_mps[0]) * age
					state[RB.POS + 1] = float(cell.center_ne_m[1]) + float(cell.drift_ne_mps[1]) * age
					state[RB.POS + 2] = -0.5 * float(cell.top_agl_m)
		if turb_index >= 0 and index % 3 == 0:
			stage_time = aux[turb_index + 6] + session.sim.dt() * [0.0, 0.5, 1.0][int(index / 3) % 3]
		if drawn.malformed and index % 9 == 0:
			stage_time = [NAN, -session.sim.dt(), INF, -INF][(index / 9) % 4]
		session.sim.aux = aux
		var ok: bool = _native.set_tick_context(aux, session.sim.inputs,
			Adapter.deflection_array(session._deflections(aux)), session.sim.time())
		if not ok:
			_failures.append("weather-stage %s native tick context refused" % label)
			break
		var values: PackedFloat64Array = session.sim.continuous.duplicate()
		for wheel: int in values.size():
			values[wheel] = _rng.randf_range(-25.0, 25.0)
		if drawn.malformed and index % 7 == 0 and not values.is_empty():
			values[index % values.size()] = _special()
		if index > 0 and index % 53 == 0:
			values.resize((values.size() + 1) % 5)
		var reference: Dictionary = session._wheel_evaluate(state, values, stage_time)
		var native: Dictionary = _native.stage(state, values, stage_time)
		_compare_stage(reference, native, [label, state, aux, values, stage_time])
		if _finite_stage(reference, values.size()):
			if spatial:
				var stage_air: Dictionary = session.air_data(state, stage_time)
				var deltas: Variant = stage_air.get("aero_station_delta_body")
				if stage_air.has("spatial_air_law") and deltas is PackedFloat64Array:
					finite_spatial_flows += 1
					var gradient := false
					for value: float in deltas:
						gradient = gradient or value != 0.0
					if gradient: gradient_stages += 1
					finite_stages += 1
			else:
				finite_stages += 1
		_tally("weather_stage", "states")
		_tally("weather_stage", "malformed" if drawn.malformed else "ordinary")
		if turb_index >= 0: _tally("weather_stage", "real_ou_window_states")
	if finite_stages == 0:
		_failures.append("weather-stage %s has no finite shaped stage" % label)
	else:
		_tally("weather_stage", "finite_shaped", finite_stages)
	if spatial:
		_tally("weather_stage", "finite_spatial_flows", finite_spatial_flows)
		_tally("weather_stage", "spatial_gradient_stages", gradient_stages)
		if gradient_stages == 0:
			_failures.append("weather-stage %s has no finite nonuniform spatial flow" % label)
	_report.weather_stage.scenario_coverage[label] = {states = count, finite_stages = finite_stages,
		finite_spatial_flows = finite_spatial_flows, spatial_gradient_stages = gradient_stages}
	if label == "custom-spatial-band":
		_check_band_station_witness(session, config, context.aux)
	if spatial:
		_check_spatial_domain_refusals(session, config, label, context.aux)
	# True weather capability flags must never be silently cleared: a missing
	# snapshot is refused, even if the unchanged model otherwise prepares.
	if config.not_calm or config.turbulence or config.vertical_atmosphere or config.spatial_weather:
		var missing := config.duplicate(true)
		missing.erase("weather")
		var refused: Dictionary = _native.prepare_stage(missing)
		var correct: bool = not refused.get("ok", true) and not str(refused.get("error", "")).is_empty()
		_report.weather_stage.refusals[label] = {refused = correct, error = str(refused.get("error", ""))}
		_compare("weather_stage_refusal", PackedFloat64Array([1.0]), PackedFloat64Array([1.0 if correct else 0.0]), label)
		if not correct:
			_failures.append("weather-stage %s accepted non-calm capabilities without a snapshot" % label)
	session.free()


static func _finite_stage(stage: Dictionary, derivative_size: int) -> bool:
	if not stage.get("loads") is PackedFloat64Array or not stage.get("derivative") is PackedFloat64Array \
			or not stage.get("rotor_momentum") is PackedFloat64Array or stage.loads.size() != 6 \
			or stage.derivative.size() != derivative_size or stage.rotor_momentum.size() != 3:
		return false
	for values: PackedFloat64Array in [stage.loads, stage.derivative, stage.rotor_momentum]:
		for value: float in values:
			if not is_finite(value):
				return false
	return true


## Compare an aircraft's active band station flow and complete joint stage.
## A paired baseline demonstrates that the band itself changed the gradient and
## loads; the pre-existing vertical profile/turbulence cannot supply the proof.
func _check_band_station_witness(session: Node, config: Dictionary, aux: PackedFloat64Array) -> void:
	var baseline: Dictionary = session.weather_configuration().duplicate(true)
	baseline.spatial_wind.format = "openrc-spatial-wind v1"
	baseline.spatial_wind.erase("traveling_band")
	var built: Dictionary = WeatherField.build(baseline)
	if not built.ok:
		_failures.append("band station baseline failed to build")
		return
	var base_environment := SimEnvironment.new()
	base_environment.weather = built.field
	var prop: Dictionary = session.aircraft.model.propulsion
	var geometry := {}
	for key: String in ["diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"]:
		if prop.has(key): geometry[key] = prop[key]
	var aero: Dictionary = _native.prepare_aero(session.aircraft.model)
	var propulsion: Dictionary = _native.prepare_propeller(geometry)
	var weather: Dictionary = _native.prepare_weather(config.weather)
	if not aero.get("ok", false) or not propulsion.get("ok", false) or not weather.get("ok", false):
		_failures.append("band station component preparation failed")
		return
	var body: PackedFloat64Array = session.sim.state.duplicate()
	body[RB.POS] = 0.0
	body[RB.POS + 1] = 1.0 # s = 0.25 at epoch 3; wings span the rising pulse.
	body[RB.POS + 2] = -30.0
	body[RB.ATT] = 1.0
	for axis: int in range(1, 4): body[RB.ATT + axis] = 0.0
	var density: float = session.air_density(body)
	var reference: Dictionary = WindFlow.stage_air(body, session.aircraft.model, session.environment, 0.0,
		density, Aero.SPATIAL_CONTINUATION_LAW)
	var without_band: Dictionary = WindFlow.stage_air(body, session.aircraft.model, base_environment, 0.0,
		density, Aero.SPATIAL_CONTINUATION_LAW)
	var native: Dictionary = _native.spatial_flow_component(body, 0.0, density, aux, -1, session.sim.dt())
	if not reference.get("ok", false) or not without_band.get("ok", false) or not native.get("ok", false):
		_failures.append("band station flow witness could not sample")
		return
	var ref_delta: PackedFloat64Array = reference.air.aero_station_delta_body
	var base_delta: PackedFloat64Array = without_band.air.aero_station_delta_body
	var gradient := false
	for index: int in ref_delta.size():
		gradient = gradient or absf(ref_delta[index] - base_delta[index]) > 1.0e-8
	var datum := _compare("weather_band_station_datum", reference.flow.reference_wind_ned,
		native.reference_wind_ned, body)
	var stations := _compare("weather_band_station_delta", ref_delta, native.station_delta_body, body)
	var powered := _compare("weather_band_station_prop", reference.air.propulsion_air_body,
		native.propulsion_air_body, body)
	var stage_prepared: Dictionary = _native.prepare_stage(config)
	session.sim.aux = aux.duplicate()
	var context_ok: bool = _native.set_tick_context(aux, session.sim.inputs,
		Adapter.deflection_array(session._deflections(aux)), session.sim.time())
	var values: PackedFloat64Array = session.sim.continuous.duplicate()
	var ref_stage: Dictionary = session._wheel_evaluate(body, values, 0.0)
	var native_stage: Dictionary = _native.stage(body, values, 0.0)
	var saved_weather: RefCounted = session.environment.weather
	session.environment.weather = built.field
	var base_stage: Dictionary = session._wheel_evaluate(body, values, 0.0)
	session.environment.weather = saved_weather
	var stage_finite: bool = _finite_stage(ref_stage, values.size()) and _finite_stage(native_stage, values.size()) \
		and _finite_stage(base_stage, values.size())
	var load_changed: bool = stage_finite and var_to_bytes(ref_stage.loads) != var_to_bytes(base_stage.loads)
	var stage_equal := _compare("weather_band_joint_stage", var_to_bytes(ref_stage), var_to_bytes(native_stage), body)
	var ok: bool = datum and stations and powered and stage_prepared.get("ok", false) and context_ok \
		and gradient and stage_finite and load_changed and stage_equal
	_report.weather_stage.band_station_witness = {gradient = gradient, changed_loads = load_changed,
		finite = stage_finite, matched = ok}
	if not ok:
		_failures.append("band station or joint-stage witness failed")


## Prove that both the native point-flow component and the complete stage fail
## closed when the datum, stage clock, or a station leaves the weather domain.
## The valid datum/control proves that missing component preparation cannot
## masquerade as a correct native refusal.
func _check_spatial_domain_refusals(session: Node, config: Dictionary, label: String,
		aux: PackedFloat64Array) -> void:
	for method: String in ["prepare_aero", "prepare_propeller", "prepare_weather", "spatial_flow_component"]:
		if not _native.has_method(method):
			_failures.append("spatial failure control missing native component " + method)
			return
	var prop: Dictionary = session.aircraft.model.propulsion
	var geometry := {}
	for key: String in ["diameter", "offset", "ct", "cp", "rotor_inertia", "cp_min", "axis", "normal_force", "pfactor_moment", "hover_h_force", "stopped_drag"]:
		if prop.has(key): geometry[key] = prop[key]
	var aero: Dictionary = _native.prepare_aero(session.aircraft.model)
	var propulsion: Dictionary = _native.prepare_propeller(geometry)
	var weather: Dictionary = _native.prepare_weather(config.weather)
	if not aero.get("ok", false) or not propulsion.get("ok", false) or not weather.get("ok", false):
		_failures.append("spatial component control prepare failed for %s: %s/%s/%s" % [label,
			str(aero.get("error", "")), str(propulsion.get("error", "")), str(weather.get("error", ""))])
		return
	var body: PackedFloat64Array = session.sim.state.duplicate()
	var density: float = session.air_density(body)
	var reference: Dictionary = WindFlow.stage_air(body, session.aircraft.model, session.environment, 0.0,
		density, Aero.SPATIAL_CONTINUATION_LAW, false)
	var control: Dictionary = _native.spatial_flow_component(body, 0.0, density, aux, -1, session.sim.dt())
	var control_ok: bool = reference.get("ok", false) and control.get("ok", false) \
		and control.get("station_delta_body") is PackedFloat64Array
	_compare("weather_spatial_component_control", PackedFloat64Array([1.0]),
		PackedFloat64Array([1.0 if control_ok else 0.0]), label)
	if not control_ok:
		_failures.append("spatial component valid control failed for " + label)
		return
	var domain: Dictionary = session.weather_configuration().spatial_wind.domain
	var invalid_datum := body.duplicate()
	invalid_datum[RB.POS] = float(domain.half_extent_north_m) + 5.0
	var invalid_station := body.duplicate()
	invalid_station[RB.POS] = 0.0
	invalid_station[RB.POS + 1] = 0.0
	invalid_station[RB.POS + 2] = -0.01
	invalid_station[RB.ATT] = sqrt(0.5)
	invalid_station[RB.ATT + 1] = sqrt(0.5)
	invalid_station[RB.ATT + 2] = 0.0
	invalid_station[RB.ATT + 3] = 0.0
	var cases: Array[Dictionary] = [
		{name = "datum", state = invalid_datum, time_s = 0.0},
		{name = "clock", state = body.duplicate(), time_s = float(domain.time_horizon_s) + 1.0},
		{name = "station", state = invalid_station, time_s = 0.0},
	]
	session.sim.aux = aux.duplicate()
	for item: Dictionary in cases:
		var state: PackedFloat64Array = item.state
		var time_s: float = item.time_s
		var rho: float = session.air_density(state)
		var ref_flow: Dictionary = WindFlow.stage_air(state, session.aircraft.model, session.environment,
			time_s, rho, Aero.SPATIAL_CONTINUATION_LAW, false)
		var native_flow: Dictionary = _native.spatial_flow_component(state, time_s, rho, aux, -1, session.sim.dt())
		var refused: bool = not ref_flow.get("ok", true) and not native_flow.get("ok", true) \
			and not str(native_flow.get("error", "")).is_empty() \
			and not native_flow.has("station_delta_body") and not native_flow.has("propulsion_air_body")
		if item.name == "station":
			# The datum must be valid: refusal comes from a physical station.
			var datum: PackedFloat64Array = session.environment.wind_world(state.slice(RB.POS, RB.POS + 3), time_s)
			for value: float in datum:
				refused = refused and is_finite(value)
		_compare("weather_spatial_component_refusal", PackedFloat64Array([1.0]),
			PackedFloat64Array([1.0 if refused else 0.0]), [label, item.name])
		if not refused:
			_failures.append("spatial component did not fail closed for %s/%s" % [label, item.name])
		var context_ok: bool = _native.set_tick_context(aux, session.sim.inputs,
			Adapter.deflection_array(session._deflections(aux)), session.sim.time())
		var values: PackedFloat64Array = session.sim.continuous.duplicate()
		var ref_stage: Dictionary = session._wheel_evaluate(state, values, time_s)
		var native_stage: Dictionary = _native.stage(state, values, time_s)
		_compare_stage(ref_stage, native_stage, [label, "invalid-domain", item.name, state, time_s])
		if not context_ok or _finite_stage(ref_stage, values.size()) or _finite_stage(native_stage, values.size()):
			_failures.append("spatial joint stage accepted an invalid weather point for %s/%s" % [label, item.name])
		_tally("weather_stage", "spatial_domain_refusals")


static func _weather_tape(session: Node) -> PackedByteArray:
	var sim: Node = session.sim
	return var_to_bytes([sim.tick, sim.state, sim.previous, sim.aux, sim.continuous, sim.inputs, sim.last_loads, sim.modes])


## Compare the real kernel, pre_tick and state publication for one short paired
## tape. The research wrapper hands native the exact aux installed each tick.
func _check_weather_trajectory(scenario: Dictionary, ticks: int) -> void:
	var label := str(scenario.id)
	var reference := _build_session(AIRCRAFT, "trim", false, scenario.config, true)
	var native := _build_session(AIRCRAFT, "trim", false, scenario.config, true)
	if reference == null or native == null:
		_failures.append("weather trajectory %s could not start" % label)
		if reference != null: reference.free()
		if native != null: native.free()
		return
	var config := WeatherAdapter.config_for(native)
	var prepared: Dictionary = _native.prepare_stage(config) if not config.is_empty() else {ok = false, error = "provider identity refused"}
	if not prepared.get("ok", false):
		_failures.append("weather trajectory %s native prepare failed: %s" % [label, str(prepared.get("error", ""))])
		reference.free()
		native.free()
		return
	var inner: Callable = native.sim.model.pre_tick
	var wrapped := func(aux: PackedFloat64Array, inputs: PackedFloat64Array, dt: float) -> Variant:
		var next: Variant = inner.call(aux, inputs, dt)
		if next is PackedFloat64Array and next.size() == aux.size():
			_native.set_tick_context(next, inputs, Adapter.deflection_array(native._deflections(next)), native.sim.time())
		return next
	native.sim.model.pre_tick = wrapped
	native.sim.model.stage = Callable(_native, "stage")
	_native.set_tick_context(native.sim.aux, native.sim.inputs, Adapter.deflection_array(native._deflections(native.sim.aux)), native.sim.time())
	_native.reset_stage_stats(false)
	var previous: Dictionary = _native.stage_stats()
	var no_band: RefCounted = null
	var peak_band_mps := 0.0
	if label == "spatial-active-band":
		var control: Dictionary = scenario.config.duplicate(true)
		control.spatial_wind.traveling_band.amplitude_mps = 0.0
		var built := WeatherField.build(control)
		if built.ok:
			no_band = built.field
	var complete := true
	var ran := 0
	var first_divergence := -1
	var equal := _compare("weather_trajectory_tick", _weather_tape(reference), _weather_tape(native), [label, 0])
	if not equal: first_divergence = 0
	for index: int in ticks:
		var inputs: PackedFloat64Array = reference.sim.inputs.duplicate()
		if inputs.size() >= 4:
			inputs[0] = 0.04 if index % 40 < 20 else -0.04
			inputs[1] = 0.02 if index % 60 < 30 else -0.02
			inputs[3] = 0.55
		reference.sim.inputs = inputs.duplicate()
		native.sim.inputs = inputs.duplicate()
		reference.sim.step()
		native.sim.step()
		var stats: Dictionary = _native.stage_stats()
		var healthy: bool = reference.sim.tick == index + 1 and native.sim.tick == index + 1 \
			and not reference.sim.paused and not native.sim.paused and reference.sim.fault_reason.is_empty() \
			and native.sim.fault_reason.is_empty() and reference.crash.is_empty() and native.crash.is_empty()
		var covered: bool = native.sim.model.stage == Callable(_native, "stage") and native.sim.model.pre_tick == wrapped \
			and int(stats.get("stage_calls", 0)) - int(previous.get("stage_calls", 0)) >= 4 \
			and int(stats.get("context_calls", 0)) - int(previous.get("context_calls", 0)) >= 1
		if not healthy or not covered:
			_failures.append("weather trajectory %s tick %d failed or lacked native coverage" % [label, index + 1])
			complete = false
			break
		if no_band != null:
			var pos: PackedFloat64Array = reference.sim.state.slice(0, 3)
			var now: float = reference.sim.time()
			var background: PackedFloat64Array = no_band.sample_world(pos, now)
			var actual: PackedFloat64Array = reference.wind_at(now)
			peak_band_mps = maxf(peak_band_mps, absf(actual[0] - background[0]))
		previous = stats
		ran += 1
		equal = _compare("weather_trajectory_tick", _weather_tape(reference), _weather_tape(native), [label, index + 1])
		if not equal and first_divergence < 0: first_divergence = index + 1
	if label == "spatial-active-band" and not (peak_band_mps > 0.5 and peak_band_mps <= 2.0 + 1.0e-12):
		_failures.append("paired trajectory missed the prescribed traveling gust")
		complete = false
	_report.weather_stage.trajectories[label] = {requested_ticks = ticks, ticks_run = ran, complete = complete and ran == ticks,
		first_divergence = first_divergence, native_stage_calls = int(previous.get("stage_calls", 0)),
		native_context_calls = int(previous.get("context_calls", 0))}
	if label == "spatial-active-band":
		_report.weather_stage.trajectories[label].peak_band_mps = peak_band_mps
	if first_divergence >= 0:
		_failures.append("weather trajectory %s diverged at tick %d" % [label, first_divergence])
	reference.free()
	native.free()

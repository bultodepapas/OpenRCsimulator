extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Weather := preload("res://physics/wind_config.gd")
const Spec := preload("res://spec.gd")
const ShaderClock := preload("res://render/shader_clock.gd")
const LakeReflection := preload("res://render/lake/lake_reflection.gd")
const WaterMaterial := preload("res://render/lake/water_material.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	ShaderClock.register()
	var classic := SkyConfig.defaults()
	_check("classic appearance configures", Atmosphere.configure_appearance(classic))
	var classic_sky := Atmosphere.sky_material()
	_check("classic keeps calibrated sky branch", not bool(classic_sky.get_shader_parameter("layered_appearance")))
	_check("classic keeps the calibrated default cloud seed", int(classic_sky.get_shader_parameter("cloud_seed")) == 1253)
	var seeded_classic := classic.duplicate(true)
	seeded_classic.seed = 99
	_check("classic accepts a non-default seed", Atmosphere.configure_appearance(seeded_classic))
	var seeded_sky := Atmosphere.sky_material()
	var seeded_ground := Atmosphere.ground_material(null)
	_check("classic seed reaches sky and ground materials",
		int(seeded_sky.get_shader_parameter("cloud_seed")) == 99 and int(seeded_ground.get_shader_parameter("cloud_seed")) == 99)
	_check("classic seed remains in the detached cloud snapshot", int(Atmosphere.cloud_state_snapshot().seed) == 99)
	_check("classic default config restores the calibrated seed", Atmosphere.configure_appearance(classic)
		and int(Atmosphere.sky_material().get_shader_parameter("cloud_seed")) == 1253)
	var still_classic := classic.duplicate(true)
	still_classic.motion = "still"
	_check("classic still mode configures", Atmosphere.configure_appearance(still_classic))
	var still_env := Atmosphere.environment()
	Atmosphere.update_clouds(still_env, 60.0)
	_check("classic still mode holds the cloud pattern", Atmosphere.cloud_state_snapshot().offset == Vector2.ZERO)
	var follow_classic := classic.duplicate(true)
	follow_classic.motion = "follow_wind"
	var classic_wind := [10.0, -4.0, 0.0]
	_check("classic follow-wind mode configures", Atmosphere.configure_appearance(follow_classic, classic_wind))
	var follow_env := Atmosphere.environment()
	var classic_step := float(Spec.ATMOSPHERE.cloud_update_s)
	Atmosphere.update_clouds(follow_env, classic_step)
	var expected_classic_offset := Vector2(0.016, 0.04) * classic_step
	_check("classic follow-wind advances by mean wind at physical cell scale",
		(Atmosphere.cloud_state_snapshot().offset as Vector2).is_equal_approx(expected_classic_offset))
	_check("classic default motion restores after transport checks", Atmosphere.configure_appearance(classic))

	var clear := SkyConfig.for_preset("clear")
	_check("clear appearance configures", Atmosphere.configure_appearance(clear))
	var clear_sky := Atmosphere.sky_material()
	_check("clear uses layered profile branch", bool(clear_sky.get_shader_parameter("layered_appearance")))
	_check("clear has no cloud layers", int(clear_sky.get_shader_parameter("appearance_layer_count")) == 0)
	var clear_ground := Atmosphere.ground_material(null)
	_check("clear disables custom ground cloud shadow", float(clear_ground.get_shader_parameter("cloud_shadow_strength")) == 0.0)

	var fair := SkyConfig.for_preset("fair_cumulus")
	var mean_wind := SkyConfig.mean_wind_ned(Weather.preset("spatial-light-breeze-v1"))
	_check("fair cumulus appearance configures", Atmosphere.configure_appearance(fair, mean_wind, 0.0))
	var fair_sky := Atmosphere.sky_material()
	var parameters: PackedVector4Array = fair_sky.get_shader_parameter("appearance_layer_parameters")
	var motion: PackedVector4Array = fair_sky.get_shader_parameter("appearance_layer_motion")
	_check("fair cumulus has one physical deck", int(fair_sky.get_shader_parameter("appearance_layer_count")) == 1 and parameters[0].x > 0.0 and parameters[0].y > 0.0)
	_check("fair cumulus layer starts at the reset phase", motion[0].x == 0.0 and motion[0].y == 0.0)
	var storm := SkyConfig.for_preset("electrical_storm")
	_check("electrical storm appearance configures", Atmosphere.configure_appearance(storm))
	var storm_sky := Atmosphere.sky_material()
	var storm_parameters: PackedVector4Array = storm_sky.get_shader_parameter("appearance_layer_parameters")
	_check("storm decks render far-to-near by altitude", int(storm_sky.get_shader_parameter("appearance_layer_count")) == 3
		and storm_parameters[0].x < storm_parameters[1].x and storm_parameters[1].x < storm_parameters[2].x)
	_check("layered cloud profile occludes the solar disc", bool(storm_sky.get_shader_parameter("disc_cloud_occlusion")))
	_check("classic branch keeps its calibrated solar disc", not bool(classic_sky.get_shader_parameter("disc_cloud_occlusion")))
	_check("fair cumulus appearance can be restored for transport checks", Atmosphere.configure_appearance(fair, mean_wind, 0.0))
	var snapshot := Atmosphere.cloud_state_snapshot()
	_check("storm snapshot carries the same typed deck", snapshot.cloud_layers.size() == 1 and snapshot.cloud_layers[0].type == "fair_cumulus")
	_check("storm snapshot includes physical projection and relief", snapshot.cloud_layers[0].scale_m > 0.0 and snapshot.cloud_layers[0].cluster_strength > 0.0)
	var config_copy := Atmosphere.appearance_config()
	config_copy.preset = "clear"
	_check("appearance config is detached", Atmosphere.appearance_config().preset == "fair_cumulus")

	var checkpoint := Atmosphere.cloud_transport_checkpoint()
	_check("transport checkpoint matches selected profile and wind", Atmosphere.validate_cloud_transport_for(fair, checkpoint, mean_wind))
	var wrong_identity: Dictionary = checkpoint.duplicate(true)
	wrong_identity.layers[0].seed += 1
	_check("transport checkpoint rejects a layer from another appearance", not Atmosphere.validate_cloud_transport_for(fair, wrong_identity, mean_wind))
	var env := Atmosphere.environment()
	var first_offset: Vector2 = Atmosphere.cloud_state_snapshot().cloud_layers[0].offset
	Atmosphere.update_clouds(env, 2.0)
	var second_offset: Vector2 = Atmosphere.cloud_state_snapshot().cloud_layers[0].offset
	_check("wind-driven sky and shared cloud snapshot advance together", first_offset != second_offset)
	var moved: PackedVector4Array = env.sky.sky_material.get_shader_parameter("appearance_layer_motion")
	_check("spatial breeze advances the same deck in sky and ground shade",
		second_offset.x > first_offset.x and Vector2(moved[0].x, moved[0].y) == second_offset
		and Atmosphere.last_cloud_offset == second_offset)
	await _test_lake_reflection_invalidation(env, fair, mean_wind)
	_test_sunbreak()
	print("sky render contract: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_sunbreak() -> void:
	var fair := SkyConfig.for_preset("fair_cumulus")
	fair.motion = "aloft"
	fair.wind_aloft_speed_mps = 20.0
	fair.wind_aloft_from_deg = 90.0
	_check("explicit aloft", Atmosphere.configure_appearance(fair))
	var env := Atmosphere.environment()
	var sky := env.sky.sky_material as ShaderMaterial
	var lighting: Dictionary = Spec.ATMOSPHERE.duplicate()
	lighting.sun_elevation_deg = 30.0
	lighting.sun_azimuth_deg = 90.0
	var sun := Atmosphere.sun_direction(lighting)
	var shift := Vector3(sun.x, 0, sun.z) * (10.0 / sun.y)
	_check("ten metres at thirty degrees", absf(shift.length() - 17.32051) < 0.001)
	var mirror := Atmosphere.SkyMirror
	Atmosphere.update_clouds(env, 4.0)
	var at_four := Atmosphere.last_cloud_offset
	_check("substep keeps radiance inputs", not Atmosphere.update_clouds(env, 4.5))
	var midway := Atmosphere.cloud_phase
	_check("half step in cells", absf(midway.x - 10.0 / 275.0) < 0.00001)
	var checkpoint := Atmosphere.cloud_transport_checkpoint()
	var error := 0.0
	var displaced := 0.0
	var darkest := 1.0
	var point := Vector3.ZERO
	for i in range(-75, 76):
		var wing := Vector3(i * 8.0, 10.0, 11.0)
		var intercept := wing - Vector3.UP * 10.0 - shift
		var transmission := Atmosphere.cloud_sunlight(wing, lighting)
		if transmission < darkest:
			point = wing
			darkest = transmission
		error = maxf(error, absf(transmission - Atmosphere.cloud_sunlight(intercept, lighting)))
		# Negative control. Project vertically instead of along the sun.
		displaced = maxf(displaced, absf(transmission - Atmosphere.cloud_sunlight(wing - Vector3.UP * 10.0, lighting)))
	_check("wing and sun-ray intercept agree", error < 0.0001 and darkest < 0.95)
	_check("a vertical projection fails", displaced > 0.01)
	var optical := mirror.optical_density(sky, sun, point, midway)
	_check("translated eye sees the same deck", absf(darkest - (1.0 - Atmosphere.cloud_block(0.2) * optical)) < 0.0001)
	_check("above deck", Atmosphere.cloud_sunlight(Vector3(0, 1651, 0), lighting) == 1.0)
	Atmosphere.update_clouds(env, 4.5)
	_check("paused", Atmosphere.cloud_phase == midway)
	Atmosphere.update_clouds(env, 5.0)
	_check("continuous across radiance step", Atmosphere.last_cloud_offset.is_equal_approx(
		at_four + 2.0 * Vector2(midway.x, midway.y)))
	Atmosphere.update_clouds(env, 55.75)
	_check("restore selected deck", Atmosphere.restore_cloud_transport(checkpoint))
	Atmosphere.update_clouds(env, 4.5)
	_check("seek and restore keep edge", Atmosphere.cloud_phase == midway and Atmosphere.cloud_sunlight(point, lighting) == darkest)
	for shader: Shader in [Atmosphere.COUNTRYSIDE_SHADER, Atmosphere.RIDGE_SHADER]:
		var material := ShaderMaterial.new()
		material.shader = shader
		Atmosphere.update_ground_material(material)
		_check("shared valley layer", material.get_shader_parameter("appearance_cloud_shadow") == true
			and is_equal_approx(material.get_shader_parameter("cloud_deck_m"), 1650.0))
		Atmosphere.ShadowSettings.apply({shadow_cloud = "off"})
		_check("off releases valley shade", material.get_shader_parameter("cloud_shadow_strength") == 0.0
			and Atmosphere.cloud_sunlight(point, lighting) == 1.0)
		Atmosphere.ShadowSettings.apply({shadow_cloud = "on"})
		_check("weather strength restored", is_equal_approx(material.get_shader_parameter("cloud_shadow_strength"), Atmosphere.cloud_block(0.2)))
	var stopped := fair.duplicate(true)
	stopped.motion = "still"
	_check("live Still edit", Atmosphere.configure_appearance(stopped, [0, 0, 0], 4.5))
	Atmosphere.update_clouds(env, 6.5)
	var held := at_four + Vector2(midway.x, midway.y)
	_check("Still retains fractional travel", Atmosphere.last_cloud_offset.is_equal_approx(held))
	fair.wind_aloft_from_deg = 270.0
	_check("live reversal", Atmosphere.configure_appearance(fair, [0, 0, 0], 6.5))
	Atmosphere.update_clouds(env, 6.5)
	var reversed_phase := Atmosphere.cloud_phase
	_check("reverse without a step", (Atmosphere.last_cloud_offset + Vector2(reversed_phase.x, reversed_phase.y)).is_equal_approx(held))
	_check("reverse aloft", Atmosphere.configure_appearance(fair) and is_equal_approx(Atmosphere._display_phase(4.5).x, -midway.x))
	var storm := SkyConfig.for_preset("electrical_storm")
	storm.motion = "aloft"
	storm.wind_aloft_speed_mps = 10.0
	_check("stock storm configures", Atmosphere.configure_appearance(storm))
	var storm_env := Atmosphere.environment()
	Atmosphere.update_clouds(storm_env, 2.5)
	var decks: PackedVector4Array = storm_env.sky.sky_material.get_shader_parameter("appearance_layer_parameters")
	var slot := int(Atmosphere.cloud_phase.z)
	_check("storm residual follows the sorted stratus deck", slot >= 0 and slot < decks.size()
		and decks[slot].x == Atmosphere.cloud_state_snapshot().deck_height_m and absf(Atmosphere.cloud_phase.y) > 0.0)
	var storm_ground := Atmosphere.ground_material(null)
	_check("stratus ceiling reaches ground", storm_ground.get_shader_parameter("appearance_shadow_stratus") == true
		and mirror.stratus_body(0.0, 0.5, 0.96) > 0.89)
	_check("overcast configures", Atmosphere.configure_appearance(SkyConfig.for_preset("overcast")))
	var overcast := Atmosphere.environment()
	Atmosphere.update_clouds(overcast, 4.5)
	# Isolate the lowest deck on a detached copy. Upper layers remain visible only.
	var ceiling := overcast.sky.sky_material.duplicate() as ShaderMaterial
	ceiling.set_shader_parameter("appearance_layer_count", 1)
	var deck_density := mirror.optical_density(ceiling, sun, point, Atmosphere.cloud_phase)
	var strength := Atmosphere.cloud_block(float(Atmosphere.cloud_state_snapshot().cloud_shadow))
	_check("single stratus deck matches projected shade",
		absf(Atmosphere.cloud_sunlight(point, lighting) - (1.0 - strength * deck_density)) < 0.0001)
	fair.motion = "still"
	_check("still after reset", Atmosphere.configure_appearance(fair) and Atmosphere._display_phase(8.75).is_zero_approx())


func _check(label: String, condition: bool) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL ", label)


func _test_lake_reflection_invalidation(env: Environment, selected_config: Dictionary, mean_wind: Array) -> void:
	var fixtures := Node3D.new()
	fixtures.name = "ReflectionFixtures"
	root.add_child(fixtures)
	var field_a := _make_reflection_field(fixtures, "FieldA")
	var field_b := _make_reflection_field(fixtures, "FieldB")
	var probe_a: ReflectionProbe = field_a.probe
	var probe_b: ReflectionProbe = field_b.probe
	var generic_probe: ReflectionProbe = field_a.generic_probe
	var water_material_a: ShaderMaterial = field_a.water_material
	var water_signature_a := _reflection_lighting_signature(water_material_a)
	await _wait_process_frames(2)
	_check("lake probes capture their initial lighting once",
		int(probe_a.get_meta("refreshes", 0)) == 1 and int(probe_b.get_meta("refreshes", 0)) == 1)
	_check("generic reflection probes do not need the lake script", not generic_probe.has_method("request_refresh"))

	# The production preset route also runs on roots with no lighting_materials metadata.
	_check("reflection fixture does not require lighting material metadata", not field_a.node.has_meta("lighting_materials"))
	Atmosphere.update_cloud_appearance(field_a.node)
	await _wait_process_frames(2)
	_check("explicit sky edit refreshes a lake with unchanged lighting signature",
		int(probe_a.get_meta("refreshes", 0)) == 2
		and _reflection_lighting_signature(water_material_a) == water_signature_a)
	_check("explicit sky edit is isolated to its field", int(probe_b.get_meta("refreshes", 0)) == 1)
	_check("generic ReflectionProbe remains safe during sky refresh",
		not generic_probe.has_meta("refreshes") and not generic_probe.has_method("request_refresh"))

	# Several paused UI requests before the next process frame collapse into one capture.
	for _request in 3:
		Atmosphere.update_cloud_appearance(field_a.node)
	await _wait_process_frames(2)
	_check("coalesced sky refresh requests capture once", int(probe_a.get_meta("refreshes", 0)) == 3)

	# Cloud motion changes sky uniforms continuously but does not invalidate this static cubemap.
	var cloud_changed := Atmosphere.update_clouds(env, 3.0)
	await _wait_process_frames(2)
	_check("continuous cloud update changes the sky", cloud_changed)
	_check("continuous cloud updates do not refresh the lake probe", int(probe_a.get_meta("refreshes", 0)) == 3)
	_check("unchanged lake probe remains isolated", int(probe_b.get_meta("refreshes", 0)) == 1)

	# A preset change and its restoration each request one refresh even though the lake's light signature is fixed.
	var clear_config := SkyConfig.for_preset("clear")
	_check("alternate sky preset configures", Atmosphere.configure_appearance(clear_config))
	Atmosphere.update_cloud_appearance(field_a.node)
	await _wait_process_frames(2)
	_check("preset change refreshes the lake probe", int(probe_a.get_meta("refreshes", 0)) == 4)
	_check("alternate preset does not refresh another field", int(probe_b.get_meta("refreshes", 0)) == 1)
	_check("selected sky preset restores", Atmosphere.configure_appearance(selected_config, mean_wind))
	Atmosphere.update_cloud_appearance(field_a.node)
	await _wait_process_frames(2)
	_check("restoring sky config refreshes its lake probe", int(probe_a.get_meta("refreshes", 0)) == 5)
	_check("restoring sky config leaves another field untouched", int(probe_b.get_meta("refreshes", 0)) == 1)
	fixtures.free()
	await process_frame


func _make_reflection_field(parent: Node, field_name: String) -> Dictionary:
	var field := Node3D.new()
	field.name = field_name
	parent.add_child(field)
	var terrain := MeshInstance3D.new()
	terrain.name = "Terrain"
	terrain.mesh = BoxMesh.new()
	field.add_child(terrain)
	var lake := Node3D.new()
	lake.name = "Lake"
	field.add_child(lake)
	var water := MeshInstance3D.new()
	water.name = "Water"
	water.mesh = PlaneMesh.new()
	var material := WaterMaterial.create({})
	water.material_override = material
	lake.add_child(water)
	var probe := LakeReflection.new()
	probe.name = "Reflection"
	probe.update_mode = ReflectionProbe.UPDATE_ONCE
	probe.water_material = material
	lake.add_child(probe)
	var generic_probe := ReflectionProbe.new()
	generic_probe.name = "GenericProbe"
	field.add_child(generic_probe)
	return {node = field, probe = probe, generic_probe = generic_probe, water_material = material}


func _reflection_lighting_signature(material: ShaderMaterial) -> PackedByteArray:
	return var_to_bytes([material.get_shader_parameter("sun_dir"), material.get_shader_parameter("sun_lin"),
		material.get_shader_parameter("haze_lin"), material.get_shader_parameter("lobe_lin")])


func _wait_process_frames(count: int) -> void:
	for _frame in count:
		await process_frame

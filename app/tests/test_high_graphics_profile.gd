extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const HighGraphics := preload("res://render/high_graphics_profile.gd")
const Spec := preload("res://spec.gd")
const WaterMaterial := preload("res://render/lake/water_material.gd")

const PROFILE_ENV := "OPENRC_GRAPHICS_PROFILE"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	var had_profile_env := OS.has_environment(PROFILE_ENV)
	var saved_profile_env := OS.get_environment(PROFILE_ENV)
	var had_contact_env := OS.has_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	var saved_contact_env := OS.get_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	OS.unset_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	var saved_configured: bool = HighGraphics._configured
	var saved_reported: bool = HighGraphics._reported
	var saved_contact_shadow: bool = ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING, false)
	var saved_contact_thickness: float = ProjectSettings.get_setting(HighGraphics.CONTACT_THICKNESS_SETTING, 0.01)
	var saved_contact_length: int = ProjectSettings.get_setting(HighGraphics.CONTACT_LENGTH_SETTING, 1)
	ProjectSettings.set_setting(HighGraphics.CONTACT_SHADOW_SETTING, false)
	var saved_atmosphere_state: Dictionary = Atmosphere.state.duplicate(true)
	var saved_engine_shadows: bool = Atmosphere.engine_shadows
	var saved_spec: Dictionary = Spec.ATMOSPHERE.duplicate(true)
	var native_forward_plus := RenderingServer.get_current_rendering_method() == "forward_plus" \
		and DisplayServer.get_name() != "headless"

	HighGraphics._configured = false
	HighGraphics._reported = false
	Atmosphere.state = {}
	OS.unset_environment(PROFILE_ENV)
	_test_research_profile()
	_check("default profile follows actual renderer", HighGraphics.active() == native_forward_plus and HighGraphics.requested().is_empty())
	OS.set_environment(PROFILE_ENV, "standard")
	_test_standard_integration()
	_check("Standard never enables contact shadows", not ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING))
	OS.set_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY, "on")
	_check("Standard rejects the contact experiment request", not HighGraphics.contact_shadows_requested())
	OS.unset_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	_test_water_defaults(false)

	OS.set_environment(PROFILE_ENV, "  ultra  ")
	_check("invalid request is normalized but inactive", HighGraphics.requested() == "ultra" and not HighGraphics.active())
	_test_direct_fallback("invalid request")

	OS.set_environment(PROFILE_ENV, "high")
	_check("high requires the actual native Forward+ display gate", HighGraphics.active() == native_forward_plus,
		"renderer=%s display=%s" % [RenderingServer.get_current_rendering_method(), DisplayServer.get_name()])
	if native_forward_plus:
		_test_high_native_values()
	else:
		_test_direct_fallback("high request with unavailable native Forward+")
		print("SKIP high native values: renderer=%s display=%s" % [RenderingServer.get_current_rendering_method(), DisplayServer.get_name()])

	_test_protected_environment_and_physics()
	_test_atmosphere_reapplication(native_forward_plus)
	_test_flow_policy(native_forward_plus)
	_test_water_defaults(native_forward_plus)
	_test_daylight(native_forward_plus)

	if had_profile_env:
		OS.set_environment(PROFILE_ENV, saved_profile_env)
	else:
		OS.unset_environment(PROFILE_ENV)
	HighGraphics._configured = saved_configured
	HighGraphics._reported = saved_reported
	ProjectSettings.set_setting(HighGraphics.CONTACT_SHADOW_SETTING, saved_contact_shadow)
	ProjectSettings.set_setting(HighGraphics.CONTACT_THICKNESS_SETTING, saved_contact_thickness)
	ProjectSettings.set_setting(HighGraphics.CONTACT_LENGTH_SETTING, saved_contact_length)
	if had_contact_env:
		OS.set_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY, saved_contact_env)
	else:
		OS.unset_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	Atmosphere.state = saved_atmosphere_state
	Atmosphere.engine_shadows = saved_engine_shadows
	_check("atmosphere specification remains unchanged", Spec.ATMOSPHERE == saved_spec)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _test_daylight(native_forward_plus: bool) -> void:
	var saved := HighGraphics.daylight
	var saved_trial := Atmosphere.sky_experiment
	var overrides := {}
	for key: String in ["OPENRC_DAYLIGHT", "OPENRC_RT_SKY"]:
		if OS.has_environment(key):
			overrides[key] = OS.get_environment(key)
			OS.unset_environment(key)
	Atmosphere.sky_experiment = ""
	var previous_state := Atmosphere.state
	Atmosphere.state = {}
	OS.set_environment("OPENRC_DAYLIGHT", "on")
	_check("launch override supersedes saved mode", HighGraphics.resolve_daylight("off") == ("on" if native_forward_plus else "off"))
	OS.set_environment("OPENRC_RT_SKY", "column")
	_check("sky research takes priority", HighGraphics.resolve_daylight("on") == "off")
	OS.unset_environment("OPENRC_RT_SKY")
	OS.unset_environment("OPENRC_DAYLIGHT")
	HighGraphics.daylight = HighGraphics.resolve_daylight("bounce")
	_check("only High Forward+ admits photographic daylight",
		HighGraphics.daylight == ("bounce" if native_forward_plus else "off"))
	var env := Atmosphere.environment()
	var sky := env.sky
	var mat := sky.sky_material as ShaderMaterial
	var table: Variant = mat.get_shader_parameter("column_view")
	_check("only the bounce option enables SSIL", env.ssil_enabled == native_forward_plus)
	_check("only eligible daylight binds a sky table", (table is ImageTexture) == native_forward_plus)
	_check("exposure remains with the world", _near(env.tonemap_exposure, Spec.ATMOSPHERE.exposure))
	Atmosphere.update_environment(env)
	_check("unchanged daylight reuses its table", mat.get_shader_parameter("column_view") == table)
	var twilight := Spec.ATMOSPHERE.duplicate(true)
	twilight.sun_elevation_deg = 1.0
	Atmosphere.update_environment(env, twilight)
	_check("twilight restores stock lighting", not env.ssil_enabled and not env.has_meta(&"rt_column_ambient")
		and _near(env.tonemap_white, twilight.white) and Atmosphere.light_color(twilight) == twilight.sun_color)
	HighGraphics.daylight = HighGraphics.resolve_daylight("on")
	Atmosphere.update_environment(env)
	_check("the lower daylight tier leaves SSIL off", not env.ssil_enabled
		and env.has_meta(&"rt_column_ambient") == (native_forward_plus and not Atmosphere.natural_light()))
	if Atmosphere.natural_light(): # LGT-26: one balance of sun and fill, whatever sky is drawn
		var energy := Atmosphere.light_energy()
		var fill := Atmosphere.natural_fill()
		HighGraphics.daylight = "off"
		_check("photographic daylight adds no sun of its own", _near(Atmosphere.light_energy(), energy))
		_check("photographic daylight keeps the natural fill", (Atmosphere.natural_fill() - fill).length() < 0.15 * fill.length(),
			"%s, without %s" % [fill, Atmosphere.natural_fill()])
		_check("the field below stays whole at every sun height", mat.get_shader_parameter("field_weight") == null)
		HighGraphics.daylight = HighGraphics.resolve_daylight("on")
	HighGraphics.daylight = "off"
	Atmosphere.update_environment(env)
	# Natural light draws the same sky at low sun without the setting, so its table stays bound with weight 0 by day.
	_check("leaving daylight releases the override on the same sky", env.sky == sky and not env.has_meta(&"rt_column_ambient")
		and _near(env.tonemap_white, Spec.ATMOSPHERE.white) and (_near(mat.get_shader_parameter("column_scale"), 0.0)
			if Atmosphere.natural_light() else not env.has_meta(&"rt_sky_trial") and mat.get_shader_parameter("column_view") == null))
	_low_sun_sky(env, mat)
	HighGraphics.daylight = saved
	Atmosphere.sky_experiment = saved_trial
	for key: String in overrides:
		OS.set_environment(key, overrides[key])
	Atmosphere.state = previous_state


## LGT-26: the scattered sky of Photographic daylight belongs to the standard look at low sun, on every renderer.
func _low_sun_sky(env: Environment, mat: ShaderMaterial) -> void:
	for row: Array in [[45.0, 0.0], [24.0, 0.0], [17.0, 0.5], [8.0, 1.0], [6.0, 1.0], [4.0, 0.5], [2.0, 0.0], [-3.0, 0.0]]:
		var low := Spec.ATMOSPHERE.duplicate(true)
		low.sun_elevation_deg = row[0]
		Atmosphere.update_environment(env, low)
		var weight: Variant = mat.get_shader_parameter("column_weight")
		var scale: Variant = mat.get_shader_parameter("column_scale")
		var natural: bool = Atmosphere.natural_light()
		_check("scattered sky with the sun at %.0f degrees" % row[0], (weight == null and scale == null) if not natural
			else _near(weight, row[1]) and (float(scale) > 0.0) == (row[1] > 0.0), "%s %s" % [weight, scale])
		_check("its field level stays with the standard look at %.0f degrees" % row[0], _near(env.tonemap_white, low.white))
	Atmosphere.update_environment(env)


func _test_research_profile() -> void:
	_check("explicit Standard does not enable High effects on Forward+",
		not HighGraphics._active_for("standard", "forward_plus", "macOS"))
	_check("bare and High Forward+ retain existing behavior",
		HighGraphics._active_for("", "forward_plus", "macOS")
		and HighGraphics._active_for("high", "forward_plus", "macOS"))
	_check("Mobile, Compatibility and headless never activate High",
		not HighGraphics._active_for("high", "mobile", "macOS")
		and not HighGraphics._active_for("high", "gl_compatibility", "macOS")
		and not HighGraphics._active_for("high", "forward_plus", "headless"))
	var research_key := HighGraphics.RESEARCH_ENVIRONMENT_KEY
	var had_research := OS.has_environment(research_key)
	var previous_research := OS.get_environment(research_key)
	var had_profile := OS.has_environment(PROFILE_ENV)
	var previous_profile := OS.get_environment(PROFILE_ENV)
	var identity := {"requested_method": "forward_plus", "requested_driver": "metal",
		"requested_effects": "common", "requested_reconstruction": "metalfx_spatial_85",
		"project_name": "OpenRC-Research-0123456789abcdef0123456789abcdef",
		"project_sha256": "project-hash", "profile_sha256": "profile-hash"}
	OS.set_environment(PROFILE_ENV, "standard")
	OS.set_environment(research_key, JSON.stringify(identity))
	var receipt: Dictionary = HighGraphics.describe().research
	_check("research receipt preserves requested identity without claiming shader parity",
		receipt.requested_method == "forward_plus" and receipt.requested_driver == "metal"
		and receipt.requested_effects == "common" and receipt.requested_reconstruction == "metalfx_spatial_85")
	_check("research receipt reads actual method, driver and profile",
		receipt.effective_method == RenderingServer.get_current_rendering_method()
		and receipt.effective_driver == RenderingServer.get_current_rendering_driver_name()
		and receipt.effective_profile == "standard")
	_check("research receipt exposes mismatch rather than assuming requested backend",
		receipt.method_matches == (receipt.effective_method == identity.requested_method)
		and receipt.driver_matches == (receipt.effective_driver == identity.requested_driver))
	_check("research receipt records settings and isolation without claiming a private path",
		receipt.effective_project_name == str(ProjectSettings.get_setting("application/config/name", ""))
		and receipt.user_directory_name_matches == (OS.get_user_data_dir().get_file() == identity.project_name)
		and receipt.project_sha256_at_launch == "project-hash"
		and receipt.multi_bounce_occlusion_project_setting == ProjectSettings.get_setting(
			"rendering/lights_and_shadows/multi_bounce_occlusion/enabled", false))
	OS.set_environment(research_key, "not json")
	_check("malformed research identity is reported instead of inventing a backend",
		HighGraphics.describe().research.error == "invalid launcher research identity")
	OS.set_environment(research_key, JSON.stringify({"requested_method": "mobile"}))
	_check("incomplete research identity is reported", HighGraphics.describe().research.error == "incomplete launcher research identity")
	if had_profile:
		OS.set_environment(PROFILE_ENV, previous_profile)
	else:
		OS.unset_environment(PROFILE_ENV)
	if had_research:
		OS.set_environment(research_key, previous_research)
	else:
		OS.unset_environment(research_key)


func _test_flow_policy(native_high: bool) -> void:
	var env := Environment.new()
	_check("missing sky never permits frame sky writes", not HighGraphics.supports_frame_sky(env))
	env.sky = Sky.new()
	env.sky.process_mode = Sky.PROCESS_MODE_QUALITY
	_check("quality sky never permits High frame sky writes", not HighGraphics.supports_frame_sky(env))
	HighGraphics.configure_flow_sky(env)
	_check("flow filtering requires active native High", env.sky.process_mode ==
		(Sky.PROCESS_MODE_REALTIME if native_high else Sky.PROCESS_MODE_QUALITY))
	_check("flow radiance uses the stock 256 size", env.sky.radiance_size == Sky.RADIANCE_SIZE_256)
	_check("frame sky permission follows actual active policy", HighGraphics.supports_frame_sky(env) == native_high)
	HighGraphics.apply_environment(env)
	_check("environment reapplication preserves flow filtering", HighGraphics.supports_frame_sky(env) == native_high)


func _near(actual: float, expected: float, tolerance := 1.0e-5) -> bool:
	return absf(actual - expected) <= tolerance


func _expected_sun_energy(engine_shadows: bool, lighting: Dictionary) -> float:
	var energy: float = float(lighting.sun_energy) * (Atmosphere.SkyLight.SUN_GAIN if Atmosphere.SkyLight.enabled else 1.0) # LGT-21
	if engine_shadows and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		energy *= float(lighting.shadow_energy_compat)
	return energy


func _test_water_defaults(native_high: bool) -> void:
	var water := WaterMaterial.create({})
	_check("water default follows actual native High", _near(
		float(water.get_shader_parameter("water_roughness")), 0.06 if native_high else 0.22))
	WaterMaterial.update_lighting(water, Spec.ATMOSPHERE)
	_check("lighting refresh preserves water finish", _near(
		float(water.get_shader_parameter("water_roughness")), 0.06 if native_high else 0.22))
	var authored := WaterMaterial.create({water_roughness = 0.35})
	_check("authored water roughness overrides profile default", _near(
		float(authored.get_shader_parameter("water_roughness")), 0.35))
	WaterMaterial.update_lighting(authored, {water_roughness = 0.48})
	_check("explicit water lighting override remains authoritative", _near(
		float(authored.get_shader_parameter("water_roughness")), 0.48))


func _test_standard_integration() -> void:
	var previous_engine_shadows := Atmosphere.engine_shadows
	Atmosphere.engine_shadows = false
	var env_off := Atmosphere.environment(Spec.ATMOSPHERE)
	_check("standard environment keeps SSAO off", not env_off.ssao_enabled)
	_check("standard environment uses sky reflections", env_off.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	var holder := Node3D.new()
	root.add_child(holder)
	var sun_off := Atmosphere.create_sun(holder, Spec.ATMOSPHERE)
	_check("standard sun with shadows off uses configured energy", not sun_off.shadow_enabled
		and _near(sun_off.light_energy, _expected_sun_energy(false, Spec.ATMOSPHERE)))
	_check("standard sun keeps two shadow splits", sun_off.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_check("standard sun keeps default angular size", _near(sun_off.light_angular_distance, 0.0))
	var fog_sun_product_off := env_off.fog_sun_scatter * sun_off.light_energy

	Atmosphere.engine_shadows = true
	var env_on := Atmosphere.environment(Spec.ATMOSPHERE)
	var sun_on := Atmosphere.create_sun(holder, Spec.ATMOSPHERE)
	_check("standard sun with shadows on uses renderer-specific energy", sun_on.shadow_enabled
		and _near(sun_on.light_energy, _expected_sun_energy(true, Spec.ATMOSPHERE)),
		"renderer=%s energy=%s" % [RenderingServer.get_current_rendering_method(), sun_on.light_energy])
	_check("standard sun keeps two shadow splits with shadows on",
		sun_on.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_check("standard sun keeps default angular size with shadows on", _near(sun_on.light_angular_distance, 0.0))
	_check("standard fog sun product is stable across shadow toggle",
		_near(env_on.fog_sun_scatter * sun_on.light_energy, fog_sun_product_off, 1.0e-5))
	Atmosphere.engine_shadows = previous_engine_shadows
	holder.free()


func _test_direct_fallback(label: String) -> void:
	var env := Environment.new()
	env.ssao_enabled = false
	env.ssao_radius = 0.37
	env.ssao_intensity = 0.61
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var sun := DirectionalLight3D.new()
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.light_angular_distance = 0.0
	HighGraphics.configure()
	HighGraphics.apply_environment(env)
	HighGraphics.apply_sun(sun)
	_check("%s leaves SSAO disabled" % label, not env.ssao_enabled)
	_check("%s preserves sentinel SSAO radius" % label, _near(env.ssao_radius, 0.37))
	_check("%s preserves sentinel SSAO intensity" % label, _near(env.ssao_intensity, 0.61))
	_check("%s preserves reflection source" % label, env.reflected_light_source == Environment.REFLECTION_SOURCE_DISABLED)
	_check("%s preserves standard shadow mode" % label,
		sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_check("%s preserves standard shadow blending" % label, not sun.directional_shadow_blend_splits)
	_check("%s preserves standard angular size" % label, _near(sun.light_angular_distance, 0.0))
	sun.free()


func _test_high_native_values() -> void:
	HighGraphics.configure()
	_check("native High keeps unqualified contact shadows off by default", not ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING))
	OS.set_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY, "yes")
	_check("malformed contact request remains off", not HighGraphics.contact_shadows_requested())
	OS.set_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY, " ON ")
	HighGraphics._configured = false
	HighGraphics.configure()
	_check("contact experiment requires engine support", ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING) == HighGraphics.supports_contact_shadows())
	_check("contact experiment uses nondegenerate surface thickness", _near(ProjectSettings.get_setting(HighGraphics.CONTACT_THICKNESS_SETTING), 0.01))
	_check("contact experiment bounds ray length", ProjectSettings.get_setting(HighGraphics.CONTACT_LENGTH_SETTING) == 0)
	OS.unset_environment(HighGraphics.CONTACT_ENVIRONMENT_KEY)
	HighGraphics._configured = false
	HighGraphics.configure()
	_check("default reconfiguration clears the experimental setting", not ProjectSettings.get_setting(HighGraphics.CONTACT_SHADOW_SETTING))
	_check("native high request latches renderer setup", HighGraphics._configured)
	var env := Environment.new()
	env.ssao_enabled = false
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	HighGraphics.apply_environment(env)
	_check("native high enables SSAO", env.ssao_enabled)
	_check("native high SSAO radius", _near(env.ssao_radius, 0.8))
	_check("native high SSAO intensity", _near(env.ssao_intensity, 1.2))
	_check("native high SSAO power", _near(env.ssao_power, 1.3))
	_check("native high SSAO detail", _near(env.ssao_detail, 0.5))
	_check("native high SSAO light affect", _near(env.ssao_light_affect, 0.0))
	_check("native high enables sky reflections", env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(0.4, 0.5, 0.6)
	sun.light_energy = 1.7
	HighGraphics.apply_sun(sun)
	_check("native high uses four shadow splits", sun.directional_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS)
	_check("native high blends shadow splits", sun.directional_shadow_blend_splits)
	_check("native high first split", _near(sun.directional_shadow_split_1, 0.06))
	_check("native high second split", _near(sun.directional_shadow_split_2, 0.20))
	_check("native high third split", _near(sun.directional_shadow_split_3, 0.50))
	_check("native high uses solar angular size", _near(sun.light_angular_distance, 0.53))
	_check("native high preserves direct light colour", sun.light_color == Color(0.4, 0.5, 0.6))
	_check("native high preserves direct light energy", _near(sun.light_energy, 1.7))
	if HighGraphics.supports_contact_shadows():
		_check("High sun permits contact shadows without unfiltered stochastic blur", sun.get("shadow_contact_shadows_allow") and _near(sun.get("shadow_contact_shadows_blur"), 0.0))
	sun.free()


func _test_protected_environment_and_physics() -> void:
	var env := Atmosphere.environment(Spec.ATMOSPHERE)
	var exposure := env.tonemap_exposure
	var fog_enabled := env.fog_enabled
	var fog_mode := env.fog_mode
	var fog_density := env.fog_density
	var fog_height_density := env.fog_height_density
	var fog_scatter := env.fog_sun_scatter
	var beta_before := Atmosphere.beta()
	var transmittance_before := Atmosphere.transmittance(321.0)
	var scatter_before := Atmosphere.sun_scatter(Spec.ATMOSPHERE)
	var spec_before: Dictionary = Spec.ATMOSPHERE.duplicate(true)
	HighGraphics.apply_environment(env)
	_check("high profile leaves exposure unchanged", _near(env.tonemap_exposure, exposure))
	_check("high profile leaves fog enablement unchanged", env.fog_enabled == fog_enabled)
	_check("high profile leaves fog mode unchanged", env.fog_mode == fog_mode)
	_check("high profile leaves fog density unchanged", _near(env.fog_density, fog_density))
	_check("high profile leaves height fog unchanged", _near(env.fog_height_density, fog_height_density))
	_check("high profile leaves fog scatter unchanged", _near(env.fog_sun_scatter, fog_scatter))
	_check("high profile leaves atmosphere extinction unchanged", _near(Atmosphere.beta(), beta_before))
	_check("high profile leaves atmospheric transmission unchanged", _near(Atmosphere.transmittance(321.0), transmittance_before))
	_check("high profile leaves sun scatter law unchanged", _near(Atmosphere.sun_scatter(Spec.ATMOSPHERE), scatter_before))
	_check("high profile leaves atmosphere configuration unchanged", Spec.ATMOSPHERE == spec_before)


func _test_atmosphere_reapplication(native_forward_plus: bool) -> void:
	var lighting: Dictionary = Spec.ATMOSPHERE.duplicate(true)
	Atmosphere.state = {}
	var env := Atmosphere.environment(lighting)
	env.ssao_enabled = false
	env.ssao_radius = 0.13
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	Atmosphere.update_environment(env, lighting)
	_check("update_environment restores profile SSAO state", env.ssao_enabled == native_forward_plus)
	_check("update_environment preserves sky reflections in standard and high", env.reflected_light_source == Environment.REFLECTION_SOURCE_SKY)
	if native_forward_plus:
		_check("update_environment reapplies high SSAO radius", _near(env.ssao_radius, 0.8))
	_check("update_environment leaves exposure at atmosphere setting", _near(env.tonemap_exposure, float(lighting.exposure)))
	_check("update_environment leaves fog density at atmosphere setting", _near(env.fog_density, Atmosphere.beta()))

	var flow_state := {
		"haze_lin": Vector3(0.12, 0.18, 0.24),
		"ambient_lin": Vector3(0.28, 0.31, 0.37),
		"tonemapper": "agx",
		"exposure": 0.73,
		"light_dir": Vector3(0.1, 0.98, -0.15).normalized(),
		"light_color": Color(1.0, 0.93, 0.81),
		"light_energy": 1.25,
		"shadow_strength": 0.7,
	}
	Atmosphere.state = flow_state.duplicate(true)
	var state_env := Environment.new()
	state_env.tonemap_exposure = 0.46
	state_env.fog_enabled = true
	state_env.fog_density = 0.004
	state_env.fog_height_density = 0.0
	Atmosphere.apply_state_to_environment(state_env)
	_check("apply_state_to_environment restores profile SSAO state", state_env.ssao_enabled == native_forward_plus)
	_check("apply_state_to_environment keeps sky reflection when high", state_env.reflected_light_source ==
		(Environment.REFLECTION_SOURCE_SKY if native_forward_plus else Environment.REFLECTION_SOURCE_DISABLED))
	_check("apply_state_to_environment preserves exposure", _near(state_env.tonemap_exposure, 0.46))
	_check("apply_state_to_environment preserves fog density", _near(state_env.fog_density, 0.004))
	_check("apply_state_to_environment preserves fog mode", state_env.fog_enabled and state_env.fog_height_density == 0.0)
	_check("apply_state_to_environment does not mutate flow state", Atmosphere.state == flow_state)

	Atmosphere.state = {}
	var previous_engine_shadows := Atmosphere.engine_shadows
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.1
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_blend_splits = false
	sun.light_angular_distance = 0.0
	Atmosphere.engine_shadows = false
	Atmosphere.update_environment(env, lighting)
	Atmosphere.update_sun(sun, lighting)
	_check("update_sun with shadows off uses configured energy", not sun.shadow_enabled
		and _near(sun.light_energy, _expected_sun_energy(false, lighting)))
	_check("update_sun retains profile split mode with shadows off", sun.directional_shadow_mode ==
		(DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if native_forward_plus else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS))
	var fog_sun_product_off := env.fog_sun_scatter * sun.light_energy

	Atmosphere.engine_shadows = true
	Atmosphere.update_environment(env, lighting)
	Atmosphere.update_sun(sun, lighting)
	_check("update_sun with shadows on uses renderer-specific energy", sun.shadow_enabled
		and _near(sun.light_energy, _expected_sun_energy(true, lighting)),
		"renderer=%s energy=%s" % [RenderingServer.get_current_rendering_method(), sun.light_energy])
	_check("sun energy × fog scatter is stable across shadow toggle",
		_near(env.fog_sun_scatter * sun.light_energy, fog_sun_product_off, 1.0e-5))
	_check("update_sun retains profile split mode with shadows on", sun.directional_shadow_mode ==
		(DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if native_forward_plus else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS))
	if native_forward_plus:
		_check("update_sun reapplies high split blending", sun.directional_shadow_blend_splits)
		_check("update_sun reapplies high angular size", _near(sun.light_angular_distance, 0.53))
	else:
		_check("standard update_sun leaves high angular size disabled", _near(sun.light_angular_distance, 0.0))
	Atmosphere.engine_shadows = previous_engine_shadows
	sun.free()

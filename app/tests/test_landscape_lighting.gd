extends SceneTree

const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const ShadowSettings := preload("res://render/shadow_settings.gd")
const AirfieldLighting := preload("res://render/landscape_upgrade/airfield_lighting.gd")
const FieldLights := preload("res://render/world/field_lights.gd")
const FieldLoader := preload("res://data/field_loader.gd")
const SceneryLoader := preload("res://scenery/scenery_loader.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const Exposure := preload("res://render/world/exposure.gd")
const World := preload("res://render/world/world.gd")
const Conditions := preload("res://render/world/conditions.gd")

var _checks := 0
var _failures := 0


func _check(label: String, condition: bool, detail := "") -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	push_error("LU-03 lighting: " + label + (": " + detail if not detail.is_empty() else ""))


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	preload("res://render/shader_clock.gd").register()
	var field_result := FieldLoader.load_from()
	_check("default field loads", field_result.ok, "; ".join(field_result.errors))
	var scenery_result := SceneryLoader.load_from(SceneryLoader.DEFAULT_PATH, field_result.field)
	_check("default scenery validates", scenery_result.ok, "; ".join(scenery_result.errors))
	var lights_result := FieldLights.load_from()
	_check("existing field light positions validate", lights_result.ok, "; ".join(lights_result.errors))
	if not field_result.ok or not scenery_result.ok or not lights_result.ok:
		quit(1)
		return

	var field_lights := FieldLights.build(lights_result.lights)
	var helper: Variant = AirfieldLighting.build(field_result.field, lights_result.lights, scenery_result.scenery)
	_check("helper creates runway fixture hardware", helper.get_node_or_null("RunwayFixtureHardware") is MeshInstance3D)
	_check("four mast heads and windsock receive hardware", helper.get_meta("fixture_hardware").flood_housings == 5)
	_check("all current stake locations receive posts", helper.get_meta("fixture_hardware").marker_posts == 19,
		str(helper.get_meta("fixture_hardware").marker_posts))
	var spill := helper.get_node_or_null("RunwayEdgeGroundSpill") as MultiMeshInstance3D
	_check("low edge scatter uses one twelve-instance batch and no direct lights",
		spill != null and spill.multimesh.instance_count == 12
		and int(helper.get_meta("ground_spill_instances", 0)) == 12)
	var spill_material := spill.multimesh.mesh.material as ShaderMaterial if spill != null else null
	var pavilion: Node = helper.find_child("PavilionLighting_*", true, false)
	_check("pavilion is matched by validated placement", pavilion != null)
	if pavilion != null:
		_check("six actual pavilion windows are represented", pavilion.get_meta("window_count") == 6)
		_check("one mullion is added inside each pane", pavilion.get_meta("mullion_count") == 6)
		_check("window insert remains shallow", is_equal_approx(float(pavilion.get_meta("shallow_window_depth_m")), 0.16))
		_check("window inserts use prefab glass-centre elevations",
			pavilion.get_meta("window_centers_y_m") == [1.575, 1.575, 1.65, 1.65, 1.55, 1.55])
		var panes := pavilion.get_node("PavilionWarmWindowsAndLamps") as MultiMeshInstance3D
		_check("six warm panes and two wall lamps share one draw", panes.multimesh.instance_count == 8)
		var window_shader := panes.multimesh.mesh.surface_get_material(0) as ShaderMaterial
		_check("warm panes cap output with the shared live exposure", window_shader.shader.code.contains("world_exposure"))
	var omnis: Array = helper.find_children("*", "OmniLight3D", true, false)
	# FW-92: window spill pools and the per-pavilion veranda light cap.
	var pavilion_nodes: Array = helper.find_children("PavilionLighting_*", "Node3D", true, false)
	var spill_batches: Array = helper.find_children("PavilionWindowSpill", "MultiMeshInstance3D", true, false)
	_check("one window-spill batch per decorated pavilion", spill_batches.size() == pavilion_nodes.size() and not pavilion_nodes.is_empty(),
		"%d %d" % [spill_batches.size(), pavilion_nodes.size()])
	var spill_shader_ok := true
	var spill_count_ok := true
	for batch: MultiMeshInstance3D in spill_batches:
		var spill_mat := batch.multimesh.mesh.material as ShaderMaterial
		spill_shader_ok = spill_shader_ok and spill_mat != null and not spill_mat.shader.code.contains("TIME")
		# 2 front windows x (porch + ground) + 4 side/rear ground pools + 2 sconce pools
		spill_count_ok = spill_count_ok and batch.multimesh.instance_count == 10 and not batch.visible
	_check("window spill has 10 pools per pavilion, hidden by day", spill_count_ok)
	_check("window spill material has no TIME read and no Light3D", spill_shader_ok)
	var veranda_lights: Array = helper.find_children("VerandaPool_*", "OmniLight3D", true, false)
	_check("veranda lights: two per pavilion up to the cap",
		veranda_lights.size() == 2 * mini(pavilion_nodes.size(), AirfieldLighting.VERANDA_MAX_PAVILIONS), str(veranda_lights.size()))
	var spots: Array = helper.find_children("*", "SpotLight3D", true, false)
	_check("exactly two veranda pool lights", omnis.size() == 2, str(omnis.size()))
	_check("helper never duplicates existing flood spots", spots.is_empty())
	var existing_spots := field_lights.find_children("*", "SpotLight3D", true, false)
	_check("existing FieldLights remains the only five-spot source", existing_spots.size() == 5)
	var placed := Node3D.new()
	placed.set_meta("source_definition", scenery_result.scenery)
	helper.bind_club_fixtures(placed)
	var club: Variant = placed.get_node("ClubFixtures")
	var work := club.find_children("WorkLight*", "SpotLight3D", true, false) as Array
	var beacon := club.find_child("FlagBeacon", true, false) as OmniLight3D
	_check("four downlights span the two placed pit shelters", work.size() == 4 and work.all(
		func(spot: SpotLight3D) -> bool: return (-spot.basis.z).dot(Vector3.DOWN) > 0.999 and not spot.visible))
	helper.set_activation("on")
	var Beacon: GDScript = load("res://render/landscape_upgrade/club_fixtures.gd")
	club.set_clock(Beacon.BEACON_PERIOD_S + Beacon.BEACON_PEAK_S)
	var peak := beacon.light_energy
	_check("powered work lights and red beacon", work.all(func(spot: SpotLight3D) -> bool: return spot.light_energy > 0.0) and
		peak > 0.0 and beacon.light_color.r > 2.0 * beacon.light_color.g)
	club.set_clock(Beacon.BEACON_PERIOD_S + Beacon.BEACON_DARK_S)
	_check("beacon enters its dark interval", not beacon.visible)
	club.set_clock(Beacon.BEACON_PERIOD_S + Beacon.BEACON_PEAK_S)
	_check("seeking restores the same pulse", is_equal_approx(peak, beacon.light_energy))
	# The soft flash: monotonic swell, a full hold, a smooth fade, then darkness, repeating every period.
	var rising := true
	for i in 20:
		var t: float = Beacon.BEACON_RISE_S * float(i) / 20.0
		rising = rising and Beacon.beacon_pulse(t) <= Beacon.beacon_pulse(t + Beacon.BEACON_RISE_S / 20.0) + 1e-6
	_check("beacon swells smoothly from dark", rising and Beacon.beacon_pulse(0.0) == 0.0)
	_check("beacon holds full output", Beacon.beacon_pulse(Beacon.BEACON_PEAK_S) == 1.0)
	var fade_mid: float = Beacon.beacon_pulse(Beacon.BEACON_RISE_S + Beacon.BEACON_HOLD_S + Beacon.BEACON_FALL_S * 0.5)
	_check("beacon fades gradually", fade_mid > 0.3 and fade_mid < 0.7)
	_check("beacon rests dark between flashes", Beacon.beacon_pulse(Beacon.BEACON_DARK_S) == 0.0)
	_check("beacon repeats every period", is_equal_approx(Beacon.beacon_pulse(0.2), Beacon.beacon_pulse(0.2 + Beacon.BEACON_PERIOD_S)))
	club.apply_damage({"prop:flagpole:00": {"state": "broken"}})
	_check("damage removes the beacon with its mast", not beacon.get_parent_node_3d().visible)
	club.apply_damage({})
	helper.set_activation("off")
	_check("club switch darkens lamps while preserving hardware", beacon.get_parent_node_3d().visible and not beacon.visible and
		work.all(func(spot: SpotLight3D) -> bool: return not spot.visible))
	# Changing only the budget must revoke native work even if exposure and pose are unchanged.
	var prior_level := ScenePolicy.level
	ScenePolicy.level = 1
	ScenePolicy.revision += 1
	helper.set_activation("on")
	_check("a detached field awaits its world with the installed lighting",
		helper.get_meta("scene_light_budget").reason == "awaiting_world" and work[0].visible)
	root.add_child(placed)
	root.add_child(helper)
	await process_frame
	club.set_clock(2.1)
	_check("Essential keeps shelter optics while revoking shelter native light",
		work.all(func(spot: SpotLight3D) -> bool: return not spot.visible and not spot.shadow_enabled)
		and (club._fixtures[0].material as StandardMaterial3D).emission_enabled)
	if club._supports_shadows:
		var saved_shadows: Dictionary = ShadowSettings.describe().requested
		ShadowSettings.apply({"shadow_quality": "high", "shadow_technique": "native"})
		var external := Node3D.new()
		root.add_child(external)
		for i in int(ScenePolicy.field_limits(Vector2i.ZERO).limits["world/spot"]) + 1:
			external.add_child(SpotLight3D.new())
		await process_frame
		_check("overflow restores the native shelter shadows on a powered field",
			not helper.manages_direct_lights and work.all(func(spot: SpotLight3D) -> bool: return spot.visible and spot.shadow_enabled))
		external.hide()
		await process_frame
		_check("Essential revokes the restored shelter shadows when capacity returns",
			helper.manages_direct_lights and work.all(func(spot: SpotLight3D) -> bool: return not spot.visible and not spot.shadow_enabled))
		external.free()
		ShadowSettings.apply(saved_shadows)
	ScenePolicy.level = prior_level
	ScenePolicy.revision += 1
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	_check("return to Legacy restores work spots", work.all(func(spot: SpotLight3D) -> bool: return spot.visible))
	root.remove_child(helper)
	placed.free()
	helper.set_activation("auto")
	var original_spot_energies: Array[float] = []
	for spot: SpotLight3D in existing_spots:
		original_spot_energies.append(spot.light_energy)

	var day_env := Atmosphere.environment()
	helper.bind_environment(day_env, field_lights)
	_check("fixed FW sun keeps existing lights root visible", field_lights.visible)
	_check("day has no local pools", is_zero_approx(float(helper.get_meta("night_factor"))))
	_check("day has no marker ground scatter", spill_material != null
		and is_zero_approx(float(spill_material.get_shader_parameter("night_factor"))) and not spill.visible)
	for spot: SpotLight3D in existing_spots:
		_check("day flood energy is zero: " + spot.name, is_zero_approx(spot.light_energy))
	var pilot_lamp := field_lights.get_node_or_null(FieldLights.PILOT_LAMP_NODE) as OmniLight3D
	_check("daylight hides the pilot-station lamp light", pilot_lamp != null and pilot_lamp.light_energy == 0.0 and not pilot_lamp.visible)
	var flood_sprite := field_lights.get_node("flood_west_lamp") as MeshInstance3D
	var flood_material := flood_sprite.mesh.surface_get_material(0) as ShaderMaterial
	for id: String in ["flood_west", "flood_inner_west", "flood_inner_east", "flood_east"]:
		var beam := field_lights.get_node(id) as SpotLight3D
		var face := field_lights.get_node(id + "_lamp") as MeshInstance3D
		var lens := helper.get_node(id + "_housing/LampHead/SeparateLens") as MeshInstance3D
		var bounds := lens.get_aabb()
		var front := (lens.get_parent().get_parent() as Node3D).transform * Vector3(0, 0, bounds.position.z)
		var forward := -beam.basis.z
		var size: Vector2 = (face.get_active_material(0) as ShaderMaterial).get_shader_parameter("face_size")
		_check(id + " optical surface fits and follows its actual diffuser",
			face.basis.is_equal_approx(beam.basis) and (face.position - front).dot(forward) > 0.0
			and face.position.distance_to(front) < 0.001 and size.x > 0.32 and size.y > 0.23)
	_check("day marker sprites are dimmed without hiding fixture geometry", is_zero_approx(float(flood_material.get_shader_parameter("radiance"))))
	var sky_shader := day_env.sky.sky_material as ShaderMaterial
	sky_shader.set_shader_parameter("sun_disc", 0.0)
	sky_shader.set_shader_parameter("disc_dir", Vector3.UP)
	var day_exposure := 2.0
	day_env.tonemap_exposure = day_exposure
	helper.call("_update_from_environment")
	var day_snapshot: Dictionary = helper.get("_last_snapshot")
	_check("zero-output day exposure polls refresh state without changing fixture output",
		is_equal_approx(float(helper.get("_last_exposure")), day_exposure)
		and day_snapshot.has("sun_elevation_deg")
		and is_equal_approx(float(day_snapshot.get("sun_elevation_deg", 0.0)), 90.0)
		and omnis.all(func(node: OmniLight3D) -> bool: return node.light_energy == 0.0)
		and is_zero_approx(float(flood_material.get_shader_parameter("radiance")))
		and not spill.visible)
	sky_shader.set_shader_parameter("disc_dir", Vector3(0.0, sin(deg_to_rad(-1.0)), -cos(deg_to_rad(-1.0))))
	helper.call("_update_from_environment")
	_check("sun-disc fade uses a continuous solar-elevation transition",
		float(helper.get_meta("night_factor")) > 0.45 and float(helper.get_meta("night_factor")) < 0.55,
		str(helper.get_meta("night_factor")))
	# LGT-58: the clubhouse is lit well before the runway.
	var dusk_expected_omni := AirfieldLighting.LampTable.lamp("veranda_lamp").energy(day_exposure)
	_check("the first light after dark applies the latest daytime exposure",
		absf(omnis[0].light_energy - dusk_expected_omni) < 1e-9)
	sky_shader.set_shader_parameter("disc_cloud_occlusion", true)
	sky_shader.set_shader_parameter("disc_dir", Vector3(0.0, sin(deg_to_rad(30.0)), -cos(deg_to_rad(30.0))))
	helper.call("_update_from_environment")
	_check("cloud-disc direction keeps the actual sun above the horizon", is_zero_approx(float(helper.get_meta("night_factor"))))
	# Repeated sky polls must still observe explicit snapshots, exposure and material replacement.
	helper.call("_update_from_environment")
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	helper.call("_update_from_environment")
	_check("unchanged sky supersedes a direct night snapshot", is_zero_approx(float(helper.get_meta("night_factor"))))
	sky_shader.set_shader_parameter("disc_dir", Vector3.DOWN)
	helper.call("_update_from_environment")
	var uncapped_energy: float = omnis[0].light_energy
	day_env.tonemap_exposure = 10000.0
	helper.call("_update_from_environment")
	_check("unchanged night direction observes changed exposure",
		omnis[0].light_energy < uncapped_energy and is_equal_approx(omnis[0].light_energy, AirfieldLighting.LampTable.lamp("veranda_lamp").energy(10000.0)))
	day_env.tonemap_exposure = 1.0
	var replacement := sky_shader.duplicate() as ShaderMaterial
	replacement.set_shader_parameter("disc_dir", Vector3.UP)
	day_env.sky.sky_material = replacement
	helper.call("_update_from_environment")
	_check("replacement sky material updates the light state", is_zero_approx(float(helper.get_meta("night_factor"))))
	day_env.sky.sky_material = sky_shader
	sky_shader.set_shader_parameter("disc_dir", Vector3.UP)
	# A rebind resets the zero-output cache. Seed stale values so the rebind must restore daytime output.
	(existing_spots[0] as SpotLight3D).light_energy = 99.0
	flood_material.set_shader_parameter("radiance", 99.0)
	spill_material.set_shader_parameter("night_factor", 1.0)
	spill.visible = true
	helper.bind_environment(day_env, field_lights)
	_check("rebinding daylight restores zero fixture output and hidden spill",
		existing_spots.all(func(s: SpotLight3D) -> bool: return not s.visible and is_zero_approx(s.light_energy))
		and omnis.all(func(light: OmniLight3D) -> bool: return not light.visible and is_zero_approx(light.light_energy))
		and is_zero_approx(float(flood_material.get_shader_parameter("radiance")))
		and is_zero_approx(float(spill_material.get_shader_parameter("night_factor"))) and not spill.visible)
	var club_day_color := (existing_spots[0] as SpotLight3D).light_color
	(existing_spots[0] as SpotLight3D).light_energy = 77.0
	flood_material.set_shader_parameter("radiance", 77.0)
	_check("day profile transition preserves tint and restores zero fixture output",
		helper.set_profile("airfield")
		and not (existing_spots[0] as SpotLight3D).light_color.is_equal_approx(club_day_color)
		and is_zero_approx((existing_spots[0] as SpotLight3D).light_energy)
		and is_zero_approx(float(flood_material.get_shader_parameter("radiance"))))
	_check("day club profile transition restores the authored tint", helper.set_profile("club")
		and (existing_spots[0] as SpotLight3D).light_color.is_equal_approx(club_day_color))
	day_env.tonemap_exposure = 3.0
	helper.call("_update_from_environment")
	_check("manual on accepts an explicit daylight override", helper.set_activation("on")
		and is_equal_approx(float(helper.get_meta("night_factor")), 1.0)
		and existing_spots.all(func(s: SpotLight3D) -> bool: return s.visible and s.light_energy > 0.0)
		and omnis.all(func(light: OmniLight3D) -> bool: return light.visible and light.light_energy > 0.0))
	var manual_on_expected_omni := AirfieldLighting.LampTable.lamp("veranda_lamp").energy(3.0)
	_check("manual on after a zero-output exposure poll uses the latest exposure",
		is_equal_approx(float(helper.get("_last_exposure")), 3.0)
		and absf(omnis[0].light_energy - manual_on_expected_omni) < 1e-9)
	_check("manual on also enables bounded batched ground scatter",
		is_equal_approx(float(spill_material.get_shader_parameter("night_factor")), 1.0)
		and float(spill_material.get_shader_parameter("display_cap")) <= 0.05 and spill.visible)
	_check("manual off extinguishes lights while retaining their fixtures", helper.set_activation("off")
		and is_zero_approx(float(helper.get_meta("night_factor")))
		and existing_spots.all(func(s: SpotLight3D) -> bool: return is_zero_approx(s.light_energy))
		and helper.get_node_or_null("RunwayFixtureHardware") != null)
	_check("manual off removes the ground scatter", is_zero_approx(float(spill_material.get_shader_parameter("night_factor")))
		and not spill.visible)
	_check("invalid activation is rejected without changing the switch", not helper.set_activation("invalid")
		and str(helper.get_meta("field_activation")) == "off")
	_check("auto restores daylight gating", helper.set_activation("auto")
		and is_zero_approx(float(helper.get_meta("night_factor"))))

	helper.apply_lighting({"sun_elevation_deg": 3.0})
	_check("with the sun at 3 degrees the buildings are lit and the runway is not",
		is_zero_approx(float(helper.get_meta("night_factor"))) and omnis.all(func(light: OmniLight3D) -> bool: return light.light_energy > 0.0)
		and pilot_lamp.light_energy > 0.0 and spill_batches.all(func(n: MultiMeshInstance3D) -> bool: return n.visible)
		and existing_spots.all(func(s: SpotLight3D) -> bool: return not s.visible))
	helper.apply_lighting({"sun_elevation_deg": 6.0})
	var veranda_share: float = omnis[0].light_energy / AirfieldLighting.LampTable.lamp("veranda_lamp").energy(day_env.tonemap_exposure)
	_check("the clubhouse lamps fade in", veranda_share > 0.1 and veranda_share < 0.6, str(veranda_share))
	helper.apply_lighting({"sun_elevation_deg": -1.0})
	var transition := float(helper.get_meta("night_factor"))
	_check("dusk changes continuously through the transition", transition > 0.45 and transition < 0.55, str(transition))
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	_check("night reaches full local lighting", is_equal_approx(float(helper.get_meta("night_factor")), 1.0))
	_check("manual off overrides full night", helper.set_activation("off")
		and is_zero_approx(float(helper.get_meta("night_factor"))))
	_check("auto restores full night", helper.set_activation("auto")
		and is_equal_approx(float(helper.get_meta("night_factor")), 1.0))
	_check("pilot-station lamp lights at night at its table level", pilot_lamp.visible and pilot_lamp.light_energy > 0.0
		and is_equal_approx(pilot_lamp.light_energy, AirfieldLighting.LampTable.lamp("pilot_lamp").energy(day_env.tonemap_exposure)),
		"%s %s %s" % [pilot_lamp.visible, pilot_lamp.light_energy, day_env.tonemap_exposure])
	_check("off profile switches the pilot-station lamp light off", helper.set_profile("off") and pilot_lamp.light_energy == 0.0
		and not pilot_lamp.visible)
	_check("off profile hides window spill", spill_batches.all(func(n: MultiMeshInstance3D) -> bool: return not n.visible))
	_check("club profile restores the pilot-station lamp light", helper.set_profile("club") and pilot_lamp.visible
		and pilot_lamp.light_energy > 0.0)
	_check("window spill is visible at night and lit", spill_batches.all(func(n: MultiMeshInstance3D) -> bool:
		return n.visible and is_equal_approx(float((n.multimesh.mesh.material as ShaderMaterial).get_shader_parameter("night_factor")), 1.0)))
	_check("two veranda pools brighten at night", omnis.all(func(node: OmniLight3D) -> bool: return node.light_energy > 0.0))
	var spots_restore := true
	for i in existing_spots.size():
		spots_restore = spots_restore and absf((existing_spots[i] as SpotLight3D).light_energy - _expected_spot(existing_spots[i], original_spot_energies[i], day_env.tonemap_exposure)) < 1e-6
	_check("night restores the five original spot energies before high-exposure capping", spots_restore)
	day_env.tonemap_exposure = 10000.0
	Exposure.set_value(10000.0)
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	_check("night pool energy is capped against the live exposure",
		omnis.all(func(node: OmniLight3D) -> bool: return is_equal_approx(node.light_energy, AirfieldLighting.LampTable.lamp("veranda_lamp").energy(10000.0))))
	var spots_capped := true
	var runway_spots_visible := true
	for spot: SpotLight3D in existing_spots:
		var expected_cap_energy := _expected_spot(spot, original_spot_energies[existing_spots.find(spot)], 10000.0)
		spots_capped = spots_capped and spot.light_energy > 0.0 and absf(spot.light_energy - expected_cap_energy) < 1e-8
		if spot.name.begins_with("flood_"):
			# At exposure 1e4 the display cap (RUNWAY_SPOT_DISPLAY_CAP / exposure) still leaves the data energy whole.
			runway_spots_visible = runway_spots_visible and spot.light_energy >= original_spot_energies[existing_spots.find(spot)] * 0.999
	_check("all five existing spot contributions use their high-exposure caps", spots_capped)
	_check("runway flood spots keep their rated output under the night display budget", runway_spots_visible)
	helper.apply_lighting({"sun_elevation_deg": -1.0})
	var spot_transition := true
	var spot_factor := float(helper.get_meta("night_factor"))
	for i in existing_spots.size():
		var spot: SpotLight3D = existing_spots[i]
		var expected := _expected_spot(spot, original_spot_energies[i], 10000.0) * spot_factor
		spot_transition = spot_transition and absf(spot.light_energy - expected) < 1e-8
	_check("existing spot energy fades continuously under high exposure", spot_transition)
	_check("existing sprites restore their original radiance", float(flood_material.get_shader_parameter("radiance")) > 0.0)
	helper.apply_lighting({"sun_disc": 0.0, "sun_dir": Vector3.UP})
	_check("moon as dominant world light still means night", is_equal_approx(float(helper.get_meta("night_factor")), 1.0))
	helper.apply_lighting({"sun_disc": 0.0,
		"disc_dir": Vector3(0.0, sin(deg_to_rad(-1.0)), -cos(deg_to_rad(-1.0)))})
	_check("sun-disc fade snapshot still transitions continuously from the solar direction",
		float(helper.get_meta("night_factor")) > 0.45 and float(helper.get_meta("night_factor")) < 0.55)
	helper.apply_lighting({"disc_cloud_occlusion": true, "disc_dir": Vector3(0.0, sin(deg_to_rad(30.0)), -cos(deg_to_rad(30.0)))})
	_check("cloud-occluded path follows the solar-disc direction", is_zero_approx(float(helper.get_meta("night_factor"))))
	day_env.tonemap_exposure = 0.6
	Exposure.set_value(0.6)
	helper.bind_environment(day_env, field_lights, 1000.0)
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	_check("static SDR snapshots accept a bounded local-light gain", is_equal_approx(float(helper.get_meta("sdr_local_gain")), 1000.0))
	var sdr_spots_bounded := true
	for i in existing_spots.size():
		var spot: SpotLight3D = existing_spots[i]
		var expected := _expected_spot(spot, original_spot_energies[i] * 1000.0, 0.6)
		sdr_spots_bounded = sdr_spots_bounded and absf(spot.light_energy - expected) < 5e-6
	_check("SDR gain cannot exceed the runway and auxiliary output caps", sdr_spots_bounded)
	_check("SDR gain keeps veranda pools within their live-exposure cap",
		omnis.all(func(node: OmniLight3D) -> bool: return is_equal_approx(node.light_energy, AirfieldLighting.LampTable.lamp("veranda_lamp").energy(0.6, 1000.0))))
	var sdr_sprite_bounded := float(flood_material.get_shader_parameter("radiance")) > 0.0
	for surface in flood_sprite.mesh.get_surface_count():
		var material := flood_sprite.mesh.surface_get_material(surface) as ShaderMaterial
		if material != null and material.get_shader_parameter("display_cap") != null:
			var respects_cap := float(material.get_shader_parameter("radiance")) <= float(material.get_shader_parameter("display_cap")) / 0.6 + 1e-6
			sdr_sprite_bounded = sdr_sprite_bounded and respects_cap
	_check("sprite SDR gain respects its existing shader display cap", sdr_sprite_bounded)

	var preserved: Array = lights_result.lights.get("fixtures", [])
	_check("runway edge positions remain in the existing data", preserved.filter(func(f: Dictionary) -> bool: return f.id == "runway_edge_stakes")[0].points.size() == 12)
	_check("threshold positions remain in the existing data", preserved.filter(func(f: Dictionary) -> bool: return f.id == "threshold_stakes")[0].points.size() == 6)
	_check("no added real spots or markers alter fixture counts", field_lights.get_meta("spots") == 5)
	helper.apply_lighting({"sun_elevation_deg": -8.0})
	_check("off profile accepted", helper.set_profile("off"))
	_check("off profile extinguishes every field spot", existing_spots.all(func(s: SpotLight3D) -> bool: return is_zero_approx(s.light_energy)))
	var club_color: Color = (existing_spots[0] as SpotLight3D).light_color
	_check("airfield profile accepted", helper.set_profile("airfield"))
	_check("airfield uses a visibly cooler flood tint", not (existing_spots[0] as SpotLight3D).light_color.is_equal_approx(club_color))
	_check("optical face follows the selected flood temperature",
		flood_material.get_shader_parameter("light_color") == FieldLights.kelvin_color(5000.0))
	_check("airfield restores every spot", existing_spots.all(func(s: SpotLight3D) -> bool: return s.light_energy > 0.0))
	_check("unknown profile rejected", not helper.set_profile("invalid"))
	_check("all downloaded head instances exist", helper.find_children("*_housing", "Node3D", false, false).size() == 5)
	var scenery_off_helper := AirfieldLighting.build(field_result.field, lights_result.lights, {})
	_check("fixture hardware remains when clubhouse scenery is disabled",
		scenery_off_helper.get_node_or_null("RunwayFixtureHardware") is MeshInstance3D)
	_check("clubhouse pools and window inserts require a validated pavilion placement",
		scenery_off_helper.find_children("*", "OmniLight3D", true, false).is_empty()
		and scenery_off_helper.find_child("PavilionLighting_*", true, false) == null)
	await _check_near_markers(helper)
	scenery_off_helper.free()
	helper.free()
	field_lights.free()
	await _check_field_switch(field_result.field)
	print("%d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _check_field_switch(club: Dictionary) -> void:
	var alternate := FieldLoader.load_from("res://landscapes/green_paradise/field.json")
	_check("Green Paradise field validates", alternate.ok)
	if not alternate.ok:
		return
	var prior_level := ScenePolicy.level
	ScenePolicy.level = 5
	var night := Conditions.resolve(PackedStringArray(["--time_of_day=night"]))
	var options := {field_lighting = "club", field_activation = "on", campfire = false}
	var club_root := Node3D.new()
	root.add_child(club_root)
	var field_geometry_supplied := func() -> void: pass
	World.build(club_root, club, field_geometry_supplied, night, {}, options)
	await process_frame
	var saved := World.presentation_context()
	var owner := World._resolve_context_ref(saved.night_helper) as AirfieldLighting
	_check("powered Club owns managed grants before switching field",
		owner != null and owner.manages_direct_lights and not owner.get_meta("scene_light_budget").grants.is_empty())
	var alternate_root := Node3D.new()
	root.add_child(alternate_root)
	World.build(alternate_root, alternate.field, field_geometry_supplied, night, {}, options)
	var active := World.presentation_context()
	_check("Green Paradise inherits neither Club fixtures nor their exposure",
		active.night_helper == null and active.lights.is_empty() and World._flood_meter.is_empty()
		and alternate_root.get_node_or_null("FieldLights") == null)
	alternate_root.free()
	_check("discarding the alternate world restores the retained Club installation",
		World.restore_presentation_context(saved) and owner != null
		and World._resolve_context_ref(World.presentation_context().night_helper) == owner
		and owner.manages_direct_lights and owner.metered_light(Vector3(20.0, 0.0, -10.0)) > 0.0)
	club_root.free()
	_check("teardown drops the last Club light owner", World.presentation_context().night_helper == null)
	ScenePolicy.level = prior_level

## Test the real row layout with two gray cards facing opposite sides of one threshold.
func _check_near_markers(helper: AirfieldLighting) -> void:
	var view := SubViewport.new()
	view.size = Vector2i(1920, 1080)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preload("res://render/viewport_color.gd").configure(view)
	root.add_child(view)
	view.add_child(helper)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var background := WorldEnvironment.new()
	background.environment = env
	view.add_child(background)
	helper.bind_environment(env, null, 1000.0)
	helper.set_activation("on")
	var edge := Vector3(-50, 0.12, -8.6)
	var threshold := Vector3(-51, 0.12, -11)
	helper.update_marker_target(edge)
	var near_edge := helper.get_node("NearEdgeMarker") as OmniLight3D
	var pool := helper.get_node("RunwayEdgeGroundSpill").multimesh.mesh.material as ShaderMaterial
	_check("only the near marker replaces its painted turf pool",
		near_edge.visible and near_edge.position.is_equal_approx(edge) and pool.get_shader_parameter("direct_index") == 0)
	var previous_level := ScenePolicy.level
	var ranking_camera := Camera3D.new()
	view.add_child(ranking_camera)
	ranking_camera.current = true
	var details := helper._capture_budget_details
	helper._capture_budget_details = true
	ScenePolicy.level = 1
	ScenePolicy.revision += 1
	helper.update_marker_target(edge)
	var essential: Dictionary = helper.get_meta("scene_light_budget")
	_check("Essential records tier denials without projecting excluded lights",
		essential.ok and essential.fixtures.get("veranda/0", {}).get("decision") == "tier"
		and helper._occupancy._patches.is_empty())
	_check("Essential restores edge paint at a stationary target", not near_edge.visible
		and pool.get_shader_parameter("direct_index") == -1 and is_zero_approx(float(pool.get_shader_parameter("direct_mix"))))
	_check("denied floods withdraw from the exposure meter", is_zero_approx(helper.metered_light(edge)))
	ScenePolicy.level = 3
	ScenePolicy.revision += 1
	helper.update_marker_target(edge)
	_check("a tier promotion projects eligible lights at the same target",
		helper._occupancy._patches.has("veranda/0")
		and helper.get_meta("scene_light_budget").fixtures["veranda/0"].has("rank"))
	helper._capture_budget_details = details
	ranking_camera.free()
	helper.update_marker_target(threshold)
	var receipt: Dictionary = helper.get_meta("scene_light_budget")
	_check("threshold grant is atomic", receipt.ok and receipt.grants.has("marker/threshold"))
	var inward := helper.get_node("NearThresholdInside") as SpotLight3D
	var outward := helper.get_node("NearThresholdOutside") as SpotLight3D
	# Both targets lie in the same four-metre ranking cell but reach different threshold stakes.
	helper.update_marker_target(threshold + Vector3.FORWARD * 1.1)
	var previous_receipt: Dictionary = helper.get_meta("scene_light_budget")
	var previous_binding: String = inward.get_meta("scene_light_fixture_id")
	helper.update_marker_target(threshold + Vector3.FORWARD * 3.6)
	_check("moving the pooled pair to another stake reprices its receivers within one ranking cell",
		inward.visible and inward.get_meta("scene_light_fixture_id") != previous_binding
		and not is_same(previous_receipt, helper.get_meta("scene_light_budget")))
	helper.update_marker_target(threshold)
	var isolated := SubViewport.new()
	isolated.own_world_3d = true
	root.add_child(isolated)
	var occupied := Node3D.new()
	isolated.add_child(occupied)
	var envelope := ScenePolicy.field_limits(Vector2i.ZERO)
	var cap := int(envelope.limits["world/spot"])
	if envelope.paired > 0:
		cap = mini(cap, envelope.paired)
	for i in cap:
		var peer := SpotLight3D.new()
		peer.light_energy = 0.0
		occupied.add_child(peer, false, Node.INTERNAL_MODE_BACK)
	helper.update_marker_target(threshold)
	_check("internal spots in a separate World3D leave the threshold pair intact", inward.visible and outward.visible)
	occupied.reparent(view, false)
	helper.update_marker_target(threshold)
	receipt = helper.get_meta("scene_light_budget")
	var blocking_scope := str(receipt.denied.get("marker/threshold", ""))
	_check("same-world internal spots charge capacity even at zero energy",
		receipt.ok and not inward.visible and not outward.visible
		and receipt.used.get("world/spot") == cap and blocking_scope.ends_with("/spot")
		and receipt.limits.has(blocking_scope)
		and int(receipt.used.get(blocking_scope, 0)) + 2 > int(receipt.limits.get(blocking_scope, 0)))
	var extra := SpotLight3D.new()
	extra.light_energy = 0.0
	occupied.add_child(extra, false, Node.INTERNAL_MODE_BACK)
	await process_frame
	receipt = helper.get_meta("scene_light_budget")
	var overfull := false
	for scope: String in receipt.fixed:
		if receipt.fixed[scope] > receipt.limits[scope]:
			overfull = true
	_check("fixed overflow keeps the trial request and restores the field's legacy threshold",
		ScenePolicy.level == 3 and not helper.manages_direct_lights and not receipt.ok and overfull
		and receipt.field_route == "legacy" and receipt.reason == "fixed_overflow"
		and receipt.grants.is_empty() and receipt.used.is_empty() and inward.visible and outward.visible)
	var lit_ground := Vector3(20.0, 0.0, -10.0)
	var legacy_meter := FieldLights.illuminance_point(helper._meter_source, lit_ground)
	_check("fallback restores the flood meter", legacy_meter > 0.0 and is_equal_approx(helper.metered_light(lit_ground), legacy_meter))
	var old_id: String = inward.get_meta("scene_light_fixture_id")
	var old_revision: int = inward.get_meta("scene_light_binding_revision")
	var far_threshold := threshold
	far_threshold.x *= -1.0
	helper.update_marker_target(far_threshold)
	_check("moving a fallback threshold updates the actual traced fixture binding",
		inward.get_meta("scene_light_fixture_id") != old_id and int(inward.get_meta("scene_light_binding_revision")) > old_revision)
	helper.update_marker_target(threshold)
	extra.hide()
	await process_frame
	receipt = helper.get_meta("scene_light_budget")
	_check("return to exactly full capacity retries the field without a settings or pose change",
		helper.manages_direct_lights and receipt.ok and receipt.field_route == "managed"
		and not inward.visible and not outward.visible)
	occupied.hide()
	await process_frame
	_check("hiding the external mount frees both threshold spots", inward.visible and outward.visible)
	occupied.free()
	isolated.free()
	_check("threshold emits red inward and green outward from the real stake",
		not near_edge.visible and inward.visible and outward.visible and inward.position.is_equal_approx(threshold)
		and (-inward.basis.z).dot(Vector3.RIGHT) > 0.99 and (-outward.basis.z).dot(Vector3.LEFT) > 0.99
		and inward.light_color.r > inward.light_color.g and outward.light_color.g > outward.light_color.r
		and pool.get_shader_parameter("direct_index") == -1)
	helper.set_activation("off")
	_check("field switch extinguishes both threshold faces immediately", not inward.visible and not outward.visible)
	_check("field off releases every direct field grant", helper.get_meta("scene_light_budget").grants.is_empty())
	if DisplayServer.get_name() != "headless":
		var camera := Camera3D.new()
		camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		camera.size = 0.85
		view.add_child(camera)
		camera.look_at_from_position(threshold + Vector3.UP * 2.0, threshold, Vector3.FORWARD)
		camera.current = true
		var cards: Array[MeshInstance3D] = []
		for side: int in [-1, 1]:
			var card := MeshInstance3D.new()
			card.mesh = QuadMesh.new()
			(card.mesh as QuadMesh).size = Vector2(0.14, 0.12)
			var matte := StandardMaterial3D.new()
			matte.roughness = 1.0
			matte.metallic_specular = 0.0
			card.material_override = matte
			view.add_child(card)
			card.position = threshold + Vector3(0.28 * side, -0.025, 0)
			card.basis = Basis.looking_at(Vector3(-side, 0.5, 0).normalized(), Vector3.FORWARD, true)
			cards.append(card)
		# Leave the field optics and source outside the two measurement patches.
		var before := await _marker_samples(view, camera, cards)
		helper.set_activation("on")
		helper.update_marker_target(threshold)
		var after := await _marker_samples(view, camera, cards)
		var green := after[0] - before[0]
		var red := after[1] - before[1]
		print("Runway threshold linear increments outward/inward ", green, " ", red)
		_check("outward surface receives green while inward surface receives red",
			green.y > 0.01 and green.y > 2.0 * maxf(green.x, green.z)
			and red.x > 0.01 and red.x > 2.0 * maxf(red.y, red.z))
		ScenePolicy.level = 1
		ScenePolicy.revision += 1
		paused = true
		call_group("scene_light_consumers", "refresh_scene_lights")
		_check("the paused settings preview withdraws both native threshold faces synchronously",
			not inward.visible and not outward.visible)
		paused = false
		var denied := await _marker_samples(view, camera, cards)
		_check("Essential withdraws both threshold receiver increments at the same pose",
			(denied[0] - before[0]).length() < 0.005 and (denied[1] - before[1]).length() < 0.005)
		ScenePolicy.level = 3
		ScenePolicy.revision += 1
		helper.update_marker_target(threshold)
		var near_d := cards[1].position.distance_to(threshold)
		for card in cards:
			card.position = threshold + (card.position - threshold) * 2.0
		var far_on := await _marker_samples(view, camera, cards)
		helper.set_activation("off")
		var far_off := await _marker_samples(view, camera, cards)
		var far_red := far_on[1].x - far_off[1].x
		var fraction := far_red / maxf(red.x, 0.0001)
		var predicted := FieldLights.radial_transport(2.0 * near_d, inward.spot_range, 2.0) / FieldLights.radial_transport(near_d, inward.spot_range, 2.0)
		print("Runway threshold doubled-distance measured/predicted fraction ", fraction, " / ", predicted)
		_check("the threshold falls off between identical matte cards", far_red > 0.005 and fraction < 0.5)
		_check("threshold transport follows the windowed inverse-square prediction", absf(fraction / predicted - 1.0) < 0.1)
	helper.update_marker_target(Vector3(40, 2, 90))
	_check("departing aircraft releases both faces", not inward.visible and not outward.visible)
	ScenePolicy.level = previous_level
	ScenePolicy.revision += 1
	view.remove_child(helper)
	view.free()


func _marker_samples(view: SubViewport, camera: Camera3D, cards: Array[MeshInstance3D]) -> Array[Vector3]:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	var result: Array[Vector3] = []
	for card: MeshInstance3D in cards:
		var uv := Vector2i(camera.unproject_position(card.position))
		var delta := Vector3.ZERO
		for y in range(-4, 5):
			for x in range(-4, 5):
				var c := image.get_pixelv(uv + Vector2i(x, y))
				if not view.use_hdr_2d:
					c = c.srgb_to_linear()
				delta += Vector3(c.r, c.g, c.b)
		result.append(delta / 81.0)
	return result


## The four heads share 1600 display units in proportion to their 6000/2000 cd ratings.
func _expected_spot(spot: SpotLight3D, wanted: float, exposure: float) -> float:
	if spot.name == "windsock_flood":
		return AirfieldLighting.LampTable.lamp("windsock_flood").limited(wanted, exposure)
	return minf(wanted, (200.0 if spot.name.begins_with("flood_inner_") else 600.0) / exposure)

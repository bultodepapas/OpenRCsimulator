extends SceneTree

const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const SkyAppearance := preload("res://render/weather/sky_appearance.gd")
const CloudTransport := preload("res://render/weather/cloud_transport.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const WorldBuilder := preload("res://render/world/world.gd")
const StormBank := preload("res://render/weather/storm_bank.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	call_deferred("_run_tests")


func _run_tests() -> void:
	_test_catalog_bounds()
	await _test_detached_world_lifecycle()
	await _test_scene_isolation_and_reconfiguration()
	await _test_seeded_geometry_and_rng()
	await _test_advection_and_rebase()
	_test_material_refresh()
	await process_frame
	print("storm bank: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _test_catalog_bounds() -> void:
	var selection: Dictionary = SkyConfig.for_preset("distant_storm")
	var checked: Dictionary = SkyConfig.validate(selection)
	_check("distant-storm catalog profile validates", checked.get("ok", false))
	if not checked.get("ok", false):
		return
	var profile: Dictionary = checked.profile.duplicate(true)
	_check("valid storm layout passes bank validation", SkyConfig._validate_profile(profile).is_empty())
	var unknown_version: Dictionary = profile.duplicate(true)
	unknown_version.renderer.storm_bank.layout_version = 2
	_check("unknown storm layout versions are rejected", not SkyConfig._validate_profile(unknown_version).is_empty())
	var exposed_wrap: Dictionary = profile.duplicate(true)
	exposed_wrap.renderer.cloud_layers[0].scale_m = 500.0
	_check("cloud periods that could expose the far-plane wrap are rejected",
		not SkyConfig._validate_profile(exposed_wrap).is_empty())


func _test_detached_world_lifecycle() -> void:
	# HomeScene builds its World in _init, before it has a viewport or a camera.
	var selection: Dictionary = SkyConfig.for_preset("distant_storm")
	_check("detached storm appearance installs", Atmosphere.configure_appearance(selection, [0.0, 0.0, 0.0], 0.0))
	var owner := Node3D.new()
	var world: Dictionary = _build_empty_world(owner)
	var bank := owner.get_node("StormBank") as StormBank
	var environment: Environment = world.environment
	_check("detached World initializes all storm colors before attachment", _material_colors_match(bank, environment))
	var fog: Variant = bank._rain_material.get_shader_parameter("haze_density")
	_check("detached World initializes storm fog before attachment",
		(fog is float or fog is int) and is_equal_approx(float(fog), environment.fog_density * 0.35))
	var detached_position := bank.position
	var viewport := SubViewport.new()
	root.add_child(viewport)
	viewport.add_child(owner)
	var camera := Camera3D.new()
	owner.add_child(camera)
	camera.position = Vector3(100000.0, 300.0, -100000.0)
	camera.make_current()
	WorldBuilder.update(environment, 0.0)
	var attached_position := bank.position
	_check("attached storm selects the new viewport camera's periodic copy", attached_position != detached_position)
	_check("attachment preserves initialized storm colors", _material_colors_match(bank, environment))
	viewport.remove_child(owner)
	WorldBuilder.refresh_weather_appearance(environment, 1.0)
	_check("detaching a retained World restores the camera-free copy", bank.position == detached_position)
	_check("detached retained World still updates materials", _material_colors_match(bank, environment))
	owner.free()
	viewport.queue_free()
	await process_frame


func _test_scene_isolation_and_reconfiguration() -> void:
	var storm_config: Dictionary = SkyConfig.for_preset("distant_storm")
	storm_config.seed = 1253
	_check("storm appearance installs", Atmosphere.configure_appearance(storm_config, [0.0, 0.0, 0.0], 0.0))
	var first_owner := Node3D.new()
	root.add_child(first_owner)
	var first_world: Dictionary = _build_empty_world(first_owner)
	var first_environment: Environment = first_world.environment
	var first_star_material: ShaderMaterial = _attach_test_star_scene(first_owner, first_environment)
	WorldBuilder.refresh_weather_appearance(first_environment, 0.0)
	var first_snapshot: Dictionary = WorldBuilder.weather_snapshot(first_environment)
	_check("production World exposes a visible storm bank", first_snapshot.get("enabled", false)
		and first_snapshot.get("puff_count", 0) == 30 and first_snapshot.get("rain_count", 0) == 3)
	_check("visible storm draws its own star field behind the cloud alpha", first_star_material.render_priority == -1)

	var second_config: Dictionary = storm_config.duplicate(true)
	second_config.seed = 2871
	_check("second storm appearance installs", Atmosphere.configure_appearance(second_config, [0.0, 0.0, 0.0], 0.0))
	var second_owner := Node3D.new()
	root.add_child(second_owner)
	var second_world: Dictionary = _build_empty_world(second_owner)
	var second_star_material: ShaderMaterial = _attach_test_star_scene(second_owner, second_world.environment)
	WorldBuilder.refresh_weather_appearance(second_world.environment, 0.0)
	var second_snapshot: Dictionary = WorldBuilder.weather_snapshot(second_world.environment)
	_check("a second World owns independent seeded formation geometry",
		second_snapshot.get("enabled", false) and first_snapshot.puff_centers != second_snapshot.puff_centers)
	_check("the first World remains unchanged when a second is built",
		WorldBuilder.weather_snapshot(first_environment).puff_centers == first_snapshot.puff_centers)
	_check("both scene-local storm star materials receive the storm priority",
		first_star_material.render_priority == -1 and second_star_material.render_priority == -1)

	var clear_config: Dictionary = SkyConfig.for_preset("clear")
	_check("clear appearance installs", Atmosphere.configure_appearance(clear_config, [0.0, 0.0, 0.0], 0.0))
	var clear_owner := Node3D.new()
	root.add_child(clear_owner)
	var clear_world: Dictionary = _build_empty_world(clear_owner)
	var clear_star_material: ShaderMaterial = _attach_test_star_scene(clear_owner, clear_world.environment)
	WorldBuilder.refresh_weather_appearance(clear_world.environment, 0.0)
	var clear_snapshot: Dictionary = WorldBuilder.weather_snapshot(clear_world.environment)
	_check("clear World creates no storm geometry", not clear_snapshot.get("enabled", true)
		and clear_snapshot.get("puff_count", -1) == 0 and clear_snapshot.get("rain_count", -1) == 0)
	_check("clear World does not mutate the retained storm World",
		WorldBuilder.weather_snapshot(first_environment).puff_centers == first_snapshot.puff_centers)
	_check("clear restores normal star priority without changing either storm scene",
		clear_star_material.render_priority == 0 and first_star_material.render_priority == -1
		and second_star_material.render_priority == -1)

	WorldBuilder.refresh_weather_appearance(first_environment, 2.0)
	_check("refreshing a retained World clears old storm geometry", not WorldBuilder.weather_snapshot(first_environment).get("enabled", true))
	_check("clearing one retained scene changes only its own star material",
		first_star_material.render_priority == 0 and second_star_material.render_priority == -1)
	_check("storm appearance can be restored to a retained World",
		Atmosphere.configure_appearance(storm_config, [0.0, 0.0, 0.0], 0.0))
	WorldBuilder.refresh_weather_appearance(first_environment, 2.0)
	var restored_snapshot: Dictionary = WorldBuilder.weather_snapshot(first_environment)
	_check("restored World rebuilds a bounded storm formation", restored_snapshot.get("enabled", false)
		and restored_snapshot.get("puff_count", 0) == 30 and restored_snapshot.get("rain_count", 0) == 3)
	_check("restoring the storm restores only that scene's star priority",
		first_star_material.render_priority == -1 and second_star_material.render_priority == -1
		and clear_star_material.render_priority == 0)

	second_owner.queue_free()
	clear_owner.queue_free()
	await process_frame
	_check("freeing other World roots leaves the retained bank alive",
		is_instance_valid(first_owner) and WorldBuilder.weather_snapshot(first_environment).get("enabled", false))
	first_owner.queue_free()
	await process_frame


func _test_seeded_geometry_and_rng() -> void:
	var checked: Dictionary = SkyConfig.validate(SkyConfig.for_preset("distant_storm"))
	var profile: Dictionary = checked.profile
	var first := StormBank.new()
	root.add_child(first)
	first.configure(profile, 147)
	var first_centers: Array = first.snapshot().puff_centers.duplicate(true)
	var same_seed := StormBank.new()
	root.add_child(same_seed)
	same_seed.configure(profile, 147)
	_check("same visual seed reproduces all storm-lobe centers", first_centers == same_seed.snapshot().puff_centers)

	seed(712367)
	var expected_rng := randi()
	seed(712367)
	var isolated := StormBank.new()
	root.add_child(isolated)
	isolated.configure(profile, 701)
	var observed_rng := randi()
	_check("storm geometry does not advance the global RNG", observed_rng == expected_rng)
	_check("storm reconfiguration remains capped at 30 puffs and 3 rain sheets",
		isolated.get_child_count() == 33 and isolated.snapshot().puff_count == 30 and isolated.snapshot().rain_count == 3)
	var clear_profile: Dictionary = SkyConfig.validate(SkyConfig.for_preset("clear")).profile
	isolated.configure(clear_profile, 701)
	_check("switching a bank to clear frees its old geometry", not isolated.visible and isolated.get_child_count() == 0)
	isolated.queue_free()
	first.queue_free()
	same_seed.queue_free()
	await process_frame


func _test_advection_and_rebase() -> void:
	var selection: Dictionary = SkyConfig.for_preset("distant_storm")
	var checked: Dictionary = SkyConfig.validate(selection)
	var profile: Dictionary = checked.profile
	var resolved: Dictionary = SkyAppearance.resolve(profile, selection)
	_check("bank transport has an advection layer", not resolved.cloud_layers.is_empty())
	if resolved.cloud_layers.is_empty():
		return
	var bank := StormBank.new()
	root.add_child(bank)
	bank.configure(profile, int(selection.seed))
	_check("storm appearance installs for transport test", Atmosphere.configure_appearance(selection, [0.0, 0.0, 0.0], 0.0))
	var environment: Environment = Atmosphere.environment()
	var calm_state: Dictionary = _transport(selection, resolved.cloud_layers, [0.0, 0.0, 0.0])
	var calm_offset: Vector2 = CloudTransport.layer_offset(calm_state, 0, 1.0)
	_check("calm wind keeps the initial cloud phase", calm_offset == Vector2.ZERO)
	_test_exposure_independent_materials(bank, resolved.cloud_layers, calm_offset)
	bank.update_visual(_snapshot(resolved.cloud_layers, calm_offset), environment, null, 1.0)
	var calm_center := Vector2(bank.position.x, bank.position.z)
	var camera := Camera3D.new()
	camera.current = true
	root.add_child(camera)
	camera.position = Vector3(500.0, 200.0, -700.0)
	bank.update_visual(_snapshot(resolved.cloud_layers, calm_offset), environment, null, 10.0)
	_check("camera movement does not move the world-anchored bank",
		Vector2(bank.position.x, bank.position.z).is_equal_approx(calm_center))
	camera.position = Vector3(10000.0, 300.0, -10000.0)
	var prewrap := Vector2(63.999, 63.999)
	bank.update_visual(_snapshot(resolved.cloud_layers, prewrap), environment, null, 11.0)
	var remote_pre_wrap := Vector2(bank.position.x, bank.position.z)
	var camera_is_displaced: bool = camera.global_position.distance_to(bank.global_position) >= 10000.0
	bank.update_visual(_snapshot(resolved.cloud_layers, Vector2.ZERO), environment, null, 12.0)
	var remote_post_wrap := Vector2(bank.position.x, bank.position.z)
	_check("a remote camera sees no storm jump when cloud phase wraps",
		camera_is_displaced and remote_pre_wrap.distance_to(remote_post_wrap) < 2.0)

	var north_state: Dictionary = _transport(selection, resolved.cloud_layers, [10.0, 0.0, 0.0])
	var north_offset: Vector2 = CloudTransport.layer_offset(north_state, 0, 1.0)
	_check("northward wind advances the noise offset northward", north_offset.y > 0.0 and is_zero_approx(north_offset.x))
	bank.update_visual(_snapshot(resolved.cloud_layers, north_offset), environment, null, 1.0)
	_check("northward wind advects the geometry northward", bank.position.z < calm_center.y)

	var east_state: Dictionary = _transport(selection, resolved.cloud_layers, [0.0, 10.0, 0.0])
	var east_offset: Vector2 = CloudTransport.layer_offset(east_state, 0, 1.0)
	_check("eastward wind reverses the wrapped texture X offset",
		float(east_state.layers[0].velocity_cells_s[0]) < 0.0 and east_offset.x > 63.0 and is_zero_approx(east_offset.y))
	bank.update_visual(_snapshot(resolved.cloud_layers, east_offset), environment, null, 1.0)
	_check("eastward wind advects the geometry eastward", bank.position.x > calm_center.x)

	var moving_state: Dictionary = _transport(selection, resolved.cloud_layers, [8.0, -3.0, 0.0])
	var before_rebase: Vector2 = CloudTransport.layer_offset(moving_state, 0, 123456.0)
	var rebased: Dictionary = CloudTransport.rebase(moving_state, 123456.0)
	var after_rebase: Vector2 = CloudTransport.layer_offset(rebased, 0, 123456.0)
	_check("cloud checkpoint rebase preserves advection phase", before_rebase.is_equal_approx(after_rebase))
	bank.update_visual(_snapshot(resolved.cloud_layers, before_rebase), environment, null, 123456.0)
	var bank_before_rebase := Vector2(bank.position.x, bank.position.z)
	bank.update_visual(_snapshot(resolved.cloud_layers, after_rebase), environment, null, 123456.0)
	_check("checkpoint rebase keeps the storm position continuous",
		Vector2(bank.position.x, bank.position.z).is_equal_approx(bank_before_rebase))

	camera.queue_free()
	bank.queue_free()
	await process_frame


func _test_exposure_independent_materials(bank: StormBank, layers: Array, offset: Vector2) -> void:
	var scene := _snapshot(layers, offset)
	var day_environment: Environment = Atmosphere.environment()
	day_environment.tonemap_exposure = 1.0
	var day_sky := day_environment.sky.sky_material as ShaderMaterial
	day_sky.set_shader_parameter("cloud_lin", Vector3(0.72, 0.80, 0.92))
	day_sky.set_shader_parameter("haze_lin", Vector3(0.48, 0.61, 0.73))
	bank.update_visual(scene, day_environment, null, 1.0)
	_check("day bank material copies scene-linear sky colors without exposure scaling",
		_material_colors_match(bank, day_environment))

	var night_environment: Environment = Atmosphere.environment()
	night_environment.tonemap_exposure = 0.12
	var night_sky := night_environment.sky.sky_material as ShaderMaterial
	night_sky.set_shader_parameter("cloud_lin", Vector3(0.09, 0.12, 0.19))
	night_sky.set_shader_parameter("haze_lin", Vector3(0.05, 0.08, 0.14))
	bank.update_visual(scene, night_environment, null, 1.0)
	_check("night bank material copies scene-linear sky colors without exposure scaling",
		_material_colors_match(bank, night_environment))


func _test_material_refresh() -> void:
	var selection: Dictionary = SkyConfig.for_preset("distant_storm")
	var profile: Dictionary = SkyConfig.validate(selection).profile
	var resolved: Dictionary = SkyAppearance.resolve(profile, selection)
	var scene := _snapshot(resolved.cloud_layers, Vector2.ZERO)
	var environment := Atmosphere.environment()
	var bank := StormBank.new()
	bank.configure(profile, 147)
	bank.update_visual(scene, environment, null, 1.0)
	bank.update_visual(scene, environment, null, 2.0)
	_check("unchanged material lighting still advances the visual clock", bank.snapshot().clock_s == 2.0)
	scene.tower = {storm_sun = Vector3(1, 0, 0), sun_high = Vector3(0.8, 0.7, 0.6)}
	bank.update_visual(scene, environment, null, 2.5)
	_check("a sun from one side reaches the tower and the air in front of its rain", bank._materials[0].get_shader_parameter("relit") == 1.0
		and bank._materials[1].get_shader_parameter("sun_high") == Vector3(0.8, 0.7, 0.6) and bank._rain_material.get_shader_parameter("relit") == 1.0
		and bank._materials[0].get_shader_parameter("bank_centre") == bank.position + Vector3(0.0, 3825.0, 0.0))
	scene.erase("tower")
	bank.update_visual(scene, environment, null, 2.6)
	_check("without it the tower goes back to flat light", bank._materials[0].get_shader_parameter("relit") == 0.0)
	environment.fog_density = 0.007
	bank.update_visual(scene, environment, null, 3.0)
	var fog_matches := true
	for material: ShaderMaterial in bank._materials + [bank._rain_material]:
		fog_matches = fog_matches and is_equal_approx(float(material.get_shader_parameter("haze_density")), 0.007 * 0.35)
	_check("fog-only edits reach every cloud and rain material", fog_matches)
	var event := {"event_id": "first", "source_world": [10.0, 20.0, 30.0]}
	bank.apply_flash(event, 0.5, 1.0)
	_check("flash reaches cloud and rain uniforms", _flash_matches(bank, Vector3(10, 20, 30), 0.425))
	event.event_id = "second"
	bank.apply_flash(event, 0.5, 1.0)
	_check("equal flash uniforms retain the latest event metadata", bank.snapshot().flash.event_id == "second")
	bank.apply_flash(event, 0.5, 2.0)
	_check("same flash responds to exposure changes", _flash_matches(bank, Vector3(10, 20, 30), 0.2125))
	event.source_world = [40.0, 50.0, 60.0]
	bank.apply_flash(event, 0.5, 2.0)
	_check("same flash radiance responds to source movement", _flash_matches(bank, Vector3(40, 50, 60), 0.2125))
	bank.apply_flash(event, 0.0, 2.0)
	_check("zero-level event retains its source and clears radiance", _flash_matches(bank, Vector3(40, 50, 60), 0.0))
	bank.apply_flash({}, 0.0, 1.0)
	bank.apply_flash({}, 0.0, 1.0)
	_check("repeated empty clears reset every flash uniform", _flash_matches(bank, Vector3.ZERO, 0.0))
	bank.apply_flash(event, 0.5, 2.0)
	bank.configure(profile, 148)
	bank.update_visual(scene, environment, null, 4.0)
	bank.apply_flash(event, 0.5, 2.0)
	_check("recreated materials initialize unchanged colors and fog",
		_material_colors_match(bank, environment)
		and is_equal_approx(float(bank._rain_material.get_shader_parameter("haze_density")), 0.007 * 0.35))
	_check("recreated materials initialize unchanged flash values", _flash_matches(bank, Vector3(40, 50, 60), 0.2125))
	bank.free()


func _flash_matches(bank: StormBank, source: Vector3, radiance: float) -> bool:
	for material: ShaderMaterial in bank._materials:
		if material.get_shader_parameter("flash_source") != source \
				or not is_equal_approx(float(material.get_shader_parameter("flash_radiance")), radiance):
			return false
	return bank._rain_material.get_shader_parameter("flash_source") == source \
		and is_equal_approx(float(bank._rain_material.get_shader_parameter("flash_radiance")), radiance * 0.16)


func _material_colors_match(bank: StormBank, environment: Environment) -> bool:
	var sky := environment.sky.sky_material as ShaderMaterial
	var cloud_expected: Vector3 = sky.get_shader_parameter("cloud_lin")
	var haze_expected: Vector3 = sky.get_shader_parameter("haze_lin")
	for material: ShaderMaterial in bank._materials:
		var cloud_actual: Variant = material.get_shader_parameter("cloud_lin")
		var haze_actual: Variant = material.get_shader_parameter("haze_lin")
		if not cloud_actual is Vector3 or not haze_actual is Vector3:
			return false
		if not cloud_actual.is_equal_approx(cloud_expected) or not haze_actual.is_equal_approx(haze_expected):
			return false
	var rain_cloud: Vector3 = bank._rain_material.get_shader_parameter("rain_lin")
	var rain_haze: Vector3 = bank._rain_material.get_shader_parameter("haze_lin")
	return rain_cloud.is_equal_approx(cloud_expected * 0.28) and rain_haze.is_equal_approx(haze_expected)


func _transport(selection: Dictionary, layers: Array, wind: Array) -> Dictionary:
	return CloudTransport.build(selection, layers, wind, 0.0, 1.0, Vector2.ZERO, [Vector2.ZERO])


func _snapshot(layers: Array, offset: Vector2) -> Dictionary:
	var visible_layers: Array = []
	for item: Dictionary in layers:
		var copy: Dictionary = item.duplicate(true)
		copy.offset = offset
		visible_layers.append(copy)
	return {"cloud_layers": visible_layers}


func _build_empty_world(owner: Node3D) -> Dictionary:
	return WorldBuilder.build(owner, {}, Callable(self, "_empty_field"), {"time_of_day": false}, {},
		{"field_lighting": "off", "campfire": false})


func _attach_test_star_scene(owner: Node3D, environment: Environment) -> ShaderMaterial:
	var stars_root := Node3D.new()
	stars_root.name = "Stars"
	var field := MultiMeshInstance3D.new()
	field.name = "StarField"
	var material := ShaderMaterial.new()
	material.shader = load("res://render/world/stars.gdshader")
	var quad := QuadMesh.new()
	quad.material = material
	var multimesh := MultiMesh.new()
	multimesh.mesh = quad
	multimesh.instance_count = 1
	field.multimesh = multimesh
	stars_root.add_child(field)
	owner.add_child(stars_root)
	environment.set_meta("fw_star_field", weakref(stars_root))
	return material


func _empty_field() -> void:
	pass


func _check(label: String, passed: bool) -> void:
	_checks += 1
	if not passed:
		_failures += 1
		printerr("FAIL %s" % label)

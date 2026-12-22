extends SceneTree

const GroundSceneLights := preload("res://render/lighting/scene_light_policy.gd")
const Exposure := preload("res://render/world/exposure.gd")

const Model := preload("res://vehicles/ground/mt8_model.gd")
const MODEL_SOURCE := "res://assets/vehicles/mt8-bisonte/MT8_Bisonte.glb"
const SMOKE_SOURCE := "res://assets/crash/smoke.png"

var failures := 0
var checks := 0
var road_surface := "rc_dirt"
var sampled_north := PackedFloat64Array()
var sampled_east := PackedFloat64Array()


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: " + label)


func _run() -> void:
	var model_hash_before := FileAccess.get_sha256(MODEL_SOURCE)
	var smoke_hash_before := FileAccess.get_sha256(SMOKE_SOURCE)
	var world := Node3D.new()
	root.add_child(world)
	var visual := Model.build()
	check(visual.get("ok", false), "bundled Bisonte model builds")
	if not visual.get("ok", false):
		printerr(str(visual.get("error", "model build failed")))
		quit(1)
		return
	world.add_child(visual.root)
	await process_frame
	var body := visual.nodes.get("Body") as MeshInstance3D
	check(body != null and body.mesh != null, "Body binding is a source mesh")
	if body == null or body.mesh == null:
		quit(1)
		return
	var body_mesh_before := body.mesh
	var body_override_before := body.material_override
	var body_visible_before := body.visible
	var body_materials_before: Array[Material] = []
	for surface in body.mesh.get_surface_count():
		body_materials_before.append(body.get_active_material(surface))
	var wheel_meshes: Array[MeshInstance3D] = []
	var wheel_meshes_before: Array[Mesh] = []
	var wheel_overrides_before: Array[Material] = []
	for corner in ["FL", "FR", "RL", "RR"]:
		var wheel := visual.nodes.get(corner + "_WheelMesh") as MeshInstance3D
		check(wheel != null and wheel.mesh != null, corner + " tire binding is a source mesh")
		if wheel == null:
			quit(1)
			return
		wheel_meshes.append(wheel)
		wheel_meshes_before.append(wheel.mesh)
		wheel_overrides_before.append(wheel.material_override)
	var effects_script := load("res://vehicles/ground/ground_effects.gd") as Script
	check(effects_script != null, "effects script loads")
	if effects_script == null:
		quit(1)
		return
	var effects: Variant = effects_script.new()
	world.add_child(effects)
	check(effects.prepare(visual, world), "effects prepare from model bindings")
	var prepared: Dictionary = effects.diagnostic_snapshot()
	check(prepared.get("particle_emitter_count", 0) == 4, "one bounded emitter per tire")
	check(prepared.get("particle_budget_total", 999) == 96, "dust budget capped at 96 particles")
	var dust_quad := effects._emitters[0].mesh as QuadMesh
	check(dust_quad != null and dust_quad.material is StandardMaterial3D
		and (dust_quad.material as StandardMaterial3D).vertex_color_use_as_albedo
		and (dust_quad.material as StandardMaterial3D).shading_mode == BaseMaterial3D.SHADING_MODE_PER_PIXEL,
		"particle vertex tint and opacity affect the dust material")
	check(prepared.get("headlights_enabled", false), "two projected headlights prepared")
	check(body.material_overlay == null, "clean body skips the transparent pass")
	check(effects._headlight_lights.size() == 2, "headlights use two projected lights")
	var roof_cells := {}
	var projectors := {}
	for surface in body.mesh.get_surface_count():
		if body.get_active_material(surface) != effects._headlight_materials[0]:
			continue
		var lenses: PackedVector3Array = body.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
		for vertex in lenses:
			if vertex.y > 0.225:
				# The cell centres are one half pitch either side of the centreline.
				roof_cells[floori(vertex.x / 0.015)] = true
			elif vertex.z < -0.290:
				projectors[signf(vertex.x)] = true
	check(roof_cells.size() == 12 and projectors.size() == 2,
		"the roof bar and both front clusters share the switched headlight material")
	check(effects._tail_materials.size() == 1 and effects._reverse_materials.size() == 1
		and effects._tail_materials[0].emission_enabled and effects._reverse_materials[0].emission_enabled
		and effects._lamp_mount.find_children("*", "MeshInstance3D", true, false).is_empty(),
		"paired rear optics use the imported shell and share a private material per circuit")
	for wheel: MeshInstance3D in wheel_meshes:
		check(wheel.material_overlay == null, "clean tire skips the transparent pass")
	for light: SpotLight3D in effects._headlight_lights:
		check(not light.shadow_enabled, "headlight shadows stay disabled")
		var direction := -light.basis.z
		check(light.position.x * direction.x > 0.0 and direction.y < 0.0 and direction.z < -0.9
			and light.distance_fade_enabled and light.light_bake_mode == Light3D.BAKE_DISABLED,
			"MT8 low beams illuminate their own shoulders with finite fade and no baking")
	var road := Callable(self, "_sample_road")
	var telemetry := _telemetry(PackedByteArray([1, 1, 1, 1]), PackedFloat64Array([0.6, 0.6, 0.6, 0.6]), 6.0)
	effects.update_render(1.0, telemetry, {"brake": 0.0, "reverse": false}, road, false, 0.0)
	check(body.material_overlay is ShaderMaterial, "first dirt binds the body grime above the source livery")
	for wheel: MeshInstance3D in wheel_meshes:
		check(wheel.material_overlay is ShaderMaterial, "tire grime uses a material overlay")
		var wheel_overlay := wheel.material_overlay as ShaderMaterial
		check(float(wheel_overlay.get_shader_parameter("dirt_band_bottom")) > wheel.get_aabb().end.y,
			"tire grime band covers the full local mesh height")
	var dirty_run: Dictionary = effects.diagnostic_snapshot()
	check(dirty_run.dust_active_wheels == 4, "grounded dirt tires emit dust")
	check(float(dirty_run.grime_amount) > 0.0 and float(dirty_run.grime_amount) < 0.02, "grime accrual clamps render elapsed to 0.1 seconds")
	check(sampled_north.size() == 4 and sampled_east.size() == 4, "road sampled once at each actual tire location")
	if sampled_north.size() == 4:
		for i in 4:
			check(is_equal_approx(sampled_north[i], -wheel_meshes[i].global_position.z), "road sample maps render z to NED north")
			check(is_equal_approx(sampled_east[i], wheel_meshes[i].global_position.x), "road sample maps render x to NED east")
			check(is_equal_approx(effects._emitters[i].global_position.y, 0.018), "dust originates at sampled tire bottom")
			check(not effects._emitters[i].local_coords, "emitted puffs remain in world coordinates")
	check(effects._emitters[0].color.a > 0.0 and effects._emitters[0].color.a <= 0.8, "moving tire dust has bounded translucent opacity")
	var paused_grime := float(dirty_run.grime_amount)
	effects.update_render(0.1, telemetry, {"brake": 0.0, "reverse": false}, road, true, 0.0)
	var paused_run: Dictionary = effects.diagnostic_snapshot()
	check(paused_run.dust_active_wheels == 0, "pause stops dust emission")
	check(is_equal_approx(float(paused_run.grime_amount), paused_grime), "pause freezes grime in simulation time")
	for emitter: CPUParticles3D in effects._emitters:
		check(emitter.speed_scale == 0.0 and not emitter.emitting, "pause freezes existing particle motion")
	road_surface = "asphalt"
	effects.update_render(0.05, telemetry, {"brake": 0.0, "reverse": false}, road, false, 0.0)
	check(effects.diagnostic_snapshot().dust_active_wheels == 0, "asphalt produces no tire dust")
	road_surface = "rough_grass"
	effects.update_render(0.05, telemetry, {}, road, false, 0.0)
	check(effects.diagnostic_snapshot().dust_active_wheels == 4, "grounded grass tires produce dust at road speed")
	effects.update_render(0.05, _telemetry(PackedByteArray([0, 0, 0, 0]), PackedFloat64Array([2.0, 2.0, 2.0, 2.0]), 8.0), {}, road, false, 0.0)
	check(effects.diagnostic_snapshot().dust_active_wheels == 0, "airborne wheels produce no dust")
	road_surface = "gravel"
	effects.update_render(0.05, _telemetry(PackedByteArray([1, 1, 1, 1]), PackedFloat64Array([0.0, 0.0, 0.0, 0.0]), 0.0), {}, road, false, 0.0)
	check(effects.diagnostic_snapshot().dust_active_wheels == 0, "stationary tires without slip produce no dust")
	effects.update_render(0.05, _telemetry(PackedByteArray([1, 1, 1, 1]), PackedFloat64Array([0.8, 0.8, 0.8, 0.8]), 0.0), {}, road, false, 0.0)
	check(effects.diagnostic_snapshot().dust_active_wheels == 4, "gravel tire slip produces dust at zero chassis speed")
	road_surface = "mown"
	effects.update_render(0.05, telemetry, {"brake": 1.0, "reverse": false}, road, false, 0.0)
	for i in 2:
		var brake_beam: SpotLight3D = effects._brake_beams[i]
		var reverse_beam: SpotLight3D = effects._reverse_beams[i]
		var axis := -brake_beam.global_basis.z.normalized()
		check(axis.dot(Vector3.BACK) > 0.9 and axis.y < 0.0 and brake_beam.spot_range < 2.0
			and not brake_beam.shadow_enabled and brake_beam.distance_fade_enabled,
			"MT8 brake spill points aft and down within a finite local budget")
		check(brake_beam.is_visible_in_tree() and brake_beam.light_energy > 0.0 and brake_beam.light_color.r > 0.9
			and brake_beam.light_color.g < 0.05 and not reverse_beam.visible and reverse_beam.light_energy == 0.0,
			"both brake apertures emit red and both reverse emitters stay dark")
	var saved_light_level := GroundSceneLights.level
	GroundSceneLights.level = 1
	GroundSceneLights.revision += 1
	effects.update_render(0.05, telemetry, {"brake": 1.0}, road, false, 0.0)
	check(not effects._brake_beams[0].visible and effects._tail_materials[0].emission_energy_multiplier > 2.0,
		"Essential keeps the MT8 brake lens and withdraws its rear spill")
	GroundSceneLights.level = saved_light_level
	GroundSceneLights.revision += 1
	effects.update_render(0.05, telemetry, {"brake": 1.0}, road, false, 0.0)
	var day_dust_color: Color = effects._emitters[0].color
	var day_lights: Dictionary = effects.diagnostic_snapshot()
	check(day_lights.brake_lights and not day_lights.reverse_lights
		and effects._tail_materials[0].albedo_color == effects._tail_lens_colors[0]
		and is_equal_approx(effects._tail_materials[0].emission_energy_multiplier, 2.1),
		"braking lights restore their red lens color and emission")
	check(is_equal_approx(float(day_lights.headlight_energy), 100.0 / 100000.0)
		and effects._headlight_materials[0].albedo_color == effects._headlight_lens_colors[0]
		and is_equal_approx(effects._headlight_materials[0].emission_energy_multiplier, 1.9),
		"daylight headlights retain their powered lens color and output")
	check(effects._reverse_materials[0].albedo_color == effects._reverse_lens_colors[0] * 0.10
		and is_equal_approx(effects._reverse_materials[0].emission_energy_multiplier, 0.0),
		"inactive reverse lenses are visibly dim")
	effects.update_render(0.05, telemetry, {"brake": 0.0, "reverse": true}, road, false, 1.0)
	var night_lights: Dictionary = effects.diagnostic_snapshot()
	var night_dust_color: Color = effects._emitters[0].color
	check(not night_lights.brake_lights and night_lights.reverse_lights
		and effects._reverse_materials[0].albedo_color == effects._reverse_lens_colors[0]
		and is_equal_approx(effects._reverse_materials[0].emission_energy_multiplier, 1.25),
		"reverse control restores the pale lens color and emission")
	check(is_equal_approx(float(night_lights.headlight_energy), float(day_lights.headlight_energy))
		and effects._headlight_materials[0].albedo_color == effects._headlight_lens_colors[0]
		and is_equal_approx(effects._headlight_materials[0].emission_energy_multiplier, 1.9)
		and effects._tail_materials[0].albedo_color == effects._tail_lens_colors[0] * 0.14
		and effects._tail_materials[0].emission.r > 0.95
		and effects._tail_materials[0].emission_energy_multiplier > 0.5
		and effects._tail_materials[0].emission_energy_multiplier < 0.7,
		"night headlights retain their output while brake lenses dim")
	# LGT-02: the beam is a real lamp and ignores the eye; the lens keeps its level on screen; the cue cannot clip.
	# Standard converts emission from sRGB, so compare the light that leaves the lens, not the material value.
	var encoded := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var lens_light := func(material: StandardMaterial3D) -> float:
		return Exposure.from_engine(material.emission_energy_multiplier) if encoded else material.emission_energy_multiplier
	var lens_day: float = lens_light.call(effects._headlight_materials[0]) * Exposure.last
	for light: float in [1e-7, 1e-4, 0.02, 1.0, 5.0]:
		check(absf(Exposure.from_engine(Exposure.to_engine(light)) / light - 1.0) < 0.001, "the emission curve inverts at %.7f" % light)
	var saved_exposure := Exposure.last
	for night_exposure: float in [37.0, 6800.0, 90000.0]:
		Exposure.set_value(night_exposure)
		effects.update_render(0.0, telemetry, {"brake": 0.0, "reverse": true}, road, false, 1.0)
		var adapted: Dictionary = effects.diagnostic_snapshot()
		check(is_equal_approx(float(adapted.headlight_energy), float(day_lights.headlight_energy))
			and is_equal_approx(effects._reverse_beams[0].light_energy, 10.0 / 100000.0),
			"beams keep their candela at exposure %.0f" % night_exposure)
		check(absf(lens_light.call(effects._headlight_materials[0]) * night_exposure / lens_day - 1.0) < 0.03
			and effects._headlight_materials[0].emission_energy_multiplier > effects._reverse_materials[0].emission_energy_multiplier
			and effects._reverse_materials[0].emission_energy_multiplier > effects._tail_materials[0].emission_energy_multiplier,
			"lenses keep their level and order on screen at exposure %.0f" % night_exposure)
		check(effects._night_fill.light_energy * night_exposure < 0.3, "the night cue stays faint at exposure %.0f" % night_exposure)
	Exposure.set_value(saved_exposure)
	effects.update_render(0.0, telemetry, {"brake": 0.0, "reverse": true}, road, false, 1.0)
	check(night_dust_color.is_equal_approx(day_dust_color),
		"dust density and pigment follow accepted slip independently of ambient light")
	effects.headlights_enabled = false
	effects.update_render(0.05, telemetry, {"brake": 0.0, "reverse": true}, road, false, 1.0)
	var lights_off: Dictionary = effects.diagnostic_snapshot()
	check(not lights_off.headlights_enabled and lights_off.headlight_energy == 0.0
		and effects._headlight_materials[0].albedo_color == effects._headlight_lens_colors[0] * 0.12
		and is_equal_approx(effects._headlight_materials[0].emission_energy_multiplier, 0.0),
		"headlight toggle darkens both lens albedo and emission")
	check(lights_off.reverse_lights
		and effects._reverse_materials[0].albedo_color == effects._reverse_lens_colors[0]
		and is_equal_approx(effects._reverse_materials[0].emission_energy_multiplier, 1.25),
		"reverse lamp remains lit with headlights off")
	for i in 2:
		var reverse_beam: SpotLight3D = effects._reverse_beams[i]
		check(reverse_beam.visible and reverse_beam.light_energy > 0.0
			and reverse_beam.light_color.r > 0.75 and reverse_beam.light_color.b > 0.9
			and not effects._brake_beams[i].visible, "independent white reverse spill without running or brake light")
	body.hide()
	check(not effects._reverse_beams[0].is_visible_in_tree() and not effects._lamp_mount.is_visible_in_tree(),
		"removing the shell removes its lenses and receivers' illumination")
	body.show()
	effects.headlights_enabled = true
	effects.update_render(0.05, telemetry, {"brake": 0.0, "reverse": false}, road, false, 0.0)
	check(effects._headlight_materials[0].albedo_color == effects._headlight_lens_colors[0]
		and is_equal_approx(effects._headlight_materials[0].emission_energy_multiplier, 1.9)
		and effects._emitters[0].color.r > effects._emitters[0].color.b
		and is_equal_approx(effects._emitters[0].color.a, night_dust_color.a),
		"daylight retains powered headlight color and equal-slip dust density")
	effects.reset()
	var reset_state: Dictionary = effects.diagnostic_snapshot()
	check(is_equal_approx(float(reset_state.grime_amount), 0.0), "reset clears accumulated grime")
	check(reset_state.dust_active_wheels == 0, "reset clears dust activity")
	check(not reset_state.brake_lights and not reset_state.reverse_lights, "reset clears brake and reverse signals")
	check(body.visible == body_visible_before, "reset preserves model visibility")
	check(body.mesh == body_mesh_before and body.material_override == body_override_before, "body livery mesh and override remain unchanged")
	check(body.material_overlay == null, "reset removes body grime overlay")
	for surface in body.mesh.get_surface_count():
		var source: Material = body_materials_before[surface]
		if source.resource_name in ["MT8_Light_White", "MT8_Light_Amber", "MT8_Light_Stop", "MT8_Light_Reverse"]:
			check(body.mesh.surface_get_material(surface) == source and body.get_active_material(surface) != source,
				"only the instance controls the imported " + source.resource_name)
		else:
			check(body.get_active_material(surface) == source, "body paint surface material remains unchanged")
	for i in 4:
		check(wheel_meshes[i].mesh == wheel_meshes_before[i], "tire source mesh remains unchanged")
		check(wheel_meshes[i].material_override == wheel_overrides_before[i], "tire livery override remains unchanged")
		check(wheel_meshes[i].material_overlay == null, "reset removes tire grime overlay")
	check(FileAccess.get_sha256(MODEL_SOURCE) == model_hash_before, "bundled model source bytes remain unchanged")
	check(FileAccess.get_sha256(SMOKE_SOURCE) == smoke_hash_before, "bundled smoke texture bytes remain unchanged")
	if DisplayServer.get_name() != "headless":
		await _check_rear_receivers(world, effects, body)
	print("RCV ground effects: %d checks, %d failures" % [checks, failures])
	world.free()
	quit(1 if failures else 0)


## Off-camera apertures illuminate adjacent diffuse gray and production MT8 paint at the same distance.
func _check_rear_receivers(world: Node3D, effects: Node3D, body: MeshInstance3D) -> void:
	root.size = Vector2i(1920, 1080)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color.BLACK
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_energy = 0.0
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.glow_enabled = false
	var lighting := WorldEnvironment.new()
	lighting.environment = environment
	world.add_child(lighting)
	var gray := StandardMaterial3D.new()
	gray.albedo_color = Color(0.5, 0.5, 0.5)
	gray.roughness = 1.0
	var paint: Material
	for slot in body.mesh.get_surface_count():
		var source := body.get_active_material(slot)
		if source.resource_name == "MT8_Paint_Orange":
			paint = source
			break
	check(paint != null, "factory orange receiver uses the production shell material")
	var target := Vector3(0, 0, 0.54)
	for side in [-1, 1]:
		var card := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2(0.09, 0.12)
		card.mesh = plane
		card.material_override = gray if side < 0 else paint
		card.position = target + Vector3(side * 0.05, 0.0, 0.0)
		world.add_child(card)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = 0.12
	camera.near = 0.01
	world.add_child(camera)
	camera.look_at_from_position(target + Vector3.UP, target, Vector3.FORWARD)
	camera.current = true
	effects.headlights_enabled = false
	var samples: Array[Array] = []
	for controls: Dictionary in [{}, {"brake": 1.0}, {"reverse": true}, {}]:
		effects.update_render(0.0, {}, controls, Callable(), true, 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if image == null or image.get_size() != Vector2i(1920, 1080):
			check(false, "receiver sample requires a 1920×1080 rendered image")
			return
		var pair := []
		for side in [-1, 1]:
			pair.append(_receiver_patch(image, camera, target + Vector3(side * 0.05, 0.0, 0.0)))
		samples.append(pair)
	var brake: Vector3 = samples[1][0] - samples[0][0]
	var reverse: Vector3 = samples[2][0] - samples[0][0]
	var pigment: Vector3 = samples[2][1] - samples[0][1]
	print("MT8 rear receiver linear RGB (gray, factory orange): ", samples)
	check(brake.x > 0.01 and brake.x > 3.0 * maxf(brake.y, brake.z), "braking casts red on the off-camera gray road")
	check(reverse.x > 0.01 and reverse.y > 0.01 and reverse.z > 0.01, "reverse casts broadband white on the gray road")
	check(pigment.x > 0.01 and pigment.x > 2.0 * pigment.z and pigment.z < reverse.z,
		"white reverse spill reflects the factory orange pigment")
	check(samples[3] == samples[0], "releasing controls restores both dark receiver patches")

	await _check_plume_scatter(world, effects, camera)


func _receiver_patch(image: Image, camera: Camera3D, point: Vector3) -> Vector3:
	var pixel := Vector2i(camera.unproject_position(point))
	var sum := Vector3.ZERO
	for y in range(pixel.y - 2, pixel.y + 3):
		for x in range(pixel.x - 2, pixel.x + 3):
			var rgb := image.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(rgb.r, rgb.g, rgb.b)
	return sum / 25.0


func _check_plume_scatter(world: Node3D, effects: Node3D, camera: Camera3D) -> void:
	var exhaust := preload("res://vehicles/ground/nitro_exhaust.gd").new()
	exhaust.observe({"nitro": {"engine_rpm": 7000.0, "fuel_kg": 0.1}}, false)
	var meshes: Array[Mesh] = [effects._emitters[0].mesh, exhaust.mesh]
	var tints: Array[Color] = [effects._emitters[0].color, exhaust.color]
	exhaust.free()
	var target := Vector3(-0.245, 0.075, -0.59)
	camera.size = 0.31
	camera.look_at_from_position(target + Vector3.UP, target, Vector3.FORWARD)
	var puffs: Array[CPUParticles3D] = []
	for row in 2:
		for column in 2:
			# One stationary, identically seeded particle isolates the production material.
			var puff := CPUParticles3D.new()
			puff.mesh = meshes[row]
			puff.color = tints[row]
			puff.amount = 1
			puff.use_fixed_seed = true
			puff.seed = 17
			puff.lifetime = 100.0
			puff.gravity = Vector3.ZERO
			puff.initial_velocity_max = 0.0
			puff.position = Vector3(-0.15 if column == 0 else -0.38, target.y, -0.52 if row == 0 else -0.66)
			world.add_child(puff)
			puff.restart()
			puffs.append(puff)
	var samples: Array[Array] = []
	for powered: bool in [false, true, false]:
		effects.headlights_enabled = powered
		effects.update_render(0.0, {}, {}, Callable(), true, 1.0)
		await process_frame
		await RenderingServer.frame_post_draw
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		var row := []
		for puff in puffs:
			puff.speed_scale = 0.0
			row.append(_receiver_patch(frame, camera, puff.position))
		samples.append(row)
	print("MT8 low beam plume RGB (dust, exhaust; lit/unlit side): ", samples)
	for index in [0, 2]:
		var lit: Vector3 = samples[1][index] - samples[0][index]
		var outside: Vector3 = samples[1][index+1] - samples[0][index+1]
		check(lit.x > 0.003 and lit.x < 0.99 and lit.x > outside.x * 4.0 and samples[2][index] == samples[0][index],
			"low beam reveals the %s puff in its footprint and release restores darkness" % ("dust" if index == 0 else "exhaust"))


func _telemetry(contacts: PackedByteArray, slips: PackedFloat64Array, speed: float) -> Dictionary:
	return {"wheel_in_contact": contacts, "wheel_slip_speed_m_per_s": slips, "speed_m_per_s": speed}


func _sample_road(north: float, east: float) -> Dictionary:
	sampled_north.append(north)
	sampled_east.append(east)
	return {"surface_id": road_surface, "height_m": 0.0}

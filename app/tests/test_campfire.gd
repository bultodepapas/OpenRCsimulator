## FW-67: the permanent log pit retains one reusable GPU batch after first ignition.
extends SceneTree

const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const Campfire := preload("res://render/world/campfire.gd")
const WorldClock := preload("res://render/shader_clock.gd")


class CountingCampfire extends Campfire:
	var updates := 0

	func _update_light(exposure: float, dusk: float, horizontal: Vector3) -> void:
		updates += 1
		super._update_light(exposure, dusk, horizontal)


var _checks := 0
var _failures := 0


func _check(label: String, ok: bool, detail := "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL %s %s" % [label, detail])


func _snapshot(fire: CountingCampfire) -> Array:
	var light := fire._firelight
	var state := [light.position, light.light_color, light.light_energy, light.visible,
		fire._particles.visible, fire._material.get_shader_parameter("wind_mps")]
	for material: ShaderMaterial in [fire._material] + fire._fuel_materials:
		state.append(material.get_shader_parameter("exposure_value"))
		state.append(material.get_shader_parameter("heat"))
	return state


func _test_enabled_frame_cache() -> void:
	var sky_material := ShaderMaterial.new()
	sky_material.shader = load("res://render/sky.gdshader")
	sky_material.set_shader_parameter("disc_dir", Vector3.DOWN)
	var env := Environment.new()
	env.sky = Sky.new()
	# Let Compatibility finish the sky textures before replacing or freeing the sky.
	env.sky.sky_material = sky_material
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	env.tonemap_exposure = 0.5
	var fire := CountingCampfire.new()
	fire._build_nodes()
	fire.configure(true, env, 0.2)
	var wind := Vector3(2, 3, 4)
	fire.update_visual(12.375, wind)
	var before := fire.updates
	var original := _snapshot(fire)
	for frame in 16:
		fire.update_visual(12.375, wind)
	_check("paused frames leave effects and light untouched", before == fire.updates and original == _snapshot(fire))
	fire.update_visual(NAN, Vector3.ZERO)
	_check("invalid clock leaves the last presentation intact", original == _snapshot(fire))
	fire.update_visual(13.25, wind)
	_check("clock advances heat and light together", fire.updates == before + 1 and original != _snapshot(fire)
		and is_equal_approx(fire._material.get_shader_parameter("heat"), Campfire.flicker_factor(13.25)))
	fire.update_visual(12.375, wind)
	_check("rewinding restores heat, light and wind", original == _snapshot(fire))
	fire.update_visual(12.375, Vector3(2, 8, 4))
	_check("vertical wind has no horizontal effect", original == _snapshot(fire))
	fire.update_visual(12.375, Vector3(100, 0, 0))
	_check("gusts stay inside the batch bounds", fire._material.get_shader_parameter("wind_mps") == Vector3.RIGHT * 14
		and fire._firelight.position.x > 0.14)
	fire.update_visual(12.375, Vector3(INF, 0, 0))
	_check("nonfinite wind is calm", fire._material.get_shader_parameter("wind_mps") == Vector3.ZERO)
	env.tonemap_exposure = 2.5
	fire.update_visual(12.375)
	_check("paused exposure reaches all materials", fire._material.get_shader_parameter("exposure_value") == 2.5
		and fire._fuel_materials.all(func(m: ShaderMaterial) -> bool: return m.get_shader_parameter("exposure_value") == 2.5))
	var night := fire._firelight.light_energy
	sky_material.set_shader_parameter("disc_dir", Vector3.RIGHT)
	fire.update_visual(12.375)
	_check("paused dusk dims the spill", fire._firelight.light_energy > 0 and fire._firelight.light_energy < night)
	var fallback := Shader.new()
	fallback.code = "shader_type sky; uniform vec3 sun_dir; void sky() { COLOR = vec3(0.0); }"
	sky_material = ShaderMaterial.new()
	sky_material.shader = fallback
	env.sky.sky_material = sky_material
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
	sky_material.set_shader_parameter("sun_dir", Vector3.DOWN)
	fire.update_visual(12.375)
	_check("fallback sky restores night energy", fire._firelight.light_energy == night)
	fire.configure(true, env, 0.01)
	_check("new local gain takes effect immediately", fire._firelight.light_energy < night)
	fire.set_enabled(false)
	var hidden := _snapshot(fire)
	before = fire.updates
	env.tonemap_exposure = 1.3
	for frame in 16:
		fire.update_visual(4.0 + frame, wind)
	_check("disabled animation submits no updates", before == fire.updates and hidden == _snapshot(fire))
	fire.set_enabled(true)
	var reference := CountingCampfire.new()
	reference._build_nodes()
	reference.configure(true, env, 0.01)
	reference.update_visual(19.0, wind)
	_check("resume catches up to a fresh presentation while paused", _snapshot(fire) == _snapshot(reference))
	fire._material.set_shader_parameter("heat", 0.0)
	fire.set_enabled(true)
	_check("reassertion repairs material overrides", _snapshot(fire) == _snapshot(reference))
	reference.free()
	fire.free()


## FW-94: deterministic irregular flicker (energy, colour, position) from the presentation clock only.
func _test_flicker() -> void:
	var env := Environment.new()
	env.tonemap_exposure = 4.0 # cap = 0.35 / 4, so the cap binds only when the base would exceed it
	var fire: Node3D = Campfire.build()
	fire.configure(true, env, 0.05)
	var light := fire.get_node("WarmFireLight") as OmniLight3D
	fire.update_visual(10.0)
	var energy := light.light_energy
	var color := light.light_color
	var position := light.position
	fire.update_visual(20.0)
	fire.update_visual(10.0)
	_check("same clock gives same energy, colour and position", energy == light.light_energy and color == light.light_color and position == light.position)
	fire.update_visual(10.0 + 62.8318530718) # the old two-sine flicker repeated here
	_check("flicker does not repeat after the old period", energy != light.light_energy or position != light.position)
	var lo := INF
	var hi := -INF
	var max_wobble := 0.0
	var colour_ok := true
	var most: float = Campfire.LampTable.lamp("campfire").energy(4.0) * Campfire.FLICKER_MAX
	var dips := 0
	var capped_ok := true
	for step in 4000:
		fire.update_visual(float(step) * 0.05)
		lo = minf(lo, light.light_energy)
		hi = maxf(hi, light.light_energy)
		max_wobble = maxf(max_wobble, (light.position - Campfire.OMNI_BASE_POSITION).length())
		var c := light.light_color
		colour_ok = colour_ok and is_equal_approx(c.r, 1.0) and c.g >= 0.49 and c.g <= 0.66 and c.b >= 0.24 and c.b <= 0.42
		capped_ok = capped_ok and light.light_energy <= most + 1e-9
		if Campfire.flicker_factor(float(step) * 0.05) < 0.85:
			dips += 1
	_check("energy never exceeds the lamp table's fire at full flicker", capped_ok)
	_check("position wobble stays within 4 cm", max_wobble <= 0.04 and max_wobble > 0.005, str(max_wobble))
	_check("colour stays in the warm range", colour_ok)
	_check("flicker swings about +-15 percent with rare deeper dips", lo > 0.0 and hi / maxf(lo, 1e-9) > 1.3 and dips > 0 and dips < 800, "%f %f %d" % [lo, hi, dips])
	_check("light base point is lifted above the logs", Campfire.OMNI_BASE_POSITION.y >= 0.5)
	# Dimmer is redder: compare a low and a high flicker sample.
	var low_t := 0.0
	var high_t := 0.0
	var low_f := INF
	var high_f := -INF
	for step in 4000:
		var f := Campfire.flicker_factor(float(step) * 0.05)
		if f < low_f:
			low_f = f
			low_t = float(step) * 0.05
		if f > high_f:
			high_f = f
			high_t = float(step) * 0.05
	fire.update_visual(low_t)
	var dim := light.light_color
	fire.update_visual(high_t)
	_check("dimmer flame is redder", dim.g < light.light_color.g and dim.b < light.light_color.b)
	# Pause: the same clock value with later calls holds every output.
	fire.update_visual(33.3)
	var held := [light.light_energy, light.light_color, light.position]
	for frame in 8:
		fire.update_visual(33.3)
	_check("paused clock holds the light", held == [light.light_energy, light.light_color, light.position])
	# Disabled: energy 0 and no writes.
	fire.set_enabled(false)
	var off_pos := light.position
	var off_color := light.light_color
	fire.update_visual(77.7)
	_check("disabled light stays dark and untouched", light.light_energy == 0.0 and light.position == off_pos and light.light_color == off_color)
	fire.free()


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var fire: Node3D = Campfire.build()
	_check("built a campfire node", fire != null)
	if fire == null:
		quit(1)
		return
	var base := fire.get_node_or_null("ScaledVisuals/CampfireBase")
	var scaled := fire.get_node_or_null("ScaledVisuals") as Node3D
	var light := fire.get_node_or_null("WarmFireLight") as OmniLight3D
	_check("permanent one-metre pit", base != null and is_equal_approx(scaled.scale.x, 3.6))
	_check("no batch allocated before ignition", fire.get_node_or_null("FlamesAndSparks") == null)
	_check("one warm shadowless source", light != null and not light.shadow_enabled and is_equal_approx(light.omni_range, 4.2))
	var env := Environment.new()
	env.tonemap_exposure = 0.5
	fire.configure(true, env, 1000.0)
	fire.update_visual(12.375, Vector3(8, 0, -4))
	var batch := fire.get_node("FlamesAndSparks") as MultiMeshInstance3D
	var mesh := batch.multimesh
	var mat := mesh.mesh.surface_get_material(0) as ShaderMaterial
	_check("one quad batch holds five flames and eight sparks", mesh.mesh is QuadMesh and mesh.instance_count == 13
		and fire.particle_count() == 13 and mat.get_shader_parameter("flame_count") == 5)
	_check("atlas and world clock are bound", mat.get_shader_parameter("flame_atlas") == load("res://assets/landscape/night-lighting/flames-8x10.png")
		and mat.shader.code.contains("global uniform float sim_clock"))
	_check("particle bounds cover lifted sparks", mesh.custom_aabb.has_point(Vector3(1.23, 1.46, 0))
		and batch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	_check("logs and stones use distinct fuel surfaces", fire._fuel_materials.size() == 2
		and fire._fuel_materials[0].get_shader_parameter("wood") != fire._fuel_materials[1].get_shader_parameter("wood"))
	var saved_level := ScenePolicy.level
	_check("native light needs no turf patch", not fire.has_node("FirelightOnTurf"))
	var source := light.position
	var energy := light.light_energy
	for level in [1, 2, 3]:
		ScenePolicy.level = level
		ScenePolicy.revision += 1
		fire.refresh_scene_lights()
		_check("level %d keeps the flames without a native light" % level,
			batch.visible and not light.visible and light.light_energy == 0.0)
	var patch := fire.get_node("FirelightOnTurf") as MeshInstance3D
	var spill := patch.mesh.surface_get_material(0) as ShaderMaterial
	var rgb: Vector3 = spill.get_shader_parameter("energy_rgb")
	_check("turf follows the same warm source without a shadow pass", patch.visible
		and patch.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		and spill.get_shader_parameter("light_position") == source
		and is_equal_approx(rgb.x, energy) and rgb.x > rgb.y and rgb.y > rgb.z)
	fire.update_visual(12.375, Vector3.LEFT * 8)
	var displaced: Vector3 = spill.get_shader_parameter("light_position")
	_check("the turf light moves downwind", displaced.x < source.x - 0.15)
	env.tonemap_exposure = 6600.0
	fire.update_visual(12.375, Vector3.LEFT * 8)
	rgb = spill.get_shader_parameter("energy_rgb")
	_check("the painted pool keeps the shared limit at night", rgb.x > 0.0
		and rgb.x <= Campfire.LampTable.lamp("campfire").energy(env.tonemap_exposure) * Campfire.FLICKER_MAX)
	fire.set_enabled(false)
	_check("extinguishing hides both sources", not patch.visible and not light.visible)
	fire.set_enabled(true)
	_check("reigniting reuses the patch", patch.visible and fire.get_node("FirelightOnTurf") == patch)
	ScenePolicy.level = 5
	ScenePolicy.revision += 1
	fire.refresh_scene_lights()
	_check("Maximum retires the patch and restores the real light", not patch.visible and light.visible and light.light_energy > 0.0
		and light.light_energy <= Campfire.LampTable.lamp("campfire").energy(env.tonemap_exposure) * Campfire.FLICKER_MAX)
	ScenePolicy.level = saved_level
	ScenePolicy.revision += 1
	var child_count := fire.get_child_count()
	fire.set_enabled(false)
	_check("cold logs retain their original materials", scaled.visible and not batch.visible and not light.visible
		and fire._fuel.all(func(m: MeshInstance3D) -> bool: return m.material_override == null))
	fire.set_enabled(true)
	_check("repeat ignition reuses nodes and batch", fire.get_child_count() == child_count and batch.multimesh == mesh)
	_check("helper has no autonomous process", not fire.is_processing())
	fire.free()
	await _test_enabled_frame_cache()
	_test_flicker()
	if DisplayServer.get_name() != "headless":
		await _test_rendered_motion()
		await process_frame
	print("FW-67 campfire: %d checks, %d failed" % [_checks, _failures])
	quit(1 if _failures else 0)


## The particle clock is consumed on the GPU. Check pixels with no floor or
## moving light to isolate the optical batch from environment adaptation.
func _sample(view: SubViewport, fire: Node3D, clock: float, wind: Vector3) -> Image:
	WorldClock.update(clock, wind)
	fire.update_visual(clock, wind)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	return view.get_texture().get_image()


func _flame_centroid(frame: Image) -> float:
	var moment := 0.0
	var weight := 0.0
	# Exclude the logs and isolated high sparks.
	for y in range(55, 145):
		for x in range(0, frame.get_width(), 2):
			var value := frame.get_pixel(x, y).r
			weight += value
			moment += value * x
	return moment / maxf(weight, 0.001)


func _test_rendered_motion() -> void:
	var view := SubViewport.new()
	view.size = Vector2i(320, 240)
	view.own_world_3d = true
	view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(view)
	var camera := Camera3D.new()
	view.add_child(camera)
	camera.position = Vector3(0, 0.72, 2)
	camera.fov = 40.0
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	camera.environment = env
	var fire := Campfire.build()
	view.add_child(fire)
	fire.configure(true, env, 0.0)
	await process_frame
	var wind := Vector3.RIGHT * 8.0
	var first := await _sample(view, fire, 3.125, wind)
	var held := await _sample(view, fire, 3.125, wind)
	# Hold the light and material parameters fixed to test GPU motion independently.
	WorldClock.update(3.375, wind)
	view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var later := view.get_texture().get_image()
	var rewind := await _sample(view, fire, 3.125, wind)
	var opposite := await _sample(view, fire, 3.125, -wind)
	_check("pause and rewind reproduce the flame pixels", first.get_data() == held.get_data() and first.get_data() == rewind.get_data())
	_check("advancing the world clock animates the fire", later.get_data() != first.get_data())
	var shift := _flame_centroid(first) - _flame_centroid(opposite)
	_check("upper flames lean downwind", shift > 16.0, str(shift))
	fire.set_enabled(false)
	var cold := await _sample(view, fire, 3.125, wind)
	_check("no fire pixels above the cold logs", _flame_centroid(cold) == 0.0)
	# The isolated stage has no floor. Only the fallback can colour this strip
	# below and beside the logs. Check it disappears on a quality change.
	var level := ScenePolicy.level
	ScenePolicy.level = 1
	ScenePolicy.revision += 1
	fire.configure(true, env, 1.0)
	var basic := await _sample(view, fire, 3.125, wind)
	ScenePolicy.level = 5
	ScenePolicy.revision += 1
	var full := await _sample(view, fire, 3.125, wind)
	var warm := 0
	for x in range(235, 290):
		var lit := basic.get_pixel(x, 210)
		var unlit := full.get_pixel(x, 210)
		if lit.r > unlit.r + 0.01 and lit.r > lit.b:
			warm += 1
	_check("only the fallback paints the ground beside the logs", warm > 20, str(warm))
	ScenePolicy.level = level
	ScenePolicy.revision += 1
	await process_frame
	view.free()

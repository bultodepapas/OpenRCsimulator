## Held-clock component fixtures. Run on a drawing renderer with --out and --workload.
extends SceneTree

const SIZE := Vector2i(1920, 1080)
const SAMPLES := 31
const RADIUS := 0.79136735200882
const ROTOR_SCALE := 0.775 / RADIUS
const SHALLOW := Vector3(0, 0, -14.8083564)

var viewport := SubViewport.new()
var camera := Camera3D.new()
var target := Vector3.FORWARD
var clock: Script
var output := ""
var workload := ""
var records: Array[Dictionary] = []
var bench_controls := {}


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out=") and output.is_empty():
			output = argument.trim_prefix("--out=").simplify_path()
		elif argument.begins_with("--workload=") and workload.is_empty():
			workload = argument.trim_prefix("--workload=")
		else:
			fail("unexpected or duplicate argument " + argument)
			return
	if (workload not in ["lily", "rain", "rotor"] or not output.is_absolute_path()
			or FileAccess.file_exists(output) or DirAccess.dir_exists_absolute(output)
			or DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(output) != OK):
		fail("a drawing renderer, known workload and fresh absolute output directory are required")
		return
	clock = load("res://render/shader_clock.gd")
	clock.register()
	clock.update(3.0)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	RenderingServer.render_loop_enabled = false
	viewport.size = SIZE
	viewport.world_3d = World3D.new()
	viewport.msaa_3d = Viewport.MSAA_4X
	viewport.scaling_3d_scale = 1.0
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	camera.near = 0.03
	camera.far = 21000.0
	camera.fov = 50.0
	viewport.add_child(camera)
	camera.current = true
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.045, 0.045, 0.045)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = 1.0
	viewport.world_3d.environment = env
	var success := false
	match workload:
		"lily":
			success = await capture_lilies()
		"rain":
			success = await capture_rain()
		"rotor":
			success = await capture_rotor()
	if not success or bench_controls.is_empty():
		fail("invalid production binding, held state, or capture for " + workload)
		return
	var bench: Dictionary = await benchmark()
	# Retain the workload shader bytes seen by this drawing process. Source swaps
	# are checked by the outer harness; this receipt binds each launch independently.
	var active_shader_sha256 := FileAccess.get_sha256(str(bench_controls["controls"]["shader"]))
	if active_shader_sha256.length() != 64:
		fail("cannot hash the active workload shader")
		return
	var report := {"complete": true, "workload": workload, "adapter": RenderingServer.get_video_adapter_name(),
		"method": RenderingServer.get_current_rendering_method(), "driver": RenderingServer.get_current_rendering_driver_name(),
		"engine": Engine.get_version_info(), "viewport": [viewport.size.x, viewport.size.y],
		"msaa": 1 << int(viewport.msaa_3d), "render_scale": viewport.scaling_3d_scale,
		"vsync": int(DisplayServer.window_get_vsync_mode()), "records": records,
		"benchmark_controls": bench_controls, "benchmark": bench,
		"active_shader_sha256": active_shader_sha256}
	var file := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	if file == null:
		fail("cannot create capture.json")
		return
	file.store_string(JSON.stringify(report, "\t", true, true) + "\n")
	file.flush()
	var error := file.get_error()
	file.close()
	if error != OK:
		fail("could not finish capture.json")
		return
	viewport.free()
	print("Native follow-up complete: ", workload, " ", records.size(), " images and ", SAMPLES, " frame intervals")
	quit(0)


func fail(message: String) -> void:
	printerr("Native follow-up failed: ", message)
	if is_instance_valid(camera) and camera.get_parent() == null:
		camera.free()
	if is_instance_valid(viewport):
		viewport.free()
	quit(1)


func xyz(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


func point_camera(eye: Vector3, at: Vector3, fov: float) -> void:
	camera.position = eye
	target = at
	camera.look_at(target)
	camera.fov = fov


func state(view: String, controls: Dictionary) -> Dictionary:
	return {"view": view, "eye": xyz(camera.position), "at": xyz(target), "fov": camera.fov,
		"clock_s": clock.last_clock, "controls": controls}


func draw() -> void:
	await process_frame
	RenderingServer.force_draw(false)


func save_view(view: String, controls: Dictionary) -> bool:
	for frame in 8:
		await draw()
	var img := viewport.get_texture().get_image()
	if img == null or img.is_empty() or img.get_size() != SIZE:
		return false
	var path := output.path_join(view + ".png")
	if img.save_png(path) != OK:
		return false
	var record := state(view, controls)
	record["sha256"] = FileAccess.get_sha256(path)
	records.append(record)
	return true


func benchmark() -> Dictionary:
	var rid := viewport.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(rid, true)
	var start := Time.get_ticks_usec()
	var frames := 0
	while frames < 60 or Time.get_ticks_usec() - start < 3000000:
		await draw()
		frames += 1
	var warmup_usec := Time.get_ticks_usec() - start
	var wall := PackedFloat64Array()
	var cpu := PackedFloat64Array()
	var gpu := PackedFloat64Array()
	var last := Time.get_ticks_usec()
	for i in SAMPLES:
		await draw()
		var now := Time.get_ticks_usec()
		wall.append((now - last) / 1000.0)
		last = now
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid))
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	var vis := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE
	var shadow := RenderingServer.VIEWPORT_RENDER_INFO_TYPE_SHADOW
	var draws := RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME
	return {"timing_valid": true, "render_timing_enabled": true, "warmup_frames": frames, "warmup_usec": warmup_usec,
		"frame_ms_raw": wall, "viewport_cpu_ms_raw": cpu, "viewport_gpu_ms_raw": gpu,
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"visible_draws": RenderingServer.viewport_get_render_info(rid, vis, draws),
		"shadow_draws": RenderingServer.viewport_get_render_info(rid, shadow, draws),
		"primitives": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"video_memory": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED)}


func wave_at(waves: PackedVector4Array, phases: PackedFloat32Array, ne: Vector2,
		clock_s: float, fade: float, count: int) -> float:
	var result := 0.0
	for i in count:
		var wave := waves[i]
		var along := cos(wave.w) * ne.x + sin(wave.w) * ne.y
		result += wave.x * sin(TAU * along / wave.y - TAU * clock_s / wave.z + phases[i])
	return result * fade


func capture_lilies() -> bool:
	OS.set_environment("OPENRC_SCENERY", "on")
	OS.set_environment("OPENRC_SCENERY_AUDIO", "off")
	OS.set_environment("OPENRC_SCENERY_BIRDS", "off")
	var loader: Script = load("res://data/field_loader.gd")
	var builder: Script = load("res://render/field.gd")
	var atmosphere: Script = load("res://render/atmosphere.gd")
	var loaded: Dictionary = loader.load_from()
	if not loaded.ok:
		return false
	var field: Node3D = builder.build(loaded.field)
	viewport.add_child(field)
	viewport.world_3d.environment = atmosphere.environment()
	atmosphere.create_sun(field)
	var leaf := field.get_node_or_null("Lake/LakePlants/NymphaeaLeaves") as MultiMeshInstance3D
	var flower := field.get_node_or_null("Lake/LakePlants/WaterlilyBlossoms") as MultiMeshInstance3D
	var water := field.get_node_or_null("Lake/Water") as MeshInstance3D
	if leaf == null or flower == null or water == null:
		return false
	var leaves := leaf.multimesh
	var flowers := flower.multimesh
	if leaves.instance_count < 1 or flowers.instance_count < 1:
		return false
	var leaf_mat := leaf.material_override as ShaderMaterial
	var water_mat := water.material_override as ShaderMaterial
	if leaf_mat == null or water_mat == null or leaf_mat.shader.resource_path != "res://render/lake/lily_pad.gdshader" or water_mat.shader.resource_path != "res://render/lake/water.gdshader":
		return false
	var materials: Array[ShaderMaterial] = [water_mat, leaf_mat]
	for i in flowers.mesh.get_surface_count():
		var blossom := flowers.mesh.surface_get_material(i) as ShaderMaterial
		if blossom == null or blossom.shader != leaf_mat.shader or blossom.get_shader_parameter("flower_mode") != true:
			return false
		materials.append(blossom)
	var counts: Array[int] = []
	for mat in materials:
		var count := int(mat.get_shader_parameter("wave_count"))
		if count != 2:
			return false
		counts.append(count)
	var bloom := flowers.get_instance_transform(0)
	var nearest := 0
	for i in leaves.instance_count:
		if bloom.origin.distance_squared_to(leaves.get_instance_transform(i).origin) < bloom.origin.distance_squared_to(leaves.get_instance_transform(nearest).origin):
			nearest = i
	var pad := leaves.get_instance_transform(nearest)
	var mid := (bloom.origin + pad.origin) * 0.5
	var shore := leaves.get_instance_custom_data(nearest).r
	var shore_fade := float(leaf_mat.get_shader_parameter("shore_fade_m"))
	var fade := smoothstep(0.0, shore_fade, shore)
	var waves: PackedVector4Array = leaf_mat.get_shader_parameter("wave_params")
	var phases: PackedFloat32Array = leaf_mat.get_shader_parameter("wave_phase_rad")
	for mat in materials:
		if mat.get_shader_parameter("wave_params") != waves or mat.get_shader_parameter("wave_phase_rad") != phases \
				or not is_equal_approx(float(mat.get_shader_parameter("shore_fade_m")), shore_fade):
			return false
	var wave_values: Array = []
	for wave: Vector4 in waves:
		wave_values.append([wave.x, wave.y, wave.z, wave.w])
	var lake: Dictionary = field.get_meta("lake_context")
	var ne := Vector2(-pad.origin.z, pad.origin.x)
	var crest_tick := 0
	var trough_tick := 0
	var highest := -INF
	var lowest := INF
	for tick in 960:
		var height := wave_at(waves, phases, ne, tick / 240.0, fade, counts[1])
		if height > highest:
			highest = height
			crest_tick = tick
		if height < lowest:
			lowest = height
			trough_tick = tick
	if highest <= lowest:
		return false
	for row: Array in [["lily_crest", crest_tick / 240.0], ["lily_trough", trough_tick / 240.0],
			["lily_calm", 3.0], ["lily_field_t3", 3.0]]:
		var id := str(row[0])
		clock.update(float(row[1]))
		var active: Array[int] = []
		for i in materials.size():
			materials[i].set_shader_parameter("wave_count", 0 if id == "lily_calm" else counts[i])
			active.append(int(materials[i].get_shader_parameter("wave_count")))
		if id == "lily_field_t3":
			# Existing lake-bank fixture uses NED. In render space those points are (east, -down, -north).
			point_camera(Vector3(121, 3.5, -77), Vector3(129, -0.45, -87), 55)
		else:
			point_camera(mid + Vector3(0, 1.1, 1.8), mid, 35)
		var controls := {"shader": leaf_mat.shader.resource_path, "water_shader": water_mat.shader.resource_path,
			"pad_count": leaves.instance_count, "flower_count": flowers.instance_count, "pad_index": nearest,
			"pad_position": xyz(pad.origin), "pad_scale": xyz(pad.basis.get_scale()), "flower_position": xyz(bloom.origin),
			"flower_scale": xyz(bloom.basis.get_scale()), "wave_counts": active,
			"wave_params": wave_values, "wave_phases": Array(phases), "shore_fade_m": shore_fade, "selected_pad_shore_m": shore,
			"water_level_down_m": float(lake.water_level_down_m),
			"selected_pad_wave_m": wave_at(waves, phases, ne, float(clock.last_clock), fade, active[1])}
		if not await save_view(id, controls):
			return false
		if id == "lily_field_t3":
			bench_controls = state(id, controls)
	return true


func shader_value(material: ShaderMaterial, name_value: StringName) -> Variant:
	var value: Variant = material.get_shader_parameter(name_value)
	if value == null:
		value = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), name_value)
	return value


func chart() -> void:
	var texture_image := Image.create_empty(16, 16, false, Image.FORMAT_RGB8)
	for y in 16:
		for x in 16:
			texture_image.set_pixel(x, y, Color(0.22, 0.26, 0.30) if (x + y) % 2 == 0 else Color(0.35, 0.39, 0.43))
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	material.albedo_texture = ImageTexture.create_from_image(texture_image)
	var quad := QuadMesh.new()
	quad.size = Vector2(52, 32)
	var panel := MeshInstance3D.new()
	panel.mesh = quad
	panel.material_override = material
	panel.position.z = -25.0
	viewport.add_child(panel)


func rain_controls(stack: Node, streak: MultiMeshInstance3D, mat: ShaderMaterial) -> Dictionary:
	return {"shader": mat.shader.resource_path, "visible": streak.is_visible_in_tree(),
		"visible_instances": streak.multimesh.visible_instance_count, "capacity": streak.multimesh.instance_count,
		"box_size": xyz(shader_value(mat, &"box_size")), "box_centre": xyz(shader_value(mat, &"box_centre")),
		"travel": xyz(shader_value(mat, &"travel")), "fall_velocity": xyz(shader_value(mat, &"fall_velocity")),
		"camera_velocity": xyz(shader_value(mat, &"camera_velocity")), "width_m": shader_value(mat, &"width_m"),
		"near_fade_m": shader_value(mat, &"near_fade_m"), "far_fade_m": shader_value(mat, &"far_fade_m"),
		"opacity": shader_value(mat, &"opacity"), "rate_mmph": stack.get("last_rain_mmph"),
		"quality": stack.get("settings").quality, "view": stack.call("_view"), "glasses": stack.get("settings").glasses}


func capture_rain() -> bool:
	chart()
	point_camera(Vector3.ZERO, Vector3.FORWARD, 50)
	var settings: Script = load("res://render/lens/lens_settings.gd")
	var stack_script: Script = load("res://render/lens/lens_stack.gd")
	var stack: Node = stack_script.new()
	viewport.add_child(stack)
	var flags := {"lens-effects": "medium", "lens-rain": "on", "lens-rain-mmph": "18", "lens-glasses": "off",
		"impact-fx": "off", "lens-grime": "off"}
	var resolved: Dictionary = settings.resolve(flags, false, settings.DEFAULTS)
	if not stack.call("configure", {"settings": resolved, "camera": camera, "seed": 1253,
			"view_provider": func() -> String: return "pilot"}):
		return false
	# Consume the production three-frame startup prewarm at a held clock before measuring the rain-only view.
	for frame in 3:
		stack.call("advance", 0.0, 3.0, true)
	stack.call("_advance_rain", 0.0, 3.0)
	var streak := stack.get_node_or_null("RainStreaks") as MultiMeshInstance3D
	if streak == null or streak.multimesh == null or not streak.visible:
		return false
	var mat := streak.material_override as ShaderMaterial
	if mat == null or mat.shader.resource_path != "res://render/lens/rain_streaks.gdshader":
		return false
	var initial := rain_controls(stack, streak, mat)
	if initial.visible_instances <= 1 or absf(float(initial.width_m) - 0.009) > 0.000001 or initial.view != "pilot":
		return false
	if not await save_view("rain_volume", initial):
		return false
	for distance_m: float in [3.0, 12.0]:
		var center := Vector3(0, 0, -distance_m)
		streak.multimesh.visible_instance_count = 1
		streak.global_position = center
		# The sampled origin is within 0.05 mm of center. Include the entire manually expanded quad in culling.
		streak.custom_aabb = AABB(Vector3(-1, -1, -1), Vector3(2, 2, 2))
		mat.set_shader_parameter("box_size", Vector3.ONE * 0.0001)
		mat.set_shader_parameter("box_centre", center)
		mat.set_shader_parameter("travel", Vector3.ZERO)
		mat.set_shader_parameter("fall_velocity", Vector3(0, -6.5, 0))
		mat.set_shader_parameter("near_fade_m", 1.2)
		mat.set_shader_parameter("far_fade_m", 16.56)
		if not await save_view("rain_near_d3" if distance_m == 3 else "rain_far_d12", rain_controls(stack, streak, mat)):
			return false
	streak.visible = false
	if not await save_view("rain_off", rain_controls(stack, streak, mat)):
		return false
	stack.call("_advance_rain", 0.0, 3.0)
	var restored := rain_controls(stack, streak, mat)
	if restored != initial:
		return false
	bench_controls = state("rain_volume", restored)
	return true


func rgba(c: Color) -> Array:
	return [c.r, c.g, c.b, c.a]


func counted(mesh_instance: MeshInstance3D, indices: bool) -> int:
	var mesh := mesh_instance.mesh as ArrayMesh
	return mesh.surface_get_array_index_len(0) if indices else mesh.surface_get_array_len(0)


func rotor_controls(mount: Node3D, rotor: Node3D, exposure: Script) -> Dictionary:
	var upper := rotor.get_node("upper_led_traces") as MeshInstance3D
	var lower := rotor.get_node("lower_led_traces") as MeshInstance3D
	var mat := upper.material_override as ShaderMaterial
	var underside := lower.material_override as ShaderMaterial
	return {"shader": mat.shader.resource_path, "radius_local_m": rotor.get("radius_local_m"),
		"scale": xyz(mount.basis.get_scale()), "mount_position": xyz(mount.global_position),
		"axis_cosine": mount.global_basis.z.normalized().z, "top_color": rgba(mat.get_shader_parameter("light_color")),
		"bottom_color": rgba(underside.get_shader_parameter("light_color")), "omega_rad_s": mat.get_shader_parameter("omega_rad_s"),
		"phase_rad": mat.get_shader_parameter("phase_rad"), "top_vertices": counted(upper, false),
		"bottom_vertices": counted(lower, false), "top_indices": counted(upper, true), "bottom_indices": counted(lower, true),
		"width_m": mat.get_shader_parameter("width_m"), "min_px": mat.get_shader_parameter("min_px"),
		"shutter_s": mat.get_shader_parameter("shutter_s"), "top_side": mat.get_shader_parameter("surface_side"),
		"bottom_side": underside.get_shader_parameter("surface_side"), "world_exposure": exposure.last,
		"projection": int(camera.projection)}


func set_rotor(mount: Node3D, rotor: Node3D, cosine: float, where: Vector3, omega: float, phase: float) -> void:
	mount.transform = Transform3D(Basis(Vector3.RIGHT, acos(cosine)) * Basis.from_scale(Vector3(ROTOR_SCALE, ROTOR_SCALE, 1.0)), where)
	rotor.call("update", omega, phase)


func capture_rotor() -> bool:
	point_camera(Vector3.ZERO, Vector3.FORWARD, 50)
	var exposure: Script = load("res://render/world/exposure.gd")
	exposure.set_value(1.0)
	var rotor_script: Script = load("res://render/rotor/heli_night_rotor.gd")
	var mount := Node3D.new()
	viewport.add_child(mount)
	var rotor: Node3D = rotor_script.attach(mount, RADIUS, 0.0, Color.WHITE, Color.CYAN)
	if rotor == null:
		return false
	for row: Array in [["rotor_shallow_p0", 0.2, SHALLOW, 0.0, 0.0], ["rotor_shallow_p90", 0.2, SHALLOW, 0.0, PI * 0.5],
			["rotor_faceon_p0", 1.0, SHALLOW, 0.0, 0.0], ["rotor_offaxis", 0.2, Vector3(1.9, 1.1, -8), 0.0, 0.0],
			["rotor_spin_positive", 0.2, SHALLOW, 60.0, 0.0], ["rotor_spin_negative", 0.2, SHALLOW, -60.0, 0.0],
			["rotor_backside", -0.2, SHALLOW, 0.0, 0.0]]:
		set_rotor(mount, rotor, row[1], row[2], row[3], row[4])
		var controls := rotor_controls(mount, rotor, exposure)
		if controls.shader != "res://render/rotor/heli_night_rotor.gdshader" or controls.top_indices != 768 or controls.bottom_indices != 768:
			return false
		if not await save_view(str(row[0]), controls):
			return false
	set_rotor(mount, rotor, 0.2, SHALLOW, 60.0, 0.0)
	bench_controls = state("rotor_spin_positive", rotor_controls(mount, rotor, exposure))
	return true

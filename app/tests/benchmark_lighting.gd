## LGT-06 · What each part of the lighting costs on the GPU, in one paused field view.
## Draws the full picture, then the same picture with one part switched off. The difference is the cost of that part.
## Rendered runs only, with the machine to itself. The flight is paused, so nothing here changes the simulation.
##
##   godot --path app --rendering-method forward_plus --resolution 1920x1080 --script res://tests/benchmark_lighting.gd -- \
##       --out=/abs/new-file.json [--times=day,night] [--frames=120]
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Flight := preload("res://main.gd")
const Conditions := preload("res://render/world/conditions.gd")
const World := preload("res://render/world/world.gd")
const PRESETS := {day = "", noon = "noon", night = "night", night_dark = "night_dark", golden_hour = "golden_hour", blue_hour = "blue_hour"}
## LGT-18: haze at full precision, drawn on Compatibility only. Without it the haze shaders write plain FOG.
const DARK_HAZE := "#include \"res://render/world/dark_haze.gdshaderinc\""
const PLAIN_HAZE := "vec4 haze_fog(vec3 haze, float amount, inout vec3 emission) { return vec4(haze, amount); }"
## The full picture is measured before and after every part, so a slow drift of the GPU clock cancels out.
const PARTS := ["sun_shadows", "sky", "local_lights", "occlusion", "dark_haze", "all_off"]
const WARM_UP_MS := 4000
const SETTLE_FRAMES := 30
## Largest accepted spread between the full pictures. Above it the machine was not steady and the table is not valid.
const STEADY := 0.05

var _frames := 120


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var out := ""
	var times := PackedStringArray(["day", "night"])
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.trim_prefix("--out=")
		elif arg.begins_with("--times="):
			times = arg.trim_prefix("--times=").split(",")
		elif arg.begins_with("--frames="):
			_frames = maxi(int(arg.trim_prefix("--frames=")), 10)
	if DisplayServer.get_name() == "headless" or not out.is_absolute_path() or FileAccess.file_exists(out):
		printerr("Needs a display and a fresh absolute --out file.")
		quit(2)
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var report := {format = "openrc-lighting-cost v1", renderer = RenderingServer.get_current_rendering_method(),
		device = RenderingServer.get_video_adapter_name(), engine = Engine.get_version_info().string, frames = _frames, times = {}}
	for time in times:
		if PRESETS.has(time):
			report.times[time] = await _time(time)
	report.natural_light = Atmosphere.natural_light()
	report.size = [root.get_texture().get_width(), root.get_texture().get_height()]
	report.msaa = root.msaa_3d
	report.scale = root.scaling_3d_scale
	var file := FileAccess.open(out, FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  ", true, true))
	file.close()
	print("Lighting cost: ", report.device, " ", report.renderer, " ", report.size)
	quit(0)


func _time(time: String) -> Dictionary:
	Conditions.session_preset = PRESETS[time]
	var flight := Flight.new()
	flight.interactive_start = true
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.start_choice = Flight.FlightSession.START_RUNWAY
	flight.sky_config = SkyConfig.for_preset("classic")
	root.add_child(flight)
	if not flight.startup_error.is_empty() or flight.session == null:
		flight.free()
		return {error = flight.startup_error}
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.recorder.detach()
	flight.session.sim.set_paused(true)
	var pose := flight._pose_of(flight.session.sim.state)
	flight._render_pose(pose, flight.session.surfaces(), 0.0)
	if not Atmosphere.state.is_empty():
		World._adapt_clock = -1.0
		World.adapt(flight._env, pose.pos, 0.0, flight._camera)
	var env: Environment = flight._env
	var lamps: Array[Node] = flight.find_children("*", "OmniLight3D", true, false) + flight.find_children("*", "SpotLight3D", true, false)
	lamps = lamps.filter(func(lamp: Node) -> bool: return (lamp as Light3D).is_visible_in_tree())
	var out := {lamps = lamps.size(), exposure = env.tonemap_exposure, cost_ms = {}}
	var until := Time.get_ticks_msec() + WARM_UP_MS
	while Time.get_ticks_msec() < until:
		await RenderingServer.frame_post_draw
	var full := PackedFloat64Array([await _gpu_ms()])
	var hazes := _dark_hazes(flight)
	for part: String in PARTS:
		if part == "dark_haze" and (hazes.is_empty() or report_method() != "gl_compatibility"):
			out.cost_ms[part] = 0.0
			continue
		var all := part == "all_off"
		var shadow: bool = flight._sun.shadow_enabled
		var background := env.background_mode
		var occlusion := env.ssao_enabled
		if all or part == "sun_shadows":
			flight._sun.shadow_enabled = false
		if all or part == "sky":
			env.background_mode = Environment.BG_COLOR
		if all or part == "occlusion":
			env.ssao_enabled = false
		if all or part == "local_lights":
			for lamp: Light3D in lamps:
				lamp.visible = false
		if part == "dark_haze":
			for shader: Shader in hazes:
				shader.code = str(hazes[shader]).replace(DARK_HAZE, PLAIN_HAZE).replace("EMISSION = glow;", "")
		var without := await _gpu_ms()
		if part == "dark_haze":
			for shader: Shader in hazes:
				shader.code = hazes[shader]
		flight._sun.shadow_enabled = shadow
		env.background_mode = background
		env.ssao_enabled = occlusion
		for lamp: Light3D in lamps:
			lamp.visible = true
		full.append(await _gpu_ms())
		out.cost_ms[part] = (full[-1] + full[-2]) / 2.0 - without
	flight.free()
	await process_frame
	var sorted := full.duplicate()
	sorted.sort()
	out.full_ms = sorted[sorted.size() / 2]
	out.full_readings_ms = Array(full)
	out.steady = (sorted[-1] - sorted[0]) / out.full_ms <= STEADY
	var line := "%s: full %.2f ms (%.2f to %.2f, %s), %d lamps" % [time, out.full_ms, sorted[0], sorted[-1], "steady" if out.steady else "NOT STEADY", out.lamps]
	for part: String in PARTS:
		line += " | %s %.2f" % [part, out.cost_ms[part]]
	print(line)
	return out


static func report_method() -> String:
	return RenderingServer.get_current_rendering_method()


## Shader -> its code, for every haze shader in the scene.
static func _dark_hazes(scene: Node) -> Dictionary:
	var out := {}
	for node: Node in scene.find_children("*", "GeometryInstance3D", true, false):
		var materials: Array = [(node as GeometryInstance3D).material_override]
		var mesh: Mesh = (node as MeshInstance3D).mesh if node is MeshInstance3D else \
			(node as MultiMeshInstance3D).multimesh.mesh if node is MultiMeshInstance3D and (node as MultiMeshInstance3D).multimesh != null else null
		if mesh != null:
			for surface in mesh.get_surface_count():
				materials.append((node as MeshInstance3D).get_active_material(surface) if node is MeshInstance3D else mesh.surface_get_material(surface))
		for material: Material in materials:
			if material is ShaderMaterial and (material as ShaderMaterial).shader != null and (material as ShaderMaterial).shader.code.contains(DARK_HAZE):
				out[(material as ShaderMaterial).shader] = (material as ShaderMaterial).shader.code
	return out


## Median GPU time of the main viewport, so one interrupted frame does not count.
func _gpu_ms() -> float:
	for i in SETTLE_FRAMES:
		await RenderingServer.frame_post_draw
	var samples := PackedFloat64Array()
	for i in _frames:
		await RenderingServer.frame_post_draw
		samples.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
	samples.sort()
	return samples[samples.size() / 2]

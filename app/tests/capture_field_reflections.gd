## VQ-07e. One official Forward+ process per lighting policy. Compare the
## images only when the flight, camera, light and graphics receipts agree.
extends SceneTree

const Main := preload("res://main.gd")
const SceneDetail := preload("res://render/scene_detail.gd")
const High := preload("res://render/high_graphics_profile.gd")
const Shadows := preload("res://render/shadow_settings.gd")
const Conditions := preload("res://render/world/conditions.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const World := preload("res://render/world/world.gd")
const SkyLight := preload("res://render/world/sky_light.gd")
const Evidence := preload("res://render/visual_evidence.gd")
const SIZE := Vector2i(1920, 1080)

var _flight: Main
var _out := ""
var _trial := OS.get_environment("OPENRC_RT_SKY")
var _pilot_fov: float
var _report := {"format": "VQ-07e", "frames": {}, "errors": []}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="): _out = arg.trim_prefix("--out=")
	_run.call_deferred()


func _run() -> void:
	if not High.active() or not _out.is_absolute_path() or DirAccess.dir_exists_absolute(_out) \
			or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Expected High Forward+ and --out=<fresh absolute directory>")
		quit(2)
		return
	_report.trial = _trial
	_report.graphics = High.describe()
	_report.driver = RenderingServer.get_current_rendering_driver_name()
	_report.engine = Engine.get_version_info().string
	root.size = SIZE
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	Conditions.session_preset = "evening" if "--flow" in OS.get_cmdline_user_args() else "day"
	_flight = Main.new()
	_flight.interactive_start = true
	_flight.user_args = PackedStringArray(["--soundscape=off"])
	_flight.sky_config = SkyConfig.for_preset("clear")
	root.add_child(_flight)
	_flight.set_process(false)
	if not _flight.startup_error.is_empty() or _flight.session == null:
		_report.errors.append("Flight setup failed " + _flight.startup_error)
		_finish()
		return
	var session := _flight.session
	session.set_physics_process(false)
	session.sim.set_physics_process(false)
	session.input_enabled = false
	_flight.recorder.detach()
	_flight.set_overlays_visible(false)
	_pilot_fov = _flight._camera.fov
	_report.aircraft = _flight.aircraft_id
	_report.livery = _flight.livery
	_report.conditions = Conditions.resolve()
	_report.detail = SceneDetail.level()
	_report.pits = _flight._capture_seed(_flight._user_args())
	_report.physics = session.stage_backend_status()
	_report.shadows = Shadows.describe()
	_report.scenery = _flight._field_node.has_node("Scenery")
	_report.msaa = root.msaa_3d
	_report.scale = root.scaling_3d_scale
	if _report.detail != "high" or not _report.scenery or _report.shadows.requested.shadow_technique != "auto" \
			or _flight._ray_tracing != null or root.scaling_3d_scale != 1.0 or root.msaa_3d != Viewport.MSAA_4X:
		_report.errors.append("Expected scenery, Automatic shadows, RT off, native scale and 4x MSAA")
	if _report.physics.identity.backend != "native" or _flight.aircraft_id != "jensen-das-ugly-stik-60":
		_report.errors.append("Expected the native Ugly Stik")
	await _sequence()
	_finish()


func _sequence() -> void:
	var session := _flight.session
	var sky := _flight._env.sky
	_present()
	await _frame("clear_first", 1)
	await _frame("clear", 20)
	session.sim.set_paused(true)
	var before := var_to_bytes(session.checkpoint())
	var edit := _flight.apply_sky_config(SkyConfig.for_preset("fair_cumulus"))
	if not edit.ok or not edit.get("changed", false) or _flight._env.sky != sky \
			or before != var_to_bytes(session.checkpoint()):
		_report.errors.append("Paused edit failed or changed physics or sky identity")
	_present()
	await _frame("fair_first", 1)
	await _frame("fair", 20)
	var start_hour := World.flow_hour()
	session.sim.set_paused(false)
	# Two opposed aileron pulses. Capture only completed 240 Hz ticks.
	var start_tick: int = session.sim.tick
	for frame in 36:
		session.commands.roll = 0.40 if frame < 10 else (-0.48 if frame < 29 else 0.32)
		for tick in 10:
			session.sim.inputs = session._inputs()
			if not session._session_after_input(): break
			session.sim.step()
		if session.sim.tick != start_tick + (frame + 1) * 10 or not session.crash.is_empty():
			_report.errors.append("Flight did not advance at frame %d" % frame)
			break
		_present()
		await _frame("bank_%02d" % frame, 1)
	if Conditions.session_preset == "evening" and (start_hour < 0 or World.flow_hour() <= start_hour):
		_report.errors.append("Evening sky did not advance")
	_present("pilot")
	await _frame("pilot", 20)
	_present("return")
	await _frame("return", 20)
	_present("club")
	await _frame("club", 20)


func _present(view := "underside") -> void:
	var sim: Node = _flight.session.sim
	var pose := _flight._pose_of(sim.state)
	var clock: float = sim.time()
	var camera := _flight._camera
	camera.fov = _pilot_fov
	_flight._render_pose(pose, _flight.session.surfaces(), TAU * clock * sim.aux[0] / 60.0)
	_pilot_fov = camera.fov
	if view == "underside":
		# Fixed world-space offset lets the airframe bank independently of the eye.
		camera.fov = 42.0
		camera.look_at_from_position(pose.pos + Vector3(1.15, -0.58, 1.88), pose.pos, Vector3.UP)
	elif view == "return":
		camera.fov = 32.0
		camera.look_at_from_position(pose.pos + Vector3(-1.4, 0.78, -3.1), pose.pos, Vector3.UP)
	elif view == "club":
		# SC-03 clubhouse_front in render axes. Includes porch shade and lit grass.
		camera.fov = 47.0
		camera.look_at_from_position(Vector3(7.4, 2.1, 6.8), Vector3(0, 1.9, 20.3), Vector3.UP)
	World.update(_flight._env, clock, _flight._render_wind(clock), pose.pos, camera)
	_flight._update_aircraft_lights(clock)
	_flight._present_ambient(true)


func _frame(label: String, draws: int, crop := Rect2i()) -> void:
	for i in draws:
		await RenderingServer.frame_post_draw
	var env := _flight._env
	var mat := env.sky.sky_material as ShaderMaterial
	var field: bool = mat.get_shader_parameter("field_hemisphere") == true
	var omit: bool = mat.get_shader_parameter("omit_solar_disc_in_ibl") == true
	var source := Environment.AMBIENT_SOURCE_SKY if _trial.begins_with("sky-") else Environment.AMBIENT_SOURCE_COLOR
	var contribution := 0.0 if _trial.begins_with("color-") else 1.0
	var natural := SkyLight.enabled and _trial.is_empty()
	if natural and SkyLight.by_direction():
		source = Environment.AMBIENT_SOURCE_SKY
	if env.ambient_light_sky_contribution != contribution or field != (natural or _trial.contains("-field")) \
			or omit != (natural or _trial not in ["", "stock-field"]) \
			or env.ambient_light_source != source or env.reflected_light_source != Environment.REFLECTION_SOURCE_SKY:
		_report.errors.append("Unexpected resolved light at " + label)
	var image := root.get_texture().get_image()
	var path := _out.path_join(label + ".png")
	if image == null or image.get_size() != SIZE:
		_report.errors.append("Missing 1080p capture " + label)
		return
	if crop.has_area():
		image = image.get_region(crop)
	if image.save_png(path) != OK:
		_report.errors.append("Cannot save capture " + label)
		return
	var sim: Node = _flight.session.sim
	var camera := _flight._camera
	_report.frames[label] = {
		"sha256": FileAccess.get_sha256(path), "tick": sim.tick, "paused": sim.paused,
		"state": Array(sim.state), "inputs": Array(sim.inputs), "exposure": env.tonemap_exposure,
		"hour": World.flow_hour(), "magnifier": _flight._magnifier != null and _flight._magnifier.shown,
		"camera": Evidence.transform(camera.global_transform), "fov": camera.fov,
		"light": Evidence.vector(_flight._sun.global_basis.z), "sun_energy": _flight._sun.light_energy,
		"preset": _flight.sky_config.preset, "seed": _flight.sky_config.seed, "ambient": source,
		"sky_contribution": env.ambient_light_sky_contribution, "field": field, "omit_disc": omit,
	}


func _finish() -> void:
	var file := FileAccess.open(_out.path_join("flight.json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ", true, true))
	file.close()
	print(_report.format, " ", _report.frames.size(), " captures, errors ", _report.errors)
	_flight.free()
	quit(0 if _report.errors.is_empty() else 1)

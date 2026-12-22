## VQ-07 · Full-frame visual review. One launch per mode, fresh output directory.
## Capture changed lighting on the real scene builders, never retime the simulation.
extends SceneTree

const High := preload("res://render/high_graphics_profile.gd")
const Atmosphere := preload("res://render/atmosphere.gd")
const SkyConfig := preload("res://environment/sky_appearance_config.gd")
const Lighting := preload("res://environment/time_of_day_config.gd")
const HomeScene := preload("res://ui/home_scene.gd")
const Workshop := preload("res://ui/workshop_preview.gd")
const Flight := preload("res://main.gd")
const Conditions := preload("res://render/world/conditions.gd")
const World := preload("res://render/world/world.gd")
const Circuit := preload("res://scenery/rc_track_option.gd")
const FieldDetail := preload("res://render/field_detail_preferences.gd")
const DisplayPreferences := preload("res://app_state/display_preferences.gd")
const Evidence := preload("res://render/visual_evidence.gd")
const SIZE := Vector2i(1920, 1080)
var _out := ""
var _ground := "full"
var _errors: Array[String] = []
var _frames := {}
var _physics := {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--ground_detail="):
			_ground = arg.trim_prefix("--ground_detail=")
	_run.call_deferred()


func _run() -> void:
	if _ground not in DisplayPreferences.GROUND_DETAILS or not High.active() \
			or not Atmosphere.sky_experiment.is_empty() or not Circuit.explicit().is_empty() \
			or not _out.is_absolute_path() \
			or DirAccess.dir_exists_absolute(_out) or DirAccess.make_dir_recursive_absolute(_out) != OK:
		printerr("Use High Forward+, leave sky and circuit overrides unset and provide a fresh --out directory")
		quit(2)
		return
	root.size = SIZE
	root.scaling_3d_scale = 1.0
	root.msaa_3d = Viewport.MSAA_4X
	FieldDetail.apply(self, {ground_detail = _ground})
	Conditions.session_preset = "day"
	# The native fixed-wing stage does not model circuit terrain. Keep the
	# default circuit installed for the world comparison and isolate the roll.
	var previous := Circuit.preference()
	Circuit.set_preference("off")
	await _field("club_field", true)
	Circuit.set_preference(previous)
	await _field("club_field")
	await _field("green_paradise")
	await _field("kyoto_pontocho")
	var home := HomeScene.new()
	root.add_child(home)
	await _shot("home", home.camera, home._environment)
	home.free()
	for path in ["res://vehicles/ground/ground_scene.gd", "res://vehicles/multirotor/multirotor_scene.gd"]:
		var scene: Node = load(path).new()
		scene.enable_audio = false
		scene.sky_config = SkyConfig.for_preset("fair_cumulus")
		root.add_child(scene)
		if not scene.startup_error.is_empty() or scene.camera == null or scene._environment == null:
			_errors.append(path + " failed to start: " + scene.startup_error)
		else:
			scene.process_mode = Node.PROCESS_MODE_DISABLED
			await _shot(scene.vehicle_id, scene.camera, scene._environment)
		scene.free()
	var studio := Workshop.new()
	studio.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(studio)
	await process_frame
	studio.set_aircraft("jensen-das-ugly-stik-60", 1.0)
	await _shot("studio", studio._camera, studio._preview_environment)
	studio.set_preview_night(true)
	await _shot("studio_night", studio._camera, studio._preview_environment)
	studio.free()
	var file := FileAccess.open(_out.path_join("frames.json"), FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify({mode = High.daylight, ground = _ground, graphics = High.describe(), frames = _frames,
		physics = _physics, errors = _errors, engine = Engine.get_version_info().string}, "  ", true, true))
	file.close()
	print("Daylight ", High.daylight, " frames=", _frames.size(), " errors=", _errors)
	quit(0 if _errors.is_empty() else 1)


func _field(site: String, roll_only := false) -> void:
	var flight := Flight.new()
	flight.interactive_start = true
	flight.landscape_id = site
	flight.user_args = PackedStringArray(["--soundscape=off"])
	flight.sky_config = SkyConfig.for_preset("fair_cumulus")
	root.add_child(flight)
	if not flight.startup_error.is_empty() or flight.session == null:
		_errors.append("Flight startup " + flight.startup_error)
		flight.free()
		return
	flight.process_mode = Node.PROCESS_MODE_DISABLED
	flight.recorder.detach()
	flight.set_overlays_visible(false)
	flight.session.sim.set_paused(true)
	var checkpoint := var_to_bytes(flight.session.checkpoint())
	var pose := flight._pose_of(flight.session.sim.state)
	flight._render_pose(pose, flight.session.surfaces(), 0.0)
	var cam := flight._camera
	var env := flight._env
	var sky := env.sky
	if roll_only:
		await _roll(flight)
		flight.free()
		return
	if site == "kyoto_pontocho":
		await _shot("kyoto_pilot", cam, env)
		await _shot("kyoto", cam, env, Vector3(-109, 34, -9), Vector3(70, 8, -78), 55)
		await _shot("kyoto_grove", cam, env, Vector3(-116, 53, 385), Vector3(-151, 1, 492), 52)
		flight.free()
		return
	if site == "green_paradise":
		await _shot("green", cam, env, Vector3(66, 28, 9), Vector3(0, 0, -15), 52)
		flight.free()
		return
	if flight._rc_track.is_empty():
		_errors.append("Club circuit missing")
	await _shot("pilot", cam, env)
	await _shot("airborne", cam, env, pose.pos + Vector3(1.4, 0.62, 2.5), pose.pos, 40)
	await _shot("over_club", cam, env, Vector3(37, 42, 82), Vector3(0, 7, -35), 54)
	await _shot("track", cam, env, Vector3(22, 15, -25), Vector3(0, 0, -45), 56)
	await _shot("path", cam, env, Vector3(11, 1.3, 15), Vector3(18, 0, 13.8), 48)
	await _shot("verge", cam, env, Vector3(46, 1.25, -5), Vector3(31, 0, -10), 48)
	await _shot("final", cam, env, Vector3(76, 4, -14), Vector3(-17, 0, -15), 41)
	await _shot("strip", cam, env, Vector3(40, 27, 9), Vector3(3, 0, -16), 48)
	await _shot("reverse", cam, env, Vector3(-76, 4, -14), Vector3(17, 0, -15), 41)
	await _shot("base", cam, env, Vector3(25, 74, 106), Vector3(-5, 1, -22), 40)
	await _shot("harvest", cam, env, Vector3(270, 64, -606), Vector3(358, 0, -702), 52)
	await _shot("valley", cam, env, Vector3(181, 212, 118), Vector3(659, 0, -189), 53)
	await _shot("wood", cam, env, Vector3(-130, 59, 255), Vector3(-65, 4, 414), 52)
	await _shot("foothills", cam, env, Vector3(354, 128, -416), Vector3(956, 19, -607), 45)
	await _shot("hedges", cam, env, Vector3(513, 19, -568), Vector3(396, 7, -693), 45)
	await _shot("runway", cam, env, Vector3(12, 1.1, 43), Vector3(15, 4, -30), 50)
	await _shot("shelter", cam, env, Vector3(7.4, 2.1, 6.8), Vector3(0, 1.9, 20.3), 47)
	await _shot("lake", cam, env, Vector3(113, 1.5, -78), Vector3(130, -0.45, -112), 58)
	for weather in ["clear", "broken", "fair_cumulus"]:
		if not flight.apply_sky_config(SkyConfig.for_preset(weather)).ok:
			_errors.append("Failed sky edit " + weather)
		await _shot(weather, cam, env, Vector3(13, 3, 27), Vector3(-32, 15, 53), 60)
	for hour in [17.6, 22.0]:
		var config := Lighting.defaults()
		config.mode = "astronomical"
		config.local_seconds = roundi(hour * 3600.0)
		if not flight.apply_lighting_config(config).ok:
			_errors.append("Failed time edit")
		await _shot("low_sun" if hour < 18 else "night", cam, env,
			Vector3(35, 6, 0), Vector3(-8, 5, 8), 50)
	if not flight.apply_lighting_config(Lighting.defaults()).ok or env.sky != sky:
		_errors.append("Failed day return")
	await _shot("returned", cam, env, Vector3(12, 1.1, 43), Vector3(15, 4, -30), 50)
	if checkpoint != var_to_bytes(flight.session.checkpoint()):
		_errors.append("Lighting changed the flight checkpoint")
	flight.free()


## Sample the same 240 Hz roll through the stock pilot rig in each launch.
## These are synchronized poses, not a measurement of presentation cadence.
func _roll(flight: Flight) -> void:
	var session := flight.session
	_physics = session.stage_backend_status()
	if _physics.identity.backend != "native" or flight.aircraft_id != "jensen-das-ugly-stik-60":
		_errors.append("Expected native Ugly Stik for the roll")
		return
	var sim: Node = session.sim
	sim.set_paused(false)
	session.commands.roll = 1.0
	for i in 8:
		for tick in 40:
			sim.inputs = session._inputs()
			if not session._session_after_input():
				break
			sim.step()
		if sim.tick != 40 * (i + 1) or not session.crash.is_empty():
			_errors.append("Roll interrupted at sample %d" % i)
			return
		var pose := flight._pose_of(sim.state)
		var clock: float = sim.time()
		flight._render_pose(pose, session.surfaces(), TAU * clock * sim.aux[0] / 60.0)
		World.update(flight._env, clock, flight._render_wind(clock), pose.pos, flight._camera)
		flight._update_aircraft_lights(clock)
		flight._present_ambient(true)
		await _shot("roll_%02d" % i, flight._camera, flight._env)
	sim.set_paused(true)


func _shot(label: String, camera: Camera3D, env: Environment, eye := Vector3.ZERO,
		target := Vector3.ZERO, angle := 0.0) -> void:
	if angle > 0.0:
		camera.fov = angle
		camera.look_at_from_position(eye, target, Vector3.UP)
	for i in 24:
		await RenderingServer.frame_post_draw
	if FieldDetail.ground_detail() != _ground:
		_errors.append("Ground detail changed at " + label)
	var image := root.get_texture().get_image()
	var path := _out.path_join(label + ".png")
	if image == null or image.get_size() != SIZE or image.save_png(path) != OK:
		_errors.append("Invalid capture " + label)
		return
	if env.background_mode == Environment.BG_SKY:
		var lit := High.daylight != "off" and label != "night"
		var mat := env.sky.sky_material as ShaderMaterial
		var scale: Variant = mat.get_shader_parameter("column_scale")
		if (scale != null and float(scale) > 0.0) != lit \
				or (mat.get_shader_parameter("field_hemisphere") == true) != lit \
				or env.ssil_enabled != (lit and High.daylight == "bounce"):
			_errors.append("Incorrect response " + label)
	_frames[label] = {camera = Evidence.transform(camera.global_transform), fov = camera.fov,
		exposure = env.tonemap_exposure, white = env.tonemap_white, bounce = env.ssil_enabled,
		ambient = env.ambient_light_sky_contribution, sha256 = FileAccess.get_sha256(path)}

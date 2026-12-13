## SC-RAINBOW. Compare a naturally scheduled shower and a dry interval with the
## Club ridges, solar geometry, exposure and pilot camera held fixed.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Field := preload("res://data/field_loader.gd")
const Ground := preload("res://render/ground.gd")
const Horizon := preload("res://render/horizon.gd")
const MountainShower := preload("res://render/weather/mountain_shower.gd")
const NativeStage := preload("res://sim/native_stage.gd")
const PilotCamera := preload("res://render/pilot_camera.gd")
const Preferences := preload("res://app_state/preferences.gd")
const RainModel := preload("res://render/lens/rain_model.gd")
const Ridges := preload("res://render/landscape_upgrade/ridges.gd")
const TreeLine := preload("res://render/treeline.gd")
const ViewportColor := preload("res://render/viewport_color.gd")
const World := preload("res://render/world/world.gd")

const SOLAR_ARGS := ["--date=2026-02-15", "--time=12:12", "--lat=62", "--lon=0", "--utc_offset=0"]
const FLIGHT_ARGS := ["--quick-flight", "--aircraft=jensen-das-ugly-stik-60", "--physics-backend=native",
	"--weather=calm", "--look_az=0", "--look_el=12", "--autozoom=0"]
const SIZE := Vector2i(1920, 1080)
const WINTER_ARG := "--time_of_day=winter_noon"

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	root.size = SIZE
	var output := OS.get_environment("OPENRC_MOUNTAIN_CAPTURE")
	var headless := DisplayServer.get_name() == "headless"
	# A flight launched without a solar override exercises the Home → Fly path.
	var from_home: bool = headless and not Conditions.resolve().get("time_of_day", false)
	if not headless or from_home:
		if output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output) != OK:
			printerr("Set OPENRC_MOUNTAIN_CAPTURE to a fresh output directory.")
			quit(1)
			return
	if headless:
		await _flight(from_home, output)
		return
	var native := NativeStage.library_status(true)
	if not native.ok or not MountainShower.supported():
		printerr("Qualified native mountain shower unavailable: ", native.reason)
		quit(1)
		return
	await _render(output)

func _flight(from_home: bool, output: String) -> void:
	var host: Node
	var flight: Node
	if from_home:
		var app: Node = load("res://app_root.tscn").instantiate()
		host = app
		app.user_args = PackedStringArray()
		app.preferences_path = output.path_join("preferences.cfg")
		var prefs: Dictionary = Preferences.DEFAULTS.duplicate(true)
		prefs.check_updates = false
		prefs.first_flight_hint_seen = true
		if Preferences.save_to(app.preferences_path, prefs) != OK:
			app.free()
			quit(1)
			return
		root.add_child(app)
		await process_frame
		if app.home != null:
			app.home.time_requested.emit("winter_noon")
			app.home.fly_button.pressed.emit()
		flight = app.flight
		if flight == null or not flight.interactive_start or Conditions.session_preset != "winter_noon":
			printerr("Home could not launch the stock Club flight with the boreal winter sky.")
			app.free()
			quit(1)
			return
	else:
		flight = load("res://main.tscn").instantiate()
		host = flight
		var args := PackedStringArray(FLIGHT_ARGS)
		args.append_array(["--sky=fair_cumulus", "--cloud-seed=25"])
		args.append_array(OS.get_cmdline_user_args())
		flight.set_user_args(args)
		root.add_child(flight)
	for frame in 1200:
		if flight.startup_complete or not flight.startup_error.is_empty():
			break
		await process_frame
	await process_frame
	var effect: Node3D = flight._mountain_shower
	var backend := ""
	if flight.startup_complete:
		backend = str(flight.session.stage_backend_identity().get("backend", ""))
	var ok: bool = backend == "native" and is_instance_valid(effect) \
			and effect.get_parent().has_node("DistantRidges") \
			and RainModel.rate_for_preset(flight.sky_config.preset) == 0.0
	if ok and from_home:
		# Keep this flight's 240 Hz native solver running through the normal first
		# wet window. The renderer consumes the accepted simulation clock.
		ok = not effect.visible and effect.get_child_count() == 0
		for _tick in 96 * 240:
			if flight.session.sim.time() >= 96.0 or not flight.session.sim.fault_reason.is_empty():
				break
			flight.session.sim.step()
		flight._present_ambient()
		ok = ok and flight.session.sim.time() >= 96.0 and flight.session.sim.fault_reason.is_empty()
	if ok:
		ok = effect.is_visible_in_tree() and effect.get_child_count() == 1
	if flight.startup_complete:
		var sun := _sun_direction(flight._env)
		var elevation := rad_to_deg(asin(sun.y))
		ok = ok and sun.z > 0.96 and elevation > 15.0 and elevation < 16.0
		print("Actual sky sun=", sun, " elevation_deg=", elevation)
		print("Club field camera vertical_fov=", flight._camera.fov, " accepted_seconds=", flight.session.sim.time(),
			" sky=", flight.sky_config.preset, " seed=", flight.sky_config.seed)
	print("Club flight from_home=", from_home, " backend=", backend, " mountain_shower=", effect, " startup_error=", flight.startup_error)
	host.free()
	print("SC-RAINBOW flight failures=", int(not ok))
	quit(int(not ok))

func _render(output: String) -> void:
	var field: Dictionary = Field.load_from().field
	var winter := OS.get_cmdline_user_args().has(WINTER_ARG)
	var solar_args := PackedStringArray([WINTER_ARG]) if winter else PackedStringArray(SOLAR_ARGS)
	var sky := SkyConfig.defaults() if winter else SkyConfig.for_preset("fair_cumulus")
	var wet_s := 96.0 if winter else 0.0
	var dry_s := 0.0 if winter else 60.0
	if not winter:
		sky.seed = 25
	if not Atmosphere.configure_appearance(sky):
		printerr("Sky configuration unavailable")
		quit(1)
		return
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := PilotCamera.create(scene, field.pilot)
	PilotCamera.look(camera, 0.0, 12.0)
	var conditions := Conditions.resolve(solar_args)
	var world := World.build(scene, field, _foreground.bind(scene, field), conditions, {}, {field_lighting="off", campfire=false})
	var env: Environment = world.environment
	World.update(env, wet_s, Vector3.ZERO, null, camera)
	var shower := MountainShower.new()
	scene.add_child(shower)
	shower.present(env, camera, sky, wet_s)
	var wet := await _frame()
	var forming: Image
	if winter:
		shower.present(env, camera, sky, 76.0)
		forming = await _frame()
	shower.present(env, camera, sky, dry_s)
	var dry := await _frame()
	shower.hide()
	var baseline := await _frame()
	var sun := _sun_direction(env)
	var record := {
		resolution=[wet.get_width(), wet.get_height()], vertical_fov=camera.fov,
		camera=var_to_str(camera.global_transform), renderer=RenderingServer.get_current_rendering_method(),
		adapter=RenderingServer.get_video_adapter_name(), engine=Engine.get_version_info().string,
		hdr_2d=root.use_hdr_2d, exposure=env.tonemap_exposure, sun=var_to_str(sun), field=field.id, preset=sky.preset, sky_seed=sky.seed,
		solar_args=solar_args, wet_seconds=wet_s, dry_seconds=dry_s,
		pilot_rain_mm_h=RainModel.rate_for_preset(sky.preset), dry_matches_hidden=dry.get_data() == baseline.get_data()
	}
	# The lowest quarter contains terrain and tree silhouettes in front of the shower.
	var foreground := Rect2i(0, floori(SIZE.y * 0.75), SIZE.x, floori(SIZE.y * 0.25))
	record.foreground_matches = wet.get_region(foreground).get_data() == dry.get_region(foreground).get_data()
	var ok: bool = wet.get_size() == SIZE and record.dry_matches_hidden and record.foreground_matches \
			and record.pilot_rain_mm_h == 0.0
	var samples: Array[Dictionary] = []
	for bearing: float in [-52.0, 0.0, 52.0]:
		var outer := _edge_delta(camera, wet, dry, sun, bearing, 42.0)
		var inner := _edge_delta(camera, wet, dry, sun, bearing, 40.9)
		var band := (outer.r - outer.b) - (inner.r - inner.b)
		samples.append({bearing_deg=bearing, red_blue_edge_difference=band})
		ok = ok and band > 2.0 / 255.0
	record.band_samples = samples
	if winter:
		# At half strength the crown should have gained colour since dry but
		# still be dimmer than the same camera sees once the shower has formed.
		var half_red := _edge_delta(camera, forming, dry, sun, 0.0, 42.0).r
		var full_red := _edge_delta(camera, wet, dry, sun, 0.0, 42.0).r
		record.forming_seconds = 76.0
		record.forming_to_full_red = half_red / maxf(full_red, 0.0001)
		ok = ok and record.forming_to_full_red > 0.1 and record.forming_to_full_red < 0.9
		ok = forming.save_png(output.path_join("ridge-forming.png")) == OK and ok
	for name: String in ["wet", "dry"]:
		var frame := wet if name == "wet" else dry
		ok = frame.save_png(output.path_join("ridge-" + name + ".png")) == OK and ok
	var manifest := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	if manifest != null:
		manifest.store_string(JSON.stringify(record, "  ") + "\n")
	print("Mountain shower ", JSON.stringify(record))
	scene.free()
	print("SC-RAINBOW ridge failures=", int(not ok or manifest == null))
	quit(int(not ok or manifest == null))

func _foreground(scene: Node3D, field: Dictionary) -> void:
	var terrain := MeshInstance3D.new()
	terrain.mesh = Horizon.mesh()
	var grass := Ground.grass_material()
	Ground.configure_surfaces(grass, field.surfaces)
	terrain.material_override = grass
	scene.add_child(terrain)
	scene.add_child(Ridges.build())
	for object: Dictionary in field.objects:
		if object.type == "treeline":
			scene.add_child(TreeLine.build(object, field.pilot))

func _sun_direction(env: Environment) -> Vector3:
	var material := env.sky.sky_material as ShaderMaterial
	var key := &"disc_dir" if material.get_shader_parameter(&"disc_cloud_occlusion") else &"sun_dir"
	return material.get_shader_parameter(key)

func _edge_delta(camera: Camera3D, wet: Image, dry: Image, sun: Vector3, bearing: float, radius: float) -> Color:
	var axis := -sun.normalized()
	var right := axis.cross(Vector3.UP).normalized()
	var up := right.cross(axis).normalized()
	var total := Color(0, 0, 0, 0)
	for step in range(-4, 5):
		var roll := deg_to_rad(bearing + step)
		var radial := up * cos(roll) + right * sin(roll)
		var ray := axis * cos(deg_to_rad(radius)) + radial * sin(deg_to_rad(radius))
		var xy := Vector2i(camera.unproject_position(camera.global_position + ray * 5000.0))
		if Rect2i(Vector2i.ZERO, SIZE).has_point(xy):
			total += wet.get_pixelv(xy) - dry.get_pixelv(xy)
	return total / 9.0

func _frame() -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return ViewportColor.display_image(root.get_texture().get_image(), root.use_hdr_2d)

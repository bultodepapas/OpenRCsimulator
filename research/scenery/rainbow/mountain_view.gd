## SC-RAINBOW. Compare a naturally scheduled distant shower with a dry interval,
## keeping the Club ridges, the sky, the light, the exposure and the pilot pose fixed.
extends SceneTree

const Atmosphere := preload("res://render/atmosphere.gd")
const CameraFrames := preload("res://render/frames.gd")
const Conditions := preload("res://render/world/conditions.gd")
const Field := preload("res://data/field_loader.gd")
const Ground := preload("res://render/ground.gd")
const Horizon := preload("res://render/horizon.gd")
const Ridges := preload("res://render/landscape_upgrade/ridges.gd")
const TreeLine := preload("res://render/treeline.gd")
const World := preload("res://render/world/world.gd")
const SolarArgs := ["--date=2026-02-15", "--time=12:12", "--lat=62", "--lon=0", "--utc_offset=0"]
const SIZE := Vector2i(1920, 1080)
const WET_TIME := 0.0
const DRY_TIME := 60.0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var output := OS.get_environment("OPENRC_MOUNTAIN_CAPTURE")
	if DisplayServer.get_name() == "headless":
		printerr("The mountain capture requires a rendered display.")
		quit(1)
		return
	if output.is_empty() or DirAccess.dir_exists_absolute(output) or DirAccess.make_dir_recursive_absolute(output) != OK:
		printerr("Set OPENRC_MOUNTAIN_CAPTURE to a fresh capture directory.")
		quit(1)
		return
	root.size = SIZE
	var field: Dictionary = Field.load_from().field
	var sky := SkyConfig.for_preset("fair_cumulus")
	sky.seed = 10
	var conditions := Conditions.resolve(PackedStringArray(SolarArgs))
	if not conditions.time_of_day or not Atmosphere.configure_appearance(sky):
		printerr("Sky or solar configuration unavailable")
		quit(1)
		return
	var scene := Node3D.new()
	root.add_child(scene)
	var camera := Camera3D.new()
	scene.add_child(camera)
	camera.position = CameraFrames.ned_to_render([field.pilot.north, field.pilot.east,
		field.pilot.down - field.pilot.eye_height])
	camera.rotation.x = deg_to_rad(12.0)
	camera.far = 21000.0
	camera.fov = 60.0
	camera.make_current()
	var world := World.build(scene, field, _foreground.bind(scene, field), conditions, {},
		{field_lighting="off", campfire=false})
	var env: Environment = world.environment
	World.update(env, WET_TIME, Vector3.ZERO, null, camera)
	var presenter := load("res://render/weather/mountain_shower.gd")
	if not presenter.supported():
		printerr("The qualified native ambient binding must be loaded before rendering.")
		quit(1)
		return
	var shower: Node3D = presenter.new()
	scene.add_child(shower)
	shower.call("present", env, camera, sky, WET_TIME)
	var wet := await _frame()
	shower.call("present", env, camera, sky, DRY_TIME)
	var dry := await _frame()
	shower.hide()
	var baseline := await _frame()

	var material := env.sky.sky_material as ShaderMaterial
	var sun: Vector3 = material.get_shader_parameter(&"disc_dir" if material.get_shader_parameter(&"disc_cloud_occlusion") else &"sun_dir")
	var record := {resolution=[wet.get_width(),wet.get_height()], vertical_fov=camera.fov, camera=var_to_str(camera.global_transform),
		renderer=RenderingServer.get_current_rendering_method(), adapter=RenderingServer.get_video_adapter_name(),
		engine=Engine.get_version_info().string, exposure=env.tonemap_exposure, sun=var_to_str(sun),
		field=field.id, preset=sky.preset, sky_seed=sky.seed, solar_args=SolarArgs, wet_seconds=WET_TIME, dry_seconds=DRY_TIME,
		dry_matches_hidden=dry.get_data()==baseline.get_data()}
	var ok: bool = wet.get_size()==SIZE and record.dry_matches_hidden and wet.get_data()!=dry.get_data()
	# At the same angle from the antisolar axis, the different bearings must all
	# see the rainbow. This rejects a single vivid patch in a wide empty sky.
	var samples: Array[Dictionary] = []
	for bearing: float in [-52.0, 0.0, 52.0]:
		var outer := _edge_delta(camera, wet, dry, sun, bearing, 42.0)
		var inner := _edge_delta(camera, wet, dry, sun, bearing, 40.9)
		var band := (outer.r-outer.b) - (inner.r-inner.b)
		samples.append({bearing_deg=bearing, red_blue_edge_difference=band})
		ok = ok and band > 2.0 / 255.0
	record.band_samples=samples
	for name: String in ["wet", "dry"]:
		var frame := wet if name=="wet" else dry
		ok = frame.save_png(output.path_join("ridge-"+name+".png")) == OK and ok
	var manifest := FileAccess.open(output.path_join("capture.json"), FileAccess.WRITE)
	if manifest != null:
		manifest.store_string(JSON.stringify(record, "  ")+"\n")
	print("Mountain shower ", JSON.stringify(record))
	scene.free()
	print("SC-RAINBOW ridge failures=", int(not ok or manifest==null))
	quit(int(not ok or manifest==null))

func _foreground(scene: Node3D, field: Dictionary) -> void:
	var terrain := MeshInstance3D.new()
	terrain.mesh = Horizon.mesh()
	var ground := Ground.grass_material()
	Ground.configure_surfaces(ground, field.surfaces)
	terrain.material_override = ground
	scene.add_child(terrain)
	scene.add_child(Ridges.build())
	for object: Dictionary in field.objects:
		if object.type=="treeline":
			scene.add_child(TreeLine.build(object, field.pilot))

func _edge_delta(camera: Camera3D, wet: Image, dry: Image, sun: Vector3, bearing: float, radius: float) -> Color:
	var axis := -sun.normalized()
	var right := axis.cross(Vector3.UP).normalized()
	var up := right.cross(axis).normalized()
	var total := Color(0,0,0,0)
	for step in range(-4,5):
		var roll := deg_to_rad(bearing+step)
		var radial := up*cos(roll)+right*sin(roll)
		var ray := axis*cos(deg_to_rad(radius))+radial*sin(deg_to_rad(radius))
		var xy := Vector2i(camera.unproject_position(camera.global_position+ray*5000.0))
		if Rect2i(Vector2i.ZERO,SIZE).has_point(xy):
			total += wet.get_pixelv(xy)-dry.get_pixelv(xy)
	return total/9.0

func _frame() -> Image:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## VQ-RT-P1 probe: does an engine with a built-in path tracer (the NVIDIA RTX fork) render the game's aircraft?
## Run with the application as project on that engine:
##   <fork godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--spp=4] [--bounces=3] [--denoiser=0]
##       [--settle=90] [--night=1]
## Each view is captured with rasterization and with path tracing. The report lists the engine's path-tracing
## properties and the measured frame time of both modes. All path-tracing members are set by name, so the script
## parses on an engine without them and reports that instead.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _spp := 4
var _bounces := 3
var _denoiser := 0
var _settle := 90
var _night := false
var _frame := 0
var _step := 0
var _wait := 0
var _camera: Camera3D
var _settings: Environment
var _views: Array = []
var _failed := ""
var _times: Array = []
var _report := {"step": "VQ-RT-P1 path-tracer probe", "format": 1, "captures": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--spp="):
			_spp = clampi(int(argument.trim_prefix("--spp=")), 1, 64)
		elif argument.begins_with("--bounces="):
			_bounces = clampi(int(argument.trim_prefix("--bounces=")), 1, 16)
		elif argument.begins_with("--denoiser="):
			_denoiser = int(argument.trim_prefix("--denoiser="))
		elif argument.begins_with("--settle="):
			_settle = clampi(int(argument.trim_prefix("--settle=")), 4, 2000)
		elif argument.begins_with("--night="):
			_night = argument.trim_prefix("--night=") == "1"


func _process(delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		_build_scene()
		return false
	if _frame < 6:
		return false
	if _wait > 0:
		_wait -= 1
		if _wait < _settle / 2:
			_times.append(delta * 1000.0)
		return false
	var total := _views.size() * 2
	if _step > 0:
		var done := _step - 1
		_capture("%s-%s" % [_views[done / 2].name, "pathtraced" if done % 2 == 1 else "raster"])
	if _step >= total:
		return _finish()
	var view: Dictionary = _views[_step / 2]
	_camera.look_at_from_position(view.eye, view.target, Vector3.UP)
	_settings.set(&"pathtracing_enabled", _step % 2 == 1)
	_times.clear()
	_step += 1
	_wait = _settle
	return false


func _build_scene() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	_settings = Environment.new()
	var members := {}
	for property: Dictionary in _settings.get_property_list():
		var name := String(property.name)
		if name.begins_with("pathtracing"):
			members[name] = _settings.get(name)
	_report["engine"] = Engine.get_version_info().get("string", "")
	_report["pathtracing_members"] = members
	if not members.has("pathtracing_enabled"):
		_failed = "this engine has no Environment.pathtracing_enabled"
		return
	var sky := Sky.new()
	var material := ProceduralSkyMaterial.new()
	if _night:
		material.sky_top_color = Color(0.01, 0.012, 0.02)
		material.sky_horizon_color = Color(0.02, 0.022, 0.03)
		material.ground_bottom_color = Color(0.005, 0.005, 0.005)
		material.ground_horizon_color = Color(0.02, 0.022, 0.03)
	sky.sky_material = material
	_settings.background_mode = Environment.BG_SKY
	_settings.sky = sky
	_settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_settings.set(&"pathtracing_samples_per_pixel", _spp)
	_settings.set(&"pathtracing_max_bounces", _bounces)
	_settings.set(&"pathtracing_denoiser", _denoiser)
	environment.environment = _settings
	world.add_child(environment)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, 35.0, 0.0)
	sun.light_angular_distance = 0.53
	sun.shadow_enabled = true
	sun.light_energy = 0.0 if _night else 1.2
	sun.visible = not _night
	world.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.42, 0.46, 0.36)
	tarmac.roughness = 0.9
	ground.material_override = tarmac
	world.add_child(ground)

	# A glossy panel and a red wall beside the aircraft: reflection and colour bleed are the path tracer's own terms.
	var wall := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(0.1, 1.2, 3.0)
	wall.mesh = box
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.8, 0.12, 0.1)
	wall.material_override = paint
	wall.position = Vector3(1.6, 0.6, 0.0)
	world.add_child(wall)
	var panel := MeshInstance3D.new()
	var slab := BoxMesh.new()
	slab.size = Vector3(2.0, 0.02, 2.0)
	panel.mesh = slab
	var gloss := StandardMaterial3D.new()
	gloss.albedo_color = Color(0.05, 0.05, 0.06)
	gloss.roughness = 0.08
	gloss.metallic = 0.0
	panel.material_override = gloss
	panel.position = Vector3(-1.9, 0.011, 1.2)
	world.add_child(panel)

	var airplane: Dictionary = Airplane.build(_aircraft)
	var model := airplane.get("root") as Node3D
	if model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(model)
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(model)
	var bounds: AABB = shape.get("bounds", AABB())
	model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), Vector3(0, -bounds.position.y + 0.002, 0))

	if _night:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(-3.0, 4.0, 2.0)
		lamp.spot_range = 30.0
		lamp.spot_angle = 35.0
		lamp.light_energy = 12.0
		lamp.light_color = Color(1.0, 0.93, 0.8)
		lamp.shadow_enabled = true
		world.add_child(lamp)
		lamp.look_at(model.position, Vector3.UP)

	_camera = Camera3D.new()
	_camera.fov = 40.0
	world.add_child(_camera)
	_camera.current = true
	var centre := model.position
	_views = [
		{"name": "three-quarter", "eye": centre + Vector3(-2.6, 1.3, 2.4), "target": centre + Vector3(0.0, -0.1, 0.0)},
		{"name": "low-side", "eye": centre + Vector3(-2.8, 0.25, 0.6), "target": centre + Vector3(0.0, -0.15, 0.0)},
	]
	_report["scene"] = {"aircraft": _aircraft, "spp": _spp, "bounces": _bounces, "denoiser": _denoiser,
			"settle_frames": _settle, "night": _night}


func _capture(name: String) -> void:
	var image := root.get_texture().get_image()
	var entry := {"name": name, "frames_timed": _times.size()}
	if not _times.is_empty():
		var sorted := _times.duplicate()
		sorted.sort()
		entry["frame_ms_p50"] = snappedf(float(sorted[sorted.size() / 2]), 0.01)
		entry["frame_ms_max"] = snappedf(float(sorted[sorted.size() - 1]), 0.01)
	if image != null and _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		entry["file"] = name + ".png"
		entry["save_error"] = image.save_png(_out.path_join(name + ".png"))
	(_report.captures as Array).append(entry)


func _finish() -> bool:
	if _failed != "":
		_report["error"] = _failed
		printerr("p1 probe: " + _failed)
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "  ") + "\n")
	print("p1 probe ", JSON.stringify(_report))
	quit(1 if _failed != "" else 0)
	return true

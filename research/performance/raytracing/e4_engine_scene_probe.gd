## VQ-RT-E4 probe: the engine-owned caster scene of lane patch 0006.
## Run with the application as project on a lane engine started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>|none] [--samples=8]
## A box and, unless `--aircraft=none`, one aircraft are marked as casters with their own shadow casting off, so any
## shadow in the capture comes from the engine's scene. The report holds the engine status and a lit-against-shadowed
## luminance check under the box.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")

const SETTLE := 12

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _samples := 8
var _frame := 0
var _camera: Camera3D
var _sun: DirectionalLight3D
var _marked := 0
var _failed := ""
var _report := {"step": "VQ-RT-E4 engine scene probe", "format": 1}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 16)


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if not RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
			_failed = "this engine has no engine-owned caster scene"
			return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "scene queries are not enabled on this engine"
			return _finish()
		_build_scene()
		return false
	if _frame < 3:
		return false
	# The sun and sample count are sent every frame, as the application's controller does.
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z, 0.004625, _samples,
			PackedVector4Array(), _frame)
	if _frame == 3 + SETTLE:
		_capture("engine-scene")
		_report["status"] = RenderingServer.call(&"openrc_rt_get_status")
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
		return false
	if _frame == 3 + SETTLE * 2:
		_capture("disabled")
		_report["status_disabled"] = RenderingServer.call(&"openrc_rt_get_status")
		return _finish()
	return false


func _build_scene() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.55, 0.65, 0.8)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.5, 0.55, 0.65)
	settings.ambient_light_energy = 0.4
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment = settings
	world.add_child(environment)

	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	_sun.shadow_enabled = true
	world.add_child(_sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(60, 60)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.5, 0.52, 0.5)
	ground.material_override = tarmac
	world.add_child(ground)

	var box := MeshInstance3D.new()
	box.mesh = BoxMesh.new()
	box.position = Vector3(-3.0, 1.5, 0.0)
	world.add_child(box)
	_mark(box)

	if _aircraft != "none":
		var airplane: Dictionary = Airplane.build(_aircraft)
		var model := airplane.get("root") as Node3D
		if model == null:
			_failed = "aircraft did not build: " + _aircraft
			return
		world.add_child(model)
		model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), Vector3(2.5, 1.2, 0.0))
		for node: Node in model.find_children("*", "MeshInstance3D", true, false):
			_mark(node as MeshInstance3D)

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0.0, 6.0, 10.0), Vector3(0.0, 0.3, 0.0), Vector3.UP)

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	_report["scene"] = {"aircraft": _aircraft, "samples": _samples, "marked_instances": _marked}


## Casters leave the shadow maps, as the application's ownership rule does, so the capture shows only traced shadows.
func _mark(mesh: MeshInstance3D) -> void:
	if mesh == null or mesh.mesh == null or not mesh.is_visible_in_tree():
		return
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	RenderingServer.call(&"instance_set_openrc_rt_caster", mesh.get_instance(), true)
	_marked += 1


func _capture(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	# The box at (-3, 1.5, 0) with the sun from rotation (-50, 30): its shadow falls along -sun.z on the ground.
	var toward_sun := _sun.global_transform.basis.z
	var shadow_point := Vector3(-3.0, 0.0, 0.0) - toward_sun * (1.5 / maxf(toward_sun.y, 0.05))
	shadow_point.y = 0.0
	var lit_point := Vector3(-3.0, 0.0, 4.0)
	var entry := {"shadow_luminance": _luminance(image, shadow_point), "lit_luminance": _luminance(image, lit_point)}
	entry["ratio"] = snappedf(float(entry.shadow_luminance) / maxf(float(entry.lit_luminance), 1e-6), 0.001)
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		entry["file"] = name + ".png"
		entry["save_error"] = image.save_png(_out.path_join(name + ".png"))
	_report[name] = entry


func _luminance(image: Image, world_point: Vector3) -> float:
	var pixel := _camera.unproject_position(world_point)
	var x := clampi(int(pixel.x), 2, image.get_width() - 3)
	var y := clampi(int(pixel.y), 2, image.get_height() - 3)
	var total := 0.0
	for dy: int in range(-2, 3):
		for dx: int in range(-2, 3):
			total += image.get_pixel(x + dx, y + dy).get_luminance()
	return snappedf(total / 25.0, 0.0001)


func _finish() -> bool:
	if _failed != "":
		_report["error"] = _failed
		printerr("e4 probe: " + _failed)
	elif _report.has("engine-scene") and _report.has("disabled"):
		# Traced: the box's shadow is darker than lit ground. Disabled: no shadow at all, since the casters are off.
		_report["ok"] = float(_report["engine-scene"].ratio) < 0.85 and float(_report["disabled"].ratio) > 0.95
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "  ") + "\n")
	print("e4 probe ", JSON.stringify(_report))
	quit(1 if _failed != "" else 0)
	return true

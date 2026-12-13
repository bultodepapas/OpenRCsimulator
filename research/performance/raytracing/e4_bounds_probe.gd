## VQ-RT-E4 probe: caster bounds of the engine-owned caster scene (lane patch 0013).
## Run with the application as project on a lane engine started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--samples=8]
## One aircraft, a cluster of four boxes far from it and a 200-item MultiMesh batch are marked as casters with their
## own shadow casting off, so every shadow is traced. The report lists the published caster spheres and their
## enclosing bound. Conservativeness is checked on the GPU: the same frame (fixed sample pattern) is captured with the
## early-outs by bounds on and with them off (openrc_rt_set_debug_flags(1)); the two images must be identical, since a
## bound that cut off a caster would leave a lit pixel where the full trace finds a shadow.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")

const SETTLE := 30
const FRAME_INDEX := 7 # Fixed, so both captures use the same per-pixel samples.
const BATCH_ITEMS := 200
const BATCH_COLUMNS := 20
## 8-bit difference allowed per channel between the two captures (none is expected).
const MAX_DIFFERENCE := 1.0

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _samples := 8
var _frame := 0
var _camera: Camera3D
var _sun: DirectionalLight3D
var _marked := 0
var _failed := ""
var _checks := {}
var _images := {}
var _report := {"step": "VQ-RT-E4 caster bounds probe", "format": 1}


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
	if _frame < 3:
		return false
	if _frame == 3:
		if not RenderingServer.has_method(&"openrc_rt_set_engine_scene"):
			_failed = "this engine has no engine-owned caster scene (lane patch 0006)"
			return _finish()
		if not RenderingServer.has_method(&"openrc_rt_set_debug_flags"):
			_failed = "this engine has no caster bound (lane patch 0013)"
			return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "scene queries are not enabled on this engine"
			return _finish()
		_build_scene()
		return false
	# The same frame index every frame: the two captures must differ only by the early-outs.
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z, 0.004625, _samples,
			PackedVector4Array(), FRAME_INDEX)
	if _frame == 3 + SETTLE:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report["status_bounds_on"] = status
		_report["bounds"] = {"sphere_count": status.get("sphere_count", -1), "caster_bound": str(status.get("caster_bound")),
				"caster_spheres": str(status.get("caster_spheres"))}
		_expect("engine_scene", bool(status.get("engine_scene", false)))
		_expect("all_built", int(status.get("pending_builds", -1)) == 0)
		_expect("has_spheres", int(status.get("sphere_count", 0)) > 0)
		_capture("bounds_on")
		RenderingServer.call(&"openrc_rt_set_debug_flags", 1)
	elif _frame == 3 + SETTLE + 4:
		_report["status_bounds_off"] = RenderingServer.call(&"openrc_rt_get_status")
		_capture("bounds_off")
		RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
		_compare()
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
	plane.size = Vector2(120, 120)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.5, 0.52, 0.5)
	ground.material_override = tarmac
	world.add_child(ground)

	# The aircraft near the middle.
	var airplane: Dictionary = Airplane.build(_aircraft)
	var model := airplane.get("root") as Node3D
	if model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(model)
	model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), Vector3(0.0, 1.2, 0.0))
	for node: Node in model.find_children("*", "MeshInstance3D", true, false):
		_mark(node as GeometryInstance3D)

	# A box cluster far to one side.
	for index: int in 4:
		var box := MeshInstance3D.new()
		box.mesh = BoxMesh.new()
		box.position = Vector3(-24.0 + 1.6 * float(index % 2), 1.0 + 1.2 * float(floori(index / 2.0)), -12.0)
		world.add_child(box)
		_mark(box)

	# A 200-item batch to the other side, uploaded in bulk as a loaded scene would.
	var cube := BoxMesh.new()
	cube.size = Vector3(0.6, 0.6, 0.6)
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = cube
	multimesh.instance_count = BATCH_ITEMS
	var buffer := PackedFloat32Array()
	buffer.resize(BATCH_ITEMS * 12)
	for index: int in BATCH_ITEMS:
		var offset := index * 12
		buffer[offset] = 1.0
		buffer[offset + 3] = 14.0 + 1.5 * float(index % BATCH_COLUMNS)
		buffer[offset + 5] = 1.0
		buffer[offset + 7] = 1.5
		buffer[offset + 10] = 1.0
		buffer[offset + 11] = -6.0 - 1.5 * float(floori(float(index) / BATCH_COLUMNS))
	multimesh.buffer = buffer
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = multimesh
	world.add_child(batch)
	_mark(batch)

	_camera = Camera3D.new()
	_camera.fov = 60.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0.0, 32.0, 30.0), Vector3(0.0, 0.0, -8.0), Vector3.UP)

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	_report["scene"] = {"aircraft": _aircraft, "samples": _samples, "marked_instances": _marked, "batch_items": BATCH_ITEMS}


## Casters leave the shadow maps, so the captures show only traced shadows.
func _mark(node: GeometryInstance3D) -> void:
	if node == null or not node.is_visible_in_tree():
		return
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)
	_marked += 1


func _capture(name: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	_images[name] = image
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		_report[name + "_file"] = name + ".png"
		_report[name + "_save_error"] = image.save_png(_out.path_join(name + ".png"))


func _compare() -> void:
	var on: Image = _images.get("bounds_on")
	var off: Image = _images.get("bounds_off")
	if on == null or off == null:
		_failed = "a capture is missing"
		return
	var metrics := on.compute_image_metrics(off, false)
	_report["difference"] = metrics
	_expect("identical_with_and_without_bounds", float(metrics.get("max", 255.0)) <= MAX_DIFFERENCE)


func _expect(name: String, passed: bool) -> void:
	_checks[name] = passed


func _finish() -> bool:
	_report["checks"] = _checks
	if _failed != "":
		_report["error"] = _failed
		printerr("e4 bounds probe: " + _failed)
	else:
		var passed := not _checks.is_empty()
		for name: String in _checks:
			passed = passed and bool(_checks[name])
		_report["ok"] = passed
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "  ") + "\n")
	print("e4 bounds probe ", JSON.stringify(_report))
	quit(1 if _failed != "" or not bool(_report.get("ok", false)) else 0)
	return true

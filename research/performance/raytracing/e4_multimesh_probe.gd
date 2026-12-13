## VQ-RT-E4 stage 2 probe: MultiMesh batches in the engine-owned caster scene (lane patch 0008).
## Run with the application as project on a lane engine started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--samples=8]
## One MultiMeshInstance3D holds 200 boxes in a grid above a ground plane, uploaded in bulk (MultiMesh.buffer) as a
## loaded scene would, with its own shadow casting off and marked as a caster, so any shadow in the capture comes from
## the engine's scene. Expected: 200 TLAS instances sharing one BLAS and a traced shadow under one checked box. Then the
## checked box moves away and the visible count drops to 150; the status and the image must follow. Finally the engine
## scene is disabled and no shadow remains. The report holds the statuses, the luminance checks and per-check verdicts.
extends SceneTree

const SETTLE := 12
const ITEMS := 200
const COLUMNS := 20
const SPACING := 1.5
const HEIGHT := 1.5
const VISIBLE_AFTER := 150
## Front row, middle column: its shadow falls on open ground in view of the camera.
const CHECKED := 10

var _out := ""
var _samples := 8
var _frame := 0
var _camera: Camera3D
var _sun: DirectionalLight3D
var _multimesh: MultiMesh
var _shadow_point := Vector3.ZERO
var _failed := ""
var _checks := {}
var _report := {"step": "VQ-RT-E4 stage 2 MultiMesh probe", "format": 1}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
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
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "scene queries are not enabled on this engine"
			return _finish()
		_build_scene()
		return false
	# The sun and sample count are sent every frame, as the application's controller does.
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z, 0.004625, _samples,
			PackedVector4Array(), _frame)
	if _frame == 4:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		if not bool(status.get("engine_scene", false)):
			_failed = "the engine scene could not be enabled: " + str(status.get("engine_error", ""))
		elif not status.has("multimesh_items"):
			_failed = "this engine traces no MultiMesh casters (lane patch 0008 is missing)"
		return false
	if _frame == 3 + SETTLE:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report["status"] = status
		var entry := _capture("engine-scene")
		_expect("traced_shadow", float(entry.get("ratio", 1.0)) < 0.85)
		_expect_status(status, "tlas_instances", ITEMS)
		_expect_status(status, "multimesh_items", ITEMS)
		_expect_status(status, "multimesh_batches", 1)
		_expect_status(status, "multimesh_items_dropped", 0)
		_expect_status(status, "blas_count", 1)
		_expect_status(status, "pending_builds", 0)
		_expect_status(status, "skipped_multimesh", 0)
		# A static batch is not rebuilt once its instances are cached.
		_expect_status(status, "last_multimesh_rebuilds", 0)
		# One item moves away and the last items are hidden.
		_multimesh.set_instance_transform(CHECKED, Transform3D(Basis.IDENTITY, Vector3(200.0, HEIGHT, 200.0)))
		_multimesh.visible_instance_count = VISIBLE_AFTER
		return false
	if _frame == 3 + SETTLE + 2:
		_report["status_after_change"] = RenderingServer.call(&"openrc_rt_get_status")
		return false
	if _frame == 3 + SETTLE * 2:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report["status_changed"] = status
		var entry := _capture("changed")
		_expect("moved_item_no_shadow", float(entry.get("ratio", 0.0)) > 0.95)
		_expect_status(status, "tlas_instances", VISIBLE_AFTER)
		_expect_status(status, "multimesh_items", VISIBLE_AFTER)
		_expect_status(status, "blas_count", 1)
		_expect_status(status, "last_multimesh_rebuilds", 0)
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
		return false
	if _frame == 3 + SETTLE * 3:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report["status_disabled"] = status
		# The checked box is still away; any box shadow here would come from a shadow map, and casting is off.
		var entry := _capture("disabled")
		_expect("disabled_no_shadow", float(entry.get("ratio", 0.0)) > 0.95)
		_expect("disabled_engine_scene", not bool(status.get("engine_scene", true)))
		return _finish()
	return false


func _item_position(index: int) -> Vector3:
	var column := index % COLUMNS
	var row := floori(float(index) / COLUMNS)
	return Vector3((float(column) - (COLUMNS - 1) * 0.5) * SPACING, HEIGHT, -SPACING * (1.0 + float(row)))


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
	plane.size = Vector2(80, 80)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.5, 0.52, 0.5)
	ground.material_override = tarmac
	world.add_child(ground)

	# Items uploaded in bulk, as a MultiMesh loaded from a scene is: the engine reads them back once when marked.
	var box := BoxMesh.new()
	box.size = Vector3(0.6, 0.6, 0.6)
	_multimesh = MultiMesh.new()
	_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_multimesh.mesh = box
	_multimesh.instance_count = ITEMS
	var buffer := PackedFloat32Array()
	buffer.resize(ITEMS * 12)
	for index: int in ITEMS:
		var origin := _item_position(index)
		var offset := index * 12
		buffer[offset] = 1.0
		buffer[offset + 3] = origin.x
		buffer[offset + 5] = 1.0
		buffer[offset + 7] = origin.y
		buffer[offset + 10] = 1.0
		buffer[offset + 11] = origin.z
	_multimesh.buffer = buffer
	var batch := MultiMeshInstance3D.new()
	batch.multimesh = _multimesh
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(batch)
	RenderingServer.call(&"instance_set_openrc_rt_caster", batch.get_instance(), true)

	_camera = Camera3D.new()
	_camera.fov = 50.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0.0, 9.0, 9.0), Vector3(0.0, 0.0, -3.0), Vector3.UP)

	var toward_sun := _sun.global_transform.basis.z
	var checked := _item_position(CHECKED)
	_shadow_point = Vector3(checked.x, 0.0, checked.z) - toward_sun * (checked.y / maxf(toward_sun.y, 0.05))
	_shadow_point.y = 0.0

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	_report["scene"] = {"items": ITEMS, "checked_item": CHECKED, "visible_after": VISIBLE_AFTER, "samples": _samples}


func _expect(name: String, passed: bool) -> void:
	_checks[name] = passed


func _expect_status(status: Dictionary, key: String, expected: int) -> void:
	_checks[key + "_" + str(expected)] = int(status.get(key, -1)) == expected


func _capture(name: String) -> Dictionary:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return {}
	# Lit reference in front of the grid: this sun throws every box shadow toward -x and -z.
	var lit_point := Vector3(0.0, 0.0, 6.0)
	var entry := {"shadow_luminance": _luminance(image, _shadow_point), "lit_luminance": _luminance(image, lit_point)}
	entry["ratio"] = snappedf(float(entry.shadow_luminance) / maxf(float(entry.lit_luminance), 1e-6), 0.001)
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		entry["file"] = name + ".png"
		entry["save_error"] = image.save_png(_out.path_join(name + ".png"))
	_report[name] = entry
	return entry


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
	_report["checks"] = _checks
	if _failed != "":
		_report["error"] = _failed
		printerr("e4 multimesh probe: " + _failed)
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
	print("e4 multimesh probe ", JSON.stringify(_report))
	quit(1 if _failed != "" or not bool(_report.get("ok", false)) else 0)
	return true

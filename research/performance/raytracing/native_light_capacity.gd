## Measures native RT selection, pixel occlusion by a high-ordinal lamp, and selection withdrawal.
## Run on the patched Forward+ Vulkan lane with scene queries enabled.
extends SceneTree

const Controller := preload("res://render/ray_tracing/controller.gd")
const ScenePolicy := preload("res://render/lighting/scene_light_policy.gd")
const SOURCES := 32
const SETTLE_FRAMES := 20

var _target: OmniLight3D
var _box: MeshInstance3D
var _camera: Camera3D
var _samples := []
var _output := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var apertures := OS.get_cmdline_user_args().has("--apertures")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_output = arg.trim_prefix("--out=")
	if not RenderingServer.has_method(&"openrc_rt_set_light_sources") or not RenderingServer.call(&"openrc_rt_is_available"):
		printerr("Native RT light bindings unavailable")
		quit(1)
		return
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_DISABLED
	environment.environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	world.add_child(environment)
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(16, 16)
	ground.mesh = plane
	world.add_child(ground)
	_box = MeshInstance3D.new()
	_box.mesh = BoxMesh.new()
	_box.position = Vector3(1, 1, 0)
	_box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(_box)
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.size = 10
	world.add_child(_camera)
	_camera.look_at_from_position(Vector3(0, 8, 0), Vector3.ZERO, Vector3.FORWARD)
	_camera.current = true
	# The first lamps share their origin and illuminate a separate part of the ground.
	# Only the final lamp illuminates our receiver at world origin through the blocker.
	for i in SOURCES:
		var light := OmniLight3D.new()
		light.position = Vector3(2, 2, 0) if i == SOURCES - 1 else Vector3(-3, 0.5, -2)
		light.light_size = 0.05
		light.omni_range = 7.0 if i == SOURCES - 1 else 1.0
		light.light_energy = 8.0 if i == SOURCES - 1 else 0.1
		world.add_child(light)
		if i == SOURCES - 1:
			_target = light
	RenderingServer.call(&"instance_set_openrc_rt_caster", _box.get_instance(), true)
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	var sun := DirectionalLight3D.new()
	sun.hide()
	world.add_child(sun)
	var controller := Controller.new()
	controller._model = world
	controller._sun = sun
	controller._camera = _camera
	controller._engine_scene = Controller.EngineScene.new()
	controller.integrated = true
	controller._lamp_api = true
	controller.request_lamp_apertures = apertures
	controller._read_light_limit()
	ScenePolicy.level = 5
	var lamps := controller._select_lamps()
	var unique_ids := {}
	var target_index := -1
	for i in lamps.size():
		var id: int = lamps[i].base_id
		unique_ids[id] = true
		if id == _target.get_base().get_id():
			target_index = i
	if not controller._native_light_sources or unique_ids.size() != SOURCES or unique_ids.has(0) or target_index < 0:
		printerr("Production selector returned invalid native source IDs: ", unique_ids.size(), " distinct, target ", target_index)
		controller.free()
		quit(1)
		return
	# Keep all lamps physically on. The last submitted entry is the only lamp lighting
	# the measured surface, so its shadow isolates this ordinal even if entries share origins.
	lamps.append(lamps.pop_at(target_index))
	for count in [SOURCES - 1, SOURCES, 0]:
		var selection: Array[Dictionary] = lamps.slice(0, count)
		for frame in SETTLE_FRAMES:
			controller._submit_engine_frame(null, selection)
			await RenderingServer.frame_post_draw
			await process_frame
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		var image := root.get_texture().get_image()
		if image == null or image.is_empty():
			printerr("Missing GPU readback")
			quit(1)
			return
		var center := Vector2i(image.get_size() / 2)
		var red := 0.0
		for y in range(-4, 5):
			for x in range(-4, 5):
				red += image.get_pixel(center.x + x, center.y + y).r
		_samples.append({"requested": count, "listed": status.light_count, "matched": status.lights_matched,
			"capacity": status.max_light_sources, "active": status.active, "red_mean": red / 81.0})
	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	controller._unwatch_lamps()
	var ok: bool = controller._lamp_apertures == apertures
	controller.free()
	for sample: Dictionary in _samples:
		ok = ok and sample.active and sample.requested == sample.listed and sample.listed == sample.matched
	var shadow_delta: float = _samples[0].red_mean - _samples[1].red_mean
	var repeat_delta: float = absf(_samples[2].red_mean - _samples[0].red_mean)
	ok = ok and repeat_delta < 0.01 and shadow_delta > maxf(0.03, 2.0 * repeat_delta)
	var result := {"ok": ok, "apertures": apertures, "adapter": RenderingServer.get_video_adapter_name(), "samples": _samples,
		"shadow_delta": shadow_delta, "repeat_delta": repeat_delta}
	print("NATIVE-RT-LIGHTS ", JSON.stringify(result))
	if not _output.is_empty():
		var output := FileAccess.open(_output, FileAccess.WRITE)
		if output == null:
			quit(1)
			return
		output.store_string(JSON.stringify(result, "\t") + "\n")
	quit(0 if ok else 1)

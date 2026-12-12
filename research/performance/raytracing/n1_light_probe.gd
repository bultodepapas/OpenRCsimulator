## VQ-RT-N1 probe: ray-traced shadows for positional lights on a lane engine, in a small night scene.
## Run with the application as project on an engine built with the ray-tracing lane and started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--samples=<1..8>]
## A field lamp on a pole and a landing light on the aircraft, both without shadow maps as in the game. Each view is
## captured without and with ray-traced light shadows.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")

const SETTLE := 10

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _samples := 4
## Distance the landing light's rays stop short of the lamp. It must reach from the lamp to the outside of the
## airframe around it, or the airframe shadows its own beam.
var _landing_skip := 0.45
var _frame := 0
var _step := 0
var _wait := 0
var _model: Node3D
var _registry: RefCounted
var _lamp: OmniLight3D
var _landing: SpotLight3D
var _camera: Camera3D
var _views: Array = []
var _traced := false
var _gpu_ready := false
var _failed := ""
var _report := {"step": "VQ-RT-N1 light probe", "format": 1, "captures": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--landing_skip="):
			_landing_skip = maxf(float(argument.trim_prefix("--landing_skip=")), 0.0)
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 8)


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if not (RenderingServer.has_method(&"openrc_rt_set_lights") and bool(RenderingServer.call(&"openrc_rt_is_available"))):
			_failed = "this engine has no ray-traced light shadows, or its scene queries are not enabled"
			return _finish()
		_build_scene()
		if _failed == "":
			RenderingServer.call_on_render_thread(_setup_gpu)
			RenderingServer.frame_pre_draw.connect(_pre_draw)
		return false
	if _frame < 6 or not _gpu_ready:
		return _frame > 600
	if _wait > 0:
		_wait -= 1
		return false
	# Steps alternate: set a view and a mode, settle, capture.
	var total := _views.size() * 2
	if _step > 0:
		var done := _step - 1
		_capture("%s-%s" % [_views[done / 2].name, "traced" if done % 2 == 1 else "plain"])
	if _step >= total:
		return _finish()
	var view: Dictionary = _views[_step / 2]
	_camera.look_at_from_position(view.eye, view.target, Vector3.UP)
	_traced = _step % 2 == 1
	_step += 1
	_wait = SETTLE
	return false


func _build_scene() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	settings.background_mode = Environment.BG_COLOR
	settings.background_color = Color(0.004, 0.006, 0.012)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.10, 0.12, 0.18)
	settings.ambient_light_energy = 0.06
	settings.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.environment = settings
	world.add_child(environment)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.40, 0.52, 0.30)
	grass.roughness = 0.95
	ground.material_override = grass
	world.add_child(ground)

	var airplane: Dictionary = Airplane.build(_aircraft)
	_model = airplane.get("root") as Node3D
	if _model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(_model)
	_model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.5, 0.0)), Vector3(0, 0.9, 0))
	Projected.tag_articulation(airplane)

	# A field lamp on a 4 m pole beside the aircraft: no shadow map, as in the game.
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(3.5, 4.0, 2.0)
	_lamp.omni_range = 18.0
	_lamp.light_energy = 6.0
	_lamp.light_color = Color(1.0, 0.86, 0.62)
	_lamp.shadow_enabled = false
	world.add_child(_lamp)
	# A landing light carried by the aircraft, just below and ahead of the wing, aimed forward and slightly down.
	_landing = SpotLight3D.new()
	_landing.spot_range = 40.0
	_landing.spot_angle = 18.0
	_landing.light_energy = 14.0
	_landing.light_color = Color(1.0, 0.96, 0.88)
	_landing.shadow_enabled = false
	_model.add_child(_landing)
	_landing.transform = Transform3D(Basis.from_euler(Vector3(deg_to_rad(-10.0), 0.0, 0.0)), Vector3(0.0, 0.05, -0.15))

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	_camera.current = true
	var centre := _model.position
	var forward := -_model.global_transform.basis.z
	_views = [
		{"name": "lamp-side", "eye": centre + Vector3(-5.0, 2.6, 4.5), "target": centre + Vector3(0.3, -0.6, -0.3)},
		{"name": "beam-ahead", "eye": centre + forward * 2.0 + Vector3(-4.5, 2.4, 3.0), "target": centre + forward * 5.0 + Vector3(0, -0.9, 0)},
		{"name": "top", "eye": centre + Vector3(0.01, 11.0, 0.0), "target": centre + forward * 2.0 + Vector3(0, -0.9, 0)},
	]
	_report["scene"] = {"aircraft": _aircraft, "samples": _samples, "landing_skip_m": _landing_skip}


func _setup_gpu() -> void:
	var rd := RenderingServer.get_rendering_device()
	_registry = Registry.new()
	if rd == null or not _registry.setup(rd):
		_failed = "registry setup: " + (_registry.error if rd != null else "no RenderingDevice")
		return
	if _registry.bind_aircraft(_model, Projected.collect(_model)) < 0:
		_failed = "bind_aircraft: " + _registry.error
		return
	_gpu_ready = true


func _pre_draw() -> void:
	if not _gpu_ready or _failed != "":
		return
	_registry.snapshot()
	RenderingServer.call_on_render_thread(_commit)
	# The scene must be enabled for any traced term; there is no sun here, so its direction matches no light.
	RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, Vector3.UP, 0.0, 1, PackedVector4Array(_registry.spheres()), 0)
	var lights := PackedVector4Array()
	if _traced:
		var lamp := _lamp.global_position
		var landing := _landing.global_position
		lights.append(Vector4(lamp.x, lamp.y, lamp.z, 0.10))
		lights.append(Vector4(landing.x, landing.y, landing.z, _landing_skip))
	RenderingServer.call(&"openrc_rt_set_lights", lights, _samples)


func _commit() -> void:
	if not _registry.commit():
		_failed = "commit: " + _registry.error


func _capture(label: String) -> void:
	var image := root.get_texture().get_image()
	if _out != "":
		image.save_png(_out.path_join(label + ".png"))
	_report["captures"].append({"name": label, "status": RenderingServer.call(&"openrc_rt_get_status")})


func _finish() -> bool:
	_report["failed"] = _failed
	if _registry != null:
		_report["registry"] = _registry.describe()
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	if _out != "":
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
			file.close()
	print("N1-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " ", JSON.stringify(_report.get("captures", [])).left(600))
	if RenderingServer.has_method(&"openrc_rt_set_lights"):
		RenderingServer.call(&"openrc_rt_set_lights", PackedVector4Array(), 1)
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	if _registry != null:
		RenderingServer.call_on_render_thread(_registry.release)
	quit(0 if _failed == "" else 1)
	return true

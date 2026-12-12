## VQ-RT-O1 probe: ray-traced ambient occlusion on a lane engine, in an overcast scene with no sun.
## Run with the application as project on an engine built with the ray-tracing lane and started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--samples=16] [--range=1.5] [--ssao=1]
## The aircraft stands on its wheels under a uniform sky. Each view is captured without and with the traced term.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")

const SETTLE := 10

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _samples := 16
var _range := 1.5
var _strength := 1.0
var _ssao := false
var _frame := 0
var _step := 0
var _wait := 0
var _model: Node3D
var _registry: RefCounted
var _camera: Camera3D
var _views: Array = []
var _traced := false
var _gpu_ready := false
var _failed := ""
var _report := {"step": "VQ-RT-O1 ambient probe", "format": 1, "captures": []}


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
		elif argument.begins_with("--range="):
			_range = clampf(float(argument.trim_prefix("--range=")), 0.05, 10.0)
		elif argument.begins_with("--strength="):
			_strength = clampf(float(argument.trim_prefix("--strength=")), 0.0, 1.0)
		elif argument.begins_with("--ssao="):
			_ssao = argument.trim_prefix("--ssao=") == "1"


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if not (RenderingServer.has_method(&"openrc_rt_set_ambient") and bool(RenderingServer.call(&"openrc_rt_is_available"))):
			_failed = "this engine has no ray-traced ambient term, or its scene queries are not enabled"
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
	settings.background_color = Color(0.62, 0.66, 0.70)
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	settings.ambient_light_color = Color(0.78, 0.82, 0.88)
	settings.ambient_light_energy = 1.0
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	settings.ssao_enabled = _ssao
	environment.environment = settings
	world.add_child(environment)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var tarmac := StandardMaterial3D.new()
	tarmac.albedo_color = Color(0.55, 0.56, 0.54)
	tarmac.roughness = 0.9
	ground.material_override = tarmac
	world.add_child(ground)

	var airplane: Dictionary = Airplane.build(_aircraft)
	_model = airplane.get("root") as Node3D
	if _model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(_model)
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(_model)
	var bounds: AABB = shape.get("bounds", AABB())
	# Stand the lowest point of the caster set on the ground.
	_model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), Vector3(0, -bounds.position.y + 0.002, 0))

	_camera = Camera3D.new()
	_camera.fov = 40.0
	world.add_child(_camera)
	_camera.current = true
	var centre := _model.position
	_views = [
		{"name": "three-quarter", "eye": centre + Vector3(-2.6, 1.3, 2.4), "target": centre + Vector3(0.0, -0.1, 0.0)},
		{"name": "low-side", "eye": centre + Vector3(-2.8, 0.25, 0.6), "target": centre + Vector3(0.0, -0.15, 0.0)},
		{"name": "top", "eye": centre + Vector3(0.01, 5.0, 0.0), "target": centre},
	]
	_report["scene"] = {"aircraft": _aircraft, "samples": _samples, "range_m": _range, "strength": _strength, "ssao": _ssao}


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
	RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, Vector3.UP, 0.0, 1, PackedVector4Array(_registry.spheres()), 0)
	RenderingServer.call(&"openrc_rt_set_ambient", _samples if _traced else 0, _range, _strength)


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
	print("O1-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " ", JSON.stringify(_report.get("captures", [])).left(500))
	if RenderingServer.has_method(&"openrc_rt_set_ambient"):
		RenderingServer.call(&"openrc_rt_set_ambient", 0, 1.0, 0.0)
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	if _registry != null:
		RenderingServer.call_on_render_thread(_registry.release)
	quit(0 if _failed == "" else 1)
	return true

## VQ-RT-R0 probe: ray-traced specular occlusion (engine patch 0007) on a lane engine.
## Run with the application as project on an engine built with the ray-tracing lane through patch 0007 and started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--samples=1] [--range=3.0] \
##       [--max-roughness=0.4] [--strength=1] [--ambient-samples=8] [--ambient-range=1.5] [--sun=0]
## A glossy dark metal floor panel and a chrome sphere stand next to the aircraft under a uniform bright sky, so both
## reflect sky everywhere unless the traced term blocks it. Each view is captured plain, with the specular term only,
## with the ambient term only and with both. probe.json reports, per capture, the mean luminance of predeclared regions
## and the engine status:
## - floor_wing_reflection: the panel where the camera sees the mirror image of the left wing's centre, beside and
##   under the wing; the floor straight below the wing is hidden by the wing from any view whose reflection reaches it;
## - sphere_aircraft: the point of the sphere that mirrors the aircraft's centre;
## - floor_aside: the panel to the side of the aircraft away from the sphere; its reflection misses the aircraft
##   (control: unchanged);
## - rough_ground: the rough ground just outside the panel on the same side (control: unchanged by the specular term).
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")

const SETTLE := 10
const MODES: Array[String] = ["plain", "specular", "ambient", "ambient_specular"]
const PANEL_SIZE := 3.2
const SPHERE_RADIUS := 0.3
const REGION_HALF := 10 # Pixels on each side of a region's centre: 21 x 21 pixels.
const SKY_COLOR := Color(0.82, 0.86, 0.94)

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _samples := 1
var _range := 3.0
var _max_roughness := 0.4
var _strength := 1.0
var _ambient_samples := 8
var _ambient_range := 1.5
var _sun_energy := 0.0
var _frame := 0
var _step := 0
var _wait := 0
var _mode := "plain"
var _model: Node3D
var _registry: RefCounted
var _camera: Camera3D
var _sun: DirectionalLight3D
var _sphere_centre := Vector3.ZERO
var _aircraft_centre := Vector3.ZERO
var _wing_centre := Vector3.ZERO
var _views: Array = []
var _gpu_ready := false
var _failed := ""
var _report := {"step": "VQ-RT-R0 specular probe", "format": 1, "captures": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 4)
		elif argument.begins_with("--range="):
			_range = clampf(float(argument.trim_prefix("--range=")), 0.05, 100.0)
		elif argument.begins_with("--max-roughness="):
			_max_roughness = clampf(float(argument.trim_prefix("--max-roughness=")), 0.02, 1.0)
		elif argument.begins_with("--strength="):
			_strength = clampf(float(argument.trim_prefix("--strength=")), 0.0, 1.0)
		elif argument.begins_with("--ambient-samples="):
			_ambient_samples = clampi(int(argument.trim_prefix("--ambient-samples=")), 1, 16)
		elif argument.begins_with("--ambient-range="):
			_ambient_range = clampf(float(argument.trim_prefix("--ambient-range=")), 0.05, 10.0)
		elif argument.begins_with("--sun="):
			_sun_energy = clampf(float(argument.trim_prefix("--sun=")), 0.0, 4.0)


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if not RenderingServer.has_method(&"openrc_rt_set_specular"):
			_failed = "this engine has no ray-traced specular term: RenderingServer.openrc_rt_set_specular is missing (lane patch 0007)"
			return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "the engine's scene queries are not available: start with rendering/openrc/ray_tracing/scene_queries=true on a Vulkan device with ray queries"
			return _finish()
		_build_scene()
		if _failed == "":
			RenderingServer.call_on_render_thread(_setup_gpu)
			RenderingServer.frame_pre_draw.connect(_pre_draw)
		return false
	if _frame < 6 or not _gpu_ready:
		if _frame > 600:
			_failed = "the GPU setup did not finish within 600 frames"
			return _finish()
		return false
	if _wait > 0:
		_wait -= 1
		return false
	var total := _views.size() * MODES.size()
	if _step > 0:
		_capture(_step - 1)
	if _step >= total:
		return _finish()
	var view: Dictionary = _views[_step / MODES.size()]
	_camera.look_at_from_position(view.eye, view.target, Vector3.UP)
	_mode = MODES[_step % MODES.size()]
	_step += 1
	_wait = SETTLE
	return false


func _build_scene() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var world := Node3D.new()
	root.add_child(world)

	# Uniform bright sky: ambient light and every reflection come from it.
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = SKY_COLOR
	sky_material.sky_horizon_color = SKY_COLOR
	sky_material.ground_horizon_color = SKY_COLOR
	sky_material.ground_bottom_color = SKY_COLOR
	sky_material.sky_energy_multiplier = 1.0
	sky_material.ground_energy_multiplier = 1.0
	var sky := Sky.new()
	sky.sky_material = sky_material
	var settings := Environment.new()
	settings.background_mode = Environment.BG_SKY
	settings.sky = sky
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	settings.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	settings.ssao_enabled = false
	settings.ssr_enabled = false
	var environment := WorldEnvironment.new()
	environment.environment = settings
	world.add_child(environment)

	if _sun_energy > 0.0:
		_sun = DirectionalLight3D.new()
		_sun.light_energy = _sun_energy
		_sun.shadow_enabled = true
		world.add_child(_sun)
		_sun.rotation = Vector3(deg_to_rad(-50.0), deg_to_rad(30.0), 0.0)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(200, 200)
	ground.mesh = plane
	var turf := StandardMaterial3D.new()
	turf.albedo_color = Color(0.42, 0.45, 0.38)
	turf.roughness = 0.95
	ground.material_override = turf
	ground.position = Vector3(0.0, -0.004, 0.0)
	world.add_child(ground)

	# Glossy dark floor panel: a polished dark metal, so its appearance is mostly the reflected sky.
	var panel := MeshInstance3D.new()
	var panel_mesh := PlaneMesh.new()
	panel_mesh.size = Vector2(PANEL_SIZE, PANEL_SIZE)
	panel.mesh = panel_mesh
	var polished := StandardMaterial3D.new()
	polished.albedo_color = Color(0.22, 0.22, 0.24)
	polished.metallic = 1.0
	polished.roughness = 0.08
	panel.material_override = polished
	world.add_child(panel)

	var airplane: Dictionary = Airplane.build(_aircraft)
	_model = airplane.get("root") as Node3D
	if _model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(_model)
	Projected.tag_articulation(airplane)
	var shape := Projected.collect(_model)
	var bounds: AABB = shape.get("bounds", AABB())
	# Stand the lowest point of the caster set on the panel.
	_model.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.6, 0.0)), Vector3(0, -bounds.position.y + 0.002, 0))
	_aircraft_centre = _model.transform * bounds.get_center()
	_wing_centre = _left_wing_centre(bounds)

	# Chrome sphere on the panel, beyond the left wing tip.
	var outward := Vector3(_wing_centre.x - _aircraft_centre.x, 0.0, _wing_centre.z - _aircraft_centre.z).normalized()
	if not outward.is_finite() or outward.is_zero_approx():
		outward = _model.transform.basis.x.normalized()
	var reach := maxf(bounds.size.x, bounds.size.z) * 0.5
	_sphere_centre = Vector3(_aircraft_centre.x, SPHERE_RADIUS, _aircraft_centre.z) + outward * (reach + SPHERE_RADIUS + 0.15)
	var ball := MeshInstance3D.new()
	var sphere_mesh := SphereMesh.new()
	sphere_mesh.radius = SPHERE_RADIUS
	sphere_mesh.height = SPHERE_RADIUS * 2.0
	sphere_mesh.radial_segments = 96
	sphere_mesh.rings = 48
	ball.mesh = sphere_mesh
	var chrome := StandardMaterial3D.new()
	chrome.albedo_color = Color(0.85, 0.86, 0.88)
	chrome.metallic = 1.0
	chrome.roughness = 0.15
	ball.material_override = chrome
	ball.position = _sphere_centre
	world.add_child(ball)

	_camera = Camera3D.new()
	_camera.fov = 40.0
	world.add_child(_camera)
	_camera.current = true
	# Views are placed from the wing direction, so the sphere stays beside the wing whatever the model's axes are.
	var centre := Vector3(_aircraft_centre.x, 0.0, _aircraft_centre.z)
	var across := outward.cross(Vector3.UP)
	_views = [
		{"name": "front-high", "eye": centre + across * 3.4 + outward * 0.4 + Vector3(0.0, 1.7, 0.0), "target": centre + outward * 0.4 + Vector3(0.0, 0.1, 0.0)},
		{"name": "quarter-low", "eye": centre + across * 2.6 + outward * 2.4 + Vector3(0.0, 0.9, 0.0), "target": centre + outward * 0.8 + Vector3(0.0, 0.15, 0.0)},
	]
	_report["scene"] = {
		"aircraft": _aircraft,
		"samples": _samples,
		"range_m": _range,
		"max_roughness": _max_roughness,
		"strength": _strength,
		"ambient_samples": _ambient_samples,
		"ambient_range_m": _ambient_range,
		"sun_energy": _sun_energy,
		"floor": {"metallic": polished.metallic, "roughness": polished.roughness, "albedo": polished.albedo_color.to_html(false), "size_m": PANEL_SIZE},
		"sphere": {"metallic": chrome.metallic, "roughness": chrome.roughness, "radius_m": SPHERE_RADIUS, "centre": _vector(_sphere_centre)},
		"ground_roughness": turf.roughness,
		"sky": SKY_COLOR.to_html(false),
		"aircraft_centre": _vector(_aircraft_centre),
		"wing_centre": _vector(_wing_centre),
	}


## World-space centre of the left wing's meshes; for aircraft without a `wing_frame_left` node, a point 30% of the
## caster bounds' width out along the model's +X axis at the bounds' upper quarter.
func _left_wing_centre(bounds: AABB) -> Vector3:
	var wing := _model.find_child("wing_frame_left", true, false) as Node3D
	if wing != null:
		var box := AABB()
		var found := false
		for node: Node in wing.find_children("*", "MeshInstance3D", true, false):
			var mesh_instance := node as MeshInstance3D
			var world_box: AABB = mesh_instance.global_transform * mesh_instance.get_aabb()
			box = world_box if not found else box.merge(world_box)
			found = true
		if found:
			return box.get_center()
	var local := bounds.get_center() + Vector3(bounds.size.x * 0.3, bounds.size.y * 0.25, 0.0)
	return _model.transform * local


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
	var toward_sun := _sun.global_transform.basis.z if _sun != null else Vector3.UP
	RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, toward_sun, 0.0, 1, PackedVector4Array(_registry.spheres()), 0)
	var specular := _mode == "specular" or _mode == "ambient_specular"
	var ambient := _mode == "ambient" or _mode == "ambient_specular"
	RenderingServer.call(&"openrc_rt_set_specular", _samples if specular else 0, _range, _max_roughness, _strength)
	RenderingServer.call(&"openrc_rt_set_ambient", _ambient_samples if ambient else 0, _ambient_range, 1.0)


func _commit() -> void:
	if not _registry.commit():
		_failed = "commit: " + _registry.error


func _capture(index: int) -> void:
	var view: Dictionary = _views[index / MODES.size()]
	var mode: String = MODES[index % MODES.size()]
	var label := "%s-%s" % [view.name, mode]
	var image := root.get_texture().get_image()
	if _out != "":
		image.save_png(_out.path_join(label + ".png"))
	var eye: Vector3 = view.eye
	var centre := Vector3(_aircraft_centre.x, 0.0, _aircraft_centre.z)
	var away := Vector3(centre.x - eye.x, 0.0, centre.z - eye.z).normalized()
	var aside := away.cross(Vector3.UP)
	if aside.dot(_sphere_centre - centre) > 0.0:
		aside = -aside # The side away from the sphere and the left wing.
	var half := PANEL_SIZE * 0.5
	var on_panel := centre + aside * 1.4
	on_panel = Vector3(clampf(on_panel.x, 0.2 - half, half - 0.2), 0.0, clampf(on_panel.z, 0.2 - half, half - 0.2))
	var off_panel := centre + aside * 1.4
	while maxf(absf(off_panel.x), absf(off_panel.z)) < half + 0.3:
		off_panel += aside * 0.1
	var regions := {
		"floor_wing_reflection": _mirror_point(eye, _wing_centre),
		"sphere_aircraft": _sphere_point(eye, _aircraft_centre),
		"floor_aside": on_panel,
		"rough_ground": Vector3(off_panel.x, -0.004, off_panel.z),
	}
	var measured := {}
	for region: String in regions:
		measured[region] = _region_luminance(image, regions[region])
	_report["captures"].append({"name": label, "view": view.name, "mode": mode, "regions": measured, "status": RenderingServer.call(&"openrc_rt_get_status")})


## Panel point where a camera at `eye` sees the mirror image of `target` (the panel is the plane y = 0).
func _mirror_point(eye: Vector3, target: Vector3) -> Vector3:
	var image := Vector3(target.x, -target.y, target.z)
	return eye.lerp(image, eye.y / (eye.y - image.y))


## Point of the sphere that mirrors `target` toward `eye`: its normal bisects the directions to both (fixed point).
func _sphere_point(eye: Vector3, target: Vector3) -> Vector3:
	var normal := ((eye - _sphere_centre).normalized() + (target - _sphere_centre).normalized()).normalized()
	for i in 24:
		var point := _sphere_centre + normal * SPHERE_RADIUS
		normal = ((eye - point).normalized() + (target - point).normalized()).normalized()
	return _sphere_centre + normal * SPHERE_RADIUS


## Mean luminance of a 21 x 21 pixel window around the screen position of `point`: Rec. 709 weights on the stored
## (sRGB-encoded) values and on the values converted to linear.
func _region_luminance(image: Image, point: Vector3) -> Dictionary:
	if _camera.is_position_behind(point):
		return {"error": "behind the camera", "world": _vector(point)}
	var visible := root.get_visible_rect().size
	var size := image.get_size()
	var pixel := _camera.unproject_position(point) * Vector2(size) / visible
	var cx := int(round(pixel.x))
	var cy := int(round(pixel.y))
	if cx - REGION_HALF < 0 or cy - REGION_HALF < 0 or cx + REGION_HALF >= size.x or cy + REGION_HALF >= size.y:
		return {"error": "off screen", "pixel": [cx, cy], "world": _vector(point)}
	var luma := 0.0
	var linear := 0.0
	var count := 0
	for y in range(cy - REGION_HALF, cy + REGION_HALF + 1):
		for x in range(cx - REGION_HALF, cx + REGION_HALF + 1):
			var color := image.get_pixel(x, y)
			luma += 0.2126 * color.r + 0.7152 * color.g + 0.0722 * color.b
			var lin := color.srgb_to_linear()
			linear += 0.2126 * lin.r + 0.7152 * lin.g + 0.0722 * lin.b
			count += 1
	return {"pixel": [cx, cy], "pixels": count, "luma_srgb": luma / count, "luminance_linear": linear / count, "world": _vector(point)}


func _vector(value: Vector3) -> Array:
	return [snappedf(value.x, 0.001), snappedf(value.y, 0.001), snappedf(value.z, 0.001)]


func _finish() -> bool:
	_report["failed"] = _failed
	if _registry != null:
		_report["registry"] = _registry.describe()
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	if RenderingServer.has_method(&"openrc_rt_get_status"):
		_report["final_status"] = RenderingServer.call(&"openrc_rt_get_status")
	if _out != "":
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
			file.close()
	var summary := PackedStringArray()
	for capture: Dictionary in _report.get("captures", []):
		var floor_wing: Dictionary = capture.regions.get("floor_wing_reflection", {})
		summary.append("%s=%s" % [capture.name, str(floor_wing.get("luminance_linear", floor_wing.get("error", "?")))])
	print("R0-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " floor_wing_reflection ", ", ".join(summary))
	if RenderingServer.has_method(&"openrc_rt_set_specular"):
		RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0)
	if RenderingServer.has_method(&"openrc_rt_set_ambient"):
		RenderingServer.call(&"openrc_rt_set_ambient", 0, 1.0, 0.0)
	if RenderingServer.has_method(&"openrc_rt_set_scene"):
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	if _registry != null:
		RenderingServer.call_on_render_thread(_registry.release)
	quit(0 if _failed == "" else 1)
	return true

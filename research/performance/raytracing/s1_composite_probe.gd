## VQ-RT-S1 probe: seam A2 (ray-traced composite) against the engine's own shadow map, in a small Forward+ scene
## with 4x MSAA. Run with the application as project on a Vulkan device with ray queries:
##   <godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--aircraft=<id>] [--height=<m>] [--msaa=<0..3>]
## It captures the same view five ways: no aircraft shadow, native shadow map, ray-traced composite alone,
## both together and raw visibility. The native image is the reference for position, shape and darkness.
extends SceneTree

const Airplane = preload("res://render/airplane.gd")
const Projected = preload("res://render/projected_shadow.gd")
const Registry = preload("res://render/ray_tracing/scene_registry.gd")
const Composite = preload("res://render/ray_tracing/shadow_composite.gd")

const SUN := Vector3(0.3, 0.91, 0.28)
const SETTLE := 12

var _out := ""
var _aircraft := "jensen-das-ugly-stik-60"
var _height := 6.0
var _msaa := 2
## "ground" frames the shadow on the receivers; "aircraft" frames the aircraft itself for self-shadowing.
var _view := "ground"
## "composite" drives the compute composite (seam A2); "integrated" hands the scene to a lane engine whose own
## lighting traces the sun (seam B, needs rendering/openrc/ray_tracing/scene_queries=true at startup).
var _seam := "composite"
var _tracing := false
## Metres the aircraft moves per frame in the motion check; zero skips it. The check draws the shadow map and the
## ray-traced shadow together while the aircraft moves: a traced shadow one frame late would trail the other.
var _motion := 0.0
var _moving_frames := -1
var _rest_x := 0.0
var _frame := 0
var _step := 0
var _wait := 0
var _model: Node3D
var _airplane: Dictionary
var _registry: RefCounted
var _effect: CompositorEffect
var _camera: Camera3D
var _casters: Array = [] # [MeshInstance3D, prior cast_shadow]
var _images := {}
var _report := {"step": "VQ-RT-S1 composite probe", "format": 1}
var _failed := ""
var _gpu_ready := false


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument.begins_with("--aircraft="):
			_aircraft = argument.trim_prefix("--aircraft=")
		elif argument.begins_with("--height="):
			_height = float(argument.trim_prefix("--height="))
		elif argument.begins_with("--seam="):
			_seam = argument.trim_prefix("--seam=")
		elif argument.begins_with("--motion="):
			_motion = maxf(float(argument.trim_prefix("--motion=")), 0.0)
		elif argument.begins_with("--view="):
			_view = argument.trim_prefix("--view=")
		elif argument.begins_with("--msaa="):
			_msaa = clampi(int(argument.trim_prefix("--msaa=")), 0, 3)


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		if _seam == "integrated" and not (RenderingServer.has_method(&"openrc_rt_is_available") and bool(RenderingServer.call(&"openrc_rt_is_available"))):
			_failed = "this engine has no integrated ray-traced lighting, or its scene queries are not enabled"
			return _finish()
		_build_scene()
		if _failed == "":
			RenderingServer.call_on_render_thread(_setup_gpu)
			RenderingServer.frame_pre_draw.connect(_pre_draw)
		return false
	if _frame < 6 or not _gpu_ready:
		return _frame > 600
	if _moving_frames >= 0:
		# The image read here is the frame drawn before this call, with the aircraft at its previous position.
		_moving_frames += 1
		if _moving_frames == 8:
			_capture("both-moving")
			_model.position.x = _rest_x
			_compare_motion()
			_compare()
			return _finish()
		_model.position.x += _motion
		return false
	if _wait > 0:
		_wait -= 1
		return false
	match _step:
		0:
			_configure(false, false, false)
		1:
			_capture("none")
			_configure(true, false, false)
		2:
			_capture("native")
			_calibrate()
			_configure(false, true, false)
		3:
			_capture("rt")
			_configure(true, true, false)
		4:
			_capture("both")
			if _motion > 0.0:
				_rest_x = _model.position.x
				_model.position.x = _rest_x - 7.0 * _motion
				_moving_frames = 0
				return false
			if _seam == "integrated":
				_compare()
				return _finish()
			_configure(false, true, true)
		5:
			_capture("visibility")
			_compare()
			return _finish()
	_step += 1
	_wait = SETTLE
	return false


func _build_scene() -> void:
	root.msaa_3d = _msaa as Viewport.MSAA
	var world := Node3D.new()
	root.add_child(world)
	var environment := WorldEnvironment.new()
	var settings := Environment.new()
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	settings.sky = sky
	settings.background_mode = Environment.BG_SKY
	settings.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	settings.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.environment = settings
	world.add_child(environment)
	var sun := DirectionalLight3D.new()
	var direction := SUN.normalized()
	sun.look_at_from_position(direction * 100.0, Vector3.ZERO, Vector3.UP)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.light_angular_distance = 0.53
	world.add_child(sun)

	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600, 600)
	ground.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.42, 0.55, 0.30)
	grass.roughness = 0.95
	ground.material_override = grass
	world.add_child(ground)

	_airplane = Airplane.build(_aircraft)
	_model = _airplane.get("root") as Node3D
	if _model == null:
		_failed = "aircraft did not build: " + _aircraft
		return
	world.add_child(_model)
	_model.transform = Transform3D(Basis.from_euler(Vector3(0.08, 0.6, 0.25)), Vector3(0, _height, 0))
	Projected.tag_articulation(_airplane)
	for item: Node in _model.find_children("*", "MeshInstance3D", true, false):
		var instance := item as MeshInstance3D
		_casters.append([instance, instance.cast_shadow])

	# Receivers that are not the flat ground: a box and a tilted slab under the shadow.
	var foot := _model.position - direction * (_height / direction.y)
	var concrete := StandardMaterial3D.new()
	concrete.albedo_color = Color(0.72, 0.70, 0.66)
	concrete.roughness = 0.9
	var box := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = Vector3(1.6, 0.9, 1.2)
	box.mesh = box_mesh
	box.material_override = concrete
	box.position = foot + Vector3(0.5, 0.45, 0.1)
	world.add_child(box)
	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(2.4, 0.08, 1.6)
	slab.mesh = slab_mesh
	slab.material_override = concrete
	slab.transform = Transform3D(Basis.from_euler(Vector3(0.0, 0.5, 0.35)), foot + Vector3(-1.1, 0.35, -0.2))
	world.add_child(slab)

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	if _view == "aircraft":
		_camera.fov = 35.0
		_camera.look_at_from_position(_model.position + Vector3(-3.2, 1.6, 3.4), _model.position + Vector3(0, 0.1, 0), Vector3.UP)
	else:
		_camera.look_at_from_position(foot + Vector3(-5.5, 3.2, 6.0), foot + Vector3(0, 0.3, 0), Vector3.UP)
	_camera.current = true
	_effect = Composite.new()
	_effect.enabled = false
	_effect.light_direction = direction
	_effect.samples = 16
	var compositor := Compositor.new()
	compositor.compositor_effects = [_effect]
	_camera.compositor = compositor
	_report["seam"] = _seam
	_report["scene"] = {"aircraft": _aircraft, "height_m": _height, "msaa": _msaa, "view": _view, "foot": [foot.x, foot.y, foot.z]}


func _setup_gpu() -> void:
	var rd := RenderingServer.get_rendering_device()
	_registry = Registry.new()
	if rd == null or not _registry.setup(rd):
		_failed = "registry setup: " + (_registry.error if rd != null else "no RenderingDevice")
		return
	var added: int = _registry.bind_aircraft(_model, Projected.collect(_model))
	if added < 0:
		_failed = "bind_aircraft: " + _registry.error
		return
	_effect.registry = _registry
	_gpu_ready = true


## After every presentation update of the frame and before the viewport is drawn.
func _pre_draw() -> void:
	if not _gpu_ready or _failed != "":
		return
	_registry.snapshot()
	RenderingServer.call_on_render_thread(_commit)
	if _seam == "integrated":
		if _tracing:
			RenderingServer.call(&"openrc_rt_set_scene", _registry.tlas, SUN.normalized(), tan(deg_to_rad(0.265)), 16,
				PackedVector4Array(_registry.spheres()), 0)
		else:
			RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)


func _commit() -> void:
	if not _registry.commit():
		_failed = "commit: " + _registry.error


func _configure(native: bool, composite: bool, debug: bool) -> void:
	for entry: Array in _casters:
		var instance := entry[0] as MeshInstance3D
		if is_instance_valid(instance):
			instance.cast_shadow = entry[1] if native else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_tracing = composite
	_effect.enabled = composite and _seam != "integrated"
	_effect.debug_view = debug


func _capture(label: String) -> void:
	var image := root.get_texture().get_image()
	_images[label] = image
	if _out != "":
		image.save_png(_out.path_join(label + ".png"))


## Linear luminance: the capture is sRGB-encoded while the composite scales linear colour.
func _luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return 0.2126 * linear.r + 0.7152 * linear.g + 0.0722 * linear.b


## Sets the composite's per-channel strength from the native shadow's linear darkness.
func _calibrate() -> void:
	if _seam == "integrated":
		return # the renderer's own lighting needs no calibration
	var none: Image = _images["none"]
	var native: Image = _images["native"]
	var samples := []
	for y in range(0, none.get_height(), 2):
		for x in range(0, none.get_width(), 2):
			var lit := none.get_pixel(x, y).srgb_to_linear()
			var shadowed := native.get_pixel(x, y).srgb_to_linear()
			var lit_luminance := 0.2126 * lit.r + 0.7152 * lit.g + 0.0722 * lit.b
			var ratio := (0.2126 * shadowed.r + 0.7152 * shadowed.g + 0.0722 * shadowed.b) / maxf(lit_luminance, 1e-6)
			if lit_luminance > 0.01 and ratio < 0.9 and minf(lit.r, minf(lit.g, lit.b)) > 0.005:
				samples.append([ratio, shadowed.r / lit.r, shadowed.g / lit.g, shadowed.b / lit.b])
	samples.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if samples.size() < 50:
		_report["calibration"] = {"pixels": samples.size(), "note": "native shadow too small to calibrate; default ratio kept"}
		return
	# The darkest fifth is the umbra.
	var kept := samples.slice(0, maxi(10, samples.size() / 5))
	var mean := Vector3.ZERO
	for sample: Array in kept:
		mean += Vector3(sample[1], sample[2], sample[3])
	mean /= float(kept.size())
	# On the flat ground, kept = 1 / (1 + ratio * facing) with facing = sun elevation sine.
	var facing := SUN.normalized().y
	var ratio := Vector3((1.0 / mean.x - 1.0) / facing, (1.0 / mean.y - 1.0) / facing, (1.0 / mean.z - 1.0) / facing)
	_effect.sun_to_ambient = ratio
	_report["calibration"] = {"pixels": samples.size() * 4, "native_umbra_ratio_rgb": [mean.x, mean.y, mean.z],
		"sun_to_ambient": [ratio.x, ratio.y, ratio.z]}


## Shadow masks from the darkening against the image without an aircraft shadow.
func _compare() -> void:
	var none: Image = _images["none"]
	var native: Image = _images["native"]
	var traced: Image = _images["rt"]
	var both_native := 0
	var only_native := 0
	var only_traced := 0
	var native_sum := 0.0
	var traced_sum := 0.0
	var umbra := 0
	for y in none.get_height():
		for x in none.get_width():
			var lit := _luminance(none.get_pixel(x, y))
			if lit <= 0.02:
				continue
			var a := _luminance(native.get_pixel(x, y)) / lit
			var b := _luminance(traced.get_pixel(x, y)) / lit
			var in_native := a < 0.92
			var in_traced := b < 0.92
			if in_native and in_traced:
				both_native += 1
			elif in_native:
				only_native += 1
			elif in_traced:
				only_traced += 1
			if a < 0.75 and b < 0.75:
				native_sum += a
				traced_sum += b
				umbra += 1
	var union := both_native + only_native + only_traced
	_report["comparison"] = {"shadow_pixels_both": both_native, "native_only": only_native, "traced_only": only_traced,
		"iou": float(both_native) / float(maxi(union, 1)), "umbra_pixels": umbra,
		"native_umbra_ratio": native_sum / float(maxi(umbra, 1)), "traced_umbra_ratio": traced_sum / float(maxi(umbra, 1))}


## Horizontal extent of everything darker than the capture without an aircraft shadow.
func _shadow_extent(image: Image) -> Dictionary:
	var none: Image = _images["none"]
	var low := image.get_width()
	var high := -1
	var count := 0
	for y in range(0, image.get_height(), 2):
		for x in image.get_width():
			var lit := _luminance(none.get_pixel(x, y))
			if lit > 0.02 and _luminance(image.get_pixel(x, y)) < lit * 0.92:
				low = mini(low, x)
				high = maxi(high, x)
				count += 1
	return {"left": low, "right": high, "width": maxi(high - low + 1, 0), "pixels": count * 2}


## With both shadows drawn, a traced shadow that lags one frame makes the dark area wider by one frame of travel.
func _compare_motion() -> void:
	var still := _shadow_extent(_images["both"])
	var moving := _shadow_extent(_images["both-moving"])
	var metres_per_pixel := 0.0
	if _camera != null:
		var a := _camera.unproject_position(Vector3(_rest_x, 0.0, _model.position.z))
		var b := _camera.unproject_position(Vector3(_rest_x + 1.0, 0.0, _model.position.z))
		metres_per_pixel = 1.0 / maxf(a.distance_to(b), 1e-3)
	_report["motion"] = {"metres_per_frame": _motion, "still": still, "moving": moving,
		"extra_width_px": int(moving.width) - int(still.width),
		"one_frame_of_travel_px": _motion / maxf(metres_per_pixel, 1e-6)}


func _finish() -> bool:
	_report["failed"] = _failed
	if _effect != null:
		_report["effect"] = {"traced_frames": _effect.traced_frames, "last_error": _effect.last_error,
			"color_format": _effect.color_format, "samples": _effect.samples}
	if _registry != null:
		_report["registry"] = _registry.describe()
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	_report["viewport"] = [root.size.x, root.size.y]
	if _out != "":
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t"))
			file.close()
	print("S1-RESULT ", "FAILED: " + _failed if _failed != "" else "ok", " ", JSON.stringify(_report))
	if _camera != null:
		_camera.compositor = null
	_effect = null
	if _registry != null:
		RenderingServer.call_on_render_thread(_registry.release)
	quit(0 if _failed == "" and (_report.get("effect", {}) as Dictionary).get("last_error", "") == "" else 1)
	return true

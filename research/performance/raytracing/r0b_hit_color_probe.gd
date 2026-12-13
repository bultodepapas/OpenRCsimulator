## VQ-RT-R0 follow-up probe: the hit colour of the ray-traced specular term (lane patch 0010) in the engine-owned
## caster scene (patch 0006). Run with the application as project on a lane engine built through patch 0010 and started
## with rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--samples=1] [--range=3.0] [--max-roughness=0.4] \
##       [--strength=1] [--sun=0.3] [--blocker-reference]
## A red box and a white box hover over a glossy dark metal floor under a uniform bright sky and a weak sun. Both boxes
## are marked as engine-scene casters, their own shadow casting off. One view is captured four times:
## - off: no specular term; the floor mirrors sky everywhere;
## - occlusion: the term with hit colour off (patch 0007's behaviour); the boxes' mirror images turn dark;
## - hit_default: hit colour on before any caster colour is set; both images show the default grey;
## - hit_color: hit colour on after instance_set_openrc_rt_caster_color() gave each box its albedo colour.
## probe.json reports, per capture, the mean linear RGB and luminance of predeclared regions and the engine status:
## - red_reflection / white_reflection: the floor where the camera sees the mirror image of each box's centre;
## - floor_between: the floor whose reflection passes between the boxes (control: unchanged);
## - floor_aside: the floor whose reflection leaves the scene away from the boxes (control: unchanged);
## - red_face / white_face: the boxes' front faces, for reference.
## Expected: occlusion darkens both reflections; hit_color makes the red one red-dominant and the white one neutral and
## bright; hit_default makes both neutral; the controls do not change.
## --blocker-reference requires a nonzero sun and adds two captures with a sun blocker above the red face. The current packed-colour
## path should keep its red reflection while the directly viewed face darkens. This is the control for L1.
extends SceneTree

const SETTLE := 12
const MODES: Array[String] = ["off", "occlusion", "hit_default", "hit_color"]
const FLOOR_SIZE := 8.0
const BOX_SIZE := 0.5
const BOX_HEIGHT := 0.6 # Centre height above the floor; the boxes hover, so their mirror images are unambiguous.
const RED_CENTRE := Vector3(-0.75, BOX_HEIGHT, 0.0)
const WHITE_CENTRE := Vector3(0.75, BOX_HEIGHT, 0.0)
const RED_ALBEDO := Color(0.8, 0.08, 0.06)
const WHITE_ALBEDO := Color(0.9, 0.9, 0.9)
const SKY_COLOR := Color(0.82, 0.86, 0.94)
const EYE := Vector3(0.0, 1.4, 4.2)
const TARGET := Vector3(0.0, 0.25, 0.6)
const REGION_HALF := 8 # Pixels on each side of a region's centre: 17 x 17 pixels.

var _out := ""
var _samples := 1
var _range := 3.0
var _max_roughness := 0.4
var _strength := 1.0
var _sun_energy := 0.3
var _frame := 0
var _step := 0
var _wait := 0
var _mode := "off"
var _modes: Array[String] = MODES.duplicate()
var _blocker_reference := false
var _fixed_sample_frame := -1
var _camera: Camera3D
var _sun: DirectionalLight3D
var _red: MeshInstance3D
var _white: MeshInstance3D
var _colors_set := false
var _failed := ""
var _report := {"step": "VQ-RT-R0 hit colour probe (patch 0010)", "format": 1, "captures": []}


func _initialize() -> void:
	for argument: String in OS.get_cmdline_user_args():
		if argument.begins_with("--out="):
			_out = argument.trim_prefix("--out=")
			if _out.ends_with(".json"):
				_out = _out.get_base_dir()
		elif argument == "--blocker-reference":
			_blocker_reference = true
		elif argument.begins_with("--samples="):
			_samples = clampi(int(argument.trim_prefix("--samples=")), 1, 4)
		elif argument.begins_with("--range="):
			_range = clampf(float(argument.trim_prefix("--range=")), 0.05, 100.0)
		elif argument.begins_with("--max-roughness="):
			_max_roughness = clampf(float(argument.trim_prefix("--max-roughness=")), 0.02, 1.0)
		elif argument.begins_with("--strength="):
			_strength = clampf(float(argument.trim_prefix("--strength=")), 0.0, 1.0)
		elif argument.begins_with("--sun="):
			_sun_energy = clampf(float(argument.trim_prefix("--sun=")), 0.0, 4.0)

	if _blocker_reference:
		_fixed_sample_frame = 0
		_modes.append_array(["blocked_off", "blocked_hit_color"])
		if _sun_energy <= 0.0:
			_failed = "--blocker-reference needs a nonzero --sun"


func _process(_delta: float) -> bool:
	_frame += 1
	if _failed != "":
		return _finish()
	if _frame == 3:
		for method: StringName in [&"openrc_rt_set_engine_scene", &"instance_set_openrc_rt_caster", &"instance_set_openrc_rt_caster_color", &"openrc_rt_set_specular"]:
			if not RenderingServer.has_method(method):
				_failed = "this engine has no RenderingServer.%s: the probe needs the ray-tracing lane through patch 0010" % method
				return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "the engine's scene queries are not available: start with rendering/openrc/ray_tracing/scene_queries=true on a Vulkan device with ray queries"
			return _finish()
		_build_scene()
		return false
	if _frame < 3:
		return false
	_send_frame()
	if _frame < 3 + SETTLE:
		return false # BLAS builds and the first engine TLAS.
	if _frame == 3 + SETTLE:
		var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
		_report["status_settled"] = status
		if not bool(status.get("engine_scene", false)) or int(status.get("tlas_instances", 0)) < 2:
			_failed = "the engine-owned caster scene is not tracing both boxes: engine_scene=%s tlas_instances=%s engine_error=%s" % [status.get("engine_scene"), status.get("tlas_instances"), status.get("engine_error")]
			return _finish()
	if _wait > 0:
		_wait -= 1
		return false
	if _step > 0:
		_capture(_modes[_step - 1])
		if _failed != "":
			return _finish()
	if _step >= _modes.size():
		return _finish()
	_begin_mode(_modes[_step])
	_step += 1
	_wait = SETTLE
	return false


func _begin_mode(mode: String) -> void:
	_mode = mode
	if _mode == "blocked_off":
		_add_sun_blocker()
	if _mode == "hit_color" and not _colors_set:
		# The application's rule: the caster's diffuse albedo colour, sRGB-encoded like BaseMaterial3D.albedo_color.
		RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), RED_ALBEDO)
		RenderingServer.call(&"instance_set_openrc_rt_caster_color", _white.get_instance(), WHITE_ALBEDO)
		_colors_set = true


## The sun, samples and frame index every frame, as the application's controller does; the specular setting per mode.
func _send_frame() -> void:
	var toward_sun := _sun.global_transform.basis.z if _sun != null else Vector3.UP
	# Hold patch 0018's ray rotation fixed across every arm of the blocker comparison.
	var sample_frame := _fixed_sample_frame if _fixed_sample_frame >= 0 else _frame
	RenderingServer.call(&"openrc_rt_set_scene", RID(), toward_sun, 0.004625, 4, PackedVector4Array(), sample_frame)
	var samples := 0 if _mode in ["off", "blocked_off"] else _samples
	var hit_color := _mode in ["hit_default", "hit_color", "blocked_hit_color"]
	RenderingServer.call(&"openrc_rt_set_specular", samples, _range, _max_roughness, _strength, hit_color)


func _build_scene() -> void:
	root.msaa_3d = Viewport.MSAA_4X
	var world := Node3D.new()
	root.add_child(world)

	# Uniform bright sky: the ambient light and every reflection come from it.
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

	# A weak sun from behind the camera's right; with sun energy 0 the hits are lit by the sky alone.
	_sun = DirectionalLight3D.new()
	_sun.light_energy = _sun_energy
	_sun.shadow_enabled = true
	world.add_child(_sun)
	_sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)

	# Glossy dark floor: a polished dark metal, so its appearance is the reflected scene at about a sixth of its light.
	var floor_instance := MeshInstance3D.new()
	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(FLOOR_SIZE, FLOOR_SIZE)
	floor_instance.mesh = floor_mesh
	var polished := StandardMaterial3D.new()
	polished.albedo_color = Color(0.45, 0.45, 0.47)
	polished.metallic = 1.0
	polished.roughness = 0.06
	floor_instance.material_override = polished
	world.add_child(floor_instance)

	_red = _box(world, RED_CENTRE, RED_ALBEDO)
	_white = _box(world, WHITE_CENTRE, WHITE_ALBEDO)

	_camera = Camera3D.new()
	_camera.fov = 40.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(EYE, TARGET, Vector3.UP)

	RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, true)
	_report["scene"] = {
		"samples": _samples,
		"range_m": _range,
		"max_roughness": _max_roughness,
		"strength": _strength,
		"sun_energy": _sun_energy,
		"fixed_sample_frame": _fixed_sample_frame if _fixed_sample_frame >= 0 else null,
		"floor": {"metallic": polished.metallic, "roughness": polished.roughness, "albedo": polished.albedo_color.to_html(false), "size_m": FLOOR_SIZE},
		"boxes": {"size_m": BOX_SIZE, "red": {"centre": _vector(RED_CENTRE), "albedo": RED_ALBEDO.to_html(false)}, "white": {"centre": _vector(WHITE_CENTRE), "albedo": WHITE_ALBEDO.to_html(false)}},
		"sky": SKY_COLOR.to_html(false),
		"eye": _vector(EYE),
		"target": _vector(TARGET),
	}


## A diffuse box marked as an engine-scene caster. Its shadow-map casting is off, as the application's ownership rule
## does; the traced surface set is unaffected by that setting.
func _box(world: Node3D, centre: Vector3, albedo: Color) -> MeshInstance3D:
	var box := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(BOX_SIZE, BOX_SIZE, BOX_SIZE)
	box.mesh = mesh
	var material := StandardMaterial3D.new()
	material.albedo_color = albedo
	material.roughness = 0.85
	box.material_override = material
	box.position = centre
	box.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(box)
	RenderingServer.call(&"instance_set_openrc_rt_caster", box.get_instance(), true)
	return box


func _add_sun_blocker() -> void:
	var blocker := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.85, 0.85, 0.06)
	blocker.mesh = mesh
	_red.get_parent().add_child(blocker)
	var face := RED_CENTRE + Vector3.BACK * BOX_SIZE * 0.5
	var basis := _sun.global_transform.basis
	blocker.global_transform = Transform3D(basis, face + basis.z * 1.1)
	RenderingServer.call(&"instance_set_openrc_rt_caster", blocker.get_instance(), true)


func _capture(mode: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var err := image.save_png(_out.path_join(mode + ".png"))
		if err != OK:
			_failed = "cannot save %s capture: %s" % [mode, error_string(err)]
			return
	var half := BOX_SIZE * 0.5
	var regions := {
		"red_reflection": _mirror_point(EYE, RED_CENTRE),
		"white_reflection": _mirror_point(EYE, WHITE_CENTRE),
		"floor_between": _mirror_point(EYE, Vector3(0.0, BOX_HEIGHT, 0.0)),
		"floor_aside": Vector3(1.4, 0.0, 2.0), # Its reflection runs toward +x, away from both boxes.
		"red_face": RED_CENTRE + Vector3(0.0, 0.0, half),
		"white_face": WHITE_CENTRE + Vector3(0.0, 0.0, half),
	}
	var measured := {}
	for region: String in regions:
		measured[region] = _region_color(image, regions[region])
	_report["captures"].append({"mode": mode, "regions": measured, "status": RenderingServer.call(&"openrc_rt_get_status")})


## Floor point (the plane y = 0) where a camera at `eye` sees the mirror image of `target`.
func _mirror_point(eye: Vector3, target: Vector3) -> Vector3:
	var image := Vector3(target.x, -target.y, target.z)
	return eye.lerp(image, eye.y / (eye.y - image.y))


## Mean linear RGB and Rec. 709 luminance of a 17 x 17 pixel window around the screen position of `point`; the
## capture is sRGB-encoded after a linear tonemapper.
func _region_color(image: Image, point: Vector3) -> Dictionary:
	if _camera.is_position_behind(point):
		return {"error": "behind the camera", "world": _vector(point)}
	var visible := root.get_visible_rect().size
	var size := image.get_size()
	var pixel := _camera.unproject_position(point) * Vector2(size) / visible
	var cx := int(round(pixel.x))
	var cy := int(round(pixel.y))
	if cx - REGION_HALF < 0 or cy - REGION_HALF < 0 or cx + REGION_HALF >= size.x or cy + REGION_HALF >= size.y:
		return {"error": "off screen", "pixel": [cx, cy], "world": _vector(point)}
	var sum := Vector3.ZERO
	var count := 0
	for y in range(cy - REGION_HALF, cy + REGION_HALF + 1):
		for x in range(cx - REGION_HALF, cx + REGION_HALF + 1):
			var lin := image.get_pixel(x, y).srgb_to_linear()
			sum += Vector3(lin.r, lin.g, lin.b)
			count += 1
	var mean := sum / float(count)
	return {"pixel": [cx, cy], "pixels": count, "linear_rgb": _vector(mean, 0.0001), "luminance": snappedf(_luminance(mean), 0.0001), "world": _vector(point)}


func _luminance(rgb: Vector3) -> float:
	return 0.2126 * rgb.x + 0.7152 * rgb.y + 0.0722 * rgb.z


func _rgb(mode: String, region: String) -> Vector3:
	for capture: Dictionary in _report["captures"]:
		if capture.mode == mode:
			var entry: Dictionary = capture.regions.get(region, {})
			if entry.has("linear_rgb"):
				var rgb: Array = entry.linear_rgb
				return Vector3(rgb[0], rgb[1], rgb[2])
	return Vector3(-1.0, -1.0, -1.0)


## The expectations of the header, each with the numbers it was judged on. Missing regions fail their check.
func _checks() -> Dictionary:
	var checks := {}
	for box: String in ["red", "white"]:
		var region := box + "_reflection"
		var off := _rgb("off", region)
		var occluded := _rgb("occlusion", region)
		checks[box + "_occlusion_darkens"] = {"ok": off.x >= 0.0 and occluded.x >= 0.0 and _luminance(occluded) < 0.35 * _luminance(off), "off": _luminance(off), "occlusion": _luminance(occluded)}
		var grey := _rgb("hit_default", region)
		checks[box + "_default_is_neutral"] = {"ok": grey.x >= 0.0 and _luminance(grey) > _luminance(occluded) + 0.002 and _balance(grey) > 0.6, "rgb": _vector(grey, 0.0001), "balance": snappedf(_balance(grey), 0.001)}
	var red := _rgb("hit_color", "red_reflection")
	var red_occluded := _rgb("occlusion", "red_reflection")
	checks["red_hit_is_red"] = {"ok": red.x >= 0.0 and red.x > 2.0 * maxf(red.y, red.z) and red.x > red_occluded.x + 0.002, "rgb": _vector(red, 0.0001)}
	var white := _rgb("hit_color", "white_reflection")
	var white_occluded := _rgb("occlusion", "white_reflection")
	checks["white_hit_is_white"] = {"ok": white.x >= 0.0 and _balance(white) > 0.6 and _luminance(white) > 2.0 * _luminance(white_occluded) + 0.002, "rgb": _vector(white, 0.0001), "balance": snappedf(_balance(white), 0.001)}
	for region: String in ["floor_between", "floor_aside"]:
		var reference := _luminance(_rgb("off", region))
		var worst := 0.0
		for mode: String in MODES:
			var value := _rgb(mode, region)
			worst = maxf(worst, absf(_luminance(value) - reference) if value.x >= 0.0 else INF)
		checks[region + "_unchanged"] = {"ok": reference >= 0.0 and worst <= 0.003 + 0.03 * reference, "off": reference, "max_difference": worst}
	if _blocker_reference:
		var lit := _luminance(_rgb("hit_color", "red_face"))
		var shaded := _luminance(_rgb("blocked_hit_color", "red_face"))
		checks["blocker_shades_red_face"] = {"ok": shaded >= 0.0 and lit - shaded > 0.1 * lit,
				"lit": lit, "shaded": shaded}
		for region: String in ["red_reflection", "white_reflection", "white_face"]:
			checks["packed_color_stable_" + region] = _stable_rgb("hit_color", "blocked_hit_color", region)
		checks["receiver_stable_without_rt_specular"] = _stable_rgb("off", "blocked_off", "red_reflection")
		var last_status: Dictionary = _report.captures.back().status
		var before := int(_report.status_settled.get("tlas_instances", 0))
		var after := int(last_status.get("tlas_instances", 0))
		checks["blocker_in_traced_scene"] = {"ok": after == before + 1, "before": before, "after": after}
	return checks


func _stable_rgb(before_mode: String, after_mode: String, region: String) -> Dictionary:
	var before := _rgb(before_mode, region)
	var after := _rgb(after_mode, region)
	var delta := (after - before).abs()
	return {"ok": before.x >= 0.0 and after.x >= 0.0 and delta[delta.max_axis_index()] <= 0.003,
			"before": _vector(before, 0.0001), "after": _vector(after, 0.0001)}


## Smallest over largest channel: 1 for neutral grey, near 0 for a saturated colour.
func _balance(rgb: Vector3) -> float:
	var largest := maxf(rgb.x, maxf(rgb.y, rgb.z))
	return minf(rgb.x, minf(rgb.y, rgb.z)) / largest if largest > 0.0 else 0.0


func _vector(value: Vector3, step: float = 0.001) -> Array:
	return [snappedf(value.x, step), snappedf(value.y, step), snappedf(value.z, step)]


func _finish() -> bool:
	_report["failed"] = _failed
	if _failed == "":
		var checks := _checks()
		_report["checks"] = checks
		var ok := true
		for name: String in checks:
			ok = ok and bool(checks[name].ok)
		_report["ok"] = ok
	_report["engine"] = Engine.get_version_info().string
	_report["adapter"] = RenderingServer.get_video_adapter_name()
	if RenderingServer.has_method(&"openrc_rt_get_status"):
		_report["final_status"] = RenderingServer.call(&"openrc_rt_get_status")
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		var file := FileAccess.open(_out.path_join("probe.json"), FileAccess.WRITE)
		if file != null:
			file.store_string(JSON.stringify(_report, "\t") + "\n")
			file.close()
		else:
			_failed = "cannot write probe.json: " + error_string(FileAccess.get_open_error())
	var summary := PackedStringArray()
	for capture: Dictionary in _report.get("captures", []):
		for region: String in ["red_reflection", "white_reflection"]:
			var entry: Dictionary = capture.regions.get(region, {})
			summary.append("%s/%s=%s" % [capture.mode, region, str(entry.get("linear_rgb", entry.get("error", "?")))])
	if _failed != "":
		printerr("R0B-RESULT FAILED: " + _failed)
	else:
		print("R0B-RESULT ", "ok" if bool(_report.get("ok", false)) else "CHECKS FAILED", " ", ", ".join(summary))
	if RenderingServer.has_method(&"instance_set_openrc_rt_caster_color"):
		RenderingServer.call(&"openrc_rt_set_specular", 0, 1.0, 0.4, 0.0, true)
	if RenderingServer.has_method(&"openrc_rt_set_engine_scene") and root.get_world_3d() != null:
		RenderingServer.call(&"openrc_rt_set_engine_scene", root.get_world_3d().scenario, false)
	if RenderingServer.has_method(&"openrc_rt_set_scene"):
		RenderingServer.call(&"openrc_rt_set_scene", RID(), Vector3.UP, 0.0, 1, PackedVector4Array(), 0)
	quit(0 if _failed == "" and bool(_report.get("ok", false)) else 1)
	return true

## VQ-RT-E4 probe: engine-owned shadow ownership (lane patches 0011, 0015 and 0024).
## Run with the application as project on a lane engine started with
## rendering/openrc/ray_tracing/scene_queries=true:
##   <lane godot> --path app --rendering-method forward_plus --rendering-driver vulkan --resolution 1920x1080 \
##       --script <absolute path to this file> -- --out=<dir> [--samples=8]
## Four boxes keep their own shadow casting enabled and are marked; the sun casts shadow maps. The script never switches
## casting off: the engine decides per instance which casters leave the sun's shadow maps. Every phase compares the
## shadow under each box with a reference capture taken before the engine scene is enabled, so a missing shadow (or a
## darker one) shows as a different ratio. Phases: reference (engine scene off), owned (engine scene and ownership on),
## covered (the fourth box's protruding alpha-scissor card gets a foliage mark for this phase only),
## swapped (box A gets a new mesh, which drops its mark: it must keep a native shadow), deformed (box C, a blend-shape
## mesh traced while its weight is zero, gets a non-zero weight: it must keep a native shadow), disabled (engine scene
## off again: all native).
extends SceneTree

const SETTLE := 12
const HEIGHT := 1.5
## Ratios of shadowed to lit ground under the same box may differ by this much between the shadow map and the traced
## shadow (different penumbra and filtering); a missing shadow differs by far more.
const TOLERANCE := 0.1
const BOXES := {"a": Vector3(-3.0, HEIGHT, 0.0), "b": Vector3(3.0, HEIGHT, 0.0), "c": Vector3(0.0, HEIGHT, -3.0),
	"mixed": Vector3(-1.5, HEIGHT, 2.6)}
const CARD_CENTER := Vector3(2.0, 0.0, 0.0)
const CARD_WIDTH := 3.0

var _out := ""
var _samples := 8
var _frame := 0
var _camera: Camera3D
var _sun: DirectionalLight3D
var _nodes := {}
var _points := BOXES.duplicate()
var _failed := ""
var _checks := {}
var _report := {"step": "VQ-RT-E4 shadow ownership probe", "format": 1}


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
		if not RenderingServer.has_method(&"openrc_rt_set_engine_shadow_ownership"):
			_failed = "this engine has no engine-owned shadow ownership (lane patch 0011)"
			return _finish()
		if not RenderingServer.has_method(&"instance_set_openrc_rt_caster_coverage"):
			_failed = "this engine has no caster coverage (lane patch 0015)"
			return _finish()
		if not bool(RenderingServer.call(&"openrc_rt_is_available")):
			_failed = "scene queries are not enabled on this engine"
			return _finish()
		_build_scene()
		return false
	# The sun and sample count are sent every frame, as the application's controller does.
	RenderingServer.call(&"openrc_rt_set_scene", RID(), _sun.global_transform.basis.z, 0.004625, _samples,
			PackedVector4Array(), _frame)
	var scenario := root.get_world_3d().scenario
	if _frame == 3 + SETTLE:
		_capture("reference")
		for point: String in _points:
			var ratio := _ratio("reference", point)
			if point == "gap":
				_expect("reference_gap_lit", ratio > 0.9)
			else:
				_expect("reference_" + point + "_shadow", ratio >= 0.0 and ratio < 0.85)
		RenderingServer.call(&"openrc_rt_set_engine_shadow_ownership", true)
		RenderingServer.call(&"openrc_rt_set_engine_scene", scenario, true)
	elif _frame == 3 + SETTLE * 2:
		var status := _status("owned")
		_compare("owned")
		_expect("owned_ownership", bool(status.get("engine_shadow_ownership", false)))
		_expect_status(status, "traced_instances", 3)
		_expect_status(status, "excluded_from_shadow_maps", 3)
		_expect_status(status, "instances_partial", 1)
		_expect_status(status, "skipped_alpha_tested", 1)
		_expect_status(status, "tlas_instances", 4) # The mixed box's opaque surface still participates.
		_expect("owned_mixed_not_traced", not _is_traced("mixed"))
		for box: String in ["a", "b", "c"]:
			_expect("owned_" + box + "_is_traced", _is_traced(box))
		_set_mixed_coverage(0.5)
	elif _frame == 3 + SETTLE * 3:
		var status := _status("covered")
		# A foliage mark substitutes fixed dapple for the actual holes. Compare only the opaque surfaces.
		_compare("covered")
		_expect("covered_mixed_is_traced", _is_traced("mixed"))
		_expect_status(status, "traced_instances", 4)
		_expect_status(status, "excluded_from_shadow_maps", 4)
		_expect_status(status, "instances_partial", 0)
		_expect_status(status, "skipped_alpha_tested", 0)
		_expect_status(status, "alpha_tested_traced_coverage", 1)
		_expect_status(status, "coverage_tlas_instances", 1)
		_expect_status(status, "tlas_instances", 5)
		_set_mixed_coverage(-1.0)
		# A new mesh replaces box A's base, which drops its mark: it must cast natively at once.
		var replacement := BoxMesh.new()
		(_nodes["a"] as MeshInstance3D).mesh = replacement
	elif _frame == 3 + SETTLE * 4:
		var status := _status("swapped")
		_compare("swapped")
		_expect("swapped_a_not_traced", not _is_traced("a"))
		_expect("swapped_mixed_not_traced", not _is_traced("mixed"))
		_expect_status(status, "traced_instances", 2)
		_expect_status(status, "skipped_alpha_tested", 1)
		# A non-zero blend weight deforms box C; the engine skips it and its shadow must come from the shadow maps.
		(_nodes["c"] as MeshInstance3D).set_blend_shape_value(0, 0.5)
	elif _frame == 3 + SETTLE * 5:
		var status := _status("deformed")
		_compare("deformed")
		_expect("deformed_c_not_traced", not _is_traced("c"))
		_expect_status(status, "traced_instances", 1)
		_expect_status(status, "skipped_skinned", 1)
		RenderingServer.call(&"openrc_rt_set_engine_scene", scenario, false)
	elif _frame == 3 + SETTLE * 6:
		var status := _status("disabled")
		_compare("disabled")
		_expect("disabled_engine_scene", not bool(status.get("engine_scene", true)))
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

	for box: String in BOXES:
		var node := MeshInstance3D.new()
		if box == "mixed":
			node.mesh = _mixed_box()
			# Keep all three ground samples in view, including the one just behind the box.
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			_points["gap"] = BOXES[box] + CARD_CENTER
			_points["cutout"] = _points["gap"] + Vector3.RIGHT * (CARD_WIDTH * 0.375)
		else:
			node.mesh = _blend_shape_box() if box == "c" else BoxMesh.new()
		node.position = BOXES[box]
		world.add_child(node)
		# Shadow casting stays enabled. The engine decides ownership.
		RenderingServer.call(&"instance_set_openrc_rt_caster", node.get_instance(), true)
		_nodes[box] = node

	_camera = Camera3D.new()
	_camera.fov = 45.0
	world.add_child(_camera)
	_camera.current = true
	_camera.look_at_from_position(Vector3(0.0, 6.0, 10.0), Vector3(0.0, 0.3, 0.0), Vector3.UP)
	_report["scene"] = {"boxes": BOXES.keys(), "samples": _samples}


## A single instance with two casting surfaces. The card's outer quarters cast, its middle half is open.
func _mixed_box() -> ArrayMesh:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, BoxMesh.new().get_mesh_arrays())
	var card := PlaneMesh.new()
	card.size = Vector2(CARD_WIDTH, 1.5)
	card.center_offset = CARD_CENTER
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, card.get_mesh_arrays())
	var mask := Image.create(4, 1, false, Image.FORMAT_RGBA8)
	mask.fill(Color.WHITE)
	mask.set_pixel(1, 0, Color.TRANSPARENT)
	mask.set_pixel(2, 0, Color.TRANSPARENT)
	var material := StandardMaterial3D.new()
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.albedo_texture = ImageTexture.create_from_image(mask)
	mesh.surface_set_material(1, material)
	return mesh


func _set_mixed_coverage(coverage: float) -> void:
	RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", (_nodes["mixed"] as MeshInstance3D).get_instance(),
			coverage, 8)


## A unit box with one blend shape (all weights zero at first: drawn undeformed, so the engine traces it).
func _blend_shape_box() -> ArrayMesh:
	var source := BoxMesh.new().get_mesh_arrays()
	var lifted: PackedVector3Array = (source[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
	for index: int in lifted.size():
		lifted[index] += Vector3(0.0, 0.3, 0.0)
	var shape := []
	shape.resize(Mesh.ARRAY_MAX)
	shape[Mesh.ARRAY_VERTEX] = lifted
	shape[Mesh.ARRAY_NORMAL] = source[Mesh.ARRAY_NORMAL]
	shape[Mesh.ARRAY_TANGENT] = source[Mesh.ARRAY_TANGENT]
	var shapes: Array[Array] = [shape]
	var mesh := ArrayMesh.new()
	mesh.add_blend_shape(&"lift")
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, source, shapes)
	return mesh


func _is_traced(box: String) -> bool:
	return bool(RenderingServer.call(&"openrc_rt_instance_is_traced", (_nodes[box] as MeshInstance3D).get_instance()))


func _status(phase: String) -> Dictionary:
	var status: Dictionary = RenderingServer.call(&"openrc_rt_get_status")
	_report["status_" + phase] = status
	_capture(phase)
	return status


## One shadow under each box: the same ratio as in the reference capture, within the tolerance.
func _compare(phase: String) -> void:
	for box: String in (BOXES if phase == "covered" else _points):
		var difference := absf(_ratio(phase, box) - _ratio("reference", box))
		_expect(phase + "_" + box + "_one_shadow", difference <= TOLERANCE)


func _ratio(phase: String, box: String) -> float:
	var entry: Dictionary = _report.get(phase, {})
	return float((entry.get(box, {}) as Dictionary).get("ratio", -1.0))


func _expect(name: String, passed: bool) -> void:
	_checks[name] = passed


func _expect_status(status: Dictionary, key: String, expected: int) -> void:
	_checks[key + "_" + str(expected) + "_" + str(_frame)] = int(status.get(key, -1)) == expected


func _capture(phase: String) -> void:
	var image := root.get_texture().get_image()
	if image == null:
		_failed = "no image"
		return
	var toward_sun := _sun.global_transform.basis.z
	# Lit reference in front of the boxes: this sun throws their shadows toward -x and -z.
	var lit := _luminance(image, Vector3(0.0, 0.0, 4.0))
	var entry := {"lit_luminance": lit}
	for box: String in _points:
		var position: Vector3 = _points[box]
		var shadow_point := Vector3(position.x, 0.0, position.z) - toward_sun * (position.y / maxf(toward_sun.y, 0.05))
		shadow_point.y = 0.0
		var shadow := _luminance(image, shadow_point)
		entry[box] = {"shadow_luminance": shadow, "ratio": snappedf(shadow / maxf(lit, 1e-6), 0.001)}
	if _out != "":
		DirAccess.make_dir_recursive_absolute(_out)
		entry["file"] = phase + ".png"
		entry["save_error"] = image.save_png(_out.path_join(phase + ".png"))
	_report[phase] = entry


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
		printerr("e4 ownership probe: " + _failed)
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
	print("e4 ownership probe ", JSON.stringify(_report))
	quit(1 if _failed != "" or not bool(_report.get("ok", false)) else 0)
	return true

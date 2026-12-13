## L4. Same lit scene. Compare the planar capture through the end of the
## main viewport with the main viewport performing its own water queries.
extends "v2_club_probe.gd"

const Reflection := preload("res://render/lake/lake_reflection.gd")
const WATER := 32768
var _mirror_begin := ""
var _mirror_end := ""


func _initialize() -> void:
	super._initialize()
	_output_size = Vector2i(1920, 1080)
	_workload = "club-stik-water-owner-1080-vulkan-4x"
	_candidate = OS.get_environment("OPENRC_LAKE_REFLECTIONS") == ""
	_variant = 3389128 if _candidate else 3389128 & ~WATER


func _process(delta: float) -> bool:
	if _flight.timing_ready and _frame == 0:
		if not _field_budget.is_empty() or not "--lake_target=level" in OS.get_cmdline_user_args():
			return _abort("Requires the fixed lake target without field sampling")
		if not _candidate:
			var planar: Node = _flight._field_node.get_node_or_null("Lake/PlanarReflection")
			if not is_instance_valid(planar) or not is_instance_valid(planar.reflect_viewport):
				return _abort("Missing planar viewport")
			var rid: RID = planar.reflect_viewport.get_viewport_rid()
			_mirror_begin = "vp_begin_" + str(rid.get_id())
			_mirror_end = "vp_end_" + str(rid.get_id())
			RenderingServer.viewport_set_measure_render_time(rid, true)
	return super._process(delta)


func _valid() -> bool:
	var key := "before" if _sent == 0 else "after"
	var traced := _candidate
	if not _check_route(true):
		return false
	var shared_args := PackedStringArray()
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--out=") and not arg.begins_with("--rt_debug_flags="):
			shared_args.append(arg)
	var sun: DirectionalLight3D = _flight._sun
	var lighting := {"arguments": shared_args, "sun": var_to_bytes(sun.global_transform).hex_encode(),
		"energy": sun.light_energy, "color": var_to_bytes(sun.light_color).hex_encode(),
		"shadows": sun.shadow_enabled, "wind": var_to_bytes(_flight._render_wind(_flight._t)).hex_encode()}
	if _sent == 0:
		_report.scene.lighting = lighting
	elif _report.scene.lighting != lighting:
		return false
	var owner := Reflection.describe(_flight._field_node)
	_report[key].water = owner
	var water := _flight._field_node.get_node("Lake/Water") as MeshInstance3D
	var material := water.material_override as ShaderMaterial
	if material == null or material.shader == null or water.layers != 2:
		return false
	var enabled: Variant = material.get_shader_parameter("planar_reflection_enabled")
	if enabled == null:
		enabled = RenderingServer.shader_get_parameter_default(material.shader.get_rid(), &"planar_reflection_enabled")
	var probe := _flight._field_node.get_node("Lake/Reflection") as ReflectionProbe
	if enabled != (not traced) or probe == null or probe.reflection_mask != (2 if traced else 0):
		return false
	if traced:
		return owner.mode == "probe" and not owner.planar_active_at_report
	return owner.mode == "planar" and owner.planar_active_at_report and owner.capture_size_at_report == [960, 540]


func _timestamps(submission: int, begin_name: String, end_name: String) -> void:
	if _mirror_begin.is_empty():
		super._timestamps(submission, begin_name, end_name)
		return
	var rd := RenderingServer.get_rendering_device()
	var tag := 0
	var first := 0
	var last := 0
	var root_begin := 0
	var mirror_end := 0
	for i in rd.get_captured_timestamps_count():
		var label := rd.get_captured_timestamp_name(i)
		if label.begins_with(TAG):
			tag = int(label.trim_prefix(TAG))
		elif label == _mirror_begin:
			first = rd.get_captured_timestamp_gpu_time(i)
		elif label == _mirror_end:
			mirror_end = rd.get_captured_timestamp_gpu_time(i)
		elif label == begin_name:
			root_begin = rd.get_captured_timestamp_gpu_time(i)
		elif label == end_name:
			last = rd.get_captured_timestamp_gpu_time(i)
	if tag > 0:
		if not (first < mirror_end and mirror_end <= root_begin and root_begin < last):
			first = 0 # Reject a missing or unordered capture on any tagged draw.
		_receive.call_deferred(tag, rd.get_captured_timestamps_frame(), first, last)
	if submission > 0:
		rd.capture_timestamp(TAG + str(submission))

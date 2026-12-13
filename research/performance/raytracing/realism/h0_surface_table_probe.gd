## Experimental H0 surface-table build, Vulkan Forward+ and both probe startup settings enabled.
## A successful table read exchanges red and blue. The packed-colour fallback preserves them.
extends "../r0b_hit_color_probe.gd"

const TABLE_FLAG := 4
const CAPACITY := 4096
const BLUE_ALBEDO := Color(0.06, 0.08, 0.8)
const ROWS := {
	"table": 2, "recolored": 2, "right_only": 1, "empty": 0, "batch": 3,
	"overflow": 0, "recovered": 3, "restored": 0,
}

var _expect_disabled := false
var _batch: MultiMeshInstance3D


func _initialize() -> void:
	super._initialize()
	_expect_disabled = "--expect-table-disabled" in OS.get_cmdline_user_args()
	if _blocker_reference:
		_failed = "run the blocker reference separately from H0"
	_fixed_sample_frame = 0
	_report.step = "VQ-RTL-H0 bounded surface table"
	_modes.append_array(ROWS.keys())


func _begin_mode(mode: String) -> void:
	if not ROWS.has(mode):
		super._begin_mode(mode)
		return
	super._begin_mode("hit_color")
	match mode:
		"table":
			_set_colors(RED_ALBEDO, BLUE_ALBEDO)
			RenderingServer.call(&"openrc_rt_set_debug_flags", TABLE_FLAG)
		"recolored":
			_set_colors(BLUE_ALBEDO, RED_ALBEDO)
		"right_only":
			RenderingServer.call(&"instance_set_openrc_rt_caster", _red.get_instance(), false)
		"empty":
			RenderingServer.call(&"instance_set_openrc_rt_caster", _white.get_instance(), false)
		"batch":
			_red.hide()
			RenderingServer.call(&"instance_set_openrc_rt_caster", _white.get_instance(), true)
			_batch = MultiMeshInstance3D.new()
			var mesh := MultiMesh.new()
			mesh.transform_format = MultiMesh.TRANSFORM_3D
			mesh.mesh = _red.mesh
			# Two measured items straddle the left/centre regions. Distant items only exercise capacity.
			mesh.instance_count = CAPACITY
			for i: int in CAPACITY:
				var pos := Vector3(40.0 + float(i % 64), BOX_HEIGHT, -40.0 - float(i >> 6))
				if i == 0:
					pos = RED_CENTRE
				elif i == 1:
					pos = Vector3(0.0, BOX_HEIGHT, 0.0)
				mesh.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
			mesh.visible_instance_count = 2
			_batch.multimesh = mesh
			_batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_red.get_parent().add_child(_batch)
			RenderingServer.call(&"instance_set_openrc_rt_caster", _batch.get_instance(), true)
			RenderingServer.call(&"instance_set_openrc_rt_caster_color", _batch.get_instance(), BLUE_ALBEDO)
		"overflow":
			_batch.multimesh.visible_instance_count = CAPACITY
		"recovered":
			_batch.multimesh.visible_instance_count = 2
		"restored":
			RenderingServer.call(&"openrc_rt_set_debug_flags", 0)
			_batch.queue_free()
			_red.show()
			RenderingServer.call(&"instance_set_openrc_rt_caster", _red.get_instance(), true)
			_set_colors(RED_ALBEDO, WHITE_ALBEDO)


func _set_colors(left: Color, right: Color) -> void:
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), left)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _white.get_instance(), right)


func _checks() -> Dictionary:
	var checks := super._checks()
	var rd := RenderingServer.get_rendering_device()
	_report["storage_descriptor_limits"] = {
		"per_stage": rd.limit_get(RenderingDevice.LIMIT_MAX_STORAGE_BUFFERS_PER_SHADER_STAGE),
		"per_set": rd.limit_get(RenderingDevice.LIMIT_MAX_STORAGE_BUFFERS_PER_UNIFORM_SET),
	}
	for capture: Dictionary in _report.captures:
		var mode: String = capture.mode
		var status: Dictionary = capture.status
		var count := int(status.get("surface_table_count", -1))
		var bytes := int(status.get("surface_table_bytes", -1))
		var expected := 0 if _expect_disabled else int(ROWS.get(mode, 0))
		var allocated := not _expect_disabled and ROWS.has(mode) and mode != "restored"
		var reason := "debug_off"
		if _expect_disabled:
			reason = "not_requested"
		elif allocated:
			reason = "capacity_exceeded" if mode == "overflow" else ("empty" if mode == "empty" else "ready")
		checks["state_" + mode] = {"ok": status.get("surface_table_reason", "") == reason
				and status.get("surface_table_available") == (not _expect_disabled)
				and status.get("surface_table_requested") == (not _expect_disabled), "reason": status.get("surface_table_reason")}
		checks["rows_" + mode] = {"ok": count == expected and bytes == (4 * CAPACITY if allocated else 0),
				"count": count, "bytes": bytes}
		if mode in ["batch", "overflow", "recovered"]:
			var expected_items := CAPACITY if mode == "overflow" else 2
			checks["traced_" + mode] = {"ok": status.get("multimesh_items", -1) == expected_items
					and status.get("tlas_instances", -1) == expected_items + 1}
	# Left, right and centre are independent rays. The two MultiMesh items share one caster colour.
	for mode: String in ["table", "recolored", "right_only", "batch", "overflow", "recovered"]:
		var swaps := not _expect_disabled and mode != "overflow"
		var right_blue := (mode == "table") != swaps
		checks[mode + "_right"] = _dominant(mode, "white_reflection", right_blue)
		if mode != "right_only":
			checks[mode + "_left"] = _dominant(mode, "red_reflection", not right_blue)
		if mode in ["batch", "overflow", "recovered"]:
			checks[mode + "_centre"] = _dominant(mode, "floor_between", not right_blue)
	checks["removed_left_misses"] = _stable_rgb("off", "right_only", "red_reflection")
	for region: String in ["red_reflection", "white_reflection"]:
		checks["empty_misses_" + region] = _stable_rgb("off", "empty", region)
		checks["restored_" + region] = _stable_rgb("hit_color", "restored", region)
	return checks


func _dominant(mode: String, region: String, blue: bool) -> Dictionary:
	var rgb := _rgb(mode, region)
	var value := rgb.z if blue else rgb.x
	var other := rgb.x if blue else rgb.z
	return {"ok": rgb.x >= 0.0 and value > 0.02 and value > 2.0 * maxf(other, rgb.y),
			"expected": "blue" if blue else "red", "rgb": _vector(rgb, 0.0001)}

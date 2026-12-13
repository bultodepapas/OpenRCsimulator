## A solid-marked MultiMesh uses the opaque ray mask even when foliage is disabled.
extends "l1_reflection_probe.gd"

const SCISSOR := DIRECT | 4096 | 8192 | 8388608
const SOLID := SCISSOR | 16777216
var _batch := MultiMesh.new()
var _material := StandardMaterial3D.new()
var _map: ImageTexture


func _initialize() -> void:
	super._initialize()
	_report.step = "VQ-RTL-H5 solid-marked MultiMesh"
	_modes.assign(["direct", "blocked_direct", "blocked_legacy", "blocked_open", "blocked_closed",
			"blocked_moved", "blocked_return", "blocked_no_map", "blocked_repeat", "blocked_withdraw"])


func _build_scene() -> void:
	super._build_scene()
	RenderingServer.call(&"instance_set_openrc_rt_caster", _blocker.get_instance(), false)
	var image := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(Color(1, 1, 1, 0))
	image.fill_rect(Rect2i(32, 0, 32, 64), Color.WHITE)
	image.generate_mipmaps()
	_map = ImageTexture.create_from_image(image)
	_material.albedo_texture = _map
	_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_material.uv1_scale = Vector3(0, 1, 1)
	_material.alpha_scissor_threshold = 0.5
	var card := BoxMesh.new()
	card.size = Vector3(0.85, 0.85, 0.06)
	card.material = _material
	_batch.transform_format = MultiMesh.TRANSFORM_3D
	_batch.mesh = card
	_batch.instance_count = 2
	_batch.visible_instance_count = 1
	_batch.set_instance_transform(1, Transform3D(Basis.IDENTITY, Vector3(8, 0, 0)))
	var instance := MultiMeshInstance3D.new()
	instance.multimesh = _batch
	instance.layers = 2
	root.add_child(instance)
	RenderingServer.call(&"instance_set_openrc_rt_caster", instance.get_instance(), true)
	RenderingServer.call(&"instance_set_openrc_rt_caster_coverage", instance.get_instance(), 1.0, 8)
	RenderingServer.call(&"openrc_rt_set_coverage_rays", 0)


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	var transform := _blocker.global_transform
	if mode == "blocked_moved":
		transform.origin += transform.basis.x * 3.0
	_batch.set_instance_transform(0, transform)
	_material.albedo_texture = null if mode == "blocked_no_map" else _map
	_material.uv1_offset.x = 0.75 if mode in ["blocked_closed", "blocked_moved", "blocked_return"] else 0.25
	_flags = SCISSOR if mode in ["direct", "blocked_direct", "blocked_legacy", "blocked_withdraw"] else SOLID
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	checks.separation = {"ok": _red_linear("direct") - _red_linear("blocked_direct") > 0.02}
	for capture in _report.captures:
		var mode: String = capture.mode
		var visible := mode in ["direct", "blocked_open", "blocked_repeat", "blocked_moved"]
		var status: Dictionary = capture.status
		var mapped := (int(status.debug_flags) & 16777216) != 0 and mode not in ["blocked_no_map", "blocked_no_texture"]
		var error := absf(_red_linear(mode) - _red_linear("direct" if visible else "blocked_direct"))
		checks[mode] = {"ok": error < 0.001 and status.coverage_tlas_instances == 0
				and status.alpha_tested_traced_solid == 1 and status.textured_instances == int(mapped),
				"error": error, "textured": status.textured_instances}
	return checks

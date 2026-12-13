## H3. Change only the reflected face's authored normals, keeping geometric occlusion.
extends "l1_reflection_probe.gd"

const WITH_UV := DIRECT | 4096 | 8192
const TILT := Vector3(0.6, 0.0, 0.8)
var _enabled := false
var _tilted: ArrayMesh


func _initialize() -> void:
	super._initialize()
	_enabled = OS.get_environment("OPENRC_RT_HIT_NORMALS") == "1"
	_report.step = "VQ-RTL-H3 reflected corner normals"
	_modes.assign(["flat", "tilt", "scaled", "mirrored", "blocked_tilt", "zero_direct", "restore", "withdraw"])


func _build_scene() -> void:
	super._build_scene()
	var arrays := (_red.mesh as BoxMesh).get_mesh_arrays()
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in normals.size():
		if normals[i].z > 0.99:
			normals[i] = TILT
	arrays[Mesh.ARRAY_NORMAL] = normals
	_tilted = ArrayMesh.new()
	_tilted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_red.mesh = _tilted
	RenderingServer.call(&"instance_set_openrc_rt_caster", _red.get_instance(), true)
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), Color.WHITE)
	var material := _red.material_override as StandardMaterial3D
	material.albedo_color = Color.WHITE
	var image := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.WHITE)
	image.generate_mipmaps()
	material.albedo_texture = ImageTexture.create_from_image(image)


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	_red.scale = Vector3(2 if mode == "scaled" else (-1 if mode == "mirrored" else 1), 1, 1)
	_flags = DIRECT if mode in ["flat", "withdraw"] else WITH_UV
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	var dark := _red_linear("zero_direct")
	var scale := _red_linear("flat") - dark
	if scale < 0.0001:
		return {"lit": {"ok": false}}
	var sun := _sun.global_transform.basis.z.normalized()
	for mode in ["tilt", "scaled", "mirrored"]:
		var n := TILT
		n.x *= 0.5 if mode == "scaled" else (-1.0 if mode == "mirrored" else 1.0)
		var expected := n.normalized().dot(sun) / sun.z if _enabled else 1.0
		var measured := (_red_linear(mode) - dark) / scale
		checks[mode] = {"ok": absf(measured - expected) < 0.01, "expected": expected, "measured": measured}
	checks.blocker = {"ok": absf(_red_linear("blocked_tilt") - dark) < 0.001}
	checks.restore = {"ok": _linear.results.restore == _linear.results.tilt}
	checks.withdraw = {"ok": _linear.results.withdraw == _linear.results.flat}
	return checks

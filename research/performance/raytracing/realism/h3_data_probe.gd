## H3. Reflected UV1 normal and roughness at a white target. Use a linear
## diffuse calibration for normal tilt and matched scalar GGX for roughness.
extends "h3_response_probe.gd"

const DETAIL := DIRECT | 4096 | 8192 | 1048576
const NORMAL_X := 0.6
const MAPS := {
	"red": [BaseMaterial3D.TEXTURE_CHANNEL_RED, 0.4],
	"green": [BaseMaterial3D.TEXTURE_CHANNEL_GREEN, 0.8],
	"blue": [BaseMaterial3D.TEXTURE_CHANNEL_BLUE, 0.2],
	"alpha": [BaseMaterial3D.TEXTURE_CHANNEL_ALPHA, 0.6],
	"gray": [BaseMaterial3D.TEXTURE_CHANNEL_GRAYSCALE, 119.0 / 255.0],
}
var _data := false
var _white_map: ImageTexture
var _normal: ImageTexture
var _rough: ImageTexture
var _layers: Texture2DArray


func _initialize() -> void:
	super._initialize()
	_data = OS.get_environment("OPENRC_RT_HIT_DATA") == "1"
	_report.step = "VQ-RTL-H3 linear hit data"
	_modes.assign(["flat", "tilt", "scale", "mirror", "half", "blocked_tilt", "zero_direct",
			"disabled", "tilt_y", "mirror_z", "swap", "restore", "triplanar", "retire"])
	for key: String in MAPS:
		_modes.append("scalar_" + key)
		_modes.append(key)
	_modes.append("withdraw")


func _image(color: Color) -> Image:
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.generate_mipmaps()
	return image


func _film(color: Color) -> Image:
	var image := _image(color)
	image.convert(Image.FORMAT_RGB8)
	return image


func _build_scene() -> void:
	super._build_scene()
	_white_map = ImageTexture.create_from_image(_image(Color.WHITE))
	_normal = ImageTexture.create_from_image(_film(Color(0.8, 0.5, 0.1)))
	_rough = ImageTexture.create_from_image(_image(Color(0.4, 0.8, 0.2, 0.6)))
	_layers = Texture2DArray.new()
	if _layers.create_from_images([_image(Color.WHITE), _image(Color.RED)]) != OK:
		_failed = "Array upload failed"


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	var material := _red.material_override as StandardMaterial3D
	var rid := material.get_rid()
	var ggx := mode in MAPS or mode.begins_with("scalar_")
	_red.scale = Vector3(-1.0 if mode == "mirror" else (2.0 if mode == "scale" else 1.0), 1.0, -1.0 if mode == "mirror_z" else 1.0)
	material.albedo_texture = _white_map
	material.normal_enabled = not ggx and mode not in ["flat", "disabled"]
	if mode == "retire":
		_normal = null
	material.normal_texture = _normal
	material.normal_scale = 0.5 if mode == "half" else 1.0
	material.uv1_triplanar = mode == "triplanar"
	material.roughness_texture_channel = MAPS[mode][0] if mode in MAPS else BaseMaterial3D.TEXTURE_CHANNEL_RED
	material.roughness = MAPS[mode.trim_prefix("scalar_")][1] if mode.begins_with("scalar_") else 1.0
	material.roughness_texture = _rough if mode in MAPS else null
	if mode == "tilt_y":
		_normal.update(_film(Color(0.5, 0.8, 0.0)))
	if mode == "swap":
		_normal.update(_film(Color(0.2, 0.5, 0.9)))
	if mode == "restore":
		_normal.update(_film(Color(0.8, 0.5, 0.1)))
	RenderingServer.material_set_param(rid, &"openrc_rt_source", _white_map.get_rid())
	RenderingServer.material_set_param(rid, &"openrc_rt_layer", 0)
	RenderingServer.material_set_param(rid, &"openrc_rt_baked", _layers.get_rid())
	_flags = DETAIL | 2097152 if ggx else DETAIL
	if mode == "withdraw":
		_flags = DIRECT
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	var dark := _red_linear("zero_direct")
	var scale := _red_linear("flat") - dark
	if scale < 0.0001:
		return {"calibration": {"ok": false}}
	var sun := _sun.global_transform.basis.z.normalized()
	for sample: Dictionary in _report.captures:
		var mode: String = sample.mode
		var status: Dictionary = sample.status
		var mapped := _data and mode in ["tilt", "scale", "mirror", "half", "tilt_y", "mirror_z", "swap", "restore", "zero_direct", "blocked_tilt"]
		var rough := _data and mode in MAPS
		var measured := (_red_linear(mode) - dark) / scale
		var expected := 1.0
		if mode in ["blocked_tilt", "zero_direct"]:
			expected = 0.0
		elif mapped:
			var n := Vector3(-NORMAL_X if mode in ["mirror", "swap"] else NORMAL_X, 0.0, 0.8)
			if mode in ["tilt_y", "mirror_z"]:
				n = Vector3(0.0, NORMAL_X, 0.8)
			if mode == "half":
				n = Vector3.BACK.lerp(n, 0.5).normalized()
			expected = n.dot(sun) / sun.z
		elif rough or mode.begins_with("scalar_"):
			expected = (_red_linear("scalar_" + mode.trim_prefix("scalar_")) - dark) / scale
		var normal_count := int(status.get("normal_map_instances", -1))
		var rough_count := int(status.get("roughness_map_instances", -1))
		checks[mode] = {"ok": absf(measured - expected) < 0.012 and normal_count == int(mapped)
				and rough_count == int(rough) and status.get("hit_data_available") == _data,
				"measured": measured, "expected": expected, "normals": normal_count, "roughness": rough_count}
	checks.separation = {"ok": absf(_red_linear("scalar_red") - _red_linear("scalar_green")) > 0.03 * scale}
	checks.restore_exact = {"ok": _linear.results.tilt == _linear.results.restore}
	return checks

## H3. Exercise two array slices, a replacement skin and retirement on a reflected material.
extends "l1_reflection_probe.gd"

const MAPPED := LIT | 4096 | 8192 | 1048576
const FIRST := Color("df6050")
const SECOND := Color("55d272")
const SKIN := Color("525cfc")
const OTHER := Color("f2ce5a")
var _array: Texture2DArray
var _source: ImageTexture
var _alternate: ImageTexture
var _binder := preload("res://render/ray_tracing/hero_layers.gd").new()
var _enabled := false
var _expected := {}


func _initialize() -> void:
	super._initialize()
	_enabled = OS.get_environment("OPENRC_RT_BAKED") == "1"
	_report.step = "VQ-RTL-H3 array residency"
	_modes.assign(["white", "source", "first", "second", "skin", "restore", "invalid", "repeat", "clamp", "tail",
			"retire", "rebind", "release", "observe", "mutate", "withdraw"])


func _solid(color: Color) -> Image:
	var image := Image.create(512, 512, false, Image.FORMAT_RGBA8)
	image.fill(color)
	image.generate_mipmaps()
	return image


func _bands() -> Image:
	var image := _solid(FIRST)
	image.fill_rect(Rect2i(256, 0, 256, 512), OTHER)
	image.generate_mipmaps()
	var bytes := image.get_data()
	bytes[bytes.size() - 4] = 0
	bytes[bytes.size() - 3] = 255
	bytes[bytes.size() - 2] = 0
	return Image.create_from_data(512, 512, true, Image.FORMAT_RGBA8, bytes)


func _build_scene() -> void:
	super._build_scene()
	RenderingServer.call(&"instance_set_openrc_rt_caster_color", _red.get_instance(), Color.WHITE)
	_source = ImageTexture.create_from_image(_solid(SKIN))
	_alternate = ImageTexture.create_from_image(_solid(OTHER))


func _begin_mode(mode: String) -> void:
	super._begin_mode(mode)
	if mode == "off":
		return
	var material := _red.material_override as StandardMaterial3D
	var rid := material.get_rid()
	material.albedo_color = Color.WHITE
	material.albedo_texture = _alternate if mode == "skin" else _source
	material.texture_repeat = mode != "clamp"
	material.uv1_scale = Vector3(65536, 65536, 1) if mode == "tail" else Vector3(0, 1, 1)
	material.uv1_offset = Vector3(1.25 if mode in ["repeat", "clamp"] else 0.25, 0, 0)
	_flags = LIT if mode in ["white", "withdraw"] else MAPPED
	if mode in ["first", "rebind"]:
		_array = Texture2DArray.new()
		if _array.create_from_images([_bands(), _solid(SECOND)]) != OK:
			_failed = "Array upload failed"
			return
		RenderingServer.material_set_param(rid, &"openrc_rt_source", _source.get_rid())
		RenderingServer.material_set_param(rid, &"openrc_rt_baked", _array.get_rid())
	if mode == "retire":
		_array = null
	if mode == "release":
		RenderingServer.material_set_param(rid, &"openrc_rt_baked", null)
	if mode == "observe":
		_binder._atlas = _array
		_binder._publish({material: 0})
	if mode == "mutate":
		_source.update(_solid(SECOND))
	var layer := 2 if mode == "invalid" else (1 if mode in ["second", "skin", "restore"] else 0)
	RenderingServer.material_set_param(rid, &"openrc_rt_layer", layer)
	var layered := _enabled and mode in ["first", "second", "restore", "repeat", "clamp", "tail", "rebind", "observe"]
	var color := OTHER if mode == "skin" else SKIN
	if layered:
		color = SECOND if layer else FIRST
		if mode == "clamp":
			color = OTHER
		if mode == "tail":
			color = Color.GREEN
	if mode == "mutate":
		color = SECOND
	if _flags == LIT:
		color = Color.WHITE
	_expected[mode] = {"layered": int(layered), "color": color.srgb_to_linear()}
	RenderingServer.call(&"openrc_rt_set_debug_flags", _flags)


func _checks() -> Dictionary:
	var checks := {}
	var reference: PackedFloat32Array = _linear.results.white
	for sample: Dictionary in _report.captures:
		var mode: String = sample.mode
		var expected: Dictionary = _expected[mode]
		var measured: PackedFloat32Array = _linear.results[mode]
		var error := 0.0
		for i in 3:
			if reference[i] < 0.01:
				return {"calibration": {"ok": false}}
			error = maxf(error, absf(measured[i] / reference[i] - expected.color[i]))
		var status: Dictionary = sample.status
		var count := int(status.get("baked_albedo_instances", -1))
		var slots := int(status.get("resident_albedos", -1))
		var regular := 0 if mode in ["white", "withdraw"] else 1 - int(expected.layered)
		checks[mode] = {"ok": error < 0.01 and count == expected.layered and slots == regular
			and status.get("baked_albedo_available") == _enabled, "error": error, "baked_albedo_instances": count, "slots": slots}
	return checks

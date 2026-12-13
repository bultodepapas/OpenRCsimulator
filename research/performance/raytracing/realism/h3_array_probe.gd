## H3. Sample every mip of both baked layers, once as BC7 and once as RGBA8.
extends SceneTree

const Atlas := preload("h3_array_source.gd")
const SOURCE := """#version 460
layout(local_size_x=8, local_size_y=8) in;
layout(set=0, binding=0) uniform sampler2DArray atlas;
layout(set=0, binding=1, std430) writeonly buffer Results { vec4 values[]; };
void main() {
	ivec3 q = ivec3(gl_GlobalInvocationID);
	int level = q.z >> 1;
	ivec2 size = textureSize(atlas, level).xy;
	ivec2 p = (q.xy * 2 + 1) * size / 32;
	vec2 uv = (vec2(p) + 0.5) / vec2(size);
	values[q.z * 256 + q.y * 16 + q.x] = textureLod(atlas, vec3(uv, float(q.z & 1)), float(level));
}
"""
var _out := ""
var _root := ""
var _rd: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _report := {"checks": [], "errors": []}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	_root = OS.get_environment("OPENRC_RT_ARRAYS")
	_run.call_deferred()


func _run() -> void:
	if _out.is_empty() or FileAccess.file_exists(_out) or _root.is_empty():
		quit(2)
		return
	var path := _root.path_join("arrays.json")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("format") != 1 or data.get("layers", []).size() != 12:
		quit(2)
		return
	_report.manifest = FileAccess.get_sha256(path)
	_rd = RenderingServer.create_local_rendering_device()
	if _rd == null:
		quit(2)
		return
	_report.device = _rd.get_device_name()
	_report.layer_limit = _rd.limit_get(RenderingDevice.LIMIT_MAX_TEXTURE_ARRAY_LAYERS)
	var source := RDShaderSource.new()
	source.source_compute = SOURCE
	var spirv := _rd.shader_compile_spirv_from_source(source)
	if not spirv.compile_error_compute.is_empty():
		printerr(spirv.compile_error_compute)
		_rd.free()
		quit(2)
		return
	_shader = _rd.shader_create_from_spirv(spirv)
	_pipeline = _rd.compute_pipeline_create(_shader)
	var sampler := RDSamplerState.new()
	sampler.max_lod = 16.0
	_sampler = _rd.sampler_create(sampler)
	for group in data.arrays:
		for encoding in ["rgba8", "bc7"]:
			if not _check(group, data.layers, encoding):
				_report.errors.append(str(group) + " " + encoding)
	_rd.free_rid(_sampler)
	_rd.free_rid(_pipeline)
	_rd.free_rid(_shader)
	_rd.free()
	var file := FileAccess.open(_out, FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(_report, "  ") + "\n")
	file.close()
	print("H3 arrays ", _report.checks.size(), " checked ", _report.errors)
	quit(0 if _report.errors.is_empty() and _report.checks.size() == 12 else 1)


func _check(group: Dictionary, layers: Array, encoding: String) -> bool:
	var atlas := Atlas.load_group(_rd, _root, group, layers, encoding)
	if atlas.is_empty():
		return false
	var images := Atlas.decode(atlas)
	if images.size() != 2:
		return false
	var format: RDTextureFormat = atlas.format
	var buffers: Array[PackedByteArray] = atlas.buffers
	var levels := format.mipmaps
	var width := format.width
	var role := str(group.role)
	var colour := role == "albedo"
	var pixels := _read(format, buffers)
	if pixels.size() != levels * 512 * 4:
		return false
	var peak := 0.0
	for layer in 2:
		var bytes := images[layer].get_data()
		for level in levels:
			var n := width >> level
			var offset := images[layer].get_mipmap_offset(level)
			for y in 16:
				for x in 16:
					var u := ((x * 2 + 1) * n) >> 5
					var v := ((y * 2 + 1) * n) >> 5
					var pos := offset + 4 * (n * v + u)
					var expected := Color8(bytes[pos], bytes[pos + 1], bytes[pos + 2], bytes[pos + 3])
					if colour:
						expected = expected.srgb_to_linear()
					var index := 4 * ((level * 2 + layer) * 256 + y * 16 + x)
					for channel in 4:
						if not is_finite(pixels[index + channel]):
							return false
						peak = maxf(peak, absf(pixels[index + channel] - expected[channel]))
	_report.checks.append({"width": width, "role": role, "encoding": encoding, "levels": levels,
		"peak": peak, "samples": pixels.size() >> 2, "bytes": buffers[0].size() + buffers[1].size()})
	return peak < 0.01


func _read(format: RDTextureFormat, data: Array[PackedByteArray]) -> PackedFloat32Array:
	var texture := _rd.texture_create(format, RDTextureView.new(), data)
	if not texture.is_valid():
		return PackedFloat32Array()
	var output := _rd.storage_buffer_create(format.mipmaps * 512 * 16)
	var input := RDUniform.new()
	input.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	input.add_id(_sampler)
	input.add_id(texture)
	var result := RDUniform.new()
	result.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
	result.binding = 1
	result.add_id(output)
	var bindings := _rd.uniform_set_create([input, result], _shader, 0)
	var list := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(list, _pipeline)
	_rd.compute_list_bind_uniform_set(list, bindings, 0)
	_rd.compute_list_dispatch(list, 2, 2, format.mipmaps * 2)
	_rd.compute_list_end()
	_rd.submit()
	_rd.sync()
	var values := _rd.buffer_get_data(output).to_float32_array()
	_rd.free_rid(bindings)
	_rd.free_rid(output)
	_rd.free_rid(texture)
	return values

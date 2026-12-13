## H3. Resolve all three material channels from H2b committed hit UVs.
extends "h2b_attribute_probe.gd"

const Atlas := preload("h3_array_source.gd")
const BINDINGS := """
layout(set=0,binding=4) uniform sampler2DArray albedo;
layout(set=0,binding=5) uniform sampler2DArray normals;
layout(set=0,binding=6) uniform sampler2DArray roughness;
layout(set=0,binding=7,std430) writeonly buffer Layers { vec4 channels[]; };
"""
const SAMPLE := """
	if (hit.identity.x != 0xffffffffu) {
		uint layer = hit.identity.y;
		vec2 uv = hit.bary_uv.zw;
		int levels = textureQueryLevels(albedo);
		for (int mip = 0; mip < levels; mip++) {
			ivec2 size = textureSize(albedo, mip).xy;
			vec2 mapped = levels == 10 && layer == 0u ? clamp(uv, 0.0, 1.0) : fract(uv);
			ivec2 texel = min(ivec2(mapped * vec2(size)), size - 1);
			vec3 p = vec3((vec2(texel) + 0.5) / vec2(size), float(layer));
			int base = 3 * (int(i) * levels + mip);
			channels[base] = textureLod(albedo, p, float(mip));
			channels[base + 1] = textureLod(normals, p, float(mip));
			channels[base + 2] = textureLod(roughness, p, float(mip));
		}
	}
"""
var _size := 512
var _encoding := "bc7"
var _textures: Array[RID] = []
var _samples: RID
var _sampler: RID
var _decoded := []


func _initialize() -> void:
	super._initialize()
	_size = 256 if "--scenery" in OS.get_cmdline_user_args() else 512
	_encoding = "rgba8" if "--rgba8" in OS.get_cmdline_user_args() else "bc7"
	_report.fixture = "VQ-RTL-H3"
	_report.size = _size
	_report.encoding = _encoding
	_report.layer_samples = 0
	_report.peak = 0.0


func _query_source() -> String:
	var source := TRACE.replace("void main()", BINDINGS + "\nvoid main()")
	var sample := SAMPLE
	if "--wrong-layer" in OS.get_cmdline_user_args():
		sample = sample.replace("float(layer)", "float(1u - layer)")
	return source.replace("hits[i] = hit;", "hits[i] = hit;\n" + sample)


func _setup_gpu() -> void:
	super._setup_gpu()
	if not _report.errors.is_empty():
		return
	var directory := OS.get_environment("OPENRC_RT_ARRAYS")
	var path := directory.path_join("arrays.json")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary or data.get("format") != 1:
		_report.errors.append("Invalid array manifest")
		return
	_report.manifest = FileAccess.get_sha256(path)
	for role in ["albedo", "normal", "roughness"]:
		var group := {"size": _size, "role": role, "names": ["stik", "carbon"] if _size == 512 else ["grass", "dirt"]}
		var atlas := Atlas.load_group(_rd, directory, group, data.layers, _encoding)
		if atlas.is_empty():
			_report.errors.append("Cannot load " + role)
			return
		var images := Atlas.decode(atlas)
		var texture := _rd.texture_create(atlas.format, RDTextureView.new(), atlas.buffers)
		_textures.append(texture)
		if not texture.is_valid() or images.size() != 2:
			_report.errors.append("Cannot prepare " + role)
			return
		_decoded.append(images)
	var sampler := RDSamplerState.new()
	sampler.max_lod = 16.0
	_sampler = _rd.sampler_create(sampler)
	_samples = _rd.storage_buffer_create(2 * 10 * 3 * 16)


func _extend_bindings(bindings: Array[RDUniform]) -> void:
	for i in 3:
		var texture := _uniform(RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE, 4 + i, _sampler)
		texture.add_id(_textures[i])
		bindings.append(texture)
	bindings.append(_uniform(RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER, 7, _samples))


func _dispatch(result: Dictionary) -> void:
	super._dispatch(result)
	if not result.has("error"):
		result.channels = _rd.buffer_get_data(_samples).to_float32_array()


func _check_attributes(mode: String, edited: bool) -> void:
	super._check_attributes(mode, edited)
	var shot: Dictionary = _report.captures.back()
	if not shot.has("channels") or shot.hits.size() != 2:
		_report.errors.append("Missing material samples")
		return
	var values: PackedFloat32Array = shot.channels
	shot.erase("channels")
	var levels := 10 if _size == 512 else 9
	var peak := 0.0
	for i in 2:
		# Round the wrapped coordinate to shader precision before choosing a
		# texel. In binary32, fract(-0.25000003) sits on the 0.75 boundary.
		var uv := Vector2(shot.hits[i].uv[0], shot.hits[i].uv[1])
		var mapped := uv.clamp(Vector2.ZERO, Vector2.ONE) if _size == 512 and i == 0 else uv - uv.floor()
		for role in 3:
			var image: Image = _decoded[role][i]
			var bytes := image.get_data()
			for mip in levels:
				var width := _size >> mip
				var pixel := Vector2i(mapped * width).mini(width - 1)
				var offset := image.get_mipmap_offset(mip) + 4 * (pixel.y * width + pixel.x)
				var expected := Color8(bytes[offset], bytes[offset + 1], bytes[offset + 2], bytes[offset + 3])
				if role == 0:
					expected = expected.srgb_to_linear()
				for channel in 4:
					var actual := values[4 * (3 * (i * levels + mip) + role) + channel]
					peak = maxf(peak, absf(expected[channel] - actual)) if is_finite(actual) else INF
				_report.layer_samples += 1
	if not peak < 0.01:
		_report.errors.append(mode + " material mismatch " + str(peak))
	_report.peak = maxf(_report.peak, peak)


func _release_gpu() -> void:
	for rid: RID in _textures + [_sampler, _samples]:
		if rid.is_valid():
			_rd.free_rid(rid)
	super._release_gpu()
